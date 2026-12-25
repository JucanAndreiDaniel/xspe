;;;; package.lisp - the DEV.VIDEO.FB package: a scanout, the surface a display engine shows.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.video.fb
  (:use :cl :core :lib :dev)
  (:export
    #:+fb-argb8888+ #:+fb-abgr8888+ #:+fb-rgb565+ #:+fb-bgr565+ #:+fb-rgb555+ #:+fb-bgr555+
    #:fb #:make-fb #:fb-addr #:fb-width #:fb-height
    #:fb-stride #:fb-format #:fb-enabled #:fb-frames #:fb-bpp #:fb-rgba #:fb-shown-p #:fb-copy-rgba #:fb-hash #:fb-hash-pixel))
