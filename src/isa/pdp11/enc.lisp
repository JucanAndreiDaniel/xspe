;;;; enc.lisp - the PDP-11 host role's encoders: an instruction word at run time, from the same encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (pdp11-enc/NAME field ...) for each instruction of the table (gen/; a
;;;; name has one encoding in every model that has it), the fields in the
;;;; encoding's order (MSB first), -> the 16-bit word. An operand's words
;;;; (an index, an immediate, an address: modes 27, 37, 6x, 7x) follow the
;;;; instruction word, the source's before the destination's, as
;;;; pdp11-assemble (asm.lisp) places them; (pdp11-enc-spec mode reg) is an
;;;; operand field. (pdp11-emit16 code pos word) stores a word
;;;; little-endian. Static-subset functions (docs/isa.md, "Emitter").

(in-package :isa.pdp11)

(define-isa-encoders nil :family pdp11 :prefix "PDP11-ENC/" :name-fn pdp11-encoder-name :type (unsigned-byte 32))

(defun pdp11-enc-spec (mode reg)
  "an operand field: MODE (0-7) in bits 5-3, register REG in bits 2-0"
  (declare (type (unsigned-byte 3) mode reg))
  (logior (ash mode 3) reg))

(define-isa-emit pdp11-emit16 :width 16 :endian :little)
