;;;; enc.lisp - the CDC 48-bit line's host role: an instruction's 24 bits at run time, from the same encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (M-enc/NAME b m) for each instruction of model M -> the 24-bit
;;;; instruction, or +ENC-REFUSED+ for a field too wide. (cdc48-emit code
;;;; pos insn) puts it at half-step POS of CODE (48-bit words, as the memory
;;;; holds them: 64 bits big-endian each, the upper instruction in bits
;;;; 47-24) -> the next position.

(in-package :isa.cdc48)

(defconstant +enc-refused+ #xFFFFFFFF)

(define-isa-encoders nil :family cdc48 :per-model t :name-fn cdc48-encoder-name :type (unsigned-byte 32) :result-type (unsigned-byte 32) :refuse +enc-refused+)

(defun cdc48-emit (code pos insn)
  "INSN at half-step POS of CODE (8-byte big-endian words, the 48 bits low) -> the next position"
  (declare (type (simple-array (unsigned-byte 8) (16384)) code) (type (unsigned-byte 32) pos insn))
  (if (= insn +enc-refused+)
      pos
      (let* ((wa (* 8 (ash pos -1))) (sh (if (= (logand pos 1) 0) 24 0)) (w 0))
        (declare (type (unsigned-byte 64) w))
        (dotimes (k 8) (setq w (logior (ash w 8) (aref code (+ wa k)))))
        (setq w (logior (logand w (lognot (ash #xFFFFFF sh))) (ash insn sh)))
        (dotimes (k 8) (setf (aref code (+ wa k)) (ldb (byte 8 (* 8 (- 7 k))) w)))
        (+ pos 1))))
