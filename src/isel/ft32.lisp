;;;; src/isel/ft32.lisp - FTDI FT32 as an isel host: automatic tiles from DEFFT32 semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; The host layer of src/isa/ft32 (docs/isa.md, "As a host"), made by the
;;;; builder that every DEFINSN host shares (host.lisp: INSN-HOST):
;;;;
;;;;  - R0..R31 are 32-bit GPRs (:reg n) with no hard-wired zero register
;;;;    ($r29=$fp, $r30=$cc, $r31=$sp are architectural aliases).
;;;;  - Pure GPR ALU/shift/bitfield/mul/immediate/load instructions and memory stores
;;;;    are extracted directly from DEFFT32 semantics.
;;;;  - Costs come from ISA.FT32:FT32-INSN-COST-UNITS (core:cost + fetch width).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(ft32-insn-result ft32-tiles ft32-host))

  (defun ft32-insn-result (insn) (host-insn-result insn))
  (defun ft32-tiles () (insn-tiles 'isa.ft32::ft32))

  (defun ft32-host ()
    "Host table (tile.lisp) for FTDI FT32."
    (insn-host 'isa.ft32::ft32
               :cost (lambda (op kind) (declare (ignore kind)) (isa.ft32:ft32-insn-cost-units op))))

  (register-host-bytes :ft32 'isa.ft32::ft32)
  (define-isel-host :ft32
    :tiles #'ft32-tiles
    :leaf-p (getf (ft32-host) :leaf-p)
    :cost (lambda (op kind) (declare (ignore kind)) (isa.ft32:ft32-insn-cost-units op))
    :operand (getf (ft32-host) :operand))

  ;; Constant zero via LDK sext20(0) and unary negation as 0 - x (SUB + LDK 0)
  (defrewrite ft32-zero-is-sext20 ()
    0
    (wrap 32 (sext 20 0)))

  (defrewrite wrap-neg-is-zero-sub (w x)
    (wrap w (- x))
    (wrap w (- 0 x))))
