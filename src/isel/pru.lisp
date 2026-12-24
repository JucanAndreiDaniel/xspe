;;;; src/isel/pru.lisp - TI PRU as an isel host: automatic tiles from DEFPRU semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; The host layer of src/isa/pru (docs/isa.md, "As a host"), made by the
;;;; builder that every DEFINSN host shares (host.lisp: INSN-HOST):
;;;;
;;;;  - R0..R31 are 32-bit GPRs (:reg n) with no hard-wired zero register.
;;;;  - Pure full-32-bit GPR ALU/shift/min/max/bit/immediate/load instructions
;;;;    and 32-bit memory stores are extracted directly from DEFPRU semantics
;;;;    via TILE-WRITES (host.lisp). An instruction that writes the carry
;;;;    (DEFREGS :codes) says that its tile clobbers CARRY; one that reads it is
;;;;    no tile.
;;;;  - Costs come from ISA.PRU:PRU-INSN-COST-UNITS (core:cost + fetch width).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(pru-insn-result pru-tiles pru-host))

  (defun pru-insn-result (insn) (host-insn-result insn))
  (defun pru-tiles () (insn-tiles 'isa.pru::pru))

  (defun pru-host ()
    "Host table (tile.lisp) for TI PRU."
    (insn-host 'isa.pru::pru
               :cost (lambda (op kind) (declare (ignore kind)) (isa.pru:pru-insn-cost-units op))))

  (register-host-bytes :pru 'isa.pru::pru)
  (define-isel-host :pru
    :tiles #'pru-tiles
    :leaf-p (getf (pru-host) :leaf-p)
    :cost (lambda (op kind) (declare (ignore kind)) (isa.pru:pru-insn-cost-units op))
    :operand (getf (pru-host) :operand))

  ;; Unary negation as 0 - x (covered directly by RSBI rd, rs1, 0)
  (defrewrite wrap-neg-is-zero-sub (w x)
    (wrap w (- x))
    (wrap w (- 0 x))))
