;;;; enc.lisp - LatticeMico32 run-time encoders made from DEFLM32 encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.lm32)

(define-isa-encoders lm32 :prefix "LM32-ENC/" :name-fn lm32-encoder-name :type (unsigned-byte 32))

(define-isa-emit lm32-emit32 :width 32 :endian :big)
