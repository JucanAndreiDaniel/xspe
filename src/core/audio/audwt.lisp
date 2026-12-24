;;;; audwt.lisp - the audio state's wavetable voices: samples in a memory, loops, ramps, pitch from notes, pan, LFOs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A bank of up to 64 voices (docs/audio.md, "Wavetable voices"), each
;;;; playing a sample from the bank's memory (1 MiB: a card's DRAM, or samples
;;;; a console's player decoded into it):
;;;; the chip-level part a GUS's GF1 programs register by register, and the
;;;; note-level part (key-on and key-off of an instrument at a note) a
;;;; sequence player or a MIDI synthesizer drives. Integers only, each
;;;; rounding named:
;;;;
;;;;   position  a sample index with +WT-FRAC+ (16) bits of fraction, a u64;
;;;;             the step a frame is a u32 of the same scale. The GF1's 20.9
;;;;             addresses are its scale times 2^7, exactly
;;;;   fetch     8-bit samples (signed, or unsigned with the bank's flag) as
;;;;             s16 by a shift of 8; 16-bit samples little-endian. The GF1's
;;;;             16-bit addressing (its 256 KiB banks) is the bank's mode
;;;;   between   linear, by the fraction's top 9 bits (the GF1's): s0 x (512 -
;;;;             f) + s1 x f, shifted right by 9 (floored); or none (hold); or
;;;;             linear only while the step is below one sample (the GF1's)
;;;;   loop      at the end (forward) or the start (backward): the overshoot
;;;;             taken from the other end (loop), or reflected (bidi), or the
;;;;             voice stops there; an IRQ flag at the end if asked
;;;;   volume    a ramp of a level, in one of two scales: the GF1's 12-bit log
;;;;             (4-bit exponent e, 8-bit mantissa m: the Q15 gain (256 + m) x
;;;;             2^e / 2^9, floored: the law of [GUS-SDK]'s VOL1.C table, full
;;;;             scale 511/512) or a linear Q15 level. A ramp
;;;;             adds its increment every PERIOD frames (the GF1's 1, 8, 64,
;;;;             512) toward its end, loops or bounces as the wave does, sets
;;;;             its IRQ flag at the end if asked
;;;;   pan       a Q15 gain a side (the card's table or AUD-PAN-GAIN's law)
;;;;   mix       sample x volume gain (AUD-Q15), x the side's gain (AUD-Q15),
;;;;             summed over the voices in s32, saturated once (AUD-SAT16)
;;;;
;;;; Notes: an instrument (AUD-WTI) is a sample (start, loop start and end,
;;;; its mode), its root note and fine tune in cents, its rate, and an ADSR
;;;; of linear Q15 levels and per-frame increments. AUD-WT-KEY-ON sets a voice
;;;; from it: the step is the sample's rate over the bank's, times 2 to the
;;;; (note - root) x 100 + fine + bend cents / 1200, from *AUD-WT-CENTS* (2 to
;;;; the c/1200 for c in 0..1199 in Q16, rounded at transpile time), the
;;;; products floored. AUD-WT-KEY-OFF starts the release. A voice's LFO (a
;;;; triangle, its 16-bit phase moved by its rate each frame) adds its depth
;;;; in cents to the pitch and in level to the volume each frame.
;;;;
;;;; How the N64's sequence player maps (its libultra synthesizer, not yet
;;;; described in xspe): a sound bank's ALWaveTable is a sample here (its
;;;; ADPCM decoded into the bank's memory as 16-bit first, its loop as the
;;;; loop), an ALInstrument's ALSound is an instrument (keymap's keybase and
;;;; detune the root and fine tune, its ALEnvelope the ADSR in linear Q15,
;;;; its pan the pan), the sequence player's note on and off are AUD-WT-KEY-ON
;;;; and -KEY-OFF, its pitch bend the bend, its vibrato and tremolo the LFO.
;;;; The audio microcode's own resampler and envelope (ABI's RESAMPLE and
;;;; ENVMIXER) are the HLE's to match: with the hold rule they are not this
;;;; file's; a high-level path renders the notes here instead of running the
;;;; microcode.

(in-package :core)

(defconstant +wt-voices+ 64)
(defconstant +wt-mem+ #x100000)   ; the bank's memory: 1 MiB (a GUS's most DRAM)
(defconstant +wt-frac+ 16)
;; a voice's mode bits
(defconstant +wt-on+ 1)          ; it plays
(defconstant +wt-16bit+ 2)
(defconstant +wt-loop+ 4)
(defconstant +wt-bidi+ 8)
(defconstant +wt-back+ 16)       ; it moves backward
(defconstant +wt-irq+ 32)        ; the IRQ flag at the end
(defconstant +wt-unsigned+ 64)   ; 8-bit samples unsigned
;; a ramp's mode bits (the same meanings for its level)
(defconstant +wtr-on+ 1)
(defconstant +wtr-loop+ 4)
(defconstant +wtr-bidi+ 8)
(defconstant +wtr-back+ 16)
(defconstant +wtr-irq+ 32)
;; the volume's scale
(defconstant +wt-log12+ 0)
(defconstant +wt-linear+ 1)
;; the ADSR's stages
(defconstant +wt-env-off+ 0)
(defconstant +wt-env-attack+ 1)
(defconstant +wt-env-decay+ 2)
(defconstant +wt-env-sustain+ 3)
(defconstant +wt-env-release+ 4)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun aud-wt-cents-table ()
    (loop for c below 1200 collect (round (* 65536 (expt 2d0 (/ c 1200d0)))))))
(defmacro aud-wt-cents-literal () `(make-array 1200 :element-type '(unsigned-byte 32) :initial-contents ',(aud-wt-cents-table)))
(declaim (type (simple-array (unsigned-byte 32) (1200)) *aud-wt-cents*))
(defparameter *aud-wt-cents* (aud-wt-cents-literal))

(defmacro wt-arr (type init) `(make-array +wt-voices+ :element-type ',type :initial-element ,init))

(defstruct (aud-wt (:conc-name aud-wt-))
  (mem (make-array +wt-mem+ :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (1048576)))
  (mask #xFFFFF :type u32)         ; the memory's address mask (its size - 1)
  (gf1-16 0 :type u8)              ; 1: 16-bit samples by the GF1's address translation
  (interp 1 :type u8)              ; 1 linear, 0 hold, 2 linear when the step is below 1 sample (the GF1's)
  (scale 0 :type u8)               ; +wt-log12+ or +wt-linear+
  (rate 44100 :type u32)           ; the bank's frames a second
  (voices 32 :type u32)            ; the voices it runs
  (mode (wt-arr u8 0) :type (simple-array u8 (64)))
  (pos (wt-arr u64 0) :type (simple-array u64 (64)))
  (step (wt-arr u32 0) :type (simple-array u32 (64)))
  (start (wt-arr u64 0) :type (simple-array u64 (64)))
  (end (wt-arr u64 0) :type (simple-array u64 (64)))
  ;; the volume ramp: level, its start and end, increment, period, the frames to its next step
  (vmode (wt-arr u8 0) :type (simple-array u8 (64)))
  (vol (wt-arr s32 0) :type (simple-array s32 (64)))
  (vstart (wt-arr s32 0) :type (simple-array s32 (64)))
  (vend (wt-arr s32 0) :type (simple-array s32 (64)))
  (vinc (wt-arr s32 0) :type (simple-array s32 (64)))
  (vperiod (wt-arr u32 1) :type (simple-array u32 (64)))
  (vcount (wt-arr u32 0) :type (simple-array u32 (64)))
  (gl (wt-arr s32 23170) :type (simple-array s32 (64)))
  (gr (wt-arr s32 23170) :type (simple-array s32 (64)))
  ;; the LFO: phase, rate, depth in cents and in level
  (lphase (wt-arr u32 0) :type (simple-array u32 (64)))
  (lrate (wt-arr u32 0) :type (simple-array u32 (64)))
  (lpitch (wt-arr s32 0) :type (simple-array s32 (64)))
  (lvol (wt-arr s32 0) :type (simple-array s32 (64)))
  ;; the notes: the step before the LFO, the ADSR's stage and its instrument
  (base-step (wt-arr u32 0) :type (simple-array u32 (64)))
  (env (wt-arr u8 0) :type (simple-array u8 (64)))
  (inst (wt-arr u32 0) :type (simple-array u32 (64)))
  (both 0 :type u32)               ; the last frame: left in the low 16 bits, right in the high
  (irq-wave 0 :type u64)
  (irq-vol 0 :type u64)
  (last (wt-arr s32 0) :type (simple-array s32 (64))))   ; each voice's last sample (a test's view)

;;; ---- instruments ---------------------------------------------------------------------------------------

(defmacro wti-arr (type init) `(make-array 128 :element-type ',type :initial-element ,init))

(defstruct (aud-wti (:conc-name aud-wti-))
  (start (wti-arr u32 0) :type (simple-array u32 (128)))      ; sample indices
  (lstart (wti-arr u32 0) :type (simple-array u32 (128)))
  (lend (wti-arr u32 0) :type (simple-array u32 (128)))
  (mode (wti-arr u8 0) :type (simple-array u8 (128)))         ; +wt-16bit+ +wt-loop+ +wt-bidi+ +wt-unsigned+
  (root (wti-arr u8 60) :type (simple-array u8 (128)))
  (fine (wti-arr s32 0) :type (simple-array s32 (128)))       ; cents
  (rate (wti-arr u32 44100) :type (simple-array u32 (128)))   ; the sample's frames a second at its root
  (attack (wti-arr s32 32767) :type (simple-array s32 (128))) ; Q15 a frame to full
  (decay (wti-arr s32 0) :type (simple-array s32 (128)))      ; Q15 a frame down to sustain
  (sustain (wti-arr s32 32767) :type (simple-array s32 (128)))
  (release (wti-arr s32 32767) :type (simple-array s32 (128))))

;;; ---- the chip-level part ---------------------------------------------------------------------------------

(defun aud-wt-log-gain (v)
  "the Q15 gain of the GF1's 12-bit log volume V: (256 + mantissa) x 2^exponent / 2^9, floored ([GUS-SDK]
   VOL1.C's table: the linear value (256 + m) x 2^e / 2^15, here times 64)"
  (declare (type s32 v))
  (let ((x (max 0 (min 4095 v))))
    (declare (type (unsigned-byte 12) x))
    (ash (ash (+ 256 (logand x 255)) (ldb (byte 4 0) (ash x -8))) -9)))

(defun aud-wt-gain (w v)
  "the Q15 gain of voice V's volume level"
  (declare (type aud-wt w) (type u32 v))
  (let ((l (+ (aref (aud-wt-vol w) v) (aud-wt-lfo-value w v (aref (aud-wt-lvol w) v)))))
    (declare (type s32 l))
    (if (= (aud-wt-scale w) +wt-log12+) (aud-wt-log-gain l) (max 0 (min 32767 l)))))

(defun aud-wt-lfo-value (w v depth)
  "voice V's LFO, a triangle of its 16-bit phase, times DEPTH (floored)"
  (declare (type aud-wt w) (type u32 v) (type s32 depth))
  (if (= depth 0) 0
      (let* ((p (logand (aref (aud-wt-lphase w) v) #xFFFF))
             (tri (cond ((< p #x4000) (* p 2)) ((< p #xC000) (- #x10000 (* p 2))) (t (- (* p 2) #x20000)))))
        (declare (type u32 p) (type s32 tri))
        ;; TRI runs -32768 .. 32768
        (ash (* tri depth) -15))))

(defun aud-wt-fetch (w v idx)
  "the s16 sample at index IDX of voice V's sample"
  (declare (type aud-wt w) (type u32 v) (type u64 idx))
  (let ((mem (aud-wt-mem w)) (m (aref (aud-wt-mode w) v)) (mask (aud-wt-mask w)))
    (declare (type u32 m mask))
    (if (= (logand m +wt-16bit+) 0)
        (let ((b (aref mem (logand idx mask))))
          (declare (type u32 b))
          (ash (if (= (logand m +wt-unsigned+) 0) (sext 8 b) (- b 128)) 8))
        (let ((a (if (= (aud-wt-gf1-16 w) 1)
                     (logior (logand idx #xC0000) (logand (ash idx 1) #x3FFFE))
                     (logand (* idx 2) mask))))
          (declare (type u32 a))
          (sext 16 (logior (aref mem (logand a mask)) (ash (aref mem (logand (+ a 1) mask)) 8)))))))

(defun aud-wt-voice-sample (w v)
  "voice V's sample at its position, between two by the rule"
  (declare (type aud-wt w) (type u32 v))
  (let* ((p (ldb (byte 48 0) (aref (aud-wt-pos w) v))) (i (ash p (- +wt-frac+))) (s0 (aud-wt-fetch w v i)))
    (declare (type (unsigned-byte 48) p) (type u32 i) (type s32 s0))
    (if (or (= (aud-wt-interp w) 0) (and (= (aud-wt-interp w) 2) (>= (aref (aud-wt-step w) v) (ash 1 +wt-frac+))))
        s0
        (let ((f (logand (ash p (- 9 +wt-frac+)) 511)))
          (declare (type (unsigned-byte 9) f))
          (if (= f 0) s0
              (ash (+ (* s0 (- 512 f)) (* (aud-wt-fetch w v (+ i 1)) f)) -9))))))

;;; The loop rule, for a voice's position and for a ramp's level alike (the same mode bits): a move past the end
;;; (backward: the start) loops, the overshoot taken from the other end, or turns back (bidi), or stops the voice or
;;; the ramp there.
(defun wt-hit (pos start end mode)
  "1: POS is at the end it moves to, or past it"
  (declare (type (signed-byte 56) pos start end) (type u32 mode))
  (if (if (/= (logand mode +wt-back+) 0) (<= pos start) (>= pos end)) 1 0))

(defun wt-turn (mode)
  "the mode bits after MODE met an end: it loops (bidi: the other way), or it is off"
  (declare (type u32 mode))
  (cond ((= (logand mode +wt-loop+) 0) (logand mode (lognot +wt-on+)))
        ((/= (logand mode +wt-bidi+) 0) (logxor mode +wt-back+))
        (t mode)))

(defun wt-bounce (pos start end mode)
  "where a move to POS is by the rule"
  (declare (type (signed-byte 56) pos start end) (type u32 mode))
  (if (= (wt-hit pos start end mode) 0)
      pos
      (let ((back (/= (logand mode +wt-back+) 0)))
        (if (= (logand mode +wt-loop+) 0)
            (if back start end)
            (let ((over (if back (- start pos) (- pos end))))
              (declare (type (signed-byte 57) over))
              (if (/= (logand (wt-turn mode) +wt-back+) 0) (- end over) (+ start over)))))))

;;; One voice, a frame: its sample to the sides, its position moved by its step (and its LFO), its volume's ramp, its
;;; LFO's phase. V is the voice, 0..63.
(defvoice aud-wt-voice (v 64)
  (:let (m u32 (aref (aud-wt-mode w) v)))
  (:branch (:while (/= (logand m +wt-on+) 0))
           (:let (s s32 (aud-wt-voice-sample w v)))
           (:let (g s32 (aud-q15 s (aud-wt-gain w v))))
           (:set (aref (aud-wt-last w) v) s)
           (:send wt-left (aud-q15 g (aref (aud-wt-gl w) v)))
           (:send wt-right (aud-q15 g (aref (aud-wt-gr w) v)))
           ;; the position, the loop rule at the ends, the IRQ flag
           (:let (dp s32 (aud-wt-lfo-value w v (aref (aud-wt-lpitch w) v))))
           (:let (st u32 (if (= dp 0) (aref (aud-wt-step w) v) (aud-wt-bend (aref (aud-wt-step w) v) dp))))
           (:let (p (unsigned-byte 48) (ldb (byte 48 0) (aref (aud-wt-pos w) v))))
           (:let (np (signed-byte 56) (if (/= (logand m +wt-back+) 0) (- p st) (+ p st)))
                 (from (unsigned-byte 48) (ldb (byte 48 0) (aref (aud-wt-start w) v)))
                 (to (unsigned-byte 48) (ldb (byte 48 0) (aref (aud-wt-end w) v))))
           (:let (hit u32 (wt-hit np from to m)))
           (:set (aref (aud-wt-pos w) v) (max 0 (if (= hit 1) (wt-bounce np from to m) np)))
           (:set (aref (aud-wt-mode w) v) (if (= hit 1) (wt-turn m) m))
           (:branch (:while (and (= hit 1) (/= (logand m +wt-irq+) 0)))
                    (:set (aud-wt-irq-wave w) (logior (aud-wt-irq-wave w) (ash 1 (ldb (byte 6 0) v))))))
  ;; the volume's ramp: its increment every PERIOD frames, toward its end, the same rule there
  (:let (r u32 (aref (aud-wt-vmode w) v)))
  (:branch (:while (/= (logand r +wtr-on+) 0))
           ;; its step every PERIOD frames
           (:every (aref (aud-wt-vperiod w) v) :down (aref (aud-wt-vcount w) v))
           (:let (inc s32 (aref (aud-wt-vinc w) v)) (l s32 (aref (aud-wt-vol w) v)))
           (:let (nl s32 (if (/= (logand r +wtr-back+) 0) (- l inc) (+ l inc)))
                 (from s32 (aref (aud-wt-vstart w) v))
                 (to s32 (aref (aud-wt-vend w) v)))
           (:let (hit u32 (wt-hit nl from to r)))
           (:set (aref (aud-wt-vol w) v) (if (= hit 1) (wt-bounce nl from to r) nl))
           (:set (aref (aud-wt-vmode w) v) (if (= hit 1) (wt-turn r) r))
           (:branch (:while (and (= hit 1) (/= (logand r +wtr-irq+) 0)))
                    (:set (aud-wt-irq-vol w) (logior (aud-wt-irq-vol w) (ash 1 v))))
           ;; the ADSR, at its ramp's end: attack -> decay -> sustain; the release's end stops the voice
           (:let (env u32 (if (= hit 1) (aref (aud-wt-env w) v) +wt-env-off+)))
           (:branch (:while (= env +wt-env-attack+))
                    (:set (aref (aud-wt-env w) v) +wt-env-decay+)
                    (:set (aref (aud-wt-vmode w) v) (logior +wtr-on+ +wtr-back+)))
           (:branch (:while (= env +wt-env-decay+))
                    (:set (aref (aud-wt-env w) v) +wt-env-sustain+)
                    (:set (aref (aud-wt-vmode w) v) 0))
           (:branch (:while (= env +wt-env-release+))
                    (:set (aref (aud-wt-env w) v) +wt-env-off+)
                    (:set (aref (aud-wt-vmode w) v) 0)
                    (:set (aref (aud-wt-mode w) v) (logand (aref (aud-wt-mode w) v) (lognot +wt-on+)))))
  ;; the LFO
  (:branch (:while (/= (aref (aud-wt-lrate w) v) 0))
           (:set (aref (aud-wt-lphase w) v)
                 (logand (+ (aref (aud-wt-lphase w) v) (aref (aud-wt-lrate w) v)) #xFFFF))))

;;; the sides' sums, each saturated once
(defvoice aud-wt-out ()
  (:set (aud-wt-both w) (logior (logand (aud-sat16 wt-left) #xFFFF) (ash (logand (aud-sat16 wt-right) #xFFFF) 16))))

(defvoices aud-wt-run ((aud-wt-voice 0 (aud-wt-voices w)) aud-wt-out) :args ((w aud-wt)))

(defun aud-wt-frame (w)
  "one frame of the bank at its rate: every running voice mixed (-> left in the low 16 bits, right in the high),
   then moved"
  (declare (type aud-wt w))
  (aud-wt-run w)
  (aud-wt-both w))

;;; ---- the note-level part -----------------------------------------------------------------------------------

(defun aud-wt-bend (step cents)
  "STEP x 2^(CENTS/1200): the octaves by shifts, the rest by *AUD-WT-CENTS*, the product floored"
  (declare (type u32 step) (type s32 cents))
  (let* ((oct (floor cents 1200)) (c (- cents (* oct 1200)))
         (x (ash (* step (aref *aud-wt-cents* c)) -16)))
    (declare (type s32 oct c) (type (unsigned-byte 40) x))
    (if (>= oct 0)
        (min #xFFFFFFFF (ash x (ldb (byte 5 0) (min oct 16))))
        (min #xFFFFFFFF (ldb (byte 40 (ldb (byte 6 0) (min 32 (- oct)))) x)))))

(defun aud-wt-note-step (w rate cents)
  "the step of a sample of RATE frames a second played CENTS above its root, at the bank's rate"
  (declare (type aud-wt w) (type u32 rate) (type s32 cents))
  (aud-wt-bend (floor (ash rate +wt-frac+) (aud-wt-rate w)) cents))

(defun aud-wt-key-on (w v wti i note velocity bend)
  "voice V plays instrument I of WTI at NOTE (MIDI numbering), VELOCITY (0-127, scales the ADSR's levels
   linearly, floored), BEND cents"
  (declare (type aud-wt w) (type aud-wti wti) (type u32 v i note velocity) (type s32 bend))
  (let* ((m (aref (aud-wti-mode wti) i))
         (cents (+ (* 100 (- note (aref (aud-wti-root wti) i))) (aref (aud-wti-fine wti) i) bend))
         (st (aud-wt-note-step w (aref (aud-wti-rate wti) i) cents))
         (top (floor (* 32767 velocity) 127))
         (sus (floor (* (aref (aud-wti-sustain wti) i) velocity) 127))
         (loopp (/= (logand m +wt-loop+) 0)))
    (declare (type u32 m st) (type s32 cents top sus))
    (setf (aud-wt-scale w) +wt-linear+
          (aref (aud-wt-inst w) v) i
          (aref (aud-wt-base-step w) v) st (aref (aud-wt-step w) v) st
          (aref (aud-wt-pos w) v) (ash (aref (aud-wti-start wti) i) +wt-frac+)
          (aref (aud-wt-start w) v) (ash (if loopp (aref (aud-wti-lstart wti) i) (aref (aud-wti-start wti) i)) +wt-frac+)
          (aref (aud-wt-end w) v) (ash (aref (aud-wti-lend wti) i) +wt-frac+)
          (aref (aud-wt-mode w) v) (logior +wt-on+ (logand m (logior +wt-16bit+ +wt-loop+ +wt-bidi+ +wt-unsigned+)))
          ;; the attack: from 0 to the top; the decay then from the top down to the sustain (its start)
          (aref (aud-wt-vol w) v) 0 (aref (aud-wt-vstart w) v) sus (aref (aud-wt-vend w) v) top
          (aref (aud-wt-vinc w) v) (max 1 (aref (aud-wti-attack wti) i)) (aref (aud-wt-vperiod w) v) 1
          (aref (aud-wt-vcount w) v) 0 (aref (aud-wt-vmode w) v) +wtr-on+ (aref (aud-wt-env w) v) +wt-env-attack+
          (aref (aud-wt-lphase w) v) 0))
  nil)

(defun aud-wt-decay-inc (w wti v)
  "the decay's increment of voice V's instrument (the ramp takes it when the attack ends)"
  (declare (type aud-wt w) (type aud-wti wti) (type u32 v))
  (max 1 (aref (aud-wti-decay wti) (aref (aud-wt-inst w) v))))

(defun aud-wt-key-off (w wti v)
  "voice V's release: down to 0 by its instrument's increment, the voice stopped there"
  (declare (type aud-wt w) (type aud-wti wti) (type u32 v))
  (when (/= (aref (aud-wt-env w) v) +wt-env-off+)
    (setf (aref (aud-wt-env w) v) +wt-env-release+ (aref (aud-wt-vstart w) v) 0
          (aref (aud-wt-vinc w) v) (max 1 (aref (aud-wti-release wti) (aref (aud-wt-inst w) v)))
          (aref (aud-wt-vcount w) v) 0 (aref (aud-wt-vmode w) v) (logior +wtr-on+ +wtr-back+)))
  nil)

(defun aud-wt-notes-frame (w wti)
  "a frame of a bank driven by notes: the decay's increment set as an attack ends, then AUD-WT-FRAME"
  (declare (type aud-wt w) (type aud-wti wti))
  (dotimes (v (aud-wt-voices w))
    (when (and (= (aref (aud-wt-env w) v) +wt-env-decay+) (/= (aref (aud-wt-vinc w) v) (aud-wt-decay-inc w wti v)))
      (setf (aref (aud-wt-vinc w) v) (aud-wt-decay-inc w wti v)
            (aref (aud-wt-vend w) v) (aref (aud-wt-vol w) v))))
  (aud-wt-frame w))
