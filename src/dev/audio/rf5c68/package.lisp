;;;; package.lisp - the DEV.AUDIO.RF5C68 package: the Ricoh RF5C68's eight PCM voices.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.rf5c68
  (:use :cl :core)
  (:export
    #:rf5c68-reset #:rf5c68-write #:rf5c68-mem-read #:rf5c68-mem-write
    #:rf5c68-step #:rf5c68-left #:rf5c68-right
    #:*rf-ram* #:*rf-addr* #:*rf-on* #:*rf-enable*))
