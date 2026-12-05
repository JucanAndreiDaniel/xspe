;; a machine for the command line's test (options.cmake): it boots nothing and
;; shows a frame a turn. Its options are one of each kind the declaration has
;; (a flag, numbers with a range and with a list of values, a path, a setting
;; with no option), and one that the machine refuses without another.

(defpackage :opttest
  (:use :cl :core :lib :run))

(in-package :opttest)

(declaim (type u64 *opt-alpha* *opt-cpi* *opt-rdram* *opt-check* *opt-test-frames*) (type u32 *opt-bios*))
(defparameter *opt-alpha* 0)
(defparameter *opt-cpi* 2)
(defparameter *opt-rdram* 8)
(defparameter *opt-check* 0)
(defparameter *opt-bios* arg-none)
(defparameter *opt-test-frames* 0)

(define-machine-options "IMAGE: anything (the test machine boots nothing)"
  (:flag "--alpha" *opt-alpha* "a flag")
  (:number "--cpi" *opt-cpi* "N" "a number of a range (default 2)" :range (1 64))
  (:number "--rdram" *opt-rdram* "MIB" "a number of a list (default 8)" :one-of (4 8))
  (:number "--check" *opt-check* "N" "with --alpha: a number the machine refuses without it")
  (:path "--bios" *opt-bios* "FILE" "a path")
  (:env "OPTTEST_RECORD" "FILE" "a setting with no option"))

(defun machine-options-check ()
  (if (and (/= *opt-check* 0) (= *opt-alpha* 0))
      (progn (option-error (host-write-string "--check compares what --alpha makes, and --alpha is not given"))
             -1)
      0))

(defun machine-boot ()
  (host-write-string "boot: cpi ")
  (host-write-udec *opt-cpi*)
  (host-write-string " rdram ")
  (host-write-udec *opt-rdram*)
  (host-newline)
  0)

(defun machine-frames () *opt-test-frames*)

(defun machine-run (until)
  (declare (type u64 until) (ignorable until))
  (setq *opt-test-frames* (+ *opt-test-frames* 1))
  +run-go+)

(define-machine-entry)
