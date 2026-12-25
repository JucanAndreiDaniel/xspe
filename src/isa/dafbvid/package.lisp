;;;; package.lisp - the ISA.DAFBVID package: Quadra 800 DAFB framebuffer picture.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.dafbvid
  (:use :cl :core)
  (:export #:screen #:make-screen #:screen-step
           #:+screen-width+ #:+screen-height+ #:+screen-steps+
           #:+mode-blank+ #:+mode-1bpp+ #:+mode-8bpp+ #:+mode-16bpp+ #:+mode-32bpp+))
