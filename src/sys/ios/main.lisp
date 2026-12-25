;;;; main.lisp - iOS AArch64 EL0 HLE as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.ios.main
  (:use :cl :core :lib :isa.a64 :sys.ios :run))

(in-package :sys.ios.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: an ARM64 Mach-O 64-bit executable or raw AArch64 binary"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the 320x240 display every N frames (default 0: never)"))

(define-state :packages (:os.darwin :sys.ios))

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun virtual-usec () (ios-clock-usec))
(defun machine-size () (ios-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec)
                         :loaded ((apply-options) (rec-reset-if-any)))

(defun machine-peek (address)
  (declare (type u32 address))
  (ios-peek32 address))

(defun machine-boot ()
  (apply-options)
  (ios-reset)
  (let ((r (ios-load-file *opt-image*)))
    (when (= r 0) (ios-boot))
    r))

(defun machine-open ()
  (present:present-video-mode +screen-w+ +screen-h+ 320 240)
  0)

(defun machine-run (until)
  (declare (type u64 until) (ignore until))
  (setq *frame-limit* (wrap 64 (+ *frames* 1)) *insn-limit* *opt-insns* *ios-stop* 0)
  (ios-run)
  (cond ((= *ios-stop* 2) +run-exit+)
        ((= *ios-stop* 3) +run-fault+)
        (t +run-go+)))

(defun machine-exit-status ()
  (wrap 32 *exit-code*))

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " pc " (hex (a64-pc *cpu*) 10) " bsd " (udec *bsd-calls*)
       " mach " (udec *mach-calls*) " libsys " (udec *libsys-calls*))
  nil)

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (ios-flush-console)
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", frames " (udec *frames*)
         ", bsd " (udec *bsd-calls*) ", mach " (udec *mach-calls*)
         ", libsys " (udec *libsys-calls*) ", exit " (udec *exit-code*)
         ", pc " (hex (a64-pc *cpu*) 10))
    (say-run-times virtual real-us *frames* *insns*)
    (rec-say-summary))
  nil)

(define-machine-entry)
