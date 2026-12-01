;;;; spuspvp.lisp - SPU -> SPIR-V: every lane covering proved equal to the SPU semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An SPU lane map and its SPIR-V covering (SPU-TILINGS, spuspv.lisp) are
;;;; compared lane-wise, for every value of the lane operands (each a free
;;;; 32-bit value: an immediate lifted into a splatted operand is proved for
;;;; every lane value, which covers every immediate): (wrap 32 guest lane)
;;;; against (wrap 32 plan), a :u32 operand being (wrap 32 x) and a :bool
;;;; one its 0 or 1.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(prove-spu-spv print-spu-spv-proofs))

  (defun leaves-back (plan alist)
    "PLAN with each leaf found in ALIST ((operand . param) ...) as its lane param"
    (if (eq (car plan) :leaf)
        (let ((hit (assoc (second plan) alist :test #'equal)))
          (if hit (list :leaf (cdr hit)) plan))
        (list* (first plan) (second plan) (third plan) (fourth plan)
               (mapcar (lambda (p) (leaves-back p alist)) (cddddr plan)))))

  (defun prove-spu-spv ()
    "((name status microseconds) ...) for every SPU lane covering"
    (loop for (name cost ssa plan) in (spu-tilings)
          when plan
            collect (multiple-value-bind (r us)
                        (timed
                          (multiple-value-bind (params body args) (spu-lane-map (find-insn 'isa.spu::spu name))
                            (let ((host (catch 'unprovable
                                          (plan-expr (leaves-back plan (mapcar #'cons args params))
                                                     (spv-int-tiles) #'spv-operand-value))))
                              (if (eq (car host) :unsupported)
                                  host
                                  (prove-same `(wrap 32 ,body) `(wrap 32 ,host)
                                              :fields (mapcar (lambda (p) (cons p 32)) params))))))
                      (list name r us))))

  (defun print-spu-spv-proofs ()
    (prove-report "spu -> spir-v" (prove-spu-spv))))
