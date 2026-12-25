;;;; enc.lisp - NEC uCOM-4 host encoders from DEFUC encodings and byte emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ucom4)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders ucom4 :prefix "UCOM4-ENC/" :name-fn ucom4-encoder-name :type (unsigned-byte 32) :refuse +enc-refused+ :export t)

(defun ucom4-emit (code pos word nbytes)
  "Write WORD (1 or 2 bytes) into CODE at POS; return next position, or POS if refused."
  (declare (type (simple-array (unsigned-byte 8) (*)) code)
           (type (unsigned-byte 32) pos word nbytes))
  (if (= word +enc-refused+)
      pos
      (progn
        (setf (aref code pos) (logand (ash word -8) #xFF))
        (when (= nbytes 2)
          (setf (aref code (+ pos 1)) (logand word #xFF)))
        (+ pos nbytes))))
