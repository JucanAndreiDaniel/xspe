;;;; enc.lisp - the VAX host role's encoders: an instruction's opcode bytes and operand specifiers at run time, from the same table.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (vax-enc/NAME) for each opcode of the table (gen/opcodes.lisp, one
;;;; function per canonical name) -> its opcode as one value, the first
;;;; stream byte in bits 7-0 (#xFD and the second byte for the two-byte
;;;; opcodes, [VAXARM] "Instruction Formats", unverified). (vax-opcode-bytes
;;;; NAME) is 1 or 2 (a constant). An operand specifier's first byte is
;;;; (vax-enc-spec mode reg); the displacement or immediate bytes follow,
;;;; little-endian, in the order vax-assemble (asm.lisp) writes them.
;;;; vax-emit8 stores a byte. Static-subset functions (docs/isa.md,
;;;; "Emitter").

(in-package :isa.vax)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun vax-encoder-name (insn-name)
    "the encoder of instruction INSN-NAME"
    (intern (concatenate 'string "VAX-ENC/" (symbol-name insn-name)) :isa.vax))

  (defun vax-opcode-bytes (name)
    "the opcode bytes of instruction NAME: 1 or 2"
    (if (> (third (or (vax-encoding-entry name) (error "no VAX opcode ~S" name))) #xFF) 2 1)))

(defmacro define-vax-encoders ()
  `(progn
     ,@(loop for (name nil op) in (vax-encodings)
             collect `(defun ,(vax-encoder-name name) () ,op))))

(define-vax-encoders)

(defun vax-enc-spec (mode reg)
  "the first byte of an operand specifier: MODE (0-15) and register REG"
  (declare (type (unsigned-byte 4) mode reg))
  (logior (ash mode 4) reg))

(define-isa-emit vax-emit8 :width 8)
