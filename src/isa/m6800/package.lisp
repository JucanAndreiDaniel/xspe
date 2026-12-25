;;;; package.lisp - the ISA.M6800 package: the Motorola MC6800 / MC6801 / MC6803 CPU.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.m6800
  (:use :cl :core)
  (:export
    #:m6800 #:make-m6800 #:m6800-p #:copy-m6800
    #:m6800-a #:m6800-b #:m6800-x #:m6800-sp #:m6800-cc #:m6800-pc #:m6800-npc
    #:m6800-irq #:m6800-nmi #:m6800-nmilast #:m6800-ocf #:m6800-tof #:m6800-icf #:m6800-sci
    #:m6800-wai #:m6800-slp #:m6800-sys-mode
    #:m6800-tcsr #:m6800-frc #:m6800-ocr #:m6800-icr #:m6800-rmcr #:m6800-trcsr
    #:m6800-rdr #:m6800-tdr #:m6800-ramcr #:m6800-io-regs
    #:m6800-cycles #:m6800-exc #:m6800-refused
    #:m6800-d #:m6800-set-d
    #:+cc-c+ #:+cc-v+ #:+cc-z+ #:+cc-n+ #:+cc-i+ #:+cc-h+ #:+cc-fixed+
    #:+tcsr-olvl+ #:+tcsr-iedg+ #:+tcsr-etoi+ #:+tcsr-eoci+ #:+tcsr-eici+
    #:+tcsr-tof+ #:+tcsr-ocf+ #:+tcsr-icf+
    #:+trcsr-wu+ #:+trcsr-te+ #:+trcsr-tie+ #:+trcsr-re+ #:+trcsr-rie+
    #:+trcsr-tdre+ #:+trcsr-orfe+ #:+trcsr-rdrf+
    #:+vec-trap+ #:+vec-sci+ #:+vec-tof+ #:+vec-ocf+ #:+vec-icf+
    #:+vec-irq+ #:+vec-swi+ #:+vec-nmi+ #:+vec-reset+
    ;; the bus interface (bus.lisp), defined again by the machine
    #:m6800-bus-read8 #:m6800-bus-write8
    ;; memory helpers
    #:m6800-rd8 #:m6800-wr8 #:m6800-rd16 #:m6800-wr16
    ;; the guest role (exec.lisp, sys.lisp)
    #:m6800-decode #:m6800-execute
    #:m6800-reset #:m6800-step #:m6800-run
    #:m6800-update-internal-irqs #:m6800-timer-tick #:m6800-timer-capture #:m6800-sci-rx
    #:m6800-io-read #:m6800-io-write
    #:m6800-raise-irq #:m6800-clear-irq #:m6800-raise-nmi #:m6800-clear-nmi #:m6800-take-trap
    #:m6800-reset-sys #:m6800-step-sys #:m6800-run-sys
    ;; assembler helper (asm.lisp)
    #:m6800-assemble))
