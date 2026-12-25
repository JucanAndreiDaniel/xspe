;;;; exc.lisp - Synopsys ARCv2 / ARC Compact exception & IRQ dispatch and reset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [ARCISA] ARCv2 & ARCompact Exception and Interrupt Architecture:
;;;;   - ARCv2 (:arcv2): vector table holds 32-bit handler pointers at
;;;;     INT_VECTOR_BASE + 4 * vector (vectors 0x01..0x0D exceptions, 0x10..0x3F IRQs).
;;;;   - ARC 700 (ARCompact): vector table holds 8-byte jump stubs at
;;;;     INT_VECTOR_BASE + 8 * vector (vectors 0x01..0x02, 0x20..0x26, IRQs 0x03..0x1F).
;;;;   - Exception entry:
;;;;       ERSTATUS <- STATUS32, ERET <- PC (or NPC for SWI/TRAP), ERBTA <- BTA,
;;;;       ECR <- (vec << 16) | (cause << 8) | param,
;;;;       STATUS32 <- Kernel (U=0), AE=1, DE=0, L=1, IE=0 (ARCv2),
;;;;       PC = NPC <- handler.
;;;;   - Interrupt entry (when IE=1, AE=0, not in delay slot, prio <= STATUS32.E):
;;;;       STATUS32_P0 <- STATUS32, r29 (ILINK) <- PC, ICAUSE <- vec,
;;;;       AUX_IRQ_ACT |= (1 << prio) | (U ? 0x80000000 : 0),
;;;;       STATUS32 <- Kernel (U=0), DE=0, L=1,
;;;;       PC = NPC <- handler.

(in-package :isa.arc)

(defun arc-exc-vector (code)
  "Map internal exception CODE (+exc-*+) to architectural vector number."
  (declare (type (unsigned-byte 8) code))
  (with-isa (arc32)
    (feature-case
      (:arcv2
       (cond ((= code +exc-mem+)     #x01)
             ((= code +exc-illegal+) #x02)
             ((= code +exc-itlb+)    #x04)
             ((= code +exc-dtlb+)    #x05)
             ((= code +exc-prot+)    #x06)
             ((= code +exc-priv+)    #x07)
             ((= code +exc-swi+)     #x08)
             ((= code +exc-trap+)    #x09)
             ((= code +exc-div0+)    #x0B)
             ((= code +exc-align+)   #x0D)
             ((= code +exc-aux+)     #x07)
             ((= code +exc-break+)   #x08)
             (t                      #x02)))
      (t
       (cond ((= code +exc-mem+)     #x01)
             ((= code +exc-illegal+) #x02)
             ((= code +exc-itlb+)    #x21)
             ((= code +exc-dtlb+)    #x22)
             ((= code +exc-prot+)    #x23)
             ((= code +exc-priv+)    #x24)
             ((= code +exc-trap+)    #x25)
             ((= code +exc-swi+)     #x25)
             ((= code +exc-aux+)     #x24)
             (t                      #x02))))))

(defun arc-vector-target (cpu vec)
  "Resolve handler address for vector VEC from INT_VECTOR_BASE."
  (declare (type arc cpu) (type (unsigned-byte 8) vec))
  (let ((base (logand (arc-int-vec-base cpu) #xFFFFFC00)))
    (declare (type (unsigned-byte 32) base))
    (with-isa (arc32)
      (feature-case
        (:arcv2 (mem 32 (wrap 32 (+ base (ash vec 2)))))
        (t      (wrap 32 (+ base (ash vec 3))))))))

(defun arc-take-exception (cpu code)
  "Deliver synchronous exception CODE through INT_VECTOR_BASE."
  (declare (type arc cpu) (type (unsigned-byte 8) code))
  (let* ((vec (arc-exc-vector code))
         (param (arc-trap-param cpu))
         (cause (if (or (= code +exc-prot+) (= code +exc-dtlb+))
                    (if (= param 1) 2 1) ; 1=read, 2=write
                    0))
         (is-post (or (= code +exc-trap+) (= code +exc-swi+)))
         (st (arc-status cpu))
         (in-dly (= (arc-indelay cpu) 1))
         (saved-st (if in-dly (logior st #x40) (logand st #xFFFFFFBF)))
         (ret-pc (if is-post (arc-npc cpu) (arc-pc cpu)))
         (handler (arc-vector-target cpu vec)))
    (declare (type (unsigned-byte 8) vec param cause)
             (type (unsigned-byte 32) st saved-st ret-pc handler))
    (setf (arc-erstatus cpu) saved-st
          (arc-eret cpu) ret-pc
          (arc-erbta cpu) (arc-bta cpu)
          (arc-ecr cpu) (logior (ash vec 16) (ash cause 8) param)
          (arc-exc cpu) +exc-none+
          (arc-trap-param cpu) 0
          (arc-dly cpu) 0 (arc-dtaken cpu) 0 (arc-dcall cpu) 0 (arc-indelay cpu) 0
          ;; Enter Kernel (U=0), AE=1 (bit 5), DE=0 (bit 6), L=1 (bit 12), IE=0 (bit 31)
          (arc-status cpu) (logior (logand st #x7FFFFF1F) #x1020)
          (arc-pc cpu) handler
          (arc-npc cpu) handler))
  0)

;;; ---- External & internal interrupt controller helpers ----------------------

(defun arc-raise-irq (cpu vec)
  "Assert pending IRQ vector VEC (16..63 on ARCv2, 3..31 on ARC700)."
  (declare (type arc cpu) (type (unsigned-byte 8) vec))
  (when (< vec 64)
    (setf (arc-irq-pending cpu) (logior (arc-irq-pending cpu) (wrap 64 (ash 1 vec)))))
  0)

(defun arc-clear-irq (cpu vec)
  "Clear pending IRQ vector VEC."
  (declare (type arc cpu) (type (unsigned-byte 8) vec))
  (when (< vec 64)
    (setf (arc-irq-pending cpu) (logandc2 (arc-irq-pending cpu) (wrap 64 (ash 1 vec)))))
  0)

(defun arc-enable-irq (cpu vec en)
  "Enable (EN=1) or disable (EN=0) IRQ vector VEC."
  (declare (type arc cpu) (type (unsigned-byte 8) vec en))
  (when (< vec 64)
    (if (/= en 0)
        (setf (arc-irq-enable cpu) (logior (arc-irq-enable cpu) (wrap 64 (ash 1 vec))))
        (setf (arc-irq-enable cpu) (logandc2 (arc-irq-enable cpu) (wrap 64 (ash 1 vec))))))
  0)

(defun arc-set-irq-prio (cpu vec prio)
  "Set priority PRIO (0=highest .. 15=lowest) for IRQ vector VEC."
  (declare (type arc cpu) (type (unsigned-byte 8) vec prio))
  (when (< vec 64)
    (setf (aref (arc-irq-prio cpu) vec) (logand prio #x0F)))
  0)

(defun arc-active-irq-prio (cpu)
  "Return the currently active highest priority (0..15) in AUX_IRQ_ACT, or 16 if none."
  (declare (type arc cpu))
  (let ((act (logand (arc-aux-irq-act cpu) #xFFFF))
        (found 16))
    (declare (type (unsigned-byte 32) act) (type (unsigned-byte 8) found))
    (when (/= act 0)
      (let ((lvl 0))
        (declare (type (unsigned-byte 8) lvl))
        (loop while (and (< lvl 16) (= found 16))
              do (when (/= (logand act (ash 1 lvl)) 0) (setq found lvl))
                 (setq lvl (+ lvl 1)))))
    found))

(defun arc-pending-irq-vec (cpu)
  "Return highest-priority deliverable IRQ vector, or 0 if none can preempt right now."
  (declare (type arc cpu))
  (let ((st (arc-status cpu)))
    (declare (type (unsigned-byte 32) st))
    (if (or (= (bit-at st 31) 0)     ; IE=0
            (/= (bit-at st 5) 0)     ; AE=1 (active exception masks IRQs)
            (/= (arc-dly cpu) 0))    ; never interrupt before delay slot
        0
        (let ((pend (logand (arc-irq-pending cpu) (arc-irq-enable cpu))))
          (declare (type (unsigned-byte 64) pend))
          (if (= pend 0)
              0
              (let ((thresh (bit-field st 1 4))
                    (act-prio (arc-active-irq-prio cpu))
                    (best-vec 0)
                    (best-prio 16)
                    (start-v (with-isa (arc32) (feature-case (:arcv2 16) (t 3))))
                    (v 0))
                (declare (type (unsigned-byte 8) thresh act-prio best-vec best-prio start-v v))
                (setq v start-v)
                (loop while (< v 64)
                      do (when (/= (logand pend (wrap 64 (ash 1 v))) 0)
                           (let ((p (aref (arc-irq-prio cpu) v)))
                             (when (and (<= p thresh) (< p act-prio) (< p best-prio))
                               (setq best-prio p best-vec v))))
                         (setq v (+ v 1)))
                best-vec))))))

(defun arc-take-irq (cpu vec)
  "Deliver interrupt VEC through INT_VECTOR_BASE, updating AUX_IRQ_ACT, STATUS32_P0 and ILINK."
  (declare (type arc cpu) (type (unsigned-byte 8) vec))
  (let* ((st (arc-status cpu))
         (prio (aref (arc-irq-prio cpu) (logand vec #x3F)))
         (act (arc-aux-irq-act cpu))
         (from-user (= (bit-at st 7) 1))
         (new-act (logior act (ash 1 prio) (if (and from-user (= (logand act #xFFFF) 0)) #x80000000 0)))
         (handler (arc-vector-target cpu vec)))
    (declare (type (unsigned-byte 32) st act new-act handler)
             (type (unsigned-byte 8) prio))
    (setf (arc-sleeping cpu) 0
          (arc-irq-pending cpu) (logandc2 (arc-irq-pending cpu) (wrap 64 (ash 1 vec)))
          (arc-status32-p0 cpu) st
          (aref (arc-gpr cpu) 29) (arc-pc cpu) ; r29 = ILINK
          (arc-icause cpu) vec
          (arc-aux-irq-act cpu) new-act
          ;; Enter Kernel (U=0), DE=0, L=1
          (arc-status cpu) (logior (logand st #xFFFFFF3F) #x1000)
          (arc-pc cpu) handler
          (arc-npc cpu) handler))
  0)

;;; ---- Reset & system-mode startup -------------------------------------------

(defun arc-reset (cpu pc)
  "Architectural ARC CPU reset: clear GPRs, AUX/MMU/IRQ/Timer state, enter Kernel mode at PC."
  (declare (type arc cpu) (type (unsigned-byte 32) pc))
  (dotimes (i 64)
    (setf (aref (arc-gpr cpu) i) 0
          (aref (arc-irq-prio cpu) i) 0))
  (arc-mmu-flush cpu)
  (setf (arc-status cpu) 0
        (arc-pc cpu) pc (arc-npc cpu) pc
        (arc-exc cpu) +exc-none+
        (arc-dly cpu) 0 (arc-dtarget cpu) 0 (arc-dtaken cpu) 0 (arc-dcall cpu) 0 (arc-indelay cpu) 0
        (arc-lp-start cpu) 0 (arc-lp-end cpu) 0
        (arc-res-addr cpu) 0 (arc-res-ok cpu) 0
        (arc-eret cpu) 0 (arc-erbta cpu) 0 (arc-erstatus cpu) 0
        (arc-ecr cpu) 0 (arc-efa cpu) 0 (arc-bta cpu) 0
        (arc-status32-p0 cpu) 0 (arc-aux-irq-ctrl cpu) 0
        (arc-int-vec-base cpu) 0 (arc-aux-irq-act cpu) 0
        (arc-icause cpu) 0 (arc-irq-select cpu) 0
        (arc-count0 cpu) 0 (arc-control0 cpu) 0 (arc-limit0 cpu) #x00FFFFFF
        (arc-irq-pending cpu) 0 (arc-irq-enable cpu) 0
        (arc-trap-param cpu) 0 (arc-sleeping cpu) 0
        (arc-pid cpu) 0 (arc-tlbpd0 cpu) 0 (arc-tlbpd1 cpu) 0
        (arc-tlbindex cpu) 0 (arc-tlbcommand cpu) 0
        (arc-mmu-page-shift cpu) 13)
  0)

(defun arc-sys-start (cpu pc vec-base)
  "Reset ARC CPU into full system mode with INT_VECTOR_BASE = VEC-BASE at PC."
  (declare (type arc cpu) (type (unsigned-byte 32) pc vec-base))
  (arc-reset cpu pc)
  (setf (arc-int-vec-base cpu) (logand vec-base #xFFFFFC00)
        (arc-sys-mode cpu) 1)
  0)
