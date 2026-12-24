;;;; tiasound.lisp - the Atari TIA's two sound channels: a divider, a noise register and a pulse register each.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Described as the chip has it, after [MISSINGNO]'s model of the die (crates/systems/vcs/src/tia/audio.rs, MIT:
;;;; the two registers, their decodes and the names below); the sixteen waveforms of AUDC come out of it, and the
;;;; test compares them with those [2K6SPECS] prints ("AUDC Pattern Shapes"). [STELLA-TIA] has the same structure.
;;;;
;;;; Each channel is clocked twice a scanline (TIASOUND-STEP). Its divider counts up and passes one clock in
;;;; AUDF + 1. On that clock:
;;;;
;;;;   noise (5 bits, shifts right): what comes in at the top is bit 2 xor bit 0, 31 states; with AUDC's low two
;;;;     bits 0, the inverted low bit of the pulse register takes bit 2's place, and both are one loop of 511
;;;;   pulse (4 bits, shifts right, or holds): AUDC's low two bits say when it shifts: 0 and 1 each time, 2 when the
;;;;     noise's bits 4-1 are 0001 (twice in the 31 states, 18 and 13 apart), 3 when the noise's low bit is 1.
;;;;     AUDC's high two bits say what comes in: 0 the 4-bit noise of its bits 1 and 0, 1 its inverted top bit (a
;;;;     square), 2 the inverted low bit of the noise, 3 the divider by three
;;;;
;;;; The output is AUDV while the pulse's low bit is 0. AUDC 0 holds that bit at 0: AUDV alone is the level, which
;;;; is how samples are played.
;;;;
;;;; Registers (TIASOUND-WRITE): 0, 1 AUDC0, AUDC1; 2, 3 AUDF0, AUDF1; 4, 5 AUDV0, AUDV1.

(in-package :dev.audio.tiasound)

(declaim (type (simple-array u8 (2)) *tia-audc* *tia-audf* *tia-audv* *tia-div* *tia-noise* *tia-pulse*))

(defparameter *tia-audc*  (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *tia-audf*  (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *tia-audv*  (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *tia-div*   (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *tia-noise* (make-array 2 :element-type 'u8 :initial-element #x1F))
(defparameter *tia-pulse* (make-array 2 :element-type 'u8 :initial-element 0))

(defun tiasound-reset ()
  "both channels at the state AUDC 0 rests in"
  (dotimes (ch 2)
    (setf (aref *tia-audc* ch) 0
          (aref *tia-audf* ch) 0
          (aref *tia-audv* ch) 0
          (aref *tia-div* ch) 0
          (aref *tia-noise* ch) #x1F
          (aref *tia-pulse* ch) 0))
  nil)

;; AUDC0, AUDC1, AUDF0, AUDF1, AUDV0, AUDV1; a write of VAL to register REG, and nothing above them
(defdevice tia-reg :size #x100 :width 8)
(defdevreg tia-reg audc (0 :count 2) :place (aref *tia-audc* i) :keep #x0F)
(defdevreg tia-reg audf (2 :count 2) :place (aref *tia-audf* i) :keep #x1F)
(defdevreg tia-reg audv (4 :count 2) :place (aref *tia-audv* i) :keep #x0F)
(define-device-access tia-reg :write tiasound-write)

(defun tia-noise-in (audc noise pulse)
  "the bit that enters the noise register: 1 from the all-zero state, which would stay, and with AUDC 0"
  (declare (type u8 audc noise pulse))
  (let ((loop9 (= (logand audc 3) 0)))
    (if (or (= audc 0)
            (and (= noise 0) (or (not loop9) (= pulse #x0F))))
        1
        (logand (logxor noise (if loop9 (logxor pulse 1) (ash noise -2))) 1))))

(defun tia-pulse-shifts-p (audc noise)
  "1 when the pulse register shifts on this clock"
  (declare (type u8 audc noise))
  (case (logand audc 3)
    ((0 1) 1)
    (2 (if (= (logand noise #x1E) #x02) 1 0))
    (t (logand noise 1))))

(defun tia-pulse-in (audc noise pulse)
  "the bit that enters the pulse register"
  (declare (type u8 audc noise pulse))
  (if (= audc 0)
      0
      (case (ash audc -2)
        (0 (if (= pulse #x0F) 0 (logxor (logand (logxor pulse (ash pulse -1)) 1) 1)))
        (1 (logxor (ash pulse -3) 1))
        (2 (logxor (logand noise 1) 1))
        (t (if (and (= (logand pulse 2) 0) (or (= (logand pulse 4) 0) (= (logand pulse 8) 8))) 1 0)))))

(defvoice tia-channel (ch 2)
  (:every (aref *tia-audf* ch) :match (aref *tia-div* ch) 5)
  (:let (audc u8 (aref *tia-audc* ch)) (noise u8 (aref *tia-noise* ch)) (pulse u8 (aref *tia-pulse* ch)))
  (:shift (aref *tia-noise* ch) :right 5 (tia-noise-in audc noise pulse))
  (:while (= (tia-pulse-shifts-p audc noise) 1))
  (:shift (aref *tia-pulse* ch) :right 4 (tia-pulse-in audc noise pulse))
  (:on-off (= (logand (aref *tia-pulse* ch) 1) 0) (aref *tia-audv* ch)))

(defun tiasound-level (ch)
  "channel CH's level now, 0..15"
  (declare (type u8 ch))
  (voice-now tia-channel))

(defsoundchip tiasound :divider 114 :reset (tiasound-reset) :step (tiasound-step) :out ((tiasound-mix)) :voices (tia-channel))
