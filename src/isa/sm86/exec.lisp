;;;; exec.lisp - SM86 as a guest: the executor, decoder and one warp's step.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A warp step fetches the 128-bit little-endian word at the warp's pc and
;;;; runs it for each active lane in which its guard holds: the predicate at
;;;; 12-14, negated by bit 15 (ScarletNX sm86_decode.c). This loop is where
;;;; the warp width (+WARP+, state.lisp) enters. A uniform instruction's
;;;; guard is a uniform predicate (not written yet).

(in-package :isa.sm86)

(defun sm86-illegal (cpu insn)
  (declare (type sm86 cpu) (type (unsigned-byte 128) insn) (ignore insn))
  (with-isa (sm86) (raise :illegal)))

(define-executor sm86-execute sm86 :illegal sm86-illegal)
(define-decoder sm86-decode sm86)

(defun sm86-lane-step (cpu insn pc)
  (declare (type sm86 cpu) (type (unsigned-byte 128) insn) (type (unsigned-byte 64) pc))
  (with-isa (sm86)
    (setf (sm86-pc cpu) pc (sm86-exc cpu) 0)
    (step-begin)
    (when (= (logxor (pred (bit-field insn 12 3)) (bit-at insn 15)) 1)
      (sm86-execute cpu insn))
    (when (= (sm86-exc cpu) 0) (step-end))))

(defun sm86-warp-step (w)
  (declare (type sm86-warp w))
  (let* ((pc (sm86-warp-pc w))
         (insn (with-isa (sm86) (mem 128 pc))))
    (dotimes (lane +warp+)
      (when (and (= (sm86-warp-exc w) 0) (= (bit-at (sm86-warp-mask w) lane) 1))
        (let ((cpu (aref (sm86-warp-lanes w) lane)))
          (sm86-lane-step cpu insn pc)
          (setf (sm86-warp-exc w) (sm86-exc cpu)))))
    (when (= (sm86-warp-exc w) 0)
      (setf (sm86-warp-pc w) (wrap 64 (+ pc 16))))))
