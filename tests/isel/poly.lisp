;; Prover extensions (tools/ctil/src/poly.c, src/isel/poly.lisp,
;; tools/ctil/src/sat.c:%AIG-UDIVREM, src/isel/prove.lisp:BV-DIVREM):
;; 1. C %POLY-IDENTITY-INFO vs Common Lisp reference on 60 polynomial pairs.
;; 2. Wide 64-bit nonlinear identities proved via PROVE-SAME with *PROVE-BUDGET* = 1
;;    (algebraic fast path), plus falling-factorial proofs and UNDEFINED totality guard.
;; 3. Restoring division bit-blaster (TRUNCATE, REM, FLOOR, MOD): differential check
;;    against CL on 40 signed/unsigned pairs, Euclidean identities, magic-constant
;;    divisions, and guarded PPU DIVWU semantics.
(in-package :isel)
(setq *print-pretty* nil)

(defvar *p3-seed* 6161)
(defun p3-rnd (n)
  (setq *p3-seed* (mod (+ (* *p3-seed* 1103515245) 12345) 2147483648))
  (mod (ash *p3-seed* -8) n))

;; 1. Differential test: C %POLY-IDENTITY-INFO vs Common Lisp reference
(let ((cases 0) (diffs 0))
  (dolist (w '(8 16 32 64))
    (let* ((hi (ash 1 (1- w)))
           (pairs (list
                   ;; Identical polynomials
                   (list '(:mul (:add (:var 0) (:var 1)) (:add (:var 0) (:var 1)))
                         '(:add (:add (:mul (:var 0) (:var 0)) (:mul 2 (:mul (:var 0) (:var 1))))
                                (:mul (:var 1) (:var 1))))
                   (list '(:mul (:add (:var 0) (:var 1)) (:sub (:var 0) (:var 1)))
                         '(:sub (:mul (:var 0) (:var 0)) (:mul (:var 1) (:var 1))))
                   (list '(:add (:add (:not (:var 0)) (:var 1)) 1)
                         '(:sub (:var 1) (:var 0)))
                   (list '(:mul (:not (:var 0)) (:not (:var 1)))
                         '(:add (:add (:add (:mul (:var 0) (:var 1)) (:var 0)) (:var 1)) 1))
                   (list '(:add (:shl (:var 0) 2) (:var 0))
                         '(:mul (:var 0) 5))
                   ;; Falling-factorial zero polynomial: 2^(w-1) * (x^2 + x) == 0 mod 2^w
                   (list `(:mul ,hi (:add (:mul (:var 0) (:var 0)) (:var 0))) 0)
                   (list `(:mul ,hi (:sub (:mul (:var 0) (:var 0)) (:var 0))) 0)
                   ;; Non-identities
                   (list `(:mul ,(ash hi -1) (:add (:mul (:var 0) (:var 0)) (:var 0))) 0)
                   (list '(:add (:var 0) 1) '(:var 0))
                   (list '(:mul (:var 0) (:var 1)) '(:add (:var 0) (:var 1))))))
      (dolist (p pairs)
        (incf cases)
        (let ((cr #+ctil (%poly-identity-info (first p) (second p) w)
                  #-ctil (poly-lisp-identity-info (first p) (second p) w))
              (lr (poly-lisp-identity-info (first p) (second p) w)))
          (unless (equal cr lr) (incf diffs))))
      ;; 5 random pairs per width
      (dotimes (k 5)
        (declare (ignore k))
        (incf cases)
        (let* ((c1 (p3-rnd 16)) (c2 (p3-rnd 16))
               (e1 `(:add (:mul ,c1 (:var 0)) (:mul ,c2 (:var 1))))
               (e2 (if (= (p3-rnd 2) 0)
                       `(:add (:mul ,c2 (:var 1)) (:mul ,c1 (:var 0)))
                       `(:add (:mul ,(1+ c1) (:var 0)) (:mul ,c2 (:var 1)))))
               (cr #+ctil (%poly-identity-info e1 e2 w)
                   #-ctil (poly-lisp-identity-info e1 e2 w))
               (lr (poly-lisp-identity-info e1 e2 w)))
          (unless (equal cr lr) (incf diffs))))))
  (format t "poly diff (C vs Lisp): ~D cases, ~D diffs~%" cases diffs))

;; 2. Wide 64-bit nonlinear identities via PROVE-SAME with *PROVE-BUDGET* = 1
(setq *prove-poly-hits* 0)
(let ((*prove-budget* 1))
  (format t "64-bit (a+b)^2 expanded (budget 1): ~(~A~)~%"
          (car (prove-same '(wrap 64 (* (+ (:reg a) (:reg b)) (+ (:reg a) (:reg b))))
                           '(wrap 64 (+ (* (:reg a) (:reg a)) (* 2 (:reg a) (:reg b)) (* (:reg b) (:reg b)))))))
  (format t "64-bit (a+b)(a-b) = a^2-b^2 (budget 1): ~(~A~)~%"
          (car (prove-same '(wrap 64 (* (+ (:reg a) (:reg b)) (- (:reg a) (:reg b))))
                           '(wrap 64 (- (* (:reg a) (:reg a)) (* (:reg b) (:reg b)))))))
  (format t "64-bit 2^63*(a^2+a) = 0 falling-factorial (budget 1): ~(~A~)~%"
          (car (prove-same '(wrap 64 (* (ash 1 63) (+ (* (:reg a) (:reg a)) (:reg a)))) 0)))
  (format t "64-bit let-bound poly (budget 1): ~(~A~)~%"
          (car (prove-same '(wrap 64 (let ((t1 (* (:reg a) (:reg b)))) (+ t1 t1 (:reg c))))
                           '(wrap 64 (+ (:reg c) (* 2 (:reg b) (:reg a)))))))
  (format t "poly fast-path hits: ~D~%" *prove-poly-hits*))

;; Soundness guards: false falling-factorial & UNDEFINED must NOT be proved
(format t "64-bit 2^62*(a^2+a) = 0 (false): ~(~A~)~%"
        (car (prove-same '(wrap 64 (* (ash 1 62) (+ (* (:reg a) (:reg a)) (:reg a)))) 0)))
(format t "undefined - undefined = 0 (false): ~(~A~)~%"
        (car (prove-same '(wrap 64 (- (undefined 64) (undefined 64))) 0)))

;; 3. Restoring division bit-blaster (TRUNCATE, REM, FLOOR, MOD) vs CL
(let ((ok 0) (total 0))
  (dotimes (k 40)
    (let* ((raw-a (- (p3-rnd 512) 256))
           (raw-b (let ((v (- (p3-rnd 63) 31))) (if (= v 0) 7 v)))
           (a (cond ((= k 0) -128) ((= k 1) 127) ((= k 2) -1) (t raw-a)))
           (b (cond ((= k 0) -1)   ((= k 1) 3)   ((= k 2) 3)  (t raw-b)))
           (ua (ldb (byte 16 0) a))
           (ub (ldb (byte 16 0) b))
           (fields '((x . 16) (y . 16)))
           (pin `(and (= x ,ua) (= y ,ub))))
      (dolist (op '(truncate rem floor mod))
        (incf total)
        (let* ((expr `(,op (sext 16 x) (sext 16 y)))
               (want (funcall op a b))
               (r1 (prove-same expr want :fields fields :assume pin))
               (r2 (prove-same expr (1+ want) :fields fields :assume pin)))
          (when (and (eq (car r1) :proved) (eq (car r2) :refuted))
            (incf ok))))))
  (format t "divrem vs CL: ~D of ~D checks agree~%" ok total))

;; Symbolic division identities proved for ALL inputs (with b != 0)
(format t "euclidean truncate/rem (signed 8-bit): ~(~A~)~%"
        (car (prove-same '(sext 8 x)
                         '(+ (* (sext 8 y) (truncate (sext 8 x) (sext 8 y)))
                             (rem (sext 8 x) (sext 8 y)))
                         :fields '((x . 8) (y . 8)) :assume '(/= (sext 8 y) 0))))
(format t "euclidean floor/mod (signed 8-bit): ~(~A~)~%"
        (car (prove-same '(sext 8 x)
                         '(+ (* (sext 8 y) (floor (sext 8 x) (sext 8 y)))
                             (mod (sext 8 x) (sext 8 y)))
                         :fields '((x . 8) (y . 8)) :assume '(/= (sext 8 y) 0))))
(format t "magic udiv16 by 3: ~(~A~)~%"
        (car (prove-same '(truncate x 3) '(ash (* x 43691) -17)
                         :fields '((x . 16)))))
(format t "magic udiv16 by 10: ~(~A~)~%"
        (car (prove-same '(truncate x 10) '(ash (* x 52429) -19)
                         :fields '((x . 16)))))
(format t "guarded divwu16 exact: ~(~A~)~%"
        (car (prove-same '(if (= y 0) 0 (truncate x y))
                         '(if (= y 0) 0 (floor x y))
                         :fields '((x . 16) (y . 16)))))
(format t "guarded divwu16 off-by-1 (false): ~(~A~)~%"
        (car (prove-same '(if (= y 0) 0 (truncate x y))
                         '(if (= y 0) 0 (+ (truncate x y) 1))
                         :fields '((x . 16) (y . 16)))))
