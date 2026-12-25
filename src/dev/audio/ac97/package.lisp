;;;; package.lisp - the DEV.AUDIO.AC97 package: Intel ICH AC'97 Audio Controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.ac97
  (:use :cl :core :lib :dev)
  (:export
    #:ac97 #:make-ac97 #:ac97-reset #:ac97-line #:ac97-step
    #:ac97-nam-read #:ac97-nam-write #:ac97-nam-read-part #:ac97-nam-write-part
    #:ac97-nabm-read #:ac97-nabm-write #:ac97-nabm-read-part #:ac97-nabm-write-part
    #:ac97-dma-read8 #:ac97-dma-write8 #:ac97-sample-out
    #:ac97-last-l #:ac97-last-r #:ac97-frames-played))
