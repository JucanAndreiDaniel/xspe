;;;; package.lisp - the OpenRISC 1000 ISA package (src/isa/or1k/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.or1k
  (:use :cl :core)
  (:export #:or1k #:make-or1k #:or1k-r #:or1k-sr #:or1k-fpcsr
           #:or1k-maclo #:or1k-machi #:or1k-epcr #:or1k-esr #:or1k-eear #:or1k-ppc
           #:or1k-lr-valid #:or1k-lr-addr #:or1k-spr
           #:or1k-vr #:or1k-upr #:or1k-cpucfgr #:or1k-dmmucfgr #:or1k-immucfgr
           #:or1k-vr2 #:or1k-avr #:or1k-evbar #:or1k-aecr #:or1k-aesr
           #:or1k-dmmucr #:or1k-dmmupr #:or1k-immucr #:or1k-immupr
           #:or1k-dtlbmr #:or1k-dtlbtr #:or1k-itlbmr #:or1k-itlbtr
           #:or1k-picmr #:or1k-picsr #:or1k-ttmr #:or1k-ttcr
           #:or1k-sync-count #:or1k-sys-mode
           #:or1k-pc #:or1k-npc #:or1k-nnpc #:or1k-jmp #:or1k-exc #:or1k-trap-imm
           #:+or1k-tlb-sets+
           #:+sr-sm+ #:+sr-tee+ #:+sr-iee+ #:+sr-dce+ #:+sr-ice+ #:+sr-dme+ #:+sr-ime+
           #:+sr-lee+ #:+sr-ce+ #:+sr-f+ #:+sr-cy+ #:+sr-ov+ #:+sr-ove+ #:+sr-dsx+
           #:+sr-eph+ #:+sr-fo+ #:+sr-sumra+
           #:+exc-none+ #:+exc-illegal+ #:+exc-sys+ #:+exc-trap+ #:+exc-range+ #:+exc-cust+
           #:+exc-reset+ #:+exc-buserr+ #:+exc-dpf+ #:+exc-ipf+ #:+exc-tick+ #:+exc-align+
           #:+exc-int+ #:+exc-dtlb-miss+ #:+exc-itlb-miss+ #:+exc-fpe+
           #:+spr-vr+ #:+spr-upr+ #:+spr-cpucfgr+ #:+spr-dmmucfgr+ #:+spr-immucfgr+
           #:+spr-vr2+ #:+spr-avr+ #:+spr-evbar+ #:+spr-aecr+ #:+spr-aesr+
           #:+spr-npc+ #:+spr-sr+ #:+spr-ppc+ #:+spr-fpcsr+
           #:+spr-epcr+ #:+spr-eear+ #:+spr-esr+
           #:+spr-dmmucr+ #:+spr-dmmupr+ #:+spr-dtlbeir+
           #:+spr-immucr+ #:+spr-immupr+ #:+spr-itlbeir+
           #:+spr-maclo+ #:+spr-machi+ #:+spr-picmr+ #:+spr-picsr+ #:+spr-ttmr+ #:+spr-ttcr+
           #:or1k-load #:or1k-store #:or1k-spr-read #:or1k-spr-write
           #:or1k-supervisor-p #:or1k-pic-raise-irq #:or1k-pic-lower-irq #:or1k-tick-timer
           #:or1k-dmmu-translate #:or1k-immu-translate #:or1k-dtlb-inv #:or1k-itlb-inv
           #:or1k-sys-load #:or1k-sys-store #:or1k-sys-fetch
           #:or1k-exc-vector #:or1k-deliver-exception #:or1k-check-interrupts #:or1k-reset-sys
           #:or1k-encodings #:or1k-encoding #:or1k-feature
           #:or1k-execute #:or1k-decode #:or1k-fetch #:or1k-reset-pc
           #:or1k-step #:or1k-run #:or1k-step-sys #:or1k-run-sys
           #:or1k-emit32 #:or1k-assemble #:or1k-load-program
           #:or1k-insn-cost #:or1k-insn-cost-units))
