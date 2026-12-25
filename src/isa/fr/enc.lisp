;;;; src/isa/fr/enc.lisp - Fujitsu FR host encoders and big-endian 16-bit emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.fr)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders fr :prefix "FR-ENC/" :name-fn fr-encoder-name :type (unsigned-byte 32) :refuse +enc-refused+ :export t)

(define-isa-emit fr-emit :width 16 :endian :big :array (*) :word-type (unsigned-byte 32) :refuse +enc-refused+)
