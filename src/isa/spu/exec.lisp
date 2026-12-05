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

;;; Interrupts (SPU ISA 1.2, section 12 [SPUISA]). With the interrupts
;;; enabled (the E bit of a taken indirect branch; its D bit disables them,
;;; ctl.lisp) and an event pending that the mask lets through (the count of
;;; SPU_RdEventStat is 1), the SPU, between two instructions, saves the
;;; address of the next one in SRR0, disables the interrupts and goes on at
;;; LS address 0. The handler ends with iret, which may enable them again.
;;; An SPU blocked on a channel takes the interrupt too: SRR0 is then the
;;; blocked instruction, which iret runs again.

(defun spu-interrupt-pending (cpu)
  "the interrupts are enabled and an event is pending"
  (declare (type spu cpu))
  (and (= (spu-ie cpu) 1) (/= (spu-events cpu) 0)))

(defun spu-take-interrupt (cpu)
  "between two instructions, pc the next: take the pending interrupt, if
   one is -> T when taken"
  (declare (type spu cpu))
  (when (spu-interrupt-pending cpu)
    (setf (spu-srr0 cpu) (spu-pc cpu)
          (spu-ie cpu) 0
          (spu-pc cpu) 0)
    t))

(defun spu-resume (cpu)
  "an SPU blocked on a channel runs again when the channel's count is no
   longer 0, or when it has an interrupt to take"
  (declare (type spu cpu))
  (when (and (= (spu-status cpu) +spu-waiting+)
             (or (/= (spu-chcnt cpu (spu-wait-ch cpu)) 0) (spu-interrupt-pending cpu)))
    (setf (spu-status cpu) +spu-running+))
  nil)

(defun spu-start (cpu pc)
  "start (or restart) the SPU at LS address PC"
  (declare (type spu cpu) (type (unsigned-byte 32) pc))
  (setf (spu-pc cpu) (logand pc +spu-bmask+)
        (spu-status cpu) +spu-running+)
  nil)

(defun spu-run (cpu limit)
  "run until the SPU stops, halts or blocks, or LIMIT instructions ran; a
   SPU blocked on a channel that became ready, or with an interrupt to
   take, resumes first. Returns the number of instructions run."
  (declare (type spu cpu) (type (unsigned-byte 64) limit))
  (spu-resume cpu)
  (let ((n 0))
    (loop while (and (logtest (spu-status cpu) +spu-running+) (< n limit))
          do (when (= (spu-ie cpu) 1) (spu-take-interrupt cpu))
             (spu-step cpu) (setq n (1+ n)))
    n))
