;;;; exec.lisp - SM86 as a guest: the executor, decoder and one warp's step.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A step fetches the 128-bit little-endian word at pc and runs it for each
;;;; active lane in which its guard holds: the predicate at 12-14, negated by
;;;; bit 15 (ScarletNX sm86_decode.c). This loop is where the warp width
;;;; (+WARP+, state.lisp) enters. A uniform instruction's guard is a uniform
;;;; predicate (not written yet).

(in-package :isa.sm86)

(defun sm86-illegal (cpu insn)
  (declare (type sm86 cpu) (type (unsigned-byte 128) insn) (ignore insn))
  (setf (sm86-exc cpu) +exc-illegal+))

(define-executor sm86-execute sm86 :illegal sm86-illegal)
(define-decoder sm86-decode sm86)

(defun sm86-step (cpu)
  (declare (type sm86 cpu))
  (let ((insn (gl-load 128 (sm86-pc cpu))))
    (setf (sm86-npc cpu) (wrap 64 (+ (sm86-pc cpu) 16)))
    (dotimes (lane +warp+)
      (when (and (= (sm86-exc cpu) 0) (= (bit-at (sm86-mask cpu) lane) 1))
        (setf (sm86-lane cpu) lane)
        (when (/= (logxor (pred (bit-field insn 12 3)) (bit-at insn 15)) 0)
          (sm86-execute cpu insn))))
    (when (= (sm86-exc cpu) 0)
      (setf (sm86-pc cpu) (sm86-npc cpu)))))
