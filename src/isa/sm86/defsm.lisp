;;;; defsm.lisp - SM86 encodings (generated, gen/enc.lisp) and DEFSM86, an instruction's semantics on its encoding.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; tools/sailscaf writes gen/enc.lisp from ScarletNX's Sail and its decode
;;;; file (src/nx/gpu/shader/sail/sm86.sail, sm86.decode), one line per form:
;;;;
;;;;   (defsm86enc iadd3-rr "... x:1 ... rb:8 ra:8 rd:8 pred-not:1 pred:3 001000010000"
;;;;     :sail "execute_IADD3" :form 0)
;;;;
;;;; The opcode's fixed bits are the decode file's (bits 15-0: the opcode at
;;;; 0-8 and an ALU instruction's form at 9-11, which places its operands);
;;;; a field is a bit range the Sail reads under that form. Its name is the
;;;; manual's (rd, ra, pred, pred-not, p, q, x), the operand's (rb, rc, imm,
;;;; cbuf-offset, cbuf-bank, ub, uc and the a-, b-, c-neg and -abs modifiers,
;;;; by the form: -rr, -ri, -rc, -ir, -cr, -ur, -ru name the kinds of b and
;;;; c), else the Sail's comment's word (tools/sailscaf/sm86.names), else its
;;;; place (bN one bit at N, fNwW W bits from N). DEFSM86ENC records it. The
;;;; semantics are written by hand from gen/stubs.lisp (DEFSM86 takes the
;;;; encoding from the table), as RV64's DEFRV does.

(in-package :isa.sm86)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *sm86-encodings* nil "((name encoding sail form) ...), the last defined first")

  (defun sm86-encoding (name)
    (or (second (assoc name *sm86-encodings*))
        (error "no SM86 encoding ~S in src/isa/sm86/gen" name)))

  (defun sm86-encodings () (reverse *sm86-encodings*)))

(defmacro defsm86enc (name encoding &key sail form)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *sm86-encodings* (cons (list ',name ,encoding ,sail ,form)
                                  (remove ',name *sm86-encodings* :key #'first)))
     ',name))

(defmacro defsm86 (name &rest options-and-body)
  `(definsn sm86 ,name ,(sm86-encoding name) ,@options-and-body))
