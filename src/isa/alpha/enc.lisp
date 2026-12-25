;;;; enc.lisp - the Alpha host role's encoders: an instruction word at run time, from the same encodings.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (alpha-enc/NAME field ...) for each instruction of the table (gen/; a
;;;; name has one encoding in every model that has it), the fields in the
;;;; encoding's order (MSB first), -> the 32-bit word: (alpha-enc/addq.i ra
;;;; lit rc), (alpha-enc/ldq ra rb disp). A field's value is cut to its
;;;; width, so a negative displacement is its two's complement.
;;;; (alpha-emit32 code pos word) stores a word little-endian, the only
;;;; byte order of the Alpha's instructions [AAH] *(unverified)*. A
;;;; literal pool and branch fix-ups are the caller's, as alpha-assemble
;;;; (asm.lisp) places them. Static-subset functions (docs/isa.md,
;;;; "Emitter").

(in-package :isa.alpha)

(define-isa-encoders nil :family alpha :prefix "ALPHA-ENC/" :name-fn alpha-encoder-name :type (signed-byte 64))

(define-isa-emit alpha-emit32 :width 32 :endian :little)
