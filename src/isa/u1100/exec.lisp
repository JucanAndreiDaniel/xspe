;;;; exec.lisp - the UNIVAC 1100 as a guest: per model, the executor, the decoder, the step and the run.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; For each model M:
;;;;   (M-execute cpu insn)  run the word INSN
;;;;   (M-decode insn)       its instruction's index in M, or -1
;;;;   (M-step cpu)          the word at P, npc = P + 1, the body, then the
;;;;                         target of each EX in turn, P <- npc
;;;;   (M-run cpu max)       steps until an exception or MAX steps -> the steps
;;;;
;;;; An illegal code (00, 07, 033, 037, 072-12, 072-17, 077, and each code
;;;; that the model has not) leaves the exception :illegal and P at it.
;;;; EX runs its target in the same step, with P not moved ([U1108-R1]
;;;; 72-10): a skip or a jump of the target is relative to the EX. The EX
;;;; chain has no bound, as on the machine.

(in-package :isa.u1100)

(defun u1100-illegal (cpu insn)
  (declare (type u1100 cpu))
  (setf (u1100-exc cpu) +exc-illegal+ (u1100-bad cpu) insn (u1100-npc cpu) (u1100-pc cpu))
  nil)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun u1100-cpu-forms (m)
    (let ((isa (u1100-model-isa m)))
      `((define-executor ,(u1100-sym isa "EXECUTE") ,isa :illegal u1100-illegal)
        (define-decoder ,(u1100-sym isa "DECODE") ,isa)
        (defun ,(u1100-sym isa "STEP") (cpu)
          (declare (type u1100 cpu))
          (with-isa (,isa)
            (let ((insn (u1100-word cpu (u1100-pc cpu))))
              (declare (type (unsigned-byte 64) insn))
              (setf (u1100-npc cpu) (wrap (model-value :addr-bits) (+ (u1100-pc cpu) 1)))
              (loop
                (setf (u1100-ex cpu) 0)
                (,(u1100-sym isa "EXECUTE") cpu (wrap 36 insn))
                (when (or (= (u1100-ex cpu) 0) (/= (u1100-exc cpu) 0)) (return))
                (setq insn (u1100-exw cpu)))
              (step-end)))
          nil)
        (defun ,(u1100-sym isa "STEP-SYS") (cpu)
          "System-mode step: tick clock, poll IRQs, fetch via SLR/BDT, execute EX chain, deliver ASA/ICS faults."
          (declare (type u1100 cpu))
          (u1100-tick-clock cpu)
          (when (/= (u1100-check-irqs cpu) 0)
            (return-from ,(u1100-sym isa "STEP-SYS") nil))
          (with-isa (,isa)
            (let ((insn (u1100-sys-fetch cpu (u1100-pc cpu) (model-value :addr-bits))))
              (declare (type (unsigned-byte 64) insn))
              (setf (u1100-npc cpu) (wrap (model-value :addr-bits) (+ (u1100-pc cpu) 1)))
              (when (= (u1100-exc cpu) 0)
                (loop
                  (setf (u1100-ex cpu) 0)
                  (,(u1100-sym isa "EXECUTE") cpu (wrap 36 insn))
                  (when (or (= (u1100-ex cpu) 0) (/= (u1100-exc cpu) 0)) (return))
                  (setq insn (u1100-exw cpu))))
              (if (= (u1100-exc cpu) 0)
                  (step-end)
                  (u1100-deliver-exc cpu))))
          nil)
        (defun ,(u1100-sym isa "RUN-SYS") (cpu max)
          "Run up to MAX steps in system mode, stopping on HALT or refused exceptions."
          (declare (type u1100 cpu) (type (unsigned-byte 32) max))
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (= (u1100-exc cpu) +exc-halt+)
                        (= (u1100-exc cpu) +exc-refused+)
                        (= (u1100-exc cpu) +exc-float+)
                        (>= n max))
                (return n))
              (,(u1100-sym isa "STEP-SYS") cpu)
              (setq n (+ n 1)))))
        (defun ,(u1100-sym isa "RUN") (cpu max)
          (declare (type u1100 cpu) (type (unsigned-byte 32) max))
          (let ((n 0))
            (declare (type (unsigned-byte 32) n))
            (loop
              (when (or (/= (u1100-exc cpu) 0) (>= n max)) (return n))
              (,(u1100-sym isa "STEP") cpu)
              (setq n (+ n 1)))))))))

(defmacro define-u1100-cpus ()
  `(progn ,@(loop for m in (u1100-models) append (u1100-cpu-forms m))))

(define-u1100-cpus)
