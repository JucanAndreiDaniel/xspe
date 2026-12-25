;;;; package.lisp - the DEV.IRQ.CLINT package: RISC-V Core-Local Interruptor (CLINT / ACLINT).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.irq.clint
  (:use :cl :core :lib :dev)
  (:export
    #:+clint-harts+
    #:clint #:make-clint #:clint-reset
    #:clint-read #:clint-write #:clint-read64 #:clint-write64
    #:clint-tick #:clint-advance #:clint-mtime
    #:clint-msip #:clint-mtip #:clint-msip-mask #:clint-mtip-mask))
