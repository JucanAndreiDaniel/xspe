;;;; adamw.lisp - verification of src/core/adamw.lisp:
;;;;   1. Exact decoupled AdamW step, bias corrections, schedules, and L2 gradient clipping
;;;;   2. Linear regression, Huber robustness against outliers, ridge/weight-decay shrinkage
;;;;   3. Polynomial regression (monomial coefficient recovery)
;;;;   4. Nonlinear optimization (Rosenbrock + exponential decay, analytic and FD gradients)
;;;;   5. COST-FIT-PRICE-compatible term fitting + static-subset runtime kernel parity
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
    ;; 1. Exact decoupled AdamW update, bias corrections, clipping & schedules
    ;; ========================================================================
    ;; With grad = 0 and wd > 0, decoupled AdamW shrinks w by (1 - lr*wd) while
    ;; keeping first/second moments strictly zero (unlike coupled L2 penalty).
    (let* ((opt (adamw-make-opt '(10.0d0 -4.0d0) :lr 0.1d0 :wd 0.5d0 :beta1 0.9d0 :beta2 0.999d0)))
      (adamw-step opt '(0.0d0 0.0d0))
      (let ((p (adamw-opt-params opt))
            (m (adamw-opt-m opt))
            (v (adamw-opt-v opt)))
        (check "decoupled-wd-w0" (near (aref p 0) 9.5d0 1.0d-12) (aref p 0))
        (check "decoupled-wd-w1" (near (aref p 1) -3.8d0 1.0d-12) (aref p 1))
        (check "decoupled-wd-m-zero" (and (near (aref m 0) 0.0d0 1.0d-15)
                                          (near (aref m 1) 0.0d0 1.0d-15)))
        (check "decoupled-wd-v-zero" (and (near (aref v 0) 0.0d0 1.0d-15)
                                          (near (aref v 1) 0.0d0 1.0d-15)))))

    ;; Step 1 exact formula with non-zero gradient:
    ;; g = 2.0, b1 = 0.9, b2 = 0.999, eps = 1e-8, lr = 0.1, wd = 0.2, w0 = 5.0
    ;; m1 = 0.2 -> mhat = 2.0; v1 = 0.004 -> vhat = 4.0 -> sqrt(vhat) = 2.0
    ;; w1 = 5.0 * (1 - 0.02) - 0.1 * 2.0 / (2.0 + 1e-8) = 4.9 - 0.1 = 4.8
    (let ((opt (adamw-make-opt '(5.0d0) :lr 0.1d0 :wd 0.2d0 :beta1 0.9d0 :beta2 0.999d0 :eps 1.0d-8)))
      (adamw-step opt '(2.0d0))
      (check "exact-step1" (near (aref (adamw-opt-params opt) 0) 4.8d0 1.0d-8)
             (aref (adamw-opt-params opt) 0)))

    ;; Gradient clipping caps L2 norm while preserving direction
    (let ((st (make-adamw-state)))
      (adamw-rt-init st 2 0.1d0 0.9d0 0.999d0 1.0d-8 0.0d0 1.0d0)
      (setf (aref (aw-grad st) 0) 3.0d0
            (aref (aw-grad st) 1) 4.0d0)
      (let ((pre (adamw-rt-clip-grad st)))
        (check "clip-pre-norm" (near pre 5.0d0 1.0d-12) pre)
        (check "clip-post-g0" (near (aref (aw-grad st) 0) 0.6d0 1.0d-12))
        (check "clip-post-g1" (near (aref (aw-grad st) 1) 0.8d0 1.0d-12))))

    ;; Learning rate schedules (const, linear, cosine, warmup-cosine)
    (check "sched-const" (near (adamw-rt-lr-schedule 0.1d0 0.01d0 50 100 +adamw-sched-const+) 0.1d0 1.0d-12))
    (check "sched-linear-mid" (near (adamw-rt-lr-schedule 0.1d0 0.0d0 50 101 +adamw-sched-linear+) 0.05d0 1.0d-12))
    (check "sched-cosine-start" (near (adamw-rt-lr-schedule 0.1d0 0.01d0 0 101 +adamw-sched-cosine+) 0.1d0 1.0d-12))
    (check "sched-cosine-mid" (near (adamw-rt-lr-schedule 0.1d0 0.01d0 50 101 +adamw-sched-cosine+) 0.055d0 1.0d-12))
    (check "sched-cosine-end" (near (adamw-rt-lr-schedule 0.1d0 0.01d0 100 101 +adamw-sched-cosine+) 0.01d0 1.0d-12))
    (check "sched-warmup-start" (< (adamw-rt-lr-schedule 0.1d0 0.0d0 0 100 +adamw-sched-warmup-cosine+) 0.02d0))
    (format t "step-and-sched: ok~%")

    ;; ========================================================================
    ;; 2. Linear regression, Huber robustness, and decoupled weight decay
    ;; ========================================================================
    ;; True model: y = 2.5 - 1.75*x0 + 0.8*x1 + 3.2*x2
    (let ((xs nil) (ys nil))
      (loop for i from 1 to 25 do
        (let* ((x0 (float (- i 13) 1.0d0))
               (x1 (* 0.5d0 (float (mod (* i 7) 11) 1.0d0)))
               (x2 (* 0.25d0 (float (- (mod (* i 5) 9) 4) 1.0d0)))
               (y (+ 2.5d0 (* -1.75d0 x0) (* 0.8d0 x1) (* 3.2d0 x2))))
          (push (list x0 x1 x2) xs)
          (push y ys)))
      (let* ((fit (adamw-fit-linear (nreverse xs) (nreverse ys) :lr 0.1d0 :steps 2500))
             (w (getf fit :weights))
             (b (getf fit :intercept)))
        (check "lin-mse" (< (getf fit :mse) 1.0d-8) (getf fit :mse))
        (check "lin-r2" (> (getf fit :r2) 0.999999d0) (getf fit :r2))
        (check "lin-b" (near b 2.5d0 1.0d-3) b)
        (check "lin-w0" (near (aref w 0) -1.75d0 1.0d-3) (aref w 0))
        (check "lin-w1" (near (aref w 1) 0.8d0 1.0d-3) (aref w 1))
        (check "lin-w2" (near (aref w 2) 3.2d0 1.0d-3) (aref w 2))))

    ;; Huber regression with a severe outlier: true y = 1 + 2*x, one corrupted point +80
    (let ((xs nil) (ys nil))
      (loop for i from -6 to 6 do
        (let ((x (float i 1.0d0)))
          (push (list x) xs)
          (push (if (= i 6) (+ 1.0d0 (* 2.0d0 x) 80.0d0) (+ 1.0d0 (* 2.0d0 x))) ys)))
      (setq xs (nreverse xs) ys (nreverse ys))
      (let* ((fit-l2 (adamw-fit-linear xs ys :loss :l2 :lr 0.1d0 :steps 2000))
             (fit-hb (adamw-fit-linear xs ys :loss :huber :huber-delta 0.5d0 :lr 0.1d0 :steps 3000))
             (err-l2 (abs (- (aref (getf fit-l2 :weights) 0) 2.0d0)))
             (err-hb (abs (- (aref (getf fit-hb :weights) 0) 2.0d0))))
        (check "huber-beats-l2-outlier" (< err-hb (* 0.25d0 err-l2)) (list err-hb err-l2))
        (check "huber-recovers-slope" (< err-hb 0.15d0) err-hb)))

    ;; Decoupled weight decay shrinks norm compared to unregularized fit
    (let ((xs '((1.0d0) (2.0d0) (3.0d0) (4.0d0) (5.0d0)))
          (ys '(5.0d0 9.0d0 13.0d0 17.0d0 21.0d0)))
      (let* ((f0 (adamw-fit-linear xs ys :wd 0.0d0 :normalize nil :lr 0.05d0 :steps 1500))
             (f1 (adamw-fit-linear xs ys :wd 0.5d0 :normalize nil :lr 0.05d0 :steps 1500))
             (w0 (abs (aref (getf f0 :weights) 0)))
             (w1 (abs (aref (getf f1 :weights) 0))))
        (check "wd-shrinks-weight" (< w1 (* 0.95d0 w0)) (list w0 w1))))
    (format t "linear-huber-wd: ok~%")

    ;; ========================================================================
    ;; 3. Polynomial regression: y = 1.5 - 2.0*x + 0.75*x^2 - 0.25*x^3
    ;; ========================================================================
    (let ((xs nil) (ys nil))
      (loop for i from -10 to 10 do
        (let* ((x (* 0.4d0 (float i 1.0d0)))
               (y (+ 1.5d0 (* -2.0d0 x) (* 0.75d0 x x) (* -0.25d0 x x x))))
          (push x xs)
          (push y ys)))
      (let* ((fit (adamw-fit-poly (nreverse xs) (nreverse ys) 3 :lr 0.1d0 :steps 4000))
             (c (getf fit :coeffs)))
        (check "poly-mse" (< (getf fit :mse) 1.0d-7) (getf fit :mse))
        (check "poly-c0" (near (aref c 0) 1.5d0 1.0d-3) (aref c 0))
        (check "poly-c1" (near (aref c 1) -2.0d0 1.0d-3) (aref c 1))
        (check "poly-c2" (near (aref c 2) 0.75d0 1.0d-3) (aref c 2))
        (check "poly-c3" (near (aref c 3) -0.25d0 1.0d-3) (aref c 3))))
    (format t "poly: ok~%")

    ;; ========================================================================
    ;; 4. Nonlinear optimization: Rosenbrock + exponential model
    ;; ========================================================================
    ;; Rosenbrock: f(x, y) = (1 - x)^2 + 100*(y - x^2)^2, min at (1, 1)
    (let ((res (adamw-minimize
                '(-1.2d0 1.0d0)
                (lambda (p)
                  (let* ((x (aref p 0))
                         (y (aref p 1))
                         (t1 (- 1.0d0 x))
                         (t2 (- y (* x x)))
                         (loss (+ (* t1 t1) (* 100.0d0 t2 t2)))
                         (g (make-array 2 :element-type 'double-float :initial-element 0.0d0)))
                    (setf (aref g 0) (+ (* -2.0d0 t1) (* -400.0d0 x t2))
                          (aref g 1) (* 200.0d0 t2))
                    (values loss g)))
                :lr 0.05d0 :steps 6000 :schedule :cosine :min-lr 1.0d-4 :tol 1.0d-10)))
      (let ((p (getf res :params)))
        (check "rosenbrock-loss" (< (getf res :loss) 1.0d-6) (getf res :loss))
        (check "rosenbrock-x" (near (aref p 0) 1.0d0 2.0d-3) (aref p 0))
        (check "rosenbrock-y" (near (aref p 1) 1.0d0 4.0d-3) (aref p 1))))

    ;; Exponential decay: y = 4.0 * exp(-0.5 * x) + 1.2 (automatic FD gradients!)
    (let ((xs nil) (ys nil))
      (dotimes (i 20)
        (let ((x (* 0.3d0 (float i 1.0d0))))
          (push x xs)
          (push (+ (* 4.0d0 (exp (* -0.5d0 x))) 1.2d0) ys)))
      (let* ((fit (adamw-fit-nonlinear
                   '(1.0d0 0.1d0 0.0d0)
                   (lambda (p x) (+ (* (aref p 0) (exp (* (- (aref p 1)) x))) (aref p 2)))
                   (nreverse xs) (nreverse ys)
                   :lr 0.05d0 :steps 3000 :schedule :cosine :min-lr 1.0d-4))
             (p (getf fit :params)))
        (check "exp-mse" (< (getf fit :mse) 1.0d-7) (getf fit :mse))
        (check "exp-a" (near (aref p 0) 4.0d0 2.0d-3) (aref p 0))
        (check "exp-b" (near (aref p 1) 0.5d0 2.0d-3) (aref p 1))
        (check "exp-c" (near (aref p 2) 1.2d0 2.0d-3) (aref p 2))))
    (format t "nonlinear: ok~%")

    ;; ========================================================================
    ;; 5. COST-FIT-PRICE bridge + static-subset runtime kernel parity
    ;; ========================================================================
    (let* ((samples (list (cons '(:bytes 0 :draws 1) 120.0d0)
                          (cons '(:bytes 1000 :draws 1) 122.5d0)
                          (cons '(:bytes 4000 :draws 1) 130.0d0)
                          (cons '(:bytes 1000 :draws 5) 182.5d0)
                          (cons '(:bytes 8000 :draws 3) 170.0d0)
                          (cons '(:bytes 2000 :draws 10) 260.0d0)))
           (cfit (adamw-fit-cost-terms samples '(:bytes :draws) :loss :l2 :lr 0.1d0 :steps 3000))
           (pred (cost-fit-price cfit '(:bytes 4000 :draws 4))))
      ;; True formula: 105 + 0.0025*bytes + 15*draws -> at (4000, 4): 105 + 10 + 60 = 175
      (check "cost-terms-price" (near pred 175.0d0 0.05d0) pred))

    ;; Parity between static-subset ADAMW-RT-STEP and compile-time ADAMW-STEP
    (let ((st (make-adamw-state))
          (opt (adamw-make-opt '(1.5d0 -2.5d0 0.25d0) :lr 0.05d0 :wd 0.1d0 :clip-norm 5.0d0)))
      (adamw-rt-init st 3 0.05d0 0.9d0 0.999d0 1.0d-8 0.1d0 5.0d0)
      (setf (aref (aw-params st) 0) 1.5d0
            (aref (aw-params st) 1) -2.5d0
            (aref (aw-params st) 2) 0.25d0)
      (dotimes (k 5)
        (let ((g0 (+ 0.3d0 (* 0.2d0 k)))
              (g1 (- -1.1d0 (* 0.15d0 k)))
              (g2 (* 0.5d0 (- k 2))))
          (setf (aref (aw-grad st) 0) g0
                (aref (aw-grad st) 1) g1
                (aref (aw-grad st) 2) g2)
          (adamw-rt-step st 0.05d0)
          (adamw-step opt (list g0 g1 g2) :lr 0.05d0)))
      (dotimes (j 3)
        (check (format nil "rt-parity-p~D" j)
               (near (aref (aw-params st) j) (aref (adamw-opt-params opt) j) 1.0d-12)
               (list (aref (aw-params st) j) (aref (adamw-opt-params opt) j)))))
    (format t "bridge-and-rt: ok~%")

    (format t "core_adamw failures: ~D~%" failures)
    (when (> failures 0) (error "core_adamw failed"))))
