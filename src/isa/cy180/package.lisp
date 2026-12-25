;;;; package.lisp - CDC Cyber 180 64-bit Virtual State ISA package (:isa.cy180).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.cy180
  (:use :cl :core)
  (:export
   ;; State struct and accessors
   #:cy180 #:make-cy180
   #:cy180-x #:cy180-a #:cy180-p #:cy180-np
   #:cy180-mon #:cy180-pm #:cy180-pmask #:cy180-tcond
   #:cy180-asid #:cy180-tpva #:cy180-exc #:cy180-exc-code #:cy180-state170
   #:cy180-sys-mode #:cy180-mmu-en #:cy180-stba #:cy180-stlen #:cy180-ptba #:cy180-ptlen
   #:cy180-page-shift #:cy180-key #:cy180-mon-xpva #:cy180-job-xpva #:cy180-trap-base
   #:cy180-int-en #:cy180-int-mask #:cy180-int-pend #:cy180-fault-pva
   #:cy180-tlb-tag #:cy180-tlb-val #:cy180-clock #:cy180-timer-cmp
   ;; Exception constants
   #:+exc-none+ #:+exc-illegal+ #:+exc-halt+ #:+exc-trap+ #:+exc-exchange+
   #:+exc-prot-fault+ #:+exc-seg-fault+ #:+exc-div-zero+ #:+exc-overflow+
   #:+exc-page-fault+ #:+exc-priv+ #:+exc-irq+
   #:+cy180-tlb-sets+ #:+cy180-acc-read+ #:+cy180-acc-write+ #:+cy180-acc-exec+
   #:+cy180-ring-mon+ #:+cy180-ring-max+
   ;; Condition flag bits (Processor Mode / Condition flags)
   #:+pm-z+ #:+pm-n+ #:+pm-c+ #:+pm-v+ #:+pm-fp+
   ;; PVA helpers
   #:cy180-pva-ring #:cy180-pva-seg #:cy180-pva-off
   #:cy180-make-pva #:cy180-pva-add
   ;; MMU & system mode (mmu.lisp, sys.lisp)
   #:cy180-tlb-flush #:cy180-tlb-inv #:cy180-cur-ring #:cy180-effective-ring
   #:cy180-make-seg-desc #:cy180-make-pte #:cy180-mmu-translate
   #:cy180-sys-load #:cy180-sys-store #:cy180-sys-fetch16
   #:cy180-exchange #:cy180-raise-irq #:cy180-clear-irq #:cy180-tick-clock
   #:cy180-deliver-exception #:cy180-check-interrupts #:cy180-reset-sys
   ;; Memory & bus hooks
   #:cy180-load #:cy180-store
   #:cy180-vmem-read8 #:cy180-vmem-read16 #:cy180-vmem-read32 #:cy180-vmem-read64
   #:cy180-vmem-write8 #:cy180-vmem-write16 #:cy180-vmem-write32 #:cy180-vmem-write64
   ;; Instruction length, decode, execute, step and run loop
   #:cy180-insn-len #:cy180-fetch
   #:cy180-decode #:cy180-execute #:cy180-reset #:cy180-step #:cy180-run
   #:cy180-step-sys #:cy180-run-sys
   ;; Assembler and emitter
   #:cy180-assemble #:cy180-load-program #:cy180-emit16
   ;; Generic CPU cost helpers
   #:cy180-insn-cost #:cy180-insn-cost-units))
