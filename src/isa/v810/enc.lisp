;;;; enc.lisp - NEC V810 / VUE run-time encoders made from DEFV810 encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.v810)

(define-isa-encoders v810 :prefix "V810-ENC/" :name-fn v810-encoder-name :type (unsigned-byte 32))

(define-isa-emit v810-emit16 :width 16 :endian :little)
