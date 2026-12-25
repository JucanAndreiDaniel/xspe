;;;; exec.lisp - AVR as a guest: executor, decoder, step and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every file with DEFAVRs. One step fetches the 16-bit
;;;; little-endian word at word-address pc, sets npc to pc + 1, runs the
;;;; instruction (2-word instructions fetch word 2 at npc and advance npc
;;;; further; taken branches and skips overwrite npc), and commits npc to pc
;;;; when no exception is pending.

(in-package :isa.avr)

(defun avr-illegal (cpu insn)
  (declare (type avr cpu) (type (unsigned-byte 16) insn) (ignore insn))
  (with-isa (avr) (raise :illegal)))

(define-executor avr-execute avr :illegal avr-illegal)
(define-decoder avr-decode avr)

(defun avr-fetch (word-addr)
  "Fetch the 16-bit little-endian instruction word at flash word address WORD-ADDR."
  (declare (type (unsigned-byte 32) word-addr))
  (avr-flash-read16 word-addr))

(defun avr-step (cpu)
  (declare (type avr cpu))
  (with-isa (avr)
    (let ((insn (avr-fetch (insn-pc))))
      (step-begin)
      (avr-execute cpu insn)
      (when (= (avr-exc cpu) 0)
        (step-end)))))

(define-isa-run-loop avr-run :state avr :step avr-step :stop-pc (avr-pc cpu) :until (/= (avr-exc cpu) 0))
