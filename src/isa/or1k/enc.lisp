;;;; enc.lisp - OpenRISC 1000 run-time encoders made from DEFOR1K encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.or1k)

(define-isa-encoders or1k :prefix "OR1K-ENC/" :name-fn or1k-encoder-name :type (unsigned-byte 32))

(define-isa-emit or1k-emit32 :width 32 :endian :big)
