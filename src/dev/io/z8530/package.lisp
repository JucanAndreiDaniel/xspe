;;;; package.lisp - the DEV.IO.Z8530 package: Zilog Z8530 / Z85C30 SCC dual serial controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.io.z8530
  (:use :cl :core :lib :dev)
  (:export
    #:+z8530-ch-a+ #:+z8530-ch-b+
    #:z8530 #:make-z8530 #:z8530-reset #:z8530-read #:z8530-write
    #:z8530-ctrl-read #:z8530-ctrl-write #:z8530-data-read #:z8530-data-write
    #:z8530-receive #:z8530-take-tx #:z8530-set-modem #:z8530-iack
    #:z8530-baud-tc #:z8530-wr-get #:z8530-rr-get))
