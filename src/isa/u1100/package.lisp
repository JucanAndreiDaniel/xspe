;;;; package.lisp - the ISA.U1100 package: the UNIVAC 1100 series, 36-bit one's complement (the 1107 and the 1108).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.u1100
  (:use :cl :core)
  ;; one's complement as this machine's adder does it, not core's of the same name (core/non2c.lisp)
  (:shadow #:oc-add #:oc-neg)
  (:export
    ;; models (model.lisp, model/*.lisp)
    #:u1100-models #:u1100-model-isa #:u1100-sym #:u1100-model-prop #:u1107 #:u1108
    ;; the state (state.lisp)
    #:u1100 #:make-u1100 #:u1100-cr #:u1100-pc #:u1100-npc #:u1100-psr #:u1100-exc #:u1100-bad
    #:u1100-sys-mode #:u1100-desig #:u1100-msr #:u1100-asa-base #:u1100-slr
    #:u1100-bi #:u1100-bd #:u1100-bs #:u1100-ilow #:u1100-ihi #:u1100-dlow #:u1100-dhi
    #:u1100-b-base #:u1100-b-low #:u1100-b-hi #:u1100-b-attr #:u1100-cur-breg
    #:u1100-bdt-base #:u1100-bdt-limit #:u1100-ics-base #:u1100-ics-ptr #:u1100-ics-limit
    #:u1100-irq-pend #:u1100-rtc #:u1100-rtc-en #:u1100-ipi-out #:u1100-sys-ctrl
    #:u1100-ch-active #:u1100-ch-dir #:u1100-ch-addr #:u1100-ch-cnt #:u1100-ch-func
    #:+exc-none+ #:+exc-illegal+ #:+exc-halt+ #:+exc-divide+ #:+exc-er+ #:+exc-ts+ #:+exc-guard+
    #:+exc-io+ #:+exc-float+ #:+exc-refused+ #:+exc-limit+ #:+exc-bdt+ #:+exc-irq+
    #:+d-carry+ #:+d-overflow+ #:+d-divfault+ #:+d-guard+ #:+d-defer+ #:+d-rel+ #:+d-exec+
    #:+d-abs+ #:+d-ext-int+ #:+psr-qw+
    #:+db-defer+ #:+db-pp-mask+ #:+db-basic+ #:+db-exec-regs+ #:+db-carry+ #:+db-overflow+ #:+db-qw+
    #:+battr-void+ #:+battr-gap-r+ #:+battr-gap-w+ #:+battr-gap-x+
    #:+battr-sap-r+ #:+battr-sap-w+ #:+battr-sap-x+
    #:u1100-word #:u1100-set-word #:u1100-a #:u1100-x #:u1100-r
    ;; Basic/Extended MMU & BDT (mmu.lisp)
    #:u1100-load-slr #:u1100-set-bases #:u1100-basic-translate #:u1100-basic-mode-p
    #:u1100-set-bdt #:u1100-set-breg #:u1100-load-breg-bdt #:u1100-ext-translate
    #:u1100-translate #:u1100-sys-fetch
    ;; System mode: PSR/Designator, ASA/ICS, I/O & interrupts (sys.lisp)
    #:u1100-guard-p #:u1100-pack-psr #:u1100-unpack-psr #:u1100-set-desig
    #:u1100-exc-vector #:u1100-deliver-exc #:u1100-user-return
    #:u1100-raise-irq #:u1100-tick-clock #:u1100-check-irqs #:u1100-io-complete #:u1100-reset-sys
    ;; the guest role (exec.lisp), per model M: M-decode, M-step, M-run, M-step-sys, M-run-sys; host (enc.lisp)
    #:u1108-step-sys #:u1108-run-sys #:u1107-step-sys #:u1107-run-sys
    #:u1100-encoder-name #:u1100-encode))
