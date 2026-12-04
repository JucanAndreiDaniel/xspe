;;;; coverord.lisp - an SPU instruction's plan does not change with what the search did before it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The instructions whose fields have the same widths share the cover's
;;;; memo table (GUEST-MEMO). A cover that met a cycle left out the ways
;;;; through the expression under way, so the memo table does not keep it
;;;; (tile.lisp, *COVER-SCRATCH*). When it did, LQX's plan cost 1767 after
;;;; FSM was searched in the same table, and 2017 alone.

(in-package :isel)

(defun printed (x)
  (let ((*package* (find-package :keyword)) (*print-circle* t) (*print-pretty* nil))
    (prin1-to-string x)))

(let* ((alone (assoc 'isa.spu::lqx (spu-x86-search (list 'isa.spu::lqx))))
       (after (assoc 'isa.spu::lqx (spu-x86-search (list 'isa.spu::fsm 'isa.spu::lqx)))))
  (format t "lqx alone: cost ~D~%" (first (second alone)))
  (format t "lqx after fsm: cost ~D~%" (first (second after)))
  (format t "the same plan: ~:[no~;yes~]~%" (string= (printed alone) (printed after))))
