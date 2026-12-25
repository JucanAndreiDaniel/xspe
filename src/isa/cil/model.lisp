;;;; model.lisp - .NET CIL models (ecma335, net8), each its own ISA over shared state CIL.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.cil)

(define-isa-model-accessors cil :role :cpu :sym-prefix :none :prop t :has t)

(defmacro defcilmodel (name &rest props)
  `(progn
     (defmodel ,name :family cil ,@props)
     (defisa ,name :width 48 :endian :little :state cil
       :doc ,(format nil ".NET CIL (ECMA-335 Partition III), model ~(~A~)" name))))
