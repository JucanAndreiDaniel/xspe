;;;; ops.lisp - Complete LatticeMico32 instruction semantics (all 62 hardware encodings).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Operand roles follow GNU binutils lm32-desc.c / LatticeMico32 PRM:
;;;;   R-type (add, sub, ...):   r2 = dest (rX), r0 = src1 (rY), r1 = src2 (rZ)
;;;;   I-type ALU & loads:       r1 = dest (rX), r0 = src1 (rY), imm16/uimm16
;;;;   Stores (sb, sh, sw):      r0 = base (rX), r1 = value (rY), imm16 offset
;;;;   Branches (be..bne):       compare r0 vs r1, target = PC + sext(disp16) * 4

(in-package :isa.lm32)

;;; ---- Arithmetic & Logic (R-type & I-type) ----------------------------------

(deflm32 add    (:asm "add"    r2 r0 r1) (:doc "Add")
  (set-reg gpr r2 (wrap 32 (+ (reg gpr r0) (reg gpr r1)))))

(deflm32 addi   (:asm "addi"   r1 r0 (simm imm16)) (:doc "Add Immediate")
  (set-reg gpr r1 (wrap 32 (+ (reg gpr r0) (sext 16 imm16)))))

(deflm32 sub    (:asm "sub"    r2 r0 r1) (:doc "Subtract")
  (set-reg gpr r2 (wrap 32 (- (reg gpr r0) (reg gpr r1)))))

(deflm32 and    (:asm "and"    r2 r0 r1) (:doc "Bitwise AND")
  (set-reg gpr r2 (logand (reg gpr r0) (reg gpr r1))))

(deflm32 andi   (:asm "andi"   r1 r0 uimm16) (:doc "Bitwise AND Immediate")
  (set-reg gpr r1 (logand (reg gpr r0) uimm16)))

(deflm32 andhii (:asm "andhi"  r1 r0 uimm16) (:doc "Bitwise AND High Immediate")
  (set-reg gpr r1 (logand (reg gpr r0) (ash uimm16 16))))

(deflm32 or     (:asm "or"     r2 r0 r1) (:doc "Bitwise OR")
  (set-reg gpr r2 (logior (reg gpr r0) (reg gpr r1))))

(deflm32 ori    (:asm "ori"    r1 r0 uimm16) (:doc "Bitwise OR Immediate")
  (set-reg gpr r1 (logior (reg gpr r0) uimm16)))

(deflm32 orhii  (:asm "orhi"   r1 r0 uimm16) (:doc "Bitwise OR High Immediate")
  (set-reg gpr r1 (logior (reg gpr r0) (ash uimm16 16))))

(deflm32 nor    (:asm "nor"    r2 r0 r1) (:doc "Bitwise NOR")
  (set-reg gpr r2 (wrap 32 (lognot (logior (reg gpr r0) (reg gpr r1))))))

(deflm32 nori   (:asm "nori"   r1 r0 uimm16) (:doc "Bitwise NOR Immediate")
  (set-reg gpr r1 (wrap 32 (lognot (logior (reg gpr r0) uimm16)))))

(deflm32 xor    (:asm "xor"    r2 r0 r1) (:doc "Bitwise XOR")
  (set-reg gpr r2 (logxor (reg gpr r0) (reg gpr r1))))

(deflm32 xori   (:asm "xori"   r1 r0 uimm16) (:doc "Bitwise XOR Immediate")
  (set-reg gpr r1 (logxor (reg gpr r0) uimm16)))

(deflm32 xnor   (:asm "xnor"   r2 r0 r1) (:doc "Bitwise XNOR")
  (set-reg gpr r2 (wrap 32 (lognot (logxor (reg gpr r0) (reg gpr r1))))))

(deflm32 xnori  (:asm "xnori"  r1 r0 uimm16) (:doc "Bitwise XNOR Immediate")
  (set-reg gpr r1 (wrap 32 (lognot (logxor (reg gpr r0) uimm16)))))

;;; ---- Comparisons (set rd to 1 if true else 0) ------------------------------

(deflm32 cmpe    (:asm "cmpe"    r2 r0 r1) (:doc "Compare Equal")
  (set-reg gpr r2 (b2i (= (reg gpr r0) (reg gpr r1)))))

(deflm32 cmpei   (:asm "cmpei"   r1 r0 (simm imm16)) (:doc "Compare Equal Immediate")
  (set-reg gpr r1 (b2i (= (sext 32 (reg gpr r0)) (sext 16 imm16)))))

(deflm32 cmpg    (:asm "cmpg"    r2 r0 r1) (:doc "Compare Greater Than (signed)")
  (set-reg gpr r2 (b2i (> (sext 32 (reg gpr r0)) (sext 32 (reg gpr r1))))))

(deflm32 cmpgi   (:asm "cmpgi"   r1 r0 (simm imm16)) (:doc "Compare Greater Than Immediate (signed)")
  (set-reg gpr r1 (b2i (> (sext 32 (reg gpr r0)) (sext 16 imm16)))))

(deflm32 cmpge   (:asm "cmpge"   r2 r0 r1) (:doc "Compare Greater or Equal (signed)")
  (set-reg gpr r2 (b2i (>= (sext 32 (reg gpr r0)) (sext 32 (reg gpr r1))))))

(deflm32 cmpgei  (:asm "cmpgei"  r1 r0 (simm imm16)) (:doc "Compare Greater or Equal Immediate (signed)")
  (set-reg gpr r1 (b2i (>= (sext 32 (reg gpr r0)) (sext 16 imm16)))))

(deflm32 cmpgeu  (:asm "cmpgeu"  r2 r0 r1) (:doc "Compare Greater or Equal (unsigned)")
  (set-reg gpr r2 (b2i (>= (reg gpr r0) (reg gpr r1)))))

(deflm32 cmpgeui (:asm "cmpgeui" r1 r0 uimm16) (:doc "Compare Greater or Equal Immediate (unsigned)")
  (set-reg gpr r1 (b2i (>= (reg gpr r0) uimm16))))

(deflm32 cmpgu   (:asm "cmpgu"   r2 r0 r1) (:doc "Compare Greater Than (unsigned)")
  (set-reg gpr r2 (b2i (> (reg gpr r0) (reg gpr r1)))))

(deflm32 cmpgui  (:asm "cmpgui"  r1 r0 uimm16) (:doc "Compare Greater Than Immediate (unsigned)")
  (set-reg gpr r1 (b2i (> (reg gpr r0) uimm16))))

(deflm32 cmpne   (:asm "cmpne"   r2 r0 r1) (:doc "Compare Not Equal")
  (set-reg gpr r2 (b2i (/= (reg gpr r0) (reg gpr r1)))))

(deflm32 cmpnei  (:asm "cmpnei"  r1 r0 (simm imm16)) (:doc "Compare Not Equal Immediate")
  (set-reg gpr r1 (b2i (/= (sext 32 (reg gpr r0)) (sext 16 imm16)))))

;;; ---- Optional Hardware Units (mul, div, barrel shifter, signext, user) -----

(deflm32 mul   (:asm "mul"   r2 r0 r1) (:doc "Multiply 32x32 -> low 32")
  (set-reg gpr r2 (wrap 32 (* (reg gpr r0) (reg gpr r1)))))

(deflm32 muli  (:asm "muli"  r1 r0 (simm imm16)) (:doc "Multiply Immediate")
  (set-reg gpr r1 (wrap 32 (* (sext 32 (reg gpr r0)) (sext 16 imm16)))))

(defun lm32-enter-exception (cpu is-debug)
  "Save PC into EA (r30) or BA (r31) and copy IE.IE into EIE/BIE while clearing IE.IE."
  (declare (type lm32 cpu) (type (unsigned-byte 8) is-debug))
  (let* ((ie (aref (lm32-csr cpu) +csr-ie+))
         (ie0 (logand ie 1)))
    (if (/= is-debug 0)
        (progn (setf (aref (lm32-r cpu) 31) (lm32-pc cpu)
                     (aref (lm32-csr cpu) +csr-ie+) (logior (logand ie 2) (ash ie0 2))))
        (progn (setf (aref (lm32-r cpu) 30) (lm32-pc cpu)
                     (aref (lm32-csr cpu) +csr-ie+) (logior (logand ie 4) (ash ie0 1))))))
  nil)

(deflm32 divu  (:asm "divu"  r2 r0 r1) (:doc "Unsigned Divide (traps on zero)")
  (let ((d (reg gpr r1)))
    (if (= d 0)
        (progn (lm32-enter-exception cpu 0) (raise :divide-zero))
        (set-reg gpr r2 (truncate (reg gpr r0) d)))))

(deflm32 modu  (:asm "modu"  r2 r0 r1) (:doc "Unsigned Remainder (traps on zero)")
  (let ((d (reg gpr r1)))
    (if (= d 0)
        (progn (lm32-enter-exception cpu 0) (raise :divide-zero))
        (set-reg gpr r2 (rem (reg gpr r0) d)))))

(deflm32 sl    (:asm "sl"    r2 r0 r1) (:doc "Shift Left Logical")
  (set-reg gpr r2 (wrap 32 (ash (reg gpr r0) (logand (reg gpr r1) 31)))))

(deflm32 sli   (:asm "sli"   r1 r0 imm16) (:doc "Shift Left Logical Immediate")
  (set-reg gpr r1 (wrap 32 (ash (reg gpr r0) (logand imm16 31)))))

(deflm32 sr    (:asm "sr"    r2 r0 r1) (:doc "Shift Right Arithmetic")
  (set-reg gpr r2 (wrap 32 (ash (sext 32 (reg gpr r0)) (- (logand (reg gpr r1) 31))))))

(deflm32 sri   (:asm "sri"   r1 r0 imm16) (:doc "Shift Right Arithmetic Immediate")
  (set-reg gpr r1 (wrap 32 (ash (sext 32 (reg gpr r0)) (- (logand imm16 31))))))

(deflm32 sru   (:asm "sru"   r2 r0 r1) (:doc "Shift Right Logical (unsigned)")
  (set-reg gpr r2 (ash (reg gpr r0) (- (logand (reg gpr r1) 31)))))

(deflm32 srui  (:asm "srui"  r1 r0 imm16) (:doc "Shift Right Logical Immediate (unsigned)")
  (set-reg gpr r1 (ash (reg gpr r0) (- (logand imm16 31)))))

(deflm32 sextb (:asm "sextb" r2 r0) (:doc "Sign-Extend Byte")
  (set-reg gpr r2 (wrap 32 (sext 8 (reg gpr r0)))))

(deflm32 sexth (:asm "sexth" r2 r0) (:doc "Sign-Extend Halfword")
  (set-reg gpr r2 (wrap 32 (sext 16 (reg gpr r0)))))

(deflm32 user  (:asm "user"  r2 r0 r1 user) (:doc "User-Defined Instruction (traps with opcode)")
  (declare (ignore r2 r0 r1))
  (setf (lm32-user-op cpu) user)
  (raise :user))

;;; ---- Loads & Stores (big-endian) -------------------------------------------

(deflm32 lb  (:asm "lb"  r1 r0 (simm imm16)) (:doc "Load Byte (sign-extended)")
  (set-reg gpr r1 (wrap 32 (sext 8 (lm32-load 8 (wrap 32 (+ (reg gpr r0) (sext 16 imm16))))))))

(deflm32 lbu (:asm "lbu" r1 r0 (simm imm16)) (:doc "Load Byte Unsigned")
  (set-reg gpr r1 (lm32-load 8 (wrap 32 (+ (reg gpr r0) (sext 16 imm16))))))

(deflm32 lh  (:asm "lh"  r1 r0 (simm imm16)) (:doc "Load Halfword (sign-extended)")
  (let ((ea (wrap 32 (+ (reg gpr r0) (sext 16 imm16)))))
    (if (/= (logand ea 1) 0)
        (raise :bus-error)
        (set-reg gpr r1 (wrap 32 (sext 16 (lm32-load 16 ea)))))))

(deflm32 lhu (:asm "lhu" r1 r0 (simm imm16)) (:doc "Load Halfword Unsigned")
  (let ((ea (wrap 32 (+ (reg gpr r0) (sext 16 imm16)))))
    (if (/= (logand ea 1) 0)
        (raise :bus-error)
        (set-reg gpr r1 (lm32-load 16 ea)))))

(deflm32 lw  (:asm "lw"  r1 r0 (simm imm16)) (:doc "Load Word")
  (let ((ea (wrap 32 (+ (reg gpr r0) (sext 16 imm16)))))
    (if (/= (logand ea 3) 0)
        (raise :bus-error)
        (set-reg gpr r1 (lm32-load 32 ea)))))

(deflm32 sb  (:asm "sb"  r0 (simm imm16) r1) (:doc "Store Byte")
  (lm32-store 8 (wrap 32 (+ (reg gpr r0) (sext 16 imm16))) (wrap 8 (reg gpr r1))))

(deflm32 sh  (:asm "sh"  r0 (simm imm16) r1) (:doc "Store Halfword")
  (let ((ea (wrap 32 (+ (reg gpr r0) (sext 16 imm16)))))
    (if (/= (logand ea 1) 0)
        (raise :bus-error)
        (lm32-store 16 ea (wrap 16 (reg gpr r1))))))

(deflm32 sw  (:asm "sw"  r0 (simm imm16) r1) (:doc "Store Word")
  (let ((ea (wrap 32 (+ (reg gpr r0) (sext 16 imm16)))))
    (if (/= (logand ea 3) 0)
        (raise :bus-error)
        (lm32-store 32 ea (reg gpr r1)))))

;;; ---- Control Flow (no delay slots) -----------------------------------------

(deflm32 b (:asm "b" r0) (:doc "Branch Indirect (r30=ERET restores EIE->IE, r31=BRET restores BIE->IE)")
  (let ((tgt (reg gpr r0)))
    (when (= r0 30)
      (let ((ie (aref (lm32-csr cpu) +csr-ie+)))
        (setf (aref (lm32-csr cpu) +csr-ie+) (logior (logand ie 6) (bit-at ie 1)))))
    (when (= r0 31)
      (let ((ie (aref (lm32-csr cpu) +csr-ie+)))
        (setf (aref (lm32-csr cpu) +csr-ie+) (logior (logand ie 6) (bit-at ie 2)))))
    (branch-to tgt)))

(deflm32 bi (:asm "bi" (rel26 disp26)) (:doc "Branch Immediate (PC-relative)")
  (branch-to (pc-rel (ash (sext 26 disp26) 2))))

(deflm32 be   (:asm "be"   r0 r1 (rel16 disp16)) (:doc "Branch if Equal")
  (when (= (reg gpr r0) (reg gpr r1))
    (branch-to (pc-rel (ash (sext 16 disp16) 2)))))

(deflm32 bg   (:asm "bg"   r0 r1 (rel16 disp16)) (:doc "Branch if Greater Than (signed)")
  (when (> (sext 32 (reg gpr r0)) (sext 32 (reg gpr r1)))
    (branch-to (pc-rel (ash (sext 16 disp16) 2)))))

(deflm32 bge  (:asm "bge"  r0 r1 (rel16 disp16)) (:doc "Branch if Greater or Equal (signed)")
  (when (>= (sext 32 (reg gpr r0)) (sext 32 (reg gpr r1)))
    (branch-to (pc-rel (ash (sext 16 disp16) 2)))))

(deflm32 bgeu (:asm "bgeu" r0 r1 (rel16 disp16)) (:doc "Branch if Greater or Equal (unsigned)")
  (when (>= (reg gpr r0) (reg gpr r1))
    (branch-to (pc-rel (ash (sext 16 disp16) 2)))))

(deflm32 bgu  (:asm "bgu"  r0 r1 (rel16 disp16)) (:doc "Branch if Greater Than (unsigned)")
  (when (> (reg gpr r0) (reg gpr r1))
    (branch-to (pc-rel (ash (sext 16 disp16) 2)))))

(deflm32 bne  (:asm "bne"  r0 r1 (rel16 disp16)) (:doc "Branch if Not Equal")
  (when (/= (reg gpr r0) (reg gpr r1))
    (branch-to (pc-rel (ash (sext 16 disp16) 2)))))

(deflm32 call (:asm "call" r0) (:doc "Call Indirect (ra = PC + 4)")
  (let ((tgt (reg gpr r0)))
    (set-reg gpr 29 (link-address))
    (branch-to tgt)))

(deflm32 calli (:asm "calli" (rel26 disp26)) (:doc "Call Immediate (ra = PC + 4)")
  (set-reg gpr 29 (link-address))
  (branch-to (pc-rel (ash (sext 26 disp26) 2))))

;;; ---- CSRs & System Exceptions ----------------------------------------------

(deflm32 rcsr (:asm "rcsr" r2 csr) (:doc "Read Control and Status Register")
  (set-reg gpr r2 (lm32-csr-read cpu csr)))

(deflm32 wcsr (:asm "wcsr" csr r1) (:doc "Write Control and Status Register")
  (let ((v (reg gpr r1)))
    (case (logand csr 31)
      (0 (set-reg csr 0 (logand v 7)))                          ; IE[2:0]
      (2 (set-reg csr 2 (logand (reg csr 2) (logxor v #xFFFFFFFF)))) ; IP write-1-to-clear
      (5 nil)                                                   ; CC read-only
      (6 nil)                                                   ; CFG read-only
      (7 (set-reg csr 7 (logand v #xFFFFFF00)))                 ; EBA 256B-aligned
      (9 (set-reg csr 9 (logand v #xFFFFFF00)))                 ; DEBA 256B-aligned
      (10 nil)                                                  ; CFG2 read-only
      (t (set-reg csr (logand csr 31) v)))))

(deflm32 break (:asm "break") (:doc "Breakpoint Exception")
  (lm32-enter-exception cpu 1)
  (raise :break))

(deflm32 scall (:asm "scall") (:doc "System Call Exception")
  (lm32-enter-exception cpu 0)
  (raise :scall))
