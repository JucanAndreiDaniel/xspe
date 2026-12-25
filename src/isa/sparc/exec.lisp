;;;; exec.lisp - SPARC v7/v8/v9 guest executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.sparc)

(defun sparc-illegal (cpu insn)
  (declare (type sparc cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (sparc) (raise :illegal)))

(define-executor sparc-execute sparc :illegal sparc-illegal)
(define-decoder sparc-decode sparc)

(defun sparc-fetch (addr)
  "Fetch 32-bit big-endian instruction word at ADDR."
  (declare (type (unsigned-byte 64) addr))
  (sparc-load 32 (sparc-mask-addr addr)))

(defun sparc-reset-pc (cpu addr)
  "Set PC to ADDR and initialise NPC = ADDR + 4, NNPC = ADDR + 8, JMP = 0, EXC = 0."
  (declare (type sparc cpu) (type (unsigned-byte 64) addr))
  (let ((a (sparc-mask-addr addr)))
    (setf (sparc-pc cpu) a
          (sparc-npc cpu) (sparc-mask-addr (+ a 4))
          (sparc-nnpc cpu) (sparc-mask-addr (+ a 8))
          (sparc-jmp cpu) 0
          (sparc-exc cpu) 0
          (sparc-trap-num cpu) 0))
  nil)

(defun sparc-step (cpu)
  (declare (type sparc cpu))
  (with-isa (sparc)
    (let ((insn (sparc-sys-fetch cpu (insn-pc))))
      (step-begin)
      (when (= (sparc-exc cpu) 0)
        (sparc-execute cpu insn))
      (when (= (sparc-exc cpu) 0)
        (setf (sparc-tick cpu) (wrap 64 (+ (sparc-tick cpu) 1)))
        (step-end)
        (unless (model-has :v9)
          (setf (sparc-pc cpu) (wrap 32 (sparc-pc cpu))
                (sparc-npc cpu) (wrap 32 (sparc-npc cpu))
                (sparc-nnpc cpu) (wrap 32 (sparc-nnpc cpu))))))))

(defun sparc-step-sys (cpu)
  "Execute one SPARC instruction in full system mode (MMU fetch, interrupt poll, TBR/TBA trap delivery)."
  (declare (type sparc cpu))
  (when (/= (sparc-error-mode cpu) 0)
    (return-from sparc-step-sys nil))
  (when (/= (sparc-check-interrupts cpu) 0)
    (return-from sparc-step-sys nil))
  (sparc-step cpu)
  (when (/= (sparc-exc cpu) 0)
    (sparc-deliver-trap cpu))
  nil)

(define-isa-run-loop sparc-run :state sparc :step sparc-step :stop-pc (sparc-pc cpu) :stop-type (unsigned-byte 64) :mask-stop (sparc-mask-addr stop) :until (/= (sparc-exc cpu) 0))

(define-isa-run-loop sparc-run-sys :state sparc :step sparc-step-sys :stop-pc (sparc-pc cpu) :stop-type (unsigned-byte 64) :mask-stop (sparc-mask-addr stop) :until (/= (sparc-error-mode cpu) 0))
