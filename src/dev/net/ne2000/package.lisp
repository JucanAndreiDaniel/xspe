;;;; package.lisp - the DEV.NET.NE2000 package: National Semiconductor DP8390 / NE2000 Ethernet NIC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.net.ne2000
  (:use :cl :core :lib :dev)
  (:export
    #:ne2000 #:make-ne2000 #:ne2000-reset #:ne2000-set-mac
    #:ne2000-read #:ne2000-write #:ne2000-line #:ne2000-receive
    #:ne2000-tx-hook #:ne2000-tx-frames #:ne2000-rx-frames))
