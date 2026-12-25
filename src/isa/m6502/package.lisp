;;;; package.lisp - the ISA.M6502 package: the MOS 6502 family, every model of one description; its state contract.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.m6502
  (:use :cl :core)
  (:export
    ;; the state (state.lisp): the contract with a machine (the C64's, later)
    #:m6502 #:make-m6502 #:m6502-state-p #:copy-m6502
    #:m6502-r #:m6502-s #:m6502-p #:m6502-pc #:m6502-npc #:m6502-pbr #:m6502-dbr #:m6502-d
    #:m6502-e #:m6502-b #:m6502-mpr #:m6502-spd #:m6502-ddr #:m6502-por #:m6502-pin
    #:m6502-cyc #:m6502-irq #:m6502-nmi #:m6502-rst #:m6502-abort #:m6502-rdy #:m6502-held #:m6502-ipoll #:m6502-halt #:m6502-exc
    #:+ra+ #:+rx+ #:+ry+ #:+rz+
    #:+halt-run+ #:+halt-wai+ #:+halt-stp+ #:+halt-jam+
    ;; architectural vector constants (insns.lisp, c816.lisp, sys.lisp)
    #:+vector-nmi+ #:+vector-reset+ #:+vector-irq+
    #:+c816-vec-cop-n+ #:+c816-vec-brk-n+ #:+c816-vec-abort-n+ #:+c816-vec-nmi-n+ #:+c816-vec-irq-n+
    #:+c816-vec-cop-e+ #:+c816-vec-abort-e+ #:+c816-vec-nmi-e+ #:+c816-vec-rst-e+ #:+c816-vec-irq-e+
    #:+m6502-vec-reset+ #:+m6502-vec-nmi+ #:+m6502-vec-irq+
    #:+m6502-vec-brk+ #:+m6502-vec-cop+ #:+m6502-vec-abort+
    ;; system & interrupt control helpers (sys.lisp)
    #:m6502-raise-irq #:m6502-clear-irq #:m6502-raise-nmi #:m6502-clear-nmi
    #:m6502-raise-reset #:m6502-raise-abort #:m6502-clear-abort #:m6502-set-rdy
    #:m6502-pc24 #:m6502-data24 #:m6502-native-p #:m6502-a16-p #:m6502-xy16-p
    #:m6502-vector-addr #:m6502-int-pending-p #:m6502-sys-init
    ;; the models (model.lisp)
    #:m6502-models #:m6502-model-isa #:m6502-model-prop #:with-m6502-model
    ;; the encodings and the facts of each opcode (defop.lisp)
    #:m6502-ops #:m6502-op #:m6502-op-name #:m6502-op-opcode #:m6502-op-mode #:m6502-op-access
    #:m6502-op-models #:m6502-op-mnemonic #:m6502-mode-length #:m6502-op-cycles
    #:m6502-model-opcodes
    ;; the guest role (exec.lisp, asm.lisp)
    #:m6502-reset #:m6502-init-cpu #:m6502-report-stop #:m6502-step-or-fault #:m6502-assemble #:m6502-load-program
    ;; a machine's bus (bus.lisp, XSPE_M6502_BUS), defined again by the machine
    #:m6502-bus-read8 #:m6502-bus-write8 #:m6502-bus-peek8 #:m6502-bus-idle
    ;; the host role (enc.lisp, cost.lisp)
    #:m6502-encoder-name #:m6502-emit #:m6502-insn-cost #:m6502-insn-cost-units))
