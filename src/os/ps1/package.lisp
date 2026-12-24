;;;; package.lisp - the OS.PS1 package: what the PS1's BIOS is to a program, whichever side of it is ours.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :os.ps1
  (:use :cl)
  (:export #:defsvc-decl #:*svc-decls* #:svc-decl #:svc-decl-by-name #:svc-arg))
