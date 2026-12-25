;;;; package.lisp - the ISA.CDC12 package: CDC's 12-bit line (the 160, the 160-A, the 6000 and Cyber 170 PPs) on one description; its state contract.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.cdc12
  (:use :cl :core)
  ;; one's complement as this machine's adder does it, not core's of the same name (core/non2c.lisp)
  (:shadow #:oc-add #:oc-sub)
  (:export
    ;; CPU models (model.lisp, model/*.lisp)
    #:cdc12-models #:cdc12-model-isa #:with-cdc12-model #:cdc12-model-prop
    #:cdc160 #:cdc160a #:pp6000 #:pp170
    ;; the state (state.lisp): one struct for every model
    #:cdc12 #:make-cdc12 #:cdc12-p #:copy-cdc12
    #:cdc12-r #:cdc12-pc #:cdc12-npc #:cdc12-bank #:cdc12-ber #:cdc12-bxr #:cdc12-sw #:cdc12-m
    #:cdc12-stop #:cdc12-wait #:cdc12-exc #:cdc12-refused #:cdc12-id
    #:cdc12-sys-mode #:cdc12-buf-active #:cdc12-buf-func #:cdc12-buf-data #:cdc12-buf-ready
    #:cdc12-ilock #:cdc12-ipend #:cdc12-imask
    #:cdc12-ch-active #:cdc12-ch-full #:cdc12-ch-dir #:cdc12-ch-data #:cdc12-ch-func #:cdc12-ch-status
    #:cdc12-xj-pending #:cdc12-xj-kind #:cdc12-xj-addr #:cdc12-cp-pc #:cdc12-ds-active
    #:+ra+ #:+stop-run+ #:+stop-err+ #:+stop-hlt+ #:+stop-sel+ #:+stop-switch+
    #:+bank-r+ #:+bank-d+ #:+bank-i+ #:+bank-b+
    #:+cdc12-max-chans+ #:+buf-idle+ #:+buf-in+ #:+buf-out+
    #:+ch-idle+ #:+ch-in+ #:+ch-out+ #:+xj-exn+ #:+xj-mxn+ #:+xj-man+
    ;; system mode (sys.lisp)
    #:cdc12-mem-rd #:cdc12-mem-wr #:cdc12-buf-clear #:cdc12-buf-start #:cdc12-block-store
    #:cdc12-buf-dev-put #:cdc12-buf-dev-get #:cdc12-buf-step
    #:cdc12-raise-irq #:cdc12-clear-irq #:cdc12-deliver-irq
    #:cdc12-sys-chan-active #:cdc12-sys-chan-full #:cdc12-sys-chan-activate
    #:cdc12-sys-chan-disconnect #:cdc12-sys-chan-function #:cdc12-sys-chan-in #:cdc12-sys-chan-out
    #:cdc12-dev-put #:cdc12-dev-get #:cdc12-dev-set-status
    #:cdc12-sys-exchange #:cdc12-ack-exchange #:cdc12-deadstart #:cdc12-reset-sys
    ;; the encodings (ops.lisp)
    #:cdc12-encodings #:cdc12-encoding #:cdc12-words #:cdc12-cycles
    ;; a machine's devices (io.lisp, XSPE_CDC12_IO), defined again by the machine
    #:cdc12-cm-read #:cdc12-cm-write #:cdc12-chan-active #:cdc12-chan-full #:cdc12-chan-activate
    #:cdc12-chan-disconnect #:cdc12-chan-function #:cdc12-chan-in #:cdc12-chan-out
    #:cdc12-exchange #:cdc12-cp-address
    #:cdc12-io-function #:cdc12-io-in #:cdc12-io-out
    ;; the guest role (exec.lisp, asm.lisp), per model: cdc160-step, pp6000-run ...
    #:cdc12-assemble #:cdc12-peek #:cdc12-poke
    ;; the host role (enc.lisp, cost.lisp)
    #:cdc12-encoder-name #:cdc12-insn-cost-units))
