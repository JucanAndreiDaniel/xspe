;;;; package.lisp - the DEV.IRQ.NVIC package: ARMv7-M / ARMv8-M NVIC, SCB, and SysTick.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.irq.nvic
  (:use :cl :core :lib :dev)
  (:export
    #:+nvic-irqs+ #:+nvic-excs+
    #:+exc-nmi+ #:+exc-hardfault+ #:+exc-memmanage+ #:+exc-busfault+
    #:+exc-usagefault+ #:+exc-svcall+ #:+exc-debugmon+ #:+exc-pendsv+ #:+exc-systick+
    #:nvic #:make-nvic #:nvic-reset
    #:nvic-read #:nvic-write
    #:nvic-set-irq #:nvic-set-exc-pending #:nvic-systick-tick
    #:nvic-pending-exc #:nvic-ack-exc #:nvic-ret-exc
    #:nvic-vtor #:nvic-sysresetreq-p))
