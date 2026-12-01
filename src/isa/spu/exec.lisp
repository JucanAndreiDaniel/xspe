;;;; exec.lisp - the SPU decoder, executor and run loop.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.spu)

(defun spu-illegal (cpu insn)
  (declare (type spu cpu) (ignore insn))
  (with-isa (spu) (raise :illegal)))

(define-executor spu-execute spu :illegal spu-illegal)
(define-decoder spu-decode spu)

(defun spu-step (cpu)
  "fetch the instruction at pc from the local store and run it"
  (declare (type spu cpu))
  (with-isa (spu)
    (let ((insn (ls-read 32 (insn-pc))))
      (step-begin)
      (spu-execute cpu insn)
      (step-end)
      (setf (spu-insn-count cpu) (wrap 64 (1+ (spu-insn-count cpu))))
      nil)))

(defun spu-start (cpu pc)
  "start (or restart) the SPU at LS address PC"
  (declare (type spu cpu) (type (unsigned-byte 32) pc))
  (setf (spu-pc cpu) (logand pc +spu-bmask+)
        (spu-status cpu) +spu-running+)
  nil)

(defun spu-run (cpu limit)
  "run until the SPU stops, halts or blocks, or LIMIT instructions ran; a
   SPU blocked on a channel that became ready resumes first. Returns the
   number of instructions run."
  (declare (type spu cpu) (type (unsigned-byte 64) limit))
  (when (and (= (spu-status cpu) +spu-waiting+)
             (/= (spu-chcnt cpu (spu-wait-ch cpu)) 0))
    (setf (spu-status cpu) +spu-running+))
  (let ((n 0))
    (loop while (and (logtest (spu-status cpu) +spu-running+) (< n limit))
          do (spu-step cpu) (setq n (1+ n)))
    n))
