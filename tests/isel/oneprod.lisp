;;;; oneprod.lisp - a product asked modulo 2^n and asked exactly is one product to the prover, in either order
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isel)

(defun opt-inputs (w) (bv-make w (lambda (i) (declare (ignore i)) (aig-input))))

(defun opt-allows-p (a b p va vb)
  "may the factors A and B be VA and VB while their abstracted product P is VA * VB, modulo P's width?"
  (eq (aig-sat (aig-and (aig-and (bv-eq a (bv-const va)) (bv-eq b (bv-const vb)))
                        (bv-eq p (bv-sext (bv-const (* va vb)) (length p))))
               100000)
      :sat))

(defun opt-order (what first-need second-need)
  "ask the product of one 16-bit and one 17-bit factor twice; print how many products the prover holds"
  (with-prover (nil 64 nil nil)
    (let* ((*prove-mul-memo* (make-hash-table :test 'equal)) (*prove-mul-entries* nil) (*prove-mul-hits* 0)
           (a (opt-inputs 16)) (b (opt-inputs 17)) (c (opt-inputs 17))
           (p (bv-mul a b first-need)) (q (bv-mul a b second-need)))
      (format t "~A: ~D product, ~D hit, low 32 bits the same ~S~%" what (length *prove-mul-entries*) *prove-mul-hits*
              (equalp (bv-sext p 32) (bv-sext q 32)))
      (format t "  the real product is allowed: ~S~%"
              (every (lambda (v) (and (opt-allows-p a b p (first v) (second v)) (opt-allows-p a b q (first v) (second v))))
                     '((0 0) (1 -1) (-32768 -65536) (32767 65535) (-32768 65535) (32767 -65536) (-32768 1) (12345 -54321))))
      (bv-mul a c second-need)
      (format t "  another factor: ~D products~%" (length *prove-mul-entries*)))))

(opt-order "exact, then modulo 2^32" nil 32)
(opt-order "modulo 2^32, then exact" 32 nil)
