;;;; enc.lisp - Vitesse IQ2000/IQ10 host encoders from DEFIQ encodings and 32-bit BE emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.iq2000)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders iq2000 :prefix "IQ2000-ENC/" :name-fn iq2000-encoder-name :type (unsigned-byte 32) :refuse +enc-refused+ :export t)

(define-isa-emit iq2000-emit :width 32 :endian :big :array (*) :word-type (unsigned-byte 32) :refuse +enc-refused+)
