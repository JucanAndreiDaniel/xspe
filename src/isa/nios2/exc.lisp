;;;; exc.lisp - Altera/Intel Nios II exception, interrupt, break and fast TLB miss delivery.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NIOS2PRG] chapter 3 (Exception Processing):
;;;;   - General exception vector (nios2-exc-vec, default #x20):
;;;;       estatus <- status (when EH=0), status.PIE <- 0, status.U <- 0,
;;;;       status.EH <- 1 (if MMU enabled), r29 (ea) <- PC + 4 (or NPC for trap),
;;;;       exception.CAUSE <- cause, PC <- exc-vec.
;;;;   - Fast TLB miss vector (nios2-tlb-vec, default #x60) when cause == +exc-tlb-miss+
;;;;     and STATUS.EH == 0; nested TLB miss (EH == 1) goes to general exc-vec.
;;;;   - Break vector (nios2-break-vec, default #x40):
;;;;       bstatus <- status, status.PIE <- 0, status.U <- 0, r30 (ba) <- NPC, PC <- break-vec.
;;;;   - Hardware interrupt (STATUS.PIE == 1 and (ienable & ipending) != 0):
;;;;       estatus <- status, status.PIE <- 0, status.U <- 0, r29 (ea) <- PC + 4,
;;;;       exception.CAUSE <- +exc-irq+ (2), PC <- exc-vec.

(in-package :isa.nios2)

(defun n2-raise-irq (cpu irq)
  "Assert external hardware interrupt line IRQ (0..31) in ctl4 (ipending)."
  (declare (type nios2 cpu) (type (unsigned-byte 8) irq))
  (let ((ctl (nios2-ctl cpu)))
    (setf (aref ctl +ctl-ipending+)
          (logior (aref ctl +ctl-ipending+) (wrap 32 (ash 1 (logand irq 31))))))
  nil)

(defun n2-clear-irq (cpu irq)
  "Deassert external hardware interrupt line IRQ (0..31) in ctl4 (ipending)."
  (declare (type nios2 cpu) (type (unsigned-byte 8) irq))
  (let ((ctl (nios2-ctl cpu)))
    (setf (aref ctl +ctl-ipending+)
          (logandc2 (aref ctl +ctl-ipending+) (wrap 32 (ash 1 (logand irq 31))))))
  nil)

(defun n2-take-exception (cpu code)
  "Deliver Nios II exception CODE through break, fast TLB miss or general exception vector."
  (declare (type nios2 cpu) (type (unsigned-byte 8) code))
  (let* ((ctl (nios2-ctl cpu))
         (status (aref ctl +ctl-status+))
         (eh (bit-at status 2)))
    (declare (type (unsigned-byte 32) status) (type (unsigned-byte 8) eh))
    ;; Record architectural exception.CAUSE in bits [6:2]
    (setf (aref ctl +ctl-exception+) (ash (logand code 31) 2))
    (cond
      ((= code +exc-break+)
       ;; break/break.n already saved bstatus and r30=npc; ensure status enters supervisor/no-IRQ
       (setf (aref ctl +ctl-status+) (logandc2 status 3)
             (nios2-pc cpu) (nios2-break-vec cpu)
             (nios2-npc cpu) (nios2-break-vec cpu)
             (nios2-exc cpu) 0))
      ((and (= code +exc-tlb-miss+) (= eh 0))
       (setf (aref ctl +ctl-estatus+) status
             (aref (nios2-r cpu) 29) (wrap 32 (+ (nios2-pc cpu) 4))
             (aref ctl +ctl-status+) (logior (logandc2 status 3) 4) ; PIE=0, U=0, EH=1
             (nios2-pc cpu) (nios2-tlb-vec cpu)
             (nios2-npc cpu) (nios2-tlb-vec cpu)
             (nios2-exc cpu) 0))
      (t
       (when (and (= eh 0) (/= code +exc-trap+))
         (setf (aref ctl +ctl-estatus+) status
               (aref (nios2-r cpu) 29) (wrap 32 (+ (nios2-pc cpu) 4))))
       (let ((next-st (logandc2 status 3)))
         (when (/= (nios2-mmu-en cpu) 0)
           (setq next-st (logior next-st 4))) ; EH=1 when MMU active
         (setf (aref ctl +ctl-status+) next-st))
       (setf (nios2-pc cpu) (nios2-exc-vec cpu)
             (nios2-npc cpu) (nios2-exc-vec cpu)
             (nios2-exc cpu) 0))))
  nil)

(defun n2-check-interrupt (cpu)
  "Take pending unmasked hardware interrupt if STATUS.PIE = 1. Returns 1 if taken, else 0."
  (declare (type nios2 cpu))
  (let* ((ctl (nios2-ctl cpu))
         (status (aref ctl +ctl-status+)))
    (declare (type (unsigned-byte 32) status))
    (if (and (/= (bit-at status 0) 0)
             (/= (logand (aref ctl +ctl-ienable+) (aref ctl +ctl-ipending+)) 0))
        (progn
          (setf (aref ctl +ctl-estatus+) status
                (aref (nios2-r cpu) 29) (wrap 32 (+ (nios2-pc cpu) 4))
                (aref ctl +ctl-exception+) (ash +exc-irq+ 2)
                (aref ctl +ctl-status+) (logandc2 status 3)
                (nios2-pc cpu) (nios2-exc-vec cpu)
                (nios2-npc cpu) (nios2-exc-vec cpu)
                (nios2-exc cpu) 0)
          1)
        0)))

(defun n2-reset (cpu cpuid)
  "Full architectural reset: clear GPRs, control regs, TLB and MPU; start at reset-vec."
  (declare (type nios2 cpu) (type (unsigned-byte 32) cpuid))
  (dotimes (i 32)
    (setf (aref (nios2-r cpu) i) 0
          (aref (nios2-ctl cpu) i) 0
          (aref (nios2-mpu-ibase cpu) i) 0
          (aref (nios2-mpu-imask cpu) i) 0
          (aref (nios2-mpu-dbase cpu) i) 0
          (aref (nios2-mpu-dmask cpu) i) 0))
  (n2-tlb-flush cpu)
  (setf (aref (nios2-ctl cpu) +ctl-cpuid+) cpuid
        (nios2-pc cpu) (nios2-reset-vec cpu)
        (nios2-npc cpu) (nios2-reset-vec cpu)
        (nios2-ll-valid cpu) 0 (nios2-ll-addr cpu) 0
        (nios2-exc cpu) 0 (nios2-imm cpu) 0 (nios2-stop cpu) 0 (nios2-refused cpu) 0)
  nil)
