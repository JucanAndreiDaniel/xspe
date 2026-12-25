;;;; package.lisp - the DEV.NET.E1000 package: Intel 82540EM / 8254x Gigabit Ethernet controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.net.e1000
  (:use :cl :core :lib :dev)
  (:export
    #:e1000 #:make-e1000 #:e1000-reset #:e1000-set-mac
    #:e1000-read #:e1000-write #:e1000-read-part #:e1000-write-part
    #:e1000-line #:e1000-receive #:e1000-poll-tx
    #:e1000-dma-read8 #:e1000-dma-write8 #:e1000-tx-hook
    #:e1000-tx-frames #:e1000-rx-frames))
