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
;;;; (dq f) a DQ-form 16-byte-aligned byte offset;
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

  (defvar *ppu-asm-tables* (make-hash-table :test 'eq) "isa -> (mnemonic string -> (insn-name spec preset-plist))")
  (defvar *ppu-aliases* (make-hash-table :test 'equal) "mnemonic -> function of the operands")
  (defvar *ppu-alias-lists* (make-hash-table :test 'equal) "mnemonic -> its operands' lambda list")

  (defun ppu-spec-fields (spec)
    "the field names an :asm operand spec mentions"
    (let ((r nil))
      (dolist (s spec r)
        (if (symbolp s)
            (push s r)
            (dolist (f (if (eq (car s) 'const) (list (cadr s)) (cdr s))) (push f r))))))

  (defun ppu-asm-register (table mnemonic entry)
    (unless (gethash mnemonic table) (setf (gethash mnemonic table) entry)))

  (defun ppu-build-asm-table (&optional (isa 'ppu))
    (let ((table (make-hash-table :test 'equal)) (variants nil))
      (dolist (i (isa-insn-list isa))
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

  (defun ppu-asm-entry (mnemonic &optional (isa 'ppu))
    (let ((table (or (gethash isa *ppu-asm-tables*)
                     (setf (gethash isa *ppu-asm-tables*) (ppu-build-asm-table isa)))))
      (gethash mnemonic table)))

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
            (dq (unless (= (logand x 15) 0) (error "ppu-assemble: DQ offset ~S not a multiple of 16" x))
                (list k1 (ash x -4)))
            (sh6 (list k1 (logand x 31) (intern (symbol-name (caddr spec)) :keyword) (ash x -5)))
            (md6 (list k1 (logior (ash (logand x 31) 1) (ash x -5))))))))

  (defun ppu-assemble-insn (form pc labels &optional (isa 'ppu))
    "one instruction word"
    (let* ((mn (string-downcase (symbol-name (car form))))
           (alias (gethash mn *ppu-aliases*)))
      (if alias
          (let ((x (apply alias (cdr form))))
            (if (integerp x) x (ppu-assemble-insn x pc labels isa)))
          (let ((e (ppu-asm-entry mn isa)))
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
                (apply #'isa-encode isa name plist)))))))

  (defun ppu-assemble (program &optional (org 0) (isa 'ppu))
    "the list of instruction words of PROGRAM placed at address ORG"
    (let ((labels nil) (pc org) (words nil))
      (dolist (x program)
        (if (and x (symbolp x))
            (push (cons x pc) labels)
            (setq pc (+ pc 4))))
      (setq pc org)
      (dolist (x program)
        (unless (and x (symbolp x))
          (push (if (integerp x) (ldb (byte 32 0) x) (ppu-assemble-insn x pc labels isa)) words)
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
     (setf (gethash ,(string-downcase (symbol-name name)) *ppu-alias-lists*) ',lambda-list)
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

;;; ---- the kit's --explore: this assembler as the explorer's entries ------------------------------
;;; src/rec/explore.lisp makes tables of them (the PPU's glue, src/rec/ppc.lisp, gives them as :asm):
;;; (mnemonic base-word operand...), each operand (REL-P ALIGN FN), FN the word bits a value of it sets
;;; (PPU-OPERAND-FIELDS through ISA-ENCODE), ALIGN the low bits that must be 0 (a branch's displacement,
;;; a DS offset), REL-P for a branch target a label gives relative to the instruction (AA = 0).
;;; An extended mnemonic is taken where its expansion only places its operands: it is expanded with
;;; two sets of probe values, and an argument is an operand where it is a probe, a constant where both
;;; expansions have it; one computed from an operand (subi's negation, slwi's 31 - n) leaves the
;;; alias at that count of operands out. An expansion that is the word itself (mfcr) is probed one
;;; operand at a time, the others 0; REC-XASM-OPERAND checks that each one only places its bits.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun ppu-explore-operand (name spec preset base plist)
    "the explorer's operand for SPEC of instruction NAME, its other fields PLIST and word BASE: (REL-P ALIGN FN)"
    (list (and (consp spec) (eq (car spec) 'rel) (not (eql (getf preset :aa) 1)))
          (if (consp spec)
              (case (car spec) ((rel ds) 2) (dq 4) (t 0))
              0)
          (lambda (x)
            (logxor base (apply #'isa-encode 'ppu name (append (ppu-operand-fields spec x 0 preset nil) plist))))))

  (defun ppu-explore-const-p (s) (and (consp s) (eq (car s) 'const)))

  (defun ppu-explore-base-plist (spec preset)
    (let ((plist (copy-list preset)))
      (dolist (s spec plist)
        (when (ppu-explore-const-p s)
          (setq plist (append (list (intern (symbol-name (cadr s)) :keyword) (caddr s)) plist))))))

  (defun ppu-explore-alias (mn fn count)
    "alias MN (FN) with COUNT operands as an entry, or nil"
    (let* ((p1 (loop for k below count collect (+ 100001 k)))
           (p2 (loop for k below count collect (+ 200001 k)))
           (r1 (apply fn p1)) (r2 (apply fn p2)))
      ;; an expansion that encodes the word itself (mfcr, mtcrf, mftb): each operand alone, the others 0
      (when (integerp r1)
        (let* ((zeros (make-list count :initial-element 0))
               (base (apply fn zeros)))
          (return-from ppu-explore-alias
            (list* mn base
                   (loop for k below count
                         collect (let ((k k))
                                   (list nil 0 (lambda (x)
                                                 (let ((args (copy-list zeros)))
                                                   (setf (nth k args) x)
                                                   (logxor base (apply fn args)))))))))))
      (when (and (consp r1) (consp r2) (symbolp (car r1)) (eq (car r1) (car r2))
                 (= (length r1) (length r2)))
        (let* ((tmn (string-downcase (symbol-name (car r1))))
               (e (and (not (gethash tmn *ppu-aliases*)) (ppu-asm-entry tmn))))
          (when e
            (destructuring-bind (name spec preset) e
              (let ((ops (remove-if #'ppu-explore-const-p spec))
                    (plist (ppu-explore-base-plist spec preset))
                    (per (make-array count :initial-element nil)))
                (when (= (length ops) (length (cdr r1)))
                  (loop for s in ops for a1 in (cdr r1) for a2 in (cdr r2)
                        do (let ((k (position a1 p1)))
                             (cond ((and k (eql a2 (nth k p2))) (setf (aref per k) (cons s (aref per k))))
                                   ((and (integerp a1) (eql a1 a2))
                                    (setq plist (append (ppu-operand-fields s a1 0 preset nil) plist)))
                                   (t (return-from ppu-explore-alias nil)))))
                  (when (every #'identity per)
                    (let ((base (apply #'isa-encode 'ppu name plist)))
                      (list* mn base
                             (loop for specs across per
                                   collect (let ((parts (mapcar (lambda (s) (ppu-explore-operand name s preset base plist))
                                                                specs)))
                                             (list (some #'first parts) (reduce #'max (mapcar #'second parts))
                                                   (lambda (x) (reduce #'logior (mapcar (lambda (p) (funcall (third p) x))
                                                                                        parts)))))))))))))))))

  (defun ppu-explore-asm-entries ()
    "the explorer's entries: every mnemonic of the table (with its suffix variants), then the aliases"
    (ppu-asm-entry "add")
    (let ((out nil))
      (maphash (lambda (mn e)
                 (destructuring-bind (name spec preset) e
                   (let* ((plist (ppu-explore-base-plist spec preset))
                          (base (apply #'isa-encode 'ppu name plist)))
                     (push (list* mn base (loop for s in spec unless (ppu-explore-const-p s)
                                                collect (ppu-explore-operand name s preset base plist)))
                           out))))
               (gethash 'ppu *ppu-asm-tables*))
      (maphash (lambda (mn args)
                 (let* ((req (or (position-if (lambda (x) (member x '(&optional &rest))) args) (length args)))
                        (most (cond ((member '&rest args) (+ req 3))
                                    ((member '&optional args) (- (length args) 1))
                                    (t req))))
                   ;; a &rest alias takes one operand at least (its expansion reads the first)
                   (loop for count from (if (member '&rest args) (max req 1) req) to most
                         do (let ((e (ppu-explore-alias mn (gethash mn *ppu-aliases*) count)))
                              (when e (push e out))))))
               *ppu-alias-lists*)
      out)))

