;;;; enc.lisp - FR-V run-time encoders made from DEFFRV records, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.frv)

(define-isa-encoders frv :prefix "FRV-ENC/" :name-fn frv-encoder-name :type (unsigned-byte 32))

(define-isa-emit frv-emit32 :width 32 :endian :big)
