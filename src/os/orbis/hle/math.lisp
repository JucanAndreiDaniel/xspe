;;;; math.lisp - the C library's <math.h> as HLE: the functions the game imports.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; libc.prx computes these with the x87 FPU (ldexpf: FILD, FLD, FSCALE; powf
;;;; in extended precision), whose register stack the x86 guest doesn't model
;;;; yet (src/isa/x86/README.md, "x87"). In hle mode they are taken over as the
;;;; rest of libc's C functions (libc.lisp, hle-patch-module).
;;;;
;;;; The exact ones are written with core's IEEE primitives (docs/float.md),
;;;; as the C standard defines them [C11] 7.12: sqrt, fabs, the roundings
;;;; (floor, ceil, trunc, round, rint: roundToIntegral in the C function's
;;;; direction; rint in the default mode, round to nearest even, as the
;;;; game never changes it), fmod (exact: x - n*y, n = x/y truncated: the
;;;; IEEE remainder moved by y when its sign isn't x's), frexp, ldexp, modf.
;;;; The transcendental ones (exp, pow, tan, asin, acos, atan, atan2) are
;;;; the host's (Common Lisp's functions, C's <math.h> under ctil): not
;;;; correctly rounded, nor necessarily the PS4 library's last bit.

(in-package :os.orbis)

;; 2^m as double bits, -1022 <= m <= 1023
(defmacro f64-pow2 (m) `(ash (+ ,m 1023) 52))

;; the host function FN on double or single bits (shade.lisp's host-float-form, here for C's functions)
(defmacro host-f64 (fn &rest args) `(f64-bits (,fn ,@(mapcar (lambda (a) `(bits-f64 ,a)) args))))
(defmacro host-f32 (fn &rest args) `(f32-bits (,fn ,@(mapcar (lambda (a) `(bits-f32 ,a)) args))))

;;; ---- exact functions ----------------------------------------------------------------------------

(defhle "libc" "sqrt" :ret :f64 :args ((x :f64)) :install :inline (fsqrt :f64 :rne x))
(defhle "libc" "sqrtf" :ret :f32 :args ((x :f32)) :install :inline (fsqrt :f32 :rne x))
(defhle "libc" "fabs" :ret :f64 :args ((x :f64)) :install :inline (fabs :f64 x))
(defhle "libc" "fabsf" :ret :f32 :args ((x :f32)) :install :inline (fabs :f32 x))
(defhle "libc" "floor" :ret :f64 :args ((x :f64)) :install :inline (fround-int :f64 :rdn x))
(defhle "libc" "floorf" :ret :f32 :args ((x :f32)) :install :inline (fround-int :f32 :rdn x))
(defhle "libc" "ceil" :ret :f64 :args ((x :f64)) :install :inline (fround-int :f64 :rup x))
(defhle "libc" "ceilf" :ret :f32 :args ((x :f32)) :install :inline (fround-int :f32 :rup x))
(defhle "libc" "trunc" :ret :f64 :args ((x :f64)) :install :inline (fround-int :f64 :rtz x))
(defhle "libc" "truncf" :ret :f32 :args ((x :f32)) :install :inline (fround-int :f32 :rtz x))
(defhle "libc" "round" :ret :f64 :args ((x :f64)) :install :inline (fround-int :f64 :rna x))
(defhle "libc" "roundf" :ret :f32 :args ((x :f32)) :install :inline (fround-int :f32 :rna x))
(defhle "libc" "rint" :ret :f64 :args ((x :f64)) :install :inline (fround-int :f64 :rne x))
(defhle "libc" "rintf" :ret :f32 :args ((x :f32)) :install :inline (fround-int :f32 :rne x))

;; fmod(x, y) [C11] 7.12.10.1: x - n*y, n the quotient truncated, exact; the IEEE remainder r (n to
;; nearest) differs from it by y when r's sign isn't x's; a zero has x's sign; NaNs as frem's
(defun libm-fmod64 (x y)
  (declare (type u64 x y))
  (let ((r (frem :f64 x y)))
    (cond ((fnan-p :f64 r) r)
          ((fzero-p :f64 r) (fcopysign :f64 r x))
          ((= (fsign :f64 r) (fsign :f64 x)) r)
          ((= (fsign :f64 x) 0) (fadd :f64 :rne r (fabs :f64 y)))
          (t (fsub :f64 :rne r (fabs :f64 y))))))
(defun libm-fmod32 (x y)
  (declare (type u32 x y))
  (let ((r (frem :f32 x y)))
    (cond ((fnan-p :f32 r) r)
          ((fzero-p :f32 r) (fcopysign :f32 r x))
          ((= (fsign :f32 r) (fsign :f32 x)) r)
          ((= (fsign :f32 x) 0) (fadd :f32 :rne r (fabs :f32 y)))
          (t (fsub :f32 :rne r (fabs :f32 y))))))
(defhle "libc" "fmod" :ret :f64 :args ((x :f64) (y :f64)) (libm-fmod64 x y))
(defhle "libc" "fmodf" :ret :f32 :args ((x :f32) (y :f32)) (libm-fmod32 x y))

;; ldexp(x, n) [C11] 7.12.6.6: x * 2^n, by products with powers of two (exact but the last, unless a
;; product before it is already subnormal: then rounded twice, a case of results below 2^-1022)
(defun libm-ldexp64 (x n)
  (declare (type u64 x) (type (signed-byte 32) n))
  (let ((v x) (k (max -2200 (min 2200 n))))
    (declare (type u64 v) (type (signed-byte 32) k))
    (loop while (> k 0)
          do (let ((m (min k 1023)))
               (setq v (fmul :f64 :rne v (f64-pow2 m)) k (- k m))))
    (loop while (< k 0)
          do (let ((m (max k -1022)))
               (setq v (fmul :f64 :rne v (f64-pow2 m)) k (- k m))))
    v))
(defhle "libc" "ldexp" :ret :f64 :args ((x :f64) (n :i32)) (libm-ldexp64 x (sext 32 (wrap 32 n))))
;; ldexpf: the single x is exact as a double, and so is x * 2^n for |n| <= 400 (no double is subnormal
;; there): one rounding, to single
(defhle "libc" "ldexpf" :ret :f32 :args ((x :f32) (n :i32))
  (fcvt :f32 :f64 :rne (libm-ldexp64 (fcvt :f64 :f32 :rne x) (max -400 (min 400 (sext 32 (wrap 32 n)))))))

;; frexp(x, *e) [C11] 7.12.6.4: x = f * 2^e, 0.5 <= |f| < 1; a zero, an infinity or a NaN is its own f,
;; e 0. A subnormal is made normal first (times 2^54, exact)
(defhle "libc" "frexp" :ret :f64 :args ((x :f64) (ep :addr))
  (if (or (fzero-p :f64 x) (finf-p :f64 x) (fnan-p :f64 x))
      (progn (mem-write 32 ep 0 :le) x)
      (let* ((sub (fsubnormal-p :f64 x)) (v (if sub (fmul :f64 :rne x (f64-pow2 54)) x))
             (be (ldb (byte 11 52) v)))
        (mem-write 32 ep (wrap 32 (- be (if sub 1076 1022))) :le)
        (dpb 1022 (byte 11 52) v))))

;; modf(x, *ip) [C11] 7.12.6.12: the integral part (truncated) to *ip, the fraction (x's sign) returned
(defhle "libc" "modf" :ret :f64 :args ((x :f64) (ip :addr))
  (let ((i (fround-int :f64 :rtz x)))
    (mem-write 64 ip i :le)
    (cond ((fnan-p :f64 x) x)
          ((finf-p :f64 x) (fcopysign :f64 0 x))
          (t (fcopysign :f64 (fsub :f64 :rne x i) x)))))
(defhle "libc" "modff" :ret :f32 :args ((x :f32) (ip :addr))
  (let ((i (fround-int :f32 :rtz x)))
    (mem-write 32 ip i :le)
    (cond ((fnan-p :f32 x) x)
          ((finf-p :f32 x) (fcopysign :f32 0 x))
          (t (fcopysign :f32 (fsub :f32 :rne x i) x)))))

;;; ---- the host's transcendental functions ----------------------------------------------------------
;;; asin and acos of |x| > 1 are NaNs ([C11] 7.12.4.2: a domain error), as C's; Common Lisp's would be
;;; complex

(defhle "libc" "exp" :ret :f64 :args ((x :f64)) (host-f64 exp x))
(defhle "libc" "expf" :ret :f32 :args ((x :f32)) (host-f32 exp x))
(defhle "libc" "exp2f" :ret :f32 :args ((x :f32)) (f32-bits (expt 2.0 (bits-f32 x))))
(defhle "libc" "pow" :ret :f64 :args ((x :f64) (y :f64)) (host-f64 expt x y))
(defhle "libc" "powf" :ret :f32 :args ((x :f32) (y :f32)) (host-f32 expt x y))
(defhle "libc" "tan" :ret :f64 :args ((x :f64)) (host-f64 tan x))
(defhle "libc" "tanf" :ret :f32 :args ((x :f32)) (host-f32 tan x))
(defhle "libc" "atan" :ret :f64 :args ((x :f64)) (host-f64 atan x))
(defhle "libc" "atanf" :ret :f32 :args ((x :f32)) (host-f32 atan x))
(defhle "libc" "atan2" :ret :f64 :args ((y :f64) (x :f64)) (host-f64 atan y x))
(defhle "libc" "atan2f" :ret :f32 :args ((y :f32) (x :f32)) (host-f32 atan y x))
(defhle "libc" "asin" :ret :f64 :args ((x :f64))
  (if (= (flt :f64 (f64-pow2 0) (fabs :f64 x)) 1) (fdefault-nan :f64) (host-f64 asin x)))
(defhle "libc" "asinf" :ret :f32 :args ((x :f32))
  (if (= (flt :f32 #x3F800000 (fabs :f32 x)) 1) (fdefault-nan :f32) (host-f32 asin x)))
(defhle "libc" "acos" :ret :f64 :args ((x :f64))
  (if (= (flt :f64 (f64-pow2 0) (fabs :f64 x)) 1) (fdefault-nan :f64) (host-f64 acos x)))
(defhle "libc" "acosf" :ret :f32 :args ((x :f32))
  (if (= (flt :f32 #x3F800000 (fabs :f32 x)) 1) (fdefault-nan :f32) (host-f32 acos x)))

;;; ---- classification, significand ----------------------------------------------------------------
;;; Facts: [ANYPS5] core/libs/prx/libc/include/SonyCrt.hpp (SonyFpclassifyd: the C library's FP_ values,
;;; NaN 2, infinite 1, zero 0, subnormal -2, normal -1), src/Math.cpp (significand: x for a zero, an
;;; infinity or a NaN, else scalbn(x, -ilogb(x)), exact: the sign and the fraction with a biased exponent
;;; of 0; _Fltrounds: FLT_ROUNDS from the x87 control word's rounding field)

(defhle "libc" "__fpclassifyd" :ret :i32 :args ((x :f64))
  (let ((m (logand x #x7FFFFFFFFFFFFFFF)))
    (cond ((> m #x7FF0000000000000) 2)
          ((= m #x7FF0000000000000) 1)
          ((= m 0) 0)
          ((< m #x0010000000000000) #xFFFFFFFE)
          (t #xFFFFFFFF))))
;; a subnormal made normal first (times 2^54, exact)
(defhle "libc" "significand" :ret :f64 :args ((x :f64))
  (if (or (fzero-p :f64 x) (finf-p :f64 x) (fnan-p :f64 x))
      x
      (dpb 1023 (byte 11 52) (if (fsubnormal-p :f64 x) (fmul :f64 :rne x (f64-pow2 54)) x))))
(defhle "libc" "significandf" :ret :f32 :args ((x :f32))
  (if (or (fzero-p :f32 x) (finf-p :f32 x) (fnan-p :f32 x))
      x
      (dpb 127 (byte 8 23) (if (fsubnormal-p :f32 x) (fmul :f32 :rne x (ash (+ 25 127) 23)) x))))
;; the guest's x87 rounding control is not modelled: round to nearest, FLT_ROUNDS 1, the mode a game
;; starts with
(defhle "libc" "_Fltrounds" :ret :i32 :args () 1)
