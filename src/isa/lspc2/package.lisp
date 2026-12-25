;;;; package.lisp - the ISA.LSPC2 package: the picture of the LSPC2 video processor.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.lspc2
  (:use :cl :core)
  (:export #:picture #:make-picture #:picture-step))
