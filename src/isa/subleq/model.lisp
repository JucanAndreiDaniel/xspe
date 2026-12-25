;;;; model.lisp - SUBLEQ models: word width, I/O convention, branch rule and memory size, chosen at build time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; SUBLEQ has one instruction, A B C: Mem[B] = Mem[B] - Mem[A]; if the
;;;; result is less than or equal to zero, go to C, else to the next
;;;; instruction ([ESO-SUBLEQ], [MK2011] section 2). The instruction has no
;;;; opcode: it is its three addresses, three words in memory. What the
;;;; definition leaves open, each program and each emulator fixes for itself.
;;;; xspe makes each of these choices a property of a model (core's
;;;; defmodel, docs/norm.md topic 9):
;;;;
;;;;   :word       the width of a memory cell, in bits: 8, 16, 32 or 64. A
;;;;               cell is a two's complement integer of that width, and the
;;;;               subtraction wraps modulo 2^word. Cells of unbounded size
;;;;               ([ESO-SUBLEQ], "Computational class") are not a model: a
;;;;               cell is a fixed-width integer in xspe's static subset.
;;;;               An address is a word index: address N is cell N. The cells
;;;;               are kept at +SQ-BASE+ in the flat memory, little-endian,
;;;;               word/8 bytes each (state.lisp).
;;;;   :mem-words  the number of cells, from address 0. An operand A or B
;;;;               outside it (and not the I/O address) is an address error;
;;;;               so is a fetch at a pc whose three words do not fit.
;;;;   :io         the I/O convention:
;;;;               :mk   [MK2011] section 2: "If the second operand is (-1)
;;;;                     the value of the first operand is the output. If the
;;;;                     first operand is (-1), the second operand gets the
;;;;                     value from the input stream." Both on bytes. An I/O
;;;;                     instruction does not branch ([SQRUN] continues at the
;;;;                     next instruction after both). Output is the low 8 bits
;;;;                     of the cell ([MK2011]: a value above 255 is
;;;;                     undefined). At the end of the input the cell gets -1
;;;;                     (*our choice*: [MK2011] does not say; [SQRUN]
;;;;                     subtracts 1). A B both -1 reads a byte and writes it
;;;;                     out ([SQRUN]).
;;;;               :eso  [ESO-SUBLEQ] "Printing Hi" and its interpreter
;;;;                     [ESO-SUBLEQPY]: B = -1 outputs the character Mem[A],
;;;;                     and the result counts as 0, so the instruction
;;;;                     branches to C. No input: A = -1 is an address error.
;;;;   :branch     :leq, SUBLEQ: branch when the result <= 0; :lt, SUBNEG
;;;;               (also SBN): branch when the result < 0 ([OISC-WP],
;;;;               "Subtract and branch if negative").
;;;;
;;;; and, for all the models, from [MK2011] section 2 and [MZSQ]:
;;;;
;;;;   - a jump to a negative address halts the program: the next fetch at
;;;;     a pc that is negative as a word stops the run (+exc-halt+), with
;;;;     the pc kept. That is the program's normal end.
;;;;   - "Jump address is taken before instruction execution" [MZSQ]: C is
;;;;     read before Mem[B] is written, so an instruction that writes its own
;;;;     C branches to the old C.
;;;;
;;;; The relatives of SUBLEQ that are only notation stay in the assembler:
;;;; "A B" is "A B ?" (C the next instruction) and "A" is "A A ?" ([MK2011],
;;;; "reduced instruction"). SUBNEG is a model (sn32) because its one
;;;; difference is the branch rule. RSSB, SUBLEQ2 (an accumulator) and
;;;; SUBNEG4 have another state or another instruction shape: not described.
;;;;
;;;; Each model is its own ISA on the one state SUBLEQ (as the PDP-11's and
;;;; the MIPS models are): DEFSUBLEQ (sem.lisp) defines the instruction once
;;;; per model of the build (XSPE_SUBLEQ_MODELS), and exec.lisp gives each
;;;; model its executor, decoder, step and run. Nothing tests a model at run
;;;; time (docs/design.md, "Zero cost").

(in-package :isa.subleq)

;; the build's models of the family (src/core/model.lisp, cmake/models.cmake); each names its own ISA
(define-isa-model-accessors subleq :model-value t)

;; (define-subleq-model name :word w :mem-words n :io :mk|:eso :branch :leq|:lt :doc "..."): the model and
;; its ISA. The ISA's instruction word is A and B, two cells (sem.lisp), so its width is two words
(defmacro define-subleq-model (name &rest props &key word mem-words io branch doc)
  (declare (ignore doc))
  (unless (member word '(8 16 32 64)) (error "subleq model ~S: :word ~S is not 8, 16, 32 or 64" name word))
  (unless (member io '(:mk :eso)) (error "subleq model ~S: :io ~S is not :mk or :eso" name io))
  (unless (member branch '(:leq :lt)) (error "subleq model ~S: :branch ~S is not :leq or :lt" name branch))
  (unless (and (integerp mem-words) (> mem-words 3) (<= mem-words (ash 1 (- word 1)))
               (<= (* mem-words (floor word 8)) #x80000000))
    (error "subleq model ~S: :mem-words ~S must be above 3, at most 2^~D (the negative addresses halt) and fit in ~
            2 GiB of the flat memory" name mem-words (- word 1)))
  `(progn
     (defmodel ,name :family subleq ,@props)
     (defisa ,name :width ,(* 2 word) :endian :little :state subleq
       :doc ,(format nil "SUBLEQ, the model ~(~A~)" name))))
