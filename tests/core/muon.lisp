;;;; muon.lisp - verification of src/core/muon.lisp:
;;;;   1. Quintic Newton-Schulz polar orthogonalization on square, wide, and tall matrices
;;;;   2. Nesterov momentum, decoupled weight decay, and RMS aspect-ratio scaling
;;;;   3. Multi-output linear operator regression Y = W X
;;;;   4. Bilinear regression y = x^T W z
;;;;   5. Low-rank matrix factorization T = U V
;;;;   6. Static-subset runtime MUON-STATE kernel parity with compile-time API
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(let ((failures 0))
  (labels
    ((check (label ok &optional detail)
       (unless ok
         (incf failures)
         (format t "FAIL ~A~@[ (~S)~]~%" label detail)))
     (near (a b &optional (tol 1.0d-4))
       (and (numberp a) (numberp b) (<= (abs (- (float a 1.0d0) (float b 1.0d0))) tol)))
     (max-offdiag-gram (mat rows cols)
       (let* ((m (if (> rows cols) (muon-mat-transpose mat rows cols) mat))
              (r (min rows cols))
              (c (max rows cols))
              (g (muon-mat-gram m r c))
              (mx 0.0d0))
         (dotimes (i r mx)
           (dotimes (j r)
             (when (/= i j)
               (let ((v (abs (aref g (+ (* i r) j)))))
                 (when (> v mx) (setq mx v)))))))))

    ;; ========================================================================
    ;; 1. Newton-Schulz orthogonalization: square (4x4), wide (3x6), tall (6x3)
    ;; ========================================================================
    (let* ((sq-m (muon-mat-copy
                  '(2.0d0  0.5d0 -0.3d0  0.7d0
                   -0.4d0  1.8d0  0.9d0 -0.2d0
                    0.6d0 -0.7d0  2.3d0  0.4d0
                   -0.1d0  0.8d0 -0.5d0  1.5d0)))
           (wide-m (muon-mat-copy
                    '(1.5d0 -0.4d0  0.8d0  0.2d0 -0.9d0  0.6d0
                     -0.3d0  2.1d0 -0.5d0  1.1d0  0.4d0 -0.7d0
                      0.7d0  0.3d0  1.9d0 -0.6d0  0.8d0  1.2d0)))
           (tall-m (muon-mat-transpose wide-m 3 6)))
      ;; Standard tuned 5-step Muon coefficients (3.4445, -4.7750, 2.0315):
      ;; lifts singular values rapidly toward 1 (improving orthogonality error markedly
      ;; over the Frobenius-normalized input) and is exactly transpose-equivariant.
      (let ((osq (muon-newton-schulz sq-m 4 4 :steps 5))
            (owide (muon-newton-schulz wide-m 3 6 :steps 5))
            (otall (muon-newton-schulz tall-m 6 3 :steps 5)))
        (check "ns5-sq-err-bounded" (< (muon-mat-ortho-err osq 4 4) 1.0d0) (muon-mat-ortho-err osq 4 4))
        (check "ns5-wide-err-bounded" (< (muon-mat-ortho-err owide 3 6) 1.0d0) (muon-mat-ortho-err owide 3 6))
        (check "ns5-tall-err-bounded" (< (muon-mat-ortho-err otall 6 3) 1.0d0) (muon-mat-ortho-err otall 6 3))
        ;; Transpose equivariance: NS(M^T) == NS(M)^T
        (let ((owide-t (muon-mat-transpose owide 3 6))
              (max-d 0.0d0))
          (dotimes (i 18)
            (let ((d (abs (- (aref owide-t i) (aref otall i)))))
              (when (> d max-d) (setq max-d d))))
          (check "ns5-transpose-equiv" (< max-d 1.0d-12) max-d)))

      ;; Tuned 5-step + 4 exact polar-factor polish steps: ||X X^T - I||_F < 1e-12!
      (let ((osq (muon-newton-schulz sq-m 4 4 :steps 5 :polish 4))
            (owide (muon-newton-schulz wide-m 3 6 :steps 5 :polish 4))
            (otall (muon-newton-schulz tall-m 6 3 :steps 5 :polish 4)))
        (check "ns-polish-sq-ortho" (< (muon-mat-ortho-err osq 4 4) 1.0d-12) (muon-mat-ortho-err osq 4 4))
        (check "ns-polish-wide-ortho" (< (muon-mat-ortho-err owide 3 6) 1.0d-12) (muon-mat-ortho-err owide 3 6))
        (check "ns-polish-tall-ortho" (< (muon-mat-ortho-err otall 6 3) 1.0d-12) (muon-mat-ortho-err otall 6 3))
        (check "ns-polish-sq-offdiag" (< (max-offdiag-gram osq 4 4) 1.0d-12) (max-offdiag-gram osq 4 4)))

      ;; Pure exact Taylor quintic coefficients (1.875, -1.25, 0.375)
      (let ((osq (muon-newton-schulz sq-m 4 4 :steps 12
                                     :a +muon-exact-a+ :b +muon-exact-b+ :c +muon-exact-c+)))
        (check "ns-exact-sq-ortho" (< (muon-mat-ortho-err osq 4 4) 1.0d-10) (muon-mat-ortho-err osq 4 4)))

      ;; Zero matrix stays cleanly zero (no NaN)
      (let ((oz (muon-newton-schulz (muon-mat-make 3 4 0.0d0) 3 4)))
        (check "ns-zero-safe" (near (muon-mat-frob-norm oz) 0.0d0 1.0d-15))))
    (format t "newton-schulz: ok~%")

    ;; ========================================================================
    ;; 2. Decoupled weight decay & RMS aspect-ratio scaling sqrt(max(1, M/N))
    ;; ========================================================================
    (check "rms-scale-wide" (near (muon-rt-rms-scale 3 6) 1.0d0 1.0d-12))
    (check "rms-scale-sq" (near (muon-rt-rms-scale 4 4) 1.0d0 1.0d-12))
    (check "rms-scale-tall" (near (muon-rt-rms-scale 8 2) 2.0d0 1.0d-12))
    (let ((opt (muon-make-opt '(4.0d0 -2.0d0 6.0d0 -8.0d0) 2 2 :lr 0.1d0 :wd 0.5d0)))
      (muon-step opt '(0.0d0 0.0d0 0.0d0 0.0d0))
      (let ((p (muon-opt-params opt)))
        (check "muon-decoupled-wd" (and (near (aref p 0) 3.8d0 1.0d-12)
                                        (near (aref p 1) -1.9d0 1.0d-12)
                                        (near (aref p 2) 5.7d0 1.0d-12)
                                        (near (aref p 3) -7.6d0 1.0d-12)))))
    (format t "scaling-and-wd: ok~%")

    ;; ========================================================================
    ;; 3. Multi-output linear operator fit: Y = W_true * X (3x4)
    ;; ========================================================================
    (let* ((w-true (muon-mat-copy
                    '( 1.5d0 -0.5d0  0.75d0  0.25d0
                      -0.8d0  1.2d0 -0.4d0   0.9d0
                       0.3d0  0.6d0  1.4d0  -1.1d0)))
           (xs nil) (ys nil))
      (dotimes (k 24)
        (let* ((x (make-array 4 :element-type 'double-float :initial-element 0.0d0))
               (y (make-array 3 :element-type 'double-float :initial-element 0.0d0)))
          (dotimes (j 4)
            (setf (aref x j) (sin (* (1+ k) (1+ j) 0.73d0))))
          (dotimes (i 3)
            (let ((acc 0.0d0))
              (dotimes (j 4) (incf acc (* (aref w-true (+ (* i 4) j)) (aref x j))))
              (setf (aref y i) acc)))
          (push x xs)
          (push y ys)))
      (let* ((fit (muon-fit-linear-op (nreverse xs) (nreverse ys)
                                      :lr 0.1d0 :steps 1200 :momentum 0.85d0 :polish 2))
             (w (getf fit :weights))
             (max-werr 0.0d0))
        (dotimes (i 12)
          (let ((d (abs (- (aref w i) (aref w-true i)))))
            (when (> d max-werr) (setq max-werr d))))
        (check "linop-mse" (< (getf fit :mse) 1.0d-6) (getf fit :mse))
        (check "linop-w-recovery" (< max-werr 2.0d-3) max-werr)))

    ;; ========================================================================
    ;; 4. Bilinear form fit: y = x^T W_true z (3x4)
    ;; ========================================================================
    (let* ((w-true (muon-mat-copy
                    '( 1.0d0 -0.5d0  0.25d0  0.8d0
                      -0.6d0  1.3d0 -0.9d0   0.4d0
                       0.7d0  0.2d0  1.1d0  -0.7d0)))
           (xs nil) (zs nil) (ys nil))
      (dotimes (k 36)
        (let* ((x (make-array 3 :element-type 'double-float :initial-element 0.0d0))
               (z (make-array 4 :element-type 'double-float :initial-element 0.0d0))
               (y 0.0d0))
          (dotimes (i 3) (setf (aref x i) (cos (* (1+ k) (1+ i) 0.83d0))))
          (dotimes (j 4) (setf (aref z j) (sin (* (1+ k) (+ (* 2 j) 1) 0.61d0))))
          (dotimes (i 3)
            (dotimes (j 4)
              (incf y (* (aref x i) (aref w-true (+ (* i 4) j)) (aref z j)))))
          (push x xs) (push z zs) (push y ys)))
      (let* ((fit (muon-fit-bilinear (nreverse xs) (nreverse zs) (nreverse ys)
                                     :lr 0.1d0 :steps 1500 :momentum 0.85d0 :polish 2))
             (w (getf fit :weights))
             (max-werr 0.0d0))
        (dotimes (i 12)
          (let ((d (abs (- (aref w i) (aref w-true i)))))
            (when (> d max-werr) (setq max-werr d))))
        (check "bilinear-mse" (< (getf fit :mse) 1.0d-6) (getf fit :mse))
        (check "bilinear-w-recovery" (< max-werr 5.0d-3) max-werr)))

    ;; ========================================================================
    ;; 5. Low-rank matrix factorization: T (5x4, rank 2) = U_true * V_true
    ;; ========================================================================
    (let* ((u-true (muon-mat-copy '(1.2d0 -0.5d0
                                    0.4d0  1.1d0
                                   -0.9d0  0.7d0
                                    0.8d0  0.6d0
                                   -0.3d0 -1.2d0)))
           (v-true (muon-mat-copy '(1.0d0 -0.6d0  0.8d0  0.3d0
                                    0.5d0  1.3d0 -0.4d0  0.9d0)))
           (target (muon-mat-mul u-true v-true 5 2 4))
           (fit (muon-fit-factorize target 5 4 2 :lr 0.08d0 :steps 1500 :momentum 0.85d0 :polish 2)))
      (check "factorize-mse" (< (getf fit :mse) 1.0d-7) (getf fit :mse))
      (check "factorize-rel-err" (< (getf fit :rel-err) 5.0d-4) (getf fit :rel-err)))
    (format t "matrix-fits: ok~%")

    ;; ========================================================================
    ;; 6. Static-subset runtime MUON-STATE parity with compile-time API
    ;; ========================================================================
    (let ((st (make-muon-state))
          (init '(0.5d0 -0.3d0 0.2d0 0.8d0 -0.4d0 0.6d0))
          (grad '(1.1d0 -0.7d0 0.4d0 -0.9d0 0.5d0 1.2d0)))
      ;; Test tall 3x2 matrix in both static-subset runtime and compile-time
      (muon-rt-init st 3 2 0.05d0 0.9d0 0.02d0 5 1)
      (setf (mn-polish-steps st) 2)
      (dotimes (i 6)
        (setf (aref (mn-params st) i) (elt init i)
              (aref (mn-grad st) i) (elt grad i)))
      (let ((opt (muon-make-opt init 3 2 :lr 0.05d0 :momentum 0.9d0 :wd 0.02d0
                                :ns-steps 5 :polish 2 :nesterov t)))
        (dotimes (k 4)
          (declare (ignore k))
          (muon-rt-step st 0.05d0)
          (muon-step opt grad :lr 0.05d0))
        (dotimes (i 6)
          (check (format nil "rt-muon-parity-~D" i)
                 (near (aref (mn-params st) i) (aref (muon-opt-params opt) i) 1.0d-12)
                 (list (aref (mn-params st) i) (aref (muon-opt-params opt) i))))))
    (format t "rt-parity: ok~%")

    (format t "core_muon failures: ~D~%" failures)
    (when (> failures 0) (error "core_muon failed"))))
