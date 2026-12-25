;;;; package.lisp - the DEV.AUDIO.YM2612 package: Yamaha YM2612 (OPN2) 6-channel stereo FM + DAC sound chip.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.ym2612
  (:use :cl :core :dev.audio.fm)
  (:export
    #:*ym-reg* #:*ym-addr* #:*ym-status* #:*ym-ctl*
    #:*ym-eg* #:*ym-eg-state* #:*ym-ssg-inv* #:*ym-lfo-cnt*
    #:*ym-out-l* #:*ym-out-r*
    #:ym2612-reset #:ym2612-read #:ym2612-write #:ym2612-reg-write
    #:ym2612-irq-p #:ym2612-step #:ym2612-sample-l #:ym2612-sample-r
    #:ym2612-phase-inc #:ym2612-lfo-am #:ym2612-lfo-pm-delta))
