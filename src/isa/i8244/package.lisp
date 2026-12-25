;;;; package.lisp - the ISA.I8244 package: the picture of the Intel 8244/8245 VDC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.i8244
  (:use :cl :core)
  (:export #:picture #:make-picture #:picture-step))
