;;;; fitrt.lisp - Lowered C99 test for static-subset runtime fitting kernels:
;;;;   - adamw-state / adamw-rt-init / adamw-rt-step / adamw-rt-accum-residual
;;;;   - muon-state / muon-rt-init / muon-rt-newton-schulz / muon-rt-ortho-err / muon-rt-step
;;;;   - symreg-rt-prog / symreg-rt-eval (compiled at build time, evaluated in C99)
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defvar *rt-aw* (make-adamw-state))
(defvar *rt-mn* (make-muon-state))
(defvar *rt-sr* (symreg-compile-rt '(+ 12 (* 4 x) (* 3 (* x y))) '(x y)))
(defvar *rt-feat* (make-array 64 :element-type 'double-float :initial-element 0.0d0))
(defvar *rt-vars* (make-array 32 :element-type 'double-float :initial-element 0.0d0))
(declaim (type adamw-state *rt-aw*)
         (type muon-state *rt-mn*)
         (type symreg-rt-prog *rt-sr*)
         (type (simple-array double-float (64)) *rt-feat*)
         (type (simple-array double-float (32)) *rt-vars*))

(defun check-near (label got want tol)
  (declare (type string label) (type f64 got want tol))
  (when (> (abs (- got want)) tol)
    (host-write-string "FAIL ")
    (host-write-string label)
    (host-newline)
    (return-from check-near 1))
  0)

(define-entry main "main" ()
  (let ((fails 0))
    (declare (type u32 fails))

    ;; 1. Runtime AdamW linear fit in C99: y = 3.0 + 2.0*x over x = 0..7
    (adamw-rt-init *rt-aw* 2 0.1d0 0.9d0 0.999d0 1.0d-8 0.0d0 10.0d0)
    (let ((iter 0))
      (declare (type u32 iter))
      (loop while (< iter 400) do
        (adamw-rt-zero-grad *rt-aw*)
        (let ((i 0))
          (declare (type u32 i))
          (loop while (< i 8) do
            (let* ((x (float i 1.0d0))
                   (y (+ 3.0d0 (* 2.0d0 x))))
              (declare (type f64 x y))
              (setf (aref *rt-feat* 0) 1.0d0
                    (aref *rt-feat* 1) x)
              (let ((pred (adamw-rt-predict-linear *rt-aw* *rt-feat* 2)))
                (declare (type f64 pred))
                (adamw-rt-accum-residual *rt-aw* *rt-feat* 2 pred y +adamw-loss-l2+ 1.0d0 0.125d0)))
            (setq i (+ i 1))))
        (let ((lr (adamw-rt-lr-schedule 0.1d0 0.001d0 iter 400 +adamw-sched-cosine+)))
          (declare (type f64 lr))
          (adamw-rt-step *rt-aw* lr))
        (setq iter (+ iter 1))))
    (setq fails (+ fails (check-near "adamw-rt-b" (aref (aw-params *rt-aw*) 0) 3.0d0 0.01d0)))
    (setq fails (+ fails (check-near "adamw-rt-w" (aref (aw-params *rt-aw*) 1) 2.0d0 0.01d0)))

    ;; 2. Runtime Muon Newton-Schulz orthogonalization (tall 4x2 matrix) in C99
    (muon-rt-init *rt-mn* 4 2 0.05d0 0.9d0 0.0d0 5 1)
    (setf (mn-polish-steps *rt-mn*) 3)
    (let ((w (mn-work-out *rt-mn*)))
      (declare (type (simple-array double-float (256)) w))
      (setf (aref w 0) 1.5d0  (aref w 1) -0.3d0
            (aref w 2) -0.4d0 (aref w 3) 2.1d0
            (aref w 4) 0.8d0  (aref w 5) 0.5d0
            (aref w 6) -0.7d0 (aref w 7) 1.2d0))
    (muon-rt-newton-schulz *rt-mn*)
    (let ((oerr (muon-rt-ortho-err (mn-work-out *rt-mn*) 4 2)))
      (declare (type f64 oerr))
      (setq fails (+ fails (check-near "muon-rt-ortho-tall" oerr 0.0d0 1.0d-9))))

    ;; Runtime Muon step on 2x2 quadratic ||W - I||_F^2 -> W converges to I
    (muon-rt-init *rt-mn* 2 2 0.05d0 0.85d0 0.0d0 5 1)
    (setf (mn-polish-steps *rt-mn*) 2)
    (let ((iter 0) (p (mn-params *rt-mn*)) (g (mn-grad *rt-mn*)))
      (declare (type u32 iter)
               (type (simple-array double-float (256)) p g))
      (loop while (< iter 300) do
        (setf (aref g 0) (- (aref p 0) 1.0d0)
              (aref g 1) (aref p 1)
              (aref g 2) (aref p 2)
              (aref g 3) (- (aref p 3) 1.0d0))
        (let ((lr (adamw-rt-lr-schedule 0.08d0 0.0005d0 iter 300 +adamw-sched-cosine+)))
          (declare (type f64 lr))
          (muon-rt-step *rt-mn* lr))
        (setq iter (+ iter 1))))
    (setq fails (+ fails (check-near "muon-rt-w00" (aref (mn-params *rt-mn*) 0) 1.0d0 0.01d0)))
    (setq fails (+ fails (check-near "muon-rt-w01" (aref (mn-params *rt-mn*) 1) 0.0d0 0.01d0)))
    (setq fails (+ fails (check-near "muon-rt-w10" (aref (mn-params *rt-mn*) 2) 0.0d0 0.01d0)))
    (setq fails (+ fails (check-near "muon-rt-w11" (aref (mn-params *rt-mn*) 3) 1.0d0 0.01d0)))

    ;; 3. Runtime symreg RPN evaluator in C99: 12 + 4*x + 3*x*y at (10, 7) -> 262
    (setf (aref *rt-vars* 0) 10.0d0
          (aref *rt-vars* 1) 7.0d0)
    (let ((sval (symreg-rt-eval *rt-sr* *rt-vars*)))
      (declare (type f64 sval))
      (setq fails (+ fails (check-near "symreg-rt-eval" sval 262.0d0 1.0d-9))))

    (if (= fails 0)
        (progn
          (host-write-string "PASS: lower_fitrt verified in C99 (adamw, muon, symreg)")
          (host-newline))
        (progn
          (host-write-string "FAIL count=")
          (host-write-udec fails)
          (host-newline)))))
