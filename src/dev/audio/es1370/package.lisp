;;;; package.lisp - the DEV.AUDIO.ES1370 package: Ensoniq AudioPCI ES1370 sound card.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.es1370
  (:use :cl :core :lib :dev)
  (:export
    #:es1370 #:make-es1370 #:es1370-reset #:es1370-line #:es1370-step
    #:es1370-read #:es1370-write #:es1370-read-part #:es1370-write-part
    #:es1370-dma-read8 #:es1370-dma-write8 #:es1370-sample-out
    #:es1370-codec-reg #:es1370-last-l #:es1370-last-r #:es1370-frames-played))
