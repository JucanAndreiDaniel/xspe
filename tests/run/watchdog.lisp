;; a machine for the watchdog test (watchdog.cmake): each run turn takes 1 ms
;; of real time and runs 1000 instructions; with --livelock no frame is ever
;; shown (a guest whose threads run on and show nothing), otherwise one a turn.
;; Its stall dump says so, so that the test sees it called once.

(defpackage :wdtest
  (:use :cl :core :lib :run))

(in-package :wdtest)

(declaim (type u64 *opt-livelock* *wd-test-frames* *wd-test-insns*))
(defparameter *opt-livelock* 0)
(defparameter *wd-test-frames* 0)
(defparameter *wd-test-insns* 0)

(define-machine-options "IMAGE: anything (the test machine boots nothing)"
  (:flag "--livelock" *opt-livelock* "never show a frame"))

(defun machine-boot () 0)
(defun machine-frames () *wd-test-frames*)
(defun machine-insns () *wd-test-insns*)

(defun machine-run (until)
  (declare (type u64 until) (ignorable until))
  (host-sleep-usec 1000)
  (setq *wd-test-insns* (+ *wd-test-insns* 1000))
  (when (= *opt-livelock* 0)
    (setq *wd-test-frames* (+ *wd-test-frames* 1)))
  +run-go+)

(defun machine-stall-dump ()
  (host-write-string "dump: the test machine's threads, at ")
  (host-write-udec *wd-test-insns*)
  (host-write-string " instructions")
  (host-newline)
  nil)

(defun machine-summary (real-us)
  (declare (type u64 real-us) (ignorable real-us))
  (host-write-string "run: summary")
  (host-newline)
  nil)

(define-machine-entry)
