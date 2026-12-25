;;;; pace.lisp - a machine's virtual clock kept to the host's real one.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A machine keeps time on a virtual clock (microseconds) that advances with
;;;; the instructions it runs and jumps forward while it idles. Run as fast
;;;; as the host goes, that clock races ahead of real time; paced, the run
;;;; loop never lets it get more than *PACE-SLACK* ahead:
;;;;
;;;;   (pace-reset v)     now is virtual time V
;;;;   (pace-limit)       the virtual time the machine may run to right now
;;;;   (pace-wait v)      sleep until real time has caught up with virtual V
;;;;
;;;; A machine slower than real time is never held back: its clock just
;;;; falls behind (the game runs slowly, as on a loaded console), and never
;;;; tries to catch up later.

(in-package :run)

(declaim (type u64 *pace-start* *pace-virtual* *pace-slack*))
(defparameter *pace-start* 0)      ; real microseconds at the reset
(defparameter *pace-virtual* 0)    ; the virtual time at the reset
(defparameter *pace-slack* 2000)   ; how far ahead of real time the virtual clock may be

(defun pace-real-usec ()
  "real microseconds since the reset"
  (wrap 64 (- (host-real-usec) *pace-start*)))

(defun pace-reset (virtual)
  (declare (type u64 virtual))
  (setq *pace-start* (host-real-usec) *pace-virtual* virtual)
  nil)

(defun pace-limit ()
  "the virtual time the machine may run to now"
  (wrap 64 (+ *pace-virtual* (pace-real-usec) *pace-slack*)))

(defun pace-wait (virtual)
  "sleep until real time has caught up with VIRTUAL, less the slack"
  (declare (type u64 virtual))
  (let ((due (if (> virtual *pace-virtual*) (- virtual *pace-virtual*) 0))
        (real (pace-real-usec)))
    (when (> due (+ real *pace-slack*))
      (with-time-bucket-void (:wait)
        (host-sleep-usec (- due real))))
    nil))

;;; The frame's table (docs/hostisa.md, "The run time"): in a build whose command-ISA table drives the run loop
;;; (HOST-FRAME-ON), a guest frame runs at once from its start to its end, and the run loop waits between two
;;; frames only, in the one deadline wait the table times (HOST-FRAME-WAIT: the vblank the next frame aims at
;;; less its lead). Within a frame the virtual clock may run *FRAME-AHEAD* ahead of real time; a guest that
;;; shows no frame for that long (booting) is paced as above.

(declaim (type u64 *frame-ahead*))
(defparameter *frame-ahead* 100000)   ; microseconds a frame may run ahead of real time

(defun pace-due (v)
  "the real time (HOST-REAL-USEC's) at which virtual time V is due, less the slack"
  (declare (type u64 v))
  (progn
    (if (> v (+ *pace-virtual* *pace-slack*))
        (wrap 64 (+ *pace-start* (- v *pace-virtual* *pace-slack*)))
        *pace-start*)))

(defun frame-limit ()
  "the virtual time a frame may run to now, with the table"
  (wrap 64 (+ (pace-limit) *frame-ahead*)))
