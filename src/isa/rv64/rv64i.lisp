;;;; rv64i.lisp - RV64I semantics (a few instructions so far: the skeleton of docs/isa.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each body is written from [RVUNPRIV] (chapters 2 and 4, the RV32I and
;;;; RV64I base, version 2.1) in the core vocabulary (docs/lisp.md), so that
;;;; the same body is what the interpreter runs (the guest role) and what
;;;; isel matches (the host role). The encodings come from gen/opcodes.lisp
;;;; (DEFRV, defrv.lisp). The :asm spec gives the assembler's operand order
;;;; (asm.lisp): a field name, or (simm f) a signed immediate field, (s-off
;;;; hi lo) an S-type offset, (b-rel hi lo) a B-type branch target.
;;;;
;;;; Every other RV64G encoding is in gen/opcodes.lisp without semantics
;;;; yet: such an instruction is illegal to the interpreter (exec.lisp).

(in-package :isa.rv64)

;;; ---- integer register-immediate ([RVUNPRIV] 2.4.1) --------------------------

;; "ADDI adds the sign-extended 12-bit immediate to register rs1. Arithmetic
;; overflow is ignored and the result is simply the low XLEN bits of the
;; result."
(defrv addi (:asm "addi" rd rs1 (simm imm12)) (:doc "Add Immediate")
  (set-reg gpr rd (wrap 64 (+ (reg gpr rs1) (i-imm)))))

;;; ---- integer register-register ([RVUNPRIV] 2.4.2, 4.2.2) ---------------------

;; "ADD performs the addition of rs1 and rs2. SUB performs the subtraction
;; of rs2 from rs1. Overflows are ignored and the low XLEN bits of results
;; are written to the destination rd."
(defrv add (:asm "add" rd rs1 rs2) (:doc "Add")
  (set-reg gpr rd (wrap 64 (+ (reg gpr rs1) (reg gpr rs2)))))

(defrv sub (:asm "sub" rd rs1 rs2) (:doc "Subtract")
  (set-reg gpr rd (wrap 64 (- (reg gpr rs1) (reg gpr rs2)))))

;; "AND, OR, and XOR perform bitwise logical operations."
(defrv and (:asm "and" rd rs1 rs2) (:doc "AND")
  (set-reg gpr rd (logand (reg gpr rs1) (reg gpr rs2))))

(defrv or (:asm "or" rd rs1 rs2) (:doc "OR")
  (set-reg gpr rd (logior (reg gpr rs1) (reg gpr rs2))))

(defrv xor (:asm "xor" rd rs1 rs2) (:doc "Exclusive OR")
  (set-reg gpr rd (logxor (reg gpr rs1) (reg gpr rs2))))

;; "SLL, SRL, and SRA perform logical left, logical right, and arithmetic
;; right shifts on the value in register rs1 by the shift amount held in
;; register rs2. In RV64I, only the low 6 bits of rs2 are considered for the
;; shift amount." (4.2.2)
(defrv sll (:asm "sll" rd rs1 rs2) (:doc "Shift Left Logical")
  (set-reg gpr rd (wrap 64 (ash (reg gpr rs1) (wrap 6 (reg gpr rs2))))))

;;; ---- loads and stores ([RVUNPRIV] 2.6, 4.3) --------------------------------------

;; "The LD instruction loads a 64-bit value from memory into register rd";
;; "The effective address is obtained by adding register rs1 to the
;; sign-extended 12-bit offset." (2.6)
(defrv ld (:asm "ld" rd (simm imm12) rs1) (:doc "Load Doubleword")
  (set-reg gpr rd (mem 64 (+ (reg gpr rs1) (i-imm)))))

;; "The SD, SW, SH, and SB instructions store 64-bit, 32-bit, 16-bit, and
;; 8-bit values from the low bits of register rs2 to memory"
(defrv sd (:asm "sd" rs2 (s-off imm12hi imm12lo) rs1) (:doc "Store Doubleword")
  (set-mem 64 (+ (reg gpr rs1) (s-imm)) (reg gpr rs2)))

;;; ---- conditional branches ([RVUNPRIV] 2.5.2) --------------------------------------

;; "The 12-bit B-immediate encodes signed offsets in multiples of 2 bytes.
;; The offset is sign-extended and added to the address of the branch
;; instruction to give the target address." "BEQ and BNE take the branch if
;; registers rs1 and rs2 are equal or unequal respectively."
(defrv bne (:asm "bne" rs1 rs2 (b-rel bimm12hi bimm12lo)) (:doc "Branch if Not Equal")
  (when (/= (reg gpr rs1) (reg gpr rs2))
    (branch-to (pc-rel (b-imm)))))
