;;;; model.lisp - PowerPC CPU models: the build's model, chosen at build time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One PowerPC description serves every PowerPC machine. What Book I-III
;;;; leave to the implementation (estimate values, undefined result bits,
;;;; implementation-specific instructions, cache line and reservation sizes,
;;;; the timebase frequency) belongs to a CPU model: model/<name>.lisp, the
;;;; one the build selects (XSPE_PPC_MODEL, src/isa/ppc/files.cmake; a
;;;; machine sets its default: the PS3's is cell). As with the cost models
;;;; (src/core/cost.lisp) the choice is made at transpile time: every
;;;; model-dependent form expands to the selected model's branch, and the
;;;; generated C tests nothing at run time.
;;;;
;;;;   (defppcmodel cell :doc "..." :features (:estimate-tables ...)
;;;;                :cache-line 128 :reservation 128 :timebase-hz 79800000)
;;;;   (ppc-model-case (:cell form...) ((:gekko :broadway) form...) (t form...))
;;;;     the forms of the first clause naming the build's model (or T), at
;;;;     macroexpansion time; none: nil
;;;;   (ppc-model-feature-case (:feature form...) (t form...))
;;;;     the same by the model's features
;;;;   (ppc-model-value :cache-line)  the model's property, a constant
;;;;
;;;; Models to come: gekko and broadway (GameCube, Wii: paired singles, as
;;;; an extra instruction set under (ppc-model-case ((:gekko :broadway) ...)),
;;;; 32-bit), generic ppc64.

(in-package :isa.ppc)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *ppc-model* nil "the build's PowerPC model (a keyword), set by model/<name>.lisp")
  (defvar *ppc-model-props* nil "the build's model's properties (a plist)")

  (defmacro defppcmodel (name &rest props)
    "make NAME (a symbol) the build's PowerPC model, with PROPS (a plist:
     :doc, :features, :cache-line, :reservation, :timebase-hz ...); a build
     loads exactly one model file"
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (setq *ppc-model* ,(intern (symbol-name name) :keyword)
             *ppc-model-props* ',props)
       ',name))

  (defun ppc-model-require ()
    (or *ppc-model* (error "no PowerPC model: load src/isa/ppc/model/<name>.lisp first")))

  (defun ppc-model-clause (clauses test)
    (find-if (lambda (c)
               (let ((k (car c)))
                 (or (eq k t) (and (keywordp k) (funcall test k))
                     (and (consp k) (some test k)))))
             clauses)))

(defmacro ppc-model-case (&rest clauses)
  (ppc-model-require)
  (let ((c (ppc-model-clause clauses (lambda (k) (eq k *ppc-model*)))))
    (and c `(progn ,@(cdr c)))))

(defmacro ppc-model-feature-case (&rest clauses)
  (ppc-model-require)
  (let ((c (ppc-model-clause clauses (lambda (k) (member k (getf *ppc-model-props* :features))))))
    (and c `(progn ,@(cdr c)))))

(defmacro ppc-model-value (key)
  (ppc-model-require)
  (let ((v (getf *ppc-model-props* key :none)))
    (when (eq v :none)
      (error "the PowerPC model ~(~A~) has no ~S" *ppc-model* key))
    v))
