;;;; enc.lisp - TI PRU host encoders from DEFPRU encodings and 32-bit LE emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.pru)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders pru :prefix "PRU-ENC/" :name-fn pru-encoder-name :type (unsigned-byte 32) :refuse +enc-refused+ :export t)

(define-isa-emit pru-emit32 :width 32 :endian :little :array (*) :word-type (unsigned-byte 32) :refuse +enc-refused+)

(defun pru-emit-program (words &optional (base 0))
  "Write sequence of 32-bit PRU instruction WORDS into guest memory at byte address BASE."
  (let ((addr base))
    (dolist (w words addr)
      (pru-store 32 addr (wrap 32 w))
      (setq addr (+ addr 4)))))
