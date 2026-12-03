;;;; isa.lisp - instruction set descriptions: encodings, semantics, decoders.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; (defisa ppu :width 32 :endian :big :state ppu-state)
;;;; (definsn ppu addi "001110 rt:5 ra:5 si:16"
;;;;   (:asm "addi" rt ra (simm si))
;;;;   (:doc "Add Immediate")
;;;;   (setf (gpr rt) (wrap 64 (+ (if (= ra 0) 0 (gpr ra)) (sext 16 si)))))
;;;;
;;;; An encoding string lists the instruction word MSB first: runs of 0/1 are
;;;; fixed bits, . or - a bit that is not decoded, name:width a field. The
;;;; widths must add up to the ISA's width.
;;;;
;;;; Options: (:asm ...), (:doc "..."), and (:feature f...): the instruction
;;;; exists only when the ISA's model (model.lisp) has every feature listed.
;;;;
;;;; The body is the instruction's semantics in the static runtime subset (see
;;;; docs/lisp.md). It is the body of a function (ISA/NAME cpu insn) in which
;;;; CPU is the machine state (of the ISA's :state type), INSN the instruction
;;;; word, and every field is bound to its value as (unsigned-byte width).
;;;;
;;;; The ISA in scope (docs/norm.md): every body runs inside (with-isa (isa)
;;;; ...), a MACROLET of %ISA, so that the core forms whose expansion
;;;; depends on the ISA (registers, raise, branch-to, memory order, model
;;;; forms) find it through their &environment (ISA-IN-SCOPE). Code outside
;;;; a DEFINSN that uses them wraps itself in WITH-ISA; a tool reading a
;;;; body outside an expansion (isel) binds *ISA-CONTEXT*.
;;;;
;;;; (define-executor ppu-execute ppu :illegal ppu-illegal) defines
;;;; (ppu-execute cpu insn), which decodes insn and runs its semantics; and
;;;; (define-decoder ppu-decode ppu) defines (ppu-decode insn) -> the insn's
;;;; index in definition order, or -1. Both are generated decision trees.

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defstruct (isa-info (:conc-name isa-))
    name (width 32) (endian :big) state doc (insns nil))

  (defstruct (insn-info (:conc-name insn-))
    name isa encoding (mask 0) (match 0) fields asm doc index fn
    body) ; the semantics forms, unexpanded (for instruction selection)

  (defvar *isas* (make-hash-table :test 'eq))

  (defun find-isa (name)
    (or (gethash name *isas*) (error "unknown ISA ~S" name)))

  (defun isa-insn-list (isa)
    "The ISA's instructions in definition order."
    (reverse (isa-insns (find-isa isa))))

  (defun find-insn (isa name)
    (or (find name (isa-insns (find-isa isa)) :key #'insn-name)
        (error "unknown instruction ~S in ISA ~S" name isa)))

  (defun parse-encoding (string width)
    "-> mask, match, fields ((name lsb-position width) ...) in MSB-first order"
    (let ((pos width) (mask 0) (match 0) (fields nil) (i 0) (n (length string)))
      (loop
        (loop while (and (< i n) (member (char string i) '(#\Space #\Tab #\|))) do (incf i))
        (when (>= i n) (return))
        (let ((start i))
          (loop while (and (< i n) (not (member (char string i) '(#\Space #\Tab #\|)))) do (incf i))
          (let* ((tok (subseq string start i))
                 (colon (position #\: tok)))
            (if colon
                (let ((w (parse-integer tok :start (1+ colon)))
                      (fname (intern (string-upcase (subseq tok 0 colon)))))
                  (when (find fname fields :key #'first)
                    (error "field ~A appears twice in ~S" fname string))
                  (decf pos w)
                  (push (list fname pos w) fields))
                (loop for c across tok do
                  (decf pos)
                  (case c
                    (#\0 (setq mask (logior mask (ash 1 pos))))
                    (#\1 (setq mask (logior mask (ash 1 pos))
                               match (logior match (ash 1 pos))))
                    ((#\. #\-) nil)
                    (t (error "bad character ~S in encoding ~S" c string))))))))
      (unless (= pos 0)
        (error "encoding ~S has ~D bits, the ISA ~D" string (- width pos) width))
      (values mask match (nreverse fields))))

  (defun insn-fn-name (isa name)
    (intern (concatenate 'string (symbol-name isa) "/" (symbol-name name))))

  (defun register-insn (isa name encoding asm doc &optional body)
    (let ((info (find-isa isa)))
      (multiple-value-bind (mask match fields) (parse-encoding encoding (isa-width info))
        (let ((old (find name (isa-insns info) :key #'insn-name))
              (new (make-insn-info :name name :isa isa :encoding encoding :mask mask
                                   :match match :fields fields :asm asm :doc doc :body body
                                   :fn (insn-fn-name isa name))))
          (if old
              (progn (setf (insn-index new) (insn-index old))
                     (setf (isa-insns info) (substitute new old (isa-insns info))))
              (progn (setf (insn-index new) (length (isa-insns info)))
                     (push new (isa-insns info))))
          new))))

  (defun lowest-run (mask)
    "-> lowest position and width of the highest contiguous run of 1 bits"
    (let* ((hi (1- (integer-length mask))) (lo hi))
      (loop while (and (> lo 0) (logbitp (1- lo) mask)) do (decf lo))
      (values lo (1+ (- hi lo)))))

  (defvar *decode-flat* t
    "nil keeps DECODE-TREE's tree where it would take one dispatch (a test's reference)")

  (defun decode-flat (insns pos width leaf default)
    "One CASE over the WIDTH bits from POS, which hold every encoding bit of INSNS: each value goes to the
     instruction the tree picks for it, the most specific that matches (the first defined among equals)"
    (let* ((size (ash 1 width)) (best (make-array size :initial-element nil))
           (best-bits (make-array size :initial-element -1)) (clauses nil))  ; ((insn key...) ...)
      (dolist (i insns)                                 ; each value I's encoding takes: its free bits' subsets
        (let* ((m (ldb (byte width pos) (insn-mask i))) (bits (logcount m))
               (match (logand (ldb (byte width pos) (insn-match i)) m)) (free (logandc2 (1- size) m)) (s 0))
          (loop
            (let ((k (logior match s)))
              (when (> bits (aref best-bits k))
                (setf (aref best k) i (aref best-bits k) bits)))
            (setq s (logand (- s free) free))
            (when (= s 0) (return)))))
      (dotimes (k size)
        (let ((i (aref best k)))
          (when i
            (let ((c (assoc i clauses)))
              (if c (push k (cdr c)) (push (list i k) clauses))))))
      `(case (ldb (byte ,width ,pos) insn)
         ,@(mapcar (lambda (c) `(,(reverse (cdr c)) ,(funcall leaf (car c))))
                   (sort clauses #'< :key (lambda (c) (car (last c)))))
         (otherwise ,default))))

  (defun ctz-int (x)
    "-> the position of X's lowest 1 bit (X > 0)"
    (1- (integer-length (logand x (- x)))))

  (defun decode-tree (insns known leaf default)
    "A decision form over INSN choosing among INSNS (all consistent with the
     bits in KNOWN decided so far); LEAF maps an insn-info to its form. When
     every encoding bit lies in one run of at most 12 bits, a single dispatch
     over all of it (one jump table, DECODE-FLAT) instead of a tree"
    (cond
      ((null insns) default)
      ((and *decode-flat* (= known 0) (cdr insns)
            (let ((all (reduce #'logior (mapcar #'insn-mask insns))))
              (and (/= all 0) (<= (logcount all) 12)
                   (= all (ash (1- (ash 1 (logcount all))) (ctz-int all))))))
       (let ((all (reduce #'logior (mapcar #'insn-mask insns))))
         (decode-flat insns (ctz-int all) (logcount all) leaf default)))
      ((null (cdr insns))
       (let* ((i (car insns)) (rest (logandc2 (insn-mask i) known)))
         (if (= rest 0)
             (funcall leaf i)
             `(if (= (logand insn ,rest) ,(logand (insn-match i) rest))
                  ,(funcall leaf i)
                  ,default))))
      (t
       (let ((common (logandc2 (reduce #'logand (mapcar #'insn-mask insns)) known)))
         (if (/= common 0)
             (multiple-value-bind (lo w) (lowest-run common)
               ;; dispatch on (at most) the top 12 bits of the highest run
               (let* ((width (min w 12)) (pos (- (+ lo w) width)) (groups nil))
                 (dolist (i insns)
                   (let* ((key (ldb (byte width pos) (insn-match i)))
                          (g (assoc key groups)))
                     (if g (push i (cdr g)) (push (list key i) groups))))
                 (let ((known2 (logior known (ash (1- (ash 1 width)) pos))))
                   `(case (ldb (byte ,width ,pos) insn)
                      ,@(mapcar (lambda (g)
                                  `(,(car g) ,(decode-tree (reverse (cdr g)) known2 leaf default)))
                                (sort groups #'< :key #'car))
                      (otherwise ,default)))))
             ;; no bit decided by all: most specific encoding first
             (let ((sorted (stable-sort (copy-list insns) #'>
                                        :key (lambda (i) (logcount (logandc2 (insn-mask i) known))))))
               `(cond ,@(mapcar (lambda (i)
                                  (let ((m (logandc2 (insn-mask i) known)))
                                    `((= (logand insn ,m) ,(logand (insn-match i) m))
                                      ,(funcall leaf i))))
                                sorted)
                      (t ,default))))))))

  (defun isa-encode (isa name &rest fields)
    "Encode instruction NAME of ISA with field values given as a plist
     (:rt 3 :ra 1 ...); values are truncated to their field widths."
    (let* ((i (find-insn isa name)) (word (insn-match i)))
      (loop for (fname pos width) in (insn-fields i)
            for key = (intern (symbol-name fname) :keyword)
            for v = (getf fields key 0)
            do (setq word (dpb v (byte width pos) word)))
      word))

  (defvar *isa-context* nil
    "the ISA in scope where no WITH-ISA is: what %ISA expands to outside one
     (a tool reading bodies binds it)")

  (defun isa-in-scope (env &optional form)
    "the ISA in scope in the macro environment ENV (WITH-ISA, DEFINSN), or
     *ISA-CONTEXT*; an error naming FORM when there is none"
    (let ((x (macroexpand-1 '(%isa) env)))
      (or (and (consp x) (eq (car x) 'quote) (second x))
          (error "~S needs an ISA in scope: use it in a DEFINSN body or WITH-ISA"
                 (or form 'this-form)))))

  (defun isa-key (isa)
    "the symbol the ISA's declarations are kept under: its state type when
     ISA is a DEFISA (the MIPS models share theirs), else ISA itself"
    (let ((i (gethash isa *isas*)))
      (or (and i (isa-state i)) isa)))

  (defun static-value (form env)
    "FORM's value at transpile time: an integer, a keyword, or a form that
     expands (in ENV: the model in scope) to a constant"
    (let ((x (macroexpand form env)))
      (cond ((or (integerp x) (keywordp x) (null x) (eq x t)) x)
            ((and (consp x) (eq (car x) 'quote)) (second x))
            ((constantp x) (eval x))
            (t (error "~S is not a transpile-time constant" form)))))

  (defun isa-fields-of (isa name word)
    "Field values of WORD as a plist, for a disassembler"
    (let ((i (find-insn isa name)))
      (loop for (fname pos width) in (insn-fields i)
            append (list (intern (symbol-name fname) :keyword)
                         (ldb (byte width pos) word))))))

(defmacro %isa ()
  "the ISA in scope (a quoted symbol): WITH-ISA binds it locally"
  `',*isa-context*)

(defmacro with-isa ((isa) &body body)
  "BODY with ISA (a DEFISA name, or a state type) in scope for the core
   forms that depend on it"
  `(macrolet ((%isa () '',isa)) ,@body))

(defmacro defisa (name &key (width 32) (endian :big) state doc)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setf (gethash ',name *isas*)
           (make-isa-info :name ',name :width ,width :endian ,endian :state ',state :doc ,doc))
     ',name))

(defmacro definsn (isa name encoding &rest options-and-body)
  (let ((asm nil) (doc nil) (features nil) (body options-and-body))
    (loop while (and (consp (car body)) (keywordp (caar body)))
          do (let ((opt (pop body)))
               (ecase (car opt)
                 (:asm (setq asm (cdr opt)))
                 (:doc (setq doc (cadr opt)))
                 ;; the instruction exists only when the ISA's model has these (model.lisp)
                 (:feature (setq features (append features (cdr opt)))))))
    (when (and features (not (model-has-all (isa-model isa) features)))
      (return-from definsn `',name))
    (let* ((info (find-isa isa))
           (fields (nth-value 2 (parse-encoding encoding (isa-width info))))
           (fn (insn-fn-name isa name)))
      `(progn
         (eval-when (:compile-toplevel :load-toplevel :execute)
           (register-insn ',isa ',name ,encoding ',asm ,doc ',body))
         (defun ,fn (cpu insn)
           (declare (type ,(isa-state info) cpu)
                    (type (unsigned-byte ,(isa-width info)) insn)
                    (ignorable cpu insn))
           (let ,(mapcar (lambda (f) `(,(first f) (ldb (byte ,(third f) ,(second f)) insn))) fields)
             (declare ,@(mapcar (lambda (f) `(type (unsigned-byte ,(third f)) ,(first f))) fields)
                      (ignorable ,@(mapcar #'first fields)))
             (with-isa (,isa) ,@body)))
         ',fn))))

(defmacro define-executor (name isa &key illegal)
  "(NAME cpu insn): decode INSN and run its semantics. ILLEGAL names a
   function (cpu insn) called for an undefined encoding."
  (let ((info (find-isa isa)))
    `(defun ,name (cpu insn)
       (declare (type ,(isa-state info) cpu)
                (type (unsigned-byte ,(isa-width info)) insn))
       ,(decode-tree (isa-insn-list isa) 0
                     (lambda (i) `(,(insn-fn i) cpu insn))
                     (if illegal `(,illegal cpu insn) nil)))))

(defmacro define-decoder (name isa)
  "(NAME insn) -> the index of INSN's instruction (definition order), or -1"
  (let ((info (find-isa isa)))
    `(defun ,name (insn)
       (declare (type (unsigned-byte ,(isa-width info)) insn))
       ,(decode-tree (isa-insn-list isa) 0 (lambda (i) (insn-index i)) -1))))
