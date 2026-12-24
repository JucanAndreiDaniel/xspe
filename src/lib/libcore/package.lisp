;;;; package.lisp - LIBCORE: Rust's core library, declared once.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :libcore
  (:use :cl :core)
  (:export #:defcore #:*core-table*))

(in-package :libcore)
