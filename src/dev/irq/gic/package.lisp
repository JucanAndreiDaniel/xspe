;;;; package.lisp - the DEV.IRQ.GIC package: Arm's Generic Interrupt Controller, version 2, as the GIC-400 is.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :dev.irq.gic
  (:use :cl :core :lib :dev)
  (:export
    #:+gic-ids+ #:+gic-cpus+ #:gic #:make-gic #:gic-reset
    #:gic-dist-read #:gic-dist-write #:gic-cpu-read #:gic-cpu-write
    #:gic-ppi #:gic-spi #:gic-irq #:gic-fiq #:gic-irq-out #:gic-fiq-out #:gic-update))
