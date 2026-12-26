;;;; rv128.lisp - RISC-V RV128I + RV128M instruction semantics (17 instructions).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [RVUNPRIV] chapter 5 (RV128I Base Integer Instruction Set) and chapter 7
;;;; (RV128M doubleword multiply/divide/remainder); encodings generated from
;;;; QEMU's target/riscv/insn32.decode [QEMU] into gen/rv128.lisp.

(in-package :isa.rv64)

;;; ---- RV128I quadword/unsigned-doubleword loads & stores -------------------

(defrv ldu (:asm "ldu" rd (simm imm12) rs1) (:doc "Load Doubleword Unsigned")
  (set-reg gpr rd (mem 64 (xaddr (+ (reg gpr rs1) (i-imm))))))

(defrv lq (:asm "lq" rd (simm imm12) rs1) (:doc "Load Quadword (128-bit)")
  (:atomic :op :load :width 128 :order :relaxed :ref "[RVUNPRIV] 14.1")
  (set-reg gpr rd (mem 128 (xaddr (+ (reg gpr rs1) (i-imm))))))

(defrv sq (:asm "sq" rs2 (s-off imm12hi imm12lo) rs1) (:doc "Store Quadword (128-bit)")
  (:atomic :op :store :width 128 :order :relaxed :ref "[RVUNPRIV] 14.1")
  (set-mem 128 (xaddr (+ (reg gpr rs1) (s-imm))) (reg gpr rs2)))

;;; ---- RV128I 64-bit doubleword register-immediate & register-register ------

(defrv addid (:asm "addid" rd rs1 (simm imm12)) (:doc "Add Doubleword Immediate")
  (set-reg gpr rd (wrap 128 (sext 64 (+ (wrap 64 (reg gpr rs1)) (i-imm))))))

(defrv sllid (:asm "sllid" rd rs1 shamtd) (:doc "Shift Left Logical Doubleword Immediate")
  (set-reg gpr rd (wrap 128 (sext 64 (ash (wrap 64 (reg gpr rs1)) shamtd)))))

(defrv srlid (:asm "srlid" rd rs1 shamtd) (:doc "Shift Right Logical Doubleword Immediate")
  (set-reg gpr rd (wrap 128 (sext 64 (ash (wrap 64 (reg gpr rs1)) (- shamtd))))))

(defrv sraid (:asm "sraid" rd rs1 shamtd) (:doc "Shift Right Arithmetic Doubleword Immediate")
  (set-reg gpr rd (wrap 128 (sext 64 (ash (sext 64 (wrap 64 (reg gpr rs1))) (- shamtd))))))

(defrv addd (:asm "addd" rd rs1 rs2) (:doc "Add Doubleword")
  (set-reg gpr rd (wrap 128 (sext 64 (+ (wrap 64 (reg gpr rs1)) (wrap 64 (reg gpr rs2)))))))

(defrv subd (:asm "subd" rd rs1 rs2) (:doc "Subtract Doubleword")
  (set-reg gpr rd (wrap 128 (sext 64 (- (wrap 64 (reg gpr rs1)) (wrap 64 (reg gpr rs2)))))))

(defrv slld (:asm "slld" rd rs1 rs2) (:doc "Shift Left Logical Doubleword")
  (set-reg gpr rd (wrap 128 (sext 64 (ash (wrap 64 (reg gpr rs1)) (wrap 6 (reg gpr rs2)))))))

(defrv srld (:asm "srld" rd rs1 rs2) (:doc "Shift Right Logical Doubleword")
  (set-reg gpr rd (wrap 128 (sext 64 (ash (wrap 64 (reg gpr rs1)) (- (wrap 6 (reg gpr rs2))))))))

(defrv srad (:asm "srad" rd rs1 rs2) (:doc "Shift Right Arithmetic Doubleword")
  (set-reg gpr rd (wrap 128 (sext 64 (ash (sext 64 (wrap 64 (reg gpr rs1))) (- (wrap 6 (reg gpr rs2))))))))

;;; ---- RV128M 64-bit doubleword multiply/divide/remainder -------------------

(defrv muld (:asm "muld" rd rs1 rs2) (:doc "Multiply Doubleword")
  (set-reg gpr rd (wrap 128 (sext 64 (* (wrap 64 (reg gpr rs1)) (wrap 64 (reg gpr rs2)))))))

(defrv divd (:asm "divd" rd rs1 rs2) (:doc "Divide Doubleword Signed")
  (let ((ua (wrap 64 (reg gpr rs1)))
        (ub (wrap 64 (reg gpr rs2))))
    (set-reg gpr rd
             (cond ((= ub 0) (xallones))
                   ((and (= ua #x8000000000000000) (= ub #xFFFFFFFFFFFFFFFF))
                    (wrap 128 (sext 64 #x8000000000000000)))
                   (t (wrap 128 (sext 64 (truncate (sext 64 ua) (sext 64 ub)))))))))

(defrv divud (:asm "divud" rd rs1 rs2) (:doc "Divide Doubleword Unsigned")
  (let ((ua (wrap 64 (reg gpr rs1)))
        (ub (wrap 64 (reg gpr rs2))))
    (set-reg gpr rd
             (if (= ub 0) (xallones) (wrap 128 (sext 64 (truncate ua ub)))))))

(defrv remd (:asm "remd" rd rs1 rs2) (:doc "Remainder Doubleword Signed")
  (let ((ua (wrap 64 (reg gpr rs1)))
        (ub (wrap 64 (reg gpr rs2))))
    (set-reg gpr rd
             (cond ((= ub 0) (wrap 128 (sext 64 ua)))
                   ((and (= ua #x8000000000000000) (= ub #xFFFFFFFFFFFFFFFF)) 0)
                   (t (wrap 128 (sext 64 (rem (sext 64 ua) (sext 64 ub)))))))))

(defrv remud (:asm "remud" rd rs1 rs2) (:doc "Remainder Doubleword Unsigned")
  (let ((ua (wrap 64 (reg gpr rs1)))
        (ub (wrap 64 (reg gpr rs2))))
    (set-reg gpr rd
             (if (= ub 0) (wrap 128 (sext 64 ua)) (wrap 128 (sext 64 (rem ua ub)))))))
