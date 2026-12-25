;;;; package.lisp - the ISA.CDC16 package: CDC's 16-bit line, the 1700 and the Cyber 18.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.cdc16
  (:use :cl :core)
  ;; one's complement as this machine's adder does it, not core's of the same name (core/non2c.lisp)
  (:shadow #:oc-add #:oc-sub)
  (:export
    #:cdc16-models #:cdc16-model-isa #:with-cdc16-model #:cdc16-model-prop #:cdc16-sym #:cdc1700
    #:cdc16 #:make-cdc16 #:copy-cdc16 #:cdc16-r #:cdc16-m #:cdc16-pc #:cdc16-npc #:cdc16-ovf
    #:cdc16-ien #:cdc16-ienp #:cdc16-pfault #:cdc16-keys #:cdc16-stop #:cdc16-exc #:cdc16-refused
    #:cdc16-prot #:cdc16-clock #:cy18 #:cdc16-x #:cdc16-lub #:cdc16-llb #:cdc16-pmode #:cdc16-page
    #:cdc16-sys-mode #:cdc16-irq-pend #:cdc16-prot-irq #:cdc16-status #:cdc16-ecc-stat
    #:cdc16-micro-ien #:cdc16-micro-seq #:cdc16-io-data #:cdc16-io-status #:cdc16-io-ready #:cdc16-io-func
    #:+stop-run+ #:+stop-sls+ #:+key-stop+ #:+key-skip+ #:+key-protect+
    #:+cdc16-max-stations+ #:+io-present+ #:+io-in-rdy+ #:+io-out-rdy+
    #:+io-reject+ #:+io-internal+ #:+refused-io+ #:+refused-micro+ #:cdc16-length
    #:cdc16-encodings #:cdc16-encoding #:cdc16-cycles
    #:cdc16-io-in #:cdc16-io-out
    ;; system mode & MMU (mmu.lisp, sys.lisp)
    #:cdc16-prot-get #:cdc16-prot-set #:cdc16-translate #:cdc16-bounds-ok-p
    #:cdc16-check-jump-prot #:cdc16-sys-read #:cdc16-sys-write
    #:cdc16-raise-irq #:cdc16-clear-irq #:cdc16-poll-irq
    #:cdc16-dev-attach #:cdc16-dev-put #:cdc16-dev-get #:cdc16-dev-set-status
    #:cdc16-sys-io-in #:cdc16-sys-io-out #:cdc16-sys-sio #:cdc16-sys-sps #:cdc16-sys-dmi #:cdc16-sys-ems
    #:cdc16-status-word #:cdc16-reset-sys
    #:cdc16-assemble #:cdc16-encoder-name #:cdc16-emit #:+enc-refused+ #:cdc16-insn-cost-units))
