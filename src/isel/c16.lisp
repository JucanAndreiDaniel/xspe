;;;; c16.lisp - the CDC 1700 as an isel host: tiles of A, Q or a store, from storage-mode forms.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/cdc16 (pair name c16), made by host-acc.lisp: A and Q are fixed registers. A
;;;; storage reference is taken in the storage mode ([C1700RM] table 3-2: r 0, i 1, delta 0, the address w in
;;;; the second word, bit 15 clear, no index), so its address is w; a register reference keeps its delta as an
;;;; operand. The other modes are address arithmetic before the operation: a recompiler knows them when it
;;;; translates and gives the tile the final address. The one's complement adder's forms are the e-graph's
;;;; (host-cdc.lisp). Prices: src/isa/cdc16/cost.lisp.

(in-package :isel)

(define-fixed-host c16
  :registers ((:a isa.cdc16::gpr 0) (:q isa.cdc16::gpr 1))
  :assume ((isa.cdc16::w (isa.cdc16::r . 0) (isa.cdc16::i . 1) (isa.cdc16::q . 0) (isa.cdc16::x . 0)
                         (isa.cdc16::d . 0) (isa.cdc16::wi . 0)))
  :beside ((isa.cdc16:cdc16-ovf :ovf))          ; the OVERFLOW indicator
  :memory (:order :le :read le-mem :write le-store :address-width 64)
  :cost #'isa.cdc16:cdc16-insn-cost-units)
