;;;; package.lisp - the DEV.AUDIO.FM package: shared Yamaha FM synthesis core.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.fm
  (:use :cl :core)
  (:export
    ;; Lookup tables
    #:*fm-qsin* #:*fm-exp64* #:*fm-slot-from-reg*
    ;; Operator waveform, attenuation, feedback & clamping
    #:fm-reg-slot #:fm-sine #:fm-atten #:fm-sin-eval
    #:fm-feedback #:fm-mul-inc #:fm-clamp16
    #:fm-keycode #:fm-detune #:*fm-detune-tab*
    ;; Shared 4-op key-on/off, ADSR envelope & algorithm routing
    #:fm-key-slots #:fm-step-op-eg-val #:fm-step-op-eg #:fm-eval-4op-alg
    ;; A chip's operators, declared
    #:deffm #:fm-facts #:*fm-algorithms*
    ;; Shared OPM/OPN Timer A (10-bit) & Timer B (8-bit /16)
    #:fm-timers #:make-fm-timers #:fm-timers-reset
    #:fm-timers-status #:fm-timers-tctrl
    #:fm-timers-write-ta-hi #:fm-timers-write-ta-lo #:fm-timers-write-tb
    #:fm-timers-write-ctrl #:fm-timers-step #:fm-timers-irq-p))
