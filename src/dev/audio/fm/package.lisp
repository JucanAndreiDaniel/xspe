;;;; package.lisp - the DEV.AUDIO.FM package: shared Yamaha FM synthesis core.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.fm
  (:use :cl :core)
  (:export
    ;; Lookup tables
    #:*fm-qsin* #:*fm-exp64* #:*fm-sin10* #:*fm-exp10* #:*fm-slot-from-reg*
    #:*fm-detune-tab* #:*fm-lfo-div* #:*fm-pm-tab*
    ;; Operator waveform, attenuation, feedback, LFO, phase & clamping
    #:fm-reg-slot #:fm-sine #:fm-atten #:fm-sin-eval #:fm-wave10
    #:fm-feedback #:fm-mul-inc #:fm-clamp16
    #:fm-keycode #:fm-ksr #:fm-detune #:fm-opn-phase-inc
    #:fm-lfo-am #:fm-lfo-am-atten #:fm-lfo-pm-delta
    ;; The OPM's and OPN's envelope (including OPN2 SSG-EG) & algorithm routing
    #:fm-eg-rate #:fm-eg-inc #:fm-eg-next #:fm-step-op-eg
    #:fm-ssg-eg-level #:fm-eg-next-ssg #:fm-step-op-eg-ssg
    #:fm-eval-4op-alg
    ;; A chip's operators, declared
    #:deffm #:fm-facts #:*fm-algorithms*
    ;; Shared OPM/OPN Timer A (10-bit) & Timer B (8-bit /16)
    #:fm-timers #:make-fm-timers #:fm-timers-reset
    #:fm-timers-status #:fm-timers-tctrl
    #:fm-timers-write-ta-hi #:fm-timers-write-ta-lo #:fm-timers-write-tb
    #:fm-timers-write-ctrl #:fm-timers-step #:fm-timers-irq-p))
