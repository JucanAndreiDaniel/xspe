;;;; dispatch.lisp - the SVC dispatch: each number to its DEFSVC handler. Loaded after every DEFSVC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.horizon.kernel)

(defmacro define-svc-dispatch ()
  `(defun svc-dispatch (cpu n)
     "run SVC N for CPU -> 0, or 1 when the table has it and the kernel no
      body (a stub), 2 when no SVC has the number"
     (declare (type a64 cpu) (type (unsigned-byte 32) n))
     (case n
       ,@(mapcar (lambda (e) `(,(car e) (,(cdr e) cpu) 0)) (sort (copy-list *kernel-svcs*) #'< :key #'car))
       (t (if (= (svc-known-p n) 1) 1 2)))))

(define-svc-dispatch)
