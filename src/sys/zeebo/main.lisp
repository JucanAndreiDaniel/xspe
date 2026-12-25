;;;; main.lisp - Zeebo as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.zeebo.main
  (:use :cl :core :lib :isa.a32 :os.brew :sys.zeebo :run))

(in-package :sys.zeebo.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: a BREW .MOD container, ARM ELF32 (.elf) or raw ARMv6 binary"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the display every N frames (default 0: never)"))

(define-state :packages (:sys.zeebo :os.brew))

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  nil)

(defun virtual-usec () (zeebo-clock-usec))
(defun machine-size () (zeebo-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec)
                         :loaded ((apply-options) (rec-reset-if-any)))

(defun machine-peek (address)
  (declare (type u32 address))
  (zb-peek32 address))

(defun machine-boot ()
  (apply-options)
  (zeebo-reset)
  (let ((r (zeebo-load-file *opt-image*)))
    (when (= r 0) (zeebo-boot))
    r))

(defun machine-open ()
  (present:present-video-mode *mdp-w* *mdp-h* 320 240)
  0)

(define-machine-frame zeebo-run *zeebo-stop* *frame-limit* *insn-limit* :exit-code *exit-code*)

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " pc " (hex (arm-pc *cpu*) 8) " brew " (udec *brew-calls*))
  nil)

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", frames " (udec *frames*)
         ", brew " (udec *brew-calls*) ", exit " (udec *exit-code*)
         ", pc " (hex (arm-pc *cpu*) 8))
    (say-run-times virtual real-us *frames* *insns*)
    (rec-say-summary))
  nil)

(define-machine-entry)
