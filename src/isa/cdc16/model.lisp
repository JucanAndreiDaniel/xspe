;;;; model.lisp - CDC's 16-bit line's models: the family, its accessors and DEFCDC16.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One description of the 1700's instruction set ([C1700RM]), each model
;;;; its own ISA on the one state CDC16. The 1704 and the 1714 share the
;;;; basic set; the Cyber 18's processor ([CY18HR]) runs the same set and
;;;; adds the enhanced instructions (sem18.lisp), the model cy18.

(in-package :isa.cdc16)

(define-isa-model-accessors cdc16 :role :cpu :prop t)

;; a model's ISA: the words at P, P + 1 and P + 2 as one 48-bit instruction
;; word, P's in bits 47-32 (exec.lisp)
(defmacro defcdc16 (name &rest props)
  `(progn
     (defmodel ,name :family cdc16 ,@props)
     (defisa ,name :width 48 :endian :big :state cdc16
       :doc ,(format nil "CDC 16-bit line, the model ~(~A~)" name))))
