;;;; ocflags.lisp - the flag identities (flagarith.lisp, host-cdc.lisp's OC-GE-60): each proved where its :widths hold, refuted beyond.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each identity gives a flag (Z, a carry, an overflow, a compare) as arithmetic, for a host with no
;;;; instruction that sets a register from a compare. Each is proved by SAT at W = 8 and 16 bits, each
;;;; operand that its :widths name the low bits of a free 72-bit field, the others free 72-bit signed
;;;; values. One with :widths is then tried with every operand free: the solver must refute it, so that
;;;; the range is needed. OC-GE-60, the 6600's own, is proved at its widths and refuted at 60 bits.

(in-package :isel)

(let ((*print-pretty* nil))
  (labels ((prove (vars pattern replacement wrap-of)
             (let ((alist (mapcar (lambda (v) (cons v (funcall wrap-of v))) vars)))
               (car (prove-same (sublis alist pattern) (sublis alist replacement)
                                :fields (mapcar (lambda (v) (cons v 72)) vars)))))
           (bound (v widths w)
             (let ((g (second (assoc v widths)))) (if (eq g 'w) w g))))
    (dolist (name '(zero-test-is-carry carry-out-is-sum-bit not-borrow-is-sum-bit add-overflow-cin-signs
                    sub-overflow-borrow-signs equal-is-both-ge oc-ge-60))
      (destructuring-bind (name vars pattern replacement &optional widths) (find name (append *rewrites* (mapcar #'cdr *own-rewrites*)) :key #'first)
        (format t "~(~A~): ~(~S~) = ~(~S~), :widths ~(~S~)~%" name pattern replacement widths)
        (dolist (w (if (member 'w vars) '(8 16) '(nil)))
          (let ((ops (remove 'w vars)) (p (subst w 'w pattern)) (r (subst w 'w replacement)))
            (format t "  ~:[~;~:*at ~D bits, ~]~:[every operand~;operands of its :widths~]: ~(~A~)~%" w widths
                    (prove ops p r (lambda (v) (let ((b (bound v widths w))) (if b `(wrap ,b ,v) `(sext 72 ,v))))))
            (when widths
              (format t "  ~:[~;~:*at ~D bits, ~]operands ~:[of 72 bits~;of 60 bits~]: ~(~A~)~%" w (eq name 'oc-ge-60)
                      (prove ops p r (lambda (v) (declare (ignore v))
                                       (if (eq name 'oc-ge-60) `(wrap 60 ,v) `(sext 72 ,v))))))))))))
