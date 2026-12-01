;;;; rv64rv64p.lisp - RV64 -> RV64: every covering proved equal to the guest semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The guest side is what the RV64 instruction writes as symexec finds it
;;;; (not its normal form: SIMP is checked too); the host side the plan's
;;;; instructions composed, a register operand (wrap 64 x), a field operand
;;;; of w bits (wrap w x).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(prove-rv64-rv64 print-rv64-rv64-proofs))

  (defun prove-rv64-rv64 ()
    "((name status microseconds) ...) for every RV64 covering (PROVE-INSN-PAIR)"
    (prove-insn-pair 'isa.rv64::rv64 (insn-host 'isa.rv64::rv64) (rv64-rv64-tilings)))

  (defun print-rv64-rv64-proofs ()
    (prove-report "rv64 -> rv64" (prove-rv64-rv64))))
