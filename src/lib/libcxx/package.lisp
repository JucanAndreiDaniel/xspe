;;;; package.lisp - LIBCXX: the C++23 library's entities, declared once as the draft says them.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :libcxx
  (:use :cl :core :libc)
  (:export #:defcxx #:cxx-check #:cxx-count #:*cxx-headers*))

(in-package :libcxx)
