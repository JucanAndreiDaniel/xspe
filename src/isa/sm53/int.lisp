;;;; int.lisp - SM53 integer, logic, shift, bit field and move instructions, written by hand from the stubs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each body is written from the Sail in gen/stubs.lisp (ScarletNX's
;;;; sm53_int.sail) and the translator functions it calls (emit_int.c,
;;;; registers.c), in the core vocabulary (docs/lisp.md), as the PowerPC's
;;;; alu.lisp is. The forms of an instruction share a body macro and differ
;;;; in the second operand (B-REG, B-CBUF, B-IMM, state.lisp). Every body is
;;;; one lane's (state.lisp); the guard predicate is the step's (exec.lisp).
;;;; The forms are docs/norm.md's: REG and SET-REG, CC's fields, BITREV.
;;;; The field names are gen/enc.lisp's (tools/sailscaf/sm53.names).
;;;;
;;;; Not written yet: IMUL and IMAD, XMAD, the video group, PRMT, PSET,
;;;; PSETP, CSETP, P2R, R2P, VSETP, VMAD, VMNMX, ICMP, I2I, LEA, SHF.

(in-package :isa.sm53)

;;; ---- helpers of this file -------------------------------------------------------

;; candidates (README.md): the 32-bit complement, the smaller of two integers
(defmacro not32 (x) `(wrap 32 (lognot ,x)))
(defmacro umin (a b) `(if (< ,a ,b) ,a ,b))

;; width bits of x from offset, sign extended to 32 bits (Sail BitsS); 1 <=
;; width. The core's SEXT takes a constant width, so a run-time width
;; subtracts the field's top bit's weight twice (a candidate, README.md).
;; Sail's BitsU is the core's (bit-field x offset width).
(defmacro bits-s (x offset width)
  (let ((v (gensym "V")))
    `(let ((,v (bit-field ,x ,offset ,width)))
       (wrap 32 (- ,v (ash (bit-at ,v (- ,width 1)) ,width))))))

;; base with width bits from offset made the low bits of insert (Sail
;; BitsInsert): (dpb insert (byte width offset) base), which ctil lowers
;; only with a constant width (a candidate, README.md)
(defmacro bits-insert (base insert offset width)
  `(wrap 32 (logior (logand ,base (not32 (ones ,width ,offset)))
                    (ash (logand ,insert (ones ,width)) ,offset))))

;; a + b as IADD makes it (emit_int.c shader_integer_add): avg 1 negates b, 2
;; a, 3 adds one; x adds CC.C; cc writes CC. A negation is the NOT of the
;; operand and a carry in of 1, so that CC.C is the carry of that sum. With
;; x the carry in can be 2: the carry out is then the carry of either of the
;; two additions, as the translator makes it.
;; HYPOTHESIS: O for a carry in of 2 is the signed overflow of the whole sum
;; (ADD-OVERFLOW); the translator's formula ignores the carry in. Neither is
;; checked against the hardware.
(defmacro int-add (a-form b-form avg x cc)
  (let ((a (gensym "A")) (b (gensym "B")) (cin (gensym "CIN")) (s0 (gensym "S0")) (s (gensym "S")))
    `(let* ((,a (if (= ,avg 2) (not32 ,a-form) ,a-form))
            (,b (if (= ,avg 1) (not32 ,b-form) ,b-form))
            (,cin (+ (b2i (/= ,avg 0)) (if (= ,x 1) (reg-field cc cf) 0)))
            (,s0 (wrap 32 (+ ,a ,b)))
            (,s (wrap 32 (+ ,s0 ,cin))))
       (when (= ,cc 1)
         (set-reg-fields cc
           zf (if (= ,x 1) (logand (b2i (= ,s 0)) (reg-field cc zf)) (b2i (= ,s 0)))
           sf (bit-at ,s 31)
           cf (logior (carry-out 32 ,a ,b) (carry-out 32 ,s0 ,cin))
           of (add-overflow 32 ,a ,b ,cin)))
       ,s)))

;; Z and S of a logic result, with x (.X) the old Z ANDed in; C and O keep
;; their values (registers.c shader_flags_logic_extended)
(defmacro cc-logic (v x)
  (let ((r (gensym "V")))
    `(let ((,r ,v))
       (set-reg-fields cc zf (if (= ,x 1) (logand (b2i (= ,r 0)) (reg-field cc zf)) (b2i (= ,r 0)))
                          sf (bit-at ,r 31)))))

;; a comparison's 2-bit combination with a predicate (Sail Combine53): 0 and, 1 or, 2 xor, 3 the first alone
(defmacro combine (bop l r)
  `(case ,bop (0 (logand ,l ,r)) (1 (logior ,l ,r)) (2 (logxor ,l ,r)) (t ,l)))

;; the comparison cmp of a and b (emit_int.c shader_integer_compare): 1 lt,
;; 2 eq, 3 le, 4 gt, 5 ne, 6 ge, 0 false, 7 true; signed with SIGNED. With x
;; (a .X compare of the high words of a wider value) equality defers to the
;; flags of the low words' compare: lt and ge to C, eq to Z.
(defmacro int-compare (a-form b-form)
  (let ((a (gensym "A")) (b (gensym "B")) (lt (gensym "LT")) (gt (gensym "GT")) (eq (gensym "EQ")))
    `(let* ((,a ,a-form) (,b ,b-form)
            (,lt (if (= signed 1) (b2i (< (sext 32 ,a) (sext 32 ,b))) (b2i (< ,a ,b))))
            (,gt (if (= signed 1) (b2i (> (sext 32 ,a) (sext 32 ,b))) (b2i (> ,a ,b))))
            (,eq (b2i (= ,a ,b))))
       (if (= x 0)
           (case cmp (1 ,lt) (2 ,eq) (3 (logior ,lt ,eq)) (4 ,gt) (5 (- 1 ,eq)) (6 (logior ,gt ,eq)) (0 0) (t 1))
           (case cmp
             (1 (logior ,lt (logand ,eq (- 1 (reg-field cc cf)))))
             (2 (logand ,eq (reg-field cc zf)))
             (3 (logior ,lt (logand ,eq (logior (reg-field cc zf) (- 1 (reg-field cc cf))))))
             (4 (logior ,gt (logand ,eq (- 1 (reg-field cc zf)) (reg-field cc cf))))
             (5 (logior (- 1 ,eq) (- 1 (reg-field cc zf))))
             (6 (logior ,gt (logand ,eq (reg-field cc cf))))
             (0 0) (t 1))))))

;;; ---- IADD, IADD32I ([sm53_int.sail] execute_IADD, execute_IADD32I) -----------
(defsm53 iadd-r (:doc "IADD_R") (set-reg gpr rd (int-add (reg gpr ra) (b-reg) avg x cc)))
(defsm53 iadd-c (:doc "IADD_C") (set-reg gpr rd (int-add (reg gpr ra) (b-cbuf) avg x cc)))
(defsm53 iadd-i (:doc "IADD_I") (set-reg gpr rd (int-add (reg gpr ra) (b-imm) avg x cc)))
(defsm53 iadd32i (:doc "IADD32I") (set-reg gpr rd (int-add (reg gpr ra) imm32 avg x cc)))

;;; ---- IADD3 ([sm53_int.sail] execute_IADD3, HalfOf3) -------------------------
;; a + b + c, each negated with neg-a, neg-b, neg-c; the register form's
;; halves (1 the low, 2 the high) and the shift of the first sum (1 right by
;; 16 with its carry as bit 16, 2 left by 16); x the carry in; cc writes Z, S
;; and C (O keeps its value)
(defmacro half3 (v half) `(case ,half (1 (logand ,v #xFFFF)) (2 (ash ,v -16)) (t ,v)))

(defmacro iadd3-body (a0 b0 c0 shift-form)
  `(let* ((sh ,shift-form)
          (a1 (if (= neg-a 1) (wrap 32 (- ,a0)) ,a0))
          (b1 (if (= neg-b 1) (wrap 32 (- ,b0)) ,b0))
          (c1 (if (= neg-c 1) (wrap 32 (- ,c0)) ,c0))
          (s0 (wrap 32 (+ a1 b1)))
          (k0 (carry-out 32 a1 b1))
          (s1 (case sh (1 (logior (ash s0 -16) (ash k0 16))) (2 (wrap 32 (ash s0 16))) (t s0)))
          (s2 (wrap 32 (+ s1 c1)))
          (k1 (carry-out 32 s1 c1))
          (cin (if (= x 1) (reg-field cc cf) 0))
          (s3 (wrap 32 (+ s2 cin)))
          (k2 (carry-out 32 s2 cin)))
     (when (= cc 1)
       (set-reg-fields cc
         zf (if (= x 1) (logand (b2i (= s3 0)) (reg-field cc zf)) (b2i (= s3 0)))
         sf (bit-at s3 31)
         cf (logior k1 k2 (if (or (= sh 1) (= sh 2)) 0 k0))))
     (set-reg gpr rd s3)))

(defsm53 iadd3-r (:doc "IADD3_R")
  (iadd3-body (half3 (reg gpr ra) half-a) (half3 (b-reg) half-b) (half3 (reg gpr rc) half-c) shift))
(defsm53 iadd3-c (:doc "IADD3_C") (iadd3-body (reg gpr ra) (b-cbuf) (reg gpr rc) 0))
(defsm53 iadd3-i (:doc "IADD3_I") (iadd3-body (reg gpr ra) (b-imm) (reg gpr rc) 0))

;;; ---- LOP, LOP32I ([sm53_int.sail] execute_LOP, execute_LOP32I, Logic) -------
;; inv-a and inv-b invert the operands; op: 0 and, 1 or, 2 xor, 3 b; cc
;; writes Z and S (with x, Z is also the old Z); LOP's predicate pred-d
;; (unless PT) is pred-mode's: 0 false, 1 true, 2 the result zero, 3 not zero
(defmacro lop-value (b-form)
  `(let ((a (if (= inv-a 1) (not32 (reg gpr ra)) (reg gpr ra)))
         (b (if (= inv-b 1) (not32 ,b-form) ,b-form)))
     (case op (0 (logand a b)) (1 (logior a b)) (2 (logxor a b)) (t b))))

(defmacro lop-predicate (v)
  `(set-pred pred-d (case pred-mode (0 0) (1 1) (2 (b2i (= ,v 0))) (t (b2i (/= ,v 0))))))

(defmacro lop-body (b-form)
  `(let ((v (lop-value ,b-form)))
     (set-reg gpr rd v)
     (when (= cc 1) (cc-logic v x))
     (lop-predicate v)))

(defsm53 lop-r (:doc "LOP_R") (lop-body (b-reg)))
(defsm53 lop-c (:doc "LOP_C") (lop-body (b-cbuf)))
(defsm53 lop-i (:doc "LOP_I") (lop-body (b-imm)))
(defsm53 lop32i (:doc "LOP32I")
  (let ((v (lop-value imm32)))
    (set-reg gpr rd v)
    (when (= cc 1) (cc-logic v x))))

;;; ---- LOP3 ([sm53_int.sail] execute_LOP3; lut3.sail) --------------------------
;; bit i of the result is bit (4 a_i + 2 b_i + c_i) of lut: the truth table of
;; a, b and c. cc with x as LOP's; the register form's predicate as LOP's
(defmacro lut3 (a-form b-form c-form)
  `(let ((a ,a-form) (b ,b-form) (c ,c-form))
     (logior (if (= (bit-at lut 0) 1) (logand (not32 a) (not32 b) (not32 c)) 0)
             (if (= (bit-at lut 1) 1) (logand (not32 a) (not32 b) c) 0)
             (if (= (bit-at lut 2) 1) (logand (not32 a) b (not32 c)) 0)
             (if (= (bit-at lut 3) 1) (logand (not32 a) b c) 0)
             (if (= (bit-at lut 4) 1) (logand a (not32 b) (not32 c)) 0)
             (if (= (bit-at lut 5) 1) (logand a (not32 b) c) 0)
             (if (= (bit-at lut 6) 1) (logand a b (not32 c)) 0)
             (if (= (bit-at lut 7) 1) (logand a b c) 0))))

(defsm53 lop3-r (:doc "LOP3_R")
  (let ((v (lut3 (reg gpr ra) (b-reg) (reg gpr rc))))
    (set-reg gpr rd v)
    (when (= cc 1) (cc-logic v x))
    (lop-predicate v)))
(defsm53 lop3-c (:doc "LOP3_C")
  (let ((v (lut3 (reg gpr ra) (b-cbuf) (reg gpr rc))))
    (set-reg gpr rd v)
    (when (= cc 1) (cc-logic v x))))
(defsm53 lop3-i (:doc "LOP3_I")
  (let ((v (lut3 (reg gpr ra) (b-imm) (reg gpr rc))))
    (set-reg gpr rd v)
    (when (= cc 1) (cc-logic v x))))

;;; ---- MOV, MOV32I, SEL ([sm53_int.sail] execute_MOV, execute_MOV32I, execute_SEL) ---
;; MOV writes only with the mask 1 or 15 (the translator's reading: a mask of
;; part of a vector is left out)
(defsm53 mov-r (:doc "MOV_R") (when (or (= mask 1) (= mask 15)) (set-reg gpr rd (b-reg))))
(defsm53 mov-c (:doc "MOV_C") (when (or (= mask 1) (= mask 15)) (set-reg gpr rd (b-cbuf))))
(defsm53 mov-i (:doc "MOV_I") (when (or (= mask 1) (= mask 15)) (set-reg gpr rd (b-imm))))
(defsm53 mov32i (:doc "MOV32I") (set-reg gpr rd imm32))

(defsm53 sel-r (:doc "SEL_R") (set-reg gpr rd (if (= (pred-neg pred-s pred-s-not) 1) (reg gpr ra) (b-reg))))
(defsm53 sel-c (:doc "SEL_C") (set-reg gpr rd (if (= (pred-neg pred-s pred-s-not) 1) (reg gpr ra) (b-cbuf))))
(defsm53 sel-i (:doc "SEL_I") (set-reg gpr rd (if (= (pred-neg pred-s pred-s-not) 1) (reg gpr ra) (b-imm))))

;;; ---- ISETP, ISET ([sm53_int.sail] execute_ISETP, execute_ISET) ---------------
;; the comparison combined (bop) with the predicate pred-s: ISETP writes the
;; result to pred-d and that of the negated comparison to pred-dn; ISET writes
;; 1.0 (bf) or all ones where it holds, else 0, and cc the logic flags
(defmacro isetp-body (b-form)
  `(let ((test (int-compare (reg gpr ra) ,b-form))
         (p (pred-neg pred-s pred-s-not)))
     (set-pred pred-d (combine bop test p))
     (set-pred pred-dn (combine bop (- 1 test) p))))

(defmacro iset-body (b-form)
  `(let* ((test (combine bop (int-compare (reg gpr ra) ,b-form) (pred-neg pred-s pred-s-not)))
          (v (if (= test 1) (if (= bf 1) #x3F800000 #xFFFFFFFF) 0)))
     (when (= cc 1) (cc-logic v 0))
     (set-reg gpr rd v)))

(defsm53 isetp-r (:doc "ISETP_R") (isetp-body (b-reg)))
(defsm53 isetp-c (:doc "ISETP_C") (isetp-body (b-cbuf)))
(defsm53 isetp-i (:doc "ISETP_I") (isetp-body (b-imm)))
(defsm53 iset-r (:doc "ISET_R") (iset-body (b-reg)))
(defsm53 iset-c (:doc "ISET_C") (iset-body (b-cbuf)))
(defsm53 iset-i (:doc "ISET_I") (iset-body (b-imm)))

;;; ---- IMNMX ([sm53_int.sail] execute_IMNMX) -----------------------------------
;; the minimum of a and b where pred-s holds, else the maximum, signed with signed
(defmacro imnmx-body (b-form)
  `(let* ((a (reg gpr ra)) (b ,b-form)
          (less (if (= signed 1) (b2i (< (sext 32 a) (sext 32 b))) (b2i (< a b))))
          (v (if (= (pred-neg pred-s pred-s-not) 1)
                 (if (= less 1) a b)
                 (if (= less 1) b a))))
     (when (= cc 1) (cc-logic v 0))
     (set-reg gpr rd v)))

(defsm53 imnmx-r (:doc "IMNMX_R") (imnmx-body (b-reg)))
(defsm53 imnmx-c (:doc "IMNMX_C") (imnmx-body (b-cbuf)))
(defsm53 imnmx-i (:doc "IMNMX_I") (imnmx-body (b-imm)))

;;; ---- SHL, SHR ([sm53_int.sail] execute_SHL, execute_SHR) ---------------------
;; SHL: a << b, the count wrapped to 5 bits with w, else 0 from 32 on
(defmacro shl-body (b-form)
  `(let ((n ,b-form))
     (set-reg gpr rd (if (= w 1)
                     (wrap 32 (ash (reg gpr ra) (wrap 5 n)))
                     (if (< n 32) (wrap 32 (ash (reg gpr ra) n)) 0)))))

;; SHR: a (bit-reversed first with rev) >> b; arithmetic with signed, the
;; count clamped to 31 unless wrapped (w); logical else, 0 from 32 on unless
;; wrapped
(defmacro shr-body (b-form)
  `(let ((n ,b-form)
         (s (if (= rev 1) (bitrev 32 (reg gpr ra)) (reg gpr ra))))
     (set-reg gpr rd (if (= signed 1)
                     (wrap 32 (ash (sext 32 s) (- (if (= w 1) (wrap 5 n) (umin n 31)))))
                     (if (and (= w 0) (>= n 32)) 0 (ash s (- (wrap 5 n))))))))

(defsm53 shl-r (:doc "SHL_R") (shl-body (b-reg)))
(defsm53 shl-c (:doc "SHL_C") (shl-body (b-cbuf)))
(defsm53 shl-i (:doc "SHL_I") (shl-body (b-imm)))
(defsm53 shr-r (:doc "SHR_R") (shr-body (b-reg)))
(defsm53 shr-c (:doc "SHR_C") (shr-body (b-cbuf)))
(defsm53 shr-i (:doc "SHR_I") (shr-body (b-imm)))

;;; ---- BFE, BFI ([sm53_int.sail] execute_BFE, execute_BFI) --------------------
;; BFE: the field of a (bit-reversed with rev) at the packed operand's offset
;; (its low byte, clamped to 31) and width (its second byte, cut at the
;; word's end), signed with signed; an empty field, or unsigned at an offset
;; of 32 or more, is 0; cc the logic flags
(defmacro bfe-body (b-form)
  `(let* ((packed ,b-form)
          (src (if (= rev 1) (bitrev 32 (reg gpr ra)) (reg gpr ra)))
          (raw-offset (bit-field packed 0 8))
          (offset (umin raw-offset 31))
          (width (umin (bit-field packed 8 8) (- 32 offset)))
          (v (cond ((or (= width 0) (and (= signed 0) (>= raw-offset 32))) 0)
                   ((= signed 1) (bits-s src offset width))
                   (t (bit-field src offset width)))))
     (when (= cc 1) (cc-logic v 0))
     (set-reg gpr rd v)))

(defsm53 bfe-r (:doc "BFE_R") (bfe-body (b-reg)))
(defsm53 bfe-c (:doc "BFE_C") (bfe-body (b-cbuf)))
(defsm53 bfe-i (:doc "BFE_I") (bfe-body (b-imm)))

;; BFI: a's low bits into the base at the packed operand's offset (its low
;; byte) and width (its second), an offset past 31 leaving the base, a width
;; cut at the word's end; cc the logic flags. The forms: R base Rc, packed
;; Rb; RC base the constant, packed Rc; CR base Rc, packed the constant; I
;; base Rc, packed the immediate
(defmacro bfi-body (base-form packed-form)
  `(let* ((base ,base-form)
          (packed ,packed-form)
          (offset (bit-field packed 0 8))
          (width (if (< offset 32) (umin (bit-field packed 8 8) (- 32 offset)) 0))
          (v (if (and (< offset 32) (/= width 0)) (bits-insert base (reg gpr ra) offset width) base)))
     (when (= cc 1) (cc-logic v 0))
     (set-reg gpr rd v)))

(defsm53 bfi-r (:doc "BFI_R") (bfi-body (reg gpr rc) (b-reg)))
(defsm53 bfi-rc (:doc "BFI_RC") (bfi-body (b-cbuf) (reg gpr rc)))
(defsm53 bfi-cr (:doc "BFI_CR") (bfi-body (reg gpr rc) (b-cbuf)))
(defsm53 bfi-i (:doc "BFI_I") (bfi-body (reg gpr rc) (b-imm)))

;;; ---- ISCADD, ISCADD32I ([sm53_int.sail] execute_ISCADD) ----------------------
;; (a << shift) + b, IADD's negation (avg) and flags (cc), no .X; ISCADD32I
;; adds a 32-bit immediate and has no negation
(defsm53 iscadd-r (:doc "ISCADD_R") (set-reg gpr rd (int-add (wrap 32 (ash (reg gpr ra) shift)) (b-reg) avg 0 cc)))
(defsm53 iscadd-c (:doc "ISCADD_C") (set-reg gpr rd (int-add (wrap 32 (ash (reg gpr ra) shift)) (b-cbuf) avg 0 cc)))
(defsm53 iscadd-i (:doc "ISCADD_I") (set-reg gpr rd (int-add (wrap 32 (ash (reg gpr ra) shift)) (b-imm) avg 0 cc)))
(defsm53 iscadd32i (:doc "ISCADD32I") (set-reg gpr rd (int-add (wrap 32 (ash (reg gpr ra) shift)) imm32 0 0 cc)))

;;; ---- POPC, FLO ([sm53_int.sail] execute_POPC, execute_FLO) -------------------
(defsm53 popc-r (:doc "POPC_R") (set-reg gpr rd (popcnt 32 (if (= inv 1) (not32 (b-reg)) (b-reg)))))
(defsm53 popc-c (:doc "POPC_C") (set-reg gpr rd (popcnt 32 (if (= inv 1) (not32 (b-cbuf)) (b-cbuf)))))
(defsm53 popc-i (:doc "POPC_I") (set-reg gpr rd (popcnt 32 (if (= inv 1) (not32 (b-imm)) (b-imm)))))

;; FLO: the place of the highest bit set of b (inverted with inv; a negative
;; value's inverse when signed), #xFFFFFFFF where none is; with sh its
;; distance from 31 instead
(defmacro flo-body (b-form)
  `(let* ((v0 (if (= inv 1) (not32 ,b-form) ,b-form))
          (v (if (and (= signed 1) (= (bit-at v0 31) 1)) (not32 v0) v0))
          (index (wrap 32 (- 31 (clz 32 v)))))
     (set-reg gpr rd (if (and (= sh 1) (/= v 0)) (- 31 index) index))))

(defsm53 flo-r (:doc "FLO_R") (flo-body (b-reg)))
(defsm53 flo-c (:doc "FLO_C") (flo-body (b-cbuf)))
(defsm53 flo-i (:doc "FLO_I") (flo-body (b-imm)))
