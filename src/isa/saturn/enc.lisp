;;;; enc.lisp - the Saturn host role's encoders: an instruction's nibbles at run time, from the same encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (M-enc/NAME field ...) for each instruction of model M, the fields in
;;;; the encoding's order (MSB first), -> the 32-bit word of its first 8
;;;; nibbles, the first nibble lowest (gen/opcodes.lisp). An encoder refuses
;;;; a field that the encoding cannot hold: it gives +ENC-REFUSED+, which is
;;;; no instruction's word, and never masks a value into its field
;;;; (docs/isa.md, "Emitter"). (saturn-emit cpu a word n) stores the first N
;;;; nibbles of WORD from nibble address A and gives the next address; for a
;;;; refused word it stores nothing and gives A. LC and LA take their data
;;;; nibbles after the code: the caller stores them (SATURN-SET-NIB).

(in-package :isa.saturn)

(defconstant +enc-refused+ #xFFFFFFFFF)

(define-isa-encoders nil :family saturn :per-model t :name-fn saturn-encoder-name :type (unsigned-byte 32) :result-type (unsigned-byte 64) :refuse +enc-refused+)

(defun saturn-emit (cpu a word n)
  "the first N nibbles of WORD from nibble address A; -> the next address, or A for a refused word"
  (declare (type saturn cpu) (type (unsigned-byte 32) a) (type (unsigned-byte 64) word) (type (unsigned-byte 8) n))
  (if (= word +enc-refused+)
      a
      (progn
        (dotimes (k n) (saturn-set-nib cpu (+ a k) (wrap 4 (ash word (- (* 4 k))))))
        (the (unsigned-byte 32) (+ a n)))))
