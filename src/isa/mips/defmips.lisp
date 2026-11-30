;;;; defmips.lisp - MIPS encodings (generated, gen/opcodes.lisp) and DEFMIPS, an instruction's semantics instantiated per model.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The encodings come from the specification's machine-readable form:
;;;; tools/mipsgen writes gen/opcodes.lisp from GNU binutils' opcode table
;;;; (opcodes/mips-opc.c [BINUTILS]), one line per instruction and target
;;;; model,
;;;;
;;;;   (defmipsenc addu "000000 rs:5 rt:5 rd:5 00000100001" :in (:r3000a :r5900)
;;;;     :args "d,v,t" :pinfo (:wr-1 :rd-2 :rd-3))
;;;;
;;;; in definsn's notation (src/core/isa.lisp: MSB first, name:width a
;;;; field), with the models whose CPU has it (:in), binutils' operand string
;;;; (:args) and its flags as the table writes them (:pinfo: :ubd/:cbd an
;;;; unconditional/conditional branch with a delay slot, :cbl a branch-likely,
;;;; :lm/:sm a load/store ...). The same name may have different encodings
;;;; in different models (c.lt.s). DEFMIPSENC only records it.
;;;; Encodings that no machine-readable source has (the PS1's GTE commands,
;;;; [PSXSPX]) are written by hand with DEFMIPSENC in the file of their
;;;; semantics, quoting their source.
;;;;
;;;; The semantics name the instruction and take each model's encoding from
;;;; the table:
;;;;
;;;;   (defmips addu (:asm "addu" rd rs rt) (:doc "Add Unsigned Word")
;;;;     (set-gpr32 rd (+ (gpr rs) (gpr rt))))
;;;;
;;;; is (definsn r3000a addu "..." ...) and (definsn r5900 addu "..." ...),
;;;; for every loaded model whose table entry has it, each body resolved for
;;;; its model (model.lisp: SET-GPR32 writes a 32-bit result zero-extended on
;;;; the R3000A, sign-extended on the R5900). Options besides :asm and :doc:
;;;;   (:only :r5900 ...)   instantiate only for these models
;;;; A model whose table has no such instruction gets none, silently: the
;;;; R3000A has no lq, and a DEFMIPS of lq is the R5900's only.

(in-package :isa.mips)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *mips-encodings* nil "((name encoding models args pinfo) ...), the last defined first")

  (defun mips-encoding-entry (name m)
    "the table entry of instruction NAME in model M, or nil"
    (find-if (lambda (e) (and (eq (first e) name) (member m (third e)))) *mips-encodings*))

  (defun mips-encoding (name m)
    "the encoding string of NAME in model M, or nil"
    (second (mips-encoding-entry name m)))

  (defun mips-encodings (&optional m)
    "every encoding read (of model M): ((name encoding models args pinfo) ...) in order"
    (remove-if-not (lambda (e) (or (null m) (member m (third e)))) (reverse *mips-encodings*))))

(defmacro defmipsenc (name encoding &key in args pinfo)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *mips-encodings*
           (cons (list ',name ,encoding ',in ,args ',pinfo)
                 (remove-if (lambda (e) (and (eq (first e) ',name) (equal (third e) ',in)))
                            *mips-encodings*)))
     ',name))

(defmacro defmips (name &rest options-and-body)
  (let ((opts nil) (only nil) (body options-and-body))
    (loop while (and (consp (car body)) (keywordp (caar body)))
          do (let ((o (pop body)))
               (if (eq (car o) :only) (setq only (cdr o)) (push o opts))))
    (setq opts (nreverse opts))
    `(progn
       ,@(loop for m in (mips-models)
               for enc = (mips-encoding name m)
               when (and enc (or (null only) (member m only)))
                 collect `(definsn ,(mips-model-isa m) ,name ,enc ,@opts ,@(mips-resolve body m)))
       ',name)))
