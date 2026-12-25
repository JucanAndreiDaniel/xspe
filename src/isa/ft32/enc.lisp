;;;; enc.lisp - FTDI FT32 host encoders from DEFFT32 encodings and 32-bit LE emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ft32)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders ft32 :prefix "FT32-ENC/" :name-fn ft32-encoder-name :type (unsigned-byte 32) :refuse +enc-refused+ :export t)

(define-isa-emit ft32-emit32 :width 32 :endian :little :array (*) :word-type (unsigned-byte 32) :refuse +enc-refused+)

(defun ft32-emit-program (words &optional (base 0))
  "Write sequence of 32-bit FT32 instruction WORDS into guest memory at byte address BASE."
  (let ((addr base))
    (dolist (w words addr)
      (ft32-store 32 addr (wrap 32 w))
      (setq addr (+ addr 4)))))
