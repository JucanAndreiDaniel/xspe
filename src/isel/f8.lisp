;;;; f8.lisp - the Fairchild F8 as an isel host: its tiles, from the DEFF8 semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/f8 (docs/isa.md, "As a host"), made by host-acc.lisp: the accumulator A is a
;;;; fixed register. The flags of W fall away beside a result (DEFREGS :codes). An instruction that also
;;;; writes the ISAR, DC0 or PC0 (the scratchpad forms, LM, ST, the jumps) or that reads W (LNK) is no tile.
;;;; Every model can be a host: a tile costs its clocks ([F3850DS] table 3, the CLOCKS of ops.lisp).

(in-package :isel)

(define-fixed-host f8
  :registers ((:a isa.f8::a))
  :cost (lambda (model op) (declare (ignore model)) (isa.f8:f8-op-clocks (isa.f8::f8-op op))))
