;;;; package.lisp - the DEV.TIMER.GOLDFISH package: Android / QEMU Goldfish Real Time Clock.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.timer.goldfish
  (:use :cl :core :lib :dev)
  (:export
    #:goldfish-rtc #:make-goldfish-rtc #:goldfish-rtc-reset
    #:goldfish-rtc-read #:goldfish-rtc-write
    #:goldfish-rtc-set-epoch #:goldfish-rtc-tick #:goldfish-rtc-advance
    #:goldfish-rtc-time-ns #:goldfish-rtc-irq-p))
