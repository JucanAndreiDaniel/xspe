;;;; ranged.lisp - the cover applies a range rewrite below itself only to a smaller expression, so it ends.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A range rewrite (DEFREWRITE's :widths) spells an operation in more of the same operations: the 6600's add
;;;; as its one's complement subtraction with the borrow computed (host-cdc.lisp's OC-ADD-60). The identities
;;;; of every host give the addition back (a subtraction as an add), a longer one each time, which no cycle
;;;; guard meets; on any host that loaded the rewrite the cover of a 32-bit add did not end. So while such a
;;;; rewrite is under way it applies again only to a smaller expression.

(in-package :isel)

(defvar *range-path* nil
  "((name . size) ...): the range rewrites under way in the cover, each with the size of what it rewrote")

(defun cover-rewritten (expr form kind leaves memo)
  "COVER of FORM, a rewrite of EXPR; nothing when a range rewrite made it and that rewrite is under way on an
   expression no larger than EXPR"
  (let* ((name (loop for (name vars pattern replacement widths) in *rewrites*
                     when (and widths
                               (let ((b (rewrite-applies vars pattern widths expr)))
                                 (and (not (eq b :fail)) (equal (sublis b replacement) form))))
                       return name))
         (size (and name (term-size expr)))
         (open (and name (assoc name *range-path*))))
    (if (and open (>= size (cdr open)))
        (values nil nil)
        (let ((*range-path* (if name (acons name size *range-path*) *range-path*)))
          (cover (simp (explicit-conditions (simp form))) kind leaves memo)))))
