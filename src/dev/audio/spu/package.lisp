;;;; package.lisp - the DEV.AUDIO.SPU package: the voices of the PlayStation sound chips (the PS1's SPU, the PS2's SPU2).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.spu
  (:use :cl :core)
  (:export
    #:spu-voices #:make-spu-voices #:spuv-addr #:spuv-repeat #:spuv-env #:spuv-out #:spuv-phase #:spuv-buf
    #:spuv-block #:spuv-endx #:spuv-noise #:spuv-noise-timer #:spuv-counter #:spuv-flags
    #:spuv-reset #:spuv-key-on #:spuv-key-off #:spuv-decode #:spuv-next-address
    #:define-spu-voice #:spuv-noise-step #:spuv-voice-silent-p
    #:spu-volume-level #:clamp16))
