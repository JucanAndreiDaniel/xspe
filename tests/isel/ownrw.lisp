;;;; ownrw.lisp - a rewrite that is one kind of host's own (DEFREWRITE's :own) is tried on the hosts whose tables name its set, on no other.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The CDC 6600, A64 and PowerPC in one evaluator. The 6600's adder rewrites (host-cdc.lisp) spell a sum of
;;;; small values as a one's complement difference, which holds a new sum of small values: on A64 and PowerPC
;;;; the cover of an 8-bit difference went that way without an end (#4549). Here each host's rewrites of one
;;;; sum are listed, also under another host's cover, and the covers that did not end are made.

(in-package :isel)

(let ((*print-pretty* nil) (own (mapcar #'cadr *own-rewrites*)) (c60 (c60-host 'isa.cdc60::cdc6600)))
  (labels ((host (name) (if (eq name :cdc6600) c60 (isel-host name)))
           (own-tried () (loop for r in *rewrites* when (member (first r) own) collect (first r)))
           (sixty-p (x) (or (eql x 60) (and (consp x) (some #'sixty-p x))))
           (ops (p) (cond ((atom p) nil) ((eq (car p) :op) (cons (second p) (mapcan #'ops (nthcdr 4 p)))) (t (mapcan #'ops p))))
           (sums () (let ((*uwidth-leaf* (lambda (x) (and (consp x) (eq (car x) :reg) 8))))
                      (count-if #'sixty-p (rewrites-of '(+ (:reg a) (:reg b)))))))
    (format t "own: ~(~S~)~%" own)
    (assert (null (own-tried)))
    (dolist (h '(:cdc6600 :a64 :ppc))
      (with-isel-host ((host h))
        (format t "~(~A~): ~(~:[none~;~:*~S~]~), a sum's spellings of 60 bits ~D~%" h (own-tried) (sums))))
    (with-isel-host (c60)
      (let ((outer *rewrites*))
        (with-isel-host ((isel-host :a64))
          (format t "a64 under cdc6600: ~(~:[none~;~:*~S~]~), a sum's spellings of 60 bits ~D~%" (own-tried) (sums))
          (with-isel-host (c60)
            (format t "cdc6600 under both: ~D of ~D~%" (length (own-tried)) (length own))))
        (assert (eq outer *rewrites*))))
    ;; the same host gives the same list again, which REWRITE-INDEX keeps its table for
    (let ((lists (loop repeat 2 collect (with-isel-host (c60) *rewrites*)))) (assert (eq (first lists) (second lists))))
    (dolist (h '(:a64 :ppc))
      (dolist (g '((8 (wrap 8 (- (:reg a) (:reg b)))) (8 (wrap 8 (+ (:reg a) (:reg b))))
                   (32 (wrap 32 (- (:reg a) (:reg b)))) (8 (bit-at (wrap 9 (- (:reg a) (:reg b))) 8))))
        (destructuring-bind (w goal) g
          (let ((*uwidth-leaf* (lambda (x) (and (consp x) (eq (car x) :reg) w))))
            (with-isel-host ((host h))
              (multiple-value-bind (cost plan) (cover (simp goal) :i64 nil (make-hash-table :test 'equal))
                (assert cost)
                (format t "~(~A ~S~): ~(~S~)~%" h goal (ops plan))))))))))

;; an own rewrite that is declared after a host's covers is tried at its next one, and of two sets each name gives its own
(defrewrite late-of-cdc (a) (- (- a)) a :own :cdc-adder)
(defrewrite of-another-set (a) (- (- a)) a :own :another-adder)
(let ((own (mapcar #'cadr *own-rewrites*)))
  (flet ((own-of (rewrites) (loop for r in rewrites when (member (first r) own) collect (first r))))
    (with-isel-host ((c60-host 'isa.cdc60::cdc6600))
      (format t "cdc6600, one more declared: ~(~S~)~%" (own-of *rewrites*)))
    (dolist (sets '(() (:cdc-adder) (:another-adder) (:another-adder :cdc-adder)))
      (format t "~(~:[no set~;~:*~{~S~^, ~}~]~): ~(~:[none~;~:*~S~]~)~%" sets (own-of (rewrites-with-sets *rewrites* sets))))))
