;;;; enc.lisp - MIPS as a host: run-time encoders per model, made from the DEFMIPS encodings, and the emitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A recompiler for a MIPS host (the PS2's EE running PS1 code, docs/isa.md
;;;; "As a host") writes instruction words at run time. As with RV64's
;;;; (src/isa/rv64/enc.lisp) the words come from the one encoding the decoder
;;;; also reads: DEFINE-MIPS-ENCODERS makes, for each model M and each of its
;;;; instructions with semantics,
;;;;
;;;;   (M-enc/addu rs rt rd) -> the 32-bit word
;;;;
;;;; taking the encoding's fields in their order (MSB first), each truncated
;;;; to its width. (mips-emit32 code pos word) writes a word little-endian
;;;; into a code buffer and returns the next position. tests/isa/mips checks
;;;; the words against LLVM's assembler and decodes them.

(in-package :isa.mips)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun mips-encoder-name (m insn-name)
    "the encoder of instruction INSN-NAME in model M (a keyword)"
    (intern (concatenate 'string (symbol-name m) "-ENC/" (symbol-name insn-name)) :isa.mips)))

(defmacro define-mips-encoders ()
  `(progn
     ,@(loop for m in (mips-models)
             append (loop for i in (isa-insn-list (mips-model-isa m))
                          collect `(defun ,(mips-encoder-name m (insn-name i)) ,(mapcar #'first (insn-fields i))
                                     (declare ,@(mapcar (lambda (f) `(type (unsigned-byte 32) ,(first f)))
                                                        (insn-fields i)))
                                     (logior ,(insn-match i)
                                             ,@(mapcar (lambda (f)
                                                         `(ash (ldb (byte ,(third f) 0) ,(first f)) ,(second f)))
                                                       (insn-fields i))))))))

(define-mips-encoders)

(defun mips-emit32 (code pos word)
  "write WORD at POS of CODE, little-endian; -> POS + 4"
  (declare (type (simple-array (unsigned-byte 8) (16384)) code)
           (type (unsigned-byte 32) pos word))
  (dotimes (i 4)
    (setf (aref code (+ pos i)) (ldb (byte 8 (* 8 i)) word)))
  (+ pos 4))
