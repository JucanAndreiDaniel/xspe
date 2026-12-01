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
;;; A format is (exponent bits, fraction bits): the reference functions take
;;; the two numbers (WE, WM), constants wherever a primitive is written, so
;;; ctil specialises each function per format. A rounding mode is 0..4.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *float-formats* '((:f16 5 10) (:bf16 8 7) (:f32 8 23) (:f64 11 52))
    "each format keyword with its exponent and fraction widths")
  (defparameter *rounding-modes* '(:rne :rna :rtz :rup :rdn)
    "the rounding modes in the order of their codes 0..4: to nearest ties to even,
     to nearest ties away, toward zero, toward +infinity, toward -infinity")
  (defun float-format (fmt)
    "(we wm) of the format keyword FMT"
    (or (cdr (assoc fmt *float-formats*)) (error "~S is not a float format" fmt)))
  (defun rounding-form (rm)
    "the code of the rounding mode keyword RM, or RM itself: an expression giving 0..4"
    (if (keywordp rm)
        (or (position rm *rounding-modes*) (error "~S is not a rounding mode" rm))
        rm)))

;;; ---- the reference: fields, classes, constants ------------------------------------------

(defmacro ieee-sign (we wm x) `(bit-at ,x (+ ,we ,wm)))
(defmacro ieee-biased (we wm x) `(bit-field ,x ,wm ,we))
(defmacro ieee-frac (wm x) `(bit-field ,x 0 ,wm))
(defmacro ieee-bias (we) `(- (ash 1 (- ,we 1)) 1))
(defmacro ieee-magnitude (we wm x) `(bit-field ,x 0 (+ ,we ,wm)))

(defun ieee-nan-p (we wm x)
  (and (= (ieee-biased we wm x) (- (ash 1 we) 1)) (/= (ieee-frac wm x) 0)))
(defun ieee-snan-p (we wm x)
  (and (ieee-nan-p we wm x) (= (bit-at x (- wm 1)) 0)))
(defun ieee-inf-p (we wm x)
  (and (= (ieee-biased we wm x) (- (ash 1 we) 1)) (= (ieee-frac wm x) 0)))
(defun ieee-zero-p (we wm x) (= (ieee-magnitude we wm x) 0))
(defun ieee-subnormal-p (we wm x)
  (and (= (ieee-biased we wm x) 0) (/= (ieee-frac wm x) 0)))

;; the kit's default NaN: sign 0, the quiet bit only
(defun ieee-dnan (we wm) (logior (ash (- (ash 1 we) 1) wm) (ash 1 (- wm 1))))
(defun ieee-inf (we wm sign) (logior (ash sign (+ we wm)) (ash (- (ash 1 we) 1) wm)))
(defun ieee-zero (we wm sign) (ash sign (+ we wm)))

;; a finite value is (-1)^sign * sig * 2^exp
(defun ieee-sig (we wm x)
  (if (= (ieee-biased we wm x) 0) (ieee-frac wm x) (logior (ieee-frac wm x) (ash 1 wm))))
(defun ieee-exp (we wm x)
  (- (max (ieee-biased we wm x) 1) (ieee-bias we) wm))

;; the exception flags, as a mask
(defconstant +fflag-invalid+ 1)
(defconstant +fflag-divzero+ 2)
(defconstant +fflag-overflow+ 4)
(defconstant +fflag-underflow+ 8)
(defconstant +fflag-inexact+ 16)

;; OUT selects what a reference function returns: 0 the result's bits, 1 the
;; flags with tininess detected after rounding, 2 the flags with tininess
;; detected before rounding (IEEE 754-2019, 7.5)
(defmacro ieee-result (we wm out bits flags)
  `(if (= ,out 0) (ldb (byte (+ ,we ,wm 1) 0) ,bits) ,flags))

;; the invalid flag if A or B (if given) is a signaling NaN
(defun ieee-snan-flags (we wm a b)
  (if (or (ieee-snan-p we wm a) (ieee-snan-p we wm b)) +fflag-invalid+ 0))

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

(defun ieee-tiny-after (wm rm sign e emin sig)
  "for a value of leading bit 2^E below 2^EMIN: 1 if it stays below 2^EMIN
   when rounded to the format's precision with an unbounded exponent"
  (if (< e (- emin 1))
      1
      (let* ((p (+ wm 1)) (s (- (integer-length sig) p)))
        (if (<= s 0)
            1
            (let* ((q (ash sig (- s)))
                   (rbit (bit-at sig (- s 1)))
                   (sticky (b2i (/= (bit-field sig 0 (- s 1)) 0)))
                   (q2 (+ q (ieee-inc rm sign (bit-at q 0) rbit sticky))))
              (b2i (< q2 (ash 1 p))))))))

(defun ieee-round (we wm rm sign exp sig out)
  "the value (-1)^SIGN * SIG * 2^EXP (SIG > 0) rounded to the format in the
   mode RM: its bits, or its flags (OUT). Bit 0 of an inexact SIG may stand
   for all the bits below it (a sticky bit) when SIG has at least p+2 bits."
  (let* ((p (+ wm 1))
         (bias (ieee-bias we))
         (emin (- 1 bias))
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
         ;; a subnormal q2 is its own encoding (2^(p-1) is the smallest normal);
         ;; a normal one carries into the exponent field when it reaches 2^p
         (mag (if tiny q2 (+ (ash (+ e bias -1) wm) q2)))
         (inf (ash (- (ash 1 we) 1) wm)))
    (if (>= mag inf)
        ;; overflow: infinity, or the largest finite value where the mode rounds down
        (ieee-result we wm out
                     (logior (ash sign (+ we wm))
                             (if (= (ieee-inc rm sign 0 1 1) 1) inf (- inf 1)))
                     (logior +fflag-overflow+ +fflag-inexact+))
        (ieee-result we wm out
                     (logior (ash sign (+ we wm)) mag)
                     (if (= inexact 0)
                         0
                         (logior +fflag-inexact+
                                 (if (and tiny (or (= out 2) (= (ieee-tiny-after wm rm sign e emin sig) 1)))
                                     +fflag-underflow+
                                     0)))))))

;;; ---- arithmetic -------------------------------------------------------------------------

(defun ieee-add-parts (we wm rm sa ea ma sb eb mb out)
  "(-1)^SA * MA * 2^EA + (-1)^SB * MB * 2^EB rounded (MA and MB may be 0 and
   have up to 2p bits: an exact product, for the fused multiply-add)"
  (cond
    ((and (= ma 0) (= mb 0))
     ;; an exact zero sum of zeros: -0 for -0 + -0, or any in round to -infinity
     (ieee-result we wm out (ieee-zero we wm (if (= rm 4) (logior sa sb) (logand sa sb))) 0))
    ((= ma 0) (ieee-round we wm rm sb eb mb out))
    ((= mb 0) (ieee-round we wm rm sa ea ma out))
    (t
     ;; both normalized to w = 2p bits; aligned exactly when the exponents
     ;; differ by at most lim, else the smaller is kept truncated below the
     ;; larger's precision with a sticky bit: never more than 128 bits
     (let* ((w (* 2 (+ wm 1))) (lim (- 126 w))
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
             (ieee-round we wm rm sa e (+ big small) out)
             (cond ((> big small) (ieee-round we wm rm sa e (- big small) out))
                   ((< big small) (ieee-round we wm rm sb e (- small big) out))
                   (t (ieee-result we wm out (ieee-zero we wm (b2i (= rm 4))) 0)))))))))

(defun ieee-add (we wm rm a b out)
  "A + B"
  (cond ((or (ieee-nan-p we wm a) (ieee-nan-p we wm b))
         (ieee-result we wm out (ieee-dnan we wm) (ieee-snan-flags we wm a b)))
        ((ieee-inf-p we wm a)
         (if (and (ieee-inf-p we wm b) (/= (ieee-sign we wm a) (ieee-sign we wm b)))
             (ieee-result we wm out (ieee-dnan we wm) +fflag-invalid+)
             (ieee-result we wm out a 0)))
        ((ieee-inf-p we wm b) (ieee-result we wm out b 0))
        (t (ieee-add-parts we wm rm (ieee-sign we wm a) (ieee-exp we wm a) (ieee-sig we wm a)
                           (ieee-sign we wm b) (ieee-exp we wm b) (ieee-sig we wm b) out))))

(defun ieee-sub (we wm rm a b out)
  "A - B: A + (-B), but a NaN B stays as it is"
  (ieee-add we wm rm a (if (ieee-nan-p we wm b) b (logxor b (ash 1 (+ we wm)))) out))

(defun ieee-mul (we wm rm a b out)
  "A * B"
  (let ((s (logxor (ieee-sign we wm a) (ieee-sign we wm b))))
    (cond ((or (ieee-nan-p we wm a) (ieee-nan-p we wm b))
           (ieee-result we wm out (ieee-dnan we wm) (ieee-snan-flags we wm a b)))
          ((or (ieee-inf-p we wm a) (ieee-inf-p we wm b))
           (if (or (ieee-zero-p we wm a) (ieee-zero-p we wm b))
               (ieee-result we wm out (ieee-dnan we wm) +fflag-invalid+)
               (ieee-result we wm out (ieee-inf we wm s) 0)))
          ((or (ieee-zero-p we wm a) (ieee-zero-p we wm b))
           (ieee-result we wm out (ieee-zero we wm s) 0))
          (t (ieee-round we wm rm s (+ (ieee-exp we wm a) (ieee-exp we wm b))
                         (* (ieee-sig we wm a) (ieee-sig we wm b)) out)))))

(defun ieee-div (we wm rm a b out)
  "A / B"
  (let ((s (logxor (ieee-sign we wm a) (ieee-sign we wm b))))
    (cond ((or (ieee-nan-p we wm a) (ieee-nan-p we wm b))
           (ieee-result we wm out (ieee-dnan we wm) (ieee-snan-flags we wm a b)))
          ((or (and (ieee-inf-p we wm a) (ieee-inf-p we wm b))
               (and (ieee-zero-p we wm a) (ieee-zero-p we wm b)))
           (ieee-result we wm out (ieee-dnan we wm) +fflag-invalid+))
          ((ieee-inf-p we wm a) (ieee-result we wm out (ieee-inf we wm s) 0))
          ((ieee-inf-p we wm b) (ieee-result we wm out (ieee-zero we wm s) 0))
          ((ieee-zero-p we wm b) (ieee-result we wm out (ieee-inf we wm s) +fflag-divzero+))
          ((ieee-zero-p we wm a) (ieee-result we wm out (ieee-zero we wm s) 0))
          (t
           ;; both significands normalized to p bits; the dividend p+7 bits
           ;; further up gives a quotient of p+7 or p+8 bits, then a sticky bit
           (let* ((p (+ wm 1)) (ma (ieee-sig we wm a)) (mb (ieee-sig we wm b))
                  (na (- p (integer-length ma))) (nb (- p (integer-length mb)))
                  (x (ash ma (+ na p 7))) (y (ash mb nb))
                  (q (floor x y)) (r (- x (* q y))))
             (ieee-round we wm rm s
                         (- (+ (ieee-exp we wm a) (- na) (- p) -7 -1) (- (ieee-exp we wm b) nb))
                         (logior (ash q 1) (b2i (/= r 0))) out))))))

(defun ieee-sqrt (we wm rm a out)
  "the square root of A"
  (cond ((ieee-nan-p we wm a) (ieee-result we wm out (ieee-dnan we wm) (ieee-snan-flags we wm a a)))
        ((ieee-zero-p we wm a) (ieee-result we wm out a 0))
        ((= (ieee-sign we wm a) 1) (ieee-result we wm out (ieee-dnan we wm) +fflag-invalid+))
        ((ieee-inf-p we wm a) (ieee-result we wm out a 0))
        (t
         ;; the significand moved up to 2p+6 or 2p+7 bits, an even exponent:
         ;; its integer root has p+3 or p+4 bits, then a sticky bit
         (let* ((m (ieee-sig we wm a)) (e (ieee-exp we wm a))
                (sh (- (* 2 (+ wm 1)) -6 (integer-length m))))
           (when (oddp (- e sh)) (setq sh (+ sh 1)))
           (let* ((x (ash m sh)) (r (isqrt x)) (rem (- x (* r r))))
             (ieee-round we wm rm 0 (- (floor (- e sh) 2) 1) (logior (ash r 1) (b2i (/= rem 0))) out))))))

(defun ieee-fma (we wm rm a b c out)
  "A * B + C with one rounding. Infinity times zero plus a quiet NaN does
   not signal invalid (IEEE 754-2019, 7.2 c, leaves it to the
   implementation; x86 does not)"
  (let ((sp (logxor (ieee-sign we wm a) (ieee-sign we wm b))))
    (cond ((or (ieee-nan-p we wm a) (ieee-nan-p we wm b) (ieee-nan-p we wm c))
           (ieee-result we wm out (ieee-dnan we wm)
                        (logior (ieee-snan-flags we wm a b) (ieee-snan-flags we wm c c))))
          ((and (or (ieee-inf-p we wm a) (ieee-inf-p we wm b))
                (or (ieee-zero-p we wm a) (ieee-zero-p we wm b)))
           (ieee-result we wm out (ieee-dnan we wm) +fflag-invalid+))
          ((or (ieee-inf-p we wm a) (ieee-inf-p we wm b))
           (if (and (ieee-inf-p we wm c) (/= (ieee-sign we wm c) sp))
               (ieee-result we wm out (ieee-dnan we wm) +fflag-invalid+)
               (ieee-result we wm out (ieee-inf we wm sp) 0)))
          ((ieee-inf-p we wm c) (ieee-result we wm out c 0))
          (t (ieee-add-parts we wm rm sp (+ (ieee-exp we wm a) (ieee-exp we wm b))
                             (* (ieee-sig we wm a) (ieee-sig we wm b))
                             (ieee-sign we wm c) (ieee-exp we wm c) (ieee-sig we wm c) out)))))

(defun ieee-rem (we wm a b out)
  "the IEEE remainder A - n*B, n the integer nearest A/B (ties to even): exact"
  (cond ((or (ieee-nan-p we wm a) (ieee-nan-p we wm b))
         (ieee-result we wm out (ieee-dnan we wm) (ieee-snan-flags we wm a b)))
        ((or (ieee-inf-p we wm a) (ieee-zero-p we wm b))
         (ieee-result we wm out (ieee-dnan we wm) +fflag-invalid+))
        ((or (ieee-inf-p we wm b) (ieee-zero-p we wm a)) (ieee-result we wm out a 0))
        (t
         (let* ((ma (ieee-sig we wm a)) (ea (ieee-exp we wm a))
                (mb (ieee-sig we wm b)) (eb (ieee-exp we wm b))
                (sa (ieee-sign we wm a)))
           (if (> eb (+ ea wm 2))
               (ieee-result we wm out a 0)                    ; |A| < |B|/2: n = 0
               ;; A and B as integers in units of 2^e0; A mod B reduced 64 bits
               ;; at a time; q0 the last partial quotient (its bit 0 is n's)
               (let* ((e0 (min ea eb)) (bb (ash mb (- eb e0))) (r ma) (d (- ea e0)) (q0 0))
                 (loop while (> d 0)
                       do (let* ((k (min d 64)) (x (ash r k)))
                            (setq q0 (floor x bb) r (- x (* q0 bb)) d (- d k))))
                 (when (= (- ea e0) 0)
                   (setq q0 (floor r bb) r (- r (* q0 bb))))
                 ;; r in [0, B): the remainder of the nearest n is r or r - B
                 (let ((neg (if (or (> (* 2 r) bb) (and (= (* 2 r) bb) (oddp q0))) 1 0)))
                   (cond ((and (= neg 0) (= r 0)) (ieee-result we wm out (ieee-zero we wm sa) 0))
                         ((= neg 0) (ieee-round we wm 0 sa e0 r out))
                         (t (ieee-round we wm 0 (- 1 sa) e0 (- bb r) out))))))))))

(defun ieee-round-int (we wm rm a out)
  "A rounded to an integral value in the mode RM (roundToIntegral; the flags
   are roundToIntegralExact's: inexact when the value changed)"
  (cond ((ieee-nan-p we wm a) (ieee-result we wm out (ieee-dnan we wm) (ieee-snan-flags we wm a a)))
        ((or (ieee-inf-p we wm a) (ieee-zero-p we wm a) (>= (ieee-exp we wm a) 0)) (ieee-result we wm out a 0))
        (t
         (let* ((sign (ieee-sign we wm a)) (m (ieee-sig we wm a)) (k (- (ieee-exp we wm a)))
                (q (if (> k (+ wm 2)) 0 (ash m (- k))))
                (rbit (if (> k (+ wm 2)) 0 (bit-at m (- k 1))))
                (sticky (if (> k (+ wm 2)) 1 (b2i (/= (bit-field m 0 (- k 1)) 0))))
                (q2 (+ q (ieee-inc rm sign (bit-at q 0) rbit sticky)))
                (flags (if (= (logior rbit sticky) 0) 0 +fflag-inexact+)))
           (if (= q2 0)
               (ieee-result we wm out (ieee-zero we wm sign) flags)
               (ieee-result we wm out (ieee-round we wm rm sign 0 q2 0) flags))))))

;;; ---- conversions ------------------------------------------------------------------------

(defun ieee-cvt (we wm fe fm rm a out)
  "A, of the format (FE FM), in the format (WE WM)"
  (cond ((ieee-nan-p fe fm a) (ieee-result we wm out (ieee-dnan we wm) (ieee-snan-flags fe fm a a)))
        ((ieee-inf-p fe fm a) (ieee-result we wm out (ieee-inf we wm (ieee-sign fe fm a)) 0))
        ((ieee-zero-p fe fm a) (ieee-result we wm out (ieee-zero we wm (ieee-sign fe fm a)) 0))
        (t (ieee-round we wm rm (ieee-sign fe fm a) (ieee-exp fe fm a) (ieee-sig fe fm a) out))))

(defun ieee-from-int (we wm rm i out)
  "the integer I (signed as its type says) in the format"
  (if (= i 0)
      (ieee-result we wm out 0 0)
      (ieee-round we wm rm (b2i (< i 0)) 0 (abs i) out)))

(defun ieee-to-int (we wm rm a lo hi out)
  "A rounded to an integer in the mode RM and saturated to [LO, HI]; 0 for a
   NaN. The flags: invalid for a NaN, an infinity or a value outside
   [LO, HI], else inexact if A was not an integer. |LO|, |HI| < 2^126."
  (cond ((ieee-nan-p we wm a) (if (= out 0) 0 +fflag-invalid+))
        ((ieee-inf-p we wm a)
         (if (= out 0) (if (= (ieee-sign we wm a) 1) lo hi) +fflag-invalid+))
        (t
         (let* ((sign (ieee-sign we wm a)) (m (ieee-sig we wm a)) (e (ieee-exp we wm a))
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

(defun ieee-order (we wm x)
  "an integer in the order of the non-NaN values X, -0 below +0"
  (if (= (ieee-sign we wm x) 1) (- -1 (ieee-magnitude we wm x)) (ieee-magnitude we wm x)))

(defun ieee-cmp (we wm a b pred)
  "1 if A PRED B (0 =, 1 <, 2 <=, 3 unordered), else 0"
  (if (or (ieee-nan-p we wm a) (ieee-nan-p we wm b))
      (b2i (= pred 3))
      (let ((x (if (ieee-zero-p we wm a) 0 (ieee-order we wm a)))
            (y (if (ieee-zero-p we wm b) 0 (ieee-order we wm b))))
        (case pred
          (0 (b2i (= x y)))
          (1 (b2i (< x y)))
          (2 (b2i (<= x y)))
          (t 0)))))

(defun ieee-minmax (we wm a b max num out)
  "IEEE 754-2019 minimum (MAX 0) or maximum (MAX 1), NaN-propagating
   (NUM 0), or IEEE 754-2008 minNum/maxNum (NUM 1): a quiet NaN gives the
   other operand, a signaling one a NaN. -0 is below +0 in both."
  (cond ((and (= num 1) (not (ieee-snan-p we wm a)) (not (ieee-snan-p we wm b))
              (or (ieee-nan-p we wm a) (ieee-nan-p we wm b)) (not (and (ieee-nan-p we wm a) (ieee-nan-p we wm b))))
         (ieee-result we wm out (if (ieee-nan-p we wm a) b a) 0))
        ((or (ieee-nan-p we wm a) (ieee-nan-p we wm b))
         (ieee-result we wm out (ieee-dnan we wm) (ieee-snan-flags we wm a b)))
        (t (let ((lt (< (ieee-order we wm a) (ieee-order we wm b))))
             (ieee-result we wm out (if (= max 0) (if lt a b) (if lt b a)) 0)))))

;;; ---- the primitives ---------------------------------------------------------------------
;;;
;;; Operands and results are bit patterns. FMT is :f16, :bf16, :f32 or :f64;
;;; RM a rounding mode keyword or an expression giving its code. A primitive
;;; whose IEEE result is a NaN gives (fdefault-nan fmt). docs/float.md.

(defmacro define-ieee-primitive (name args doc ref &rest ref-args)
  "NAME, a primitive whose FMT and RM arguments resolve when it expands, as a
   call of the reference function REF on (WE WM [RM]) REF-ARGS (OUT 0)"
  `(defmacro ,name ,args
     ,doc
     (destructuring-bind (we wm) (float-format fmt)
       (list* ',ref we wm ,@(if (member 'rm args) '((rounding-form rm))) (list ,@ref-args 0)))))

(define-ieee-primitive fadd (fmt rm a b) "A + B, correctly rounded" ieee-add a b)
(define-ieee-primitive fsub (fmt rm a b) "A - B, correctly rounded" ieee-sub a b)
(define-ieee-primitive fmul (fmt rm a b) "A * B, correctly rounded" ieee-mul a b)
(define-ieee-primitive fdiv (fmt rm a b) "A / B, correctly rounded" ieee-div a b)
(define-ieee-primitive fsqrt (fmt rm a) "the square root of A, correctly rounded" ieee-sqrt a)
(define-ieee-primitive ffma (fmt rm a b c) "A * B + C with one rounding (fusedMultiplyAdd)" ieee-fma a b c)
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

(defmacro fcvt (to-fmt from-fmt rm a)
  "A, a FROM-FMT value, converted to TO-FMT in RM"
  (destructuring-bind (we wm) (float-format to-fmt)
    (destructuring-bind (fe fm) (float-format from-fmt)
      `(ieee-cvt ,we ,wm ,fe ,fm ,(rounding-form rm) ,a 0))))

;; the quiet comparisons: 1 or 0
(defmacro feq (fmt a b) "1 if A = B" `(ieee-cmp ,@(float-format fmt) ,a ,b 0))
(defmacro flt (fmt a b) "1 if A < B" `(ieee-cmp ,@(float-format fmt) ,a ,b 1))
(defmacro fle (fmt a b) "1 if A <= B" `(ieee-cmp ,@(float-format fmt) ,a ,b 2))
(defmacro funord (fmt a b) "1 if A or B is a NaN" `(ieee-cmp ,@(float-format fmt) ,a ,b 3))

(defmacro fcmp-signals (fmt pred a b)
  "1 if the signaling form of the comparison PRED (:eq :lt :le :unord) raises
   invalid on A and B: when either is a NaN"
  (unless (member pred '(:eq :lt :le :unord)) (error "~S is not a comparison" pred))
  (destructuring-bind (we wm) (float-format fmt)
    `(b2i (or (ieee-nan-p ,we ,wm ,a) (ieee-nan-p ,we ,wm ,b)))))

;; sign-bit operations: exact, no exceptions, NaNs included. They expand to
;; the core bit vocabulary with the format's sign mask (a constant), so isel's
;; matcher and the prover see the bit operation (PowerPC's fneg is x86's XOR
;; with the mask)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun float-sign-mask (fmt) (ash 1 (reduce #'+ (float-format fmt))))
  (defun float-magnitude-mask (fmt) (1- (float-sign-mask fmt))))
(defmacro fneg (fmt a) `(logxor ,a ,(float-sign-mask fmt)))
(defmacro fabs (fmt a) `(logand ,a ,(float-magnitude-mask fmt)))
(defmacro fcopysign (fmt a b)
  "A's magnitude with B's sign"
  `(logior (logand ,a ,(float-magnitude-mask fmt)) (logand ,b ,(float-sign-mask fmt))))

;; classification: booleans, and the sign bit
(defmacro fnan-p (fmt a) `(ieee-nan-p ,@(float-format fmt) ,a))
(defmacro fsnan-p (fmt a) `(ieee-snan-p ,@(float-format fmt) ,a))
(defmacro finf-p (fmt a) `(ieee-inf-p ,@(float-format fmt) ,a))
(defmacro fzero-p (fmt a) `(ieee-zero-p ,@(float-format fmt) ,a))
(defmacro fsubnormal-p (fmt a) `(ieee-subnormal-p ,@(float-format fmt) ,a))
(defmacro fsign (fmt a) `(bit-at ,a ,(reduce #'+ (float-format fmt))))  ; core's bit-at

(defmacro fquiet (fmt a) "the NaN A with its quiet bit set (payload kept)"
  `(logior ,a ,(ash 1 (1- (second (float-format fmt))))))
(defmacro fdefault-nan (fmt) "the kit's quiet NaN: sign 0, the quiet bit only"
  (apply #'ieee-dnan (float-format fmt)))

;; flush to zero, the non-IEEE rules some ISAs apply: a subnormal input read
;; as a zero of its sign (DAZ), a subnormal result written as one (FTZ)
(defmacro fdaz (fmt a)
  (let ((v (gensym "A")))
    `(let ((,v ,a))
       (if (fsubnormal-p ,fmt ,v) (logand ,v ,(ash 1 (reduce #'+ (float-format fmt)))) ,v))))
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
       (destructuring-bind (we wm) (float-format (first args))
         `(ieee-snan-flags ,we ,wm ,(second args) ,(third args))))
      ((fmin fmax fminnum fmaxnum fadd fsub fmul fdiv fsqrt ffma frem fround-int fcvt int-to-f fcvt-to-int)
       (append (butlast form) (list out)))
      (t (error "~S raises no IEEE exceptions the kit models" op)))))
