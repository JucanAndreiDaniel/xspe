;;;; model.lisp - MIPS CPU models: several in one build, each instantiated from the one description.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One MIPS description serves every MIPS CPU of the kit: the PS1's R3000A
;;;; (MIPS I, 32-bit) and the PS2's R5900 (MIPS III and the Emotion Engine's
;;;; own instructions, 64-bit registers with 128-bit multimedia halves). A
;;;; machine can need two at once: the PS2 runs its EE (R5900) beside its IOP
;;;; (an R3000A, the PS1's CPU, which is how a PS2 plays PS1 discs). So,
;;;; unlike PowerPC's one model per build (src/isa/ppc/model.lisp), every
;;;; model file loaded is a model of the build, and each is its own ISA in
;;;; the sense of src/core/isa.lisp:
;;;;
;;;;   (defmipsmodel r3000a :doc "..." :level 1 :xlen 32 :features (...))
;;;;     defines the ISA R3000A (32-bit little-endian words, state MIPS) and
;;;;     records the model's properties;
;;;;   (defmips addu (:asm ...) (:doc ...) body)          (defmips.lisp)
;;;;     defines R3000A/ADDU and R5900/ADDU, one DEFINSN per loaded model whose
;;;;     encoding table (gen/opcodes.lisp) has ADDU, each from BODY resolved
;;;;     for that model.
;;;;
;;;; Resolving (MIPS-RESOLVE) happens when DEFMIPS expands, before DEFINSN
;;;; sees the body, so the stored semantics (what the interpreter runs and
;;;; what isel reads) are the model's own and contain no model form:
;;;;
;;;;   (mips-model-case (:r3000a form...) ((:r5900 ...) form...) (t form...))
;;;;     the forms of the first clause naming the model (or T); none: nil
;;;;   (mips-feature-case (:mmi form...) (t form...))   the same by feature
;;;;   (mips-model-value :xlen)                          a property, a constant
;;;;   (defmipsmacro name lambda-list body)
;;;;     a helper whose expansion depends on the model (SET-GPR32 writes a
;;;;     32-bit result zero-extended in a 32-bit model, sign-extended in a
;;;;     64-bit one): its expander runs with *MIPS-MODEL* bound, during
;;;;     resolution. A plain DEFMACRO helper that uses a model form is not
;;;;     resolved (resolution does not expand ordinary macros, so that isel
;;;;     still sees them): make such a helper a DEFMIPSMACRO.
;;;;
;;;; Everything is chosen at transpile time: the generated C has one function
;;;; per model and instruction and tests no model at run time (docs/design.md,
;;;; "Zero cost"). WITH-MIPS-MODEL resolves any other code (exec.lisp's step
;;;; functions) for a model.

(in-package :isa.mips)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *mips-models* nil "((keyword . plist) ...), the last defined first")
  (defvar *mips-model* nil "the model a body is being resolved for (a keyword)")
  (defvar *mips-macros* (make-hash-table :test 'eq) "DEFMIPSMACRO name -> expander (args -> form)")

  (defun mips-models ()
    "the build's MIPS models, as keywords, in load order"
    (mapcar #'car (reverse *mips-models*)))

  (defun mips-model-plist (m)
    (or (cdr (assoc m *mips-models*)) (error "no MIPS model ~S (load src/isa/mips/model/~(~A~).lisp)" m m)))

  (defun mips-model-isa (m)
    "the ISA symbol of model M (:r3000a -> R3000A), as DEFISA names it"
    (intern (symbol-name m) :isa.mips))

  (defun mips-model-prop (key &optional (m *mips-model*))
    (unless m (error "MIPS model property ~S outside a model (DEFMIPS, WITH-MIPS-MODEL)" key))
    (let ((v (getf (mips-model-plist m) key :none)))
      (when (eq v :none) (error "the MIPS model ~(~A~) has no ~S" m key))
      v))

  (defun mips-model-features (&optional (m *mips-model*))
    (getf (mips-model-plist m) :features))

  (defun mips-clause (clauses test)
    (find-if (lambda (c)
               (let ((k (car c)))
                 (or (eq k t) (and (keywordp k) (funcall test k))
                     (and (consp k) (some test k)))))
             clauses))

  (defun mips-resolve (form m)
    "FORM with every model form resolved for model M (see the header)"
    (let ((*mips-model* m))
      (labels ((walk (x)
                 (cond
                   ((atom x) x)
                   ((eq (car x) 'quote) x)
                   ((eq (car x) 'mips-model-case)
                    (let ((c (mips-clause (cdr x) (lambda (k) (eq k m)))))
                      (and c (walk `(progn ,@(cdr c))))))
                   ((eq (car x) 'mips-feature-case)
                    (let ((c (mips-clause (cdr x) (lambda (k) (member k (mips-model-features m))))))
                      (and c (walk `(progn ,@(cdr c))))))
                   ((eq (car x) 'mips-model-value)
                    (mips-model-prop (second x) m))
                   ((and (symbolp (car x)) (gethash (car x) *mips-macros*))
                    (walk (funcall (gethash (car x) *mips-macros*) (cdr x))))
                   ((null (cdr (last x)))          ; a proper list
                    (mapcar #'walk x))
                   (t x))))
        (walk form)))))

(defmacro defmipsmodel (name &rest props)
  "define model NAME (a symbol): the ISA NAME and its PROPS (a plist: :doc,
   :level the MIPS ISA level, :xlen the GPR width 32 or 64, :features ...)"
  (let ((key (intern (symbol-name name) :keyword)))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setq *mips-models* (cons (cons ,key ',props) (remove ,key *mips-models* :key #'car))))
       (defisa ,name :width 32 :endian :little :state mips :doc ,(getf props :doc))
       ',name)))

(defmacro defmipsmacro (name lambda-list &body body)
  "a helper resolved per model (see the header); used outside a model it is an error"
  `(progn
     (eval-when (:compile-toplevel :load-toplevel :execute)
       (setf (gethash ',name *mips-macros*)
             (lambda (args) (destructuring-bind ,lambda-list args ,@body))))
     (defmacro ,name (&rest args)
       (declare (ignore args))
       (error "~S depends on the MIPS model: use it in DEFMIPS, WITH-MIPS-MODEL or a DEFMIPSMACRO" ',name))))

;; the model forms themselves, outside a resolution
(defmacro mips-model-case (&rest clauses)
  (declare (ignore clauses))
  (error "MIPS-MODEL-CASE outside DEFMIPS / WITH-MIPS-MODEL"))
(defmacro mips-feature-case (&rest clauses)
  (declare (ignore clauses))
  (error "MIPS-FEATURE-CASE outside DEFMIPS / WITH-MIPS-MODEL"))
(defmacro mips-model-value (key)
  (declare (ignore key))
  (error "MIPS-MODEL-VALUE outside DEFMIPS / WITH-MIPS-MODEL"))

(defmacro with-mips-model ((m) &body body)
  "BODY resolved for model M (a keyword)"
  `(progn ,@(mips-resolve body m)))
