;;;; mexpand.lisp - one macro form expanded under two sets of local macros, lowered
;; MM-EITHER puts its BODY in both branches, once inside a MACROLET, so each of
;; its forms (the same conses) expands under two sets of local macros in every
;; pass over MM-ONCE. ctil keeps one expansion per set: kept only the last, each
;; pass expanded (mm-bump) again with a new gensym, and the types of MM-ONCE never
;; settled. tests/CMakeLists.txt: lower_mexpand (tests/golden/lower_mexpand.out).
(in-package :core)

(defvar *mm-count* 0)
(declaim (type (unsigned-byte 32) *mm-count*))
;; MM-ONCE's argument, a global so that no call specialises it on a constant
(defvar *mm-in* 5)
(declaim (type (unsigned-byte 32) *mm-in*))

;; a new expansion binds a new variable
(defmacro mm-bump ()
  (let ((old (gensym "OLD")))
    `(let ((,old 0))
       (setq ,old *mm-count*)
       (setq *mm-count* (wrap 32 (+ ,old 1))))))

(defmacro mm-either (test &body body)
  `(if ,test
       (macrolet ((mm-depth () 1))
         ,@body)
       (progn ,@body)))

(defun mm-once (x)
  (declare (type (unsigned-byte 32) x))
  (mm-either (> x 3) (mm-bump))
  (wrap 32 (+ x *mm-count*)))

(defun mm-show (what v)
  (declare (type (unsigned-byte 64) v))
  (host-write-string what)
  (host-write-string " ")
  (host-write-hex v 16)
  (host-newline))

(define-entry main "main" ()
  (mm-show "once 5" (mm-once *mm-in*))
  (setq *mm-in* 2)
  (mm-show "once 2" (mm-once *mm-in*))
  (mm-show "count" *mm-count*))
