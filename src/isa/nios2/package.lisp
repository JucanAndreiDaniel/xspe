;;;; package.lisp - Altera/Intel Nios II (R1 & R2/CDX) ISA package.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.nios2
  (:use :cl :core)
  (:export #:nios2 #:make-nios2
           #:nios2-r #:nios2-ctl #:nios2-pc #:nios2-npc
           #:nios2-exc #:nios2-imm #:nios2-stop #:nios2-refused
           #:nios2-ll-valid #:nios2-ll-addr
           #:nios2-mmu-en #:nios2-tlb-tag #:nios2-tlb-pid #:nios2-tlb-data
           #:nios2-mpu-ibase #:nios2-mpu-imask #:nios2-mpu-dbase #:nios2-mpu-dmask
           #:nios2-reset-vec #:nios2-exc-vec #:nios2-break-vec #:nios2-tlb-vec
           #:+ctl-status+ #:+ctl-estatus+ #:+ctl-bstatus+ #:+ctl-ienable+
           #:+ctl-ipending+ #:+ctl-cpuid+ #:+ctl-exception+ #:+ctl-pteaddr+
           #:+ctl-tlbacc+ #:+ctl-tlbmisc+ #:+ctl-badaddr+ #:+ctl-config+
           #:+ctl-mpubase+ #:+ctl-mpuacc+
           #:+exc-none+ #:+exc-reset+ #:+exc-irq+ #:+exc-trap+ #:+exc-illegal+
           #:+exc-break+ #:+exc-unaligned+ #:+exc-unaligned-dst+ #:+exc-divzero+
           #:+exc-sup-insn+ #:+exc-sup-op+ #:+exc-sup-data+ #:+exc-tlb-miss+
           #:+exc-tlb-xperm+ #:+exc-tlb-rperm+ #:+exc-tlb-wperm+
           #:+exc-mpu-insn+ #:+exc-mpu-data+
           #:n2-ctl-read #:n2-ctl-write #:n2-tlb-flush #:n2-mmu-translate
           #:n2-vload8 #:n2-vload16 #:n2-vload32 #:n2-vstore8 #:n2-vstore16 #:n2-vstore32
           #:n2-vfetch16 #:n2-vfetch32
           #:n2-raise-irq #:n2-clear-irq #:n2-take-exception #:n2-check-interrupt #:n2-reset
           #:r1 #:r2
           #:r1-decode32 #:r1-execute32 #:r1-step #:r1-run #:r1-step-sys #:r1-run-sys #:r1-start
           #:r2-decode16 #:r2-decode32 #:r2-execute16 #:r2-execute32
           #:r2-step #:r2-run #:r2-step-sys #:r2-run-sys #:r2-start
           #:nios2-encode #:nios2-assemble #:nios2-write-code
           #:nios2-encodings #:nios2-encoding))
