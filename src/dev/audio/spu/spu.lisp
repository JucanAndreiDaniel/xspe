;;;; spu.lisp - the voices of the PlayStation sound chips: ADPCM blocks, Gaussian interpolation, ADSR, pitch, noise; a bank of 24.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "Sound Processing Unit (SPU)". The PS1's SPU has one bank of 24
;;;; voices; each core of the PS2's SPU2 has one, with the same voice. What a
;;;; voice does is here, once; the chip (src/sys/ps1/spu.lisp, src/dev/audio/spu2)
;;;; keeps its registers, its sound RAM, its interrupt address and its mix,
;;;; and gives the voice what it reads there:
;;;;
;;;; - A voice plays SPU-ADPCM: 16-byte blocks of 28 samples, a shift and
;;;;   filter byte, a flag byte, then 4-bit samples ("SPU ADPCM Samples").
;;;;   The chip copies the block at the voice's address into SPUV-BLOCK and
;;;;   calls SPUV-DECODE: the 28 samples through the filter, the last 3 of
;;;;   the block before kept in front of them; the flag "Loop Start" makes
;;;;   the block's address the voice's repeat address.
;;;; - Leaving a block (SPUV-NEXT-ADDRESS, "Flag Bits"): "Loop End" sets
;;;;   the voice's bit of ENDX and takes the repeat address, and without
;;;;   "Loop Repeat" the voice is released with its envelope at 0; else the
;;;;   next block. An address is in the chip's own units: its step and its
;;;;   mask are the chip's.
;;;; - The pitch counter (SPUV-STEP, the voice's :every): 1000h is the chip's
;;;;   sample rate, a step is at most 4000h, 12 fraction bits; with pitch
;;;;   modulation the step is scaled by the output of the voice before
;;;;   ("Pitch Modulation Enable Flags").
;;;; - A sample (SPUV-GAUSS): four decoded samples through the Gaussian
;;;;   table ("4-Point Gaussian Interpolation"), or the noise generator's
;;;;   level, times the envelope.
;;;; - The ADSR envelope (ENV-MOVE, "Envelope Operation depending on
;;;;   Shift/Step/Mode/Direction"): attack to 7FFFh, decay to the sustain
;;;;   level, sustain, release to 0, each linear or exponential by the
;;;;   voice's two ADSR registers.
;;;; - The noise generator, one a bank (SPUV-NOISE-STEP, "SPU Noise
;;;;   Generator").
;;;; - A volume register's level (SPU-VOLUME-LEVEL): the fixed mode; a
;;;;   sweep is taken at its target end (approximate).
;;;;
;;;; - The reverb is the chip's: the PS1's is a declared voice (sys/ps1's SPU1-REVERB-NET), the PS2's is not rendered.
;;;;
;;;; DEFINE-SPU-VOICE puts them in order for one voice and one sample: the
;;;; sample and its level's sides, the envelope, the pitch counter, and at a
;;;; block's end SPUV-NEXT-ADDRESS and the chip's own read of the block, which
;;;; calls SPUV-DECODE.
;;;;
;;;; In the audio state (src/core/audio/audio.lisp) the bank is a DEFAUDBANK of
;;;; format SPU-ADPCM (decoded by core's ADPCM row SPU), interpolation
;;;; GAUSS-SPU (core's table, AUD-GAUSS4), envelope SPU-ADSR (ENV-STEP below,
;;;; the law of the PS chips), pan Q15-PAIR, the mix clamped SAT16.

(in-package :dev.audio.spu)

;; the bank: core's voice fields (DEFAUDBANK: addr, repeat, counter, envctr, env, out, phase), then the chip's own
(defaudbank spu-voices 24 spuv-
  (flags u32) (prev1 s32) (prev2 s32)
  ;; each voice's decoded block: 3 samples of the block before, then its 28
  (buf (make-array 768 :element-type '(signed-byte 16) :initial-element 0) :type (simple-array (signed-byte 16) (768)))
  ;; the block the chip read for SPUV-DECODE
  (block (make-array 16 :element-type '(unsigned-byte 8) :initial-element 0) :type (simple-array (unsigned-byte 8) (16)))
  (endx 0 :type u32)                      ; the voices that met "Loop End", a bit each
  (noise 1 :type s32)                     ; the noise generator's level
  (noise-timer 0 :type u32))

(defmacro clamp16 (x)
  (let ((s (gensym "X")))
    `(let ((,s ,x)) (cond ((< ,s -32768) -32768) ((> ,s 32767) 32767) (t ,s)))))

(defun spuv-reset (b)
  "the bank at the chip's reset: every voice off, its envelope 0, ENDX 0, the noise generator at its start"
  (declare (type spu-voices b))
  (dotimes (v 24) (setf (aref (spuv-phase b) v) 0 (aref (spuv-env b) v) 0))
  (setf (spuv-endx b) 0 (spuv-noise b) 1 (spuv-noise-timer b) 0)
  nil)

;;; ---- ADPCM -------------------------------------------------------------------------------

(defun spuv-decode (b v a)
  "the block in SPUV-BLOCK, read at the chip's address A, into voice V's buffer (the last 3 samples kept before it)"
  (declare (type spu-voices b) (type u8 v) (type u32 a))
  (let* ((o (* 32 v)) (blk (spuv-block b)) (buf (spuv-buf b))
         (hdr (aref blk 0)) (p1 (aref (spuv-prev1 b) v)) (p2 (aref (spuv-prev2 b) v)))
    (declare (type s32 p1 p2))
    (setf (aref (spuv-flags b) v) (aref blk 1))
    (dotimes (k 3) (setf (aref buf (+ o k)) (aref buf (+ o 28 k))))
    (with-adpcm (xa hdr (logand (ash hdr -4) 7)) (p1 p2)
      (dotimes (i 28)
        (let ((byte (aref blk (+ 2 (ash i -1)))))
          (setf (aref buf (+ o 3 i)) (adpcm-next (if (logbitp 0 i) (ash byte -4) byte))))))
    (setf (aref (spuv-prev1 b) v) p1 (aref (spuv-prev2 b) v) p2)
    ;; "Loop Start: Copy current address to [1F801C0Eh+N*10h]"
    (when (logbitp 2 (aref (spuv-flags b) v))
      (setf (aref (spuv-repeat b) v) a)))
  nil)

(defun spuv-next-address (b v step mask)
  "voice V leaves its block: \"Loop End\" jumps to the repeat address (and without \"Loop Repeat\" releases, the
   envelope at zero), else the next block, STEP on in the chip's units within MASK"
  (declare (type spu-voices b) (type u8 v) (type u32 step mask))
  (let ((f (aref (spuv-flags b) v)))
    (if (logbitp 0 f)
        (progn
          (setf (spuv-endx b) (logior (spuv-endx b) (wrap 32 (ash 1 (logand v 31)))))
          (setf (aref (spuv-addr b) v) (aref (spuv-repeat b) v))
          (unless (logbitp 1 f)
            (setf (aref (spuv-phase b) v) 4 (aref (spuv-env b) v) 0)))
        (setf (aref (spuv-addr b) v) (logand (+ (aref (spuv-addr b) v) step) mask))))
  nil)

;;; ---- envelopes ----------------------------------------------------------------------------
(defun env-step (level counter exp decr shift step)
  "one sample's step of an envelope at LEVEL with its COUNTER, by [PSXSPX]'s
   \"Envelope Operation\" -> the new level + 65536 * the new counter"
  (declare (type s32 level) (type u32 counter exp decr shift step))
  (let* ((st (if (= decr 1) (- step 8) (- 7 step)))
         (adsr-step (sext 32 (wrap 32 (* st (wrap 32 (ash 1 (logand (max 0 (- 11 shift)) 15)))))))
         (inc (ldb (byte 32 (logand (max 0 (- shift 11)) 31)) #x8000)))
    (declare (type s32 st adsr-step inc))
    (cond ((and (= exp 1) (= decr 0) (> level #x6000))
           (cond ((< shift 10) (setq adsr-step (ash adsr-step -2)))
                 ((>= shift 11) (setq inc (ash inc -2)))
                 (t (setq adsr-step (ash adsr-step -1) inc (ash inc -1)))))
          ((and (= exp 1) (= decr 1))
           (setq adsr-step (ash (* adsr-step level) -15))))
    (unless (and (= step 3) (= shift 31))
      (setq inc (max inc 1)))
    (let ((c (+ counter inc)))
      (if (not (logbitp 15 c))
          (+ (logand level #xFFFF) (* 65536 c))
          (let ((l (+ level adsr-step)))
            (setq l (if (= decr 0) (clamp16 l) (max l 0)))
            (+ (logand l #xFFFF) 0))))))

;; the law of an envelope line: ENV-STEP's packed answer put into LEVEL and COUNTER
(defmacro env-move (level counter exp decr shift step)
  (let ((r (gensym "R")))
    `(let ((,r (env-step ,level ,counter ,exp ,decr ,shift ,step)))
       (declare (type u64 ,r))
       (setf ,level (sext 16 (logand ,r #xFFFF)) ,counter (logand (ash ,r -16) #xFFFF)))))

(defun spu-volume-level (r)
  "a volume register: direct mode's level (bit 15 0: the value * 2); a sweep's target end (approximate)"
  (declare (type u16 r))
  (if (logbitp 15 r)
      (if (logbitp 13 r) 0 #x7FFF)
      (* 2 (sext 15 (logand r #x7FFF)))))

;;; ---- the voice -----------------------------------------------------------------------------

;; the noise generator, one a bank, by the chip's noise clock: its shift NSHIFT and its step NSTEP (4 to 7)
(defvoice spu-noise ()
  (:every (ldb (byte 32 (logand nshift 15)) #x20000) :less nstep (spuv-noise-timer b))
  (:choose (spuv-noise b)
    (t :noise (sext 16 (wrap 16 (+ (* (spuv-noise b) 2)
                                   (logxor (bit-at (spuv-noise b) 15) (bit-at (spuv-noise b) 12)
                                           (bit-at (spuv-noise b) 11) (bit-at (spuv-noise b) 10) 1)))))))

(defvoices spuv-noise-step (spu-noise) :args ((b spu-voices) (nshift u32) (nstep u32)))

(defun spuv-voice-silent-p (b v)
  "voice V has zero envelope and cannot become audible without key-on"
  (declare (type spu-voices b) (type u8 v))
  (let ((ph (aref (spuv-phase b) v)))
    (declare (type u8 ph))
    (and (= (aref (spuv-env b) v) 0) (or (= ph 0) (= ph 4)))))

(defun spuv-step (b v pitch modulated)
  "voice V's step this sample from its PITCH register: with MODULATED 1 (never voice 0), scaled by the output of the
   voice before"
  (declare (type spu-voices b) (type u8 v) (type u16 pitch) (type u32 modulated))
  (if (and (= modulated 1) (/= pitch 0))
      (logand (ash (* (sext 16 pitch) (+ (aref (spuv-out b) (- v 1)) #x8000)) -15) #xFFFF)
      pitch))

(defun spuv-gauss (b v)
  "voice V's four decoded samples at the pitch counter through the Gaussian table"
  (declare (type spu-voices b) (type u8 v))
  (let* ((c (aref (spuv-counter b) v)) (i (min 27 (ash c -12))) (g (bit-field c 4 8)) (o (+ (* 32 v) i))
         (buf (spuv-buf b)))
    (aud-gauss4 g (aref buf o) (aref buf (+ o 1)) (aref buf (+ o 2)) (aref buf (+ o 3)))))

;; (define-spu-voice NAME (B V) ...): the chips' voice, one of 24 of the bank B, its index V. Each chip gives its own:
;; PITCH and ADSR1 ADSR2 its registers, MODULATED and NOISE the voice's bit (0 or 1), AMPS the level's sides (the
;; output times them, >> 15), BLOCK-STEP MASK its block's step and address mask, FETCH what reads the next block, TAKEN
;; lines for what is done with the output as soon as it is there. SILENT, if a chip has it: the condition under which the
;; voice gives 0 with no envelope step and reads its blocks by FETCH-SILENT.
(defmacro define-spu-voice (name (b v) &key pitch modulated noise adsr1 adsr2 amps block-step mask fetch taken silent
                                         fetch-silent)
  (let ((out `(aref (spuv-out ,b) ,v)) (env `(aref (spuv-env ,b) ,v)) (ctr `(aref (spuv-envctr ,b) ,v))
        (ph `(aref (spuv-phase ,b) ,v)))
    `(defvoice ,name (,v 24)
       ,@(when silent `((:let (quiet u8 (if ,silent 1 0)))))
       ,@(when silent
           `((:branch (:while (= quiet 1)) (:set ,out 0))
             (:branch (:while (and (= quiet 1) (= ,ph 4))) (:set ,ph 0))))
       (:branch
        ,@(when silent '((:while (= quiet 0))))
        (:choose ,out
          ((= ,noise 1) :noise (ash (* (clamp16 (spuv-noise ,b)) ,env) -15))
          (t :sample (ash (* (clamp16 (spuv-gauss ,b ,v)) ,env) -15))))
       (:wave ,out ,@amps :shift -15)
       ,@taken
       ;; (a :let ends at the level's line, so what the envelope and the pitch need stands after it: nothing that
       ;; they read has moved)
       (:let (pitched u32 (spuv-step ,b ,v ,pitch ,modulated))
             ,@(when silent `((quiet u8 (if ,silent 1 0)))))
       (:branch
        ,@(when silent '((:while (= quiet 0))))
        (:let (a1 u16 ,adsr1) (a2 u16 ,adsr2))
        (:envelope ,ph
          (1 (env-move ,env ,ctr (bit-at a1 15) 0 (bit-field a1 10 5) (bit-field a1 8 2))
             :until (>= ,env #x7FFF) :next 2 :clear ,ctr)
          (2 (env-move ,env ,ctr 1 1 (bit-field a1 4 4) 0)
             :until (<= ,env (* (+ (logand a1 15) 1) #x800)) :next 3 :clear ,ctr)
          (3 (env-move ,env ,ctr (bit-at a2 15) (bit-at a2 14) (bit-field a2 8 5) (bit-field a2 6 2)))
          (4 (env-move ,env ,ctr (bit-at a2 5) 1 (bit-field a2 0 5) 0)
             :until (<= ,env 0) :next 0 :clear ,env)))
       ;; the pitch counter: past sample 28 the next block (a step is at most 4000h, so once a sample)
       (:while (/= pitched 0))
       (:every (ash 28 12) :by (min pitched #x4000) (aref (spuv-counter ,b) ,v))
       (:do (spuv-next-address ,b ,v ,block-step ,mask))
       (:do ,(if silent `(if (= quiet 1) ,fetch-silent ,fetch) fetch)))))

;;; ---- keys ----------------------------------------------------------------------------------

(defun spuv-key-on (b v start)
  "voice V keyed on at the chip's address START: attack from 0; the chip then gives its first block"
  (declare (type spu-voices b) (type u8 v) (type u32 start))
  (setf (aref (spuv-addr b) v) start
        (aref (spuv-repeat b) v) start
        (aref (spuv-counter b) v) 0 (aref (spuv-env b) v) 0 (aref (spuv-envctr b) v) 0 (aref (spuv-phase b) v) 1
        (aref (spuv-prev1 b) v) 0 (aref (spuv-prev2 b) v) 0)
  (dotimes (k 32) (setf (aref (spuv-buf b) (+ (* 32 v) k)) 0))
  (setf (spuv-endx b) (logand (spuv-endx b) (lognot (wrap 32 (ash 1 (logand v 31))))))
  nil)

(defun spuv-key-off (b v)
  "voice V keyed off: released, unless it is off"
  (declare (type spu-voices b) (type u8 v))
  (unless (= (aref (spuv-phase b) v) 0)
    (setf (aref (spuv-phase b) v) 4 (aref (spuv-envctr b) v) 0))
  nil)
