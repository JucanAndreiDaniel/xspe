;;;; package.lisp - CDC Cyber 200 / Model 205 ISA package (:isa.cy200).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.cy200
  (:use :cl :core)
  (:export
   ;; State struct and accessors
   #:cy200 #:make-cy200
   #:cy200-r #:cy200-p #:cy200-np #:cy200-mon
   #:cy200-df #:cy200-ptb #:cy200-faddr #:cy200-exc #:cy200-exc-code
   #:cy200-sys-mode #:cy200-mmu-en #:cy200-ptl #:cy200-page-shift
   #:cy200-space-lo #:cy200-space-hi #:cy200-vec-max-len #:cy200-asid
   #:cy200-mon-pkg #:cy200-job-pkg #:cy200-trap-base
   #:cy200-int-en #:cy200-int-mask #:cy200-int-pend #:cy200-clock #:cy200-timer-cmp
   #:cy200-apt-va #:cy200-apt-pa #:cy200-apt-rr
   #:cy200-ch-active #:cy200-ch-dir #:cy200-ch-addr #:cy200-ch-rem
   #:cy200-ch-status #:cy200-ch-data #:cy200-ch-ready
   ;; Exception constants
   #:+exc-none+ #:+exc-illegal+ #:+exc-halt+ #:+exc-exchange+
   #:+exc-page-fault+ #:+exc-prot-fault+ #:+exc-div-zero+ #:+exc-vec-bound+
   #:+exc-priv+ #:+exc-irq+
   #:+cy200-apt-size+ #:+cy200-max-chans+
   #:+cy200-acc-read+ #:+cy200-acc-write+ #:+cy200-acc-exec+
   #:+cy200-ch-idle+ #:+cy200-ch-in+ #:+cy200-ch-out+
   ;; Vector modifier flags (g byte)
   #:+vg-half+ #:+vg-mask+ #:+vg-mask-zero+ #:+vg-bcast-a+ #:+vg-bcast-b+
   ;; Descriptor & bit-address helpers
   #:cy200-desc-len #:cy200-desc-base #:cy200-make-desc
   ;; MMU & system mode (mmu.lisp, sys.lisp)
   #:cy200-apt-flush #:cy200-make-apt-va #:cy200-make-apt-pa #:cy200-apt-load
   #:cy200-apt-lookup #:cy200-pt-walk #:cy200-mmu-translate
   #:cy200-sys-read8 #:cy200-sys-write8 #:cy200-sys-read32 #:cy200-sys-write32
   #:cy200-sys-read64 #:cy200-sys-write64 #:cy200-sys-fetch32
   #:cy200-exchange #:cy200-raise-irq #:cy200-clear-irq #:cy200-tick-clock
   #:cy200-deliver-exception #:cy200-check-interrupts
   #:cy200-chan-start #:cy200-chan-disconnect #:cy200-dev-put #:cy200-dev-get
   #:cy200-chan-step #:cy200-reset-sys
   ;; Bit-addressed memory & bus hooks
   #:cy200-read-bit #:cy200-write-bit
   #:cy200-read-byte #:cy200-write-byte
   #:cy200-read-32 #:cy200-write-32
   #:cy200-read-64 #:cy200-write-64
   #:cy200-vmem-read8 #:cy200-vmem-read32 #:cy200-vmem-read64
   #:cy200-vmem-write8 #:cy200-vmem-write32 #:cy200-vmem-write64
   ;; Decode, execute, step and run loop
   #:cy200-insn-bits #:cy200-fetch
   #:cy200-decode #:cy200-execute #:cy200-reset #:cy200-step #:cy200-run
   #:cy200-step-sys #:cy200-run-sys
   ;; Assembler and emitter
   #:cy200-assemble #:cy200-load-program #:cy200-emit32
   ;; Generic CPU cost helpers
   #:cy200-insn-cost #:cy200-insn-cost-units))
