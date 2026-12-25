;;;; ym2612.lisp - Yamaha YM2612 (OPN2) 6-channel 4-operator stereo FM synthesizer,
;;;;               Channel 3 special mode, LFO (AM/PM), SSG-EG, Channel 6 DAC and Timer A/B.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared OPN2 sound chip used by Mega Drive / Genesis and FM Towns.
;;;; Reuses shared FM tables (10-bit 14-bit sine/exp), OPN keycode/detune/phase-inc,
;;;; LFO AM/PM, ADSR/SSG-EG, algorithms, DEFFM and Timer A/B from src/dev/audio/fm.
;;;;
;;;; 4-port interface (ports 0..3):
;;;;   Port 0 W: Part I address (22h..B6h)   | R: Status (bit 1 = Timer B, bit 0 = Timer A)
;;;;   Port 1 W: Part I data                 | R: Status
;;;;   Port 2 W: Part II address (30h..B6h)  | R: Status
;;;;   Port 3 W: Part II data                | R: Status

(in-package :dev.audio.ym2612)

(declaim (type (simple-array (unsigned-byte 8) (512)) *ym-reg*)
         (type u16 *ym-addr* *ym-eg-cnt*)
         (type u8 *ym-status* *ym-ctl* *ym-dac* *ym-dac-on*
               *ym-eg-div* *ym-eg-tick* *ym-lfo-on* *ym-lfo-freq* *ym-lfo-sub* *ym-lfo-cnt*)
         (type fm-timers *ym-timers*)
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
(defparameter *ym-timers* (make-fm-timers))
(defparameter *ym-addr* 0)
(defparameter *ym-status* 0)
(defparameter *ym-ctl* 0)
(defparameter *ym-dac* #x80)
(defparameter *ym-dac-on* 0)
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

;;; ---- per-operator frequency, KSR, LFO, phase increment and key-on --------------------------------

(defun ym2612-op-fnum (ch op)
  "11-bit F-number for channel CH, operator OP (handles Channel 3 special mode)"
  (declare (type u8 ch op))
  (if (and (= ch 2) (/= (logand *ym-ctl* #xC0) 0) (< op 3))
      (aref *ym-ch3-fnum* op)
      (aref *ym-fnum* ch)))

(defun ym2612-op-blk (ch op)
  "3-bit block for channel CH, operator OP (handles Channel 3 special mode)"
  (declare (type u8 ch op))
  (if (and (= ch 2) (/= (logand *ym-ctl* #xC0) 0) (< op 3))
      (aref *ym-ch3-blk* op)
      (aref *ym-blk* ch)))

(defun ym2612-op-ksr (ch op)
  "key-scale rate addition for channel CH, operator OP"
  (declare (type u8 ch op))
  (fm-ksr (fm-keycode (ym2612-op-fnum ch op) (ym2612-op-blk ch op))
          (aref *ym-rs* (+ (* ch 4) op))))

(defun ym2612-lfo-am ()
  "current LFO AM triangle value (0..126)"
  (fm-lfo-am *ym-lfo-on* *ym-lfo-cnt*))

(defun ym2612-lfo-pm-delta (fnum fms)
  "signed F-number delta from LFO PM"
  (declare (type u16 fnum) (type u8 fms))
  (fm-lfo-pm-delta *ym-lfo-on* *ym-lfo-cnt* fnum fms))

(defun ym2612-phase-inc (ch op)
  "20-bit phase increment for channel CH, operator OP: ((fnum+pm << blk) >> 1) +- DT1, then * MUL"
  (declare (type u8 ch op))
  (let* ((idx (+ (* ch 4) op))
         (fnum (ym2612-op-fnum ch op))
         (blk (ym2612-op-blk ch op)))
    (declare (type u8 idx blk) (type u16 fnum))
    (fm-opn-phase-inc fnum blk (aref *ym-dt* idx) (aref *ym-mul* idx)
                      (fm-lfo-pm-delta *ym-lfo-on* *ym-lfo-cnt* fnum (aref *ym-fms* ch)))))

(defun ym2612-key-on (v)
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
                  (let* ((ksr (ym2612-op-ksr ch op))
                         (eff (fm-eg-rate (* (aref *ym-ar* idx) 2) ksr)))
                    (declare (type u8 ksr eff))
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
(defdevice ym2612-reg :size #x200 :width 8 :rest-write ((setf (aref *ym-reg* off) v)))

(defmacro defymreg (name offset &rest write)
  "a register of part I alone"
  `(defdevreg ym2612-reg ,name ,offset :place (aref *ym-reg* ,offset) :write ,write))

(defymreg lfo #x22
  (setq *ym-lfo-on* (if (logbitp 3 v) 1 0) *ym-lfo-freq* (logand v 7))
  (when (= *ym-lfo-on* 0) (setq *ym-lfo-sub* 0 *ym-lfo-cnt* 0)))
(defymreg timer-a-high #x24 (fm-timers-write-ta-hi *ym-timers* v))
(defymreg timer-a-low  #x25 (fm-timers-write-ta-lo *ym-timers* v))
(defymreg timer-b      #x26 (fm-timers-write-tb *ym-timers* v))
(defymreg control      #x27
  (setq *ym-ctl* (logand v #xCF)
        *ym-status* (fm-timers-write-ctrl *ym-timers* v)))
(defymreg key          #x28 (ym2612-key-on v))
(defymreg dac          #x2A (setq *ym-dac* v))
(defymreg dac-on       #x2B (setq *ym-dac-on* (if (logbitp 7 v) 1 0)))

(defmacro defymop (name base &rest write)
  "an operator's register: three channels (I0) of four slots (I1) in each part (I2), IDX the operator"
  `(defdevreg ym2612-reg ,name (,base :count (3 4 2) :stride (1 4 #x100))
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
  `(defdevreg ym2612-reg ,name (,base :count (3 2) :stride (1 #x100))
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
  `(defdevreg ym2612-reg ,name (,base :count 3)
     :place (aref *ym-reg* (+ ,base i))
     :write ((let ((slot (case i (0 2) (1 0) (t 1))))
               (declare (type u8 slot))
               ,@write))))

(defymch3 ch3-frequency-low  #xA8 (let ((hi (aref *ym-ch3-hi* slot)))
                                    (declare (type u8 hi))
                                    (setf (aref *ym-ch3-fnum* slot) (logior v (ash (logand hi 7) 8))
                                          (aref *ym-ch3-blk* slot) (logand (ash hi -3) 7))))
(defymch3 ch3-frequency-high #xAC (setf (aref *ym-ch3-hi* slot) v))
(define-device-access ym2612-reg)

;;; ---- the operators and voices --------------------------------------------------------------------

(deffm ym2612-fm (ch 6 slot 4)
  (:algorithm (aref *ym-alg* ch))
  (:feedback (aref *ym-fb* ch) 9 *ym-fb0* *ym-fb1*)
  (:phase *ym-phase* (ym2612-phase-inc ch slot) -1)
  (:level (aref *ym-tl* (+ (* ch 4) slot))
          (fm-ssg-eg-level (aref *ym-eg* (+ (* ch 4) slot))
                           (aref *ym-ssg* (+ (* ch 4) slot))
                           (aref *ym-ssg-inv* (+ (* ch 4) slot)))
          1000
          (fm-lfo-am-atten *ym-lfo-on* *ym-lfo-cnt*
                           (aref *ym-am* (+ (* ch 4) slot))
                           (aref *ym-ams* ch)))
  (:wave (fm-wave10) 10)
  (:envelope (*ym-eg* *ym-eg-state*) fm-step-op-eg-ssg
             *ym-phase* *ym-ssg-inv*
             (aref *ym-ar* (+ (* ch 4) slot)) (aref *ym-d1r* (+ (* ch 4) slot))
             (aref *ym-d2r* (+ (* ch 4) slot)) (aref *ym-d1l* (+ (* ch 4) slot))
             (aref *ym-rr* (+ (* ch 4) slot)) (aref *ym-ssg* (+ (* ch 4) slot))
             (ym2612-op-ksr ch slot) *ym-eg-cnt*)
  (:envelope-while (= *ym-eg-tick* 1))
  (:gate (not (and (= ch 5) (= *ym-dac-on* 1)))))

(defvoice ym2612-timers ()              ; sample-granular Timer A/B for standalone / shared use
  (:do (setq *ym-status* (fm-timers-step *ym-timers*))))

(defvoice ym2612-lfo ()
  (:while (= *ym-lfo-on* 1))
  (:every (aref *fm-lfo-div* *ym-lfo-freq*) :up *ym-lfo-sub*)
  (:set *ym-lfo-cnt* (logand (+ *ym-lfo-cnt* 1) #x7F)))

(defvoice ym2612-eg-clock ()            ; the envelopes every third sample; their counter skips 0
  (:set *ym-eg-tick* 0)
  (:every 3 :up *ym-eg-div*)
  (:set *ym-eg-tick* 1)
  (:set *ym-eg-cnt* (max 1 (logand (+ *ym-eg-cnt* 1) #xFFF))))

(defvoice ym2612-channel (ch 6)         ; channel 6 is the DAC while it is on; each channel clamped to 14 bits
  (:fm out (ym2612-fm ch))
  (:wave (max -8192 (min 8191 (if (and (= ch 5) (= *ym-dac-on* 1)) (ash (- *ym-dac* 128) 6) out)))
         (if (logbitp 1 (aref *ym-pan* ch)) 1 0) (if (logbitp 0 (aref *ym-pan* ch)) 1 0)))

(defsoundchip ym2612 :divider 144 :reset (ym2612-reset) :step (ym2612-step)
  :out ((ym2612-sample-l) (ym2612-sample-r))
  :voices (ym2612-timers ym2612-lfo ym2612-eg-clock ym2612-channel)
  :latch (*ym-out-l* *ym-out-r*))

;;; ---- ports & reset -------------------------------------------------------------------------------

(defun ym2612-read (port)
  "read YM2612 status register (bit 0 = Timer A flag, bit 1 = Timer B flag)"
  (declare (type u32 port) (ignore port))
  (logand *ym-status* #x03))

(defun ym2612-irq-p ()
  "1 when an enabled YM2612 Timer A or Timer B overflow flag is pending"
  (fm-timers-irq-p *ym-timers*))

(defun ym2612-write (port v)
  "write V to YM2612 port (0..3): 0 and 2 latch Part I/II address, 1 and 3 write Part I/II data"
  (declare (type u32 port) (type u8 v))
  (case (logand port 3)
    (0 (setq *ym-addr* v))
    (2 (setq *ym-addr* (+ #x100 v)))
    ;; a data port names its part, the address port only the register
    (t (ym2612-reg-write (logior (logand *ym-addr* #xFF) (if (= (logand port 3) 3) #x100 0)) v)))
  nil)

(defun ym2612-reset ()
  "reset YM2612 registers, operators, LFO, DAC, timers and stereo output"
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
  (fm-timers-reset *ym-timers*)
  (setq *ym-addr* 0 *ym-status* 0 *ym-ctl* 0 *ym-dac* #x80 *ym-dac-on* 0
        *ym-eg-div* 0 *ym-eg-cnt* 0 *ym-eg-tick* 0
        *ym-lfo-on* 0 *ym-lfo-freq* 0 *ym-lfo-sub* 0 *ym-lfo-cnt* 0
        *ym-out-l* 0 *ym-out-r* 0)
  nil)
