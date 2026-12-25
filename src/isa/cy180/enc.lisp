;;;; enc.lisp - CDC Cyber 180 run-time encoders made from DEFC180 encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.cy180)

(define-isa-encoders cy180 :prefix "CY180-ENC/" :name-fn cy180-encoder-name :type (unsigned-byte 32))

(define-isa-emit cy180-emit16 :width 16 :endian :big)
