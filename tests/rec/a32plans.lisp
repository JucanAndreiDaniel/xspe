;;;; a32plans.lisp - rec_a32_cond's plans: those of the instructions its programs have.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded before the recompiler's glue (src/rec/a32.lisp), which asks the pair for every plan it has not been given.

(in-package :isel)

;; the plans of the programs' instructions alone, before the glue asks the pair for every one
(eval-when (:compile-toplevel :load-toplevel :execute)
  (let ((plans nil))
    (dolist (x '((isa.a32::a32 isa.a32::cmp-i-a1 isa.a32::add-i-a1 isa.a32::b-a1)
                 (isa.a32::t16 isa.a32::cmp-i-t1 isa.a32::add-i-t2 isa.a32::b-t1 isa.a32::b-t2 isa.a32::it-t1)))
      (dolist (p (car (auto-pair-plans (format nil "~(~A~) -> x86-64, rec_a32_cond's instructions" (first x))
                                       (first x) (isel-host :x86) :names (rest x) :strategy :best)))
        (push (list* (first p) (first x) (cdr p)) plans)))
    (setq *a32x86-auto* (cons (reverse plans) nil))))
