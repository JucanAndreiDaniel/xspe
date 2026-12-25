;;;; enc.lisp - TI MSP430 / MSP430X run-time encoders made from DEFMSP430 encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.msp430)

(define-isa-encoders msp430 :prefix "MSP430-ENC/" :name-fn msp430-encoder-name :type (unsigned-byte 16))

(define-isa-emit msp430-emit16 :width 16 :endian :little)
