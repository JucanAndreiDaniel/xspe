;;;; main.lisp - Xbox 360 as an executable kit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :sys.x360.main
  (:use :cl :core :lib :isa.ppc :os.x360krnl :sys.x360 :run))

(in-package :sys.x360.main)

(declaim (type u64 *opt-hash*))
(defparameter *opt-hash* 0)

(define-machine-options "IMAGE: an uncompressed XEX2 (.xex), big-endian PPC64 ELF64 (.elf) or flat PPC64 binary"
  (:number "--frame-hash" *opt-hash* "N" "print a hash of the display picture every N frames (default 0: never)"))

(define-state :packages (:sys.x360 :os.x360krnl))

(defun apply-options ()
  (setq *fmt-verbose* (min *opt-log* 3)
        *hash-every* *opt-hash*)
  (x360-select-thread *hw-thread*)
  nil)

(defun virtual-usec () (x360-clock-usec))
(defun machine-size () (x360-size))
(define-machine-counters :frames *frames* :insns *insns* :clock (virtual-usec)
                         :loaded ((apply-options) (rec-reset-if-any)))

(defun machine-peek (address)
  (declare (type u32 address))
  (x360-peek32 address))

(defun machine-boot ()
  (apply-options)
  (x360-reset)
  (let ((r (x360-load-file *opt-image*)))
    (when (= r 0) (x360-boot))
    r))

(defun machine-open ()
  (present:present-video-mode *fb-w* *fb-h* 16 9)
  0)

(defun machine-run (until)
  (declare (type u64 until) (ignore until))
  (setq *frame-limit* (wrap 64 (+ *frames* 1)) *insn-limit* *opt-insns* *x360-stop* 0)
  (x360-run)
  (cond ((= *x360-stop* 2) +run-exit+)
        ((= *x360-stop* 3) +run-fault+)
        (t +run-go+)))

(defun machine-exit-status ()
  (wrap 32 *exit-code*))

(defun machine-status ()
  (say 0 "ok frame " (udec *frames*) " insns " (udec *insns*)
       " thr " (udec *hw-thread*) " pc " (hex (wrap 32 (ppu-pc (cur-cpu))) 8)
       " krnl " (udec *krnl-calls*) " swaps " (udec *vd-swap-count*))
  nil)

(defun machine-summary (real-us)
  (declare (type u64 real-us))
  (let ((virtual (virtual-usec)))
    (say 0 "run: instructions " (udec *insns*) ", frames " (udec *frames*)
         ", krnl " (udec *krnl-calls*) ", swaps " (udec *vd-swap-count*)
         ", exit " (udec *exit-code*) ", pc " (hex (wrap 32 (ppu-pc (cur-cpu))) 8))
    (say-run-times virtual real-us *frames* *insns*)
    (rec-say-summary))
  nil)

(define-machine-entry)
