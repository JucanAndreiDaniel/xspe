;;;; model.lisp - Erlang/OTP BEAM edition models (otp24, otp27) over shared state BEAM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.beam)

(define-isa-model-accessors beam :role :cpu :sym-prefix :none :prop t :has t)

(defmacro defbeammodel (name &rest props)
  `(progn
     (defmodel ,name :family beam ,@props)
     (defisa ,name :width 64 :endian :little :state beam
       :doc ,(format nil "Erlang BEAM VM bytecode, model ~(~A~)" name))))
