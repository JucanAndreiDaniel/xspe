;;;; multiseed.lisp - verify SEEDED-EMIT handles single-slot, merged same-dword, and multi-slot seeds.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(defun count-heads (head form)
  (cond ((atom form) 0)
        ((eq (car form) head) (1+ (reduce #'+ (mapcar (lambda (x) (count-heads head x)) (cdr form)) :initial-value 0)))
        (t (reduce #'+ (mapcar (lambda (x) (count-heads head x)) form) :initial-value 0))))

(let ((f1 (seeded-emit '((seed isel::fpscr 0 2 0)) '((body))))
      (f2 (seeded-emit '((seed isel::msr 13 1 1) (seed isel::msr 4 1 1)) '((body))))
      (f3 (seeded-emit '((seed isel::hid2 29 1 1) (seed isel::msr 13 1 1) (seed isel::fpscr 0 2 0)) '((body))))
      (f4 (seeded-emit '((seed isel::msr 13 1 1) (seed isel::msr 63 1 1)) '((body)))))
  (format t "single: checks=~D join=~D patches=~D~%"
          (count-heads 'rec-seed-check f1) (count-heads 'rec-seed-join f1) (count-heads 'rec-patch-rel32 f1))
  (format t "same-dword: checks=~D join=~D patches=~D~%"
          (count-heads 'rec-seed-check f2) (count-heads 'rec-seed-join f2) (count-heads 'rec-patch-rel32 f2))
  (format t "multi-slot: checks=~D join=~D patches=~D~%"
          (count-heads 'rec-seed-check f3) (count-heads 'rec-seed-join f3) (count-heads 'rec-patch-rel32 f3))
  (format t "multi-dword: checks=~D join=~D patches=~D~%"
          (count-heads 'rec-seed-check f4) (count-heads 'rec-seed-join f4) (count-heads 'rec-patch-rel32 f4)))
