;;;; package.lisp - the DEV.TIMER.PL031 package: ARM PrimeCell PL031 Real Time Clock.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.timer.pl031
  (:use :cl :core :lib :dev)
  (:export
    #:pl031 #:make-pl031 #:pl031-reset
    #:pl031-read #:pl031-write
    #:pl031-set-epoch #:pl031-tick #:pl031-advance
    #:pl031-counter #:pl031-irq-p))
