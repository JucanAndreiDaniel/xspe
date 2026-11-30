;;;; asm.lisp - a compile-time MIPS assembler per model, built from the DEFMIPS records.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (mips-assemble :r3000a program origin) -> the words. A program is a list:
;;;; a symbol is a label, an integer a raw word, and a list (mnemonic
;;;; operand...) an instruction of the model, its operands in the order of
;;;; its :asm spec (mips1.lisp), registers by number, for example
;;;;   ((addiu 8 0 10) top (addu 9 9 8) (addiu 8 8 -1) (bne 8 0 top) (sll 0 0 0))
;;;; (the last a nop in bne's delay slot). :asm spec items: a field name
;;;; takes the operand as the field's value; (simm f) a signed immediate in
;;;; field f; (b-rel f) a branch target, a label or a byte offset from the
;;;; delay slot (as GNU as and LLVM write a numeric one), encoded in words; (j-abs f) a jump
;;;; target, a label or an address, in the 256 MiB region of the delay slot.
;;;; Each value must fit its field: the assembler refuses what the encoding
;;;; cannot hold.
;;;;
;;;; The words come from ISA-ENCODE (src/core/isa.lisp) over the model's
;;;; encodings, the decoder's. All of this is compile-time code (full CL).

(in-package :isa.mips)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defun mips-asm-insn (m mnemonic)
    (or (find-if (lambda (i) (and (insn-asm i) (string-equal (car (insn-asm i)) mnemonic)))
                 (isa-insn-list (mips-model-isa m)))
        (error "mips-assemble: no instruction ~A with semantics in ~(~A~)" mnemonic m)))

  (defun mips-signed (v bits what)
    (unless (and (integerp v) (<= (- (ash 1 (1- bits))) v (1- (ash 1 (1- bits)))))
      (error "mips-assemble: ~A ~S does not fit ~D signed bits" what v bits))
    (ldb (byte bits 0) v))

  (defun mips-asm-fields (insn operands pc labels)
    "the field plist of INSN with OPERANDS at address PC"
    (let ((spec (cdr (insn-asm insn))) (fields nil))
      (unless (= (length spec) (length operands))
        (error "mips-assemble: ~A takes ~D operands" (car (insn-asm insn)) (length spec)))
      (flet ((width (f) (third (find f (insn-fields insn) :key #'first)))
             (target (v)
               (if (symbolp v)
                   (or (cdr (assoc v labels)) (error "mips-assemble: no label ~S" v))
                   v)))
        (loop for s in spec for v in operands
              do (flet ((put (f x) (setq fields (list* (intern (symbol-name f) :keyword) x fields))))
                   (cond
                     ((symbolp s)
                      (let ((w (width s)))
                        (unless (and (integerp v) (<= 0 v (1- (ash 1 w))))
                          (error "mips-assemble: ~A ~S does not fit ~D bits" s v w))
                        (put s v)))
                     ((eq (car s) 'simm)
                      (put (second s) (mips-signed v (width (second s)) "immediate")))
                     ((eq (car s) 'b-rel)
                      (let ((d (if (symbolp v) (- (target v) (+ pc 4)) v)))
                        (unless (= (mod d 4) 0) (error "mips-assemble: branch offset ~S not a word" v))
                        (put (second s) (mips-signed (floor d 4) (width (second s)) "branch offset"))))
                     ((eq (car s) 'j-abs)
                      (let ((a (target v)))
                        (unless (and (= (mod a 4) 0) (= (logand a #xF0000000) (logand (+ pc 4) #xF0000000)))
                          (error "mips-assemble: jump target ~S out of the region" v))
                        (put (second s) (ldb (byte 26 2) a))))
                     (t (error "mips-assemble: bad :asm item ~S" s))))))
      fields))

  (defun mips-assemble (m program origin)
    "the 32-bit words of PROGRAM for model M (a keyword) placed at ORIGIN"
    (let ((labels nil) (pc origin) (words nil) (isa (mips-model-isa m)))
      (dolist (x program)
        (if (and x (symbolp x)) (push (cons x pc) labels) (incf pc 4)))
      (setq pc origin)
      (dolist (x program (nreverse words))
        (cond ((and x (symbolp x)))
              ((integerp x) (push x words) (incf pc 4))
              (t (let ((insn (mips-asm-insn m (symbol-name (car x)))))
                   (push (apply #'isa-encode isa (insn-name insn)
                                (mips-asm-fields insn (cdr x) pc labels))
                         words)
                   (incf pc 4)))))))

  (defun mips-load-program (m program origin)
    "assemble PROGRAM for model M at ORIGIN into guest memory (little-endian
     words); -> the address after it"
    (let ((at origin))
      (dolist (w (mips-assemble m program origin) at)
        (mips-store 32 at w)
        (setq at (+ at 4))))))
