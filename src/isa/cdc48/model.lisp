;;;; model.lisp - the CDC 48-bit line's models: the family, its accessors and DEFCDC48.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One description of the 1604's instruction set ([C1604RM]), each model
;;;; its own ISA on the one state CDC48. The 1604 and 1604-A/B/C share the
;;;; 62 instructions; the 3600, its successor, keeps their format (f 6, b 3,
;;;; m 15) and the 48-bit word, and the 3200 and 3300 the format on 24-bit
;;;; words: those are the models still to come (README.md).

(in-package :isa.cdc48)

(define-model-family cdc48)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun cdc48-models ()
    (mapcar (lambda (m) (intern (symbol-name m) :keyword)) (family-models 'cdc48 :cpu)))
  (defun cdc48-model-isa (m) (model-isa-of m (intern (symbol-name m) :isa.cdc48)))
  (defun cdc48-model-prop (m key &optional (default nil defaultp))
    (let ((v (getf (find-model m) key :none)))
      (cond ((not (eq v :none)) v)
            (defaultp default)
            (t (error "the CDC 48-bit model ~(~A~) has no ~S" m key)))))
  (defun cdc48-sym (m suffix)
    (intern (concatenate 'string (symbol-name m) "-" (string suffix)) :isa.cdc48)))

(defmacro with-cdc48-model ((m) &body body)
  `(with-isa (,(cdc48-model-isa m)) ,@body))

;; a model's ISA: the 24-bit instruction, the upper or the lower half of the word at P
(defmacro defcdc48 (name &rest props)
  `(progn
     (defmodel ,name :family cdc48 ,@props)
     (defisa ,name :width 24 :endian :big :state cdc48
       :doc ,(format nil "CDC 48-bit line, the model ~(~A~)" name))))

(defmacro defcdc48sem (name (&rest params) &body body)
  "DEFSEMANTICS for the models' one state, in the first model's ISA"
  `(defsemantics ,(cdc48-model-isa (first (cdc48-models))) ,name ,params ,@body))
