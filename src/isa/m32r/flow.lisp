;;;; flow.lisp - M32R/M32RX/M32R2 branches, calls, jumps, skips, control registers and traps.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Relative branch targets are computed from (PC & #xFFFFFFFC) + (sext disp) * 4;
;;;; call link addresses are (PC & #xFFFFFFFC) + 4 written into lr (r14) [M32R2MAN] [BINUTILS].

(in-package :isa.m32r)

(defun m32r-branch-target (cpu disp)
  "Compute word-aligned branch target (PC & -4) + DISP * 4."
  (declare (type m32r cpu) (type (signed-byte 32) disp))
  (wrap 32 (+ (logand (m32r-pc cpu) #xFFFFFFFC) (ash disp 2))))

(defun m32r-link-addr (cpu)
  "Return address saved to r14 (lr) by BL/BCL/BNCL/JL: (PC & -4) + 4."
  (declare (type m32r cpu))
  (wrap 32 (+ (logand (m32r-pc cpu) #xFFFFFFFC) 4)))

;;; ---- PC-relative unconditional and C-flag branches ------------------------

(defm32r bra8 (:asm "bra.s" (rel8 disp8)) (:doc "Branch always (8-bit word displacement)")
  (branch-to (m32r-branch-target cpu (sext 8 disp8))))

(defm32r bra24 (:asm "bra.l" (rel24 disp24)) (:doc "Branch always (24-bit word displacement)")
  (branch-to (m32r-branch-target cpu (sext 24 disp24))))

(defm32r bc8 (:asm "bc.s" (rel8 disp8)) (:doc "Branch if C=1 (8-bit displacement)")
  (when (/= (m32r-cond cpu) 0)
    (branch-to (m32r-branch-target cpu (sext 8 disp8)))))

(defm32r bc24 (:asm "bc.l" (rel24 disp24)) (:doc "Branch if C=1 (24-bit displacement)")
  (when (/= (m32r-cond cpu) 0)
    (branch-to (m32r-branch-target cpu (sext 24 disp24)))))

(defm32r bnc8 (:asm "bnc.s" (rel8 disp8)) (:doc "Branch if C=0 (8-bit displacement)")
  (when (= (m32r-cond cpu) 0)
    (branch-to (m32r-branch-target cpu (sext 8 disp8)))))

(defm32r bnc24 (:asm "bnc.l" (rel24 disp24)) (:doc "Branch if C=0 (24-bit displacement)")
  (when (= (m32r-cond cpu) 0)
    (branch-to (m32r-branch-target cpu (sext 24 disp24)))))

(defm32r bl8 (:asm "bl.s" (rel8 disp8)) (:doc "Branch and link (8-bit displacement)")
  (set-reg gpr 14 (m32r-link-addr cpu))
  (branch-to (m32r-branch-target cpu (sext 8 disp8))))

(defm32r bl24 (:asm "bl.l" (rel24 disp24)) (:doc "Branch and link (24-bit displacement)")
  (set-reg gpr 14 (m32r-link-addr cpu))
  (branch-to (m32r-branch-target cpu (sext 24 disp24))))

(defm32r bcl8 (:asm "bcl.s" (rel8 disp8)) (:doc "Branch and link if C=1 (8-bit, M32RX)")
  (when (/= (m32r-cond cpu) 0)
    (set-reg gpr 14 (m32r-link-addr cpu))
    (branch-to (m32r-branch-target cpu (sext 8 disp8)))))

(defm32r bcl24 (:asm "bcl.l" (rel24 disp24)) (:doc "Branch and link if C=1 (24-bit, M32RX)")
  (when (/= (m32r-cond cpu) 0)
    (set-reg gpr 14 (m32r-link-addr cpu))
    (branch-to (m32r-branch-target cpu (sext 24 disp24)))))

(defm32r bncl8 (:asm "bncl.s" (rel8 disp8)) (:doc "Branch and link if C=0 (8-bit, M32RX)")
  (when (= (m32r-cond cpu) 0)
    (set-reg gpr 14 (m32r-link-addr cpu))
    (branch-to (m32r-branch-target cpu (sext 8 disp8)))))

(defm32r bncl24 (:asm "bncl.l" (rel24 disp24)) (:doc "Branch and link if C=0 (24-bit, M32RX)")
  (when (= (m32r-cond cpu) 0)
    (set-reg gpr 14 (m32r-link-addr cpu))
    (branch-to (m32r-branch-target cpu (sext 24 disp24)))))

;;; ---- compare-and-branch (32-bit, 16-bit displacement) ---------------------

(defm32r beq (:asm "beq" r1 r2 (rel16 disp16)) (:doc "Branch if equal")
  (when (= (reg gpr r1) (reg gpr r2))
    (branch-to (m32r-branch-target cpu (sext 16 disp16)))))

(defm32r bne (:asm "bne" r1 r2 (rel16 disp16)) (:doc "Branch if not equal")
  (when (/= (reg gpr r1) (reg gpr r2))
    (branch-to (m32r-branch-target cpu (sext 16 disp16)))))

(defm32r beqz (:asm "beqz" r2 (rel16 disp16)) (:doc "Branch if equal to zero")
  (when (= (reg gpr r2) 0)
    (branch-to (m32r-branch-target cpu (sext 16 disp16)))))

(defm32r bnez (:asm "bnez" r2 (rel16 disp16)) (:doc "Branch if not equal to zero")
  (when (/= (reg gpr r2) 0)
    (branch-to (m32r-branch-target cpu (sext 16 disp16)))))

(defm32r bltz (:asm "bltz" r2 (rel16 disp16)) (:doc "Branch if less than zero")
  (when (< (sext 32 (reg gpr r2)) 0)
    (branch-to (m32r-branch-target cpu (sext 16 disp16)))))

(defm32r bgez (:asm "bgez" r2 (rel16 disp16)) (:doc "Branch if greater or equal to zero")
  (when (>= (sext 32 (reg gpr r2)) 0)
    (branch-to (m32r-branch-target cpu (sext 16 disp16)))))

(defm32r blez (:asm "blez" r2 (rel16 disp16)) (:doc "Branch if less or equal to zero")
  (when (<= (sext 32 (reg gpr r2)) 0)
    (branch-to (m32r-branch-target cpu (sext 16 disp16)))))

(defm32r bgtz (:asm "bgtz" r2 (rel16 disp16)) (:doc "Branch if greater than zero")
  (when (> (sext 32 (reg gpr r2)) 0)
    (branch-to (m32r-branch-target cpu (sext 16 disp16)))))

;;; ---- register-indirect jumps ----------------------------------------------

(defm32r jmp (:asm "jmp" r2) (:doc "Jump indirect")
  (branch-to (logand (reg gpr r2) #xFFFFFFFC)))

(defm32r jl (:asm "jl" r2) (:doc "Jump and link indirect")
  (let ((target (logand (reg gpr r2) #xFFFFFFFC)))
    (set-reg gpr 14 (m32r-link-addr cpu))
    (branch-to target)))

(defm32r jc (:asm "jc" r2) (:doc "Jump indirect if C=1 (M32RX)")
  (when (/= (m32r-cond cpu) 0)
    (branch-to (logand (reg gpr r2) #xFFFFFFFC))))

(defm32r jnc (:asm "jnc" r2) (:doc "Jump indirect if C=0 (M32RX)")
  (when (= (m32r-cond cpu) 0)
    (branch-to (logand (reg gpr r2) #xFFFFFFFC))))

;;; ---- conditional skips (M32RX) --------------------------------------------

(defm32r sc (:asm "sc") (:doc "Skip right halfword in current 32-bit word if C=1 (M32RX)")
  (when (/= (m32r-cond cpu) 0)
    (branch-to (wrap 32 (+ (logand (m32r-pc cpu) #xFFFFFFFC) 4)))))

(defm32r snc (:asm "snc") (:doc "Skip right halfword in current 32-bit word if C=0 (M32RX)")
  (when (= (m32r-cond cpu) 0)
    (branch-to (wrap 32 (+ (logand (m32r-pc cpu) #xFFFFFFFC) 4)))))

;;; ---- control registers, PSW bit ops, trap, rte and nop --------------------

(defm32r mvfc (:asm "mvfc" r1 r2) (:doc "Move from control register")
  (set-reg gpr r1
           (case (logand r2 #xF)
             (0 (reg psw))
             (1 (m32r-cond cpu))
             (2 (if (= (logand (ash (reg psw) -7) 1) 0)
                    (reg gpr 15)
                    (reg spi)))
             (3 (if (/= (logand (ash (reg psw) -7) 1) 0)
                    (reg gpr 15)
                    (reg spu)))
             (5 (m32r-evb cpu))
             (6 (m32r-bpc cpu))
             (8 (reg bbpsw))
             (14 (m32r-bbpc cpu))
             (t 0))))

(defm32r mvtc (:asm "mvtc" r2 r1) (:doc "Move to control register (mvtc sr, dcr)")
  (let ((val (reg gpr r2)))
    (case (logand r1 #xF)
      (0 (m32r-write-psw-raw cpu (wrap 16 val)))
      (1 (m32r-set-cond cpu (logand val 1)))
      (2 (if (= (logand (ash (reg psw) -7) 1) 0)
             (set-reg gpr 15 val)
             (set-reg spi val)))
      (3 (if (/= (logand (ash (reg psw) -7) 1) 0)
             (set-reg gpr 15 val)
             (set-reg spu val)))
      (5 (setf (m32r-evb cpu) (logand val #xFFFFFFFC)))
      (6 (setf (m32r-bpc cpu) (logand val #xFFFFFFFC)))
      (8 (set-reg bbpsw (logand val #xC1)))
      (14 (setf (m32r-bbpc cpu) (logand val #xFFFFFFFC)))
      (t nil))))

(defm32r clrpsw (:asm "clrpsw" uimm8) (:doc "Clear bits in lower 8 bits of PSW")
  (m32r-write-psw-raw cpu
    (logand (m32r-psw cpu) (logior #xFF00 (logand #xFF (lognot uimm8))))))

(defm32r setpsw (:asm "setpsw" uimm8) (:doc "Set bits in lower 8 bits of PSW")
  (m32r-write-psw-raw cpu (logior (m32r-psw cpu) uimm8)))

(defm32r trap (:asm "trap" uimm4) (:doc "Software trap")
  (let* ((psw (m32r-psw cpu))
         (cur-lo (logand psw #xFF))
         (old-bpsw (logand (ash psw -8) #xFF)))
    (setf (m32r-bbpc cpu) (m32r-bpc cpu))
    (setf (m32r-bpc cpu) (m32r-link-addr cpu))
    (setf (m32r-bbpsw cpu) (logand old-bpsw #xC1))
    ;; BPSW <- old PSW[7:0], PSW[7:0] keeps SM (#x80) and clears IE and C
    (m32r-write-psw-raw cpu (logior (ash cur-lo 8) (logand cur-lo #x80)))
    (setf (m32r-trap-vec cpu) uimm4)
    (raise :trap)))

(defm32r rte (:asm "rte") (:doc "Return from exception")
  (let ((target (logand (m32r-bpc cpu) #xFFFFFFFC))
        (bpsw (logand (ash (m32r-psw cpu) -8) #xFF))
        (bbpsw (m32r-bbpsw cpu)))
    (setf (m32r-bpc cpu) (m32r-bbpc cpu))
    (m32r-write-psw-raw cpu (logior (ash bbpsw 8) bpsw))
    (branch-to target)))

(defm32r nop (:asm "nop") (:doc "No operation")
  nil)
