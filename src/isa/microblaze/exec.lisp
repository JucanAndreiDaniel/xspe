;;;; exec.lisp - MicroBlaze as a guest: executor, decoder, user & system step and run loops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.microblaze)

(defun mb-illegal (cpu insn)
  (declare (type microblaze cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (microblaze) (raise :illegal)))

(define-executor mb-execute microblaze :illegal mb-illegal)
(define-decoder mb-decode microblaze)

(defun mb-fetch (addr)
  "Fetch 32-bit instruction word at physical ADDR in the active model's byte order."
  (declare (type (unsigned-byte 32) addr))
  (mb-load 32 addr))

(defun mb-reset-pc (cpu addr)
  "Set PC to ADDR and initialise NPC = ADDR + 4, NNPC = ADDR + 8, IMM/JMP/EXC = 0."
  (declare (type microblaze cpu) (type (unsigned-byte 32) addr))
  (setf (mb-pc cpu) (wrap 32 addr)
        (mb-npc cpu) (wrap 32 (+ addr 4))
        (mb-nnpc cpu) (wrap 32 (+ addr 8))
        (mb-jmp cpu) 0
        (mb-in-delay cpu) 0
        (mb-btr-next cpu) 0
        (mb-imm-valid cpu) 0
        (mb-imm-val cpu) 0
        (mb-imm-set cpu) 0
        (mb-exc cpu) 0)
  nil)

(defun mb-step (cpu)
  "Execute one MicroBlaze instruction; leaves mb-exc non-zero on fault."
  (declare (type microblaze cpu))
  (with-isa (microblaze)
    (setf (mb-imm-set cpu) 0)
    (let ((insn (mb-vfetch cpu (insn-pc))))
      (when (= (mb-exc cpu) 0)
        (step-begin)
        (mb-execute cpu insn)
        (when (= (mb-exc cpu) 0)
          (mb-check-stack cpu))
        (when (= (mb-exc cpu) 0)
          (when (= (mb-imm-set cpu) 0)
            (setf (mb-imm-valid cpu) 0))
          (let ((took-delay (mb-jmp cpu))
                (target (mb-nnpc cpu)))
            (step-end)
            (setf (mb-in-delay cpu) took-delay
                  (mb-btr-next cpu) (if (/= took-delay 0) target 0))))))))

(defun mb-step-sys (cpu)
  "Execute one MicroBlaze step in system mode with interrupt/break polling and exception dispatch."
  (declare (type microblaze cpu))
  (when (= (mb-check-pending cpu) 0)
    (mb-step cpu)
    (let ((code (mb-exc cpu)))
      (when (/= code 0)
        (mb-take-exception cpu code))))
  nil)

(define-isa-run-loop mb-run :state microblaze :step mb-step :stop-pc (mb-pc cpu) :until (/= (mb-exc cpu) 0))
(define-isa-run-loop mb-run-sys :state microblaze :step mb-step-sys :stop-pc (mb-pc cpu))
