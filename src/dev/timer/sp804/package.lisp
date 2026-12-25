;;;; package.lisp - the DEV.TIMER.SP804 package: ARM Dual-Timer Module (SP804).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.timer.sp804
  (:use :cl :core :lib :dev)
  (:export
    #:+sp804-timers+
    #:sp804 #:make-sp804 #:sp804-reset
    #:sp804-read #:sp804-write
    #:sp804-tick #:sp804-tick-timer
    #:sp804-irq #:sp804-combined-irq))
