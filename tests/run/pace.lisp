;; a machine for the pace test (pace.cmake): a frame every 16667 virtual microseconds, run a frame at a time up to
;; the time the run loop allows; with --slow each virtual millisecond takes 10 ms of real time, a tenth of real speed

(defpackage :pacetest
  (:use :cl :core :lib :run))

(in-package :pacetest)

(declaim (type u64 *opt-slow* *clock*))
(defparameter *opt-slow* 0)
(defparameter *clock* 0)

(define-machine-options "IMAGE: anything (the test machine boots nothing)"
  (:flag "--slow" *opt-slow* "a tenth of real speed"))

(defun machine-boot () 0)
(defun machine-clock () *clock*)
(defun machine-frames () (floor *clock* 16667))

(defun machine-run (until)
  (declare (type u64 until))
  (if (= *opt-slow* 1)
      (progn (host-sleep-usec 10000) (setq *clock* (+ *clock* 1000)))
      (setq *clock* (min until (+ *clock* 16667))))
  +run-go+)

(define-machine-entry)
