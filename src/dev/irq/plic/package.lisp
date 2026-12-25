;;;; package.lisp - the DEV.IRQ.PLIC package: RISC-V Platform-Level Interrupt Controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.irq.plic
  (:use :cl :core :lib :dev)
  (:export
    #:+plic-sources+ #:+plic-contexts+ #:+plic-words+
    #:plic #:make-plic #:plic-reset
    #:plic-read #:plic-write #:plic-set-irq
    #:plic-ctx-irq #:plic-ctx-irq-mask #:plic-pending-p))
