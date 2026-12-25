;;;; ym2203.lisp - Yamaha YM2203 (OPN) 3-ch 4-op FM + integrated 3-ch SSG + Timer A/B.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared OPN sound chip used by PC-88/PC-98, Capcom pre-CPS, Taito, Technos,
;;;; Konami, and Sega arcade boards. Reuses shared FM tables, ADSR, algorithms
;;;; and Timer A/B from src/dev/audio/fm.

(in-package :dev.audio.ym2203)

(declaim (type (simple-array u8 (256)) *opn-regs*)
         (type (simple-array u16 (3)) *opn-ssg-cnt* *opn-fnum*)
         (type (simple-array u8 (3)) *opn-ssg-out* *opn-block* *opn-fhigh-latch*)
         (type (simple-array s16 (16)) *opn-ssg-vol*)
         (type (simple-array u32 (12)) *opn-phase* *opn-pinc*)
         (type (simple-array u16 (12)) *opn-eg*)
         (type (simple-array u8 (12)) *opn-eg-state*)
         (type (simple-array s16 (3)) *opn-fb0* *opn-fb1*)
         (type fm-timers *opn-timers*)
         (type u8 *opn-addr* *opn-status* *opn-eg-div* *opn-ssg-ncnt* *opn-ssg-nout*
               *opn-ssg-estep* *opn-ssg-eatk* *opn-ssg-ehold* *opn-ssg-ealt*
               *opn-ssg-econt* *opn-ssg-eholding* *opn-ssg-halves* *opn-port-a-in* *opn-port-b-in*)
         (type u16 *opn-eg-cnt*)
         (type u32 *opn-ssg-ecnt* *opn-ssg-lfsr*)
         (type s32 *opn-out*)
         (type u64 *opn-writes*))

(defparameter *opn-ssg-vol*
  (make-array 16 :element-type 's16
              :initial-contents '(0 24 35 50 74 107 154 226
                                  318 467 661 936 1327 1878 2280 2730)))

(defparameter *opn-regs* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *opn-ssg-cnt* (make-array 3 :element-type 'u16 :initial-element 0))
(defparameter *opn-ssg-out* (make-array 3 :element-type 'u8 :initial-element 0))
(defparameter *opn-fnum* (make-array 3 :element-type 'u16 :initial-element 0))
(defparameter *opn-block* (make-array 3 :element-type 'u8 :initial-element 0))
(defparameter *opn-fhigh-latch* (make-array 3 :element-type 'u8 :initial-element 0))
(defparameter *opn-phase* (make-array 12 :element-type 'u32 :initial-element 0))
(defparameter *opn-pinc* (make-array 12 :element-type 'u32 :initial-element 0))
(defparameter *opn-eg* (make-array 12 :element-type 'u16 :initial-element 1023))
(defparameter *opn-eg-state* (make-array 12 :element-type 'u8 :initial-element 0))
(defparameter *opn-fb0* (make-array 3 :element-type 's16 :initial-element 0))
(defparameter *opn-fb1* (make-array 3 :element-type 's16 :initial-element 0))
(defparameter *opn-timers* (make-fm-timers))

(defparameter *opn-addr* 0)
(defparameter *opn-status* 0)
(defparameter *opn-eg-div* 0)
(defparameter *opn-eg-cnt* 0)                     ; the clocks of the envelopes
(defparameter *opn-ssg-ncnt* 0)
(defparameter *opn-ssg-nout* 1)
(defparameter *opn-ssg-lfsr* 1)
(defparameter *opn-ssg-ecnt* 0)
(defparameter *opn-ssg-estep* 0)
(defparameter *opn-ssg-eatk* 0)
(defparameter *opn-ssg-ehold* 0)
(defparameter *opn-ssg-ealt* 0)
(defparameter *opn-ssg-econt* 0)
(defparameter *opn-ssg-eholding* 0)
(defparameter *opn-ssg-halves* 0)
(defparameter *opn-port-a-in* #xFF)
(defparameter *opn-port-b-in* #xFF)
(defparameter *opn-out* 0)
(defparameter *opn-writes* 0)

(defun ym2203-reset ()
  "reset YM2203 FM operators, integrated SSG, timers and output"
  (dotimes (i 256) (setf (aref *opn-regs* i) 0))
  (dotimes (ch 3)
    (setf (aref *opn-ssg-cnt* ch) 0 (aref *opn-ssg-out* ch) 0
          (aref *opn-fnum* ch) 0 (aref *opn-block* ch) 0 (aref *opn-fhigh-latch* ch) 0
          (aref *opn-fb0* ch) 0 (aref *opn-fb1* ch) 0))
  (dotimes (op 12)
    (setf (aref *opn-phase* op) 0 (aref *opn-pinc* op) 0
          (aref *opn-eg* op) 1023 (aref *opn-eg-state* op) 0))
  (fm-timers-reset *opn-timers*)
  (setq *opn-addr* 0 *opn-status* 0 *opn-eg-div* 0 *opn-eg-cnt* 0
        *opn-ssg-ncnt* 0 *opn-ssg-nout* 1 *opn-ssg-lfsr* 1
        *opn-ssg-ecnt* 0 *opn-ssg-estep* 0 *opn-ssg-eatk* 0 *opn-ssg-ehold* 0
        *opn-ssg-ealt* 0 *opn-ssg-econt* 0 *opn-ssg-eholding* 0 *opn-ssg-halves* 0
        *opn-port-a-in* #xFF *opn-port-b-in* #xFF *opn-out* 0 *opn-writes* 0)
  nil)

(defun opn-update-ch-freq (ch)
  "recompute 20-bit phase increments for all 4 operators of FM channel CH (0..2)"
  (declare (type u8 ch))
  (let* ((fnum (aref *opn-fnum* ch))
         (blk (aref *opn-block* ch))
         ;; Base 17-bit increment = (fnum << blk) >> 1; scale by MUL (0 -> 0.5x)
         (base (ash (ash (the u32 fnum) blk) -1)))
    (declare (type u16 fnum) (type u8 blk) (type u32 base))
    (dotimes (slot 4)
      (let* ((op (+ (* ch 4) slot))
             (rgrp (fm-reg-slot slot))
             (mul (logand (aref *opn-regs* (+ #x30 (* rgrp 4) ch)) #x0F)))
        (declare (type u8 op rgrp mul))
        (setf (aref *opn-pinc* op) (logand (fm-mul-inc base mul) #xFFFFF)))))
  nil)

(defun opn-ssg-start-env (shape)
  (declare (type u8 shape))
  (setq *opn-ssg-ecnt* 0
        *opn-ssg-eholding* 0
        *opn-ssg-econt* (if (logbitp 3 shape) 1 0)
        *opn-ssg-eatk*  (if (logbitp 2 shape) 1 0)
        *opn-ssg-ealt*  (if (logbitp 1 shape) 1 0)
        *opn-ssg-ehold* (if (logbitp 0 shape) 1 0)
        *opn-ssg-estep* (if (= *opn-ssg-eatk* 1) 0 15))
  nil)

(defun ym2203-write-addr (v)
  (declare (type u8 v))
  (setq *opn-addr* v)
  nil)

(defdevice opn-reg :size #x100 :width 8 :rest-write ((setf (aref *opn-regs* off) v)))
;; 00h..0Fh: the SSG's sixteen registers, the AY-3-8910's
(defdevreg opn-reg tone-fine   (0 :count 3 :stride 2) :place (aref *opn-regs* (* i 2)))
(defdevreg opn-reg tone-coarse (1 :count 3 :stride 2) :place (aref *opn-regs* (+ (* i 2) 1)) :keep #x0F)
(defdevreg opn-reg ssg-noise 6 :place (aref *opn-regs* 6) :keep #x1F)
(defdevreg opn-reg mixer 7 :place (aref *opn-regs* 7))
(defdevreg opn-reg level (8 :count 3) :place (aref *opn-regs* (+ i 8)) :keep #x1F)
(defdevreg opn-reg env-fine   11 :place (aref *opn-regs* 11))
(defdevreg opn-reg env-coarse 12 :place (aref *opn-regs* 12))
(defdevreg opn-reg env-shape  13 :place (aref *opn-regs* 13) :keep #x0F :write ((opn-ssg-start-env v)))
(defdevreg opn-reg port-a 14 :place (aref *opn-regs* 14)
  :read (if (logbitp 6 (aref *opn-regs* 7)) (aref *opn-regs* 14) *opn-port-a-in*))
(defdevreg opn-reg port-b 15 :place (aref *opn-regs* 15)
  :read (if (logbitp 7 (aref *opn-regs* 7)) (aref *opn-regs* 15) *opn-port-b-in*))
;; timers and keys
(defdevreg opn-reg timer-a-high  #x24 :place (aref *opn-regs* #x24) :write ((fm-timers-write-ta-hi *opn-timers* v)))
(defdevreg opn-reg timer-a-low   #x25 :place (aref *opn-regs* #x25) :write ((fm-timers-write-ta-lo *opn-timers* v)))
(defdevreg opn-reg timer-b       #x26 :place (aref *opn-regs* #x26) :write ((fm-timers-write-tb *opn-timers* v)))
(defdevreg opn-reg timer-control #x27 :place (aref *opn-regs* #x27)
  :write ((setq *opn-status* (fm-timers-write-ctrl *opn-timers* v))))
(defdevreg opn-reg key-on #x28 :place (aref *opn-regs* #x28)
  :write ((when (< (logand v 3) 3) (opn-fm-key (logand v 3) (ash v -4)))))
;; FM: the multiplier by slot and channel, the frequency by channel (the high byte waits for the low one)
(defdevreg opn-reg detune-mul (#x30 :count 16) :place (aref *opn-regs* (+ #x30 i))
  :write ((when (< (logand i 3) 3) (opn-update-ch-freq (logand i 3)))))
(defdevreg opn-reg fnum-low (#xA0 :count 3) :place (aref *opn-regs* (+ #xA0 i))
  :write ((let ((hi (aref *opn-fhigh-latch* i)))
            (declare (type u8 hi))
            (setf (aref *opn-fnum* i) (logior v (ash (logand hi 7) 8))
                  (aref *opn-block* i) (logand (ash hi -3) 7))
            (opn-update-ch-freq i))))
(defdevreg opn-reg fnum-high (#xA4 :count 3) :place (aref *opn-regs* (+ #xA4 i))
  :write ((setf (aref *opn-fhigh-latch* i) v)))
(define-device-access opn-reg)

(defun ym2203-write-data (v)
  (declare (type u8 v))
  (setq *opn-writes* (+ *opn-writes* 1))
  (opn-reg-write *opn-addr* v)
  nil)

(defun ym2203-read-status ()
  "read YM2203 status register (bit 0 = Timer A flag, bit 1 = Timer B flag)"
  (logand *opn-status* #x03))

(defun ym2203-read-data ()
  "read YM2203 data port (returns SSG register when addr < 10h)"
  (let ((r *opn-addr*))
    (declare (type u8 r))
    (if (< r #x10) (opn-reg-read r) 0)))

(defun ym2203-irq-p ()
  "1 when an enabled YM2203 Timer A or Timer B overflow flag is pending"
  (fm-timers-irq-p *opn-timers*))

(defun ym2203-set-port-a (v) (declare (type u8 v)) (setq *opn-port-a-in* v) nil)
(defun ym2203-set-port-b (v) (declare (type u8 v)) (setq *opn-port-b-in* v) nil)

;;; ---- the voices: FM operators, then the SSG, whose tone generator is the AY's ----------------

(defmacro opn-op (base)
  "the register from BASE on for channel CH, operator SLOT"
  `(aref *opn-regs* (+ ,base (* (fm-reg-slot slot) 4) ch)))

(defun opn-scale (ch slot)
  "what the note of channel CH adds to twice the rates of operator SLOT: its key code, shifted by KS (50h, bits 7-6;
[MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:304, 338)"
  (declare (type u8 ch slot))
  (ash (fm-keycode (aref *opn-fnum* ch) (aref *opn-block* ch)) (- (ash (opn-op #x50) -6) 3)))

(deffm opn-fm (ch 3 slot 4)
  (:algorithm (logand (aref *opn-regs* (+ #xB0 ch)) 7))
  (:feedback (logand (ash (aref *opn-regs* (+ #xB0 ch)) -3) 7) 9 *opn-fb0* *opn-fb1*)
  (:phase *opn-phase* *opn-pinc* -2)
  (:level (logand (opn-op #x40) #x7F) *opn-eg* 1000)
  (:envelope *opn-eg-state* fm-step-op-eg
             (logand (opn-op #x50) #x1F) (logand (opn-op #x60) #x1F) (logand (opn-op #x70) #x1F)
             (logand (ash (opn-op #x80) -4) #x0F) (logand (opn-op #x80) #x0F)
             (opn-scale ch slot) *opn-eg-cnt*))

(defmacro opn-period (low mask)
  "the 16-bit period in registers LOW and LOW + 1, whose high byte has the bits MASK; 0 counts as 1"
  `(max 1 (logior (aref *opn-regs* ,low) (ash (logand (aref *opn-regs* (+ ,low 1)) ,mask) 8))))

(defvoice opn-clocks ()                 ; the timers each step, the envelopes every third
  (:do (setq *opn-status* (fm-timers-step *opn-timers*)))
  (:every 3 :up *opn-eg-div*)
  (:set *opn-eg-cnt* (logand (+ *opn-eg-cnt* 1) #xFFFF))
  (:do (opn-fm-envelopes)))

(defvoice opn-noise ()                  ; 17 bits, taps at bits 0 and 3, at half the tones' clock
  (:every (* 2 (max 1 (logand (aref *opn-regs* 6) #x1F))) :up *opn-ssg-ncnt*)
  (:shift *opn-ssg-lfsr* :right 17 (logand (logxor *opn-ssg-lfsr* (ash *opn-ssg-lfsr* -3)) 1))
  (:set *opn-ssg-nout* (logand *opn-ssg-lfsr* 1)))

(defvoice opn-envelope ()               ; the ten shapes, by register 13's bits: continue, attack, alternate, hold
  (:while (= *opn-ssg-eholding* 0))
  ;; 16 levels a cycle at clock / (256 EP) of the SSG's clock: a level lasts 2 EP steps of 8 of it, and EP 0 is EP 1
  ;; ([MAME] 3rdparty/ymfm/src/ymfm_ssg.cpp:158-165)
  (:every (* 2 (opn-period 11 #xFF)) :up *opn-ssg-ecnt*)
  (:ramp *opn-ssg-estep* 0 15 :up *opn-ssg-eatk* :stopped *opn-ssg-eholding*
         ((= *opn-ssg-econt* 0) 0)
         ((and (= *opn-ssg-ehold* 1) (= *opn-ssg-ealt* 1)) :start)
         ((= *opn-ssg-ehold* 1) :stay)
         ((= *opn-ssg-ealt* 1) :turn)
         (t :again)))

(defvoice opn-tone-clock (ch 3)
  (:every (opn-period (* ch 2) #x0F) :up (aref *opn-ssg-cnt* ch))
  (:toggle (aref *opn-ssg-out* ch)))

;; the SSG runs on half the chip's clock and steps once in 8 of its own: 16 clocks of the chip, where a sample is 72,
;; 9 steps in 2 samples ([MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:452 and 914). The sample reads the level that the
;; last step left
(defvoices opn-ssg-step (opn-noise opn-envelope opn-tone-clock))

(defvoice opn-ssg-clock ()
  (:every 2 :by 9 *opn-ssg-halves*)
  (:do (opn-ssg-step)))

(defvoice opn-tone (ch 3)
  (:square (and (or (logbitp ch (aref *opn-regs* 7)) (= (aref *opn-ssg-out* ch) 1))
                (or (logbitp (+ ch 3) (aref *opn-regs* 7)) (= *opn-ssg-nout* 1)))
           (let ((volume (aref *opn-regs* (+ 8 ch))))
             (declare (type u8 volume))
             (aref *opn-ssg-vol* (if (logbitp 4 volume) *opn-ssg-estep* (logand volume #x0F))))))

(defvoice opn-channel (ch 3)
  (:fm out (opn-fm ch))
  (:wave out 1))

;; a step is one sample; the SSG's three tones are added and halved, then the FM's channels
(defsoundchip ym2203 :divider 72 :reset (ym2203-reset) :step (ym2203-step) :out ((ym2203-sample))
  :voices (opn-clocks opn-ssg-clock (:shift -1 opn-tone) opn-channel) :latch *opn-out* :clip 16)
