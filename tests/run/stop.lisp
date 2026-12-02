;; a machine that never ends, for the stop test (stop.cmake): its run goes on
;; until a signal asks it to stop; with --stuck its run never returns, so only
;; the binary's grace period ends it

(defpackage :stoptest
  (:use :cl :core :lib :run))

(in-package :stoptest)

(declaim (type u64 *opt-stuck*))
(defparameter *opt-stuck* 0)

(define-machine-options "IMAGE: anything (the test machine boots nothing)"
  (:flag "--stuck" *opt-stuck* "the run never returns to the loop"))

(defun machine-boot () 0)

(defun machine-run (until)
  (declare (type u64 until) (ignorable until))
  (if (= *opt-stuck* 1)
      (loop (host-sleep-usec 100000))
      (host-sleep-usec 1000))
  +run-go+)

(defun machine-summary (real-us)
  (declare (type u64 real-us) (ignorable real-us))
  (host-write-string "run: summary")
  (host-newline)
  nil)

(define-machine-entry)
