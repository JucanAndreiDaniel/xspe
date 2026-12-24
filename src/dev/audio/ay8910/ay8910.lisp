;;;; ay8910.lisp - General Instrument AY-3-8910 / Yamaha YM2149 Programmable Sound Generator.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Registers (R0..R15):
;;;;   R0/R1, R2/R3, R4/R5: 12-bit tone periods for channels A, B, C
;;;;   R6:  5-bit noise period
;;;;   R7:  mixer control (bits 0..2 tone disable A..C, bits 3..5 noise disable A..C,
;;;;        bit 6 Port A output enable, bit 7 Port B output enable)
;;;;   R8..R10: channel A..C amplitude (bits 3..0 level, bit 4 envelope mode)
;;;;   R11/R12: 16-bit envelope period
;;;;   R13: 4-bit envelope shape (CONT, ATT, ALT, HOLD)
;;;;   R14/R15: 8-bit general-purpose I/O ports A and B (MSX joystick, CPC keyboard, etc.)

(in-package :dev.audio.ay8910)

(declaim (type (simple-array u8 (16)) *ay-regs*)
         (type (simple-array u16 (3)) *ay-cnt*)
         (type (simple-array u8 (3)) *ay-out*)
         (type (simple-array s16 (16)) *ay-vol-tab*)
         (type u8 *ay-addr* *ay-noise-cnt* *ay-noise-out* *ay-env-step*
               *ay-env-attack* *ay-env-hold* *ay-env-alt* *ay-env-cont*
               *ay-env-holding* *ay-port-a-in* *ay-port-b-in*)
         (type u32 *ay-env-cnt* *ay-noise-lfsr*)
         (type u64 *ay-writes*))

(defparameter *ay-regs* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *ay-cnt* (make-array 3 :element-type 'u16 :initial-element 0))
(defparameter *ay-out* (make-array 3 :element-type 'u8 :initial-element 0))
;; Logarithmic 4-bit AY-3-8910 DAC curve (max 2730 per channel, sum <= 8190)
(defparameter *ay-vol-tab*
  (make-array 16 :element-type 's16
              :initial-contents '(0 24 35 50 74 107 154 226
                                  318 467 661 936 1327 1878 2280 2730)))

(defparameter *ay-addr* 0)
(defparameter *ay-noise-cnt* 0)
(defparameter *ay-noise-out* 1)
(defparameter *ay-noise-lfsr* 1)
(defparameter *ay-env-cnt* 0)
(defparameter *ay-env-step* 0)
(defparameter *ay-env-attack* 0)
(defparameter *ay-env-hold* 0)
(defparameter *ay-env-alt* 0)
(defparameter *ay-env-cont* 0)
(defparameter *ay-env-holding* 0)
(defparameter *ay-port-a-in* #xFF)
(defparameter *ay-port-b-in* #xFF)
(defparameter *ay-writes* 0)

(defun ay-reset ()
  "reset all AY-3-8910 registers, generators, LFSR and envelope state"
  (dotimes (i 16) (setf (aref *ay-regs* i) 0))
  (dotimes (ch 3) (setf (aref *ay-cnt* ch) 0 (aref *ay-out* ch) 0))
  (setq *ay-addr* 0 *ay-noise-cnt* 0 *ay-noise-out* 1 *ay-noise-lfsr* 1
        *ay-env-cnt* 0 *ay-env-step* 0 *ay-env-attack* 0 *ay-env-hold* 0
        *ay-env-alt* 0 *ay-env-cont* 0 *ay-env-holding* 0
        *ay-port-a-in* #xFF *ay-port-b-in* #xFF *ay-writes* 0)
  nil)

(defun ay-write-addr (v)
  "latch AY-3-8910 register address (low 4 bits)"
  (declare (type u8 v))
  (setq *ay-addr* (logand v #x0F))
  nil)

(defun ay-start-envelope (shape)
  "restart envelope generator on write to R13"
  (declare (type u8 shape))
  (setq *ay-env-cnt* 0
        *ay-env-holding* 0
        *ay-env-cont* (if (logbitp 3 shape) 1 0)
        *ay-env-attack* (if (logbitp 2 shape) 1 0)
        *ay-env-alt* (if (logbitp 1 shape) 1 0)
        *ay-env-hold* (if (logbitp 0 shape) 1 0)
        *ay-env-step* (if (= *ay-env-attack* 1) 0 15))
  nil)

(defdevice ay-reg :size 16 :width 8)
(defdevreg ay-reg tone-fine   (0 :count 3 :stride 2) :place (aref *ay-regs* (* i 2)))
(defdevreg ay-reg tone-coarse (1 :count 3 :stride 2) :place (aref *ay-regs* (+ (* i 2) 1)) :keep #x0F)
(defdevreg ay-reg noise 6 :place (aref *ay-regs* 6) :keep #x1F)
(defdevreg ay-reg mixer 7 :place (aref *ay-regs* 7))
(defdevreg ay-reg level (8 :count 3) :place (aref *ay-regs* (+ i 8)) :keep #x1F)
(defdevreg ay-reg env-fine   11 :place (aref *ay-regs* 11))
(defdevreg ay-reg env-coarse 12 :place (aref *ay-regs* 12))
(defdevreg ay-reg env-shape  13 :place (aref *ay-regs* 13) :keep #x0F :write ((ay-start-envelope v)))
;; a port reads its pins while the mixer does not drive it
(defdevreg ay-reg port-a 14 :place (aref *ay-regs* 14)
  :read (if (logbitp 6 (aref *ay-regs* 7)) (aref *ay-regs* 14) *ay-port-a-in*))
(defdevreg ay-reg port-b 15 :place (aref *ay-regs* 15)
  :read (if (logbitp 7 (aref *ay-regs* 7)) (aref *ay-regs* 15) *ay-port-b-in*))
(define-device-access ay-reg)

(defun ay-write-data (v)
  "write masked byte V into currently selected AY-3-8910 register"
  (declare (type u8 v))
  (setq *ay-writes* (+ *ay-writes* 1))
  (ay-reg-write *ay-addr* v)
  nil)

(defun ay-read-data ()
  "read currently selected AY-3-8910 register (ports A/B return external pins when configured as input)"
  (ay-reg-read *ay-addr*))

(defun ay-set-port-a (v)
  "set external input pins on Port A"
  (declare (type u8 v))
  (setq *ay-port-a-in* v)
  nil)

(defun ay-set-port-b (v)
  "set external input pins on Port B"
  (declare (type u8 v))
  (setq *ay-port-b-in* v)
  nil)

(defun ay-port-a-out () (aref *ay-regs* 14))
(defun ay-port-b-out () (aref *ay-regs* 15))

(defmacro ay-period (low mask)
  "the 16-bit period in registers LOW and LOW + 1, whose high byte has the bits MASK; 0 counts as 1"
  `(max 1 (logior (aref *ay-regs* ,low) (ash (logand (aref *ay-regs* (+ ,low 1)) ,mask) 8))))

(defvoice ay-tone (ch 3)
  (:every (ay-period (* ch 2) #x0F) :up (aref *ay-cnt* ch))
  (:toggle (aref *ay-out* ch))
  ;; register 7: a bit that is 1 takes the tone (0-2) or the noise (3-5) out of the channel; without both it stays up.
  ;; The output is 0 while low and the volume while up, as the chip's: a volume written with both out is a DAC
  (:on-off (and (or (logbitp ch (aref *ay-regs* 7)) (= (aref *ay-out* ch) 1))
                (or (logbitp (+ ch 3) (aref *ay-regs* 7)) (= *ay-noise-out* 1)))
           (let ((volume (aref *ay-regs* (+ 8 ch))))
             (declare (type u8 volume))
             (aref *ay-vol-tab* (if (logbitp 4 volume) *ay-env-step* (logand volume #x0F))))))

(defvoice ay-noise ()                   ; 17 bits, taps at bits 0 and 3, at half the tones' clock
  (:every (* 2 (max 1 (logand (aref *ay-regs* 6) #x1F))) :up *ay-noise-cnt*)
  (:shift *ay-noise-lfsr* :right 17 (logand (logxor *ay-noise-lfsr* (ash *ay-noise-lfsr* -3)) 1))
  (:set *ay-noise-out* (logand *ay-noise-lfsr* 1)))

(defvoice ay-envelope ()                ; the ten shapes, by register 13's bits: continue, attack, alternate, hold
  (:while (= *ay-env-holding* 0))
  ;; 16 levels a cycle at clock / (256 EP): a level lasts 2 EP steps of 8 clocks, and EP 0 lasts one step
  ;; ([MAME] src/devices/sound/ay8910.cpp:1119 and 1575-1576)
  (:every (max 1 (* 2 (logior (aref *ay-regs* 11) (ash (aref *ay-regs* 12) 8)))) :up *ay-env-cnt*)
  (:ramp *ay-env-step* 0 15 :up *ay-env-attack* :stopped *ay-env-holding*
         ((= *ay-env-cont* 0) 0)
         ((and (= *ay-env-hold* 1) (= *ay-env-alt* 1)) :start)
         ((= *ay-env-hold* 1) :stay)
         ((= *ay-env-alt* 1) :turn)
         (t :again)))

(defsoundchip ay8910 :divider 8 :reset (ay-reset) :step (ay-step) :out ((ay-sample)) :voices (ay-tone ay-noise ay-envelope))
