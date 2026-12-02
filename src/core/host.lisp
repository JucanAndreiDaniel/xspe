;;;; host.lisp - entry points and host interfaces.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The description never touches the platform directly. A DEFHOST declares a
;;;; function the platform provides; ctil resolves each call to the C of the
;;;; selected resolute (tools/ctil/resolute/<name>/). The body of a DEFHOST is
;;;; its reference implementation in Common Lisp: what ECL runs, and the
;;;; behaviour every resolute must reproduce.

(in-package :core)

(defvar *ctil-entries* nil
  "Functions ctil exports to C, with the C name of each: ((lisp-name . c-name) ...).")

(defvar *ctil-hosts* nil
  "Host interfaces: ((name ((param type) ...) result-type) ...).")

;; (define-entry name c-name lambda-list body...): a function the platform
;; calls; ctil emits it as an extern C function named <prefix>_c-name
;; (ctil --prefix, default kit: "main" is kit_main).
(defmacro define-entry (name c-name lambda-list &body body)
  `(progn
     (setq *ctil-entries* (cons (cons ',name ,c-name)
                                (remove ',name *ctil-entries* :key #'car)))
     (defun ,name ,lambda-list ,@body)))

(defvar *ctil-state* nil
  "The machine's state, for save states: package names (strings) and symbols.")
(defvar *ctil-state-except* nil
  "Globals of the state's packages that are not the machine's state (counters for diagnostics).")

;; (define-state :packages (pkg ...) :variables (sym ...) :except (sym ...)):
;; the globals that are the machine's state, every global of the packages and
;; the variables named, less those in :except. ctil lists them for the
;; resolute (<prefix>_state[], name, address and size each), which saves and
;; loads them with guest memory.
(defmacro define-state (&key packages variables except)
  `(setq *ctil-state* (append ',(mapcar #'string packages) ',variables)
         *ctil-state-except* ',except))

;; (defhost name ((param type) ...) result-type body...)
;; result-type NIL: the host function returns nothing.
(defmacro defhost (name params result &body reference)
  `(progn
     (setq *ctil-hosts* (cons (list ',name ',params ',result)
                              (remove ',name *ctil-hosts* :key #'car)))
     (defun ,name ,(mapcar #'car params)
       (declare (ignorable ,@(mapcar #'car params)))
       ,@(or reference
             `((error "host function ~S has no reference implementation" ',name))))))
