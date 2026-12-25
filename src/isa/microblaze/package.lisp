;;;; package.lisp - the MicroBlaze ISA package (src/isa/microblaze/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.microblaze
  (:use :cl :core)
  (:export #:microblaze #:make-microblaze #:mb-r #:mb-msr #:mb-ear #:mb-esr
           #:mb-fsr #:mb-btr #:mb-edr #:mb-slr #:mb-shr
           #:mb-pid #:mb-zpr #:mb-tlbx #:mb-tlblo #:mb-tlbhi
           #:mb-utlb-hi #:mb-utlb-lo #:mb-utlb-tid #:mb-pvr
           #:mb-vec-base #:mb-irq-pending #:mb-brk-pending #:mb-in-delay #:mb-btr-next
           #:mb-imm-valid #:mb-imm-val #:mb-lr-valid #:mb-lr-addr #:mb-fsl #:mb-spr
           #:mb-pc #:mb-npc #:mb-nnpc #:mb-jmp #:mb-exc
           #:+spr-pc+ #:+spr-msr+ #:+spr-ear+ #:+spr-esr+ #:+spr-fsr+ #:+spr-btr+
           #:+spr-edr+ #:+spr-slr+ #:+spr-shr+ #:+spr-pid+ #:+spr-zpr+
           #:+spr-tlbx+ #:+spr-tlblo+ #:+spr-tlbhi+ #:+spr-tlbsx+ #:+spr-pvr0+
           #:+esr-ec-fsl+ #:+esr-ec-unaligned+ #:+esr-ec-illegal+ #:+esr-ec-ibus+
           #:+esr-ec-dbus+ #:+esr-ec-divzero+ #:+esr-ec-fpu+ #:+esr-ec-privileged+
           #:+esr-ec-stack-prot+ #:+esr-ec-dprot+ #:+esr-ec-iprot+
           #:+esr-ec-dtlb-miss+ #:+esr-ec-itlb-miss+
           #:+exc-none+ #:+exc-illegal+ #:+exc-divzero+ #:+exc-fpu+ #:+exc-brk+
           #:+exc-privileged+ #:+exc-unaligned+ #:+exc-stack-prot+
           #:+exc-itlb-miss+ #:+exc-dtlb-miss+ #:+exc-iprot+ #:+exc-dprot+
           #:+exc-ibus+ #:+exc-dbus+ #:+exc-fsl+
           #:+mb-vec-reset+ #:+mb-vec-user+ #:+mb-vec-irq+ #:+mb-vec-brk+ #:+mb-vec-exc+
           #:mb-load #:mb-store #:mb-vload #:mb-vstore #:mb-vfetch
           #:mb-tlb-find #:mb-tlb-flush #:mb-tlb-search #:mb-mmu-translate #:mb-check-stack
           #:mb-spr-read #:mb-spr-write
           #:mb-take-exception #:mb-take-interrupt #:mb-take-break #:mb-check-pending
           #:mb-init-pvr #:mb-reset
           #:mb-encodings #:mb-encoding #:mb-feature
           #:mb-execute #:mb-decode #:mb-fetch #:mb-reset-pc
           #:mb-step #:mb-run #:mb-step-sys #:mb-run-sys
           #:mb-emit32 #:mb-assemble #:mb-load-program
           #:mb-insn-cost #:mb-insn-cost-units))
