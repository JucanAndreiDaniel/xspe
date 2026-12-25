;;;; model.lisp - C-SKY CPU models: ABIv1 (CK610) and ABIv2 (CK801..CK860) from one description.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each model is a DEFMODEL in the CSKY family and its own DEFISA over the
;;;; shared CSKY-CPU state:
;;;;   :abi     1 (ABIv1, fixed 16-bit, 16 GPRs, r0=SP, r15=LR) or
;;;;            2 (ABIv2, mixed 16/32-bit, 32 GPRs, r14=SP, r15=LR)
;;;;   :ngpr    16 or 32
;;;;   :fpu     nil, :v2 (16 FP regs, ck810), or :v3 (32 FP regs, ck860)

(in-package :isa.csky)

(define-isa-model-accessors csky)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *csky-fn-types* (make-hash-table :test #'equal)
    "Result type of each model-instantiated function, by name."))

(defmacro defcskyfn (name-spec args &body body)
  (let ((decls (loop while (and (consp (car body)) (eq (caar body) 'declare)) collect (pop body)))
        (name (if (consp name-spec) (first name-spec) name-spec))
        (type (if (consp name-spec) (second name-spec) '(unsigned-byte 32))))
    (setf (gethash (symbol-name name) *csky-fn-types*) type)
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ,(symbol-name name) *csky-fn-types*) ',type))
       ,@(mapcar (lambda (m)
                   `(defun ,(csky-sym m name) (cpu ,@(mapcar (lambda (a) (if (consp a) (first a) a)) args))
                      (declare (type csky-cpu cpu)
                               ,@(loop for a in args
                                       collect (if (consp a)
                                                   `(type ,(second a) ,(first a))
                                                   `(type (unsigned-byte 32) ,a))))
                      ,@decls
                      (the ,type
                           (with-isa (,(csky-model-isa m))
                             (block csky-sem ,@body)))))
                 (csky-models))
       ',name)))

(defmacro mcall (name &rest args &environment env)
  (let* ((isa (isa-in-scope env))
         (m (intern (symbol-name isa) :keyword))
         (fn (csky-sym m name))
         (ty (gethash (symbol-name name) *csky-fn-types* '(unsigned-byte 32))))
    `(the ,ty (,fn cpu ,@args))))
