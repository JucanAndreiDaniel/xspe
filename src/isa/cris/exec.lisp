;;;; exec.lisp - Axis CRIS v10 / v32 decoder, executor, delay-slot step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every file with DEFCRISes. One step fetches the 16-bit
;;;; little-endian opcode word at PC, sets NPC = PC + 2 (instructions with inline
;;;; immediates advance NPC by 2 or 4 more bytes), executes the instruction, and
;;;; commits PC: if this step was a branch delay slot, PC <- delay-pc; otherwise
;;;; PC <- NPC.

(in-package :isa.cris)

(defun cris-illegal (cpu insn)
  (declare (type cris cpu) (type (unsigned-byte 16) insn) (ignore insn))
  (with-isa (cris) (raise :illegal)))

(define-executor cris-execute cris :illegal cris-illegal)
(define-decoder cris-decode cris)

(defun cris-fetch16 (addr)
  "Fetch 16-bit little-endian instruction word at byte address ADDR."
  (declare (type (unsigned-byte 32) addr))
  (with-isa (cris) (mem 16 addr)))

(defun cris-step (cpu)
  (declare (type cris cpu))
  (let* ((pc (cris-pc cpu))
         (in-delay (cris-delay-active cpu))
         (target (cris-delay-pc cpu))
         (insn (cris-fetch16 pc)))
    (setf (cris-delay-active cpu) 0
          (cris-npc cpu) (wrap 32 (+ pc 2)))
    (with-isa (cris)
      (feature-case
        (:crisv10 (setf (aref (cris-r cpu) 15) (cris-npc cpu)))
        (t nil)))
    (cris-execute cpu insn)
    (when (= (cris-exc cpu) 0)
      (let ((next-pc (if (/= in-delay 0) target (cris-npc cpu))))
        (setf (cris-pc cpu) next-pc)
        (with-isa (cris)
          (feature-case
            (:crisv10 (setf (aref (cris-r cpu) 15) next-pc))
            (t nil))))))
  nil)

(define-isa-run-loop cris-run :state cris :step cris-step :stop-pc (cris-pc cpu) :stop-guard (= (cris-delay-active cpu) 0) :until (/= (cris-exc cpu) 0))
