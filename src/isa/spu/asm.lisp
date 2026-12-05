;;;; asm.lisp - an SPU assembler over the definsn records (compile time).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (spu-assemble '(start (il 3 10) loop (ai 3 3 -1) (brnz 3 loop) (stop #x2000)))
;;;; -> a list of instruction words. A program is a list of
;;;;   symbol                a label: the address of what follows
;;;;   (mnemonic op...)      an instruction; operands in the order of its :asm,
;;;;                         then :field value for a field that list does not
;;;;                         name: (bi 3 :rb 16) is bie, (bi 3 :rb 32) bid
;;;;   (:word w...)          raw 32-bit words
;;;;   (:quad v)             one 128-bit value (four words)
;;;;   (:align n)            pad with lnop to a multiple of n bytes
;;;; Operands are integers (negative ones are truncated to the field), labels,
;;;; or constants (symbols with a value, e.g. +spu-rdinmbox+). The :asm list
;;;; of a definsn gives each operand's field and how it is encoded:
;;;;   field        the value itself
;;;;   (rel f)      a target address, encoded as (target - here) / 4
;;;;   (abs f)      an address, encoded as address / 4
;;;;   (q f)        a byte displacement, encoded as displacement / 16
;;;;   (rsub n f)   encoded as n - value (cflts and friends take the scale)
;;;;   (ch f)       a channel number

(in-package :isa.spu)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defun spu-asm-size (item)
    (cond ((symbolp item) 0)
          ((eq (car item) :word) (* 4 (length (cdr item))))
          ((eq (car item) :quad) 16)
          (t 4)))

  (defun spu-asm-value (x labels)
    (cond ((integerp x) x)
          ((and (symbolp x) (assoc x labels)) (cdr (assoc x labels)))
          ((and (symbolp x) (boundp x)) (symbol-value x))
          (t (error "SPU assembler: bad operand ~S" x))))

  (defun spu-asm-insn (item here labels)
    (let* ((insn (find-insn 'spu (car item)))
           (spec (cdr (insn-asm insn)))
           (key (position-if #'keywordp (cdr item)))
           (args (if key (subseq (cdr item) 0 key) (cdr item)))
           (plist (when key
                    (loop for (k v) on (nthcdr key (cdr item)) by #'cddr
                          append (list k (spu-asm-value v labels))))))
      (unless (= (length spec) (length args))
        (error "SPU assembler: ~S wants operands ~S" (car item) spec))
      (loop for s in spec
            for a in args
            for v = (spu-asm-value a labels)
            do (multiple-value-bind (field enc)
                   (if (consp s)
                       (ecase (car s)
                         (rel (values (car (last s)) (ash (- v here) -2)))
                         (abs (values (car (last s)) (ash v -2)))
                         (q (unless (= (logand v 15) 0)
                              (error "SPU assembler: ~S displacement ~S is not a multiple of 16"
                                     (car item) v))
                            (values (car (last s)) (ash v -4)))
                         (rsub (values (car (last s)) (- (second s) v)))
                         (ch (values (car (last s)) v)))
                       (values s v))
                 (setq plist (list* (intern (symbol-name field) :keyword) enc plist))))
      (apply #'isa-encode 'spu (car item) plist)))

  (defun spu-assemble (program &key (origin 0))
    "assemble PROGRAM (see above) placed at LS address ORIGIN; -> words"
    (let ((labels nil) (here origin) (words nil))
      ;; pass 1: label addresses
      (dolist (item program)
        (if (symbolp item)
            (push (cons item here) labels)
            (if (eq (car item) :align)
                (setq here (* (second item) (ceiling here (second item))))
                (incf here (spu-asm-size item)))))
      ;; pass 2: words
      (setq here origin)
      (dolist (item program)
        (cond ((symbolp item) nil)
              ((eq (car item) :align)
               (loop while (/= (mod here (second item)) 0)
                     do (push (isa-encode 'spu 'lnop) words) (incf here 4)))
              ((eq (car item) :word)
               (dolist (w (cdr item))
                 (push (ldb (byte 32 0) (spu-asm-value w labels)) words) (incf here 4)))
              ((eq (car item) :quad)
               (let ((v (spu-asm-value (second item) labels)))
                 (loop for k from 3 downto 0
                       do (push (ldb (byte 32 (* 32 k)) v) words) (incf here 4))))
              (t (push (spu-asm-insn item here labels) words) (incf here 4))))
      (nreverse words))))

(defun spu-load-words (cpu words addr)
  "store the instruction words WORDS in the local store from ADDR (test and
   loader helper, not a semantics body)"
  (dolist (w words)
    (ls-write 32 addr w)
    (setq addr (+ addr 4)))
  nil)

(defun spu-load-program (cpu program &optional (origin 0))
  "assemble PROGRAM at ORIGIN into the local store"
  (spu-load-words cpu (spu-assemble program :origin origin) origin))
