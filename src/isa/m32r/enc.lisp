;;;; enc.lisp - M32R run-time encoders made from the DEFM32R encodings, and emitters.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; DEFINE-M32R-ENCODERS builds (m32r-enc/<name> fields...) for every instruction
;;;; defined in the active model, returning the 32-bit unified encoding word
;;;; (for 16-bit instructions, the 16-bit halfword in bits 31..16).

(in-package :isa.m32r)

(define-isa-encoders m32r :prefix "M32R-ENC/" :name-fn m32r-encoder-name :type (unsigned-byte 32))

(define-isa-emit m32r-emit16 :width 16 :endian :big)

(define-isa-emit m32r-emit32 :width 32 :endian :big)
