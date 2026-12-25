;;;; enc.lisp - Ubicom IP2K host encoders from DEFIP2K encodings and 16-bit BE emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ip2k)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders ip2k :prefix "IP2K-ENC/" :name-fn ip2k-encoder-name :type (unsigned-byte 32) :refuse +enc-refused+ :export t)

(define-isa-emit ip2k-emit :width 16 :endian :big :array (*) :word-type (unsigned-byte 32) :refuse +enc-refused+)
