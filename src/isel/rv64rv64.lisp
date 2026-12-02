;;;; rv64rv64.lisp - RV64 -> RV64: one description in both roles, covered and verified.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The identity pair: RV64 (src/isa/rv64) as the guest and as the host.
;;;; Nobody would recompile RV64 to itself for speed; the pair shows that
;;;; one description serves both roles (docs/isa.md): the guest side
;;;; reads each instruction's semantics as an expression to cover, the host
;;;; side (rv64.lisp) reads the same semantics as tiles, the generic matcher
;;;; covers the one with the other, and VERIFY-RV64 runs the guest
;;;; instruction (its interpreter function) and the plan (the tiles' bodies)
;;;; on random registers, fields and memory and compares what they write.
;;;; A plan that differs would mean the description reads differently in
;;;; its two roles.
;;;;
;;;; The guest side, like the PowerPC's (ppcx86.lisp): an instruction that
;;;; writes exactly one GPR, or guest memory and nothing else, with rd, rs1,
;;;; rs2 nonzero and distinct, gives the expression to cover; RV64-GUARDS
;;;; finds the field tests the plan needs by changing each assumption in
;;;; turn ((/= rd 0): a write to x0 is dropped).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(rv64-rv64-tilings verify-rv64 print-rv64-rv64))

  (defun rv64-rv64-tilings ()
    "for each RV64 instruction with one GPR result, or a store and nothing
     else: (name cost plan dest guards), cost and plan nil when no covering
     exists (INSN-PAIR-TILINGS)"
    (mapcar (lambda (x) (subseq x 0 5)) (insn-pair-tilings 'isa.rv64::rv64 (insn-host 'isa.rv64::rv64))))

  (defun verify-rv64 (name plan dest samples)
    "VERIFY-INSN-PAIR of RV64 instruction NAME's PLAN"
    (verify-insn-pair 'isa.rv64::rv64 (insn-host 'isa.rv64::rv64) name plan dest nil samples))

  (defun print-rv64-rv64 (&optional (samples 0))
    (let ((ts (rv64-rv64-tilings)) (*print-pretty* nil))
      (format t "rv64 tiles: ~D (no rv64 cost model: each costs 1)~%" (length (insn-tiles 'isa.rv64::rv64)))
      (dolist (x ts)
        (when (second x)
          (format t "~(~A~) [~D]~{ ~(~A~)~}~@[ when~{ ~(~A~)~}~]~@[ verified ~A~]~%" (first x) (second x)
                  (plan-ssa (third x)) (fifth x)
                  (and (> samples 0)
                       (format nil "~D/~D" (verify-rv64 (first x) (third x) (fourth x) samples) samples)))))
      (format t "rv64: ~D instructions with one GPR result or a store, ~D covered~%"
              (length ts) (count-if #'second ts))
      (format t "not covered:~{ ~(~A~)~}~%" (mapcar #'first (remove-if #'second ts)))
      (format t "no result to cover (control flow...):~{ ~(~A~)~}~%"
              (loop for i in (isa-insn-list 'isa.rv64::rv64)
                    unless (find (insn-name i) ts :key #'first) collect (insn-name i))))))
