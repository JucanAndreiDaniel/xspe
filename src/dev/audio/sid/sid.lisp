;;;; sid.lisp - MOS 6581 / 8580 Sound Interface Device (SID) 3-voice synthesizer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared 3-voice analog/digital hybrid synth (C64, C128, CBM-II, MAX):
;;;;   - 3 voices (regs 00h..14h, 7 bytes each):
;;;;       +0/+1  16-bit frequency added to 24-bit phase accumulator each cycle
;;;;       +2/+3  12-bit pulse width
;;;;       +4     control: bit 0=Gate, 1=Sync, 2=RingMod, 3=Test,
;;;;                       4=Triangle, 5=Sawtooth, 6=Pulse, 7=Noise
;;;;       +5     Attack (7..4) / Decay (3..0)
;;;;       +6     Sustain (7..4) / Release (3..0)
;;;;   - 15h/16h  11-bit resonant filter cutoff (15h bits 2..0, 16h bits 7..0)
;;;;   - 17h      Filter resonance (7..4) + voice routing (0=V1, 1=V2, 2=V3, 3=Ext)
;;;;   - 18h      Master volume (3..0) + LP(4)/BP(5)/HP(6) + Voice 3 off (7)
;;;;   - 19h/1Ah  POTX / POTY paddle inputs (read-only)
;;;;   - 1Bh/1Ch  OSC3 (Voice 3 upper 8-bit wave) / ENV3 (Voice 3 8-bit ADSR)

(in-package :dev.audio.sid)

(declaim (type (simple-array u8 (32)) *sid-regs*)
         (type (simple-array u32 (3)) *sid-acc* *sid-lfsr*)
         (type (simple-array u16 (3)) *sid-wave* *sid-env-cnt* *sid-env-exp*)
         (type (simple-array u8 (3)) *sid-env* *sid-env-state* *sid-prev-bit19* *sid-msb-rise*)
         (type (simple-array u16 (16)) *sid-rate-period*)
         (type u8 *sid-potx* *sid-poty* *sid-osc3* *sid-env3*)
         (type s32 *sid-vlp* *sid-vbp* *sid-vhp* *sid-out*)
         (type u64 *sid-writes*))

;; Authentic MOS 6581/8580 ADSR LFSR rate periods (in ~1 MHz clock cycles)
(defparameter *sid-rate-period*
  (make-array 16 :element-type 'u16
              :initial-contents '(    9    32    63    95   149   220   267   313
                                    392   977  1954  3126  3907 11720 19532 31251)))

(defparameter *sid-regs* (make-array 32 :element-type 'u8 :initial-element 0))
(defparameter *sid-acc* (make-array 3 :element-type 'u32 :initial-element 0))
(defparameter *sid-lfsr* (make-array 3 :element-type 'u32 :initial-element #x7FFFF8))
(defparameter *sid-wave* (make-array 3 :element-type 'u16 :initial-element 0))
(defparameter *sid-env* (make-array 3 :element-type 'u8 :initial-element 0))
;; ADSR state: 0=Release/Idle, 1=Attack, 2=Decay/Sustain
(defparameter *sid-env-state* (make-array 3 :element-type 'u8 :initial-element 0))
(defparameter *sid-env-cnt* (make-array 3 :element-type 'u16 :initial-element 0))
(defparameter *sid-env-exp* (make-array 3 :element-type 'u16 :initial-element 0))
(defparameter *sid-prev-bit19* (make-array 3 :element-type 'u8 :initial-element 0))
(defparameter *sid-msb-rise* (make-array 3 :element-type 'u8 :initial-element 0))
(defparameter *sid-potx* #xFF)
(defparameter *sid-poty* #xFF)
(defparameter *sid-osc3* 0)
(defparameter *sid-env3* 0)
(defparameter *sid-vlp* 0)
(defparameter *sid-vbp* 0)
(defparameter *sid-vhp* 0)
(defparameter *sid-out* 0)
(defparameter *sid-writes* 0)

(defun sid-reset ()
  "reset all 3 SID voices, ADSR envelopes, noise LFSRs and state-variable filter"
  (dotimes (i 32) (setf (aref *sid-regs* i) 0))
  (dotimes (v 3)
    (setf (aref *sid-acc* v) 0
          (aref *sid-lfsr* v) #x7FFFF8
          (aref *sid-wave* v) 0
          (aref *sid-env* v) 0
          (aref *sid-env-state* v) 0
          (aref *sid-env-cnt* v) 0
          (aref *sid-env-exp* v) 0
          (aref *sid-prev-bit19* v) 0
          (aref *sid-msb-rise* v) 0))
  (setq *sid-potx* #xFF *sid-poty* #xFF *sid-osc3* 0 *sid-env3* 0
        *sid-vlp* 0 *sid-vbp* 0 *sid-vhp* 0 *sid-out* 0 *sid-writes* 0)
  nil)

(defun sid-set-pots (px py)
  (declare (type u8 px py))
  (setq *sid-potx* px *sid-poty* py)
  nil)

;; the registers: three voices of seven, then the filter and volume, all write only; the pots and voice 3's state read
(defdevice sid-reg :size #x20 :width 8)

(defmacro defsidvoicereg (name offset &rest options)
  `(defdevreg sid-reg ,name (,offset :count 3 :stride 7) :place (aref *sid-regs* (+ (* i 7) ,offset)) :access :wo ,@options))

(defsidvoicereg frequency-low   0)
(defsidvoicereg frequency-high  1)
(defsidvoicereg pulse-low       2)
(defsidvoicereg pulse-high      3)
;; bit 3 (test) holds the oscillator at 0; a change of bit 0 (gate) starts the attack or the release
(defsidvoicereg control         4
  :write ((when (logbitp 3 v)
            (setf (aref *sid-acc* i) 0))
          (cond
            ((and (logbitp 0 v) (not (logbitp 0 old)))
             (setf (aref *sid-env-state* i) 1))
            ((and (not (logbitp 0 v)) (logbitp 0 old))
             (setf (aref *sid-env-state* i) 0)))))
(defsidvoicereg attack-decay    5)
(defsidvoicereg sustain-release 6)
(defdevreg sid-reg cutoff-low  #x15 :place (aref *sid-regs* #x15) :access :wo)
(defdevreg sid-reg cutoff-high #x16 :place (aref *sid-regs* #x16) :access :wo)
(defdevreg sid-reg resonance   #x17 :place (aref *sid-regs* #x17) :access :wo)
(defdevreg sid-reg volume      #x18 :place (aref *sid-regs* #x18) :access :wo)
(defdevreg sid-reg pot-x       #x19 :place *sid-potx* :access :ro)
(defdevreg sid-reg pot-y       #x1A :place *sid-poty* :access :ro)
(defdevreg sid-reg oscillator3 #x1B :place *sid-osc3* :access :ro)
(defdevreg sid-reg envelope3   #x1C :place *sid-env3* :access :ro)
(define-device-access sid-reg)

(defun sid-write (reg v)
  "write byte V to SID register REG (00h..1Fh)"
  (declare (type u8 reg v))
  (setq *sid-writes* (+ *sid-writes* 1))
  (sid-reg-write reg v)
  nil)

(defun sid-read (reg)
  "read SID register REG (19h=POTX, 1Ah=POTY, 1Bh=OSC3, 1Ch=ENV3)"
  (declare (type u8 reg))
  (sid-reg-read reg))

(defun sid-exp-div (env)
  "SID exponential decay/release counter threshold for envelope level ENV"
  (declare (type u8 env))
  (cond
    ((<= env #x06) 30)
    ((<= env #x0E) 16)
    ((<= env #x1A)  8)
    ((<= env #x36)  4)
    ((<= env #x5D)  2)
    (t 1)))

;;; ---- the voices' oscillators and envelopes ----------------------------------------------------------------

(defvoice sid-osc (v 3)                 ; a 24-bit phase; the noise's LFSR is shifted when its bit 19 rises
  (:let (ctrl u8 (aref *sid-regs* (+ (* v 7) 4))) (old u32 (aref *sid-acc* v)))
  (:add (aref *sid-acc* v) (logior (aref *sid-regs* (* v 7)) (ash (aref *sid-regs* (+ (* v 7) 1)) 8)) 24)
  (:branch (:while (logbitp 3 ctrl)) (:set (aref *sid-acc* v) 0))       ; test
  (:set (aref *sid-msb-rise* v) (if (and (not (logbitp 23 old)) (logbitp 23 (aref *sid-acc* v))) 1 0))
  (:let (b19 u8 (logand (ash (aref *sid-acc* v) -19) 1)) (prev u8 (aref *sid-prev-bit19* v)))
  (:set (aref *sid-prev-bit19* v) b19)
  (:while (and (= prev 0) (= b19 1)))
  (:shift (aref *sid-lfsr* v) :left 23
          (logand (logxor (ash (aref *sid-lfsr* v) -22) (ash (aref *sid-lfsr* v) -17)) 1))
  (:branch (:while (= (aref *sid-lfsr* v) 0)) (:set (aref *sid-lfsr* v) #x7FFFF8)))

(defvoice sid-sync (v 3)                ; hard sync, after every phase has moved: V0 <- V2, V1 <- V0, V2 <- V1
  (:while (and (logbitp 1 (aref *sid-regs* (+ (* v 7) 4))) (= (aref *sid-msb-rise* (if (= v 0) 2 (- v 1))) 1)))
  (:set (aref *sid-acc* v) 0))

(defvoice sid-envelope (v 3)            ; states: 1 attack, 2 decay and sustain, 0 release
  (:let (st u8 (aref *sid-env-state* v))
        (ad u8 (aref *sid-regs* (+ (* v 7) 5)))
        (sr u8 (aref *sid-regs* (+ (* v 7) 6))))
  (:every (aref *sid-rate-period*
                (case st (1 (logand (ash ad -4) #x0F)) (2 (logand ad #x0F)) (t (logand sr #x0F))))
          :up (aref *sid-env-cnt* v))
  (:let (e u8 (aref *sid-env* v)))
  (:branch (:while (= st 1))            ; the attack, linear to 255
           (:branch (:while (= e 255)) (:set (aref *sid-env-state* v) 2))
           (:branch (:while (< e 255))
                    (:set (aref *sid-env* v) (+ e 1))
                    (:branch (:while (= e 254)) (:set (aref *sid-env-state* v) 2))))
  ;; down to the sustain level (its nibble * 17) or, released, to 0, slower as the level falls
  (:while (and (/= st 1) (> e (if (= st 2) (* (logand (ash sr -4) #x0F) 17) 0))))
  (:every (sid-exp-div e) :up (aref *sid-env-exp* v))
  (:set (aref *sid-env* v) (- e 1)))

;;; ---- the waves, the filter and the volume ----------------------------------------------------------------

(defmacro sid-noise (sr &rest taps)
  "the 12-bit noise: the bits TAPS of the shift register SR from the top one down, the rest 0"
  `(logior ,@(loop for tap in taps for bit downfrom 11 collect `(ash (bit-at ,sr ,tap) ,bit))))

(defvoice sid-wave (v 3)                ; the waves that are on drive one 12-bit DAC; the envelope is its reference
  (:let (ctrl u8 (aref *sid-regs* (+ (* v 7) 4))) (acc u32 (aref *sid-acc* v))
        (pw u16 (logior (aref *sid-regs* (+ (* v 7) 2)) (ash (logand (aref *sid-regs* (+ (* v 7) 3)) #x0F) 8)))
        (route u8 (aref *sid-regs* #x17)) (mode u8 (aref *sid-regs* #x18)))
  (:let (top u16 (ash acc -12))         ; ring modulation: the triangle folds by the top bit of the voice before, too
        (fold u32 (if (logbitp 2 ctrl) (logxor acc (aref *sid-acc* (if (= v 0) 2 (- v 1)))) acc)))
  (:and (aref *sid-wave* v)
        ((logbitp 4 ctrl) :ramp (logand (ash (if (logbitp 23 fold) (logxor top #xFFF) top) 1) #xFFF))
        ((logbitp 5 ctrl) :wave top)
        ((logbitp 6 ctrl) :square (if (or (logbitp 3 ctrl) (>= top pw)) #xFFF 0))
        ((logbitp 7 ctrl) :noise (sid-noise (aref *sid-lfsr* v) 22 20 16 13 11 7 4 2)))
  (:let (out s32 (ash (* (- (the s32 (aref *sid-wave* v)) 2048) (the s32 (aref *sid-env* v))) -8)))
  (:branch (:while (= v 2))
           (:set *sid-osc3* (logand (ash (aref *sid-wave* v) -4) #xFF))
           (:set *sid-env3* (aref *sid-env* v)))
  (:branch (:while (logbitp v route)) (:send filtered out))
  (:branch (:while (not (logbitp v route)))
           (:while (not (and (= v 2) (logbitp 7 mode))))        ; 3OFF: direct path alone (reg 24 bit 7)
           (:send direct out)))

;; MOS 6581 mixer DC bias: -0xfff * 0xff / 18 >> 8 = -227 (reSID 0.16 filter.cc's
;; -0xfff * 0xff / 18 >> 7 scaled to our >> 8 voice output), so writes to D418h master
;; volume produce audible samples even with all three voices silent.
(defconstant +sid-mixer-dc+ -227)

(defvoice sid-filter ()                 ; two integrators: their input is the high pass, between them stands the band pass
  (:let (mode u8 (aref *sid-regs* #x18))
        (f s32 (+ 8 (ash (logior (logand (aref *sid-regs* #x15) 7) (ash (aref *sid-regs* #x16) 3)) -2)))    ; Q12: 8 to 519
        (q s32 (- 256 (* (ash (aref *sid-regs* #x17) -4) 13))))         ; the damping, Q8
  (:set *sid-vhp* (- filtered *sid-vlp* (ash (* *sid-vbp* q) -8)))
  (:let (band s32 (+ *sid-vbp* (ash (* f *sid-vhp*) -12))))
  (:set *sid-vbp* (sats 16 band))
  (:set *sid-vlp* (sats 16 (+ *sid-vlp* (ash (* f band) -12))))
  (:branch (:while (logbitp 4 mode)) (:send direct *sid-vlp*))
  (:branch (:while (logbitp 5 mode)) (:send direct *sid-vbp*))
  (:branch (:while (logbitp 6 mode)) (:send direct *sid-vhp*))
  (:set *sid-out* (sats 16 (ash (* (+ direct +sid-mixer-dc+) (the s32 (logand mode #x0F))) -4)))
  (:level *sid-out*))

(defsoundchip sid :divider 1 :reset (sid-reset) :step (sid-step) :out ((sid-sample))
  :voices (sid-osc sid-sync sid-envelope sid-wave sid-filter))

(defun sid-step-n (n)
  (declare (type u32 n))
  (dotimes (i n) (sid-step))
  nil)
