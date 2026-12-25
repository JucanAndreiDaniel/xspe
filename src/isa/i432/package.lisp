;;;; package.lisp - the ISA.I432 package: the Intel iAPX 432 General Data Processor, its bit-aligned instructions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.i432
  (:use :cl :core)
  (:export
    ;; the state (state.lisp)
    #:gdp #:make-gdp #:gdp-ip #:gdp-exc #:gdp-fault #:gdp-sp #:gdp-ad-base #:gdp-ad-len
    #:gdp-ad-raw #:gdp-ad-abase #:gdp-ad-alen #:gdp-ad-stype
    #:gdp-ibase #:gdp-ilen #:gdp-stkbase #:gdp-stklen
    #:gdp-sys-mode #:gdp-halted #:gdp-proc-id #:gdp-otd-base #:gdp-otd-len
    #:gdp-processor-ad #:gdp-process-ad #:gdp-context-ad #:gdp-dispatch-port-ad #:gdp-fault-port-ad
    #:gdp-env-ad #:gdp-ipc-pending
    #:gdp-res-valid #:gdp-res-dtype #:gdp-res-stype
    #:gdp-res-dbase #:gdp-res-dlen #:gdp-res-abase #:gdp-res-alen
    #:+exc-none+ #:+exc-overflow+ #:+exc-underflow+ #:+exc-divide-zero+ #:+exc-displacement+
    #:+exc-instruction+ #:+exc-stack+ #:+exc-breakpoint+ #:+exc-refused+
    #:+exc-ad-invalid+ #:+exc-rights+ #:+exc-type+ #:+exc-refinement+
    #:+exc-ot-fault+ #:+exc-port-fault+
    ;; capability addressing & descriptors (mmu.lisp)
    #:+ad-valid+ #:+ad-delete+ #:+ad-copy+ #:+ad-read+ #:+ad-write+
    #:+ad-tr-send+ #:+ad-tr-recv+ #:+ad-tr-enter+
    #:+od-free+ #:+od-storage+ #:+od-refinement+ #:+od-claim+ #:+od-interconnect+
    #:+stype-generic+ #:+stype-ot+ #:+stype-domain+ #:+stype-instruction+
    #:+stype-context+ #:+stype-process+ #:+stype-processor+ #:+stype-port+
    #:+stype-carrier+ #:+stype-storage-res+ #:+stype-tdo+
    #:i432-make-ad #:i432-ad-dir #:i432-ad-seg #:i432-ad-check-rights
    #:i432-write-storage-desc #:i432-write-refinement-desc
    #:i432-resolve-ad #:i432-enter-env #:i432-read-obj-ad #:i432-write-obj-ad
    ;; system objects, fault & IPC dispatch (sys.lisp)
    #:+ipc-none+ #:+ipc-wakeup+ #:+ipc-dispatch+ #:+ipc-requalify+ #:+ipc-stop+ #:+ipc-flush+
    #:i432-save-context #:i432-load-context #:i432-call-context #:i432-return-context
    #:i432-port-send #:i432-port-receive #:i432-dispatch-process
    #:i432-deliver-fault #:i432-ipc-send #:i432-ipc-dispatch
    #:i432-reset-sys #:i432-step-sys #:i432-run-sys
    ;; the guest role (exec.lisp)
    #:i432-step #:i432-run
    ;; the tables and the host role (table.lisp, enc.lisp)
    #:i432-assemble #:i432-put-bits))
