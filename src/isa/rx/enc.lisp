;;;; enc.lisp - Renesas RX prefix encoders from gen/opcodes.lisp and byte-stream emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.rx)

(define-isa-encoders nil :family rx :prefix "RX-ENC/" :name-fn rx-encoder-name :type (signed-byte 64))

(defun rx-emit-bytes (code pos word nbytes)
  "write the top NBYTES (1..4) of left-aligned 32-bit WORD into CODE at POS; -> POS + NBYTES"
  (declare (type (simple-array (unsigned-byte 8) (16384)) code)
           (type (unsigned-byte 32) pos word)
           (type (unsigned-byte 8) nbytes))
  (when (>= nbytes 1) (setf (aref code pos) (ldb (byte 8 24) word)))
  (when (>= nbytes 2) (setf (aref code (+ pos 1)) (ldb (byte 8 16) word)))
  (when (>= nbytes 3) (setf (aref code (+ pos 2)) (ldb (byte 8 8) word)))
  (when (>= nbytes 4) (setf (aref code (+ pos 3)) (ldb (byte 8 0) word)))
  (+ pos nbytes))
