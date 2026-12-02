;;;; sys.lisp - A64 system instructions at EL0: MRS, MSR, DC ZVA and the cache maintenance EL0 may do, hints, barriers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The decode clauses (__DecodeA64_BranchExcSys) are [SCARLETNX]'s a64.sail;
;;;; ScarletNX's codegen keeps their execute functions apart from the Sail,
;;;; so the bodies follow the Arm ARM's register pages (DDI0487, D19 "AArch64
;;;; System Register Descriptions") for what EL0 reaches with SCTLR_EL1 as
;;;; Horizon sets it (UCT, DZE, UCI set: CTR_EL0, DC ZVA and the cache
;;;; maintenance by VA allowed at EL0), and the Cortex-A57's values (TRM
;;;; DDI0488H): ScarletNX's helpers/integer.c has the same.
;;;;
;;;; A system register is o0:op1:CRn:CRm:op2 (op0 is 2 + o0). Those EL0 reads
;;;; or writes:
;;;;
;;;;   NZCV        3 3 4 2 0    the flags, at bits 31-28
;;;;   FPCR        3 3 4 4 0    the A57's bits (AHP DN FZ RMode, FZ16 RES0)
;;;;   FPSR        3 3 4 4 1    N Z C V QC and the cumulative flags
;;;;   TPIDR_EL0   3 3 13 0 2   read and written
;;;;   TPIDRRO_EL0 3 3 13 0 3   read only at EL0 (a write is undefined)
;;;;   CTR_EL0     3 3 0 0 1    #x8444C004: 64-byte lines
;;;;   DCZID_EL0   3 3 0 0 7    4: DC ZVA zeroes 2^4 words, 64 bytes
;;;;   CNTFRQ_EL0  3 3 14 0 0   +A64-CNTFRQ+ (read only at EL0)
;;;;   CNTPCT_EL0, CNTVCT_EL0   3 3 14 0 1, 3 3 14 0 2: the counter
;;;;
;;;; Any other register is undefined at EL0 (:illegal): an EL1 register, or
;;;; one Horizon traps. ScarletNX reads 0 there instead.
;;;;
;;;; The counter is a host interface (HOST-A64-COUNTER), at +A64-CNTFRQ+: a
;;;; machine that runs on a virtual clock (the deterministic scheduler)
;;;; redefines A64-COUNTER, as the recompiler redefines a step.

(in-package :isa.a64)

;; the Switch's system counter, 19.2 MHz (the Tegra X1's; Switchbrew's
;; svcGetSystemTick); a CPU model's value when the ISA has models
(defconstant +a64-cntfrq+ 19200000)
(defconstant +a57-ctr+ #x8444C004)
(defconstant +a57-dczid+ 4)
(defconstant +a57-fpcr-mask+ #x07C00000)
(defconstant +a57-fpsr-mask+ #xF800009F)

;; the counter: monotonic at +A64-CNTFRQ+. The reference counts one per
;; read, so tests give the same results everywhere (as PPC's timebase)
(defvar *reference-a64-counter* 0)
(defhost host-a64-counter () (unsigned-byte 64)
  (setq *reference-a64-counter* (wrap 64 (+ *reference-a64-counter* 1))))

(defun a64-counter (cpu)
  "CNTVCT_EL0 for CPU: the host's counter; a machine may redefine it"
  (declare (type a64 cpu) (ignore cpu))
  (host-a64-counter))

;; o0:op1:CRn:CRm:op2 as one number
(defmacro sysreg-key (o0 op1 crn crm op2)
  `(logior (ash ,o0 14) (ash ,op1 11) (ash ,crn 7) (ash ,crm 3) ,op2))
(defmacro sysreg (op1 crn crm op2) (logior (ash 1 14) (ash op1 11) (ash crn 7) (ash crm 3) op2))

;;; ---- MRS, MSR (register) -------------------------------------------------------------
(defa64 mrs (:doc "mrs")
  (let ((key (sysreg-key o0 op1 crn crm op2)))
    (cond ((= key (sysreg 3 4 2 0)) (set-x rt 64 (ash (reg nzcv) 28)))
          ((= key (sysreg 3 4 4 0)) (set-x rt 64 (a64-fpcr cpu)))
          ((= key (sysreg 3 4 4 1)) (set-x rt 64 (a64-fpsr cpu)))
          ((= key (sysreg 3 13 0 2)) (set-x rt 64 (a64-tpidr cpu)))
          ((= key (sysreg 3 13 0 3)) (set-x rt 64 (a64-tpidrro cpu)))
          ((= key (sysreg 3 0 0 1)) (set-x rt 64 +a57-ctr+))
          ((= key (sysreg 3 0 0 7)) (set-x rt 64 +a57-dczid+))
          ((= key (sysreg 3 14 0 0)) (set-x rt 64 +a64-cntfrq+))
          ((or (= key (sysreg 3 14 0 1)) (= key (sysreg 3 14 0 2))) (set-x rt 64 (a64-counter cpu)))
          (t (raise :illegal)))))

(defa64 msr-reg (:doc "msr")
  (let ((key (sysreg-key o0 op1 crn crm op2)) (v (xreg rt 64)))
    (cond ((= key (sysreg 3 4 2 0)) (set-reg nzcv (bit-field v 28 4)))
          ((= key (sysreg 3 4 4 0)) (setf (a64-fpcr cpu) (logand (wrap 32 v) +a57-fpcr-mask+)))
          ((= key (sysreg 3 4 4 1)) (setf (a64-fpsr cpu) (logand (wrap 32 v) +a57-fpsr-mask+)))
          ((= key (sysreg 3 13 0 2)) (setf (a64-tpidr cpu) v))
          (t (raise :illegal)))))

;;; ---- SYS: DC ZVA, and the maintenance EL0 may do --------------------------------------
;; op1 3, CRn 7: DC ZVA (CRm 4 op2 1) zeroes the 64-byte block at Xt; DC CVAC
;; (10 1), CVAU (11 1), CVAP (12 1), CIVAC (14 1) and IC IVAU (5 1) clean or
;; invalidate a cache the description does not model: nothing. IC IVAU
;; tells a recompiler that code changed (to come, with the code cache's
;; invalidation). Any other SYS is undefined at EL0.
(defa64 sys (:doc "sys")
  (if (and (= op1 3) (= crn 7))
      (cond ((and (= crm 4) (= op2 1))
             (let ((base (logand (xreg rt 64) (wrap 64 (lognot 63)))))
               (dotimes (i 8) (set-mem 64 (+ base (* 8 i)) 0))))
            ((and (= op2 1) (or (= crm 5) (= crm 10) (= crm 11) (= crm 12) (= crm 14))) nil)
            (t (raise :illegal)))
      (raise :illegal)))

;;; ---- hints and barriers ------------------------------------------------------------
;; HINT: NOP, YIELD, WFE, WFI, SEV, SEVL and the PAuth hints, which do nothing
;; with PAuth's keys disabled (nx.sail): a machine gives YIELD and WFE a
;; meaning at its scheduler. DMB, DSB, ISB: one guest thread runs at a time
;; on the interpreter, so a barrier orders nothing more.
(defa64 hint (:doc "hint") nil)
(defa64 dmb (:doc "dmb") nil)
(defa64 dsb (:doc "dsb") nil)
(defa64 isb (:doc "isb") nil)
