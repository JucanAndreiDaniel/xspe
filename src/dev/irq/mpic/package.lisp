;;;; package.lisp - the DEV.IRQ.MPIC package: OpenPIC / PowerPC MPIC interrupt controller.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.irq.mpic
  (:use :cl :core :lib :dev)
  (:export
    #:+mpic-cpus+ #:+mpic-sources+ #:+mpic-timers+ #:+mpic-ipis+
    #:mpic #:make-mpic #:mpic-reset
    #:mpic-read #:mpic-write #:mpic-set-irq #:mpic-tick
    #:mpic-cpu-irq #:mpic-cpu-irq-mask))
