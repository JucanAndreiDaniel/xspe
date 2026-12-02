;;;; exec.lisp - SM53 as a guest: the executor, decoder and one warp's step.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after every file with DEFSM53s. A warp step fetches the 64-bit
;;;; little-endian word at the warp's pc and runs it for each active lane
;;;; (the mask) in which its guard holds: the predicate at 16-18 (pred),
;;;; negated by bit 19 (pred-not) (ScarletNX forms.c). This loop is where the
;;;; warp width (+WARP+, state.lisp) enters: a body is one lane's. A lane's
;;;; exception stops the warp with the pc at the instruction. Maxwell's
;;;; scheduling words (every fourth word from a 32-byte boundary) are the
;;;; caller's: a run loop skips them. Divergent branches (SSY, SYNC) are not
;;;; written yet, so the warp's next pc is the next instruction.

(in-package :isa.sm53)

(defun sm53-illegal (cpu insn)
  (declare (type sm53 cpu) (type (unsigned-byte 64) insn) (ignore insn))
  (with-isa (sm53) (raise :illegal)))

(define-executor sm53-execute sm53 :illegal sm53-illegal)
(define-decoder sm53-decode sm53)

;; one lane's step at PC: its fall-through, then the instruction where the guard holds
(defun sm53-lane-step (cpu insn pc)
  (declare (type sm53 cpu) (type (unsigned-byte 64) insn pc))
  (with-isa (sm53)
    (setf (sm53-pc cpu) pc (sm53-exc cpu) 0)
    (step-begin)
    (when (= (pred-neg (bit-field insn 16 3) (bit-at insn 19)) 1)
      (sm53-execute cpu insn))
    (when (= (sm53-exc cpu) 0) (step-end))))

(defun sm53-warp-step (w)
  (declare (type sm53-warp w))
  (let* ((pc (sm53-warp-pc w))
         (insn (with-isa (sm53) (mem 64 pc))))
    (dotimes (lane +warp+)
      (when (and (= (sm53-warp-exc w) 0) (= (bit-at (sm53-warp-mask w) lane) 1))
        (let ((cpu (aref (sm53-warp-lanes w) lane)))
          (sm53-lane-step cpu insn pc)
          (setf (sm53-warp-exc w) (sm53-exc cpu)))))
    (when (= (sm53-warp-exc w) 0)
      (setf (sm53-warp-pc w) (wrap 64 (+ pc 8))))))
