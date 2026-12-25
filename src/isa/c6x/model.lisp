;;;; model.lisp - TI TMS320C6000 CPU models (C62x, C64x, C64x+, C67x, C674x).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.c6x)

(define-isa-model-accessors c6x)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *c6x-fn-types* (make-hash-table :test #'equal)
    "Result type of each model-instantiated function, by name."))

(defmacro defc6xfn (name-spec args &body body)
  (let ((decls (loop while (and (consp (car body)) (eq (caar body) 'declare)) collect (pop body)))
        (name (if (consp name-spec) (first name-spec) name-spec))
        (type (if (consp name-spec) (second name-spec) '(unsigned-byte 32))))
    (setf (gethash (symbol-name name) *c6x-fn-types*) type)
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ,(symbol-name name) *c6x-fn-types*) ',type))
       ,@(mapcar (lambda (m)
                   `(defun ,(c6x-sym m name) (cpu ,@(mapcar (lambda (a) (if (consp a) (first a) a)) args))
                      (declare (type c6x-cpu cpu)
                               ,@(loop for a in args
                                       collect (if (consp a)
                                                   `(type ,(second a) ,(first a))
                                                   `(type (unsigned-byte 32) ,a))))
                      ,@decls
                      (the ,type
                           (with-isa (,(c6x-model-isa m))
                             (block c6x-sem ,@body)))))
                 (c6x-models))
       ',name)))

(defmacro mcall (name &rest args &environment env)
  (let* ((isa (isa-in-scope env))
         (m (intern (symbol-name isa) :keyword))
         (fn (c6x-sym m name))
         (ty (gethash (symbol-name name) *c6x-fn-types* '(unsigned-byte 32))))
    `(the ,ty (,fn cpu ,@args))))
