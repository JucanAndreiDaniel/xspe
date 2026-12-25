;;;; walkids.lisp - a walk of plans that starts inside another's (src/isel/tile.lisp, WALK-IDS).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; src/rec/gen.lisp binds *WALK-SHARED-IDS* to the ID table of the writes that it works on. A price or a length asked for
;;;; in that time walks a plan of its own, which is not in the table: it has to give what it gives outside.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun t-leaf (r) (list :leaf (list :reg r)))
  (defun t-op (name &rest args) (list* :op name :i64 (mapcar (constantly :i64) args) args))

  (defun t-walk (writes)
    "the walk of WRITES: each node's operation or register, a - before one computed before"
    (let ((out nil))
      (walk-shared writes (constantly :i64)
                   (lambda (p kind first args)
                     (declare (ignore kind args))
                     (push (format nil "~:[-~;~]~(~A~)" first (if (eq (car p) :leaf) (second (second p)) (second p))) out)
                     nil))
      (format nil "~{~A~^ ~}" (nreverse out))))

  (defun t-cost (writes)
    (let ((*tile-cost* (lambda (op kind) (declare (ignore op kind)) 10)) (*leaf-cost* (lambda (x kind) (declare (ignore x kind)) 1)))
      (writes-shared-cost writes (constantly :i64))))

  (defun t-writes-of (&rest plans) (mapcar (lambda (p) (cons '(:gpr nil) p)) plans))

  (defun t-show (name outer writes)
    "WRITES walked with no table, and with the table of OUTER's plans"
    (flet ((all () (list (t-walk writes) (t-cost writes) (length (plan-ssa (cdr (first writes)))))))
      (let ((alone (all))
            (inside (let ((*walk-shared-ids* (plan-id-table (mapcar #'cdr outer)))) (all))))
        (format t "~A: ~A, cost ~D: ~:[NOT ~;~]the same inside~%" name (first alone) (second alone) (equal alone inside)))))

  (let* ((sub (t-op 'add (t-leaf 'a) (t-leaf 'b)))
         (big (t-op 'mul sub (t-op 'neg sub)))
         (outer (t-writes-of big))
         (copy (t-op 'mov (t-leaf 'v)))
         (twice (t-op 'sub (t-op 'add (t-leaf 'a) (t-leaf 'b)) (t-op 'add (t-leaf 'a) (t-leaf 'b)))))
    (t-show "the outer plan" outer outer)
    (t-show "a part of it" outer (t-writes-of sub))
    (t-show "another plan" outer (t-writes-of copy))
    (t-show "an equal part built anew" outer (t-writes-of twice))
    (t-show "one of each" outer (t-writes-of sub copy))
    (t-show "no plan and another" outer (list (cons '(:gpr nil) copy) (cons '(:gpr nil) nil)))
    ;; the caller's table is the one used where it has the plans: no second one is made
    (let ((*walk-shared-ids* (plan-id-table (mapcar #'cdr outer))))
      (format t "the caller's table: ~A, ~A, ~A~%" (eq (walk-ids outer) *walk-shared-ids*)
              (eq (walk-ids (t-writes-of sub)) *walk-shared-ids*) (eq (walk-ids (t-writes-of copy)) *walk-shared-ids*)))))
