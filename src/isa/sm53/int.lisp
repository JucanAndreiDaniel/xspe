;;;; int.lisp - SM53 integer and logic instructions (a few so far), written by hand from the stubs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each body is written from the Sail in gen/stubs.lisp (ScarletNX's
;;;; sm53_int.sail) and the translator functions it calls (emit_int.c,
;;;; registers.c), in the core vocabulary (docs/lisp.md), as the PowerPC's
;;;; alu.lisp is. The three forms of an instruction share a tail macro and
;;;; differ in the second operand (B-REG, B-CBUF, B-IMM, state.lisp).
;;;;
;;;; The guard predicate (pg, pgn) is the step function's (exec.lisp).

(in-package :isa.sm53)

;;; ---- IADD ([sm53_int.sail] execute_IADD; emit_int.c shader_integer_add) ------
;; f48w2: 0 a + b, 1 a - b, 2 b - a, 3 a + b + 1 (.PO); b43 .X adds CC.C;
;; b47 .CC writes CC. A negation is the NOT of the operand and a carry in of
;; 1, so that CC.C is the carry of that sum. The carry in can be 2 (a
;; negation or .PO with .X): the carry out is then the carry of either of
;; the two additions, as the translator makes it.
;; HYPOTHESIS: O for a carry in of 2 is the signed overflow of the whole sum
;; (ADD-OVERFLOW); the translator's formula ignores the carry in. Neither is
;; checked against the hardware.
(defmacro iadd-body (b-form)
  (let ((a (gensym "A")) (b (gensym "B")) (cin (gensym "CIN")) (s0 (gensym "S0")) (s (gensym "S")))
    `(let* ((,a (if (= f48w2 2) (wrap 32 (lognot (gpr ra))) (gpr ra)))
            (,b (if (= f48w2 1) (wrap 32 (lognot ,b-form)) ,b-form))
            (,cin (+ (b2i (/= f48w2 0)) (if (= b43 1) (cc-c) 0)))
            (,s0 (wrap 32 (+ ,a ,b)))
            (,s (wrap 32 (+ ,s0 ,cin))))
       (when (= b47 1)
         (set-cc (if (= b43 1) (logand (b2i (= ,s 0)) (cc-z)) (b2i (= ,s 0)))
                 (bit-at ,s 31)
                 (logior (carry-out 32 ,a ,b) (carry-out 32 ,s0 ,cin))
                 (add-overflow 32 ,a ,b ,cin)))
       (set-gpr rd ,s))))

(defsm53 iadd-r (:doc "IADD_R") (iadd-body (b-reg)))
(defsm53 iadd-c (:doc "IADD_C") (iadd-body (b-cbuf)))
(defsm53 iadd-i (:doc "IADD_I") (iadd-body (b-imm)))

;;; ---- LOP ([sm53_int.sail] execute_LOP, Logic, LopPredicate) ----------------
;; b39 and b40 invert a and b; f41w2: 0 and, 1 or, 2 xor, 3 b; b47 .CC
;; writes Z and S (with b43 .X, Z is also the old Z); the predicate at f48w3
;; (unless PT) is f44w2's: 0 false, 1 true, 2 the result zero, 3 not zero.
(defmacro lop-body (b-form)
  (let ((a (gensym "A")) (b (gensym "B")) (v (gensym "V")))
    `(let* ((,a (if (= b39 1) (wrap 32 (lognot (gpr ra))) (gpr ra)))
            (,b (if (= b40 1) (wrap 32 (lognot ,b-form)) ,b-form))
            (,v (case f41w2 (0 (logand ,a ,b)) (1 (logior ,a ,b)) (2 (logxor ,a ,b)) (t ,b))))
       (set-gpr rd ,v)
       (when (= b47 1)
         (set-cc-zs (if (= b43 1) (logand (b2i (= ,v 0)) (cc-z)) (b2i (= ,v 0))) (bit-at ,v 31)))
       (set-pred f48w3 (case f44w2 (0 0) (1 1) (2 (b2i (= ,v 0))) (t (b2i (/= ,v 0))))))))

(defsm53 lop-r (:doc "LOP_R") (lop-body (b-reg)))
(defsm53 lop-c (:doc "LOP_C") (lop-body (b-cbuf)))
(defsm53 lop-i (:doc "LOP_I") (lop-body (b-imm)))

;;; ---- MOV32I ([sm53_int.sail] execute_MOV32I) --------------------------------
(defsm53 mov32i (:doc "MOV32I") (set-gpr rd f20w32))
