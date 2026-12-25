;;;; enc.lisp - Axis CRIS run-time encoders made from the DEFCRIS encodings, and emitters.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.cris)

(define-isa-encoders cris :prefix "CRIS-ENC/" :name-fn cris-encoder-name :type (unsigned-byte 16))

(define-isa-emit cris-emit16 :width 16 :endian :little)

(define-isa-emit cris-emit32 :width 32 :endian :little)
