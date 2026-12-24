;;;; exactrange.lisp - a double built from a single's fields is known finite however much its single shares.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isel)

(defun exactrange-check (what got want)
  (format t "~A: ~A~%" what (if (equal got want) "ok" (list :got got :want want))))

(defun exactrange-shared (n)
  "a 32-bit value of N sums, each of the one before with itself: N + 1 values, a tree of 2^N"
  (let ((x '(:reg rs1))) (dotimes (i n x) (setq x (list 'wrap 32 (list '+ x x))))))

(defun exactrange-double (x)
  "the single X as a double without a denormal, an infinity or a NaN"
  `(logior (ash (bit-at ,x 31) 63) (ash (+ (bit-field ,x 23 8) 896) 52) (ash (bit-field ,x 0 23) 29)))

(dolist (n '(0 4 40))
  (let ((d (exactrange-double (exactrange-shared n))))
    (exactrange-check (format nil "~D sums: finite" n) (and (fexact-finite-p d) t) t)
    (exactrange-check (format nil "~D sums: the exponent" n)
                      (multiple-value-list (fexact-range (second (third d)))) '(896 1151))
    ;; one more exponent bit reaches 2047, a NaN's or an infinity's
    (exactrange-check (format nil "~D sums: one that can be a NaN" n)
                      (and (fexact-finite-p `(logior (ash (bit-field ,(exactrange-shared n) 0 11) 52) 1)) t) nil)))
;; a name is read as what it names, with and without a binding around it
(exactrange-check "a LET's variable"
                  (multiple-value-list (fexact-range '(let ((a (bit-field (:reg rs1) 0 8))) (+ a 1)))) '(1 256))
(exactrange-check "a LET* in a LET"
                  (multiple-value-list
                   (fexact-range '(let ((a (bit-field (:reg rs1) 0 8))) (let* ((b (+ a 1)) (c (+ b b))) c))))
                  '(2 512))
