;;;; enc.lisp - CDC's 16-bit line's host role: an instruction's words at run time, from the same encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (M-enc/NAME fields...) for each instruction of model M -> the 48-bit
;;;; instruction word (the first word in bits 47-32, the second in 31-16),
;;;; or +ENC-REFUSED+ for a field too wide. (cdc16-emit code pos insn) puts
;;;; its words at word POS of CODE (16-bit words, big-endian, as the
;;;; memory holds them): one to three, as the Cyber 18 reads them
;;;; (ops.lisp's CDC16-LENGTH) -> the next position.

(in-package :isa.cdc16)

(defconstant +enc-refused+ #xFFFFFFFFFFFFFFFF)

(define-isa-encoders nil :family cdc16 :per-model t :name-fn cdc16-encoder-name :type (unsigned-byte 32) :result-type (unsigned-byte 64) :refuse +enc-refused+)

(defun cdc16-emit (code pos insn)
  "INSN's words at word POS of CODE (16-bit big-endian words) -> the next position"
  (declare (type (simple-array (unsigned-byte 8) (16384)) code) (type (unsigned-byte 32) pos)
           (type (unsigned-byte 64) insn))
  (if (= insn +enc-refused+)
      pos
      (let* ((w1 (ldb (byte 16 32) insn)) (w2 (ldb (byte 16 16) insn)) (w3 (ldb (byte 16 0) insn))
             (n (insn-length 1 w1 w2)))
        (setf (aref code (* 2 pos)) (ldb (byte 8 8) w1) (aref code (+ (* 2 pos) 1)) (ldb (byte 8 0) w1))
        (when (>= n 2)
          (setf (aref code (+ (* 2 pos) 2)) (ldb (byte 8 8) w2) (aref code (+ (* 2 pos) 3)) (ldb (byte 8 0) w2)))
        (when (= n 3)
          (setf (aref code (+ (* 2 pos) 4)) (ldb (byte 8 8) w3) (aref code (+ (* 2 pos) 5)) (ldb (byte 8 0) w3)))
        (+ pos n))))
