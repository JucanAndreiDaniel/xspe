;;;; package.lisp - the Axis CRIS v10 / v32 ISA package (src/isa/cris/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.cris
  (:use :cl :core)
  (:export #:cris #:make-cris
           #:cris-r #:cris-sr #:cris-supr #:cris-ccs #:cris-ksp
           #:cris-itlb-hi #:cris-itlb-lo #:cris-dtlb-hi #:cris-dtlb-lo
           #:cris-pc #:cris-npc #:cris-delay-active #:cris-delay-pc #:cris-in-delay
           #:cris-prefix-active #:cris-prefix-ea
           #:cris-irq-pending #:cris-irq-vec #:cris-nmi-pending #:cris-halted
           #:cris-exc #:cris-break-vec #:cris-flush-count
           #:+p-bz+ #:+p-vr+ #:+p-pid+ #:+p-srs+ #:+p-wz+ #:+p-exs+ #:+p-ccr+
           #:+p-eda+ #:+p-mof+ #:+p-dz+ #:+p-ebp+ #:+p-ibr+ #:+p-erp+ #:+p-irp+
           #:+p-srp+ #:+p-nrp+ #:+p-bar+ #:+p-ccs+ #:+p-dccr+ #:+p-usp+ #:+p-brp+
           #:+p-spc+ #:+p-v10-usp+
           #:+srs-general+ #:+srs-immu+ #:+srs-dmmu+
           #:+s-mmu-config+ #:+s-mmu-kbase-lo+ #:+s-mmu-kbase-hi+ #:+s-mmu-cause+
           #:+s-tlb-select+ #:+s-tlb-hi+ #:+s-tlb-lo+
           #:+exc-none+ #:+exc-illegal+ #:+exc-break+ #:+exc-halt+
           #:+exc-privileged+ #:+exc-tlb-imiss+ #:+exc-tlb-iprot+
           #:+exc-tlb-dmiss+ #:+exc-tlb-dprot+
           #:cris-preg-read #:cris-preg-write #:cris-supr-read #:cris-supr-write
           #:cris-tlb-flush #:cris-mmu-translate #:cris-vread #:cris-vwrite #:cris-vfetch16
           #:cris-take-exception #:cris-take-interrupt #:cris-check-pending
           #:cris-rfb #:cris-reset
           #:cris-cond-p
           #:cris-encodings #:cris-encoding #:cris-feature
           #:cris-execute #:cris-decode #:cris-fetch16
           #:cris-step #:cris-run #:cris-step-sys #:cris-run-sys
           #:cris-emit16 #:cris-emit32 #:cris-assemble
           #:cris-insn-cost #:cris-insn-cost-units))
