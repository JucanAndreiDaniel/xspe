;;;; enc.lisp - H8/300 family encoders: build the 32-bit opcode word(s) at run time from gen/opcodes.lisp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.h8300)

(define-isa-encoders nil :family h8300 :prefix "H8300-ENC/" :name-fn h8300-encoder-name :type (unsigned-byte 32))

(define-isa-emit h8300-emit16 :width 16 :endian :big)
