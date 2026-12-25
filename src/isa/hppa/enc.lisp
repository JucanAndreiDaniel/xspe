;;;; enc.lisp - PA-RISC encoders from gen/opcodes.lisp and big-endian word emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.hppa)

(define-isa-encoders nil :family hppa :prefix "HPPA-ENC/" :name-fn hppa-encoder-name :type (signed-byte 64))

(define-isa-emit hppa-emit32 :width 32 :endian :big)
