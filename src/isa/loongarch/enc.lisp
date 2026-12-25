;;;; enc.lisp - LoongArch run-time encoders made from DEFLA encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.loongarch)

(define-isa-encoders loongarch :prefix "LA-ENC/" :name-fn la-encoder-name :type (unsigned-byte 32))

(define-isa-emit la-emit32 :width 32 :endian :little)
