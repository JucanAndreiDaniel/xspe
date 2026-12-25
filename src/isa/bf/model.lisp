;;;; model.lisp - brainfuck models: the cell width, the tape length and the result of an input at the end of the file.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; brainfuck ([BF2], [ESO-BF]) is a tape of cells, a data pointer and
;;;; eight commands. What the language leaves to each implementation
;;;; ([ESO-BF], "Implementation issues") is a property of a model (core's
;;;; DEFMODEL, docs/norm.md topic 9), a constant of the build:
;;;;
;;;;   :cell   the width of a cell in bits: 8, 16 or 32. A cell wraps modulo
;;;;           2^cell on + and - ([ESO-BF] "Conventions": "Memory should wrap
;;;;           on overflow and underflow"). Signed or unsigned cannot be seen
;;;;           with wrapping cells ([ESO-BF]: "it's not possible for a
;;;;           brainfuck program to determine if its integers are officially
;;;;           signed or unsigned unless they are also non-wrapping").
;;;;   :cells  the tape's length. The pointer starts at cell 0; a move left of
;;;;           0 or right of the last cell is an address error (+exc-address+,
;;;;           *our choice*: [ESO-BF] "Negative memory addresses should NOT be
;;;;           assumed to exist").
;;;;   :eof    what , gives at the end of the input: :keep (the cell is not
;;;;           changed), :zero (0) or :minus-one (-1, all ones at the cell's
;;;;           width) ([ESO-BF] "EOF": "Many implementations return 0, some
;;;;           return -1, and ... the memory cell should be left as-is").
;;;;   :load-end  the bytes at which the loader ends the program: :all (it
;;;;           takes every byte), or :nul-or-high (a 0 byte or a byte of
;;;;           128 and up ends it, and the rest is not read: [BF2]'s bfi.c
;;;;           reads with "while( (b=getc(z))>0 )" into a char b, and its
;;;;           char is signed, so a byte of 128 and up is negative)
;;;;
;;;; Each model is its own ISA on the one state BF, as SUBLEQ's models are.

(in-package :isa.bf)

(define-isa-model-accessors bf :model-value t)

;; (define-bf-model name :cell w :cells n :eof :keep|:zero|:minus-one :doc "..."): the model and its ISA,
;; whose word is the byte at the pc (sem.lisp)
(defmacro define-bf-model (name &rest props &key cell cells eof load-end doc)
  (declare (ignore doc))
  (unless (member cell '(8 16 32)) (error "bf model ~S: :cell ~S is not 8, 16 or 32" name cell))
  (unless (and (integerp cells) (<= 1 cells (floor #x10000000 (floor cell 8))))
    (error "bf model ~S: :cells ~S does not fit the tape's 256 MiB" name cells))
  (unless (member eof '(:keep :zero :minus-one)) (error "bf model ~S: :eof ~S" name eof))
  (unless (member load-end '(:all :nul-or-high)) (error "bf model ~S: :load-end ~S" name load-end))
  `(progn
     (defmodel ,name :family bf ,@props)
     (defisa ,name :width 8 :endian :little :state bf
       :doc ,(format nil "brainfuck, the model ~(~A~)" name))))
