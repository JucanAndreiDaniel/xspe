;;;; enc.lisp - CEVA XpertTeak host encoders from DEFCEVA encodings and 16-bit LE emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ceva)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders ceva :prefix "CEVA-ENC/" :name-fn ceva-encoder-name :type (unsigned-byte 32) :refuse +enc-refused+ :export t)

(define-isa-emit ceva-emit :width 16 :endian :little :array (*) :word-type (unsigned-byte 32) :refuse +enc-refused+)
