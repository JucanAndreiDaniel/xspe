;;;; c48.lisp - the CDC 1604 as an isel host: tiles of A, Q or a store, from direct-addressed (b = 0) forms.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/cdc48 (pair name c48), made by host-acc.lisp: A and Q are fixed registers. An
;;;; instruction is taken with b = 0 (no index, no indirect word). b 1-6 and 7 are address arithmetic before
;;;; the operation: a recompiler knows b when it translates and gives the tile the final m. The one's
;;;; complement adder's forms are the e-graph's (host-cdc.lisp). Prices: src/isa/cdc48/cost.lisp.

(in-package :isel)

(define-fixed-host c48
  :registers ((:a isa.cdc48::gpr 0) (:q isa.cdc48::gpr 1))
  :assume ((isa.cdc48::b (isa.cdc48::b . 0)))
  :beside ((isa.cdc48:cdc48-fault :fault))      ; the fault indicator
  :memory (:order :le :read le-mem :write le-store :address-width 64)
  :cost #'isa.cdc48:cdc48-insn-cost-units)
