;;;; enc.lisp - CDC Cyber 200 / Model 205 run-time encoders made from DEFINSN encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.cy200)

(define-isa-encoders cy200 :prefix "CY200-ENC/" :name-fn cy200-encoder-name :type (unsigned-byte 64))

(define-isa-emit cy200-emit32 :width 32 :endian :big)
