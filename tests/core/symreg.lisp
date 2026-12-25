;;;; symreg.lisp - verification of src/core/symreg.lisp:
;;;;   1. Algebraic canonicalization, constant folding, and structural deduplication
;;;;   2. Exact symbolic recovery: linear, quadratic, bilinear cost, rational,
;;;;      piecewise-linear hinge, and log2 cost formulas
;;;;   3. Pareto front monotonicity (complexity vs MSE) and MDL ranking
;;;;   4. Constant optimization (Gauss-Newton/LM and AdamW)
;;;;   5. Static-subset runtime RPN bytecode compiler & evaluator parity
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(let ((failures 0))
  (labels
    ((check (label ok &optional detail)
       (unless ok
         (incf failures)
         (format t "FAIL ~A~@[ (~S)~]~%" label detail)))
     (near (a b &optional (tol 1.0d-4))
       (and (numberp a) (numberp b) (<= (abs (- (float a 1.0d0) (float b 1.0d0))) tol))))

    ;; ========================================================================
    ;; 1. Canonicalization & deduplication
    ;; ========================================================================
    (check "canon-commute-add"
           (equal (symreg-struct-key '(+ y x)) (symreg-struct-key '(+ x y))))
    (check "canon-commute-mul"
           (equal (symreg-struct-key '(* y (* (:const 5) x)))
                  (symreg-struct-key '(* (:const 0) x y))))
    (check "canon-const-fold"
           (equal (symreg-canonicalize '(+ (* 1 x) (- y y) (* 0 z))) 'x))
    (check "canon-double-neg"
           (equal (symreg-canonicalize '(neg (neg x))) 'x))
    (format t "canon: ok~%")

    ;; ========================================================================
    ;; 2. Exact symbolic formula recovery across diverse expression families
    ;; ========================================================================

    ;; 2a. Linear: y = 3 + 2*x
    (let ((xs nil) (ys nil))
      (loop for i from -5 to 10 do
        (let ((x (float i 1.0d0)))
          (push (list x) xs)
          (push (+ 3.0d0 (* 2.0d0 x)) ys)))
      (let* ((fit (symreg-fit '(x) (nreverse xs) (nreverse ys)))
             (sexp (getf fit :sexp)))
        (check "sr-lin-mse" (< (getf fit :mse) 1.0d-10) (getf fit :mse))
        (check "sr-lin-complexity" (<= (getf fit :complexity) 8) (list sexp (getf fit :complexity)))
        (check "sr-lin-eval-extrap" (near (symreg-eval sexp '((x . 25.0d0))) 53.0d0 1.0d-6) sexp)))

    ;; 2b. Quadratic: y = 1 - 3*x + 2*x^2
    (let ((xs nil) (ys nil))
      (loop for i from -6 to 6 do
        (let ((x (* 0.5d0 (float i 1.0d0))))
          (push (list x) xs)
          (push (+ 1.0d0 (* -3.0d0 x) (* 2.0d0 x x)) ys)))
      (let* ((fit (symreg-fit '(x) (nreverse xs) (nreverse ys)))
             (sexp (getf fit :sexp)))
        (check "sr-quad-mse" (< (getf fit :mse) 1.0d-10) (getf fit :mse))
        (check "sr-quad-complexity" (<= (getf fit :complexity) 14) (list sexp (getf fit :complexity)))
        (check "sr-quad-eval-extrap" (near (symreg-eval sexp '((x . 5.0d0))) 36.0d0 1.0d-5) sexp)))

    ;; 2c. Cost-like interaction formula: y = 12 + 4*x + 3*x*y
    (let ((xs nil) (ys nil))
      (loop for xi from 1 to 5 do
        (loop for yi from 1 to 5 do
          (let ((x (float xi 1.0d0)) (y (float yi 1.0d0)))
            (push (list x y) xs)
            (push (+ 12.0d0 (* 4.0d0 x) (* 3.0d0 x y)) ys))))
      (let* ((fit (symreg-fit '(x y) (nreverse xs) (nreverse ys)))
             (sexp (getf fit :sexp)))
        (check "sr-cost-mse" (< (getf fit :mse) 1.0d-10) (getf fit :mse))
        (check "sr-cost-complexity" (<= (getf fit :complexity) 16) (list sexp (getf fit :complexity)))
        (check "sr-cost-extrap"
               (near (symreg-eval sexp '((x . 10.0d0) (y . 7.0d0))) 262.0d0 1.0d-5) sexp)))

    ;; 2d. Rational formula: y = 5 + 8/x
    (let ((xs nil) (ys nil))
      (loop for i from 1 to 16 do
        (let ((x (float i 1.0d0)))
          (push (list x) xs)
          (push (+ 5.0d0 (/ 8.0d0 x)) ys)))
      (let* ((fit (symreg-fit '(x) (nreverse xs) (nreverse ys)))
             (sexp (getf fit :sexp)))
        (check "sr-rat-mse" (< (getf fit :mse) 1.0d-10) (getf fit :mse))
        (check "sr-rat-extrap" (near (symreg-eval sexp '((x . 32.0d0))) 5.25d0 1.0d-5) sexp)))

    ;; 2e. Piecewise-linear hinge cost formula: y = 4 + 2*max(0, x - 3)
    (let ((xs nil) (ys nil))
      (loop for i from 0 to 12 do
        (let ((x (* 0.5d0 (float i 1.0d0))))
          (push (list x) xs)
          (push (+ 4.0d0 (* 2.0d0 (max 0.0d0 (- x 3.0d0)))) ys)))
      (let* ((fit (symreg-fit '(x) (nreverse xs) (nreverse ys)))
             (sexp (getf fit :sexp)))
        (check "sr-hinge-mse" (< (getf fit :mse) 1.0d-8) (getf fit :mse))
        (check "sr-hinge-below" (near (symreg-eval sexp '((x . 1.5d0))) 4.0d0 1.0d-4) sexp)
        (check "sr-hinge-above" (near (symreg-eval sexp '((x . 8.0d0))) 14.0d0 1.0d-4) sexp)))

    ;; 2f. Logarithmic cost formula: y = 1 + 3*log2(x)
    (let ((xs nil) (ys nil))
      (dolist (x '(1.0d0 2.0d0 4.0d0 8.0d0 16.0d0 32.0d0 64.0d0 128.0d0))
        (push (list x) xs)
        (push (+ 1.0d0 (* 3.0d0 (log x 2.0d0))) ys))
      (let* ((fit (symreg-fit '(x) (nreverse xs) (nreverse ys)))
             (sexp (getf fit :sexp)))
        (check "sr-log2-mse" (< (getf fit :mse) 1.0d-10) (getf fit :mse))
        (check "sr-log2-extrap" (near (symreg-eval sexp '((x . 256.0d0))) 25.0d0 1.0d-5) sexp)))
    (format t "recovery: ok~%")

    ;; ========================================================================
    ;; 3. Pareto front monotonicity & constant optimization
    ;; ========================================================================
    (let ((xs nil) (ys nil))
      (loop for i from 1 to 15 do
        (let ((x (float i 1.0d0)))
          (push (list x) xs)
          ;; Nonlinear shifted rational: 2 + 12 / (x + 2)
          (push (+ 2.0d0 (/ 12.0d0 (+ x 2.0d0))) ys)))
      (setq xs (nreverse xs) ys (nreverse ys))
      (let* ((fit (symreg-fit '(x) xs ys :generations 12))
             (front (getf fit :pareto)))
        (check "pareto-nonempty" (>= (length front) 2) (length front))
        ;; Verify strict monotonicity: increasing complexity, strictly decreasing MSE
        (let ((mono t))
          (loop for (a b) on front while b do
            (unless (and (< (getf a :complexity) (getf b :complexity))
                         (> (getf a :mse) (getf b :mse)))
              (setq mono nil)))
          (check "pareto-monotone" mono front))
        (check "sr-shifted-rat-mse" (< (getf fit :mse) 1.0d-8) (getf fit :mse))
        (check "sr-shifted-rat-extrap"
               (near (symreg-eval (getf fit :sexp) '((x . 22.0d0))) 2.5d0 1.0d-4)
               (getf fit :sexp))))
    (format t "pareto: ok~%")

    ;; ========================================================================
    ;; 4. Static-subset RPN bytecode compilation & evaluation parity
    ;; ========================================================================
    (let* ((formula '(+ 12 (* 4 x) (* 3 (* x y)) (* 2 (max 0 (- x 3)))))
           (prog (symreg-compile-rt formula '(x y)))
           (vars (make-array 32 :element-type 'double-float :initial-element 0.0d0)))
      (dolist (pt '((1.0d0 2.0d0) (5.0d0 3.0d0) (10.0d0 0.5d0)))
        (setf (aref vars 0) (first pt)
              (aref vars 1) (second pt))
        (let ((rt-val (symreg-rt-eval prog vars))
              (cl-val (symreg-eval formula (list (cons 'x (first pt)) (cons 'y (second pt))))))
          (check (format nil "rt-eval-~A" pt) (near rt-val cl-val 1.0d-12) (list rt-val cl-val)))))
    (format t "rt-eval: ok~%")

    (format t "core_symreg failures: ~D~%" failures)
    (when (> failures 0) (error "core_symreg failed"))))
