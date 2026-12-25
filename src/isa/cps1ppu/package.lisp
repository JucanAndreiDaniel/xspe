;;;; package.lisp - the ISA.CPS1PPU package: the picture of the CPS-A/B PPU.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.cps1ppu
  (:use :cl :core)
  (:export #:picture #:make-picture #:picture-step))
