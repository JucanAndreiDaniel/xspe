;; The sign of a zero that a subtraction from 0.0 gives: 0.0 - 0.0 is +0.0 in round to nearest, where a negation
;; would be -0.0. GCC before 17 makes the subtraction a negation where it sees that the operand is never -0.0: a
;; converted integer, an absolute value, a choice of such (GCC PR 126467), so the lowered C keeps the two apart
;; (FLT_OP in tools/btil/src/lower.c). Every line is 0, the bits of +0.0, but the negations, which are -0.0.
(in-package :core)

(defvar *zero-in* (make-array 2 :element-type '(signed-byte 32) :initial-element 0))
(declaim (type (simple-array (signed-byte 32) (2)) *zero-in*))

(defun line32 (what x)
  (declare (type string what) (type single-float x))
  (host-write-string what) (host-write-string " ") (host-write-hex (f32-bits x) 8) (host-newline))

(defun line64 (what x)
  (declare (type string what) (type double-float x))
  (host-write-string what) (host-write-string " ") (host-write-hex (f64-bits x) 16) (host-newline))

(define-entry main "main" ()
  (let* ((i (aref *zero-in* 0)) (k (aref *zero-in* 1)) (f (float i 1.0)))
    (declare (type (signed-byte 32) i k) (type single-float f))
    (line32 "0 - integer" (- 0.0 (float i 1.0)))
    (line32 "0 - |x|" (- 0.0 (abs f)))
    (line32 "0 - either integer" (- 0.0 (if (= k 1) (float i 1.0) (float k 1.0))))
    (line32 "0 + -integer" (+ 0.0 (- (float i 1.0))))
    (line32 "-integer + 0" (+ (- (float i 1.0)) 0.0))
    (line32 "0 - x" (- 0.0 f))
    (line64 "0 - integer, double" (- 0.0d0 (float i 1.0d0)))
    (line64 "0 - |x|, double" (- 0.0d0 (abs (float i 1.0d0))))
    (line32 "-integer" (- (float i 1.0)))))
