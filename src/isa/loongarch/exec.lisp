;;;; exec.lisp - LoongArch decoder, executor, single-step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.loongarch)

(defun la-illegal (cpu insn)
  (declare (type loongarch cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (loongarch) (raise :illegal)))

(define-decoder la-decode loongarch)
(define-executor la-exec loongarch :illegal la-illegal)
(define-index-executor la-exec-index loongarch :illegal la-illegal)

(defun la-step (cpu)
  "Fetch, decode and execute one 32-bit little-endian LoongArch instruction at PC."
  (declare (type loongarch cpu))
  (with-isa (loongarch)
    (let* ((pc (loongarch-pc cpu))
           (word (mem 32 pc)))
      (setf (loongarch-npc cpu) (la-addr (+ pc 4)))
      (la-exec cpu word)
      (setf (loongarch-pc cpu) (loongarch-npc cpu))
      (setf (loongarch-timer cpu) (wrap 64 (+ (loongarch-timer cpu) 1)))
      nil)))

(define-isa-run-loop la-run :state loongarch :step la-step :while (= (loongarch-exc cpu) +exc-none+))
