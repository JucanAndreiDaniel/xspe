;;;; package.lisp - the National Semiconductor NS32000 family package.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.ns32k
  (:use :cl :core)
  (:export
   ;; models
   #:ns32k-models #:ns32k-model-isa #:ns32k-model-name
   #:ns32032 #:ns32532
   ;; state
   #:ns32k-cpu #:make-ns32k-cpu
   #:ns32k-r #:ns32k-f #:ns32k-pc #:ns32k-npc #:ns32k-fp #:ns32k-sp0 #:ns32k-sp1
   #:ns32k-sb #:ns32k-intbase #:ns32k-mod #:ns32k-psr #:ns32k-cfg #:ns32k-fsr
   #:ns32k-dbg #:ns32k-mmu #:ns32k-mem #:ns32k-stop #:ns32k-exc #:ns32k-refused
   #:ns32k-sys-mode #:ns32k-tlb-tag #:ns32k-tlb-pte #:ns32k-tlb-l2a #:ns32k-tlb-next
   #:ns32k-irq-pend #:ns32k-irq-vec #:ns32k-nmi-pend #:ns32k-eoi-count #:ns32k-cinv-cnt
   #:ns32k-sp #:ns32k-reset #:ns32k-start
   #:ns32k-phys-r8 #:ns32k-phys-w8 #:ns32k-phys-r32 #:ns32k-phys-w32
   #:ns32k-r8 #:ns32k-w8 #:ns32k-r16 #:ns32k-w16 #:ns32k-r32 #:ns32k-w32 #:ns32k-r64 #:ns32k-w64
   ;; flags, MMU registers & exception codes
   #:+psr-c+ #:+psr-t+ #:+psr-l+ #:+psr-f+ #:+psr-z+ #:+psr-n+
   #:+psr-u+ #:+psr-s+ #:+psr-p+ #:+psr-i+
   #:+exc-none+ #:+exc-illegal+ #:+exc-dvz+ #:+exc-flg+ #:+exc-svc+
   #:+exc-bpt+ #:+exc-priv+ #:+exc-fpu+ #:+exc-refused+
   #:+exc-abt+ #:+exc-trc+ #:+exc-dbg+ #:+exc-nmi+ #:+exc-int+
   #:+mmu-bpr0+ #:+mmu-bpr1+ #:+mmu-pf0+ #:+mmu-pf1+ #:+mmu-sc+ #:+mmu-tear+
   #:+mmu-msr+ #:+mmu-bcnt+ #:+mmu-ptb0+ #:+mmu-ptb1+ #:+mmu-ivar0+ #:+mmu-ivar1+ #:+mmu-eia+
   #:+msr-te+ #:+msr-ed+ #:+msr-bd+ #:+msr-tu+ #:+msr-ts+ #:+msr-ds+ #:+msr-ao+
   #:+msr-ben+ #:+msr-ub+ #:+msr-ai+ #:+msr-ft+
   #:+mcr-tu+ #:+mcr-ts+ #:+mcr-ds+ #:+mcr-ao+
   #:+pte-v+ #:+pte-pl+ #:+pte-r+ #:+pte-m+ #:+pte-ci+
   ;; MMU & TLB (mmu.lisp)
   #:ns32k-tlb-flush-all #:ns32k-tlb-flush-space #:ns32k-smr
   #:ns32032-tlb-inv-va #:ns32032-lmr #:ns32032-mmu-translate #:ns32032-mmu-validate #:ns32032-bpr-check
   #:ns32032-r8 #:ns32032-w8 #:ns32032-r32 #:ns32032-w32
   #:ns32532-tlb-inv-va #:ns32532-lmr #:ns32532-mmu-translate #:ns32532-mmu-validate #:ns32532-bpr-check
   #:ns32532-r8 #:ns32532-w8 #:ns32532-r32 #:ns32532-w32
   ;; System mode, IDT & interrupts (exc.lisp, sys.lisp)
   #:ns32k-sys-vector #:ns32032-deliver-sys-exc #:ns32532-deliver-sys-exc
   #:ns32k-raise-irq #:ns32k-clear-irq #:ns32k-raise-nmi #:ns32032-check-irqs #:ns32532-check-irqs #:ns32k-reset-sys
   ;; executors / decoders / step / run per model
   #:ns32032-decode #:ns32032-execute #:ns32032-step #:ns32032-run
   #:ns32032-step-sys #:ns32032-run-sys
   #:ns32532-decode #:ns32532-execute #:ns32532-step #:ns32532-run
   #:ns32532-step-sys #:ns32532-run-sys
   ;; assembler & encoder
   #:ns32k-enc-header #:ns32k-enc-disp #:ns32k-assemble #:ns32k-load))
