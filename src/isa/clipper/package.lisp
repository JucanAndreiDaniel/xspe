;;;; package.lisp - the ISA.CLIPPER package: the Fairchild and Intergraph CLIPPER C100 and C300.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.clipper
  (:use :cl :core)
  (:export
    ;; the state (state.lisp)
    #:clipper #:make-clipper #:clipper-p #:clipper-r #:clipper-ralt #:clipper-f #:clipper-psw #:clipper-ssw
    #:clipper-pc #:clipper-npc #:clipper-exc #:clipper-code #:clipper-steps
    #:clipper-sys-mode #:clipper-halted #:clipper-nmi-pending #:clipper-irq-pending
    #:clipper-ic-spdo #:clipper-ic-updo #:clipper-ic-fault #:clipper-ic-ctrl #:clipper-ic-reset
    #:clipper-dc-spdo #:clipper-dc-updo #:clipper-dc-fault #:clipper-dc-ctrl #:clipper-dc-reset
    #:+exc-none+ #:+exc-illegal+ #:+exc-privileged+ #:+exc-divide+ #:+exc-float+ #:+exc-svc+
    #:+exc-wait+ #:+exc-refused+
    #:+exc-d-page-fault+ #:+exc-d-rprot+ #:+exc-d-wprot+ #:+exc-i-page-fault+ #:+exc-i-xprot+
    #:+exc-align+ #:+exc-trace+ #:+exc-bus-err+
    #:+ssw-ei+ #:+ssw-frd+ #:+ssw-tp+ #:+ssw-ecm+ #:+ssw-m+ #:+ssw-ku+ #:+ssw-uu+
    #:+ssw-k+ #:+ssw-u+ #:+ssw-p+
    #:+cammu-ctrl-ust+ #:+cammu-ctrl-ate+
    #:clipper-set-mode
    ;; dual CAMMU & TLB (mmu.lisp)
    #:+cammu-d-spdo+ #:+cammu-d-updo+ #:+cammu-d-fault+ #:+cammu-d-ctrl+ #:+cammu-d-reset+
    #:+cammu-i-spdo+ #:+cammu-i-updo+ #:+cammu-i-fault+ #:+cammu-i-ctrl+ #:+cammu-i-reset+
    #:clipper-pl-allow-p #:clipper-icammu-flush #:clipper-dcammu-flush
    #:clipper-icammu-translate #:clipper-dcammu-translate
    #:clipper-cammu-read #:clipper-cammu-write
    #:clipper-sys-load #:clipper-sys-store #:clipper-sys-fetch16
    ;; the table (sem.lisp)
    #:clipper-ops #:clipper-op-name #:clipper-op-encoding #:clipper-op-bytes #:clipper-op-asm
    ;; the guest role (exec.lisp, sys.lisp)
    #:clipper-execute #:clipper-decode #:clipper-step #:clipper-run #:clipper-intrap
    #:clipper-exc-vector #:clipper-raise-irq #:clipper-clear-irq #:clipper-raise-nmi
    #:clipper-deliver-exception #:clipper-check-interrupts
    #:clipper-reset-sys #:clipper-step-sys #:clipper-run-sys
    ;; the assembler (asm.lisp), at transpile time
    #:clipper-assemble))
