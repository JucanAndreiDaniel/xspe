;;;; exec.lisp - SM53 as a guest: the executor, decoder and one thread's step.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every file with DEFSM53s. A step fetches the 64-bit
;;;; little-endian word at pc, and runs it only when its guard holds: the
;;;; predicate at 16-18, negated by bit 19 (ScarletNX forms.c). Maxwell's
;;;; scheduling words (every fourth word from a 32-byte boundary) are the
;;;; caller's: a run loop skips them.

(in-package :isa.sm53)

(defun sm53-illegal (cpu insn)
  (declare (type sm53 cpu) (type (unsigned-byte 64) insn) (ignore insn))
  (setf (sm53-exc cpu) +exc-illegal+))

(define-executor sm53-execute sm53 :illegal sm53-illegal)
(define-decoder sm53-decode sm53)

(defun sm53-step (cpu)
  (declare (type sm53 cpu))
  (let ((insn (gl-load 64 (sm53-pc cpu))))
    (setf (sm53-npc cpu) (wrap 64 (+ (sm53-pc cpu) 8)))
    (when (/= (logxor (pred (bit-field insn 16 3)) (bit-at insn 19)) 0)
      (sm53-execute cpu insn))
    (when (= (sm53-exc cpu) 0)
      (setf (sm53-pc cpu) (sm53-npc cpu)))))
