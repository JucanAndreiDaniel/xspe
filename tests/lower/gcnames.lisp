;; lowered after basic.lisp, under two collection schedules (tests/gcnames.cmake): a function whose parameter
;; and local are gensyms, made when the macro is expanded

(in-package :core)

(defmacro define-sum-twice (name)
  (let ((x (gensym "X")) (s (gensym "S")))
    `(defun ,name (,x)
       (declare (type (unsigned-byte 16) ,x))
       (let ((,s (+ ,x ,x)))
         (host-write-dec ,s)
         (host-newline)
         ,s))))

(define-sum-twice sum-twice)
(define-entry gcnames "gcnames" () (sum-twice 21))
