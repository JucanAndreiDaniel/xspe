;;;; package.lisp - the DEV.NET.PCNET package: AMD Am79C970A PCnet-PCI II Ethernet controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.net.pcnet
  (:use :cl :core :lib :dev)
  (:export
    #:pcnet #:make-pcnet #:pcnet-reset #:pcnet-set-mac
    #:pcnet-read #:pcnet-write #:pcnet-line
    #:pcnet-csr-read #:pcnet-csr-write #:pcnet-bcr-read #:pcnet-bcr-write
    #:pcnet-poll-tx #:pcnet-receive
    #:pcnet-dma-read8 #:pcnet-dma-write8 #:pcnet-tx-hook
    #:pcnet-tx-frames #:pcnet-rx-frames))
