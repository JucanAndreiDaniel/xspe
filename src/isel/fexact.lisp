;;;; fexact.lisp - float identities that hold where IEEE 754 says a rounding cannot happen.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/meta.md, "Floats: derivation": a float rule is proved by identity
;;;; of operations or as an exact case, with the IEEE argument written down
;;;; with it; IEEE operations are not bit-blasted at build time (ucas's
;;;; fpsat gives up on the binary64 product below, 44652 AIG nodes past its
;;;; budget). Two such rules, for a guest whose single-precision values are
;;;; computed in binary64 (the SPU: src/isa/spu/float.lisp, a single
;;;; widened exactly, the operation rounded toward zero, then truncated):
;;;;
;;;;  - FEXACT-PRODUCT: (fmul :f64 RM a b) is (fmul :f64 :rne a b) in every
;;;;    mode when the product is exact: each operand's significand has at
;;;;    most 53 - k bits where the other's has k (trailing zero fraction
;;;;    bits, DOUBLE-FACTS), and its exponents keep the product between the
;;;;    smallest normal and the largest finite value. Then the exact product
;;;;    is a binary64 number, which every rounding mode returns.
;;;;  - FEXACT-SUM: (fadd :f64 RM a b), RM :rtz, :rup or :rdn, is the sum s
;;;;    rounded to nearest even moved one unit toward the exact sum when
;;;;    TwoSum's error e (Knuth; Moller) says it lies that way: rtz when e
;;;;    has the sign opposite to s, rup when e > 0, rdn when e < 0 (P2's
;;;;    fdir rule, ctilrt.h). TwoSum's e is the exact a + b - s when no
;;;;    operation overflows, so the operands' exponents must keep |a| + |b|
;;;;    under the largest finite value; an exact zero sum keeps s (rdn's -0
;;;;    of x + -x aside: that rule leaves rdn out); a sum of binary64 values
;;;;    is a multiple of the smallest subnormal, so s is 0 only when the
;;;;    exact sum is.
;;;;
;;;; Each is offered as another spelling (FEXACT-ALTERNATIVES) only where
;;;; DOUBLE-FACTS shows its condition; tests/isel/fexact.lisp checks both
;;;; on sampled operands in every mode against the reference, and that the
;;;; conditions are needed.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(double-facts fexact-product fexact-sum fexact-alternatives))

  (defun low-zero-bits (x)
    "how many low bits of the integer X are known to be 0"
    (cond ((integerp x) (if (= x 0) 64 (loop for k from 0 until (logbitp k x) finally (return k))))
          ((atom x) 0)
          ((and (eq (car x) 'ash) (integerp (third x)) (> (third x) 0))
           (+ (third x) (low-zero-bits (second x))))
          ((member (car x) '(logior logxor)) (reduce #'min (mapcar #'low-zero-bits (cdr x))))
          ((eq (car x) 'logand) (reduce #'max (mapcar #'low-zero-bits (cdr x))))
          ((and (eq (car x) 'if) (= (length x) 4)) (min (low-zero-bits (third x)) (low-zero-bits (fourth x))))
          (t 0)))

  (defvar *fexact-bindings* nil
    "alist: a LET variable -> its form, for facts of a value a LET names (the prover binds it)")

  (defvar *double-facts-memo* (make-hash-table :test 'eq)
    "an EQ table: an expression -> its DOUBLE-FACTS, while no LET binding is
     in effect (a cover asks for the same subexpressions again and again)")

  (defun double-facts (x)
    "-> the trailing zero fraction bits and the lowest and highest biased
     exponent of the binary64 bit pattern X where it is not a zero (both nil
     when it is always one), when X is built of a sign, an exponent and a
     fraction (or a choice of such); nil when not known"
    (if (and (consp x) (null *fexact-bindings*))
        (values-list (multiple-value-bind (hit found) (gethash x *double-facts-memo*)
                       (if found hit (setf (gethash x *double-facts-memo*) (multiple-value-list (double-facts-1 x))))))
        (double-facts-1 x)))

  (defun double-facts-1 (x)
    (cond ((integerp x)
           (if (= (ldb (byte 63 0) x) 0)
               (values 52 nil nil)
               (values (min 52 (low-zero-bits x)) (ldb (byte 11 52) x) (ldb (byte 11 52) x))))
          ((and (consp x) (eq (car x) 'if) (= (length x) 4))
           (multiple-value-bind (za la ha) (double-facts (third x))
             (multiple-value-bind (zb lb hb) (double-facts (fourth x))
               (and za zb (values (min za zb)
                                  (if (and la lb) (min la lb) (or la lb))
                                  (if (and ha hb) (max ha hb) (or ha hb)))))))
          ((and (consp x) (eq (car x) 'logior))
           ;; disjoint terms: the sign at 63, the exponent at 52, the fraction below
           (let ((z 52) (lo 0) (hi 0))
             (dolist (term (cdr x) (values z lo hi))
               (let ((k (low-zero-bits term)))
                 (multiple-value-bind (l h) (const-range term)
                   (cond ((>= k 63) nil)                                ; the sign
                         ((and (= k 52) (consp term) (eq (car term) 'ash) (eql (third term) 52))
                          (multiple-value-bind (el eh) (const-range (second term))
                            (unless (and el (>= el 0) (< eh 2048)) (return nil))
                            (setq lo el hi eh)))
                         ((and l (>= l 0) (< h (ash 1 52))) (setq z (min z k)))
                         (t (return nil))))))))
          ((and (consp x) (eq (car x) 'ash) (eql (third x) 63)) (values 52 nil nil))
          ;; a sign changed: the same magnitude (fneg and fabs, or the forms they expand to)
          ((and (consp x) (member (car x) '(fneg fabs)) (eq (second x) :f64)) (double-facts (third x)))
          ((and (consp x) (member (car x) '(logxor logand)) (= (length x) 3)
                (let ((k (if (eq (car x) 'logxor) (ash 1 63) (1- (ash 1 63)))))
                  (or (eql (third x) k) (eql (second x) k))))
           (double-facts (if (integerp (second x)) (third x) (second x))))
          ;; an exact product (FEXACT-PRODUCT): significands of 53-za and 53-zb
          ;; bits make one of at most 106-za-zb, so za+zb-53 trailing zeros; the
          ;; biased exponent is ea+eb-1023, or one more when the product carries
          ((and (consp x) (eq (car x) 'fmul) (eq (second x) :f64) (fexact-product (fourth x) (fifth x)))
           (multiple-value-bind (za la ha) (double-facts (fourth x))
             (multiple-value-bind (zb lb hb) (double-facts (fifth x))
               (values (max 0 (- (+ za zb) 53)) (and la lb (+ la lb -1023)) (and ha hb (+ ha hb -1022))))))
          ;; a sum or a difference: below twice the larger magnitude, so at
          ;; most one exponent more (the largest such sum is representable,
          ;; no rounding passes it); it may cancel to anything smaller
          ((and (consp x) (member (car x) '(fadd fsub)) (eq (second x) :f64) (= (length x) 5))
           (multiple-value-bind (za la ha) (double-facts (fourth x))
             (declare (ignore la))
             (multiple-value-bind (zb lb hb) (double-facts (fifth x))
               (declare (ignore lb))
               (and za zb (if (or ha hb) (values 0 0 (1+ (max (or ha 0) (or hb 0)))) (values 52 nil nil))))))
          ;; a fused multiply-add of an exact product: that product's sum
          ((and (consp x) (eq (car x) 'ffma) (eq (second x) :f64) (= (length x) 6)
                (fexact-product (fourth x) (fifth x)))
           (double-facts `(fadd :f64 ,(third x) (fmul :f64 :rne ,(fourth x) ,(fifth x)) ,(sixth x))))
          ;; a value a LET names (the prover's bindings)
          ((and (symbolp x) x (assoc x *fexact-bindings*)) (double-facts (cdr (assoc x *fexact-bindings*))))
          (t nil)))

  (defparameter *f64-min-normal-exp* 1 "the lowest biased exponent of a normal binary64")
  (defparameter *f64-max-exp* 2046 "the highest biased exponent of a finite binary64")

  (defun fexact-product (a b)
    "is (fmul :f64 RM A B) exact, so the same in every mode (the header)?"
    (multiple-value-bind (za la ha) (double-facts a)
      (multiple-value-bind (zb lb hb) (double-facts b)
        (and za zb
             ;; the significands: 53 - za and 53 - zb bits, their product at most 53
             (<= (+ (- 53 za) (- 53 zb)) 53)
             ;; an operand always zero gives an exact zero; otherwise the
             ;; product's exponent (la + lb - 1023, one more for a carry) stays normal
             (or (null la) (null lb)
                 (and (>= (+ la lb -1023) *f64-min-normal-exp*)
                      (<= (+ ha hb -1023 1) *f64-max-exp*)))))))

  (defun fexact-sum (a b)
    "is (fadd :f64 RM A B) TwoSum's step of the nearest-even sum (the header):
     both operands far enough from the largest finite value that no step of
     TwoSum overflows"
    (multiple-value-bind (za la ha) (double-facts a)
      (declare (ignore za la))
      (multiple-value-bind (zb lb hb) (double-facts b)
        (declare (ignore zb lb))
        (and (or ha hb) (< (max (or ha 0) (or hb 0)) (- *f64-max-exp* 2))))))

  (defun fexact-step-sum (a b rm)
    "the sum of A and B in mode RM (:rtz :rup) from the nearest-even sum and
     TwoSum's error, in the core vocabulary"
    (let ((s `(fadd :f64 :rne ,a ,b)))
      (let* ((bb `(fsub :f64 :rne ,s ,a))
             (e `(fadd :f64 :rne (fsub :f64 :rne ,a (fsub :f64 :rne ,s ,bb)) (fsub :f64 :rne ,b ,bb)))
             (toward (ecase rm
                       ;; the exact sum below s in magnitude: e's sign opposite to s's
                       (:rtz `(and (not (fzero-p :f64 ,e)) (/= (fsign :f64 ,e) (fsign :f64 ,s))))
                       ;; above s: e > 0
                       (:rup `(and (not (fzero-p :f64 ,e)) (= (fsign :f64 ,e) 0))))))
        ;; one unit toward the exact sum: the bit pattern one less in
        ;; magnitude (rtz), one more toward +inf (rup: +1 on a positive s,
        ;; -1 on a negative one)
        (ecase rm
          (:rtz `(if ,toward (wrap 64 (- ,s 1)) ,s))
          (:rup `(if ,toward (if (= (fsign :f64 ,s) 0) (wrap 64 (+ ,s 1)) (wrap 64 (- ,s 1))) ,s))))))

  (defun fnonneg-finite-p (x)
    "is the binary64 pattern X known not negative and finite: a sign bit
     cleared ((wrap 63 d) of a d DOUBLE-FACTS shows finite) or a constant"
    (cond ((integerp x) (and (< x (ash 1 63)) (< (ldb (byte 11 52) x) 2047)))
          ((and (symbolp x) (constantp x) (integerp (symbol-value x))) (fnonneg-finite-p (symbol-value x)))
          ((and (consp x) (eq (car x) 'wrap) (eql (second x) 63))
           (multiple-value-bind (z lo hi) (double-facts (third x)) (declare (ignore lo)) (and z (or (null hi) (< hi 2047)))))
          (t nil)))

  (defun fbits-alternatives (expr)
    "the sign-bit spellings of float predicates on binary64 patterns
     (docs/meta.md's exact cases: sign-bit operations): a negation flips bit
     63 and an absolute value clears it, the sign is bit 63, a zero has no
     other bit set, and two patterns not negative and finite are ordered as
     the integers they are"
    (when (consp expr)
      (case (car expr)
        ;; the sign operations: the sign bit flipped, cleared (exact, NaNs included)
        (fneg (and (eq (second expr) :f64) (list `(logxor ,(third expr) ,(ash 1 63)))))
        (fabs (and (eq (second expr) :f64) (list `(logand ,(third expr) ,(1- (ash 1 63))))))
        (fsign (and (eq (second expr) :f64) (list `(ash ,(third expr) -63))))
        (fzero-p (and (eq (second expr) :f64) (list `(= (logand ,(third expr) ,(1- (ash 1 63))) 0))))
        (flt (and (eq (second expr) :f64) (fnonneg-finite-p (third expr)) (fnonneg-finite-p (fourth expr))
                  (list `(b2i (< ,(third expr) ,(fourth expr))))))
        (t nil))))

  (defun fexact-spell-test (test)
    "TEST with each float zero test, comparison and compared sign spelled by
     its bits (FBITS-ALTERNATIVES), a comparison's 1 or 0 read as the test;
     nil when none of them has such a spelling"
    (let ((changed nil))
      (labels ((spell (x)
                 (cond ((atom x) x)
                       ((member (car x) '(and or not))
                        (cons (car x) (mapcar #'spell (cdr x))))
                       ;; a comparison of signs: of the sign bits
                       ((and (member (car x) '(= /=)) (= (length x) 3)
                             (some (lambda (a) (and (consp a) (eq (car a) 'fsign))) (cdr x)))
                        (cons (car x) (mapcar (lambda (a) (let ((alt (and (consp a) (eq (car a) 'fsign)
                                                                          (first (fbits-alternatives a)))))
                                                            (if alt (progn (setq changed t) alt) a)))
                                              (cdr x))))
                       ((eq (car x) 'fzero-p)
                        (let ((alt (first (fbits-alternatives x))))
                          (if alt (progn (setq changed t) alt) x)))
                       ;; (= (flt ...) 1) and (= (flt ...) 0)
                       ((and (eq (car x) '=) (= (length x) 3) (member (third x) '(0 1))
                             (consp (second x)) (eq (car (second x)) 'flt))
                        (let ((alt (first (fbits-alternatives (second x)))))
                          (if (and alt (eq (car alt) 'b2i))
                              (progn (setq changed t) (if (eql (third x) 1) (second alt) `(not ,(second alt))))
                              x)))
                       (t x))))
        (let ((r (spell test))) (and changed r)))))

  (defun fexact-alternatives (expr)
    "other spellings of EXPR by the exact cases (the header), where their
     conditions hold"
    (or
     (fbits-alternatives expr)
     (when (and (consp expr) (= (length expr) 5) (eq (second expr) :f64) (keywordp (third expr))
               (not (eq (third expr) :rne)))
      (let ((rm (third expr)) (a (fourth expr)) (b (fifth expr)))
        (case (car expr)
          (fmul (and (fexact-product a b) (list `(fmul :f64 :rne ,a ,b))))
          (fadd (and (member rm '(:rtz :rup)) (fexact-sum a b) (list (fexact-step-sum a b rm))))
          ;; a difference is the sum of the negated subtrahend (exact)
          (fsub (list `(fadd :f64 ,rm ,a (fneg :f64 ,b))))
          (t nil))))
    ;; a fused multiply-add whose product is exact is the sum of that product,
    ;; rounded once (the same one rounding)
    (when (and (consp expr) (eq (car expr) 'ffma) (= (length expr) 6) (eq (second expr) :f64)
               (fexact-product (fourth expr) (fifth expr)))
      (list `(fadd :f64 ,(third expr) (fmul :f64 :rne ,(fourth expr) ,(fifth expr)) ,(sixth expr)))))))
