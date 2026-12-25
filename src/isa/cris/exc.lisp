;;;; exc.lisp - Axis CRIS v10 / v32 exception, break, NMI and interrupt vector dispatch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [CRISV32PRM] chapter 7 (Exceptions and Interrupts):
;;;;   - Vector table at EBP (P9 on v32) / IBR (P9 on v10): 256 32-bit entries
;;;;     at EBP + 4 * vector:
;;;;       0        Reset
;;;;       1        NMI (saves NRP <- PC, clears CCS.M)
;;;;       4        Instruction MMU Refill (TLB Miss)
;;;;       5        Instruction MMU Protection / Invalid
;;;;       6        Data MMU Refill (TLB Miss)
;;;;       7        Data MMU Protection / Invalid
;;;;       8        Privileged / Illegal instruction
;;;;       16..31   BREAK 0..15 (vector = 16 + imm4)
;;;;       32..255  External Hardware Interrupts
;;;;   - Entry pushes the 10-bit CCS stack left (v32), clears I/U/X/P in level 0,
;;;;     switches r14 from USP to KSP when leaving user mode, saves ERP (with bit 0
;;;;     set if faulting in a delay slot, or NPC for BREAK), sets EXS, and jumps
;;;;     to mem32[EBP + 4 * vector].

(in-package :isa.cris)

;;; ---- Declarative exception-to-vector/EXS table ----------------------------

(defmacro def-cris-exc-table (&body rows)
  "Generate CRIS-EXC-VECTOR and CRIS-EXC-EXS from declarative (code vec ec) rows."
  `(progn
     (defun cris-exc-vector (cpu code)
       (declare (type cris cpu) (type (unsigned-byte 8) code))
       (cond
         ((= code +exc-break+) (+ 16 (logand (cris-break-vec cpu) #x0F)))
         ,@(mapcar (lambda (r) `((= code ,(first r)) ,(second r))) rows)
         (t 8)))
     (defun cris-exc-exs (cpu code)
       (declare (type cris cpu) (type (unsigned-byte 8) code))
       (cond
         ((= code +exc-break+) (logior #x0300 (logand (cris-break-vec cpu) #x0F)))
         ,@(mapcar (lambda (r) `((= code ,(first r)) (ash ,(third r) 8))) rows)
         (t #x0800)))))

(def-cris-exc-table
  (+exc-tlb-imiss+  4 4)
  (+exc-tlb-iprot+  5 5)
  (+exc-tlb-dmiss+  6 6)
  (+exc-tlb-dprot+  7 7)
  (+exc-privileged+ 8 8)
  (+exc-illegal+    8 8))

;;; ---- CCS stack push & vector jump helpers ---------------------------------

(defun cris-push-ccs-enter (cpu clear-m)
  "Push 10-bit CCS stack (v32) or clear I/U (v10), entering kernel mode with IRQ disabled."
  (declare (type cris cpu) (type (unsigned-byte 8) clear-m))
  (with-isa (cris)
    (feature-case
      (:crisv32
       (let* ((old (cris-ccs cpu))
              (keep (if (/= clear-m 0) (logand old #x80000000) (logand old #xC0000000)))
              (shifted (logand (wrap 32 (ash old 10)) #x3FFFFC00))
              ;; Level 0 inherits old flags with I(5)=0, U(6)=0, X(4)=0, P(7)=0
              (lvl0 (logand old #x0000030F))
              (next (logior keep shifted lvl0)))
         (cris-preg-write cpu +p-ccs+ next)))
      (t
       ;; CRISv10: clear I (bit 5), U (bit 6), X (bit 4)
       (setf (cris-ccs cpu) (logandc2 (cris-ccs cpu) #x0070)))))
  nil)

(defun cris-vector-jump (cpu vec)
  "Load 32-bit handler address from physical EBP/IBR + 4*VEC and transfer control."
  (declare (type cris cpu) (type (unsigned-byte 8) vec))
  (let* ((ebp (aref (cris-sr cpu) +p-ebp+))
         (handler (cris-mem-read 4 (wrap 32 (+ ebp (ash vec 2))))))
    (declare (type (unsigned-byte 32) ebp handler))
    (setf (cris-pc cpu) handler
          (cris-npc cpu) (wrap 32 (+ handler 2))
          (cris-delay-active cpu) 0
          (cris-in-delay cpu) 0
          (cris-prefix-active cpu) 0
          (cris-halted cpu) 0
          (cris-exc cpu) 0)
    (with-isa (cris)
      (feature-case
        (:crisv10 (setf (aref (cris-r cpu) 15) handler))
        (t nil))))
  nil)

;;; ---- Exception, NMI, IRQ delivery & RFB helper ----------------------------

(defun cris-take-exception (cpu code)
  "Deliver synchronous exception CODE through EBP/IBR vector table."
  (declare (type cris cpu) (type (unsigned-byte 8) code))
  (if (= code +exc-halt+)
      (setf (cris-halted cpu) 1
            (cris-exc cpu) 0)
      (let* ((vec (cris-exc-vector cpu code))
             (exs (cris-exc-exs cpu code))
             (ret-pc (cond
                       ((= code +exc-break+) (cris-npc cpu))
                       ((/= (cris-in-delay cpu) 0) (logior (cris-pc cpu) 1))
                       (t (cris-pc cpu)))))
        (declare (type (unsigned-byte 8) vec) (type (unsigned-byte 32) exs ret-pc))
        (cris-push-ccs-enter cpu 0)
        (setf (aref (cris-sr cpu) +p-erp+) ret-pc)
        (with-isa (cris)
          (feature-case
            (:crisv32 (setf (aref (cris-sr cpu) +p-exs+) exs))
            (t nil)))
        (cris-vector-jump cpu vec)))
  nil)

(defun cris-take-interrupt (cpu is-nmi)
  "Deliver NMI (vector 1, NRP) or external IRQ (irq-vec, ERP) through EBP/IBR."
  (declare (type cris cpu) (type (unsigned-byte 8) is-nmi))
  (if (/= is-nmi 0)
      (progn
        (setf (cris-nmi-pending cpu) 0)
        (cris-push-ccs-enter cpu 1)
        (setf (aref (cris-sr cpu) +p-nrp+) (cris-pc cpu))
        (with-isa (cris)
          (feature-case
            (:crisv32 (setf (aref (cris-sr cpu) +p-exs+) #x0100))
            (t nil)))
        (cris-vector-jump cpu 1))
      (let ((vec (cris-irq-vec cpu)))
        (declare (type (unsigned-byte 8) vec))
        (setf (cris-irq-pending cpu) 0)
        (cris-push-ccs-enter cpu 0)
        (setf (aref (cris-sr cpu) +p-erp+) (cris-pc cpu))
        (cris-vector-jump cpu vec)))
  nil)

(defun cris-check-pending (cpu)
  "Check pending NMI or unmasked IRQ (outside delay slot and prefix). Returns 1 if taken, else 0."
  (declare (type cris cpu))
  (let ((ccs (cris-ccs cpu)))
    (declare (type (unsigned-byte 32) ccs))
    (cond
      ((and (= (cris-delay-active cpu) 0)
            (= (cris-prefix-active cpu) 0)
            (/= (cris-nmi-pending cpu) 0)
            (/= (bit-at ccs 30) 0))               ; M = 1 (NMI enabled)
       (cris-take-interrupt cpu 1)
       1)
      ((and (= (cris-delay-active cpu) 0)
            (= (cris-prefix-active cpu) 0)
            (/= (cris-irq-pending cpu) 0)
            (/= (bit-at ccs 5) 0))                ; I = 1 (IRQ enabled)
       (cris-take-interrupt cpu 0)
       1)
      (t 0))))

(defun cris-rfb (cpu)
  "Return from breakpoint (CRISv10 RETB via BRP, or CRISv32 CCS pop + ERP)."
  (declare (type cris cpu))
  (with-isa (cris)
    (feature-case
      (:crisv32
       (cris-rfe-pop-ccs cpu)
       (let ((target (logandc2 (aref (cris-sr cpu) +p-erp+) 1)))
         (setf (cris-pc cpu) target
               (cris-npc cpu) (wrap 32 (+ target 2)))))
      (t
       (let ((target (aref (cris-sr cpu) +p-brp+)))
         (setf (cris-pc cpu) target
               (cris-npc cpu) (wrap 32 (+ target 2))
               (aref (cris-r cpu) 15) target)))))
  nil)

(defun cris-reset (cpu)
  "Full architectural reset: clear GPRs/SRs/SUPRs/TLBs, set VR and start at PC=0."
  (declare (type cris cpu))
  (dotimes (i 16)
    (setf (aref (cris-r cpu) i) 0
          (aref (cris-sr cpu) i) 0))
  (dotimes (i 64)
    (setf (aref (cris-supr cpu) i) 0))
  (cris-tlb-flush cpu)
  (setf (aref (cris-sr cpu) +p-vr+) (with-isa (cris) (feature-case (:crisv32 32) (t 10)))
        (cris-ccs cpu) 0 (cris-ksp cpu) 0
        (cris-pc cpu) 0 (cris-npc cpu) 2
        (cris-delay-active cpu) 0 (cris-delay-pc cpu) 0 (cris-in-delay cpu) 0
        (cris-prefix-active cpu) 0 (cris-prefix-ea cpu) 0
        (cris-irq-pending cpu) 0 (cris-irq-vec cpu) 32 (cris-nmi-pending cpu) 0
        (cris-halted cpu) 0 (cris-exc cpu) 0 (cris-break-vec cpu) 0 (cris-flush-count cpu) 0)
  nil)
