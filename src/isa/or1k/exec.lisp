;;;; exec.lisp - OpenRISC 1000 as a guest: executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.or1k)

(defun or1k-illegal (cpu insn)
  (declare (type or1k cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (or1k) (raise :illegal)))

(define-executor or1k-execute or1k :illegal or1k-illegal)
(define-decoder or1k-decode or1k)

(defun or1k-fetch (addr)
  "Fetch 32-bit big-endian instruction word at ADDR."
  (declare (type (unsigned-byte 32) addr))
  (or1k-load 32 addr))

(defun or1k-reset-pc (cpu addr)
  "Set PC to ADDR and initialise NPC = ADDR + 4, JMP = 0, EXC = 0."
  (declare (type or1k cpu) (type (unsigned-byte 32) addr))
  (setf (or1k-pc cpu) (wrap 32 addr)
        (or1k-npc cpu) (wrap 32 (+ addr 4))
        (or1k-nnpc cpu) (wrap 32 (+ addr 8))
        (or1k-jmp cpu) 0
        (or1k-exc cpu) 0)
  nil)

(defun or1k-step (cpu)
  (declare (type or1k cpu))
  (with-isa (or1k)
    (let ((insn (or1k-fetch (insn-pc))))
      (step-begin)
      (or1k-execute cpu insn)
      (when (= (or1k-exc cpu) 0)
        (setf (or1k-ppc cpu) (or1k-pc cpu))
        (step-end)))))

(defun or1k-step-sys (cpu)
  "Execute one OpenRISC 1000 instruction in system mode (Tick Timer, PIC, IMMU fetch, exception vectors)."
  (declare (type or1k cpu))
  (or1k-tick-timer cpu 1)
  (when (/= (or1k-check-interrupts cpu) 0)
    (return-from or1k-step-sys nil))
  (with-isa (or1k)
    (let ((insn (or1k-sys-fetch cpu (insn-pc))))
      (step-begin)
      (when (= (or1k-exc cpu) 0)
        (or1k-execute cpu insn))
      (if (= (or1k-exc cpu) 0)
          (progn
            (setf (or1k-ppc cpu) (or1k-pc cpu))
            (step-end))
          (or1k-deliver-exception cpu))))
  nil)

(define-isa-run-loop or1k-run :state or1k :step or1k-step :stop-pc (or1k-pc cpu) :until (/= (or1k-exc cpu) 0))

(define-isa-run-loop or1k-run-sys :state or1k :step or1k-step-sys :stop-pc (or1k-pc cpu) :until nil)
