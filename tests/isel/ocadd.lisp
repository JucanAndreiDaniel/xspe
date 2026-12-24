;;;; ocadd.lisp - the CDC adders' range rewrites (host-cdc.lisp) and the subtractions as adds (subadd.lisp): proved, refuted beyond.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; OC-ADD-60 and OC-ADD-18 read the 6600's subtractive one's complement adders as two's complement sums,
;;;; which they are only for small operands. Each is proved by SAT for operands of its :widths (each
;;;; variable the low w bits of a free 72-bit field), then tried for operands as wide as the adder: there
;;;; the solver must find a counterexample (the end-around borrow, -0, the sign extension). A rewrite whose
;;;; range were not needed, or were wrong, would fail one of the two. The others hold for every operand
;;;; (each a free 72-bit signed field), at each width W of 8, 16 and 60.

(in-package :isel)

(let ((*print-pretty* nil))
  (flet ((prove (vars pattern replacement wrap-of)
           (let ((alist (mapcar (lambda (v) (cons v (funcall wrap-of v))) vars)))
             (car (prove-same (sublis alist pattern) (sublis alist replacement)
                              :fields (mapcar (lambda (v) (cons v 72)) vars))))))
    (dolist (c '((oc-add-60 60) (oc-add-18 18)))
      (destructuring-bind (name vars pattern replacement &optional widths) (cdr (find (first c) *own-rewrites* :key #'second))
        (format t "~(~A~): ~(~S~) = ~(~S~)~%" name pattern replacement)
        (format t "  operands of its :widths ~(~S~): ~(~A~)~%" widths
                (prove vars pattern replacement (lambda (v) `(wrap ,(second (assoc v widths)) ,v))))
        (format t "  operands of ~D bits, the adder's: ~(~A~)~%" (second c)
                (prove vars pattern replacement (lambda (v) `(wrap ,(second c) ,v))))))
    (dolist (name '(add-three-as-two wrap-dec-is-add sub-borrow-is-add sub-is-add-complement wrapped-not-is-xor))
      (destructuring-bind (name vars pattern replacement &optional widths) (find name (append *rewrites* (mapcar #'cdr *own-rewrites*)) :key #'first)
        (declare (ignore widths))
        (format t "~(~A~): ~(~S~) = ~(~S~)~%" name pattern replacement)
        (dolist (w (if (member 'w vars) '(8 16 60) '(nil)))
          (let ((ops (remove 'w vars)))
            (format t "  ~:[every operand~;~:*at ~D bits, every operand~]: ~(~A~)~%" w
                    (prove ops (subst w 'w pattern) (subst w 'w replacement) (lambda (v) `(sext 72 ,v))))))))))
