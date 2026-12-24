;;;; verifydag.lisp - a sampled expression whose shared lists came as copies
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defun vdag-copy (depth)
  "A tree with no shared list structure."
  (if (= depth 0)
      (list :reg 5)
      (list 'logxor
            (vdag-copy (1- depth))
            (list '+ 1 (vdag-copy (1- depth))))))

(defun vdag-value (depth r)
  "The integer value of the tree produced by VDAG-COPY at DEPTH, given R."
  (if (= depth 0)
      r
      (let ((a (vdag-value (1- depth) r))
            (b (vdag-value (1- depth) r)))
        (logxor a (+ 1 b)))))

(defun run-checks ()
  ;; Check 1: deep DAG copy — reader must be called exactly once.
  (let* ((x (vdag-copy 10))
         (count 0)
         (reader (lambda (name n)
                   (declare (ignore name n))
                   (incf count)
                   77))
         (f (state-function x 'isa.mips::r5900 nil))
         (result (funcall f reader)))
    (unless (= result (vdag-value 10 77))
      (error "verifydag: check 1 value mismatch: got ~S, expected ~S"
             result (vdag-value 10 77)))
    (unless (= count 1)
      (error "verifydag: check 1 reader call count: got ~D, expected 1"
             count)))

  ;; Check 2: if-expression with zero register — no error, result is 9.
  (let* ((x (copy-tree '(if (= (:reg 5) 0) 9 (+ (floor 100 (:reg 5)) (floor 100 (:reg 5))))))
         (reader (lambda (name n)
                   (declare (ignore name n))
                   0))
         (f (state-function x 'isa.mips::r5900 nil))
         (result (funcall f reader)))
    (unless (= result 9)
      (error "verifydag: check 2 value mismatch: got ~S, expected 9"
             result)))

  ;; Check 3: if-expression with variable shift count — no error, result is 9.
  (let* ((x (copy-tree '(if (< (:reg 5) 32) (+ (ash 1 (:reg 5)) (ash 1 (:reg 5))) 9)))
         (reader (lambda (name n)
                   (declare (ignore name n))
                   #xFFFFFFFFFFFF))
         (f (state-function x 'isa.mips::r5900 nil))
         (result (funcall f reader)))
    (unless (= result 9)
      (error "verifydag: check 3 value mismatch: got ~S, expected 9"
             result)))

  (format t "PASS~%"))

(run-checks)
