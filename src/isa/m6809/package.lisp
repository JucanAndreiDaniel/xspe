;;;; package.lisp - the ISA.M6809 package: the Motorola MC6809 CPU.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.m6809
  (:use :cl :core)
  (:export
    #:m6809 #:make-m6809 #:m6809-p #:copy-m6809
    #:m6809-a #:m6809-b #:m6809-e #:m6809-f #:m6809-v #:m6809-md
    #:m6809-x #:m6809-y #:m6809-u #:m6809-s
    #:m6809-dp #:m6809-cc #:m6809-pc #:m6809-npc
    #:m6809-irq #:m6809-firq #:m6809-nmi #:m6809-nmilast #:m6809-nmi-armed
    #:m6809-cwai #:m6809-sync #:m6809-sys-mode #:m6809-cycles #:m6809-exc #:m6809-refused
    #:m6809-d #:m6809-set-d #:m6809-w #:m6809-set-w #:m6809-q #:m6809-set-q
    #:+cc-c+ #:+cc-v+ #:+cc-z+ #:+cc-n+ #:+cc-i+ #:+cc-h+ #:+cc-f+ #:+cc-e+
    #:+md-nm+ #:+md-fm+ #:+md-il+ #:+md-dz+
    #:+vec-trap+ #:+vec-swi3+ #:+vec-swi2+ #:+vec-firq+ #:+vec-irq+ #:+vec-swi+ #:+vec-nmi+ #:+vec-reset+
    ;; the bus interface (bus.lisp), defined again by the machine
    #:m6809-bus-read8 #:m6809-bus-write8
    ;; system & interrupt helpers (sys.lisp)
    #:m6809-take-nmi #:m6809-take-firq #:m6809-take-irq #:m6809-take-trap #:m6809-check-irqs
    #:m6809-divd #:m6809-divq
    #:m6809-raise-irq #:m6809-clear-irq #:m6809-raise-firq #:m6809-clear-firq
    #:m6809-raise-nmi #:m6809-clear-nmi
    ;; the guest role (exec.lisp)
    #:m6809-decode #:m6809-execute
    #:m6809-reset #:m6809-reset-sys #:m6809-step #:m6809-run #:m6809-step-dt #:m6809-report-stop #:m6809-step-or-fault
    ;; assembler helper (asm.lisp)
    #:m6809-assemble))
