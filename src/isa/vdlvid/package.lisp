;;;; package.lisp - the ISA.VDLVID package: 3DO VDL 320x240 RGB555 scanout picture.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.vdlvid
  (:use :cl :core)
  (:export #:screen #:make-screen #:screen-step
           #:+screen-width+ #:+screen-height+ #:+screen-steps+
           #:+mode-fill+ #:+mode-linear+ #:+mode-lrform+))
