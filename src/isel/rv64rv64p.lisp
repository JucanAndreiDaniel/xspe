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

  (defun rv64-operand-value (kind x)
    (cond ((eq kind :i64) `(wrap 64 ,x))
          ((and (consp kind) (eq (car kind) :field)) `(wrap ,(second kind) ,x))
          (t x)))

  (defun prove-rv64-rv64 ()
    "((name status microseconds) ...) for every RV64 covering"
    (loop for (name cost plan dest) in (rv64-rv64-tilings)
          when plan
            collect (multiple-value-bind (r us)
                        (timed
                          (let* ((insn (find-insn 'isa.rv64::rv64 name))
                                 (e (cdr (first (guest-writes insn (guest-assumptions insn)))))
                                 (fields (mapcar (lambda (f) (cons (first f) (third f))) (insn-fields insn)))
                                 (host (catch 'unprovable (plan-expr plan (insn-tiles 'isa.rv64::rv64) #'rv64-operand-value))))
                            (cond ((eq (car host) :unsupported) host)
                                  (dest (prove-same `(wrap 64 ,e) host :fields fields))
                                  (t (prove-store-same e host :fields fields)))))
                      (list name r us))))

  (defun print-rv64-rv64-proofs ()
    (prove-report "rv64 -> rv64" (prove-rv64-rv64))))
