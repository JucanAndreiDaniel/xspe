;;;; package.lisp - the DEV.IRQ.AIA package: RISC-V Advanced Interrupt Architecture (APLIC + IMSIC).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.irq.aia
  (:use :cl :core :lib :dev)
  (:export
    #:+imsic-eids+ #:+imsic-words+
    #:imsic #:make-imsic #:imsic-reset
    #:imsic-mmio-read #:imsic-mmio-write
    #:imsic-csr-read #:imsic-csr-write
    #:imsic-deliver #:imsic-topei #:imsic-claim #:imsic-irq-p
    #:+aplic-sources+ #:+aplic-idcs+
    #:aplic #:make-aplic #:aplic-reset
    #:aplic-read #:aplic-write #:aplic-set-irq
    #:aplic-idc-irq #:aplic-idc-irq-mask
    #:aplic-take-msi #:aplic-deliver-imsic))
