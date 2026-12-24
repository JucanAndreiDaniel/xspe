;;;; package.lisp - the DEV.AUDIO.SB16 package: Creative's Sound Blaster cards: the DSP, the mixer, the OPL, the MPU-401 UART.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.audio.sb16
  (:use :cl :core :lib :dev :dev.bus.isa :dev.audio.opl)
  (:export
    #:sb #:make-sb #:sb-reset #:sb-read #:sb-write #:sb-catch-up #:sb-line #:sb-next #:sb-take
    #:sb-card #:sb-opl #:sb-version #:sb-mpu-read #:sb-mpu-write #:sb-midi-count
    #:+sb-v1+ #:+sb-v2+ #:+sb-pro+ #:+sb-pro2+ #:+sb-16+
    ;; for the tests and the hosts
    #:sb-dsp-rate #:sb-irq-status #:sb-dac-l #:sb-dac-r #:sb-dsp-src #:sb-mixreg #:sb-frames
    #:sb-gain #:sb-refused))
