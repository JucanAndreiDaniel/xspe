;;;; branch.lisp - Altera/Intel Nios II (R1 & R2/CDX) branches, calls, returns & control ops.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.nios2)

;;; ---- 32-bit R1 & R2 shared branches, jumps & calls -------------------------

(defnios2 br      (:doc "BR imm16")                   (branch-to (wrap 32 (+ (nios2-npc cpu) (sext 16 imm16)))))
(defnios2 beq     (:doc "BEQ rA, rB, imm16")          (when (= (gr a) (gr b))   (branch-to (wrap 32 (+ (nios2-npc cpu) (sext 16 imm16))))))
(defnios2 bne     (:doc "BNE rA, rB, imm16")          (when (/= (gr a) (gr b))  (branch-to (wrap 32 (+ (nios2-npc cpu) (sext 16 imm16))))))
(defnios2 bge     (:doc "BGE rA, rB, imm16")          (when (>= (grs a) (grs b)) (branch-to (wrap 32 (+ (nios2-npc cpu) (sext 16 imm16))))))
(defnios2 bgeu    (:doc "BGEU rA, rB, imm16")         (when (>= (gr a) (gr b))  (branch-to (wrap 32 (+ (nios2-npc cpu) (sext 16 imm16))))))
(defnios2 blt     (:doc "BLT rA, rB, imm16")          (when (< (grs a) (grs b)) (branch-to (wrap 32 (+ (nios2-npc cpu) (sext 16 imm16))))))
(defnios2 bltu    (:doc "BLTU rA, rB, imm16")         (when (< (gr a) (gr b))   (branch-to (wrap 32 (+ (nios2-npc cpu) (sext 16 imm16))))))

(defnios2 call    (:doc "CALL imm26")
  (let ((target (logior (logand (insn-pc) #xF0000000) (ash imm26 2))))
    (set-r 31 (nios2-npc cpu))
    (branch-to target)))

(defnios2 jmpi    (:doc "JMPI imm26")
  (branch-to (logior (logand (insn-pc) #xF0000000) (ash imm26 2))))

(defnios2 callr   (:doc "CALLR rA")
  (let ((target (gr a)))
    (set-r 31 (nios2-npc cpu))
    (branch-to target)))

(defnios2 jmp     (:doc "JMP rA")                     (branch-to (gr a)))
(defnios2 ret     (:doc "RET")                        (branch-to (gr 31)))

(defnios2 eret    (:doc "ERET (privileged)")
  (n2-priv-check
    (set-reg ctl +ctl-status+ (reg ctl +ctl-estatus+))
    (branch-to (gr 29))))

(defnios2 bret    (:doc "BRET (privileged)")
  (n2-priv-check
    (set-reg ctl +ctl-status+ (reg ctl +ctl-bstatus+))
    (branch-to (gr 30))))

(defnios2 nextpc  (:doc "NEXTPC rC")                  (set-r c (nios2-npc cpu)))

;;; ---- Control registers, traps & R2 interrupt controls ----------------------

(defnios2 rdctl   (:doc "RDCTL rC, ctlN (privileged)")
  (n2-priv-check (set-r c (n2-ctl-read cpu imm5))))

(defnios2 wrctl   (:doc "WRCTL ctlN, rA (privileged)")
  (n2-priv-check (n2-ctl-write cpu imm5 (gr a))))

(defnios2 rdprs   (:only :r1) (:doc "RDPRS rB, rA, imm16s (privileged)")
  (n2-priv-check (set-r b (+ (gr a) (sext 16 imm16)))))
(defnios2 rdprs   (:only :r2) (:doc "RDPRS rB, rA, imm12s (privileged)")
  (n2-priv-check (set-r b (+ (gr a) (sext 12 imm12)))))
(defnios2 wrprs   (:doc "WRPRS rC, rA (privileged)")
  (n2-priv-check (set-r c (gr a))))

(defnios2 eni     (:only :r2) (:doc "ENI imm5 (privileged)")
  (n2-priv-check
    (let ((st (reg ctl +ctl-status+)))
      (set-reg ctl +ctl-status+ (logior (logandc2 st 1) (logand imm5 1))))))

(defnios2 wrpie   (:only :r2) (:doc "WRPIE rC, rA (privileged)")
  (n2-priv-check
    (let ((st (reg ctl +ctl-status+))
          (v (gr a)))
      (set-r c st)
      (set-reg ctl +ctl-status+ (logior (logandc2 st 1) (logand v 1))))))

(defnios2 trap    (:doc "TRAP imm5")
  (setf (nios2-imm cpu) imm5)
  (set-reg ctl +ctl-estatus+ (reg ctl +ctl-status+))
  (set-r 29 (nios2-npc cpu))
  (raise :trap))

(defnios2 break   (:doc "BREAK imm5")
  (setf (nios2-imm cpu) imm5)
  (set-reg ctl +ctl-bstatus+ (reg ctl +ctl-status+))
  (set-r 30 (nios2-npc cpu))
  (raise :break))

;;; ---- 16-bit R2 CDX branches, calls, returns & traps ------------------------

(defnios2 br.n    (:only :r2) (:doc "BR.N imm10")
  (branch-to (wrap 32 (+ (nios2-npc cpu) (ash (sext 10 imm10) 1)))))

(defnios2 beqz.n  (:only :r2) (:doc "BEQZ.N rA3, imm7")
  (when (= (gr (n2-reg3 a3)) 0)
    (branch-to (wrap 32 (+ (nios2-npc cpu) (ash (sext 7 imm7) 1))))))

(defnios2 bnez.n  (:only :r2) (:doc "BNEZ.N rA3, imm7")
  (when (/= (gr (n2-reg3 a3)) 0)
    (branch-to (wrap 32 (+ (nios2-npc cpu) (ash (sext 7 imm7) 1))))))

(defnios2 callr.n (:only :r2) (:doc "CALLR.N rA")
  (let ((target (gr a)))
    (set-r 31 (nios2-npc cpu))
    (branch-to target)))

(defnios2 jmpr.n  (:only :r2) (:doc "JMPR.N rA")      (branch-to (gr a)))
(defnios2 ret.n   (:only :r2) (:doc "RET.N")          (branch-to (gr 31)))

(defnios2 trap.n  (:only :r2) (:doc "TRAP.N imm5")
  (setf (nios2-imm cpu) imm5)
  (set-reg ctl +ctl-estatus+ (reg ctl +ctl-status+))
  (set-r 29 (nios2-npc cpu))
  (raise :trap))

(defnios2 break.n (:only :r2) (:doc "BREAK.N imm5")
  (setf (nios2-imm cpu) imm5)
  (set-reg ctl +ctl-bstatus+ (reg ctl +ctl-status+))
  (set-r 30 (nios2-npc cpu))
  (raise :break))
