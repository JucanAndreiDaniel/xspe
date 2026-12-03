;;;; svc.lisp - DEFSVC: an SVC's body, its registers read from the generated table.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc lisp-name body...)
;;;;
;;;; defines the handler of the SVC that the table (svcdef.lisp, <build>/gen/
;;;; svc.lisp) names LISP-NAME, as (svc-LISP-NAME cpu), in the package of
;;;; LISP-NAME (another area's SVCs, src/sys/horizon/ipc). The body sees each
;;;; argument the SVC takes in (an :in one, and Eden's :out-address, which is
;;;; a value in its registers) as a variable of the argument's name, read from
;;;; the 64-bit registers the table gives it: int32_t as a signed 32-bit value,
;;;; int64_t as a signed 64-bit one, every other type unsigned in its size.
;;;; Each :out argument is a variable too, 0 at the start; the body sets it.
;;;; The body's value is the SVC's result (a Result: the kernel's RC-
;;;; codes), which goes to its return register; then each :out argument goes
;;;; to its register, a 32-bit one zero-extended. A void SVC writes nothing.
;;;; No handler names a register by hand.
;;;;
;;;; A body that blocks its thread (sched-block) returns any result: whoever
;;;; ends the wait writes the real one (os-set-result, thread.lisp).

(in-package :sys.horizon.kernel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *kernel-svcs* nil "((number . handler) ...): the SVCs with a body, for dispatch.lisp")

  (defun svc-decl-named (name)
    (or (find (symbol-name name) *svc-decls* :key (lambda (d) (symbol-name (second d))) :test #'string=)
        (error "DEFSVC: no SVC named ~A in the table" name)))

  (defun svc-type-bits (type)
    "(values bits signed) of the SVC argument type TYPE in a 64-bit program"
    (let ((e (find type *svc-types* :key #'first :test #'string=)))
      (unless e (error "DEFSVC: unknown argument type ~A" type))
      (values (* 8 (third e)) (and (member type '("int32_t" "int64_t") :test #'string=) t))))

  (defvar *svc-package* nil "while a DEFSVC expands: the package of its name, where its variables go")

  (defun svc-var (arg)
    (intern (symbol-name (first arg)) *svc-package*))

  (defun svc-read-form (arg)
    "the value of argument ARG read from its register"
    (multiple-value-bind (bits signed) (svc-type-bits (second arg))
      (let ((x `(aref (a64-x cpu) ,(first (fourth arg)))))
        (cond ((and signed (= bits 64)) `(sext 64 ,x))
              (signed `(sext ,bits (wrap ,bits ,x)))
              ((= bits 64) x)
              (t `(wrap ,bits ,x))))))

  (defun svc-var-type (arg)
    (multiple-value-bind (bits signed) (svc-type-bits (second arg))
      (if signed `(signed-byte ,bits) `(unsigned-byte ,bits)))))

(defmacro defsvc (name &body body)
  (let* ((*svc-package* (symbol-package name))
         (decl (svc-decl-named name))
         (number (first decl))
         (plist (fourth decl))
         (args (getf plist :args))
         (ins (remove-if (lambda (a) (eq (third a) :out)) args))
         (outs (remove-if-not (lambda (a) (eq (third a) :out)) args))
         (fn (intern (format nil "SVC-~A" (symbol-name name)) *svc-package*))
         (void (string= (getf plist :ret) "void"))
         (result (gensym "RESULT")))
    (setq *kernel-svcs* (cons (cons number fn) (remove number *kernel-svcs* :key #'car)))
    `(defun ,fn (cpu)
       (declare (type a64 cpu))
       (let (,@(mapcar (lambda (a) `(,(svc-var a) ,(svc-read-form a))) ins)
             ,@(mapcar (lambda (a) `(,(svc-var a) 0)) outs))
         (declare ,@(mapcar (lambda (a) `(type ,(svc-var-type a) ,(svc-var a))) (append ins outs))
                  (ignorable ,@(mapcar #'svc-var (append ins outs))))
         ,(if void
              `(progn ,@body nil)
              `(let ((,result (progn ,@body)))
                 (declare (type (unsigned-byte 32) ,result))
                 (setf (aref (a64-x cpu) ,(first (getf plist :ret64))) ,result)
                 ,@(mapcar (lambda (a)
                             `(setf (aref (a64-x cpu) ,(first (fourth a)))
                                    ,(multiple-value-bind (bits) (svc-type-bits (second a))
                                       `(wrap ,bits ,(svc-var a)))))
                           outs)
                 nil))))))
