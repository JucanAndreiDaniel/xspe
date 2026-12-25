;;;; package.lisp - the ISA.CDC48 package: the CDC 1604's line, 48-bit words of two 24-bit instructions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.cdc48
  (:use :cl :core)
  ;; one's complement as this machine's adder does it, not core's of the same name (core/non2c.lisp)
  (:shadow #:oc-add #:oc-sub)
  (:export
    #:cdc48-models #:cdc48-model-isa #:with-cdc48-model #:cdc48-model-prop #:cdc48-sym #:cdc1604 #:cdc3600 #:cdc3300
    #:cdc48 #:make-cdc48 #:copy-cdc48 #:cdc48-a #:cdc48-q #:cdc48-b #:cdc48-pc #:cdc48-npc
    #:cdc48-ob #:cdc48-ib #:cdc48-protect #:cdc48-bounds-lo #:cdc48-bounds-hi
    #:cdc48-reloc #:cdc48-pif #:cdc48-translate24 #:cdc48-pif-check
    #:cdc48-fault #:cdc48-keys #:cdc48-stop #:cdc48-exc #:cdc48-refused #:cdc48-clock #:cdc48-init-cpu
    #:cdc48-sys-mode #:cdc48-mon #:cdc48-reloc-base #:cdc48-reloc-limit
    #:cdc48-int-en #:cdc48-int-mask #:cdc48-int-pend #:cdc48-int-vec-base
    #:cdc48-saved-p #:cdc48-saved-ob #:cdc48-saved-ib #:cdc48-saved-mon
    #:cdc48-ch-active #:cdc48-ch-dir #:cdc48-ch-addr #:cdc48-ch-rem
    #:cdc48-ch-func #:cdc48-ch-status #:cdc48-ch-data #:cdc48-ch-ready
    #:+stop-run+ #:+stop-fault+ #:+stop-sls+ #:+fault-overflow+ #:+fault-divide+ #:+fault-shift+
    #:+fault-exponent+ #:+fault-bounds+ #:+refused-float+ #:+refused-io+
    #:+cdc48-max-chans+ #:+ch-idle+ #:+ch-in+ #:+ch-out+
    #:+irq-chan0+ #:+irq-overflow+ #:+irq-divide+ #:+irq-shift+ #:+irq-exponent+
    #:+irq-bounds+ #:+irq-protect+ #:+irq-illegal+ #:+irq-monitor+ #:+irq-clock+
    ;; MMU & system mode (mmu.lisp, sys.lisp)
    #:cdc48-set-banks #:cdc48-set-bounds #:cdc48-set-reloc #:cdc48-pif-load
    #:cdc48-bounds-fault #:cdc48-translate48 #:cdc48-sys-read48 #:cdc48-sys-write48
    #:cdc48-sys-read24 #:cdc48-sys-write24
    #:cdc48-raise-irq #:cdc48-clear-irq #:cdc48-sync-fault-irqs #:cdc48-deliver-irq #:cdc48-return-monitor
    #:cdc48-sys-chan-active #:cdc48-sys-chan-start #:cdc48-sys-chan-disconnect #:cdc48-sys-chan-step
    #:cdc48-dev-put #:cdc48-dev-get #:cdc48-dev-set-status
    #:cdc48-sys-exf #:cdc48-reset-sys
    #:cdc48-encodings #:cdc48-encoding #:cdc48-cycles
    #:cdc48-exf-select #:cdc48-exf-sense #:cdc48-transfer
    #:cdc48-assemble #:cdc48-encoder-name #:cdc48-emit #:+enc-refused+ #:cdc48-insn-cost-units))
