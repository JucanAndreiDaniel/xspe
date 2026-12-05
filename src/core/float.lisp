;;;; float.lisp - IEEE 754 floating point: bit views and the IEEE primitives.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Every float semantics of the kit (x86 SSE/AVX, the PowerPC FPU and VMX,
;;;; the SPU, SPIR-V, the RSX programs, the R5900 FPU and the VUs) is written
;;;; with the primitives of this file, on bit patterns (docs/float.md). Each
;;;; primitive is an IEEE 754-2019 operation [IEEE754], exactly; what an ISA
;;;; does differently (its NaNs, flush to zero, clamping, its own min/max) is
;;;; an explicit rule around the primitive in the ISA's own file.
;;;;
;;;; A primitive is a macro: its format (a constant keyword) and its rounding
;;;; mode (a constant keyword, or an expression of the state giving 0..4) are
;;;; resolved when it expands, to the exact reference implementation below
;;;; (the IEEE-* functions: integers only, every rounding mode, the exception
;;;; flags with either tininess rule, subnormals). ctil recognizes the
;;;; primitives by name before they expand, and lowers the round-to-nearest
;;;; f32/f64 arithmetic, conversions and comparisons to the host's C floats
;;;; (docs/ctil.md, "Floats"); everything else lowers from the reference.

(in-package :core)

;; IEEE 754 without traps, as ctil and the C it emits compute: overflow gives
;; an infinity, invalid operations a NaN (ECL traps by default)
#+ecl (eval-when (:compile-toplevel :load-toplevel :execute) (ext:trap-fpe t nil))

(defun f32-bits (x)
  "the IEEE single bits of X, as (unsigned-byte 32)"
  #+ctil (%float-bits (float x 1.0))
  #-ctil (si:single-float-bits (float x 1.0)))

(defun bits-f32 (u)
  "the single float whose IEEE bits are U"
  #+ctil (%bits-float (ldb (byte 32 0) u) nil)
  #-ctil (si:bits-single-float (ldb (byte 32 0) u)))

(defun f64-bits (x)
  "the IEEE double bits of X, as (unsigned-byte 64)"
  #+ctil (%float-bits (float x 1d0))
  #-ctil (si:double-float-bits (float x 1d0)))

(defun bits-f64 (u)
  "the double float whose IEEE bits are U"
  #+ctil (%bits-float (ldb (byte 64 0) u) t)
  #-ctil (si:bits-double-float (ldb (byte 64 0) u)))

;;; Half precision (IEEE binary16), as bits: Common Lisp has no half floats.

(defun f16-bits (x)
  "the binary16 bits of the single X (float bits), rounded to nearest even:
   too large a magnitude gives an infinity, a NaN a quiet NaN, a value below
   the smallest denormal a zero of its sign"
  (declare (type (unsigned-byte 32) x))
  (let ((sign (ash (ldb (byte 1 31) x) 15)) (e (ldb (byte 8 23) x)) (m (ldb (byte 23 0) x)))
    (cond ((= e 255) (logior sign #x7C00 (if (= m 0) 0 #x200)))
          ((>= e 143) (logior sign #x7C00))               ; >= 2^16: beyond 65504 rounds up
          (t
           ;; the value as an integer number of 2^-24 units, rounded to even
           (let* ((full (if (= e 0) m (logior m #x800000)))
                  ;; normal f16 (e >= 113): drop 13 bits; a denormal: units of 2^-24
                  (h (cond ((> e 101)
                            (let* ((s (if (>= e 113) 13 (- 126 e)))
                                   (q (ash full (- s)))
                                   (r (ldb (byte s 0) full))
                                   (half (ash 1 (- s 1))))
                              (when (or (> r half) (and (= r half) (logbitp 0 q))) (setq q (+ q 1)))
                              ;; q: the f16 significand with its implicit bit (normal) or a denormal
                              (if (>= e 113)
                                  (+ (ash (- e 112) 10) (- q #x400))  ; may carry into the exponent
                                  q)))
                           (t 0))))
             (logior sign (min h #x7C00)))))))

(defun bits16-f32 (h)
  "the single float bits of the binary16 H (exact)"
  (declare (type (unsigned-byte 16) h))
  (let ((sign (ash (ldb (byte 1 15) h) 31)) (e (ldb (byte 5 10) h)) (m (ldb (byte 10 0) h)))
    (cond ((= e 31) (logior sign #x7F800000 (ash m 13)))
          ((= e 0) (logior sign (f32-bits (* (float m 1.0) (bits-f32 #x33800000)))))  ; m * 2^-24
          (t (logior sign (ash (+ e 112) 23) (ash m 13))))))

;;; ---- formats and rounding modes ---------------------------------------------------------
;;;
;;; A format is an encoding and a rounding. The encoding: the exponent and
;;; fraction widths (WE, WM), and whether the integer bit is stored. The
;;; rounding: the precision and the exponent range of a result. An IEEE
;;; interchange format rounds to its own precision and range.
;;;
;;; The 680x0's extended format (M68000PM 1.6.2) stores the integer bit. Its
;;; biased exponent 0 is 2^-bias, not 2^(1-bias): the integer bit may be 1
;;; there (a normal number), and a denormal is 0.f * 2^-bias. An infinity's
;;; integer bit is 0. (QEMU target/m68k selects the same rules:
;;; floatx80_pseudo_denormal_valid, floatx80_default_inf_int_bit_is_zero.)
;;; A result rounded to single or double precision (the FPCR's rounding
;;; precision, the FSxxx/FDxxx instructions) keeps this encoding, but has
;;; the precision and the exponent range of binary32 or binary64: Motorola's
;;; M68040 FPSP denormalizes it at sgl_thresh $3F81 and dbl_thresh $3C01
;;; (round.S, denorm) and gives an overflow the largest single or double
;;; (util.S, ovf_res). [FPSP040] :ext68k/sgl rounds to single precision in
;;; the extended exponent range: FSGLMUL and FSGLDIV (M68000PM 4, QEMU's
;;; fsglmul/fsgldiv helpers). :ext68k/p53 rounds to 53 bits in the
;;; extended exponent range, which holds a 53-bit format's: the Alpha's VAX
;;; G and D arithmetic computes in :ext68k/p53, and its F arithmetic in :ext68k/sgl
;;; (src/isa/alpha/vax.lisp); the VAX exponent range is a rule of each ISA.
;;;
;;; The reference functions take the format as one integer (FLOAT-DESC), a
;;; constant wherever a primitive is written, so ctil specialises each
;;; function per format and folds the fields. A rounding mode is 0..4.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *float-formats*
    '((:f16 5 10) (:bf16 8 7) (:f32 8 23) (:f64 11 52)
      (:ext68k 15 63) (:ext68k/24 15 63) (:ext68k/53 15 63) (:ext68k/sgl 15 63)
      (:ext68k/p53 15 63) (:f11 5 6) (:f10 5 5))
    "each format keyword with its exponent and fraction widths (the fraction
     without a stored integer bit). :f11 and :f10 are the magnitudes of the
     unsigned small floats of the texel formats (B10G11R11_UFLOAT's fields,
     src/core/texfmt.lisp TEXFMT-F32-UF): binary16's exponent over 6 and 5
     bits of fraction, the sign bit above them always 0 there")
  (defparameter *float-format-rules*
    '((:ext68k :explicit t) (:ext68k/24 :explicit t :round :f32) (:ext68k/53 :explicit t :round :f64)
      (:ext68k/sgl :explicit t :precision 24) (:ext68k/p53 :explicit t :precision 53))
    "the rules of the formats that are not interchange formats: :explicit,
     the integer bit is stored, with the 680x0's rules; :round, the
     interchange format whose precision and exponent range a result is
     rounded to; :precision, a precision less than the encoding's, with the
     encoding's own exponent range")
  (defparameter *rounding-modes* '(:rne :rna :rtz :rup :rdn)
    "the rounding modes in the order of their codes 0..4: to nearest ties to even,
     to nearest ties away, toward zero, toward +infinity, toward -infinity")
  (defun float-format (fmt)
    "(we wm) of the format keyword FMT"
    (or (cdr (assoc fmt *float-formats*)) (error "~S is not a float format" fmt)))
  (defun float-rule (fmt key)
    "the rule KEY of the format FMT (*float-format-rules*), or nil"
    (float-format fmt)
    (getf (cdr (assoc fmt *float-format-rules*)) key))
  (defun float-sign-bit (fmt)
    "the position of FMT's sign bit (its width less 1)"
    (destructuring-bind (we wm) (float-format fmt)
      (+ we wm (if (float-rule fmt :explicit) 1 0))))
  (defun float-desc (fmt)
    "FMT as the integer the reference functions take: WE in bits 0-4, WM in
     5-11, 1 in bit 12 for a stored integer bit, the rounding precision in
     13-19, the exponent width of the rounding range in 20-24"
    (destructuring-bind (we wm) (float-format fmt)
      (destructuring-bind (rwe rwm)
          (let ((r (float-rule fmt :round)) (p (float-rule fmt :precision)))
            (cond (r (float-format r)) (p (list we (1- p))) (t (list we wm))))
        (logior we (ash wm 5) (ash (if (float-rule fmt :explicit) 1 0) 12) (ash (1+ rwm) 13) (ash rwe 20)))))
  (defun rounding-form (rm)
    "the code of the rounding mode keyword RM, or RM itself: an expression giving 0..4"
    (if (keywordp rm)
        (or (position rm *rounding-modes*) (error "~S is not a rounding mode" rm))
        rm)))

;;; ---- the reference: fields, classes, constants ------------------------------------------

(defmacro ieee-we (f) `(ldb (byte 5 0) ,f))
(defmacro ieee-wm (f) `(ldb (byte 7 5) ,f))
(defmacro ieee-fx (f) "1 if the integer bit is stored" `(ldb (byte 1 12) ,f))
(defmacro ieee-p (f) "the rounding precision" `(ldb (byte 7 13) ,f))
(defmacro ieee-rwe (f) "the exponent width of the rounding range" `(ldb (byte 5 20) ,f))
(defmacro ieee-signpos (f) `(+ (ieee-we ,f) (ieee-wm ,f) (ieee-fx ,f)))
(defmacro ieee-sign (f x) `(bit-at ,x (ieee-signpos ,f)))
(defmacro ieee-biased (f x) `(bit-field ,x (+ (ieee-wm ,f) (ieee-fx ,f)) (ieee-we ,f)))
(defmacro ieee-frac (f x) `(bit-field ,x 0 (ieee-wm ,f)))
(defmacro ieee-bias (f) `(- (ash 1 (- (ieee-we ,f) 1)) 1))
(defmacro ieee-maxb (f) "the biased exponent of the infinities and NaNs" `(- (ash 1 (ieee-we ,f)) 1))
(defmacro ieee-magnitude (f x) `(bit-field ,x 0 (ieee-signpos ,f)))

(defun ieee-nan-p (f x)
  (and (= (ieee-biased f x) (ieee-maxb f)) (/= (ieee-frac f x) 0)))
(defun ieee-snan-p (f x)
  (and (ieee-nan-p f x) (= (bit-at x (- (ieee-wm f) 1)) 0)))
(defun ieee-inf-p (f x)
  (and (= (ieee-biased f x) (ieee-maxb f)) (= (ieee-frac f x) 0)))
(defun ieee-zero-p (f x)
  "a zero; with a stored integer bit, also an unnormal zero (a nonzero
   exponent, a zero significand)"
  (if (= (ieee-fx f) 0)
      (= (ieee-magnitude f x) 0)
      (and (/= (ieee-biased f x) (ieee-maxb f)) (= (bit-field x 0 (+ (ieee-wm f) 1)) 0))))
(defun ieee-subnormal-p (f x)
  (and (= (ieee-biased f x) 0) (/= (ieee-frac f x) 0)
       (or (= (ieee-fx f) 0) (= (bit-at x (ieee-wm f)) 0))))

;; the kit's default NaN: sign 0, the quiet bit only (and the integer bit
;; where it is stored)
(defun ieee-dnan (f)
  (logior (ash (ieee-maxb f) (+ (ieee-wm f) (ieee-fx f))) (ash (ieee-fx f) (ieee-wm f))
          (ash 1 (- (ieee-wm f) 1))))
(defun ieee-inf (f sign) (logior (ash sign (ieee-signpos f)) (ash (ieee-maxb f) (+ (ieee-wm f) (ieee-fx f)))))
(defun ieee-zero (f sign) (ash sign (ieee-signpos f)))

;; a finite value is (-1)^sign * sig * 2^exp
(defun ieee-sig (f x)
  (cond ((= (ieee-fx f) 1) (bit-field x 0 (+ (ieee-wm f) 1)))
        ((= (ieee-biased f x) 0) (ieee-frac f x))
        (t (logior (ieee-frac f x) (ash 1 (ieee-wm f))))))
(defun ieee-exp (f x)
  (- (if (= (ieee-fx f) 1) (ieee-biased f x) (max (ieee-biased f x) 1)) (ieee-bias f) (ieee-wm f)))

;; the exception flags, as a mask
(defconstant +fflag-invalid+ 1)
(defconstant +fflag-divzero+ 2)
(defconstant +fflag-overflow+ 4)
(defconstant +fflag-underflow+ 8)
(defconstant +fflag-inexact+ 16)

;; OUT selects what a reference function returns: 0 the result's bits, 1 the
;; flags with tininess detected after rounding, 2 the flags with tininess
;; detected before rounding (IEEE 754-2019, 7.5)
(defmacro ieee-result (f out bits flags)
  `(if (= ,out 0) (ldb (byte (+ (ieee-signpos ,f) 1) 0) ,bits) ,flags))

;; the invalid flag if A or B (if given) is a signaling NaN
(defun ieee-snan-flags (f a b)
  (if (or (ieee-snan-p f a) (ieee-snan-p f b)) +fflag-invalid+ 0))

(defun ieee-canon (f x)
  "X, exact, with its integer bit set where the exponent allows it: an
   unnormal (a stored integer bit of 0 above the least exponent)
   normalized, an unnormal zero a zero. Other formats: X."
  (if (or (= (ieee-fx f) 0) (ieee-nan-p f x) (ieee-inf-p f x))
      x
      (let* ((wm (ieee-wm f)) (b (ieee-biased f x)) (m (bit-field x 0 (+ wm 1))))
        (if (= m 0)
            (ieee-zero f (ieee-sign f x))
            (let ((n (min b (- (+ wm 1) (integer-length m)))))
              (logior (ash (ieee-sign f x) (ieee-signpos f)) (ash (- b n) (+ wm 1)) (ash m n)))))))

;;; ---- rounding ---------------------------------------------------------------------------

(defun ieee-inc (rm sign lsb rbit sticky)
  "1 if a magnitude cut after its bit LSB, with the round bit RBIT and the
   sticky bit STICKY below, rounds up in magnitude in the mode RM"
  (declare (type u3 rm) (type u1 sign lsb rbit sticky))
  (case rm
    (0 (logand rbit (logior sticky lsb)))
    (1 rbit)
    (2 0)
    (3 (logand (logior rbit sticky) (- 1 sign)))
    (t (logand (logior rbit sticky) sign))))

(defun ieee-tiny-after (p rm sign e emin sig)
  "for a value of leading bit 2^E below 2^EMIN: 1 if it stays below 2^EMIN
   when rounded to the precision P with an unbounded exponent"
  (if (< e (- emin 1))
      1
      (let ((s (- (integer-length sig) p)))
        (if (<= s 0)
            1
            (let* ((q (ash sig (- s)))
                   (rbit (bit-at sig (- s 1)))
                   (sticky (b2i (/= (bit-field sig 0 (- s 1)) 0)))
                   (q2 (+ q (ieee-inc rm sign (bit-at q 0) rbit sticky))))
              (b2i (< q2 (ash 1 p))))))))

(defun ieee-encode (f sign u q)
  "the bits of (-1)^SIGN * Q * 2^U (Q > 0), a value the format's encoding
   holds exactly"
  (let* ((wm (ieee-wm f)) (fx (ieee-fx f)) (bias (ieee-bias f))
         ;; the exponent of the leading bit, or the least normal one (a subnormal)
         (ee (max (+ u (integer-length q) -1) (- 1 fx bias)))
         (m (ash q (- u (- ee wm)))))
    (logior (ash sign (ieee-signpos f))
            (if (= fx 1)
                (logior (ash (+ ee bias) (+ wm 1)) m)
                ;; a normal m carries its leading bit into the exponent field
                (+ (ash (+ ee bias -1) wm) m)))))

(defun ieee-round (f rm sign exp sig out)
  "the value (-1)^SIGN * SIG * 2^EXP rounded to the format's precision and
   exponent range in the mode RM: its bits, or its flags (OUT). Bit 0 of an
   inexact SIG may stand for all the bits below it (a sticky bit) when SIG
   has at least p+2 bits."
  (let* ((p (ieee-p f))
         (rbias (- (ash 1 (- (ieee-rwe f) 1)) 1))
         (own (= (ieee-rwe f) (ieee-we f)))
         (emin (if own (- 1 (ieee-fx f) (ieee-bias f)) (- 1 rbias)))   ; the least normal exponent
         (emax (if own (ieee-bias f) rbias))
         (len (integer-length sig))
         (e (+ exp len -1))                             ; the exponent of the leading bit
         (tiny (< e emin))
         (keep (if tiny (max -1 (- p (- emin e))) p))   ; the significant bits kept
         (s (- len keep))
         (q (ash sig (- s)))
         (rbit (if (> s 0) (bit-at sig (- s 1)) 0))
         (sticky (if (> s 1) (b2i (/= (bit-field sig 0 (- s 1)) 0)) 0))
         (inexact (logior rbit sticky))
         (q2 (+ q (ieee-inc rm sign (bit-at q 0) rbit sticky)))
         ;; the result is q2 * 2^u: a tiny one in units of the least
         ;; subnormal of the precision (also when even its round bit is
         ;; below the value: keep -1)
         (u (if tiny (- emin p -1) (+ exp s))))
    (if (> (+ u (integer-length q2) -1) emax)
        ;; overflow: infinity, or the largest finite value where the mode rounds down
        (ieee-result f out
                     (if (= (ieee-inc rm sign 0 1 1) 1)
                         (ieee-inf f sign)
                         (ieee-encode f sign (- emax p -1) (- (ash 1 p) 1)))
                     (logior +fflag-overflow+ +fflag-inexact+))
        (ieee-result f out
                     (if (= q2 0) (ieee-zero f sign) (ieee-encode f sign u q2))
                     (if (= inexact 0)
                         0
                         (logior +fflag-inexact+
                                 (if (and tiny (or (= out 2) (= (ieee-tiny-after p rm sign e emin sig) 1)))
                                     +fflag-underflow+
                                     0)))))))

;;; ---- arithmetic -------------------------------------------------------------------------

(defun ieee-add-parts (f rm sa ea ma sb eb mb out)
  "(-1)^SA * MA * 2^EA + (-1)^SB * MB * 2^EB rounded (MA and MB may be 0 and
   have up to 2p bits: an exact product, for the fused multiply-add; up to
   p bits in a format of more than 60)"
  (cond
    ((and (= ma 0) (= mb 0))
     ;; an exact zero sum of zeros: -0 for -0 + -0, or any in round to -infinity
     (ieee-result f out (ieee-zero f (if (= rm 4) (logior sa sb) (logand sa sb))) 0))
    ((= ma 0) (ieee-round f rm sb eb mb out))
    ((= mb 0) (ieee-round f rm sa ea ma out))
    (t
     ;; both normalized to w bits (2p, or p in a format of more than 60);
     ;; aligned exactly when the exponents differ by at most lim, else the
     ;; smaller is kept truncated below the larger's precision with a sticky
     ;; bit: never more than 128 bits
     (let* ((w (let ((w2 (* 2 (+ (ieee-wm f) 1)))) (if (> w2 120) (+ (ieee-wm f) 1) w2)))
            (lim (- 126 w))
            (na (- w (integer-length ma))) (nb (- w (integer-length mb)))
            (xa (ash ma na)) (xb (ash mb nb)) (ya (- ea na)) (yb (- eb nb)))
       (when (< ya yb)                                  ; a: the larger exponent
         (rotatef xa xb) (rotatef ya yb) (rotatef sa sb))
       (let ((d (- ya yb)) (big 0) (small 0) (e 0))
         (if (<= d lim)
             (setq big (ash xa d) small xb e yb)
             (let ((k (- d lim)))
               (setq big (ash xa (+ lim 1))
                     small (if (>= k w)
                               1
                               (logior (ash (ash xb (- k)) 1) (b2i (/= (bit-field xb 0 k) 0))))
                     e (- ya lim 1))))
         (if (= sa sb)
             (ieee-round f rm sa e (+ big small) out)
             (cond ((> big small) (ieee-round f rm sa e (- big small) out))
                   ((< big small) (ieee-round f rm sb e (- small big) out))
                   (t (ieee-result f out (ieee-zero f (b2i (= rm 4))) 0)))))))))

(defun ieee-add (f rm a b out)
  "A + B"
  (cond ((or (ieee-nan-p f a) (ieee-nan-p f b))
         (ieee-result f out (ieee-dnan f) (ieee-snan-flags f a b)))
        ((ieee-inf-p f a)
         (if (and (ieee-inf-p f b) (/= (ieee-sign f a) (ieee-sign f b)))
             (ieee-result f out (ieee-dnan f) +fflag-invalid+)
             (ieee-result f out a 0)))
        ((ieee-inf-p f b) (ieee-result f out b 0))
        (t (ieee-add-parts f rm (ieee-sign f a) (ieee-exp f a) (ieee-sig f a)
                           (ieee-sign f b) (ieee-exp f b) (ieee-sig f b) out))))

(defun ieee-sub (f rm a b out)
  "A - B: A + (-B), but a NaN B stays as it is"
  (ieee-add f rm a (if (ieee-nan-p f b) b (logxor b (ash 1 (ieee-signpos f)))) out))

(defun ieee-mul (f rm a b out)
  "A * B"
  (let ((s (logxor (ieee-sign f a) (ieee-sign f b))))
    (cond ((or (ieee-nan-p f a) (ieee-nan-p f b))
           (ieee-result f out (ieee-dnan f) (ieee-snan-flags f a b)))
          ((or (ieee-inf-p f a) (ieee-inf-p f b))
           (if (or (ieee-zero-p f a) (ieee-zero-p f b))
               (ieee-result f out (ieee-dnan f) +fflag-invalid+)
               (ieee-result f out (ieee-inf f s) 0)))
          ((or (ieee-zero-p f a) (ieee-zero-p f b))
           (ieee-result f out (ieee-zero f s) 0))
          (t (ieee-round f rm s (+ (ieee-exp f a) (ieee-exp f b))
                         (* (ieee-sig f a) (ieee-sig f b)) out)))))

(defun ieee-quotient (x y n)
  "floor(X * 2^N / Y) * 2, plus 1 if the division leaves a remainder: long
   division, 56 bits a step, for Y below 2^64 (a wide format's quotient)"
  (let* ((q (floor x y)) (r (- x (* q y))) (d n))
    (declare (type (unsigned-byte 96) q) (type u64 r))   ; q: p+8 bits, r below Y
    (loop while (> d 0)
          do (let* ((k (min d 56)) (z (ash r k)) (qq (floor z y)))
               (setq q (+ (ash q k) qq) r (- z (* qq y)) d (- d k))))
    (logior (ash q 1) (b2i (/= r 0)))))

(defun ieee-div (f rm a b out)
  "A / B"
  (let ((s (logxor (ieee-sign f a) (ieee-sign f b))))
    (cond ((or (ieee-nan-p f a) (ieee-nan-p f b))
           (ieee-result f out (ieee-dnan f) (ieee-snan-flags f a b)))
          ((or (and (ieee-inf-p f a) (ieee-inf-p f b))
               (and (ieee-zero-p f a) (ieee-zero-p f b)))
           (ieee-result f out (ieee-dnan f) +fflag-invalid+))
          ((ieee-inf-p f a) (ieee-result f out (ieee-inf f s) 0))
          ((ieee-inf-p f b) (ieee-result f out (ieee-zero f s) 0))
          ((ieee-zero-p f b) (ieee-result f out (ieee-inf f s) +fflag-divzero+))
          ((ieee-zero-p f a) (ieee-result f out (ieee-zero f s) 0))
          (t
           ;; both significands normalized to p bits; the dividend p+7 bits
           ;; further up gives a quotient of p+7 or p+8 bits, then a sticky bit
           (let* ((p (+ (ieee-wm f) 1)) (ma (ieee-sig f a)) (mb (ieee-sig f b))
                  (na (- p (integer-length ma))) (nb (- p (integer-length mb)))
                  (qs (if (> p 56)
                          (ieee-quotient (ash ma na) (ash mb nb) (+ p 7))
                          (let* ((x (ash ma (+ na p 7))) (y (ash mb nb))
                                 (q (floor x y)) (r (- x (* q y))))
                            (logior (ash q 1) (b2i (/= r 0)))))))
             (ieee-round f rm s
                         (- (+ (ieee-exp f a) (- na) (- p) -7 -1) (- (ieee-exp f b) nb))
                         qs out))))))

(defun ieee-root (m sh)
  "isqrt(M * 2^SH) * 2, plus 1 if the root is inexact: two bits of the
   radicand a step, for a radicand wider than 128 bits"
  (let ((root 0) (rem 0) (i (ash (+ (integer-length m) sh 1) -1)))
    (declare (type (unsigned-byte 96) root rem))   ; the root p+4 bits, rem at most 2 root
    (loop while (> i 0)
          do (setq i (- i 1))
             (let* ((j (- (* 2 i) sh))
                    (r4 (logior (ash rem 2) (if (>= j -1) (ldb (byte 2 0) (ash m (- j))) 0)))
                    (trial (logior (ash root 2) 1)))
               (if (>= r4 trial)
                   (setq rem (- r4 trial) root (logior (ash root 1) 1))
                   (setq rem r4 root (ash root 1)))))
    (logior (ash root 1) (b2i (/= rem 0)))))

(defun ieee-sqrt (f rm a out)
  "the square root of A"
  (cond ((ieee-nan-p f a) (ieee-result f out (ieee-dnan f) (ieee-snan-flags f a a)))
        ((ieee-zero-p f a) (ieee-result f out (ieee-zero f (ieee-sign f a)) 0))
        ((= (ieee-sign f a) 1) (ieee-result f out (ieee-dnan f) +fflag-invalid+))
        ((ieee-inf-p f a) (ieee-result f out a 0))
        (t
         ;; the significand moved up to 2p+6 or 2p+7 bits, an even exponent:
         ;; its integer root has p+3 or p+4 bits, then a sticky bit
         (let* ((m (ieee-sig f a)) (e (ieee-exp f a))
                (sh (- (* 2 (+ (ieee-wm f) 1)) -6 (integer-length m))))
           (when (oddp (- e sh)) (setq sh (+ sh 1)))
           (ieee-round f rm 0 (- (floor (- e sh) 2) 1)
                       (if (> (ieee-wm f) 56)
                           (ieee-root m sh)
                           (let* ((x (ash m sh)) (r (isqrt x)) (rem (- x (* r r))))
                             (logior (ash r 1) (b2i (/= rem 0)))))
                       out)))))

(defun ieee-fma (f rm a b c out)
  "A * B + C with one rounding. Infinity times zero plus a quiet NaN does
   not signal invalid (IEEE 754-2019, 7.2 c, leaves it to the
   implementation; x86 does not)"
  (let ((sp (logxor (ieee-sign f a) (ieee-sign f b))))
    (cond ((or (ieee-nan-p f a) (ieee-nan-p f b) (ieee-nan-p f c))
           (ieee-result f out (ieee-dnan f)
                        (logior (ieee-snan-flags f a b) (ieee-snan-flags f c c))))
          ((and (or (ieee-inf-p f a) (ieee-inf-p f b))
                (or (ieee-zero-p f a) (ieee-zero-p f b)))
           (ieee-result f out (ieee-dnan f) +fflag-invalid+))
          ((or (ieee-inf-p f a) (ieee-inf-p f b))
           (if (and (ieee-inf-p f c) (/= (ieee-sign f c) sp))
               (ieee-result f out (ieee-dnan f) +fflag-invalid+)
               (ieee-result f out (ieee-inf f sp) 0)))
          ((ieee-inf-p f c) (ieee-result f out c 0))
          (t (ieee-add-parts f rm sp (+ (ieee-exp f a) (ieee-exp f b))
                             (* (ieee-sig f a) (ieee-sig f b))
                             (ieee-sign f c) (ieee-exp f c) (ieee-sig f c) out)))))

(defun ieee-rem (f a b out)
  "the IEEE remainder A - n*B, n the integer nearest A/B (ties to even): exact"
  (cond ((or (ieee-nan-p f a) (ieee-nan-p f b))
         (ieee-result f out (ieee-dnan f) (ieee-snan-flags f a b)))
        ((or (ieee-inf-p f a) (ieee-zero-p f b))
         (ieee-result f out (ieee-dnan f) +fflag-invalid+))
        ((or (ieee-inf-p f b) (ieee-zero-p f a)) (ieee-result f out (ieee-canon f a) 0))
        (t
         (let* ((ma (ieee-sig f a)) (ea (ieee-exp f a))
                (mb (ieee-sig f b)) (eb (ieee-exp f b))
                (sa (ieee-sign f a)))
           (if (> (+ eb (integer-length mb)) (+ ea (integer-length ma) 1))
               (ieee-result f out (ieee-canon f a) 0)     ; |B| > 2|A|: n = 0
               ;; A and B as integers in units of 2^e0 (B then has at most
               ;; p+1 bits); A mod B reduced up to 64 bits at a time; q0 the
               ;; last partial quotient (its bit 0 is n's)
               (let* ((e0 (min ea eb)) (bb (ash mb (- eb e0))) (r ma) (d (- ea e0)) (q0 0))
                 (loop while (> d 0)
                       do (let* ((k (min d 64 (- 124 (ieee-wm f)))) (x (ash r k)))
                            (setq q0 (floor x bb) r (- x (* q0 bb)) d (- d k))))
                 (when (= (- ea e0) 0)
                   (setq q0 (floor r bb) r (- r (* q0 bb))))
                 ;; r in [0, B): the remainder of the nearest n is r or r - B
                 (let ((neg (if (or (> (* 2 r) bb) (and (= (* 2 r) bb) (oddp q0))) 1 0)))
                   (cond ((and (= neg 0) (= r 0)) (ieee-result f out (ieee-zero f sa) 0))
                         ((= neg 0) (ieee-round f 0 sa e0 r out))
                         (t (ieee-round f 0 (- 1 sa) e0 (- bb r) out))))))))))

(defun ieee-round-int (f rm a out)
  "A rounded to an integral value in the mode RM (roundToIntegral; the flags
   are roundToIntegralExact's: inexact when the value changed). In a format
   that rounds to a lesser precision, the integer is then rounded to it."
  (cond ((ieee-nan-p f a) (ieee-result f out (ieee-dnan f) (ieee-snan-flags f a a)))
        ((or (ieee-inf-p f a) (ieee-zero-p f a)) (ieee-result f out (ieee-canon f a) 0))
        ((>= (ieee-exp f a) 0)
         (if (and (= (ieee-fx f) 0) (= (ieee-p f) (+ (ieee-wm f) 1)))
             (ieee-result f out a 0)
             (ieee-round f rm (ieee-sign f a) (ieee-exp f a) (ieee-sig f a) out)))
        (t
         (let* ((wm (ieee-wm f)) (sign (ieee-sign f a)) (m (ieee-sig f a)) (k (- (ieee-exp f a)))
                (q (if (> k (+ wm 2)) 0 (ash m (- k))))
                (rbit (if (> k (+ wm 2)) 0 (bit-at m (- k 1))))
                (sticky (if (> k (+ wm 2)) 1 (b2i (/= (bit-field m 0 (- k 1)) 0))))
                (q2 (+ q (ieee-inc rm sign (bit-at q 0) rbit sticky)))
                (flags (if (= (logior rbit sticky) 0) 0 +fflag-inexact+)))
           (cond ((= q2 0) (ieee-result f out (ieee-zero f sign) flags))
                 ((= out 0) (ieee-round f rm sign 0 q2 0))
                 (t (logior flags (ieee-round f rm sign 0 q2 out))))))))

;;; ---- conversions ------------------------------------------------------------------------

(defun ieee-cvt (f g rm a out)
  "A, of the format G, in the format F"
  (cond ((ieee-nan-p g a) (ieee-result f out (ieee-dnan f) (ieee-snan-flags g a a)))
        ((ieee-inf-p g a) (ieee-result f out (ieee-inf f (ieee-sign g a)) 0))
        ((ieee-zero-p g a) (ieee-result f out (ieee-zero f (ieee-sign g a)) 0))
        (t (ieee-round f rm (ieee-sign g a) (ieee-exp g a) (ieee-sig g a) out))))

(defun ieee-from-int (f rm i out)
  "the integer I (signed as its type says) in the format"
  (if (= i 0)
      (ieee-result f out 0 0)
      (ieee-round f rm (b2i (< i 0)) 0 (abs i) out)))

(defun ieee-to-int (f rm a lo hi out)
  "A rounded to an integer in the mode RM and saturated to [LO, HI]; 0 for a
   NaN. The flags: invalid for a NaN, an infinity or a value outside
   [LO, HI], else inexact if A was not an integer. |LO|, |HI| < 2^126."
  (cond ((ieee-nan-p f a) (if (= out 0) 0 +fflag-invalid+))
        ((ieee-inf-p f a)
         (if (= out 0) (if (= (ieee-sign f a) 1) lo hi) +fflag-invalid+))
        (t
         (let* ((wm (ieee-wm f)) (sign (ieee-sign f a)) (m (ieee-sig f a)) (e (ieee-exp f a))
                (mag 0) (inexact 0))
           (cond ((= m 0))
                 ((> (+ e (integer-length m)) 126) (setq mag (ash 1 126)))
                 ((>= e 0) (setq mag (ash m e)))
                 (t (let* ((k (- e))
                           (q (if (> k (+ wm 2)) 0 (ash m (- k))))
                           (rbit (if (> k (+ wm 2)) 0 (bit-at m (- k 1))))
                           (sticky (if (> k (+ wm 2)) 1 (b2i (/= (bit-field m 0 (- k 1)) 0)))))
                      (setq inexact (logior rbit sticky)
                            mag (+ q (ieee-inc rm sign (bit-at q 0) rbit sticky))))))
           (let ((v (if (= sign 1) (- mag) mag)))
             (cond ((< v lo) (if (= out 0) lo +fflag-invalid+))
                   ((> v hi) (if (= out 0) hi +fflag-invalid+))
                   (t (if (= out 0) v (if (= inexact 0) 0 +fflag-inexact+)))))))))

;;; ---- comparisons, minimum and maximum ---------------------------------------------------

(defun ieee-order (f x)
  "an integer in the order of the non-NaN values X, -0 below +0"
  (let ((c (ieee-canon f x)))
    (if (= (ieee-sign f c) 1) (- -1 (ieee-magnitude f c)) (ieee-magnitude f c))))

(defun ieee-cmp (f a b pred)
  "1 if A PRED B (0 =, 1 <, 2 <=, 3 unordered), else 0"
  (if (or (ieee-nan-p f a) (ieee-nan-p f b))
      (b2i (= pred 3))
      (let ((x (if (ieee-zero-p f a) 0 (ieee-order f a)))
            (y (if (ieee-zero-p f b) 0 (ieee-order f b))))
        (case pred
          (0 (b2i (= x y)))
          (1 (b2i (< x y)))
          (2 (b2i (<= x y)))
          (t 0)))))

(defun ieee-minmax (f a b max num out)
  "IEEE 754-2019 minimum (MAX 0) or maximum (MAX 1), NaN-propagating
   (NUM 0), or IEEE 754-2008 minNum/maxNum (NUM 1): a quiet NaN gives the
   other operand, a signaling one a NaN. -0 is below +0 in both."
  (cond ((and (= num 1) (not (ieee-snan-p f a)) (not (ieee-snan-p f b))
              (or (ieee-nan-p f a) (ieee-nan-p f b)) (not (and (ieee-nan-p f a) (ieee-nan-p f b))))
         (ieee-result f out (if (ieee-nan-p f a) b a) 0))
        ((or (ieee-nan-p f a) (ieee-nan-p f b))
         (ieee-result f out (ieee-dnan f) (ieee-snan-flags f a b)))
        (t (let ((lt (< (ieee-order f a) (ieee-order f b))))
             (ieee-result f out (if (= max 0) (if lt a b) (if lt b a)) 0)))))

;;; ---- the primitives ---------------------------------------------------------------------
;;;
;;; Operands and results are bit patterns. FMT is a format keyword
;;; (*float-formats*); RM a rounding mode keyword or an expression giving its
;;; code. A primitive whose IEEE result is a NaN gives (fdefault-nan fmt).
;;; docs/float.md.

(defmacro define-ieee-primitive (name args doc ref &rest ref-args)
  "NAME, a primitive whose FMT and RM arguments resolve when it expands, as a
   call of the reference function REF on (FLOAT-DESC FMT) [RM] REF-ARGS (OUT 0)"
  `(defmacro ,name ,args
     ,doc
     (list* ',ref (float-desc fmt) ,@(if (member 'rm args) '((rounding-form rm))) (list ,@ref-args 0))))

(define-ieee-primitive fadd (fmt rm a b) "A + B, correctly rounded" ieee-add a b)
(define-ieee-primitive fsub (fmt rm a b) "A - B, correctly rounded" ieee-sub a b)
(define-ieee-primitive fmul (fmt rm a b) "A * B, correctly rounded" ieee-mul a b)
(define-ieee-primitive fdiv (fmt rm a b) "A / B, correctly rounded" ieee-div a b)
(define-ieee-primitive fsqrt (fmt rm a) "the square root of A, correctly rounded" ieee-sqrt a)
(define-ieee-primitive frem (fmt a b) "the IEEE remainder of A / B (exact)" ieee-rem a b)
(define-ieee-primitive fround-int (fmt rm a) "A rounded to an integral value in RM (roundToIntegral)"
  ieee-round-int a)
(define-ieee-primitive fmin (fmt a b) "IEEE 754-2019 minimum: a NaN if either is, -0 < +0" ieee-minmax a b 0 0)
(define-ieee-primitive fmax (fmt a b) "IEEE 754-2019 maximum: a NaN if either is, -0 < +0" ieee-minmax a b 1 0)
(define-ieee-primitive fminnum (fmt a b) "IEEE 754-2008 minNum: a quiet NaN gives the other" ieee-minmax a b 0 1)
(define-ieee-primitive fmaxnum (fmt a b) "IEEE 754-2008 maxNum: a quiet NaN gives the other" ieee-minmax a b 1 1)
(define-ieee-primitive int-to-f (fmt rm i) "the integer I (any width, signed as its type) in FMT" ieee-from-int i)
(define-ieee-primitive fcvt-to-int (fmt rm a lo hi)
  "A rounded to an integer in RM, saturated to [LO, HI] (constants); 0 for a NaN"
  ieee-to-int a lo hi)
(define-ieee-primitive fround-parts (fmt rm sign exp sig)
  "the exact value (-1)^SIGN * SIG * 2^EXP (SIG >= 0, an integer) rounded to
   FMT: what an ISA computes exactly in its own way (a scale, a decimal
   conversion) rounds as every primitive does"
  ieee-round sign exp sig)

(defmacro ffma (fmt rm a b c)
  "A * B + C with one rounding (fusedMultiplyAdd); a format of more than 60
   bits of precision has none (its exact product is wider than the sum keeps)"
  (when (> (second (float-format fmt)) 59)
    (error "ffma of ~S is not described: the exact product needs 2p bits" fmt))
  `(ieee-fma ,(float-desc fmt) ,(rounding-form rm) ,a ,b ,c 0))

(defmacro fcvt (to-fmt from-fmt rm a)
  "A, a FROM-FMT value, converted to TO-FMT in RM"
  `(ieee-cvt ,(float-desc to-fmt) ,(float-desc from-fmt) ,(rounding-form rm) ,a 0))

;; the quiet comparisons: 1 or 0
(defmacro feq (fmt a b) "1 if A = B" `(ieee-cmp ,(float-desc fmt) ,a ,b 0))
(defmacro flt (fmt a b) "1 if A < B" `(ieee-cmp ,(float-desc fmt) ,a ,b 1))
(defmacro fle (fmt a b) "1 if A <= B" `(ieee-cmp ,(float-desc fmt) ,a ,b 2))
(defmacro funord (fmt a b) "1 if A or B is a NaN" `(ieee-cmp ,(float-desc fmt) ,a ,b 3))

(defmacro fcmp-signals (fmt pred a b)
  "1 if the signaling form of the comparison PRED (:eq :lt :le :unord) raises
   invalid on A and B: when either is a NaN"
  (unless (member pred '(:eq :lt :le :unord)) (error "~S is not a comparison" pred))
  (let ((f (float-desc fmt)))
    `(b2i (or (ieee-nan-p ,f ,a) (ieee-nan-p ,f ,b)))))

;; sign-bit operations: exact, no exceptions, NaNs included. They expand to
;; the core bit vocabulary with the format's sign mask (a constant), so isel's
;; matcher and the prover see the bit operation (PowerPC's fneg is x86's XOR
;; with the mask)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun float-sign-mask (fmt) (ash 1 (float-sign-bit fmt)))
  (defun float-magnitude-mask (fmt) (1- (float-sign-mask fmt))))
(defmacro fneg (fmt a) `(logxor ,a ,(float-sign-mask fmt)))
(defmacro fabs (fmt a) `(logand ,a ,(float-magnitude-mask fmt)))
(defmacro fcopysign (fmt a b)
  "A's magnitude with B's sign"
  `(logior (logand ,a ,(float-magnitude-mask fmt)) (logand ,b ,(float-sign-mask fmt))))

;; classification: booleans, and the sign bit
(defmacro fnan-p (fmt a) `(ieee-nan-p ,(float-desc fmt) ,a))
(defmacro fsnan-p (fmt a) `(ieee-snan-p ,(float-desc fmt) ,a))
(defmacro finf-p (fmt a) `(ieee-inf-p ,(float-desc fmt) ,a))
(defmacro fzero-p (fmt a) `(ieee-zero-p ,(float-desc fmt) ,a))
(defmacro fsubnormal-p (fmt a) `(ieee-subnormal-p ,(float-desc fmt) ,a))
(defmacro fsign (fmt a) `(bit-at ,a ,(float-sign-bit fmt)))  ; core's bit-at

;; the parts of a finite value: (-1)^sign * (fsig fmt a) * 2^(funit-exp fmt a),
;; and the value with its integer bit set where the exponent allows
(defmacro fsig (fmt a) "the significand of the finite A, an integer" `(ieee-sig ,(float-desc fmt) ,a))
(defmacro funit-exp (fmt a) "the exponent of the unit of A's significand (not shade.lisp's FEXP, e^A)" `(ieee-exp ,(float-desc fmt) ,a))
(defmacro fcanon (fmt a)
  "A, exact, normalized where its integer bit is stored (an unnormal); else A"
  `(ieee-canon ,(float-desc fmt) ,a))

(defmacro fquiet (fmt a) "the NaN A with its quiet bit set (payload kept)"
  `(logior ,a ,(ash 1 (1- (second (float-format fmt))))))
(defmacro fdefault-nan (fmt) "the kit's quiet NaN: sign 0, the quiet bit only"
  (ieee-dnan (float-desc fmt)))
(defmacro finfinity (fmt sign) "the infinity of the sign SIGN (0 or 1)"
  `(ieee-inf ,(float-desc fmt) ,sign))

;; flush to zero, the non-IEEE rules some ISAs apply: a subnormal input read
;; as a zero of its sign (DAZ), a subnormal result written as one (FTZ)
(defmacro fdaz (fmt a)
  (let ((v (gensym "A")))
    `(let ((,v ,a))
       (if (fsubnormal-p ,fmt ,v) (logand ,v ,(float-sign-mask fmt)) ,v))))
(defmacro fftz (fmt r) `(fdaz ,fmt ,r))

(defmacro fflags (op &rest args)
  "the IEEE exception flags the primitive OP raises on its own ARGS (OP's
   argument list: (fflags fadd :f64 rm a b)), as a mask: invalid 1,
   divide-by-zero 2, overflow 4, underflow 8, inexact 16. A trailing
   :tiny :before or :tiny :after (the default) says when underflow detects
   tininess (x86 after rounding, PowerPC before)."
  (let* ((tail (member :tiny args))
         (tiny (if tail (second tail) :after))
         (args (subseq args 0 (- (length args) (length tail))))
         (out (ecase tiny (:after 1) (:before 2)))
         (form (macroexpand-1 (cons op args))))
    (case op
      ((feq flt fle funord)
       `(ieee-snan-flags ,(float-desc (first args)) ,(second args) ,(third args)))
      ((fmin fmax fminnum fmaxnum fadd fsub fmul fdiv fsqrt ffma frem fround-int fcvt int-to-f fcvt-to-int
        fround-parts)
       (append (butlast form) (list out)))
      (t (error "~S raises no IEEE exceptions the kit models" op)))))
