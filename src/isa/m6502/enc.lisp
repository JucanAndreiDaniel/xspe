;;;; enc.lisp - the 6502 family as a host: run-time encoders made from the DEFOP encodings, and the emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A recompiler for a 6502 host writes instructions at run time
;;;; (docs/rec.md). As RV64's (src/isa/rv64/enc.lisp), the bytes come from
;;;; the one encoding the decoder reads, never from a second table:
;;;; DEFINE-M6502-ENCODERS makes, for each model and each instruction,
;;;;
;;;;   (mos6502-enc/lda-imm imm) -> the instruction word (opcode in the low byte)
;;;;
;;;; taking the encoding's fields in their order, each truncated to its
;;;; width, in the static subset. (m6502-emit code pos word n) writes the low
;;;; N bytes of a word (the instruction's length, M6502-MODE-LENGTH) into a
;;;; code buffer, little-endian [MCS6500] 3.4, and returns the next position.

(in-package :isa.m6502)

(define-isa-encoders nil :family m6502 :per-model t :name-fn m6502-encoder-name :type (unsigned-byte 32))

(defun m6502-emit (code pos word n)
  "write the low N bytes of WORD at POS of CODE, little-endian; -> POS + N"
  (declare (type (simple-array (unsigned-byte 8) (16384)) code)
           (type (unsigned-byte 32) pos) (type (unsigned-byte 64) word) (type (unsigned-byte 8) n))
  (dotimes (i n)
    (setf (aref code (+ pos i)) (ldb (byte 8 (* 8 i)) word)))
  (+ pos n))
