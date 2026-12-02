;;;; exec.lisp - A64 as a guest: the executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.a64)

(defun a64-illegal (cpu insn)
  (declare (type a64 cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (a64) (raise :illegal)))

(define-executor a64-execute a64 :illegal a64-illegal)
(define-decoder a64-decode a64)

(defun a64-step (cpu)
  (declare (type a64 cpu))
  (with-isa (a64)
    (let ((insn (mem 32 (a64-pc cpu))))
      (step-begin)
      (a64-execute cpu insn)
      (when (= (a64-exc cpu) 0) (step-end)))))

;; step until pc = STOP, an exception, or MAX steps; -> the steps run
(defun a64-run (cpu stop max)
  (declare (type a64 cpu) (type (unsigned-byte 64) stop) (type (unsigned-byte 32) max))
  (let ((n 0))
    (declare (type (unsigned-byte 32) n))
    (loop
      (when (or (= (a64-pc cpu) stop) (/= (a64-exc cpu) 0) (>= n max)) (return n))
      (a64-step cpu)
      (setq n (+ n 1)))))
