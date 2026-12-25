;;;; exec.lisp - Uxn as a guest: the executor, the decoder, the fetch, the step, the run and a vector's evaluation.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (uxn-length op)        the bytes of the instruction of opcode OP: 3 for
;;;;                          JCI JMI JSI LIT2 LIT2r, 2 for LIT LITr, else 1
;;;;   (uxn-fetch pc)         the instruction word at PC: the opcode, the byte
;;;;                          at pc+1 in bits 8-15 and at pc+2 in bits 16-23,
;;;;                          each address mod 2^16
;;;;   (uxn-execute cpu word) the instruction (sem.lisp)
;;;;   (uxn-decode word)      its index (every opcode is an instruction)
;;;;   (uxn-step cpu)         one instruction: npc past it, the instruction
;;;;                          (a jump writes npc), pc <- npc. BRK leaves
;;;;                          +exc-brk+ pending, the pc at it
;;;;   (uxn-run cpu max)      steps until an exception is pending or MAX
;;;;                          instructions ran -> the instructions that ran
;;;;   (uxn-eval cpu vector max)  [UXN11]'s uxn_eval: from VECTOR to the BRK
;;;;                          that ends it (exc cleared again), or MAX
;;;;                          instructions -> those that ran, BRK counted
;;;;   (uxn-reset cpu)        the stacks and the device page cleared, the
;;;;                          pointers 0 ([UXN11] system_reboot); the memory
;;;;                          is the loader's

(in-package :isa.uxn)

(define-executor uxn-execute uxn)
(define-decoder uxn-decode uxn)

(defun uxn-length (op)
  (declare (type (unsigned-byte 8) op))
  (case op
    ((#x20 #x40 #x60 #xa0 #xe0) 3)
    ((#x80 #xc0) 2)
    (otherwise 1)))

(defun uxn-fetch (pc)
  (declare (type (unsigned-byte 16) pc))
  (with-isa (uxn)
    (the (unsigned-byte 24)
         (logior (ram pc) (ash (ram (+ pc 1)) 8) (ash (ram (+ pc 2)) 16)))))

(defun uxn-step (cpu)
  (declare (type uxn cpu))
  (with-isa (uxn)
    (let ((word (uxn-fetch (uxn-pc cpu))))
      (step-begin (uxn-length (logand word #xff)))
      (uxn-execute cpu word)
      (when (= (uxn-exc cpu) +exc-none+)
        (step-end))))
  nil)

(define-isa-run-loop uxn-run :state uxn :step uxn-step :max-type (unsigned-byte 64) :until (/= (uxn-exc cpu) +exc-none+))

(defun uxn-eval (cpu vector max)
  (declare (type uxn cpu) (type (unsigned-byte 16) vector) (type (unsigned-byte 64) max))
  (setf (uxn-pc cpu) vector (uxn-exc cpu) +exc-none+)
  (let ((n (uxn-run cpu max)))
    (when (= (uxn-exc cpu) +exc-brk+)
      (setf (uxn-exc cpu) +exc-none+))
    n))

(defun uxn-reset (cpu)
  (declare (type uxn cpu))
  (dotimes (i 256)
    (uxn-set-wst8 i 0)
    (uxn-set-rst8 i 0)
    (uxn-set-dev8 i 0))
  (setf (uxn-pc cpu) #x100 (uxn-npc cpu) #x100 (uxn-wsp cpu) 0 (uxn-rsp cpu) 0 (uxn-exc cpu) +exc-none+)
  nil)
