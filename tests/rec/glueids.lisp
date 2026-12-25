;;;; glueids.lisp - the recompiler's glue forms, asked for in the middle of a walk of plans (emitx86.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A form is worked out when it is asked for first, and the spill's prices ask while they walk their own plans, with
;;;; those plans' ID table bound (gen.lisp, ISEL::*WALK-SHARED-IDS*). The cover then walked its plans with that table and
;;;; ctil stopped; with the answer in the search cache nothing was worked out, and nothing seen. So here nothing is
;;;; kept, and each form is asked for alone and with a table bound that has none of its plans.

(in-package :rec)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setf (symbol-function 'core:cached-search-eval) (lambda (tag key thunk) (declare (ignore tag key)) (funcall thunk)))

  (defun t-fresh (memo ids ask)
    "ASK's answer with MEMO empty and the ID table IDS bound"
    (clrhash memo)
    (let ((isel::*walk-shared-ids* ids)) (funcall ask))))

;; not asked for: :v128-store is proved over a guest's vector registers, and no guest is in scope here; :compare-branch
;; is two forms, never one
(let ((n 0) (bad nil))
  (dolist (g isel:*glue-goals*)
    (let ((goal (first g)))
      (unless (member goal '(:v128-store :compare-branch))
        (let* ((ask (lambda () (rec-glue-form-name goal nil)))
               (alone (t-fresh *rec-glue-forms* nil ask))
               (inside (t-fresh *rec-glue-forms* (make-hash-table :test 'eq) ask)))
          (incf n)
          (unless (and alone (equal alone inside)) (push (list goal alone inside) bad))))))
  (format t "~D asked for alone and inside another walk: ~:[~{~%~S~}~;the same~]~%" n (null bad) (nreverse bad)))
