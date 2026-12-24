;;;; m65.lisp - the 6502 family as an isel host: its tiles, from the DEFOP semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/m6502 (docs/isa.md, "As a host"; its pair name is m65, XSPE_PAIR_NAME_m6502),
;;;; made by host-acc.lisp: A, X and Y are fixed registers. The flags of P (DEFREGS :codes), the cycles (CYC
;;;; and IPOLL, :scratch) and the reads of the interrupt lines fall away beside a result; an instruction that
;;;; reads a flag (ADC's carry, a branch) is no tile. The host is the first model of the build when none is
;;;; named; a tile costs its cycles on the bus (cost.lisp).

(in-package :isel)

(define-fixed-host m65
  :isa (isa.m6502::m6502-model-isa (or (first (isa.m6502::m6502-models)) (error "m65: no 6502 model loaded")))
  :registers ((:a isa.m6502::gpr isa.m6502:+ra+) (:x isa.m6502::gpr isa.m6502:+rx+)
              (:y isa.m6502::gpr isa.m6502:+ry+))
  :beside ((isa.m6502:m6502-irq) (isa.m6502:m6502-nmi))
  :cost #'isa.m6502:m6502-insn-cost-units)
