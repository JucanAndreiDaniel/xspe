;;;; package.lisp - the SPARC v7/v8/v9 ISA package (src/isa/sparc/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.sparc
  (:use :cl :core)
  (:export #:sparc #:make-sparc
           #:sparc-g #:sparc-w #:sparc-f
           #:sparc-y #:sparc-ccr #:sparc-asi #:sparc-fprs #:sparc-fsr #:sparc-tick
           #:sparc-cwp #:sparc-cansave #:sparc-canrestore #:sparc-cleanwin #:sparc-otherwin #:sparc-wstate
           #:sparc-psr #:sparc-wim #:sparc-tbr
           #:sparc-pstate #:sparc-tl #:sparc-pil #:sparc-tba #:sparc-tpc #:sparc-tnpc #:sparc-tstate #:sparc-tt
           #:sparc-ver #:sparc-gl #:sparc-ag #:sparc-ig #:sparc-mg
           #:sparc-gsr #:sparc-softint #:sparc-tick-cmpr #:sparc-stick #:sparc-stick-cmpr
           #:sparc-sys-mode #:sparc-error-mode #:sparc-irq-level #:sparc-faddr #:sparc-fasi #:sparc-flush-count
           #:sparc-srmmu-ctrl #:sparc-srmmu-ctpr #:sparc-srmmu-ctx #:sparc-srmmu-fsr #:sparc-srmmu-far
           #:sparc-lsucr #:sparc-pctx #:sparc-sctx
           #:sparc-immu-tag-target #:sparc-immu-sfsr #:sparc-immu-tag-access #:sparc-immu-tsb
           #:sparc-dmmu-tag-target #:sparc-dmmu-sfsr #:sparc-dmmu-sfar #:sparc-dmmu-tag-access #:sparc-dmmu-tsb
           #:sparc-itlb-tag #:sparc-itlb-tte #:sparc-dtlb-tag #:sparc-dtlb-tte
           #:sparc-pc #:sparc-npc #:sparc-nnpc #:sparc-jmp #:sparc-exc #:sparc-trap-num
           #:+sparc-nwin+ #:+sparc-maxtl+ #:+sparc-tlb-entries+
           #:+exc-none+ #:+exc-illegal+ #:+exc-privileged+ #:+exc-mem-not-aligned+
           #:+exc-tag-overflow+ #:+exc-divide-zero+ #:+exc-trap+
           #:+exc-window-overflow+ #:+exc-window-underflow+ #:+exc-fp-exception+
           #:+exc-data-access+ #:+exc-insn-access+ #:+exc-data-mmu-miss+ #:+exc-insn-mmu-miss+
           #:+exc-data-prot+ #:+exc-clean-window+ #:+exc-fp-disabled+ #:+exc-priv-action+
           #:+exc-interrupt+ #:+exc-red-state+
           #:sparc-rget #:sparc-rset #:sparc-fget-s #:sparc-fset-s #:sparc-fget-d #:sparc-fset-d
           #:sparc-load #:sparc-store #:sparc-asi-load #:sparc-asi-store
           #:sparc-sys-load #:sparc-sys-store #:sparc-sys-fetch
           #:sparc-sys-asi-load #:sparc-sys-asi-store
           #:sparc-srmmu-translate #:sparc-srmmu-flush #:sparc-srmmu-probe
           #:sparc-itlb-insert #:sparc-dtlb-insert #:sparc-itlb-demap #:sparc-dtlb-demap
           #:sparc-sun4u-translate-i #:sparc-sun4u-translate-d
           #:sparc-priv-p #:sparc-deliver-trap #:sparc-check-interrupts #:sparc-reset-sys
           #:sparc-encodings #:sparc-encoding #:sparc-feature
           #:sparc-execute #:sparc-decode #:sparc-fetch #:sparc-reset-pc
           #:sparc-step #:sparc-run #:sparc-step-sys #:sparc-run-sys
           #:sparc-emit32 #:sparc-assemble #:sparc-load-program
           #:sparc-insn-cost #:sparc-insn-cost-units))
