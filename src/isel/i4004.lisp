;;;; i4004.lisp - Intel 4004 (MCS-4) as an isel host: automatic tiles from DEFINSN semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/i4004 (docs/isa.md, "As a host"), made by host-acc.lisp: the 4-bit accumulator
;;;; A is a fixed register, and the carry falls away beside a result (DEFREGS :codes). RAM, the ports and the
;;;; stack are behind functions of the state: an instruction that reads them is no tile.

(in-package :isel)

(define-fixed-host i4004
  :isa 'isa.i4004::i4004
  :registers ((:a isa.i4004::a))
  :cost (lambda (model op) (declare (ignore model)) (isa.i4004:i4004-insn-cost-units op)))
