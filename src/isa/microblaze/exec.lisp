;;;; exec.lisp - MicroBlaze as a guest: executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.microblaze)

(defun mb-illegal (cpu insn)
  (declare (type microblaze cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (microblaze) (raise :illegal)))

(define-executor mb-execute microblaze :illegal mb-illegal)
(define-decoder mb-decode microblaze)

(defun mb-fetch (addr)
  "Fetch 32-bit instruction word at ADDR in the active model's byte order."
  (declare (type (unsigned-byte 32) addr))
  (mb-load 32 addr))

(defun mb-reset-pc (cpu addr)
  "Set PC to ADDR and initialise NPC = ADDR + 4, NNPC = ADDR + 8, IMM/JMP/EXC = 0."
  (declare (type microblaze cpu) (type (unsigned-byte 32) addr))
  (setf (mb-pc cpu) (wrap 32 addr)
        (mb-npc cpu) (wrap 32 (+ addr 4))
        (mb-nnpc cpu) (wrap 32 (+ addr 8))
        (mb-jmp cpu) 0
        (mb-imm-valid cpu) 0
        (mb-imm-val cpu) 0
        (mb-imm-set cpu) 0
        (mb-exc cpu) 0)
  nil)

(defun mb-step (cpu)
  (declare (type microblaze cpu))
  (with-isa (microblaze)
    (setf (mb-imm-set cpu) 0)
    (let ((insn (mb-fetch (insn-pc))))
      (step-begin)
      (mb-execute cpu insn)
      (when (= (mb-exc cpu) 0)
        (when (= (mb-imm-set cpu) 0)
          (setf (mb-imm-valid cpu) 0))
        (step-end)))))

(define-isa-run-loop mb-run :state microblaze :step mb-step :stop-pc (mb-pc cpu) :until (/= (mb-exc cpu) 0))
