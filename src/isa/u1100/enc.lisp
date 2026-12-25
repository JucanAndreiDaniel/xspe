;;;; enc.lisp - the UNIVAC 1100 host role: the run-time encoders, the times, and the refused tiles.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (M-enc/NAME fields...) for each instruction of model M -> its word,
;;;; from the same encodings as the guest (sem.lisp), the fields in the
;;;; encoding's order (j a x h i u, or a x h i u). A field that its place
;;;; cannot hold gives +ENC-REFUSED+, never a masked value.
;;;;
;;;; The times ([U1108-R1] Appendix E): the 1108's base time is 0.75 us, with
;;;; 0.75 us more for a reference to the bank of the instruction; MI 2.375,
;;;; DI 10.125. In nanoseconds, the operand in the other bank. The 1107's
;;;; times ([U1107] A): 4.0 us, multiply 12.0, divide 31.3 (DVF).
;;;;
;;;; Refused: tiles (:operand-path). A tile is an instruction that writes
;;;; one register of a value. Each 1100 operand goes through the index
;;;; increment, the indirect chain and the j field (ops.lisp), and its
;;;; register address through the PSR's D6: symexec sees one call, not a
;;;; value. The tiles need core's vocabulary to hold the 1100's operand
;;;; path, or a description of the 1100 with the path in core forms.

(in-package :isa.u1100)

(defconstant +enc-refused+ #xFFFFFFFFFFFFFFFF)

(define-isa-encoders nil :family u1100 :per-model t :name-fn u1100-encoder-name :type (unsigned-byte 32) :result-type (unsigned-byte 64) :refuse +enc-refused+)

(defun u1100-emit (cpu w word)
  "WORD to main storage word W; -> 1, or 0 and nothing stored for a refused word"
  (declare (type u1100 cpu) (type (unsigned-byte 32) w) (type (unsigned-byte 64) word))
  (if (= word +enc-refused+) 0 (progn (u1100-set-word cpu w word) 1)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun u1100-insn-time (m name)
    "the time of instruction NAME on model M in nanoseconds ([U1108-R1] E, [U1107] A), or nil"
    (if (eq m :u1107)
        (case name ((mi msi mf) 12000) ((di dsf df) 31300) (t 4000))
        (case name (mi 2375) (di 10125) (t 750)))))
