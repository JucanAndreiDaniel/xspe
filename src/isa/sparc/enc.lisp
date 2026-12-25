;;;; enc.lisp - SPARC run-time encoders made from DEFSPARC encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.sparc)

(define-isa-encoders sparc :prefix "SPARC-ENC/" :name-fn sparc-encoder-name :type (unsigned-byte 32))

(define-isa-emit sparc-emit32 :width 32 :endian :big)
