;;;; package.lisp - the ARC ISA package (src/isa/arc/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.arc
  (:use :cl :core)
  (:export #:arc #:make-arc #:arc-gpr #:arc-status #:arc-pc #:arc-npc #:arc-exc
           #:arc-aux #:arc-limm0 #:arc-limm1
           #:arc-dly #:arc-dtarget #:arc-dtaken #:arc-dcall #:arc-indelay
           #:arc-lp-start #:arc-lp-end #:arc-res-addr #:arc-res-ok
           #:arc-eret #:arc-erbta #:arc-erstatus #:arc-ecr #:arc-efa
           #:arc-status32-p0 #:arc-aux-irq-ctrl #:arc-int-vec-base #:arc-aux-irq-act
           #:arc-bta #:arc-icause #:arc-irq-select
           #:arc-count0 #:arc-control0 #:arc-limit0
           #:arc-irq-pending #:arc-irq-enable #:arc-irq-prio
           #:arc-trap-param #:arc-sleeping #:arc-sys-mode
           #:arc-pid #:arc-tlbpd0 #:arc-tlbpd1 #:arc-tlbindex #:arc-tlbcommand
           #:arc-tlb-pd0 #:arc-tlb-pd1 #:arc-mmu-page-shift
           #:+exc-none+ #:+exc-illegal+ #:+exc-div0+ #:+exc-break+
           #:+exc-swi+ #:+exc-trap+ #:+exc-sleep+ #:+exc-align+ #:+exc-aux+
           #:+exc-prot+ #:+exc-itlb+ #:+exc-dtlb+ #:+exc-mem+ #:+exc-priv+
           #:+tlb-cmd-write+ #:+tlb-cmd-read+ #:+tlb-cmd-getindex+
           #:+tlb-cmd-probe+ #:+tlb-cmd-writeni+ #:+tlb-cmd-ivutlb+
           #:arc-aux-read #:arc-aux-write #:arc-model-identity
           #:arc-tlb-exec-cmd #:arc-mmu-translate #:arc-mmu-flush
           #:arc-timer0-tick
           #:arc-raise-irq #:arc-clear-irq #:arc-enable-irq #:arc-set-irq-prio
           #:arc-pending-irq-vec #:arc-take-exception #:arc-take-irq
           #:arc-reset #:arc-sys-start
           #:arc-encodings #:arc-meta
           #:arc32-execute #:arc16-execute #:arc32-decode #:arc16-decode
           #:arc-step #:arc-run #:arc-asm #:arc-load-program
           #:arc-insn-cost #:arc-insn-cost-units))
