;;;; package.lisp - the ISA.CDC60 package: the 60-bit central processor of the 6000 series, the 7600 and the Cyber 170 on one description.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.cdc60
  (:use :cl :core)
  ;; one's complement as this machine's adder does it, not core's of the same name (core/non2c.lisp)
  (:shadow #:oc-add #:oc-sub)
  (:export
    ;; models (model.lisp, model/*.lisp)
    #:cdc60-models #:cdc60-model-isa #:with-cdc60-model #:cdc60-model-prop #:cdc60-model-has
    #:cdc6600 #:cdc7600 #:cyber173 #:cyber175 #:cyber865
    ;; the state (state.lisp)
    #:cdc60 #:make-cdc60 #:copy-cdc60
    #:cdc60-x #:cdc60-a #:cdc60-b #:cdc60-pc #:cdc60-npc #:cdc60-word #:cdc60-ra #:cdc60-fl
    #:cdc60-rae #:cdc60-fle #:cdc60-em #:cdc60-ma #:cdc60-spare #:cdc60-mf #:cdc60-stop #:cdc60-exitc
    #:cdc60-exc #:cdc60-refused #:cdc60-cmwords #:cdc60-clock
    #:cdc60-sys-mode #:cdc60-cej-en #:cdc60-nea #:cdc60-eea #:cdc60-psd #:cdc60-xj-count
    #:cdc60-ecs-words #:cdc60-ecs #:cdc60-pp-req-pending #:cdc60-pp-req-kind #:cdc60-pp-req-addr
    #:+stop-run+ #:+stop-ps+ #:+stop-error+
    #:+cdc60-ecs-cap+ #:+exit-parity+ #:+exit-step+ #:+exit-monitor+
    #:+pp-xj-exn+ #:+pp-xj-mxn+ #:+pp-xj-man+
    ;; MMU / ECS relocation & system mode (mmu.lisp, sys.lisp)
    #:cdc60-cm-in-range-p #:cdc60-cm-reloc #:cdc60-cm-read-rel #:cdc60-cm-write-rel
    #:cdc60-ecs-in-range-p #:cdc60-sys-ecs-block #:cdc60-sys-ecs-word
    #:cdc60-exchange-sys #:cdc60-cej-mej #:cdc60-pp-request #:cdc60-service-pp
    #:cdc60-deliver-error-exit #:cdc60-reset-sys
    ;; the encodings (ops.lisp)
    #:cdc60-encodings #:cdc60-encoding #:cdc60-parcels #:cdc60-cycles
    ;; the floating point (float.lisp), the step's helpers
    #:cdc60-fadd #:cdc60-fmul #:cdc60-fdiv #:cdc60-normalize #:cdc60-pack #:cdc60-unpack
    ;; a machine's devices (io.lisp, XSPE_CDC60_IO)
    #:cdc60-ecs-block #:cdc60-ecs-word
    ;; the exchange jump (exec.lisp)
    #:cdc60-exchange
    ;; the guest role, per model: cdc6600-step, cyber865-run ...
    #:cdc60-assemble #:cdc60-cm #:cdc60-set-cm
    ;; the host role (enc.lisp, cost.lisp)
    #:cdc60-encoder-name #:cdc60-insn-cost-units))
