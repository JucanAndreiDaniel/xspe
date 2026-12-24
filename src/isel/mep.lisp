;;;; src/isel/mep.lisp - Toshiba MeP as an isel host: automatic tiles from DEFMEP semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; The host layer of src/isa/mep (docs/isa.md, "As a host"), made by the
;;;; builder that every DEFINSN host shares (host.lisp: INSN-HOST):
;;;;
;;;;  - R0..R15 are 32-bit GPRs (:reg n) with no hard-wired zero register.
;;;;  - Pure GPR ALU/shift/extend/immediate/load instructions and memory stores
;;;;    are extracted directly from DEFMEP semantics.
;;;;  - Costs come from ISA.MEP:MEP-INSN-COST-UNITS (core:cost + fetch width,
;;;;    preferring 16-bit instructions over 32-bit instructions on ties).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(mep-insn-result mep-tiles mep-host))

  (defun mep-insn-result (insn) (host-insn-result insn))
  (defun mep-tiles () (insn-tiles 'isa.mep::mep))

  (defun mep-host ()
    "Host table (tile.lisp) for Toshiba MeP."
    (insn-host 'isa.mep::mep
               :cost (lambda (op kind) (declare (ignore kind)) (isa.mep:mep-insn-cost-units op))))

  (register-host-bytes :mep 'isa.mep::mep)
  (define-isel-host :mep
    :tiles #'mep-tiles
    :leaf-p (getf (mep-host) :leaf-p)
    :cost (lambda (op kind) (declare (ignore kind)) (isa.mep:mep-insn-cost-units op))
    :operand (getf (mep-host) :operand)))
