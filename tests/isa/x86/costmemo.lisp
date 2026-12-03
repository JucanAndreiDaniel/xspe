;;;; costmemo.lisp - X86-FORM-COST-UNITS keeps its answers only while the tables and the model it
;;;; read them from are the ones in use: each answer next to the one computed now.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.x86)

(defun show (what name model)
  (let ((kept (x86-form-cost-units name model)) (now (cost-units (x86-form-cost name model))))
    (format t "~a: ~(~a~) ~(~a~) ~a~:[, but ~a as computed now~;~*~]~%" what name model kept (eql kept now) now)))

(show "first" 'add.r/m64.r64 'znver4)
(show "again" 'add.r/m64.r64 'znver4)
(show "another form" 'imul.r64.r/m64 'znver4)
(show "another model" 'add.r/m64.r64 'generic-cpu)
;; the model registered again, with ADD's class twice as dear
(let* ((m (find-cost-model 'znver4)) (class (x86-form-class 'add.r/m64.r64)) (rows nil))
  (maphash (lambda (c widths)
             (push (cons c (mapcar (lambda (w)
                                     (let ((e (cdr w)))
                                       (list (car w) (core::cost-lat e) (if (eq c class) (* 2 (core::cost-rtp e)) (core::cost-rtp e))
                                             (core::cost-uops e) (core::cost-ports e) (core::cost-src e))))
                                   widths))
                   rows))
           (core::costm-classes m))
  (core::register-cost-model 'znver4 (costm-isa m) (core::costm-role m) (core::costm-unit m) (core::costm-doc m) (costm-props m) rows))
(show "model registered again" 'add.r/m64.r64 'znver4)
(show "its other forms" 'imul.r64.r/m64 'znver4)
;; the mnemonic table replaced for a while: ADD priced as IMUL
(let ((*x86-mnemonic-classes* (let ((h (make-hash-table :test 'equal)))
                                (maphash (lambda (k v) (setf (gethash k h) v)) *x86-mnemonic-classes*)
                                (setf (gethash "add" h) :imul)
                                h)))
  (show "mnemonic table replaced" 'add.r/m64.r64 'znver4))
(show "the table back" 'add.r/m64.r64 'znver4)
;; the model the build selected, rebound
(let ((*cost-cpu* 'generic-cpu))
  (show "*cost-cpu* rebound" 'add.r/m64.r64 *cost-cpu*))
