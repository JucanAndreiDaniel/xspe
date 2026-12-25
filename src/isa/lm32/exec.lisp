;;;; exec.lisp - LatticeMico32 guest executor, decoder, user & system step and run loops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.lm32)

(defun lm32-illegal (cpu insn)
  (declare (type lm32 cpu) (type (unsigned-byte 32) insn) (ignore insn))
  (with-isa (lm32) (raise :illegal)))

(define-executor lm32-execute lm32 :illegal lm32-illegal)
(define-decoder lm32-decode lm32)

(defun lm32-fetch (addr)
  "Fetch 32-bit big-endian instruction word at ADDR."
  (declare (type (unsigned-byte 32) addr))
  (lm32-load 32 addr))

(defun lm32-reset-pc (cpu addr)
  "Set PC to ADDR, NPC = ADDR + 4, EXC = 0."
  (declare (type lm32 cpu) (type (unsigned-byte 32) addr))
  (setf (lm32-pc cpu) (wrap 32 addr)
        (lm32-npc cpu) (wrap 32 (+ addr 4))
        (lm32-exc-entered cpu) 0
        (lm32-exc cpu) 0)
  nil)

(defun lm32-step (cpu)
  "Execute one LatticeMico32 instruction; leaves lm32-exc non-zero on fault."
  (declare (type lm32 cpu))
  (with-isa (lm32)
    (setf (lm32-exc-entered cpu) 0)
    (let ((pc (insn-pc)))
      (if (/= (logand pc 3) 0)
          (raise :ibus-error)
          (let ((insn (lm32-fetch pc)))
            (step-begin)
            (lm32-execute cpu insn)
            (when (= (lm32-exc cpu) 0)
              (setf (aref (lm32-csr cpu) +csr-cc+) (wrap 32 (+ (aref (lm32-csr cpu) +csr-cc+) 1)))
              (step-end)))))))

(defun lm32-step-sys (cpu)
  "Execute one LatticeMico32 step in system mode with IRQ polling, HW breakpoints,
   watchpoints, single-step (DC.SS) and EBA/DEBA vector dispatch."
  (declare (type lm32 cpu))
  (when (= (lm32-check-interrupt cpu) 0)
    (if (/= (lm32-bp-match-p cpu (lm32-pc cpu)) 0)
        (progn
          (setf (lm32-exc-entered cpu) 0)
          (lm32-take-exception cpu +exc-hw-break+))
        (let ((ss (bit-at (aref (lm32-csr cpu) +csr-dc+) 0)))
          (declare (type (unsigned-byte 8) ss))
          (lm32-step cpu)
          (let ((code (lm32-exc cpu)))
            (cond
              ((/= code 0) (lm32-take-exception cpu code))
              ((/= ss 0)
               (setf (lm32-exc-entered cpu) 0)
               (lm32-take-exception cpu +exc-step+)))))))
  nil)

(define-isa-run-loop lm32-run :state lm32 :step lm32-step :stop-pc (lm32-pc cpu) :until (/= (lm32-exc cpu) 0))
(define-isa-run-loop lm32-run-sys :state lm32 :step lm32-step-sys :stop-pc (lm32-pc cpu))
