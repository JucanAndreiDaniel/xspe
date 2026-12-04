;;;; package.lisp - the DEV.SPU package: the voices of the PlayStation sound chips (the PS1's SPU, the PS2's SPU2).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.spu
  (:use :cl :core)
  (:export
    #:spu-voices #:make-spu-voices #:spuv-addr #:spuv-repeat #:spuv-env #:spuv-out #:spuv-phase #:spuv-buf
    #:spuv-block #:spuv-endx #:spuv-noise #:spuv-counter
    #:spuv-reset #:spuv-key-on #:spuv-key-off #:spuv-decode #:spuv-next-address #:spuv-envelope
    #:spuv-step #:spuv-sample #:spuv-advance #:spuv-noise-step
    #:spu-volume-level #:adpcm-pos #:adpcm-neg #:clamp16))
