;;;; model.lisp - CPU models: one mechanism, several models per build, resolved at transpile time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/norm.md, topic 9. What a specification leaves to the implementation,
;;;; or what differs between members of a family, is a model: a name, the
;;;; family (the description it instantiates), the ISA its instructions are
;;;; defined under, features (keywords) and properties (any other key).
;;;;
;;;;   (defmodel cell :family ppc :isa ppu :endian :big
;;;;     :features (:estimate-tables :fctiw-sext :vmx-left-right) :cache-line 128)
;;;;   (defmodel r3000a :family mips :xlen 32 :features (:load-delay :gte))   ; ISA R3000A
;;;;   (defmodel host :family x86 :isa x86 :role :host :features (:sse2 :avx2))
;;;;
;;;; :role is :cpu (the default), :host (the CPU the build is for: which host
;;;; forms exist) or :cost (a cost model, cost.lisp, registers itself so).
;;;; Every model file loaded is a model of the build: the MIPS models
;;;; coexist, each its own ISA; PowerPC's build loads one, under the ISA PPU.
;;;;
;;;; In a body, with the ISA in scope (isa.lisp, WITH-ISA), these are
;;;; resolved for the ISA's model when they expand:
;;;;
;;;;   (model-case (:cell form...) ((:gekko :broadway) form...) (t form...))
;;;;   (feature-case (:mmi form...) (t form...))
;;;;   (model-value :xlen)         a property, a constant
;;;;   (model-has :load-delay)     t or nil, a constant
;;;;   (with-model (isa) body...)  BODY with ISA (so its model) in scope
;;;;
;;;; and (definsn isa name enc (:feature :zbb ...) ...) defines the
;;;; instruction only when the ISA's model has every feature listed.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defvar *models* nil "every model loaded, ((name . plist) ...), the last defined first")
  (defvar *isa-models* (make-hash-table :test 'eq) "an ISA -> its CPU model's name")

  (defun register-model (name props)
    (let ((props (copy-list props)))
      (unless (getf props :isa) (setf (getf props :isa) name))
      (unless (getf props :role) (setf (getf props :role) :cpu))
      (setq *models* (cons (cons name props)
                           (remove name *models* :key #'car :test #'same-name-p)))
      (when (member (getf props :role) '(:cpu :host))
        (setf (gethash (getf props :isa) *isa-models*) name))
      name))

  (defun find-model (name &optional (errorp t))
    "the plist of model NAME (any package or a keyword)"
    (or (cdr (assoc name *models* :test #'same-name-p))
        (and errorp (error "no model ~S is loaded (DEFMODEL)" name))))

  (defun isa-model (isa &optional (errorp t))
    "the name of ISA's model"
    (or (gethash isa *isa-models*)
        (and errorp (error "the ISA ~S has no model (DEFMODEL ... :isa ~(~A~))" isa isa))))

  (defun model-prop (model key)
    "MODEL's property KEY (an error when it has none)"
    (let ((v (getf (find-model model) key :none)))
      (when (eq v :none) (error "the model ~(~A~) has no ~S" model key))
      v))

  (defun model-features (model) (getf (find-model model) :features))

  (defun model-has-all (model features)
    "does MODEL have every feature of FEATURES? (a :features of :all has all)"
    (let ((fs (model-features model)))
      (or (eq fs :all) (every (lambda (f) (member f fs)) features))))

  (defun family-models (family &optional role)
    "the names of FAMILY's models (of ROLE), in load order"
    (loop for (name . props) in (reverse *models*)
          when (and (same-name-p (getf props :family) family)
                    (or (null role) (eq (getf props :role) role)))
            collect name))

  (defun model-clause (clauses test)
    (find-if (lambda (c)
               (let ((k (car c)))
                 (or (eq k t) (and (keywordp k) (funcall test k))
                     (and (consp k) (some test k)))))
             clauses))

  (defun env-model (env form)
    (isa-model (isa-in-scope env form))))

(defmacro defmodel (name &rest props)
  "define model NAME with PROPS (:family :isa :role :doc :features, any other
   property); see the header"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (register-model ',name ',props)
     ',name))

(defmacro with-model ((isa) &body body)
  `(with-isa (,isa) ,@body))

(defmacro model-case (&rest clauses &environment env)
  (let* ((m (env-model env '(model-case)))
         (c (model-clause clauses (lambda (k) (same-name-p k m)))))
    (and c `(progn ,@(cdr c)))))

(defmacro feature-case (&rest clauses &environment env)
  (let* ((m (env-model env '(feature-case)))
         (fs (model-features m))
         (c (model-clause clauses (lambda (k) (or (eq fs :all) (member k fs))))))
    (and c `(progn ,@(cdr c)))))

(defmacro model-value (key &environment env)
  (let ((v (model-prop (env-model env `(model-value ,key)) key)))
    (if (or (consp v) (and (symbolp v) (not (keywordp v)) v (not (eq v t)))) `',v v)))

(defmacro model-has (feature &environment env)
  (and (model-has-all (env-model env `(model-has ,feature)) (list feature)) t))
