;;;; package.lisp - the DEV.IRQ.PL190 package: ARM PrimeCell PL190 Vectored Interrupt Controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.irq.pl190
  (:use :cl :core :lib :dev)
  (:export
    #:+pl190-sources+ #:+pl190-slots+
    #:pl190 #:make-pl190 #:pl190-reset
    #:pl190-read #:pl190-write #:pl190-set-irq
    #:pl190-irq-p #:pl190-fiq-p))
