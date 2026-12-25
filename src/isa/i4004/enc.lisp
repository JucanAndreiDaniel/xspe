;;;; src/isa/i4004/enc.lisp - Encoders and emitter for Intel 4004.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.i4004)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders i4004 :prefix "I4004-ENC/" :name-fn i4004-encoder-name :type (unsigned-byte 32) :result-type (unsigned-byte 32) :refuse +enc-refused+)

(define-isa-emit i4004-emit :width 8 :array (*) :word-type (unsigned-byte 32))
