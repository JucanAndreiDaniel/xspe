;;;; ym.lisp - the Mega Drive's YM2612: status register, timers A and B, 6-channel 4-op FM synthesis,
;;;;           Channel 3 special mode, LFO (AM/PM), SSG-EG, DAC and 48 kHz stereo mixer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [GENSOFT] "Sound", [NEMESIS-YM2612], [SPRITESMIND] YM2612 hardware notes:
;;;; the YM2612 sits at A04000h-A04003h (Z80 4000h-4003h): address and data
;;;; ports for Part I (channels 0-2, global regs 22h-2Bh) and Part II
;;;; (channels 3-5).
;;;;
;;;; Timers A and B: one YM2612 FM sample is 144 of its clocks (1008 master
;;;; clocks); Timer A overflows every (1024 - N) x 1008 master clocks,
;;;; Timer B every (256 - N) x 16 x 1008 master clocks.
;;;;
;;;; Phase generator: 20-bit accumulator per operator, base frequency
;;;; ((fnum << block) >> 1) with 5-bit keycode, DT1 detune (4 x 32 table),
;;;; LFO PM modulation, and MUL (0 -> 0.5x, 1..15 -> 1..15x). Channel 3
;;;; (index 2) supports per-operator frequencies in regs A8h-AEh when reg 27h
;;;; bits 7-6 are non-zero.
;;;;
;;;; Envelope generator: clocked every 3 FM samples with a 12-bit counter,
;;;; rate-shift divider, 64 x 8 attenuation increment pattern table, KSR from
;;;; keycode and RS, exponential attack (~eg * inc >> 4), linear decay /
;;;; sustain / release, and SSG-EG (90h).
;;;;
;;;; Modulation & mixer: 14-bit signed operator outputs (-8191..+8191),
;;;; phase modulation input (mod >> 1), op0 feedback ((fb0 + fb1) >> (10-fb)),
;;;; all 8 FM algorithms, L/R panning, LFO AM (22h/B4h/60h), Channel 6 DAC
;;;; (2Ah/2Bh), and 48 kHz stereo mixing with the SN76489 PSG (psg.lisp).

(in-package :sys.md)

(defconstant +ym-sample-clocks+ 1008)   ; master clocks per YM2612 FM sample (144 * 7)

;; Compile-time sine (1024 entries, 14-bit signed -8191..+8191) and exp attenuation tables (1024 entries, 0..4096)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun make-ym-sin-list ()
    (loop for i below 1024
          collect (round (* 8191.0d0 (sin (/ (* 6.283185307179586d0 i) 1024.0d0))))))
  (defun make-ym-exp-list ()
    (loop for i below 1024
          collect (if (>= i 1000) 0 (round (* 4096.0d0 (expt 2.0d0 (/ (- i) 64.0d0)))))))
  ;; Exact Nemesis/YM2612 64 x 8 EG attenuation increment table (flattened to 512 entries)
  (defun make-ym-eg-inc-list ()
    (let ((rows '((0 0 0 0 0 0 0 0)       ; 0..1: silent/stopped
                  (0 1 0 1 0 1 0 1)       ; q=0
                  (0 1 0 1 1 1 0 1)       ; q=1
                  (0 1 1 1 0 1 1 1)       ; q=2
                  (0 1 1 1 1 1 1 1)       ; q=3
                  (1 1 1 1 1 1 1 1)       ; 48
                  (1 1 1 2 1 1 1 2)       ; 49
                  (1 2 1 2 1 2 1 2)       ; 50
                  (1 2 2 2 1 2 2 2)       ; 51
                  (2 2 2 2 2 2 2 2)       ; 52
                  (2 2 2 4 2 2 2 4)       ; 53
                  (2 4 2 4 2 4 2 4)       ; 54
                  (2 4 4 4 2 4 4 4)       ; 55
                  (4 4 4 4 4 4 4 4)       ; 56
                  (4 4 4 8 4 4 4 8)       ; 57
                  (4 8 4 8 4 8 4 8)       ; 58
                  (4 8 8 8 4 8 8 8)       ; 59
                  (8 8 8 8 8 8 8 8))))    ; 60..63
      (loop for r below 64
            append (cond ((< r 2) (nth 0 rows))
                         ((< r 4) (nth 1 rows))
                         ((< r 48) (nth (+ 1 (logand r 3)) rows))
                         ((< r 60) (nth (+ 5 (- r 48)) rows))
                         (t (nth 17 rows)))))))

(defmacro define-ym-tables ()
  `(progn
     (declaim (type (simple-array (signed-byte 16) (1024)) *ym-sin*)
              (type (simple-array (unsigned-byte 16) (1024)) *ym-exp*)
              (type (simple-array (unsigned-byte 8) (512)) *ym-eg-inc*))
     (defparameter *ym-sin*
       (make-array 1024 :element-type '(signed-byte 16) :initial-contents ',(make-ym-sin-list)))
     (defparameter *ym-exp*
       (make-array 1024 :element-type '(unsigned-byte 16) :initial-contents ',(make-ym-exp-list)))
     (defparameter *ym-eg-inc*
       (make-array 512 :element-type '(unsigned-byte 8) :initial-contents ',(make-ym-eg-inc-list)))))

(define-ym-tables)

;; Keycode low 2 bits from top 4 bits of 11-bit F-number [NEMESIS-YM2612]
(declaim (type (simple-array (unsigned-byte 8) (16)) *ym-kc-tab*)
         (type (simple-array (unsigned-byte 8) (128)) *ym-dt-tab*)
         (type (simple-array (unsigned-byte 8) (8)) *ym-lfo-div*)
         (type (simple-array (unsigned-byte 8) (64)) *ym-pm-tab*))

(defparameter *ym-kc-tab*
  (make-array 16 :element-type '(unsigned-byte 8)
              :initial-contents '(0 0 0 0 0 0 0 1 2 3 3 3 3 3 3 3)))

;; DT1 detune magnitude table (4 rows x 32 keycodes) [NEMESIS-YM2612]
(defparameter *ym-dt-tab*
  (make-array 128 :element-type '(unsigned-byte 8)
              :initial-contents
              '(0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
                0 0 0 0 1 1 1 1 1 1 1 1 2 2 2 2 2 3 3 3 3 4 4 4 5 5 6 6 7 8 8 8
                1 1 1 1 2 2 2 2 2 3 3 3 4 4 4 5 5 6 6 7 8 8 9 10 11 12 13 14 16 16 16 16
                2 2 2 2 2 3 3 3 4 4 4 5 5 6 6 7 8 8 9 10 11 12 13 14 16 17 19 20 22 22 22 22)))

;; LFO divider periods in FM samples (reg 22h bits 2..0) [NEMESIS-YM2612]
(defparameter *ym-lfo-div*
  (make-array 8 :element-type '(unsigned-byte 8)
              :initial-contents '(108 77 71 67 62 44 8 5)))

;; LFO PM quarter-wave table (8 FMS values x 8 phase steps) [NEMESIS-YM2612]
(defparameter *ym-pm-tab*
  (make-array 64 :element-type '(unsigned-byte 8)
              :initial-contents
              '(0 0 0 0 0 0 0 0
                0 0 0 0 1 1 1 1
                0 0 0 1 1 1 2 2
                0 0 1 1 2 2 3 3
                0 0 1 2 2 2 3 4
                0 0 2 3 4 4 5 6
                0 0 4 6 8 8 10 12
                0 0 8 12 16 16 20 24)))

(declaim (type (simple-array (unsigned-byte 8) (512)) *ym-reg*)
         (type u16 *ym-addr* *ym-eg-cnt*)
         (type u8 *ym-status* *ym-ctl* *ym-dac* *ym-dac-on* *audio-on*
               *ym-eg-div* *ym-eg-tick* *ym-lfo-on* *ym-lfo-freq* *ym-lfo-sub* *ym-lfo-cnt*)
         (type u64 *ym-a-next* *ym-b-next* *aud-master* *aud-acc* *ym-clk-acc* *psg-clk-acc*)
         ;; Per-channel (6 channels)
         (type (simple-array (unsigned-byte 16) (6)) *ym-fnum*)
         (type (simple-array (unsigned-byte 8) (6)) *ym-blk* *ym-fnum-hi* *ym-alg* *ym-fb* *ym-pan* *ym-ams* *ym-fms*)
         (type (simple-array (signed-byte 16) (6)) *ym-fb0* *ym-fb1*)
         ;; Channel 3 special mode per-operator frequencies (slots 0=S1, 1=S2, 2=S3; S4 uses ch 2)
         (type (simple-array (unsigned-byte 16) (3)) *ym-ch3-fnum*)
         (type (simple-array (unsigned-byte 8) (3)) *ym-ch3-blk* *ym-ch3-hi*)
         ;; Per-operator (24 operators: ch*4 + op, op 0..3 = S1, S2, S3, S4)
         (type (simple-array (unsigned-byte 32) (24)) *ym-phase*)
         (type (simple-array (unsigned-byte 16) (24)) *ym-eg*)
         (type (simple-array (unsigned-byte 8) (24))
               *ym-eg-state* *ym-dt* *ym-mul* *ym-tl* *ym-rs* *ym-ar* *ym-am* *ym-d1r* *ym-d2r* *ym-d1l* *ym-rr*
               *ym-ssg* *ym-ssg-inv*)
         (type s32 *ym-out-l* *ym-out-r*))

(defparameter *ym-reg* (make-array 512 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-addr* 0)
(defparameter *ym-status* 0)
(defparameter *ym-ctl* 0)
(defparameter *ym-a-next* 0)
(defparameter *ym-b-next* 0)
(defparameter *ym-dac* #x80)
(defparameter *ym-dac-on* 0)
(defparameter *audio-on* 1)
(defparameter *aud-master* 0)
(defparameter *aud-acc* 0)
(defparameter *ym-clk-acc* 0)
(defparameter *psg-clk-acc* 0)
(defparameter *ym-eg-div* 0)
(defparameter *ym-eg-cnt* 0)
(defparameter *ym-eg-tick* 0)
(defparameter *ym-lfo-on* 0)
(defparameter *ym-lfo-freq* 0)
(defparameter *ym-lfo-sub* 0)
(defparameter *ym-lfo-cnt* 0)
(defparameter *ym-out-l* 0)
(defparameter *ym-out-r* 0)

(defparameter *ym-fnum* (make-array 6 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *ym-blk* (make-array 6 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-fnum-hi* (make-array 6 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-alg* (make-array 6 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-fb* (make-array 6 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-pan* (make-array 6 :element-type '(unsigned-byte 8) :initial-element 3))
(defparameter *ym-ams* (make-array 6 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-fms* (make-array 6 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-fb0* (make-array 6 :element-type '(signed-byte 16) :initial-element 0))
(defparameter *ym-fb1* (make-array 6 :element-type '(signed-byte 16) :initial-element 0))

(defparameter *ym-ch3-fnum* (make-array 3 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *ym-ch3-blk* (make-array 3 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-ch3-hi* (make-array 3 :element-type '(unsigned-byte 8) :initial-element 0))

(defparameter *ym-phase* (make-array 24 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *ym-eg* (make-array 24 :element-type '(unsigned-byte 16) :initial-element 1023))
(defparameter *ym-eg-state* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 3))
(defparameter *ym-dt* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-mul* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-tl* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 127))
(defparameter *ym-rs* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-ar* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-am* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-d1r* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-d2r* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-d1l* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-rr* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-ssg* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *ym-ssg-inv* (make-array 24 :element-type '(unsigned-byte 8) :initial-element 0))

;;; ---- timers A and B -------------------------------------------------------------------------------

(defun ym-a-period ()
  (* (- 1024 (logior (ash (aref *ym-reg* #x24) 2) (logand (aref *ym-reg* #x25) 3))) +ym-sample-clocks+))

(defun ym-b-period ()
  (* (- 256 (aref *ym-reg* #x26)) 16 +ym-sample-clocks+))

(defun ym-catch-up ()
  "the running timers' overflows up to now: their flags (when enabled) and their next overflow"
  (when (and (logbitp 0 *ym-ctl*) (>= *now* *ym-a-next*))
    (let ((p (ym-a-period)))
      (declare (type u64 p))
      (setq *ym-a-next* (+ *ym-a-next* (* p (+ (floor (- *now* *ym-a-next*) p) 1))))
      (when (logbitp 2 *ym-ctl*) (setq *ym-status* (logior *ym-status* 1)))))
  (when (and (logbitp 1 *ym-ctl*) (>= *now* *ym-b-next*))
    (let ((p (ym-b-period)))
      (declare (type u64 p))
      (setq *ym-b-next* (+ *ym-b-next* (* p (+ (floor (- *now* *ym-b-next*) p) 1))))
      (when (logbitp 3 *ym-ctl*) (setq *ym-status* (logior *ym-status* 2)))))
  nil)

(defun ym-ctl-write (v)
  "register 27h: timers A/B control and Channel 3 mode (bits 7-6)"
  (declare (type u8 v))
  (ym-catch-up)
  (when (and (logbitp 0 v) (not (logbitp 0 *ym-ctl*))) (setq *ym-a-next* (+ *now* (ym-a-period))))
  (when (and (logbitp 1 v) (not (logbitp 1 *ym-ctl*))) (setq *ym-b-next* (+ *now* (ym-b-period))))
  (when (logbitp 4 v) (setq *ym-status* (logand *ym-status* 2)))
  (when (logbitp 5 v) (setq *ym-status* (logand *ym-status* 1)))
  (setq *ym-ctl* (logand v #xCF))
  nil)

;;; ---- keycode, phase increment, LFO, envelope generator -------------------------------------------

(defun ym-op-fnum (ch op)
  "11-bit F-number for channel CH, operator OP (handles Channel 3 special mode)"
  (declare (type u8 ch op))
  (if (and (= ch 2) (/= (logand *ym-ctl* #xC0) 0) (< op 3))
      (aref *ym-ch3-fnum* op)
      (aref *ym-fnum* ch)))

(defun ym-op-blk (ch op)
  "3-bit block for channel CH, operator OP (handles Channel 3 special mode)"
  (declare (type u8 ch op))
  (if (and (= ch 2) (/= (logand *ym-ctl* #xC0) 0) (< op 3))
      (aref *ym-ch3-blk* op)
      (aref *ym-blk* ch)))

(defun ym-keycode (fnum blk)
  "5-bit YM2612 keycode from 11-bit F-number and 3-bit block [NEMESIS-YM2612]"
  (declare (type u16 fnum) (type u8 blk))
  (logior (ash blk 2) (aref *ym-kc-tab* (logand (ash fnum -7) #xF))))

(defun ym-lfo-pm-delta (fnum fms)
  "signed F-number delta from LFO PM [NEMESIS-YM2612]"
  (declare (type u16 fnum) (type u8 fms))
  (if (or (= *ym-lfo-on* 0) (= fms 0))
      0
      (let* ((step (logand (ash *ym-lfo-cnt* -2) #x1F))
             (q (logand step 7))
             (idx (if (logbitp 3 step) (- 7 q) q))
             (mag (aref *ym-pm-tab* (logior (ash fms 3) idx)))
             (delta (ash (* (ash fnum -4) mag) -5)))
        (declare (type u8 step q idx mag) (type s32 delta))
        (if (logbitp 4 step) (- delta) delta))))

(defun ym-phase-inc (ch op)
  "20-bit phase increment for channel CH, operator OP: ((fnum << blk) >> 1) +- DT1, then * MUL"
  (declare (type u8 ch op))
  (let* ((idx (+ (* ch 4) op))
         (fnum0 (ym-op-fnum ch op))
         (blk (ym-op-blk ch op))
         (fnum (logand (+ fnum0 (ym-lfo-pm-delta fnum0 (aref *ym-fms* ch))) #x7FF))
         (kc (ym-keycode fnum blk))
         (base (ash (ash fnum blk) -1))
         (dt (aref *ym-dt* idx))
         (dt-mag (aref *ym-dt-tab* (logior (ash (logand dt 3) 5) kc)))
         (freq (logand (if (logbitp 2 dt) (- base dt-mag) (+ base dt-mag)) #x1FFFF))
         (mul (aref *ym-mul* idx)))
    (declare (type u8 idx blk kc dt dt-mag mul) (type u16 fnum0 fnum) (type u32 base freq))
    (if (= mul 0)
        (ash freq -1)
        (logand (* freq mul) #xFFFFF))))

(defun ym-key-on (v)
  "register 28h: key on/off for channel V&7, operator mask bits 7..4 (S4..S1)"
  (declare (type u8 v))
  (let ((c (logand v 3)))
    (declare (type u8 c))
    (when (< c 3)
      (let ((ch (+ c (if (logbitp 2 v) 3 0))))
        (declare (type u8 ch))
        (dotimes (op 4)
          (let ((idx (+ (* ch 4) op))
                (on (logbitp (+ 4 op) v)))
            (declare (type u8 idx))
            (if on
                (when (= (aref *ym-eg-state* idx) 3)
                  (let* ((kc (ym-keycode (ym-op-fnum ch op) (ym-op-blk ch op)))
                         (ksr (ash kc (- (aref *ym-rs* idx) 3)))
                         (ar (aref *ym-ar* idx))
                         (eff (if (= ar 0) 0 (min 63 (+ (* ar 2) ksr)))))
                    (declare (type u8 kc ksr ar eff))
                    (setf (aref *ym-phase* idx) 0
                          (aref *ym-ssg-inv* idx) 0)
                    (if (>= eff 62)
                        (setf (aref *ym-eg* idx) 0 (aref *ym-eg-state* idx) 1)
                        (setf (aref *ym-eg-state* idx) 0))))
                (progn
                  ;; Key-off: if SSG-EG was inverted, un-invert attenuation before release
                  (when (and (logbitp 3 (aref *ym-ssg* idx)) (= (aref *ym-ssg-inv* idx) 1))
                    (setf (aref *ym-eg* idx) (logand (- #x200 (aref *ym-eg* idx)) #x3FF)
                          (aref *ym-ssg-inv* idx) 0))
                  (setf (aref *ym-eg-state* idx) 3))))))))
  nil)

;;; ---- the registers -------------------------------------------------------------------------------

;; two parts of 256 registers, part II from 100h; *YM-REG* keeps every byte written, declared or not
(defdevice ym-reg :size #x200 :width 8 :rest-write ((setf (aref *ym-reg* off) v)))

(defmacro defymreg (name offset &rest write)
  "a register of part I alone"
  `(defdevreg ym-reg ,name ,offset :place (aref *ym-reg* ,offset) :write ,write))

(defymreg lfo #x22
  (setq *ym-lfo-on* (if (logbitp 3 v) 1 0) *ym-lfo-freq* (logand v 7))
  (when (= *ym-lfo-on* 0) (setq *ym-lfo-sub* 0 *ym-lfo-cnt* 0)))
(defymreg control #x27 (ym-ctl-write v))
(defymreg key     #x28 (ym-key-on v))
(defymreg dac     #x2A (setq *ym-dac* v))
(defymreg dac-on  #x2B (setq *ym-dac-on* (if (logbitp 7 v) 1 0)))

(defmacro defymop (name base &rest write)
  "an operator's register: three channels (I0) of four slots (I1) in each part (I2), IDX the operator"
  `(defdevreg ym-reg ,name (,base :count (3 4 2) :stride (1 4 #x100))
     :place (aref *ym-reg* (+ ,base i0 (* 4 i1) (* #x100 i2)))
     ;; the slots' order: +0 = S1, +4 = S3, +8 = S2, +12 = S4
     :write ((let ((idx (+ (* (+ i0 (* i2 3)) 4) (case i1 (0 0) (1 2) (2 1) (t 3)))))
               (declare (type u8 idx))
               ,@write))))

(defymop detune-multiple #x30 (setf (aref *ym-dt* idx) (logand (ash v -4) 7)
                                    (aref *ym-mul* idx) (logand v #x0F)))
(defymop total-level     #x40 (setf (aref *ym-tl* idx) (logand v #x7F)))
(defymop scale-attack    #x50 (setf (aref *ym-rs* idx) (logand (ash v -6) 3)
                                    (aref *ym-ar* idx) (logand v #x1F)))
(defymop am-decay        #x60 (setf (aref *ym-am* idx) (ash v -7)
                                    (aref *ym-d1r* idx) (logand v #x1F)))
(defymop sustain-rate    #x70 (setf (aref *ym-d2r* idx) (logand v #x1F)))
(defymop level-release   #x80 (let ((sl (ash v -4)))
                                (declare (type u8 sl))
                                (setf (aref *ym-d1l* idx) (if (= sl 15) 31 sl)
                                      (aref *ym-rr* idx) (logand v #x0F))))
(defymop ssg-eg          #x90 (setf (aref *ym-ssg* idx) (logand v #x0F)))

(defmacro defymch (name base &rest write)
  "a channel's register: three channels (I0) in each part (I1), CH the channel"
  `(defdevreg ym-reg ,name (,base :count (3 2) :stride (1 #x100))
     :place (aref *ym-reg* (+ ,base i0 (* #x100 i1)))
     :write ((let ((ch (+ i0 (* 3 i1))))
               (declare (type u8 ch))
               ,@write))))

;; the high byte (block and bits 10..8) waits for the low byte's write
(defymch frequency-low  #xA0 (let ((hi (aref *ym-fnum-hi* ch)))
                               (declare (type u8 hi))
                               (setf (aref *ym-fnum* ch) (logior v (ash (logand hi 7) 8))
                                     (aref *ym-blk* ch) (logand (ash hi -3) 7))))
(defymch frequency-high #xA4 (setf (aref *ym-fnum-hi* ch) v))
(defymch feedback       #xB0 (setf (aref *ym-alg* ch) (logand v 7)
                                   (aref *ym-fb* ch) (logand (ash v -3) 7)))
(defymch panning        #xB4 (setf (aref *ym-pan* ch) (ash v -6)
                                   (aref *ym-ams* ch) (logand (ash v -4) 3)
                                   (aref *ym-fms* ch) (logand v 7)))

(defmacro defymch3 (name base &rest write)
  "channel 3's own frequencies, part I alone: A8h/ACh = S3 (2), A9h/ADh = S1 (0), AAh/AEh = S2 (1), SLOT the operator"
  `(defdevreg ym-reg ,name (,base :count 3)
     :place (aref *ym-reg* (+ ,base i))
     :write ((let ((slot (case i (0 2) (1 0) (t 1))))
               (declare (type u8 slot))
               ,@write))))

(defymch3 ch3-frequency-low  #xA8 (let ((hi (aref *ym-ch3-hi* slot)))
                                    (declare (type u8 hi))
                                    (setf (aref *ym-ch3-fnum* slot) (logior v (ash (logand hi 7) 8))
                                          (aref *ym-ch3-blk* slot) (logand (ash hi -3) 7))))
(defymch3 ch3-frequency-high #xAC (setf (aref *ym-ch3-hi* slot) v))
(define-device-access ym-reg)

(defun ym-eg-step-inc (eff)
  "attenuation increment for effective rate EFF (0..63) at current 12-bit *YM-EG-CNT* [NEMESIS-YM2612]"
  (declare (type u8 eff))
  (if (< eff 2)
      0
      (let* ((q (ash eff -2))
             (shift (if (>= q 11) 0 (- 11 q)))
             (mask (- (ash 1 shift) 1)))
        (declare (type u8 q shift) (type u16 mask))
        (if (= (logand *ym-eg-cnt* mask) 0)
            (aref *ym-eg-inc* (logior (ash eff 3) (logand (ash *ym-eg-cnt* (- shift)) 7)))
            0))))

(defun ym-step-eg (idx ar d1r d2r d1l rr)
  "advance operator IDX's envelope generator using 12-bit *YM-EG-CNT*, KSR and SSG-EG"
  (declare (type u8 idx ar d1r d2r d1l rr))
  (let* ((ch (ash idx -2))
         (op (logand idx 3))
         (st (aref *ym-eg-state* idx))
         (eg (aref *ym-eg* idx))
         (kc (ym-keycode (ym-op-fnum ch op) (ym-op-blk ch op)))
         (ksr (ash kc (- (aref *ym-rs* idx) 3)))
         (ssg (aref *ym-ssg* idx)))
    (declare (type u8 ch op st kc ksr ssg) (type u16 eg))
    ;; SSG-EG update on crossing 0x200 during Decay/Sustain
    (when (and (logbitp 3 ssg) (/= st 0) (/= st 3) (>= eg #x200))
      (if (logbitp 0 ssg)                                   ; Hold
          (progn
            (when (logbitp 1 ssg) (setf (aref *ym-ssg-inv* idx) 1))
            (setf (aref *ym-eg* idx) #x3FF)
            (return-from ym-step-eg nil))
          (progn
            (if (logbitp 1 ssg)                             ; Alternate
                (setf (aref *ym-ssg-inv* idx) (logxor (aref *ym-ssg-inv* idx) 1))
                (setf (aref *ym-phase* idx) 0))
            (if (>= (if (= ar 0) 0 (min 63 (+ (* ar 2) ksr))) 62)
                (setf (aref *ym-eg* idx) 0 (aref *ym-eg-state* idx) 1 eg 0 st 1)
                (setf (aref *ym-eg-state* idx) 0 st 0)))))
    (case st
      (0 (let* ((eff (if (= ar 0) 0 (min 63 (+ (* ar 2) ksr))))
                (inc (ym-eg-step-inc eff)))
           (declare (type u8 eff inc))
           (when (> inc 0)
             ;; Hardware attack curve: eg += (~eg * inc) >> 4
             (let ((delta (ash (+ (* (+ eg 1) inc) 15) -4)))
               (declare (type u32 delta))
               (if (<= eg delta)
                   (setf (aref *ym-eg* idx) 0 (aref *ym-eg-state* idx) 1)
                   (setf (aref *ym-eg* idx) (- eg delta)))))))
      (1 (let* ((eff (if (= d1r 0) 0 (min 63 (+ (* d1r 2) ksr))))
                (inc (ym-eg-step-inc eff))
                (step (if (logbitp 3 ssg) (ash inc 2) inc))
                (sl (ash d1l 5))
                (next (min 1023 (+ eg step))))
           (declare (type u8 eff inc step) (type u16 sl next))
           (setf (aref *ym-eg* idx) next)
           (when (>= next sl) (setf (aref *ym-eg-state* idx) 2))))
      (2 (let* ((eff (if (= d2r 0) 0 (min 63 (+ (* d2r 2) ksr))))
                (inc (ym-eg-step-inc eff))
                (step (if (logbitp 3 ssg) (ash inc 2) inc)))
           (declare (type u8 eff inc step))
           (setf (aref *ym-eg* idx) (min 1023 (+ eg step)))))
      (t (let* ((eff (min 63 (+ (* rr 4) 2 ksr)))
                (inc (ym-eg-step-inc eff)))
           (declare (type u8 eff inc))
           (setf (aref *ym-eg* idx) (min 1023 (+ eg inc)))))))
  nil)

(defun ym-lfo-am ()
  "current LFO AM triangle value (0..126) [NEMESIS-YM2612]"
  (if (= *ym-lfo-on* 0)
      0
      (if (< *ym-lfo-cnt* 64) (ash *ym-lfo-cnt* 1) (ash (- 127 *ym-lfo-cnt*) 1))))

;;; ---- the operator, as DEFFM asks for it --------------------------------------------------------------------------

(defun ym-op-level (ch op)
  "operator (CH, OP)'s attenuation as heard: inverted while SSG-EG says so"
  (declare (type u8 ch op))
  (let* ((idx (+ (* ch 4) op))
         (eg0 (aref *ym-eg* idx))
         (ssg (aref *ym-ssg* idx))
         (inv (if (logbitp 3 ssg) (logxor (aref *ym-ssg-inv* idx) (logand (ash ssg -2) 1)) 0)))
    (declare (type u8 idx ssg inv) (type u16 eg0))
    (if (= inv 1) (logand (- #x200 eg0) #x3FF) eg0)))

(defun ym-op-am (ch op)
  "what the LFO's AM adds to operator (CH, OP)'s attenuation"
  (declare (type u8 ch op))
  (if (= (aref *ym-am* (+ (* ch 4) op)) 1)
      (let ((am-raw (ym-lfo-am)))
        (declare (type u8 am-raw))
        (case (aref *ym-ams* ch) (1 (ash am-raw -3)) (2 (ash am-raw -1)) (3 am-raw) (t 0)))
      0))

(defun ym-wave (ph att silent)
  "the sine at 10-bit phase PH, attenuated: 14-bit signed (-8191..+8191)"
  (declare (type u16 ph att silent))
  (if (>= att silent)
      0
      (let ((v (aref *ym-sin* ph))
            (e (aref *ym-exp* att)))
        (declare (type s16 v) (type u16 e))
        (ash (* v e) -12))))

(defmacro ym-eg-op (egs states op ar d1r d2r d1l rr)
  "YM-STEP-EG in the order that DEFFM calls it; its arrays are the two it names"
  (declare (ignore egs states))
  `(ym-step-eg ,op ,ar ,d1r ,d2r ,d1l ,rr))

(deffm ym-fm (ch 6 slot 4)
  (:algorithm (aref *ym-alg* ch))
  (:feedback (aref *ym-fb* ch) 9 *ym-fb0* *ym-fb1*)
  (:phase *ym-phase* (ym-phase-inc ch slot) -1)
  (:level (aref *ym-tl* (+ (* ch 4) slot)) (ym-op-level ch slot) 1000 (ym-op-am ch slot))
  (:wave (ym-wave) 10)
  (:envelope (*ym-eg* *ym-eg-state*) ym-eg-op
             (aref *ym-ar* (+ (* ch 4) slot)) (aref *ym-d1r* (+ (* ch 4) slot)) (aref *ym-d2r* (+ (* ch 4) slot))
             (aref *ym-d1l* (+ (* ch 4) slot)) (aref *ym-rr* (+ (* ch 4) slot)))
  (:envelope-while (= *ym-eg-tick* 1))
  (:gate (not (and (= ch 5) (= *ym-dac-on* 1)))))

;;; ---- the voices --------------------------------------------------------------------------------------------------

(defvoice ym-lfo ()
  (:while (= *ym-lfo-on* 1))
  (:every (aref *ym-lfo-div* *ym-lfo-freq*) :up *ym-lfo-sub*)
  (:set *ym-lfo-cnt* (logand (+ *ym-lfo-cnt* 1) #x7F)))

(defvoice ym-eg-clock ()                ; the envelopes every third sample; their counter skips 0
  (:set *ym-eg-tick* 0)
  (:every 3 :up *ym-eg-div*)
  (:set *ym-eg-tick* 1)
  (:set *ym-eg-cnt* (max 1 (logand (+ *ym-eg-cnt* 1) #xFFF))))

(defvoice ym-channel (ch 6)             ; channel 6 is the DAC while it is on; each channel clamped to 14 bits
  (:fm out (ym-fm ch))
  (:wave (max -8192 (min 8191 (if (and (= ch 5) (= *ym-dac-on* 1)) (ash (- *ym-dac* 128) 6) out)))
         (if (logbitp 1 (aref *ym-pan* ch)) 1 0) (if (logbitp 0 (aref *ym-pan* ch)) 1 0)))

;; one FM sample a step; AUDIO-CATCH-UP below counts the master clocks
(defsoundchip ym2612 :divider 144 :reset (ym-power-on) :step (ym-step-sample)
  :out ((ym-sample-l) (ym-sample-r))
  :voices (ym-lfo ym-eg-clock ym-channel)
  :latch (*ym-out-l* *ym-out-r*))

(defun audio-catch-up ()
  "advance YM2612 and PSG to *NOW* and emit 48 kHz stereo samples when *AUDIO-ON* is 1"
  (when (> *now* *aud-master*)
    (let ((rem (- *now* *aud-master*)))
      (declare (type u64 rem))
      (setq *aud-master* *now*)
      (when (= *audio-on* 1)
        (let ((hz (if (= *pal* 1) 53203424 53693175)))
          (declare (type u64 hz))
          (loop while (> rem 0) do
            (let* ((need (floor (+ (- hz *aud-acc*) 47999) 48000))
                   (step (if (< rem need) rem need)))
              (declare (type u64 need step))
              (setq rem (- rem step)
                    *ym-clk-acc* (+ *ym-clk-acc* step)
                    *psg-clk-acc* (+ *psg-clk-acc* step)
                    *aud-acc* (+ *aud-acc* (* step 48000)))
              (loop while (>= *ym-clk-acc* +ym-sample-clocks+) do
                (setq *ym-clk-acc* (- *ym-clk-acc* +ym-sample-clocks+))
                (ym-step-sample))
              (loop while (>= *psg-clk-acc* +psg-clocks+) do
                (setq *psg-clk-acc* (- *psg-clk-acc* +psg-clocks+))
                (sn-step))
              (when (>= *aud-acc* hz)
                (setq *aud-acc* (- *aud-acc* hz))
                (let* ((psg (ash (sn-sample) -1))
                       (l (/ (float (max -32767 (min 32767 (+ *ym-out-l* psg))) 1.0) 32768.0))
                       (r (/ (float (max -32767 (min 32767 (+ *ym-out-r* psg))) 1.0) 32768.0)))
                  (declare (type s32 psg))
                  (audio-put l r)))))))))
  nil)

;;; ---- YM2612 ports ---------------------------------------------------------------------------------

(defun ym-read (a)
  "a read of port A (0-3): the status"
  (declare (type u32 a) (ignore a))
  (ym-catch-up)
  *ym-status*)

(defun ym-write (a v)
  "port A (0-3) written with V: 0 and 2 an address of part I and II, 1 and 3 a data write"
  (declare (type u32 a) (type u8 v))
  (audio-catch-up)
  (case (logand a 3)
    (0 (setq *ym-addr* v))
    (2 (setq *ym-addr* (+ #x100 v)))
    ;; a data port names its part, the address port only the register
    (t (ym-reg-write (logior (logand *ym-addr* #xFF) (if (= (logand a 3) 3) #x100 0)) v)))
  nil)

(defun ym-power-on ()
  (dotimes (k 512) (setf (aref *ym-reg* k) 0))
  (dotimes (ch 6)
    (setf (aref *ym-fnum* ch) 0 (aref *ym-blk* ch) 0 (aref *ym-fnum-hi* ch) 0
          (aref *ym-alg* ch) 0 (aref *ym-fb* ch) 0 (aref *ym-pan* ch) 3
          (aref *ym-ams* ch) 0 (aref *ym-fms* ch) 0
          (aref *ym-fb0* ch) 0 (aref *ym-fb1* ch) 0))
  (dotimes (s 3)
    (setf (aref *ym-ch3-fnum* s) 0 (aref *ym-ch3-blk* s) 0 (aref *ym-ch3-hi* s) 0))
  (dotimes (op 24)
    (setf (aref *ym-phase* op) 0 (aref *ym-eg* op) 1023 (aref *ym-eg-state* op) 3
          (aref *ym-dt* op) 0 (aref *ym-mul* op) 0 (aref *ym-tl* op) 127 (aref *ym-rs* op) 0
          (aref *ym-ar* op) 0 (aref *ym-am* op) 0 (aref *ym-d1r* op) 0 (aref *ym-d2r* op) 0
          (aref *ym-d1l* op) 0 (aref *ym-rr* op) 0 (aref *ym-ssg* op) 0 (aref *ym-ssg-inv* op) 0))
  (setq *ym-addr* 0 *ym-status* 0 *ym-ctl* 0 *ym-a-next* 0 *ym-b-next* 0
        *ym-dac* #x80 *ym-dac-on* 0 *aud-master* 0 *aud-acc* 0 *ym-clk-acc* 0 *psg-clk-acc* 0
        *ym-eg-div* 0 *ym-eg-cnt* 0 *ym-lfo-on* 0 *ym-lfo-freq* 0 *ym-lfo-sub* 0 *ym-lfo-cnt* 0
        *ym-out-l* 0 *ym-out-r* 0)
  nil)
