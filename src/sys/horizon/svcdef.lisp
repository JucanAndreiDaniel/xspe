;;;; svcdef.lisp - the forms of Horizon's SVC table, which the build generates from ScarletNX's hos.svc.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; tools/svcgen writes <build>/gen/svc.lisp at build time from the hos.svc
;;;; of the ScarletNX tree XSPE_SCARLETNX_DIR names (cmake/horizon.cmake: not
;;;; pinned to a commit, not committed). Its forms, read here at transpile
;;;; time into *SVC-DECLS*:
;;;;
;;;;   (defsvc-types ("Name" size32 size64) ...)
;;;;   (defsvc-decl NUMBER lisp-name "Name" :flags (:stub :quiet :nowarn) :ret "Type"
;;;;     :ret64 (registers) :ret32 (registers)
;;;;     :args ((lisp-name "Type" :in|:out|:out-address (64-bit registers) (32-bit registers)) ...))
;;;;
;;;; An :out argument goes out in its registers after the return value; an
;;;; :out-address one is an address the SVC writes through, an input. A
;;;; value wider than a register takes several, low first. svc.lisp makes
;;;; the run-time functions from the table; the kernel's DEFSVC (the next
;;;; step) reads the registers of each argument from it, so no handler
;;;; names a register by hand.

(in-package :sys.horizon)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *svc-types* nil "((\"Name\" size32 size64) ...)")
  (defvar *svc-decls* nil "((number lisp-name \"Name\" plist) ...), by number")

  (defun svc-decl (n)
    "the declaration of SVC N, or NIL"
    (find n *svc-decls* :key #'first))

  (defun svc-decl-by-name (name)
    (find name *svc-decls* :key #'second))

  (defun svc-arg (n arg)
    "the argument named ARG (a symbol) of SVC N: (name \"Type\" direction regs64 regs32)"
    (find arg (getf (fourth (svc-decl n)) :args) :key #'first :test #'string=)))

(defmacro defsvc-types (&rest types)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *svc-types* ',types)
     nil))

(defmacro defsvc-decl (number lisp-name name &rest plist)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *svc-decls* (sort (cons (list ,number ',lisp-name ,name ',plist)
                                   (remove ,number *svc-decls* :key #'first))
                             #'< :key #'first))
     ',lisp-name))
