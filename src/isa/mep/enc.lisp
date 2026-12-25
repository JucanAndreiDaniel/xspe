;;;; enc.lisp - Toshiba MeP host encoders from DEFMEP encodings and 16/32-bit LE emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.mep)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders mep :prefix "MEP-ENC/" :name-fn mep-encoder-name :type (unsigned-byte 32) :refuse +enc-refused+ :export t)

(defun mep-emit16 (code pos word)
  "Write 16-bit LE MeP halfword (high 16 bits of unified WORD) at byte POS; return (+ pos 2)."
  (declare (type (simple-array (unsigned-byte 8) (*)) code)
           (type (unsigned-byte 32) pos word))
  (if (= word +enc-refused+)
      pos
      (progn
        (setf (aref code pos)       (logand (ash word -16) #xFF)
              (aref code (+ pos 1)) (logand (ash word -24) #xFF))
        (+ pos 2))))

(defun mep-emit32 (code pos word)
  "Write 32-bit MeP instruction (hw LE then ext LE) at byte POS; return (+ pos 4)."
  (declare (type (simple-array (unsigned-byte 8) (*)) code)
           (type (unsigned-byte 32) pos word))
  (if (= word +enc-refused+)
      pos
      (progn
        (setf (aref code pos)       (logand (ash word -16) #xFF)
              (aref code (+ pos 1)) (logand (ash word -24) #xFF)
              (aref code (+ pos 2)) (logand word #xFF)
              (aref code (+ pos 3)) (logand (ash word -8) #xFF))
        (+ pos 4))))

(defun mep-emit (code pos word)
  "Emit unified 32-bit MeP WORD (2 bytes for maj 0..B, 4 bytes for maj C..F); return next POS."
  (declare (type (simple-array (unsigned-byte 8) (*)) code)
           (type (unsigned-byte 32) pos word))
  (if (= word +enc-refused+)
      pos
      (if (>= (ash word -28) #xC)
          (mep-emit32 code pos word)
          (mep-emit16 code pos word))))
