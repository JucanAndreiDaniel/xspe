;;;; fpu.lisp - SM53 floating point: FADD, FMUL, FFMA, FMNMX, FSETP, FSET, F2F, F2I and I2F on the core's IEEE primitives.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each operation is a primitive of docs/float.md (fadd, fmul, ffma, fcvt,
;;;; fcvt-to-int, int-to-f, fround-int, the comparisons), with Maxwell's
;;;; rules written around it, as docs/float.md asks. The fields are the
;;;; Sail's (ScarletNX's sm53_float.sail) and, where the Sail leaves them to
;;;; the translator's C (emit_float.c) or ignores them, Mesa's GM107 emitter
;;;; (nv50_ir_emit_gm107.cpp, MIT: the rounding mode at 39-40, FFMA's at
;;;; 51-52, FSETP's FTZ at 47, FSET's at 55); tools/sailscaf/sm53.names
;;;; names them. The rules:
;;;;
;;;; * Rounding (RND): 0 RN to nearest even, 1 RM toward -infinity, 2 RP
;;;;   toward +infinity, 3 RZ toward zero (Mesa's emitRND). The 32-bit
;;;;   immediate forms (FADD32I, FMUL32I, FFMA32I) round to nearest.
;;;; * FTZ: a subnormal operand is read as a zero of its sign, and a
;;;;   subnormal result is written as one (PTX's .ftz, "flushes subnormal
;;;;   inputs and results to sign-preserving zero"). Without it subnormals
;;;;   are kept. FMUL's and FFMA's FMZ field is 1 FTZ, 2 FMZ (Mesa's emitFMZ:
;;;;   dnz << 1 | ftz).
;;;; * FMZ: a zero factor (after FTZ) makes FMUL's product +0 and FFMA's
;;;;   result the addend, even with an infinity or a NaN (the Sail).
;;;; * NaN: a NaN result is the canonical NaN #x7FFFFFFF (#x7FFF a half,
;;;;   #x7FFFFFFFFFFFFFFF a double), whatever the operands' payloads.
;;;;   HYPOTHESIS: PTX's canonical NaN; no capture of the GM20B confirms it.
;;;; * .SAT: the result clamped to [+0, 1.0]; a NaN or a negative value
;;;;   (-0 too) gives +0 (PTX's .sat). HYPOTHESIS for -0.
;;;; * FMNMX: a NaN operand gives the other operand; two give the canonical
;;;;   NaN; -0 < +0 (the Sail; PTX's min and max).
;;;; * The comparisons (FSETP, FSET, 48-51): 1 lt, 2 eq, 3 le, 4 gt, 5 ne,
;;;;   6 ge (ordered: false on a NaN), 7 num, 8 nan, 9-14 the same as 1-6
;;;;   or unordered, 0 false, 15 true (gpu.sail's FCompare).
;;;;
;;;; Not written: MUFU and RRO (MUFU's functions are approximations of a
;;;; precision the hardware fixes and no primitive gives: README.md), FCMP,
;;;; FSWZADD, the doubles' group (DADD ...), the halves' (HADD2 ...), FCHK.

(in-package :isa.sm53)

;;; ---- Maxwell's rules around the primitives (README.md lists them) ----------------

;; Maxwell's rounding field as the primitives' code: RN :rne 0, RM :rdn 4, RP :rup 3, RZ :rtz 2
(defmacro rm-of (rnd) `(case ,rnd (0 0) (1 4) (2 3) (t 2)))

;; an operand's absolute value, then its negation (emit_float.c shader_float_mod)
(defmacro fmod32 (x absolute negate)
  (let ((v (gensym "V")))
    `(let ((,v (if (= ,absolute 1) (fabs :f32 ,x) ,x)))
       (if (= ,negate 1) (fneg :f32 ,v) ,v))))

;; FTZ on an operand and on a result
(defmacro daz32 (x ftz) `(if (= ,ftz 1) (fdaz :f32 ,x) ,x))
(defmacro ftz32 (x ftz) `(if (= ,ftz 1) (fftz :f32 ,x) ,x))

;; the canonical NaN for a NaN result
(defmacro canon (fmt x)
  (let ((v (gensym "V")))
    `(let ((,v ,x))
       (if (fnan-p ,fmt ,v) ,(ecase fmt (:f16 #x7FFF) (:f32 #x7FFFFFFF) (:f64 #x7FFFFFFFFFFFFFFF)) ,v))))

;; .SAT: [+0, 1.0], a NaN or a negative value +0
(defmacro fsat (fmt x sat)
  (let ((v (gensym "V")) (one (ecase fmt (:f16 #x3C00) (:f32 #x3F800000) (:f64 #x3FF0000000000000))))
    `(let ((,v ,x))
       (cond ((/= ,sat 1) ,v)
             ((or (fnan-p ,fmt ,v) (= (fsign ,fmt ,v) 1)) 0)
             ((= (flt ,fmt ,one ,v) 1) ,one)
             (t ,v)))))

;; the float operands of the C and I forms: the constant buffer's word, and
;; the 19-bit immediate as bits 30-12 of the float with its sign at 56
;; (emit_float.c shader_float_imm20)
(defmacro fb-imm () `(logior (ash imm 12) (ash imm-sign 31)))

;; a comparison of gpu.sail's FCompare codes, 1 or 0
(defmacro fcompare (cmp a b)
  (let ((x (gensym "A")) (y (gensym "B")) (u (gensym "U")) (c (gensym "C")))
    `(let* ((,x ,a) (,y ,b) (,u (funord :f32 ,x ,y)) (,c ,cmp))
       (if (or (= ,c 0) (= ,c 15) (= ,c 7) (= ,c 8))
           (case ,c (0 0) (15 1) (7 (- 1 ,u)) (t ,u))
           (logior (if (>= ,c 9) ,u 0)
                   (case (if (>= ,c 9) (- ,c 8) ,c)
                     (1 (flt :f32 ,x ,y)) (2 (feq :f32 ,x ,y)) (3 (fle :f32 ,x ,y))
                     (4 (flt :f32 ,y ,x)) (5 (b2i (and (= ,u 0) (= (feq :f32 ,x ,y) 0))))
                     (t (fle :f32 ,y ,x))))))))

;;; ---- FADD, FMUL ([sm53_float.sail] execute_FADD) ---------------------------------

(defmacro fadd-body (b-form rnd-form sat-form)
  `(let* ((a (daz32 (fmod32 (reg gpr ra) abs-a neg-a) ftz))
          (b (daz32 (fmod32 ,b-form abs-b neg-b) ftz)))
     (set-reg gpr rd (fsat :f32 (canon :f32 (ftz32 (fadd :f32 (rm-of ,rnd-form) a b) ftz)) ,sat-form))))

(defsm53 fadd-r (:doc "FADD_R") (fadd-body (reg gpr rb) rnd sat))
(defsm53 fadd-c (:doc "FADD_C") (fadd-body (b-cbuf) rnd sat))
(defsm53 fadd-i (:doc "FADD_I") (fadd-body (fb-imm) rnd sat))
(defsm53 fadd32i (:doc "FADD32I") (fadd-body imm32 0 0))

;; FMUL: a * b (b negated with neg-b), FTZ and FMZ in the fmz field, then
;; the scale (41-43: 1, 0.5, 0.25, 0.125, 8, 4, 2) as a second product
;; rounded to nearest (the Sail's FMulNC), then .SAT
;; HYPOTHESIS: the hardware may scale the exponent with no second rounding;
;; the two differ only where the scaled product is subnormal.
(defmacro fmul-body (b-form neg-form rnd-form fmz-form scale-form sat-form)
  `(let* ((ftz (bit-at ,fmz-form 0))
          (a (daz32 (reg gpr ra) ftz))
          (b (daz32 (if (= ,neg-form 1) (fneg :f32 ,b-form) ,b-form) ftz))
          (p (ftz32 (fmul :f32 (rm-of ,rnd-form) a b) ftz))
          (z (if (and (= ,fmz-form 2) (or (= (feq :f32 a 0) 1) (= (feq :f32 b 0) 1))) 0 p))
          (s (case ,scale-form
               (0 z)
               (t (fmul :f32 :rne z (case ,scale-form (1 #x3F000000) (2 #x3E800000) (3 #x3E000000)
                                      (4 #x41000000) (5 #x40800000) (t #x40000000)))))))
     (set-reg gpr rd (fsat :f32 (canon :f32 s) ,sat-form))))

(defsm53 fmul-r (:doc "FMUL_R") (fmul-body (reg gpr rb) neg-b rnd fmz scale sat))
(defsm53 fmul-c (:doc "FMUL_C") (fmul-body (b-cbuf) neg-b rnd fmz scale sat))
(defsm53 fmul-i (:doc "FMUL_I") (fmul-body (fb-imm) neg-b rnd fmz scale sat))
(defsm53 fmul32i (:doc "FMUL32I") (fmul-body imm32 0 0 fmz 0 sat))

;;; ---- FFMA ([sm53_float.sail] execute_FFMA) ---------------------------------------
;; a * b + c with one rounding; b and c negated (FFMA32I: a and c); FTZ and
;; FMZ in fmz (FMZ: a zero factor gives c); .SAT
(defmacro ffma-body (a-form b-form c-form rnd-form)
  `(let* ((ftz (bit-at fmz 0))
          (a (daz32 ,a-form ftz))
          (b (daz32 ,b-form ftz))
          (c (daz32 ,c-form ftz))
          (r (if (and (= fmz 2) (or (= (feq :f32 a 0) 1) (= (feq :f32 b 0) 1)))
                 c
                 (ftz32 (ffma :f32 (rm-of ,rnd-form) a b c) ftz))))
     (set-reg gpr rd (fsat :f32 (canon :f32 r) sat))))

(defmacro negf (x neg) `(if (= ,neg 1) (fneg :f32 ,x) ,x))

(defsm53 ffma-r (:doc "FFMA_R") (ffma-body (reg gpr ra) (negf (reg gpr rb) neg-b) (negf (reg gpr rc) neg-c) rnd))
(defsm53 ffma-rc (:doc "FFMA_RC") (ffma-body (reg gpr ra) (negf (reg gpr rc) neg-b) (negf (b-cbuf) neg-c) rnd))
(defsm53 ffma-cr (:doc "FFMA_CR") (ffma-body (reg gpr ra) (negf (b-cbuf) neg-b) (negf (reg gpr rc) neg-c) rnd))
(defsm53 ffma-i (:doc "FFMA_I") (ffma-body (reg gpr ra) (negf (fb-imm) neg-b) (negf (reg gpr rc) neg-c) rnd))
(defsm53 ffma32i (:doc "FFMA32I") (ffma-body (negf (reg gpr ra) neg-a) imm32 (negf (reg gpr rd) neg-c) 0))

;;; ---- FMNMX ([sm53_float.sail] execute_FMNMX) -------------------------------------
;; the minimum where pred-s holds, else the maximum; a NaN gives the other
;; operand, two the canonical NaN; FTZ (44) on the operands
(defmacro fmnmx-body (b-form)
  `(let ((a (daz32 (fmod32 (reg gpr ra) abs-a neg-a) ftz))
         (b (daz32 (fmod32 ,b-form abs-b neg-b) ftz)))
     (set-reg gpr rd
              (cond ((and (fnan-p :f32 a) (fnan-p :f32 b)) #x7FFFFFFF)
                    ((fnan-p :f32 a) b)
                    ((fnan-p :f32 b) a)
                    ((= (pred-neg pred-s pred-s-not) 1) (fmin :f32 a b))
                    (t (fmax :f32 a b))))))

(defsm53 fmnmx-r (:doc "FMNMX_R") (fmnmx-body (reg gpr rb)))
(defsm53 fmnmx-c (:doc "FMNMX_C") (fmnmx-body (b-cbuf)))
(defsm53 fmnmx-i (:doc "FMNMX_I") (fmnmx-body (fb-imm)))

;;; ---- FSETP, FSET ([sm53_float.sail] execute_FSETP, execute_FSET) -----------------
;; the comparison of a and b combined (bop) with pred-s: FSETP writes it to
;; pred-d and that of the negated comparison to pred-dn; FSET writes 1.0
;; (bf) or all ones where it holds, else 0, and cc the logic flags
(defmacro fsetp-body (b-form)
  `(let* ((a (daz32 (fmod32 (reg gpr ra) abs-a neg-a) ftz))
          (b (daz32 (fmod32 ,b-form abs-b neg-b) ftz))
          (test (fcompare cmp a b))
          (p (pred-neg pred-s pred-s-not)))
     (set-pred pred-d (combine bop test p))
     (set-pred pred-dn (combine bop (- 1 test) p))))

(defsm53 fsetp-r (:doc "FSETP_R") (fsetp-body (reg gpr rb)))
(defsm53 fsetp-c (:doc "FSETP_C") (fsetp-body (b-cbuf)))
(defsm53 fsetp-i (:doc "FSETP_I") (fsetp-body (fb-imm)))

(defmacro fset-body (b-form)
  `(let* ((a (daz32 (fmod32 (reg gpr ra) abs-a neg-a) ftz))
          (b (daz32 (fmod32 ,b-form abs-b neg-b) ftz))
          (test (combine bop (fcompare cmp a b) (pred-neg pred-s pred-s-not)))
          (v (if (= test 1) (if (= bf 1) #x3F800000 #xFFFFFFFF) 0)))
     (when (= cc 1) (cc-logic v 0))
     (set-reg gpr rd v)))

(defsm53 fset-r (:doc "FSET_R") (fset-body (reg gpr rb)))
(defsm53 fset-c (:doc "FSET_C") (fset-body (b-cbuf)))
(defsm53 fset-i (:doc "FSET_I") (fset-body (fb-imm)))

;;; ---- the conversions' sources (emit_float.c shader_conversion_source_f32,
;;; shader_double_source): an F16 is the half at 41 of the word, an F32 the
;;; word, an F64 a register pair, a constant buffer's two words, or the
;;; immediate as its high word ------------------------------------------------------

(defmacro word-r () `(reg gpr rb))
(defmacro word-c () `(b-cbuf))
(defmacro word-i () `(fb-imm))
(defmacro dword-r () `(logior (reg gpr rb) (ash (reg gpr (wrap 8 (+ rb 1))) 32)))
(defmacro dword-c () `(logior (cbuf cbuf-bank (* cbuf-offset 4)) (ash (cbuf cbuf-bank (+ (* cbuf-offset 4) 4)) 32)))
(defmacro dword-i () `(ash (fb-imm) 32))

;; a 64-bit result in Rd and Rd + 1
(defmacro set-pair (v)
  (let ((x (gensym "V")))
    `(let ((,x ,v))
       (set-reg gpr rd (wrap 32 ,x))
       (set-reg gpr (wrap 8 (+ rd 1)) (ash ,x -32)))))

;; FMT's operand modifiers and FTZ
(defmacro fmod-f (fmt x absolute negate ftz)
  `(let ((v (if (= ,absolute 1) (fabs ,fmt ,x) ,x)))
     (let ((w (if (= ,negate 1) (fneg ,fmt v) v)))
       (if (= ,ftz 1) (fdaz ,fmt w) w))))

;;; ---- F2F (emit_float.c shader_f2f) ---------------------------------------------
;; between formats (8-9 the result's, 10-11 the source's: 1 F16, 2 F32, 3
;; F64): a widening is exact, a narrowing rounds by rnd; between equal
;; formats, int-rnd (42) rounds to an integral value by rnd (even, floor,
;; ceil, trunc). abs-b, neg-b, FTZ (44); .SAT (50) on an F16 or F32 source.
;; A half result is the word's low half.
(defmacro f2f-one (sfmt dfmt src)
  `(let* ((x (fmod-f ,sfmt ,src abs-b neg-b ftz))
          (y ,(if (eq sfmt dfmt)
                  `(if (= int-rnd 1) (fround-int ,sfmt (rm-of rnd) x) x)
                  `(fcvt ,dfmt ,sfmt (rm-of rnd) x)))
          (z (canon ,dfmt (if (= ftz 1) (fftz ,dfmt y) y))))
     ,(if (eq dfmt :f64) `(set-pair z) `(set-reg gpr rd (fsat ,dfmt z ,(if (eq sfmt :f64) 0 'sat))))))

(defmacro f2f-body (word dword)
  `(case src-fmt
     (1 (let ((h (bit-field ,word (* 16 half) 16)))
          (case dst-fmt (1 (f2f-one :f16 :f16 h)) (3 (f2f-one :f16 :f64 h)) (t (f2f-one :f16 :f32 h)))))
     (3 (let ((d ,dword))
          (case dst-fmt (1 (f2f-one :f64 :f16 d)) (3 (f2f-one :f64 :f64 d)) (t (f2f-one :f64 :f32 d)))))
     (t (let ((f ,word))
          (case dst-fmt (1 (f2f-one :f32 :f16 f)) (3 (f2f-one :f32 :f64 f)) (t (f2f-one :f32 :f32 f)))))))

(defsm53 f2f-r (:doc "F2F_R") (f2f-body (word-r) (dword-r)))
(defsm53 f2f-c (:doc "F2F_C") (f2f-body (word-c) (dword-c)))
(defsm53 f2f-i (:doc "F2F_I") (f2f-body (word-i) (dword-i)))

;;; ---- F2I (emit_float.c shader_f2i) ---------------------------------------------
;; a float rounded by rnd (even, floor, ceil, trunc) to an integer of 16,
;; 32 or 64 bits (8-9: 1, 2, 3), signed with signed (12), saturated to its
;; range. A NaN gives 0 from an F16 or F32 into 16 or 32 bits, and the top
;; bit alone from an F64 or into 64 bits (PTX's cvt). A 16-bit result is
;; extended to the word by its sign; a 64-bit one is Rd and Rd + 1.
(defmacro f2i-one (fmt src)
  `(let* ((x (fmod-f ,fmt ,src abs-b neg-b ftz))
          (nan (fnan-p ,fmt x))
          (rm (rm-of rnd)))
     (case dst-fmt
       (1 (set-reg gpr rd
                   (if (= signed 1)
                       (wrap 32 (if nan ,(if (eq fmt :f64) #x-8000 0) (fcvt-to-int ,fmt rm x -32768 32767)))
                       (if nan ,(if (eq fmt :f64) #x8000 0) (fcvt-to-int ,fmt rm x 0 65535)))))
       (3 (set-pair (if nan #x8000000000000000
                        (wrap 64 (if (= signed 1)
                                     (fcvt-to-int ,fmt rm x ,(- (ash 1 63)) ,(1- (ash 1 63)))
                                     (fcvt-to-int ,fmt rm x 0 ,(1- (ash 1 64))))))))
       (t (set-reg gpr rd
                   (if nan ,(if (eq fmt :f64) #x80000000 0)
                       (wrap 32 (if (= signed 1)
                                    (fcvt-to-int ,fmt rm x ,(- (ash 1 31)) ,(1- (ash 1 31)))
                                    (fcvt-to-int ,fmt rm x 0 ,(1- (ash 1 32)))))))))))

(defmacro f2i-body (word dword)
  `(case src-fmt
     (1 (f2i-one :f16 (bit-field ,word (* 16 half) 16)))
     (3 (f2i-one :f64 ,dword))
     (t (f2i-one :f32 ,word))))

(defsm53 f2i-r (:doc "F2I_R") (f2i-body (word-r) (dword-r)))
(defsm53 f2i-c (:doc "F2I_C") (f2i-body (word-c) (dword-c)))
(defsm53 f2i-i (:doc "F2I_I") (f2i-body (word-i) (dword-i)))

;;; ---- I2F (emit_float.c shader_i2f) ---------------------------------------------
;; an integer of 8, 16, 32 or 64 bits (10-11: 0 to 3; a byte or half of the
;; word picked by sel, 41-42), signed with signed (13): abs-b takes its
;; absolute value at its width and neg-b negates it there (the most negative
;; value stays), then it is rounded by rnd (RN, RM, RP, RZ) to an F16, F32 or
;; F64 (8-9). The mode rounds the negated value, as the translator's does.
(defmacro i2f-one (width src)
  `(let* ((raw ,src)
          ;; signed: abs and neg at the width, then the conversion in rnd
          (s (sext ,width raw))
          (sa (if (and (= abs-b 1) (< s 0)) (sext ,width (wrap ,width (- s))) s))
          (si (if (= neg-b 1) (sext ,width (wrap ,width (- sa))) sa))
          ;; unsigned: the magnitude converted with the mode mirrored where
          ;; neg-b negates it (RM and RP; RN and RZ are symmetric), then negated
          (flip (and (= neg-b 1) (/= raw 0)))
          (urm (rm-of (if flip (case rnd (1 2) (2 1) (t rnd)) rnd)))
          (rm (rm-of rnd)))
     (case dst-fmt
       (1 (set-reg gpr rd (canon :f16 (if (= signed 1) (int-to-f :f16 rm si)
                                          (unsigned-flip :f16 flip (u-to-f :f16 urm raw ,width))))))
       (3 (set-pair (if (= signed 1) (int-to-f :f64 rm si) (unsigned-flip :f64 flip (u-to-f :f64 urm raw ,width)))))
       (t (set-reg gpr rd (if (= signed 1) (int-to-f :f32 rm si)
                              (unsigned-flip :f32 flip (u-to-f :f32 urm raw ,width))))))))

(defmacro unsigned-flip (fmt flip x) `(if ,flip (fneg ,fmt ,x) ,x))

;; an unsigned integer of WIDTH bits in FMT. A 64-bit one of 2^63 or more is
;; halved with its low bit kept as a sticky bit (round to odd), converted, and
;; doubled exactly: the same result in every mode, since the halved value has
;; 63 significant bits, two more than any format's precision. This keeps the
;; primitive's integer within 64 bits signed, because ctil does not lower
;; int-to-f of a wider integer from a mode known only at run time (README.md)
(defmacro u-to-f (fmt rm u width)
  (if (< width 64)
      `(int-to-f ,fmt ,rm ,u)
      (let ((n (gensym "U")))
        `(let ((,n ,u))
           (if (< ,n ,(ash 1 63))
               (int-to-f ,fmt ,rm (wrap 63 ,n))
               (fmul ,fmt ,rm (int-to-f ,fmt ,rm (logior (ash ,n -1) (logand ,n 1)))
                     ,(ecase fmt (:f16 #x4000) (:f32 #x40000000) (:f64 #x4000000000000000))))))))

(defmacro i2f-body (word dword)
  `(case src-fmt
     (0 (i2f-one 8 (bit-field ,word (* 8 sel) 8)))
     (1 (i2f-one 16 (bit-field ,word (* 16 (bit-at sel 1)) 16)))
     (3 (i2f-one 64 ,dword))
     (t (i2f-one 32 ,word))))

(defsm53 i2f-r (:doc "I2F_R") (i2f-body (reg gpr rb) (dword-r)))
(defsm53 i2f-c (:doc "I2F_C") (i2f-body (b-cbuf) (dword-c)))
;; the immediate is the integer's 19 bits sign extended (shader_i2f), not a float
(defsm53 i2f-i (:doc "I2F_I") (i2f-body (b-imm) (wrap 64 (sext 32 (b-imm)))))
