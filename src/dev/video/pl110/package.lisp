;;;; package.lisp - the DEV.VIDEO.PL110 package: ARM PrimeCell PL110 / PL111 Color LCD Controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.video.pl110
  (:use :cl :core :lib :dev :dev.video.fb)
  (:export
    #:+pl110-variant+ #:+pl111-variant+
    #:+pl110-int-fuf+ #:+pl110-int-lnbu+ #:+pl110-int-vcomp+ #:+pl110-int-mberr+
    #:pl110 #:make-pl110 #:pl110-reset #:pl110-set-variant
    #:pl110-read #:pl110-write #:pl110-vblank #:pl110-palette-entry))
