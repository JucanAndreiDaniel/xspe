;;;; package.lisp - the DEV.NET.RTL8139 package: Realtek RTL8139 Fast Ethernet controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.net.rtl8139
  (:use :cl :core :lib :dev)
  (:export
    #:rtl8139 #:make-rtl8139 #:rtl8139-reset #:rtl8139-set-mac
    #:rtl8139-read #:rtl8139-write #:rtl8139-read-part #:rtl8139-write-part
    #:rtl8139-line #:rtl8139-receive
    #:rtl8139-dma-read8 #:rtl8139-dma-write8 #:rtl8139-tx-hook
    #:rtl8139-tx-frames #:rtl8139-rx-frames))
