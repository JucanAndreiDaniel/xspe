;;;; package.lisp - the DEV.AUDIO.HDA package: Intel High Definition Audio (HDA) controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.hda
  (:use :cl :core :lib :dev)
  (:export
    #:hda #:make-hda #:hda-reset #:hda-line #:hda-step
    #:hda-read #:hda-write #:hda-read-part #:hda-write-part
    #:hda-dma-read8 #:hda-dma-write8 #:hda-sample-out
    #:hda-last-l #:hda-last-r #:hda-frames-played #:hda-verbs-handled))
