;;;; asm.lisp - a compile-time PPU assembler built from the definsn records.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A program is a list: a symbol is a label, an integer a raw word, and a
;;;; list (mnemonic operand...) an instruction, its operands in assembler
;;;; order as the :asm spec of the definsn lists them, for example
;;;;   (loop (lwz 3 8 1) (addi 3 3 -1) (cmpwi 3 0) (bne loop) (blr))
;;;;
;;;; :asm spec items: a field name takes the operand as the field value
;;;; (negative numbers in two's complement); (rel f) a branch target: a label,
;;;; or an integer byte displacement (absolute address when AA = 1); (spr f)
;;;; an SPR/TBR number, halves swapped; (ds f) a DS-form byte offset;
;;;; (sh6 f f5) a 6-bit shift split in two fields; (md6 f) an MD-form mb/me;
;;;; (const f v) no operand, field f = v.
;;;;
;;;; Mnemonic suffixes come from the flag fields not listed in the spec:
;;;; rc -> ".", oe -> "o" (before "."), lk -> "l", aa -> "a" (after "l"):
;;;; addo., bl, bla, bclrl. Extended mnemonics (li, mr, blr, beq, ...) are
;;;; aliases that expand into a base instruction, see the end of this file.
;;;;
;;;; All of this is compile-time code (full CL); tests call it at load time.

(in-package :isa.ppc)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defvar *ppu-asm-table* nil "mnemonic string -> (insn-name spec preset-plist)")
  (defvar *ppu-aliases* (make-hash-table :test 'equal) "mnemonic -> function of the operands")

  (defun ppu-spec-fields (spec)
    "the field names an :asm operand spec mentions"
    (let ((r nil))
      (dolist (s spec r)
        (if (symbolp s)
            (push s r)
            (dolist (f (if (eq (car s) 'const) (list (cadr s)) (cdr s))) (push f r))))))

  (defun ppu-asm-register (table mnemonic entry)
    (unless (gethash mnemonic table) (setf (gethash mnemonic table) entry)))

  (defun ppu-build-asm-table ()
    (let ((table (make-hash-table :test 'equal)) (variants nil))
      (dolist (i (isa-insn-list 'ppu))
        (let ((asm (insn-asm i)))
          (when asm
            (let* ((base (car asm)) (spec (cdr asm))
                   (named (ppu-spec-fields spec))
                   (fields (mapcar #'first (insn-fields i)))
                   (flag (lambda (f) (and (member f fields) (not (member f named))))))
              (ppu-asm-register table base (list (insn-name i) spec nil))
              (if (or (funcall flag 'lk) (funcall flag 'aa))
                  (dolist (lk '(0 1))
                    (dolist (aa '(0 1))
                      (push (list (concatenate 'string base (if (= lk 1) "l" "") (if (= aa 1) "a" ""))
                                  (list (insn-name i) spec (list :lk lk :aa aa)))
                            variants)))
                  (dolist (oe (if (funcall flag 'oe) '(0 1) '(0)))
                    (dolist (rc (if (funcall flag 'rc) '(0 1) '(0)))
                      (push (list (concatenate 'string base (if (= oe 1) "o" "") (if (= rc 1) "." ""))
                                  (list (insn-name i) spec (list :oe oe :rc rc)))
                            variants))))))))
      ;; exact names first, so a suffix variant never hides a real mnemonic
      (dolist (v (nreverse variants)) (ppu-asm-register table (first v) (second v)))
      table))

  (defun ppu-asm-entry (mnemonic)
    (unless *ppu-asm-table* (setq *ppu-asm-table* (ppu-build-asm-table)))
    (gethash mnemonic *ppu-asm-table*))

  (defun ppu-label-value (x labels)
    (if (symbolp x)
        (let ((a (assoc x labels)))
          (unless a (error "ppu-assemble: unknown label ~S" x))
          (cdr a))
        x))

  (defun ppu-operand-fields (spec x pc preset labels)
    "the plist of field values operand X gives for spec item SPEC"
    (if (symbolp spec)
        (list (intern (symbol-name spec) :keyword) (ppu-label-value x labels))
        (let ((k1 (intern (symbol-name (cadr spec)) :keyword)))
          (ecase (car spec)
            (rel (let ((v (if (symbolp x)
                              (- (ppu-label-value x labels) (if (eql (getf preset :aa) 1) 0 pc))
                              x)))
                   (unless (= (logand v 3) 0) (error "ppu-assemble: misaligned branch target ~S" x))
                   (list k1 (ash v -2))))
            (spr (list k1 (logior (ash (logand x 31) 5) (ash x -5))))
            (ds (unless (= (logand x 3) 0) (error "ppu-assemble: DS offset ~S not a multiple of 4" x))
                (list k1 (ash x -2)))
            (sh6 (list k1 (logand x 31) (intern (symbol-name (caddr spec)) :keyword) (ash x -5)))
            (md6 (list k1 (logior (ash (logand x 31) 1) (ash x -5))))))))

  (defun ppu-assemble-insn (form pc labels)
    "one instruction word"
    (let* ((mn (string-downcase (symbol-name (car form))))
           (alias (gethash mn *ppu-aliases*)))
      (if alias
          (let ((x (apply alias (cdr form))))
            (if (integerp x) x (ppu-assemble-insn x pc labels)))
          (let ((e (ppu-asm-entry mn)))
            (unless e (error "ppu-assemble: unknown mnemonic ~S" (car form)))
            (destructuring-bind (name spec preset) e
              (let ((plist (copy-list preset)) (ops (cdr form)))
                (dolist (s spec)
                  (if (and (consp s) (eq (car s) 'const))
                      (setq plist (append (list (intern (symbol-name (cadr s)) :keyword) (caddr s)) plist))
                      (progn
                        (when (null ops) (error "ppu-assemble: too few operands in ~S" form))
                        (setq plist (append (ppu-operand-fields s (pop ops) pc preset labels) plist)))))
                (when ops (error "ppu-assemble: too many operands in ~S" form))
                (apply #'isa-encode 'ppu name plist)))))))

  (defun ppu-assemble (program &optional (org 0))
    "the list of instruction words of PROGRAM placed at address ORG"
    (let ((labels nil) (pc org) (words nil))
      (dolist (x program)
        (if (and x (symbolp x))
            (push (cons x pc) labels)
            (setq pc (+ pc 4))))
      (setq pc org)
      (dolist (x program)
        (unless (and x (symbolp x))
          (push (if (integerp x) (ldb (byte 32 0) x) (ppu-assemble-insn x pc labels)) words)
          (setq pc (+ pc 4))))
      (nreverse words)))

  (defun ppu-load-program (program org)
    "assemble PROGRAM at ORG into guest memory; returns the end address"
    (let ((a org))
      (dolist (w (ppu-assemble program org) a)
        (with-isa (ppu) (set-mem 32 a w))
        (setq a (+ a 4))))))

;;; extended mnemonics

(defmacro def-ppu-alias (name lambda-list &body body)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ,(string-downcase (symbol-name name)) *ppu-aliases*)
           (lambda ,lambda-list ,@body))))

(def-ppu-alias nop () '(ori 0 0 0))
(def-ppu-alias li (rt v) `(addi ,rt 0 ,v))
(def-ppu-alias lis (rt v) `(addis ,rt 0 ,v))
(def-ppu-alias subi (rt ra v) `(addi ,rt ,ra ,(- v)))
(def-ppu-alias sub (rt ra rb) `(subf ,rt ,rb ,ra))
(def-ppu-alias mr (ra rs) `(or ,ra ,rs ,rs))
(def-ppu-alias not (ra rs) `(nor ,ra ,rs ,rs))
(def-ppu-alias slwi (ra rs n) `(rlwinm ,ra ,rs ,n 0 ,(- 31 n)))
(def-ppu-alias srwi (ra rs n) `(rlwinm ,ra ,rs ,(mod (- 32 n) 32) ,n 31))
(def-ppu-alias clrlwi (ra rs n) `(rlwinm ,ra ,rs 0 ,n 31))
(def-ppu-alias rotlwi (ra rs n) `(rlwinm ,ra ,rs ,n 0 31))
(def-ppu-alias sldi (ra rs n) `(rldicr ,ra ,rs ,n ,(- 63 n)))
(def-ppu-alias srdi (ra rs n) `(rldicl ,ra ,rs ,(mod (- 64 n) 64) ,n))
(def-ppu-alias clrldi (ra rs n) `(rldicl ,ra ,rs 0 ,n))
(def-ppu-alias rotldi (ra rs n) `(rldicl ,ra ,rs ,n 0))
(def-ppu-alias mtlr (rs) `(mtspr 8 ,rs))
(def-ppu-alias mflr (rt) `(mfspr ,rt 8))
(def-ppu-alias mtctr (rs) `(mtspr 9 ,rs))
(def-ppu-alias mfctr (rt) `(mfspr ,rt 9))
(def-ppu-alias mtxer (rs) `(mtspr 1 ,rs))
(def-ppu-alias mfxer (rt) `(mfspr ,rt 1))
(def-ppu-alias mfcr (rt) (isa-encode 'ppu 'mfocrf :rt rt))
(def-ppu-alias mtcrf (fxm rs) (isa-encode 'ppu 'mtocrf :rs rs :fxm fxm))
(def-ppu-alias blr () '(bclr 20 0 0))
(def-ppu-alias blrl () '(bclrl 20 0 0))
(def-ppu-alias bctr () '(bcctr 20 0 0))
(def-ppu-alias bctrl () '(bcctrl 20 0 0))
(def-ppu-alias bdnz (target) `(bc 16 0 ,target))
(def-ppu-alias bdz (target) `(bc 18 0 ,target))

;; compares: (cmpwi ra v) uses CR0, (cmpwi crf ra v) CR field crf
(macrolet ((cmps (&rest specs)
             `(progn
                ,@(mapcar (lambda (s)
                            (destructuring-bind (name base l) s
                              `(def-ppu-alias ,name (&rest ops)
                                 (if (= (length ops) 2)
                                     (list ',base 0 ,l (first ops) (second ops))
                                     (list ',base (first ops) ,l (second ops) (third ops))))))
                          specs))))
  (cmps (cmpwi cmpi 0) (cmpw cmp 0) (cmplwi cmpli 0) (cmplw cmpl 0)
        (cmpdi cmpi 1) (cmpd cmp 1) (cmpldi cmpli 1) (cmpld cmpl 1)))

;; conditional branches on one CR bit: (beq target) uses CR0, (beq crf
;; target) field crf; the lr forms take an optional field
(macrolet ((conds (&rest specs)
             `(progn
                ,@(mapcan
                   (lambda (s)
                     (destructuring-bind (name bo bit) s
                       (let ((lr (intern (concatenate 'string (symbol-name name) "LR"))))
                         (list `(def-ppu-alias ,name (&rest ops)
                                  (if (= (length ops) 1)
                                      (list 'bc ,bo ,bit (first ops))
                                      (list 'bc ,bo (+ (* 4 (first ops)) ,bit) (second ops))))
                               `(def-ppu-alias ,lr (&optional (crf 0))
                                  (list 'bclr ,bo (+ (* 4 crf) ,bit) 0))))))
                   specs))))
  (conds (blt 12 0) (bgt 12 1) (beq 12 2) (bso 12 3)
         (bge 4 0) (ble 4 1) (bne 4 2) (bns 4 3)))

;; mftb rt [tbr]: the TBR defaults to 268 (TB)
(def-ppu-alias mftb (rt &optional (tbr 268))
  (isa-encode 'ppu 'mftb :rt rt :tbr (logior (ash (logand tbr 31) 5) (ash tbr -5))))
