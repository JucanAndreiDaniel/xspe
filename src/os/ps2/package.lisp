;;;; package.lisp - the OS.PS2 packages: what the PS2's kernels are to a program, whichever side of them is ours.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The tables are apart: the EE kernel's syscalls, the IOP kernel's library exports and the functions of the
;;;; IOP's RPC servers, which the EE calls through the SIF.

(defpackage :os.ps2
  (:use :cl)
  (:export #:defsvc-decl #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg))

(defpackage :os.ps2.iop
  (:use :cl)
  (:export #:defsvc-decl #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg))

(defpackage :os.ps2.rpc
  (:use :cl)
  (:export #:defsvc-decl #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg))
