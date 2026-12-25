;;;; package.lisp - the DEV.IO.I8237 package: reusable single-chip Intel 8237A 4-channel DMA controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.io.i8237
  (:use :cl :core :lib :dev)
  (:export
    #:+i8237-tc+ #:+i8237-none+
    #:+i8237-mode-demand+ #:+i8237-mode-single+ #:+i8237-mode-block+ #:+i8237-mode-cascade+
    #:+i8237-xfer-verify+ #:+i8237-xfer-write+ #:+i8237-xfer-read+
    #:i8237 #:make-i8237 #:i8237-reset #:i8237-read #:i8237-write
    #:i8237-set-word-mode #:i8237-set-page #:i8237-get-page #:i8237-set-dreq
    #:i8237-phys-addr #:i8237-cur-count #:i8237-masked-p #:i8237-cascade-p
    #:i8237-step-read #:i8237-step-write #:i8237-m2m-step))
