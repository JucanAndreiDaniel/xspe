;;;; eefloat.lisp - the Emotion Engine's single precision, exact on bits: the arithmetic of its FPU (COP1) and of VU0.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The EE's FPU and its vector units use the IEEE 754 single format but
;;;; not its rules [EEUM] ch. 8 "FPU", [VUUM] "Floating-Point Operations":
;;;;
;;;;  - no infinities or NaNs: exponent 255 is an ordinary exponent, so the
;;;;    largest magnitude is #x7FFFFFFF (about 6.8e38), MAX below;
;;;;  - no denormals: an operand with exponent 0 is a zero (of its sign);
;;;;  - every result is rounded toward zero (truncated);
;;;;  - a result too large is +-MAX and sets the overflow flag (O); one
;;;;    below the smallest normal (2^-126) is a zero of its sign and sets
;;;;    the underflow flag (U);
;;;;  - x / 0 is +-MAX with the divide-by-zero flag (D); 0 / 0 and the
;;;;    square root of a negative number set the invalid flag (I), the root
;;;;    being taken of the magnitude.
;;;;
;;;; Written once here on integers, as src/isa/spu/soft.lisp does for the
;;;; SPU: an operand is unpacked to sign, integer mantissa (hidden bit
;;;; included, 0 for a zero or denormal) and biased exponent, combined
;;;; exactly, and packed back by EE-FPACK, which truncates. Every function
;;;; returns the result's 32 bits with the flags it raised above them
;;;; (EF-O, EF-U, EF-D, EF-I at bits 32..35); the FPU and VU0 put them in
;;;; their own registers (fpu.lisp, vu0.lisp). Intermediate integers stay
;;;; below 2^128.
;;;;
;;;; What this does not reproduce: the hardware's adder keeps fewer guard
;;;; bits than an exact sum, so that some sums of operands of different
;;;; exponents differ from the truncated exact sum by one unit in the last
;;;; place (PCSX2 [PCSX2], commit 2d5faa6, does not model it either: its
;;;; interpreter computes in the host's IEEE single with clamping); and the
;;;; FPU's multiply-add, which truncates the product before adding (done
;;;; here) but whose exact intermediate width is not documented.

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

(defun ee-fpack (sign m e)
  "the single SIGN * M * 2^E (M >= 0 an integer) truncated to 24 bits, with
   overflow to +-MAX (EF-O) and underflow to a zero of its sign (EF-U); the
   flags at bit 32"
  (declare (type (unsigned-byte 1) sign) (type (unsigned-byte 128) m) (type (signed-byte 32) e))
  (if (= m 0)
      (ash sign 31)
      (let* ((sh (- (integer-length m) 24))
             (mm (ash m (- sh)))
             (be (+ e sh 150)))
        (cond ((> be 255) (logior (ash sign 31) +ee-max+ (ash +ef-o+ 32)))
              ((< be 1) (logior (ash sign 31) (ash +ef-u+ 32)))
              (t (logior (ash sign 31) (ash be 23) (bit-field mm 0 23)))))))

(defun ee-fadd (a b)
  "A + B"
  (declare (type (unsigned-byte 32) a b))
  (let ((ma (ef-mant a)) (mb (ef-mant b)) (sa (ef-sign a)) (sb (ef-sign b))
        (ea (ef-bexp a)) (eb (ef-bexp b)))
    (cond
      ((and (= ma 0) (= mb 0)) (ash (logand sa sb) 31)) ; -0 + -0 = -0, else +0
      ((= mb 0) a)
      ((= ma 0) b)
      (t
       ;; the larger magnitude first
       (when (or (< ea eb) (and (= ea eb) (< ma mb)))
         (psetq ma mb mb ma sa sb sb sa ea eb eb ea))
       ;; 27 guard bits; the smaller operand's bits below them kept as a
       ;; sticky bit, which with an even ma*2^27 truncates exactly
       (let* ((d (- ea eb))
              (big (ash ma 27))
              (small (cond ((<= d 27) (ash mb (- 27 d)))
                           ((>= d 52) 1)
                           (t (logior (ash mb (- 27 d))
                                      (if (= (logand mb (1- (ash 1 (- d 27)))) 0) 0 1)))))
              (m (if (= sa sb) (+ big small) (- big small))))
         (if (= m 0)
             0
             (ee-fpack sa m (- ea 177))))))))

(defun ee-fneg (a)
  (declare (type (unsigned-byte 32) a))
  (logxor a #x80000000))

(defun ee-fsub (a b)
  "A - B"
  (declare (type (unsigned-byte 32) a b))
  (ee-fadd a (ee-fneg b)))

(defun ee-fmul (a b)
  "A * B"
  (declare (type (unsigned-byte 32) a b))
  (let ((ma (ef-mant a)) (mb (ef-mant b)) (s (logxor (ef-sign a) (ef-sign b))))
    (if (or (= ma 0) (= mb 0))
        (ash s 31)
        (ee-fpack s (* ma mb) (- (+ (ef-bexp a) (ef-bexp b)) 300)))))

(defun ee-fdiv (a b)
  "A / B; by zero +-MAX with EF-D, or EF-I for 0 / 0"
  (declare (type (unsigned-byte 32) a b))
  (let ((ma (ef-mant a)) (mb (ef-mant b)) (s (logxor (ef-sign a) (ef-sign b))))
    (cond ((= mb 0) (logior (ash s 31) +ee-max+ (ash (if (= ma 0) +ef-i+ +ef-d+) 32)))
          ((= ma 0) (ash s 31))
          (t (ee-fpack s (truncate (ash ma 26) mb) (- (ef-bexp a) (ef-bexp b) 26))))))

(defun ee-fsqrt (b)
  "the square root of B; of the magnitude with EF-I when B is negative; a
   zero is kept with its sign"
  (declare (type (unsigned-byte 32) b))
  (let ((mb (ef-mant b)) (e (- (ef-bexp b) 150)))
    (if (= mb 0)
        (ash (ef-sign b) 31)
        (let ((m (if (oddp e) (ash mb 1) mb)) (e2 (if (oddp e) (- e 1) e)))
          ;; sqrt(m * 2^e2) = isqrt(m * 2^26) * 2^(e2/2 - 13)
          (logior (ee-fpack 0 (isqrt (ash m 26)) (- (ash e2 -1) 13))
                  (if (= (ef-sign b) 1) (ash +ef-i+ 32) 0))))))

(defun ee-frsqrt (a b)
  "A / sqrt(B), truncated once; B zero: +-MAX (B's sign) with EF-D; B
   negative: of its magnitude with EF-I (as PCSX2's RSQRT_S)"
  (declare (type (unsigned-byte 32) a b))
  (let ((ma (ef-mant a)) (mb (ef-mant b)) (flag (if (= (ef-sign b) 1) (ash +ef-i+ 32) 0)))
    (cond ((= mb 0) (logior (ash (ef-sign b) 31) +ee-max+ (ash +ef-d+ 32)))
          ((= ma 0) (logior (ash (ef-sign a) 31) flag))
          (t
           (let* ((eb (- (ef-bexp b) 150))
                  (m (if (oddp eb) (ash mb 1) mb)) (eb2 (if (oddp eb) (- eb 1) eb)))
             ;; a / sqrt(m 2^eb2) = sqrt(ma^2 2^28 / m) * 2^(ea - eb2/2 - 14),
             ;; and isqrt(floor(x)) = floor(sqrt(x))
             (logior (ee-fpack (ef-sign a) (isqrt (truncate (ash (* ma ma) 28) m))
                               (- (ef-bexp a) 150 (ash eb2 -1) 14))
                     flag))))))

(defun ee-fcvt-sw (x)
  "the 32-bit signed integer X as a single, truncated"
  (declare (type (unsigned-byte 32) x))
  (let ((v (sext 32 x)))
    (ee-fpack (if (< v 0) 1 0) (abs v) 0)))

(defun ee-fcvt-ws (x)
  "single X as a 32-bit signed integer, truncated toward zero; beyond the
   range #x7FFFFFFF or #x80000000 by its sign"
  (declare (type (unsigned-byte 32) x))
  (let ((m (ef-mant x)) (be (ef-bexp x)))
    (cond ((= m 0) 0)
          ((> be 157) (if (= (ef-sign x) 1) #x80000000 #x7FFFFFFF))
          (t (let ((v (ash m (- be 150))))
               (wrap 32 (if (= (ef-sign x) 1) (- v) v)))))))

(defun ee-fkey (x)
  "X as an integer of the same order: denormals and both zeros 0"
  (declare (type (unsigned-byte 32) x))
  (cond ((= (ef-bexp x) 0) 0)
        ((= (ef-sign x) 1) (- (bit-field x 0 31)))
        (t (bit-field x 0 31))))

(defun ee-fmax (a b)
  "the larger of A and B as the EE compares them (sign and magnitude, on
   the bits as they are; PCSX2 fp_max)"
  (declare (type (unsigned-byte 32) a b))
  (let ((x (sext 32 a)) (y (sext 32 b)))
    (if (and (< x 0) (< y 0))
        (if (< x y) a b)
        (if (> x y) a b))))

(defun ee-fmin (a b)
  (declare (type (unsigned-byte 32) a b))
  (let ((x (sext 32 a)) (y (sext 32 b)))
    (if (and (< x 0) (< y 0))
        (if (> x y) a b)
        (if (< x y) a b))))
