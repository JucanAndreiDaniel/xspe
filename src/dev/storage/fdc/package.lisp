;;;; package.lisp - the DEV.STORAGE.FDC package: Intel 82077AA / NEC uPD765 floppy disk controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.storage.fdc
  (:use :cl :core :lib :dev :dev.storage.blk)
  (:export
    #:+fdc-drives+ #:+fdc-phase-cmd+ #:+fdc-phase-exec+ #:+fdc-phase-res+
    #:fdc #:make-fdc #:fdc-reset #:fdc-read #:fdc-write
    #:fdc-attach #:fdc-detach #:fdc-set-geom #:fdc-set-wp
    #:fdc-dma-req-p #:fdc-dma-read #:fdc-dma-write #:fdc-tc
    #:fdc-phase #:fdc-st0 #:fdc-st1 #:fdc-st2 #:fdc-st3))
