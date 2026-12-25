;;;; enc.lisp - the CDC 12-bit host role's encoders: an instruction's words at run time, from the same encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (M-enc/NAME field ...) for each instruction of model M, the fields in
;;;; the encoding's order (MSB first), -> the 24-bit instruction word (the
;;;; first word in bits 23-12, the second in bits 11-0). An encoder refuses
;;;; a field the encoding cannot hold (docs/isa.md, "Emitter"): it returns
;;;; +ENC-REFUSED+, which no instruction word is, and never masks a value
;;;; into its field. (cdc12-emit code pos word n) stores the first N (1 or
;;;; 2) words of WORD as 16-bit big-endian cells, the memory's layout
;;;; (state.lisp); it stores nothing for a refused word and returns POS.
;;;; Static-subset functions (docs/isa.md, "Emitter").

(in-package :isa.cdc12)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders nil :family cdc12 :per-model t :name-fn cdc12-encoder-name :type (unsigned-byte 32) :result-type (unsigned-byte 32) :refuse +enc-refused+)

(defun cdc12-emit (code pos word n)
  "store the first N words of WORD at POS of CODE as 16-bit big-endian cells; -> the next position"
  (declare (type (simple-array (unsigned-byte 8) (16384)) code)
           (type (unsigned-byte 32) pos word) (type (unsigned-byte 8) n))
  (if (= word +enc-refused+)
      pos
      (progn
        (dotimes (k n)
          (let ((w (ldb (byte 12 (* 12 (- 1 k))) word)))
            (setf (aref code (+ pos (* 2 k))) (ldb (byte 8 8) w)
                  (aref code (+ pos (* 2 k) 1)) (ldb (byte 8 0) w))))
        (+ pos (* 2 n)))))
