;;;; enc.lisp - AVR run-time encoders made from the DEFAVR encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; DEFINE-AVR-ENCODERS builds (avr-enc/<name> fields...) for every instruction
;;;; defined in the active model, taking fields MSB first from the one encoding
;;;; table the decoder reads.

(in-package :isa.avr)

(define-isa-encoders avr :prefix "AVR-ENC/" :name-fn avr-encoder-name :type (unsigned-byte 16))

(define-isa-emit avr-emit16 :width 16 :endian :little)
