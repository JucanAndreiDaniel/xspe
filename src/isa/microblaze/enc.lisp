;;;; enc.lisp - MicroBlaze run-time encoders made from DEFMB encodings, and emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.microblaze)

(define-isa-encoders microblaze :prefix "MB-ENC/" :name-fn mb-encoder-name :type (unsigned-byte 32))

(defun mb-emit32 (code pos word)
  "Write 32-bit instruction WORD at byte offset POS of CODE in model byte order; -> POS + 4."
  (declare (type (simple-array (unsigned-byte 8) (16384)) code)
           (type (unsigned-byte 32) pos word))
  (with-isa (microblaze)
    (feature-case
      (:little-endian
       (setf (aref code pos) (ldb (byte 8 0) word)
             (aref code (+ pos 1)) (ldb (byte 8 8) word)
             (aref code (+ pos 2)) (ldb (byte 8 16) word)
             (aref code (+ pos 3)) (ldb (byte 8 24) word)))
      (t
       (setf (aref code pos) (ldb (byte 8 24) word)
             (aref code (+ pos 1)) (ldb (byte 8 16) word)
             (aref code (+ pos 2)) (ldb (byte 8 8) word)
             (aref code (+ pos 3)) (ldb (byte 8 0) word)))))
  (+ pos 4))
