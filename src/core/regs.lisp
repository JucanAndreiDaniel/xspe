;;;; regs.lisp - register files: one declaration, the accessors every semantics body uses.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/norm.md, topic 1. An ISA declares its register files once,
;;;;
;;;;   (defregs rv64 (gpr :count 32 :width 64 :zero 0 :role :gpr :slot rv64-x))
;;;;
;;;; under its state type, and its bodies read and write them with
;;;;
;;;;   (reg gpr n) (reg lr)                 a register's value
;;;;   (reg0 gpr ra)                        PowerPC's (RA|0): 0 for register 0
;;;;   (set-reg gpr n v) (set-reg lr v)     a write (V already of the file's width)
;;;;   (set-reg-ext gpr n 32 v :sign)       a 32-bit result into the file's width:
;;;;                                        :zero, :sign or :keep (the high bits)
;;;;
;;;; which expand, for the ISA in scope (isa.lisp, WITH-ISA), into the
;;;; state's accessors: (reg gpr n) is (aref (rv64-x cpu) n), and set-reg of
;;;; a file with a hard-wired zero register (:zero) drops a write to it. The
;;;; table (FIND-REGS) is what isel, the verifier and a recompiler's register
;;;; map read. A file's width may be a model form ((model-value :xlen)),
;;;; resolved for the model in scope.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defstruct (regfile (:conc-name rf-))
    name           ; the file's name (a symbol; compared by name)
    count          ; the number of registers, or nil for one register
    width          ; bits: an integer or a model form
    storage        ; the slot's element width when wider than WIDTH, or nil
    zero           ; the hard-wired zero register (writes dropped), or nil
    zero-reads     ; the register that reads as 0 whatever its slot holds, or nil
    slot           ; the state accessor of the file (a function of the state)
    role           ; :gpr, :flags or nil
    scratch        ; t: holds nothing between instructions (written and read
                   ; within one), so a write of it is no instruction's result
    fields         ; ((name lsb width count stride) ...), topic 2
    doc)

  (defvar *regs* (make-hash-table :test 'eq) "state type -> its register files, in order")

  (defun same-name-p (a b)
    (and (symbolp a) (symbolp b) (string= (symbol-name a) (symbol-name b))))

  (defun find-regs (key &optional (errorp t))
    "the register files of KEY (a state type, or an ISA: its state's)"
    (or (gethash (isa-key key) *regs*)
        (and errorp (error "no register files are declared for ~S (DEFREGS)" key))))

  (defun regs-file (key name &optional (errorp t))
    "the file NAME (any package) of KEY's registers"
    (or (find name (find-regs key errorp) :key #'rf-name :test #'same-name-p)
        (and errorp (error "~S has no register file ~S" key name))))

  (defun regs-files (key)
    "the names of KEY's register files, in order"
    (mapcar #'rf-name (find-regs key)))

  (defun parse-reg-field (spec)
    "(name lsb &optional (width 1) &key count stride) -> (name lsb width count stride)"
    (destructuring-bind (name lsb &optional (width 1) &key count stride) spec
      (list name lsb width count (or stride width))))

  (defun make-regs-file (state spec)
    (destructuring-bind (name &key count width storage zero zero-reads slot role scratch fields doc) spec
      (unless width (error "register file ~S of ~S has no :width" name state))
      (make-regfile :name name :count count :width width :storage storage :zero zero
                    :zero-reads zero-reads :role role :scratch scratch :doc doc
                    :slot (or slot (intern (concatenate 'string (symbol-name state) "-" (symbol-name name))
                                           (symbol-package state)))
                    :fields (mapcar #'parse-reg-field fields))))

  (defun env-file (env file form)
    "the register file FILE of the ISA in scope"
    (regs-file (isa-in-scope env form) file))

  (defun rf-static-width (f env)
    (static-value (rf-width f) env)))

(defmacro defregs (state &rest files)
  "declare the register files of the state type STATE (docs/norm.md, topic 1):
   each (name &key count width storage zero zero-reads slot role scratch fields doc)"
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ',state *regs*)
           (mapcar (lambda (spec) (make-regs-file ',state spec)) ',files))
     ',state))

;; (reg file n) / (reg file): a register's value
(defmacro reg (file &optional (n nil n-p) &environment env)
  (let ((f (env-file env file `(reg ,file))))
    (cond ((not (rf-count f))
           (when n-p (error "~S is one register: (reg ~S) takes no number" file file))
           `(,(rf-slot f) cpu))
          ((not n-p) (error "(reg ~S) needs a register number" file))
          ((rf-zero-reads f)
           (if (atom n)
               `(if (= ,n ,(rf-zero-reads f)) 0 (aref (,(rf-slot f) cpu) ,n))
               (let ((g (gensym "N")))
                 `(let ((,g ,n)) (if (= ,g ,(rf-zero-reads f)) 0 (aref (,(rf-slot f) cpu) ,g))))))
          (t `(aref (,(rf-slot f) cpu) ,n)))))

;; (reg0 file n): (RA|0), 0 when n is 0, else register n
(defmacro reg0 (file n)
  (let ((g (gensym "N")))
    `(let ((,g ,n)) (if (= ,g 0) 0 (reg ,file ,g)))))

;; (set-reg file n v) / (set-reg file v): write a value of the file's width;
;; a write to a :zero register is dropped
(defmacro set-reg (file n-or-v &optional (v nil v-p) &environment env)
  (let ((f (env-file env file `(set-reg ,file))))
    (cond ((not (rf-count f))
           (when v-p (error "~S is one register: (set-reg ~S v)" file file))
           `(progn (setf (,(rf-slot f) cpu) ,n-or-v) nil))
          ((not v-p) (error "(set-reg ~S n v) needs a register number and a value" file))
          ((rf-zero f)
           (if (atom n-or-v)
               `(unless (= ,n-or-v ,(rf-zero f)) (setf (aref (,(rf-slot f) cpu) ,n-or-v) ,v))
               (let ((g (gensym "N")))
                 `(let ((,g ,n-or-v))
                    (unless (= ,g ,(rf-zero f)) (setf (aref (,(rf-slot f) cpu) ,g) ,v))))))
          (t `(progn (setf (aref (,(rf-slot f) cpu) ,n-or-v) ,v) nil)))))

;; (set-reg-ext file n w v how) / (set-reg-ext file w v how): a W-bit result
;; into the file's width WF; HOW :zero zero-extends, :sign sign-extends, :keep
;; keeps the register's bits above W. When W = WF all three are (wrap w v).
(defmacro set-reg-ext (file &rest args &environment env)
  (let* ((f (env-file env file `(set-reg-ext ,file)))
         (one (not (rf-count f))))
    (destructuring-bind (n w v how) (if one (cons nil args) args)
      (let* ((wf (rf-static-width f env))
             (val (cond ((>= w wf) `(wrap ,wf ,v))
                        (t (ecase how
                             (:zero `(wrap ,w ,v))
                             (:sign `(wrap ,wf (sext ,w ,v)))
                             (:keep `(dpb ,v (byte ,w 0) ,(if one `(reg ,file) `(reg ,file ,n)))))))))
        (if one `(set-reg ,file ,val) `(set-reg ,file ,n ,val))))))

;;; ---- topic 2: flags as registers ------------------------------------------------
;;;
;;; A flags register is an ordinary register whose fields are declared at
;;; their architectural positions (LSB-0):
;;;
;;;   (rflags :width 64 :role :flags :fields ((cf 0) (pf 2) (af 4) (zf 6) (sf 7) (of 11)))
;;;   (cr :width 32 :fields ((crf 28 4 :count 8 :stride -4) (lt 31) (gt 30) (eq 29) (so 28)))
;;;
;;; A field is (name lsb &optional (width 1) &key count stride); one with a
;;; :count is an array of fields, element i at lsb + i * stride. A reader
;;; names the register and the field, a writer writes fields of the old
;;; value: there is no implicit condition code, a field not written keeps
;;; its value, and an undefined one is written (undefined w) (GCC's cc0
;;; lesson, docs/norm.md topic 2).
;;;
;;;   (reg-field rflags zf)            (reg-field cr crf 3)
;;;   (set-reg-field rflags cf v)      (set-reg-field cr (crf 0) v)
;;;   (set-reg-fields rflags cf c zf z sf s)   one write, every value read before it

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun rf-field (f name)
    "the field NAME (any package) of register file F: (name lsb width count stride)"
    (or (find name (rf-fields f) :key #'first :test #'same-name-p)
        (error "register ~S has no field ~S" (rf-name f) name)))

  (defun field-pos (field i)
    "the position of FIELD (element I of an arrayed one): a number or a form"
    (destructuring-bind (name lsb width count stride) field
      (declare (ignore width))
      (cond ((null count)
             (when i (error "field ~S is not an array: no index ~S" name i))
             lsb)
            ((null i) (error "field ~S is an array of ~D: give an index" name count))
            ((integerp i)
             (unless (< -1 i count) (error "field ~S has no element ~D" name i))
             (+ lsb (* i stride)))
            (t `(+ ,lsb (* ,i ,stride))))))

  (defun field-spec (f spec)
    "SPEC (a field name, or (name i)) -> width, position"
    (multiple-value-bind (name i) (if (consp spec) (values (first spec) (second spec)) (values spec nil))
      (let ((field (rf-field f name)))
        (values (third field) (field-pos field i)))))

  (defun single-file (env file form)
    (let ((f (env-file env file form)))
      (when (rf-count f)
        (error "~S: fields are fields of one register, not of the file ~S" form file))
      f)))

(defmacro reg-field (file field &optional i &environment env)
  (let ((f (single-file env file `(reg-field ,file ,field))))
    (multiple-value-bind (w pos) (field-spec f (if i (list field i) field))
      `(bit-field (reg ,file) ,pos ,w))))

(defmacro set-reg-fields (file &rest field-values &environment env)
  (let ((f (single-file env file `(set-reg-fields ,file)))
        (old (gensym "OLD"))
        (vars nil) (writes nil))
    (loop for (spec v) on field-values by #'cddr
          do (multiple-value-bind (w pos) (field-spec f spec)
               (let ((g (gensym "V")))
                 (push (list g v) vars)
                 (push (list g w pos) writes))))
    ;; every value is computed before the register is written (psetq)
    `(let* (,@(reverse vars) (,old (reg ,file)))
       (set-reg ,file ,(reduce (lambda (acc wr) `(dpb ,(first wr) (byte ,(second wr) ,(third wr)) ,acc))
                               (reverse writes) :initial-value old)))))

(defmacro set-reg-field (file field v)
  `(set-reg-fields ,file ,field ,v))
