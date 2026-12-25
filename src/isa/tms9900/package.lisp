;;;; package.lisp - the ISA.TMS9900 package: Texas Instruments TMS9900 16-bit CPU.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.tms9900
  (:use :cl :core)
  (:export
    #:tms9900 #:make-tms9900 #:tms9900-p #:copy-tms9900
    #:tms9900-wp #:tms9900-pc #:tms9900-npc #:tms9900-st
    #:tms9900-idle #:tms9900-irq-pend #:tms9900-irq-level
    #:tms9900-cycles #:tms9900-exc #:tms9900-refused
    #:tms9900-sys-mode #:tms9900-irq-mask #:tms9900-trap-cause #:tms9900-fault-addr
    #:tms9900-dec-latch #:tms9900-dec-val #:tms9900-dec-en #:tms9900-cru-flags
    #:tms9900-ms-en #:tms9900-ms-active #:tms9900-ms-opcode #:tms9900-lds-pend #:tms9900-ldd-pend
    #:tms9900-mapper-en #:tms9900-map-regs
    #:+st-lgt+ #:+st-agt+ #:+st-eq+ #:+st-c+ #:+st-ov+ #:+st-op+ #:+st-x+
    #:+st-p+ #:+st-m+ #:+st-w+ #:+st-ovie+ #:+st-im-mask+
    #:tms9900 #:tms9995 #:tms99000
    #:+trap-none+ #:+trap-mid+ #:+trap-priv+ #:+trap-ovf+ #:+trap-map+
    #:+map-wp+ #:+map-valid+ #:+exc-refused+ #:+exc-priv+ #:+exc-map+ #:+exc-mid+
    ;; bus, Macrostore & CRU callbacks (bus.lisp), redefined by machines
    #:*tms9900-cru-bits* #:*tms9900-macrostore*
    #:tms9900-read8 #:tms9900-write8 #:tms9900-read16 #:tms9900-write16
    #:tms9900-phys-read8 #:tms9900-phys-write8 #:tms9900-ms-read8 #:tms9900-ms-write8
    #:tms9900-cru-read #:tms9900-cru-write
    ;; TIM99610 mapper & privilege helpers (mmu.lisp)
    #:tms-user-mode-p #:tms-priv-check #:tms-cru-priv-check
    #:tms9900-map-set #:tms9900-map-get #:tms9900-map-enable #:tms-map-translate
    #:tms-mem-read8 #:tms-mem-write8 #:tms-mem-read16 #:tms-mem-write16
    ;; workspace register helpers & guest execution (exec.lisp)
    #:tms9900-reg-read #:tms9900-reg-write
    #:tms9900-decode #:tms9900-execute
    #:tms9900-reset #:tms9900-irq #:tms9900-step #:tms9900-run
    ;; system mode: 16-level IRQs, Decrementer, Macrostore, Traps (sys.lisp)
    #:tms9900-raise-irq #:tms9900-clear-irq #:tms9900-set-decrementer
    #:tms-enter-macrostore
    #:tms9900-reset-sys #:tms9900-step-sys #:tms9900-run-sys
    #:tms9995-reset-sys #:tms9995-step-sys #:tms9995-run-sys
    #:tms99000-reset-sys #:tms99000-step-sys #:tms99000-run-sys
    ;; compile-time assembler (asm.lisp)
    #:tms9900-assemble))
