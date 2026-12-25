;;;; package.lisp - the DEV.MISC.EDU package: QEMU edu educational PCI test device.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.misc.edu
  (:use :cl :core :lib :dev :dev.bus.pci)
  (:export
    #:+edu-ident+ #:+edu-dma-base+ #:+edu-dma-size+
    #:+edu-dma-run+ #:+edu-dma-dir-from-dev+ #:+edu-dma-irq+
    #:edu #:make-edu #:edu-reset #:edu-read #:edu-write
    #:edu-pci-read #:edu-pci-write #:edu-cfg #:edu-pirq #:edu-buf))
