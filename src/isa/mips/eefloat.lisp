;;;; eefloat.lisp - the Emotion Engine's single precision as rules around the IEEE primitives: the arithmetic of its FPU (COP1) and of the VUs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The EE's FPU and its vector units use the IEEE 754 single format but
;;;; not its rules [EEUM] ch. 8 "FPU", [VUUM] "Floating-Point Operations":
;;;;
;;;;  - no infinities or NaNs: exponent 255 is an ordinary exponent, so the
;;;;    largest magnitude is #x7FFFFFFF (about 6.8e38), MAX below;
;;;;  - no denormals: an operand with exponent 0 is a zero (of its sign);
;;;;  - every result is rounded toward zero (truncated), but the FPU's
;;;;    quotient and square root, which a console rounds to nearest
;;;;    (EE-PACK-NEAR; fpu.lisp says where);
;;;;  - a result too large is +-MAX and sets the overflow flag (O); one
;;;;    below the smallest normal (2^-126) is a zero of its sign and sets
;;;;    the underflow flag (U);
;;;;  - x / 0 is +-MAX with the divide-by-zero flag (D); 0 / 0 and the
;;;;    square root of a negative number set the invalid flag (I), the root
;;;;    being taken of the magnitude.
;;;;
;;;; Written with the kit's IEEE primitives (src/core/float.lisp,
;;;; docs/float.md) and two format rules around them:
;;;;
;;;;  - EE-F64: every EE value (exponent 255 included, a zero for exponent 0)
;;;;    is exactly an IEEE double, so an operation is the IEEE double
;;;;    operation on the operands' doubles, rounded toward zero (:rtz); the
;;;;    adder's sums and the products are exact as doubles, so those are
;;;;    plain (:rne) double operations ("The adder" below);
;;;;  - EE-PACK: the double result back in the EE's format, truncated to 24
;;;;    significant bits, +-MAX with O above the EE's range, a zero of its
;;;;    sign with U below 2^-126. Below exponent 255 it is (fcvt :f32 :f64
;;;;    :rtz r); IEEE single has no exponent 255, so it is a rule on bits.
;;;;
;;;; Why one double operation toward zero and then the truncation give the
;;;; EE's result, the exact value truncated to 24 bits, as the integer
;;;; implementation this replaces computed it (tests/isa/mips/eeref.lisp
;;;; keeps it as the reference of mips_eefloat):
;;;;  - truncations nest: a value truncated to 53 bits and then to 24 is the
;;;;    value truncated to 24, the 24-bit values being among the 53-bit ones;
;;;;  - products of two 24-bit significands are exact in 53 bits, and every
;;;;    EE operand and result lies far inside the double's exponent range
;;;;    (2^-381 .. 2^258 at most), so no double rounding underflows or
;;;;    overflows;
;;;;  - A / sqrt(B), "truncated once" (RSQRT), is sqrt(A*A / B): A*A is
;;;;    exact, and for a 24-bit g, g*g <= A*A/B holds exactly when g*g is at
;;;;    most A*A/B truncated to 53 bits (g*g has 48 significant bits), so the
;;;;    largest such g, the result, is the same for both.
;;;;
;;;; Every function returns the result's 32 bits with the flags it raised
;;;; above them (EF-O, EF-U, EF-D, EF-I at bits 32..35); the FPU and the VUs
;;;; put them in their own registers (fpu.lisp, vu0.lisp, src/isa/vu).
;;;;
;;;; The adder: the hardware's adder keeps fewer guard bits than an exact
;;;; sum, so that some sums of operands of different exponents differ from
;;;; the truncated exact sum by one unit in the last place. Its rule is a
;;;; rule on the operands' significands before EE-FADD (EE-ALIGN: one guard
;;;; bit; EE-SUM, EE-DIFF), for the FPU's sums and the VUs' ("The adder"
;;;; below says what rests on which source).
;;;;
;;;; What the FPU has alone (fpu.lisp): its quotient and square root
;;;; rounded to nearest (the VUs' truncate), and its multiply-add keeping
;;;; a product that overflowed (FPU-MADD; the VUs' adds ACC to the clamped
;;;; product). No source at hand says either of the VUs.

(in-package :isa.mips)

(defconstant +ee-max+ #x7FFFFFFF "the largest magnitude")
(defconstant +ef-o+ 1)
(defconstant +ef-u+ 2)
(defconstant +ef-d+ 4)
(defconstant +ef-i+ 8)

;; the parts of single X: sign bit, biased exponent, mantissa with the
;; hidden bit (0 for exponent 0: zero and denormals)
(defmacro ef-sign (x) `(bit-at ,x 31))
(defmacro ef-bexp (x) `(bit-field ,x 23 8))
(defmacro ef-mant (x) `(if (= (bit-field ,x 23 8) 0) 0 (logior (bit-field ,x 0 23) #x800000)))

;; is X a zero for the EE (exponent 0: a zero or a denormal)?
(defmacro ef-zero-p (x) `(= (bit-field ,x 23 8) 0))

;;; The helpers of the FMAC's operations are defined as macros, EE-F64-FORM, EE-PACK-FORM,
;;; EE-ALIGN-FORM, EE-PACK-SUM-FORM, EE-SUM-FORM, EE-DIFF-FORM and EE-FMUL-FORM (each binds its operands
;;; once), and EE-F64, EE-PACK ... are functions of them (DEFUN-EE): the interpreter calls the function, and
;;; isel reads the form in the call's place, so that the FPU's and VU0's macro mode's instructions hide
;;; nothing from it. The VUs' micro FMAC instructions use the forms themselves.

(defmacro defun-ee (name &rest params)
  "the function NAME of PARAMS (each a variable of 32 bits, or (variable bits)): the macro NAME-FORM's value on them,
   which a tool reads where NAME is called (core's DEFUN-IN-PLACE does the same for a function with no macro yet)"
  (let ((form (intern (concatenate 'string (symbol-name name) "-FORM") :isa.mips))
        (params (mapcar (lambda (p) (if (consp p) p (list p 32))) params)))
    `(progn
       (defun ,name ,(mapcar #'first params)
         (declare ,@(loop for (v bits) in params collect `(type (unsigned-byte ,bits) ,v)))
         (,form ,@(mapcar #'first params)))
       (setf (get ',name :in-place) ',form)
       ',name)))

(defmacro ee-f64-nonzero-form (x0)
  "EE-F64-FORM of an EE single X that is not a zero (exponent 1 to 255): a
   double never a zero, never infinite, which a quotient or a root of it
   shows (src/core/float.lisp, FNAN-BLIND-READS)"
  (let ((x (gensym "X")))
    `(let ((,x ,x0))
       (logior (ash (ef-sign ,x) 63) (ash (+ (ef-bexp ,x) 896) 52) (ash (bit-field ,x 0 23) 29)))))

(defmacro ee-f64-form (x0)
  "the IEEE double of the EE single X, exactly: exponent 255 is a normal
   exponent, exponent 0 a zero of X's sign"
  (let ((x (gensym "X")))
    `(let ((,x ,x0))
       (if (ef-zero-p ,x)
           (ash (ef-sign ,x) 63)
           (ee-f64-nonzero-form ,x)))))

;; E is the double's biased exponent, the single's E - 896: the tests compare E itself, so that no
;; value is negative. The flags are terms of their own, beside the single (EF-O bit 32, EF-U bit 33):
;; each a test of the double (EE-O-FORM, EE-U-FORM), which isel reads as one.
(defmacro ee-o-form (r)
  "EE-PACK's EF-O for the double R: past the single's range"
  `(> (bit-field ,r 52 11) 1151))
(defmacro ee-u-form (r)
  "EE-PACK's EF-U for the double R (a variable): below 2^-126 and not a zero"
  `(and (< (bit-field ,r 52 11) 897) (not (fzero-p :f64 ,r))))

(defmacro ee-pack-value-form (r0 sum)
  "the single of EE-PACK of the double R0, its flags left out; with SUM, EE-PACK-SUM's (below 2^-126
   the fraction kept)"
  (let ((r (gensym "R")) (s (gensym "S")) (e (gensym "E")))
    `(let* ((,r ,r0) (,s (ash (bit-at ,r 63) 31)) (,e (bit-field ,r 52 11)))
       (cond ((> ,e 1151) (logior ,s +ee-max+))
             ((< ,e 897) ,(if sum `(logior ,s (bit-field ,r 29 23)) s))
             (t (logior ,s (ash (- ,e 896) 23) (bit-field ,r 29 23)))))))

(defmacro ee-pack-with-form (r0 sum)
  "EE-PACK of the double R0, the flags at bit 32; with SUM, EE-PACK-SUM's"
  (let ((r (gensym "R")))
    `(let ((,r ,r0))
       (logior (ee-pack-value-form ,r ,sum) (ash (b2i (ee-o-form ,r)) 32) (ash (b2i (ee-u-form ,r)) 33)))))

(defmacro ee-pack-form (r)
  "the double R (finite, not below 2^-1022 unless zero) as an EE single
   truncated to 24 bits, overflow +-MAX with EF-O, below 2^-126 a zero of
   its sign with EF-U; the flags at bit 32"
  `(ee-pack-with-form ,r nil))

(defun-ee ee-f64 x)
(defun-ee ee-pack (r 64))

(defun-in-place ee-pack-near (r)
  "the double R (not a zero) as an EE single rounded to nearest: half a
   unit of the single's last place (bit 28 of the double) added to the
   magnitude, then truncated by EE-PACK. For a quotient or a square root
   of EE singles truncated to 53 bits: its bit 28 is the exact one, and
   no such value lies halfway between two singles (a 25-bit odd
   significand times a divisor, or squared, has more than 24 bits)"
  (declare (type (unsigned-byte 64) r))
  (ee-pack (wrap 64 (+ r (ash 1 28)))))

(defun ee-fadd (a b)
  "A + B"
  (declare (type (unsigned-byte 32) a b))
  (ee-pack (fadd :f64 :rtz (ee-f64 a) (ee-f64 b))))

(defmacro ee-fneg-form (a)
  "negate EE single A (flips sign bit)"
  `(fneg :f32 ,a))

(defun-ee ee-fneg a)

(defun ee-fsub (a b)
  "A - B"
  (declare (type (unsigned-byte 32) a b))
  (ee-pack (fsub :f64 :rtz (ee-f64 a) (ee-f64 b))))

;;; ---- the adder ----------------------------------------------------------------------
;;; The EE's adders do not sum exactly and then truncate. An adder aligns
;;; the operand of the smaller exponent to the other one and keeps one
;;; guard bit below the larger operand's last place: the bits of the
;;; smaller operand below the guard bit are dropped before the sum. An
;;; operand whose exponent is 25 or more below the other's leaves a zero
;;; of its sign. A sum of operands of the same sign is the exact sum
;;; truncated either way; a difference can be one unit of the last place
;;; larger.
;;;
;;; The FPU's: on a console [PS2AUTOTESTS] (ee_fpu/arithmetic) -MAX + 1 =
;;; -MAX, MAX - 1 = MAX, #x7F800001 - 1 = #x7F800001, where the exact sums
;;; truncated end in ...E and ...0. Those lines have exponents 128 apart;
;;; that the adder keeps one guard bit, no more, is PCSX2's [PCSX2]
;;; (pcsx2/x86/iFPUd.cpp, FPU_ADD_SUB, "the PS2 uses a single guard bit?").
;;;
;;; The VUs' (VU0 in macro and micro mode, VU1), from PCSX2 alone, no
;;; console's line for a VU being at hand *(unverified on a console)*:
;;;  - pcsx2/VUops.cpp, vuADD_TriAceHack: an operand 25 or more exponents
;;;    below the other is a zero of its sign, for the results it names as
;;;    the ones games expect of ADDi "bit-perfect" (#xB3E2A619 +
;;;    #x42546666 = #x42546666, where the exact sum truncated ends in 5).
;;;    PCSX2 applies it to ADDi only, and only with a game fix on;
;;;  - pcsx2/x86/microVU_Misc.inl, ADD_SS_Single_Guard_Bit ("a floating
;;;    point ADD with only 1 guard bit", marked "Not Used!"): the same
;;;    masks as FPU_ADD_SUB's.
;;; That SUB, the ACC forms and the sum of MADD, MSUB and OPMSUB go
;;; through the same adder as ADDi is not said by PCSX2, which leaves them
;;; IEEE sums: one adder for a VU's FMAC is an inference here
;;; *(unverified)*.

(defmacro ee-align-form (x0 y0)
  "the single X as the adder takes it beside Y: its bits below the guard
   bit of Y's exponent dropped"
  (let ((x (gensym "X")) (bx (gensym "BX")) (by (gensym "BY")))
    ;; D = BY - BX, the exponents' difference, compared as BY against BX + n (no negative value)
    `(let* ((,x ,x0) (,bx (ef-bexp ,x)) (,by (ef-bexp ,y0)))
       (cond ((< ,by (+ ,bx 2)) ,x)
             ((> ,by (+ ,bx 24)) (logand ,x #x80000000))
             ;; the low D - 1 bits of the fraction cleared (D - 1 is 1 to 23 here: the exponent and sign
             ;; stay); the count's 5 bits are its width, for isel
             (t (logand ,x (wrap 32 (ash #xFFFFFFFF (ldb (byte 5 0) (- ,by (+ ,bx 1)))))))))))

;;; A sum below 2^-126 that is not a zero is not a zero either: the adder
;;; keeps its normalized significand's fraction with exponent 0, and U, as a
;;; 90000-series console gives it on the FPU and on VU0's vadd.x and vsub.x
;;; (the review of [PCSX2SF]: #x0080008B - #x008000EA = #x803E0000,
;;; #x80C1AA65 + #x01200000 = #x007CAB36). A product below the range is a
;;; zero there (EE-PACK), as the same console gave.

(defmacro ee-pack-sum-form (r)
  "the double R, a sum by the adder, as EE-PACK makes it, but below 2^-126 and not a zero: its fraction, truncated,
   with exponent 0, and EF-U (a zero's fraction is 0: its sign alone, as EE-PACK)"
  `(ee-pack-with-form ,r t))

(defun-ee ee-align x y)
(defun-ee ee-pack-sum (r 64))

;;; The adder's operands, aligned, sum exactly as doubles: the one of the larger exponent E is a multiple of its
;;; last place 2^(E-23), the other (EE-ALIGN) a multiple of the guard bit's 2^(E-24) (or a zero), and both are
;;; under 2^(E+1) in magnitude, so the sum is a multiple of 2^(E-24) under 2^(E+2): 26 significant bits, inside
;;; the double's 53. A product of two singles has 48. So these operations round nothing, and the mode given the
;;; double operation (:rne, the host's own) is not what truncates: EE-PACK is.

;; the exact doubles of the adder's sum and difference and of the product (the -D-FORMs), and the EE's
;; results of them
(defmacro ee-sum-d-form (a0 b0)
  (let ((a (gensym "A")) (b (gensym "B")))
    `(let ((,a ,a0) (,b ,b0))
       (fadd :f64 :rne (ee-f64-form (ee-align-form ,a ,b)) (ee-f64-form (ee-align-form ,b ,a))))))
(defmacro ee-diff-d-form (a0 b0)
  (let ((a (gensym "A")) (b (gensym "B")))
    `(let ((,a ,a0) (,b ,b0))
       (fsub :f64 :rne (ee-f64-form (ee-align-form ,a ,b)) (ee-f64-form (ee-align-form ,b ,a))))))
(defmacro ee-fmul-d-form (a b)
  `(fmul :f64 :rne (ee-f64-form ,a) (ee-f64-form ,b)))

(defmacro ee-sum-form (a b)
  "A + B by the adder"
  `(ee-pack-sum-form (ee-sum-d-form ,a ,b)))
(defmacro ee-diff-form (a b)
  "A - B by the adder"
  `(ee-pack-sum-form (ee-diff-d-form ,a ,b)))
(defmacro ee-fmul-form (a b)
  "A * B (exact as a double: truncated once, by EE-PACK)"
  `(ee-pack-form (ee-fmul-d-form ,a ,b)))

(defun-ee ee-sum a b)
(defun-ee ee-diff a b)
(defun-ee ee-fmul a b)

;;; The quotient and the roots as forms too (EE-FDIV-FORM, EE-FSQRT-FORM, EE-FRSQRT-FORM), for the VUs'
;;; micro DIV, SQRT and RSQRT; where an operand is not a zero they read its double as EE-F64-NONZERO-FORM.

(defmacro ee-fdiv-form (a0 b0)
  "A / B; by zero +-MAX with EF-D, or EF-I for 0 / 0"
  (let ((a (gensym "A")) (b (gensym "B")))
    `(let ((,a ,a0) (,b ,b0))
       (if (ef-zero-p ,b)
           (logior (ash (logxor (ef-sign ,a) (ef-sign ,b)) 31) +ee-max+ (ash (if (ef-zero-p ,a) +ef-i+ +ef-d+) 32))
           (ee-pack-form (fdiv :f64 :rtz (ee-f64-form ,a) (ee-f64-nonzero-form ,b)))))))

(defmacro ee-fsqrt-form (b0 pos)
  "the square root of B; of the magnitude with EF-I when B is negative; a
   zero is kept with its sign, or with POS is +0"
  (let ((b (gensym "B")))
    `(let ((,b ,b0))
       (if (ef-zero-p ,b)
           ,(if pos 0 `(ash (ef-sign ,b) 31))
           (logior (ee-pack-form (fsqrt :f64 :rtz (fabs :f64 (ee-f64-nonzero-form ,b))))
                   (ash (* (ef-sign ,b) +ef-i+) 32))))))

(defmacro ee-frsqrt-form (a0 b0)
  "A / sqrt(B), truncated once (as sqrt(A * A / B), see above); B zero:
   +-MAX (B's sign) with EF-D; B negative: of its magnitude with EF-I (as
   PCSX2's RSQRT_S)"
  (let ((a (gensym "A")) (b (gensym "B")) (flag (gensym "FLAG")) (x (gensym "X")))
    `(let* ((,a ,a0) (,b ,b0) (,flag (ash (* (ef-sign ,b) +ef-i+) 32)))
       (cond ((ef-zero-p ,b) (logior (ash (ef-sign ,b) 31) +ee-max+ (ash +ef-d+ 32)))
             ((ef-zero-p ,a) (logior (ash (ef-sign ,a) 31) ,flag))
             (t (let ((,x (ee-f64-nonzero-form ,a)))
                  (logior (ee-pack-form (fcopysign :f64 (fsqrt :f64 :rtz (fdiv :f64 :rtz (fmul :f64 :rtz ,x ,x)
                                                                                   (fabs :f64 (ee-f64-nonzero-form ,b))))
                                                   ,x))
                          ,flag)))))))

;;; The single alone, its flags left out, of an operation truncated once (the -VALUE-FORMs), for operations
;;; on singles: the VU1's EFU (src/isa/vu/micro.lisp). A quotient by zero is +-MAX, a root is of the magnitude
;;; and +0 for a zero, as EE-FDIV-FORM and EE-FSQRT-FORM give them.
(defmacro ee-fdiv-value-form (a0 b0)
  (let ((a (gensym "A")) (b (gensym "B")))
    `(let ((,a ,a0) (,b ,b0))
       (if (ef-zero-p ,b)
           (logior (ash (logxor (ef-sign ,a) (ef-sign ,b)) 31) +ee-max+)
           (ee-pack-value-form (fdiv :f64 :rtz (ee-f64-form ,a) (ee-f64-nonzero-form ,b)) nil)))))
(defmacro ee-fsqrt-value-form (b0)
  (let ((b (gensym "B")))
    `(let ((,b ,b0))
       (if (ef-zero-p ,b) 0 (ee-pack-value-form (fsqrt :f64 :rtz (fabs :f64 (ee-f64-nonzero-form ,b))) nil)))))

(defun-ee ee-fdiv a b)

(defun ee-fsqrt (b)
  "the square root of B; of the magnitude with EF-I when B is negative; a
   zero is kept with its sign"
  (declare (type (unsigned-byte 32) b))
  (ee-fsqrt-form b nil))

(defun-in-place ee-fsqrt-pos (b)
  "the VUs' square root: EE-FSQRT, but +0 for a zero of either sign.
   PCSX2 [PCSX2] takes the root of the magnitude (pcsx2/VUops.cpp _vuSQRT;
   pcsx2/x86/microVU_Lower.inl mVU_SQRT), so -0 gives +0 with no flag, as
   a console's FPU gives (fpu.lisp) *(unverified on a console for a VU)*"
  (declare (type (unsigned-byte 32) b))
  (ee-fsqrt-form b t))

(defun-ee ee-frsqrt a b)

(defun-in-place ee-fcvt-sw (x)
  "the 32-bit signed integer X as a single, truncated (always an IEEE
   normal single: no flags)"
  (declare (type (unsigned-byte 32) x))
  (int-to-f :f32 :rtz (sext 32 x)))

(defun-in-place ee-fcvt-ws (x)
  "single X as a 32-bit signed integer, truncated toward zero; beyond the
   range #x7FFFFFFF or #x80000000 by its sign"
  (declare (type (unsigned-byte 32) x))
  (wrap 32 (fcvt-to-int :f64 :rtz (ee-f64 x) -2147483648 2147483647)))

;; the EE's comparisons: as numbers, denormals and both zeros equal, 1 or 0
(defmacro ee-feq-form (a b) `(feq :f64 (ee-f64-form ,a) (ee-f64-form ,b)))
(defmacro ee-flt-form (a b) `(flt :f64 (ee-f64-form ,a) (ee-f64-form ,b)))
(defmacro ee-fle-form (a b) `(fle :f64 (ee-f64-form ,a) (ee-f64-form ,b)))
(defmacro ee-feq (a b) `(feq :f64 (ee-f64 ,a) (ee-f64 ,b)))
(defmacro ee-flt (a b) `(flt :f64 (ee-f64 ,a) (ee-f64 ,b)))
(defmacro ee-fle (a b) `(fle :f64 (ee-f64 ,a) (ee-f64 ,b)))

;; MAX.S, MIN.S and the VUs' MAX/MINI are not numeric comparisons: they
;; compare the bits as sign and magnitude (a denormal is above zero), as
;; PCSX2's fp_max/fp_min do. An integer rule of the EE's, no primitive.
;; Flipping bits 30..0 of negative values maps 32-bit sign-and-magnitude
;; bijectively and order-preservingly to signed 32-bit two's complement,
;; and is its own inverse.
(defmacro ee-sm-key-form (a0)
  "order-preserving involution from 32-bit sign-and-magnitude to signed 32-bit order"
  (let ((a (gensym "A")))
    `(let ((,a ,a0))
       (logxor ,a (logand (wrap 32 (ash (sext 32 ,a) -31)) #x7FFFFFFF)))))

(defmacro ee-fmax-form (a0 b0)
  "the larger of A0 and B0 as the EE compares them (sign and magnitude, on
   the bits as they are; PCSX2 fp_max)"
  (let ((a (gensym "A")) (b (gensym "B")))
    `(let ((,a (ee-sm-key-form ,a0)) (,b (ee-sm-key-form ,b0)))
       (ee-sm-key-form (if (> (sext 32 ,a) (sext 32 ,b)) ,a ,b)))))

(defmacro ee-fmin-form (a0 b0)
  "the smaller of A0 and B0 as the EE compares them (sign and magnitude, on
   the bits as they are; PCSX2 fp_min)"
  (let ((a (gensym "A")) (b (gensym "B")))
    `(let ((,a (ee-sm-key-form ,a0)) (,b (ee-sm-key-form ,b0)))
       (ee-sm-key-form (if (< (sext 32 ,a) (sext 32 ,b)) ,a ,b)))))

(defun-ee ee-fmax a b)
(defun-ee ee-fmin a b)

;; FTOIn: "ft <- int(fs * 2^n)", truncated, saturated to the signed 32-bit
;; range; ITOFn: "ft <- float(fs) / 2^n", fs a signed 32-bit integer,
;; truncated [VUUM], 0 <= n <= 15. FTOIn scales in single precision (core's
;; FCVT-X32-FORM); ITOFn's scaling is exact in binary64 (an exponent shift of
;; -n, never out of the normal range).
(defmacro ee-ftoi-form (x0 n0)
  "single X0 * 2^N0 as a 32-bit signed integer, truncated toward zero, saturated"
  (let ((x (gensym "X")) (n (gensym "N")))
    `(let ((,x ,x0) (,n ,n0)) ,(fcvt-x32-form x n -2147483648 2147483647))))

(defmacro ee-itof-form (x0 n0)
  "signed 32-bit integer X0 / 2^N0 as an EE single, truncated"
  (let ((x (gensym "X")) (n (gensym "N")) (d (gensym "D")))
    `(let* ((,x ,x0) (,n ,n0) (,d (int-to-f :f64 :rne (sext 32 ,x))))
       (if (= ,x 0)
           0
           (logior (ash (bit-at ,d 63) 31)
                   (ash (- (bit-field ,d 52 11) (+ 896 ,n)) 23)
                   (bit-field ,d 29 23))))))

(defun-ee ee-ftoi x (n 4))
(defun-ee ee-itof x (n 4))
