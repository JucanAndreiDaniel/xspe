;;;; guest.lisp - the guest side every pair shares: an instruction's register and flag fields, the field values its writes are found under, those writes and their guards.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Read from the instruction and its ISA's declarations (docs/norm.md),
;;;; never named per ISA:
;;;;
;;;;   - a register field is a field the canonical body uses as a register
;;;;     number of its GPR file, (:reg f), or as the register of a load in
;;;;     flight (the place DEFCONTROL's :load-delay names);
;;;;   - a flag field is a field of 1 bit that the assembler does not take as
;;;;     an operand: a mnemonic modifier (PowerPC's rc, oe, lk and aa:
;;;;     "add.", "addo", "bl", "ba");
;;;;   - the base assumptions give each register field a distinct nonzero
;;;;     value, the same for a field name in every instruction of the ISA (1,
;;;;     2 ... in the order of the names of the ISA's register fields: MIPS's
;;;;     rd 1, rs 2, rt 3), so that a verifier knows which register a field
;;;;     reads, and each flag field 0;
;;;;     a variant changes one of them (a flag set, a register field 0: (RA|0)
;;;;     reads 0);
;;;;   - the guards are the field tests under which an instruction writes what
;;;;     the assumptions gave (GUEST-GUARDS);
;;;;   - a field of a register (:flag F f [i]) is the bits DEFREGS declares
;;;;     (FIELD-POSITION), and the field writes of one register fold into one
;;;;     write of it (MERGE-FIELD-WRITES); a leaf's width is its register
;;;;     file's or its field's (GUEST-UWIDTH-LEAF);
;;;;   - a vector instruction whose semantics is one write of a map of lanes
;;;;     (LANE-WRITE, LANE-MAP: the SPU's, the RSX programs') gives its lane
;;;;     body, the lane variables and the operands they stand for.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(guest-register-fields guest-flag-field-p guest-assumptions guest-variant-assumptions
            guest-writes guest-guards field-position merge-field-writes guest-uwidth-leaf
            guest-scratch-registers lane-write lane-map))

  (defun asm-operand-names (insn)
    "the names of the fields INSN's assembler form takes as operands"
    (let ((out nil))
      (labels ((walk (x) (cond ((and x (symbolp x)) (push (symbol-name x) out))
                               ((consp x) (mapc #'walk x)))))
        (walk (cdr (insn-asm insn))))
      out))

  (defun guest-flag-field-p (insn f)
    "is field F of INSN a flag field: 1 bit wide, not an operand of its assembler form?"
    (let ((spec (find f (insn-fields insn) :key #'first)))
      (and spec (= (third spec) 1)
           (not (member (symbol-name f) (asm-operand-names insn) :test #'string=)))))

  (defun load-delay-place (insn)
    "the place where a load in flight of INSN's ISA leaves its register, or nil"
    (getf (getf (find-control (insn-isa insn) nil) :load-delay) :reg))

  (defun guest-register-fields (insn &optional (body (insn-canon insn)))
    "the fields of INSN that BODY uses as register numbers, in field order"
    (let ((fields (mapcar #'first (insn-fields insn))) (ld (load-delay-place insn)) (used nil))
      (labels ((walk (x)
                 (when (and (consp x) (not (eq (car x) 'quote)))
                   (cond ((and (eq (car x) :reg) (member (second x) fields))
                          (pushnew (second x) used))
                         ((and ld (eq (car x) 'setf))
                          (loop for (place v) on (cdr x) by #'cddr
                                when (and (equal place ld) (member v fields)) do (pushnew v used))))
                   (when (null (cdr (last x))) (mapc #'walk x)))))
        (walk body))
      (remove-if-not (lambda (f) (member f used)) fields)))

  (defvar *register-field-names* (make-hash-table :test 'eq)
    "an ISA -> the names of its instructions' register fields, sorted")

  (defun register-field-names (isa)
    (or (gethash isa *register-field-names*)
        (setf (gethash isa *register-field-names*)
              (sort (remove-duplicates (loop for i in (isa-insn-list isa)
                                             append (mapcar #'symbol-name (guest-register-fields i)))
                                       :test #'string=)
                    #'string<))))

  (defun guest-assumptions (insn)
    "the base assumptions ((field . value) ...), in INSN's field order: a
     register field its value (the place of its name among the ISA's
     register field names, from 1), a flag field 0"
    (let ((regs (guest-register-fields insn)) (names (register-field-names (insn-isa insn))))
      (loop for f in (insn-fields insn)
            when (member (first f) regs)
              collect (cons (first f) (1+ (position (symbol-name (first f)) names :test #'string=)))
            else when (guest-flag-field-p insn (first f)) collect (cons (first f) 0))))

  (defun guest-variant-assumptions (insn)
    "the assumptions plans are made under: the base ones, and each with one
     field changed (a flag field set, a register field 0)"
    (let ((base (guest-assumptions insn)))
      (cons base
            (loop for a in base
                  collect (cons (cons (car a) (if (guest-flag-field-p insn (car a)) 1 0)) (remove a base))))))

  (defun guest-writes (insn assume &key traps)
    "what INSN writes (symexec of its canonical body) under the field values
     ASSUME, latest first; with TRAPS, SYMEXEC-TRAPS's: the writes when no
     trap condition holds, and those conditions"
    (let ((*assume* assume))
      (if traps (symexec-traps (insn-canon insn)) (symexec (insn-canon insn)))))

  (defun guest-guards (insn writes &optional (base (guest-assumptions insn)))
    "the tests on INSN's fields under which what it writes (WRITES, a function
     of the instruction and the assumptions) is what the assumptions BASE
     gave: each assumption is changed in turn (a flag to its other value, a
     nonzero register field to 0 and to each other register field, a zero one
     to nonzero), and one that changes the writes becomes a guard: (= rc 0),
     (/= ra 0), (/= ra rt), (= ra 0)"
    (let ((w0 (funcall writes insn base)) (guards nil))
      (dolist (a base (nreverse guards))
        (let ((f (car a)) (v (cdr a)))
          (flet ((try (alt guard)
                   (unless (or (member guard guards :test #'equal)
                               (equal (funcall writes insn (cons (cons f alt) (remove a base))) w0))
                     (push guard guards))))
            (cond ((guest-flag-field-p insn f) (try (- 1 v) `(= ,f ,v)))
                  ((= v 0) (try 7 `(= ,f 0)))
                  (t
                   (try 0 `(/= ,f 0))
                   (dolist (b base)
                     (unless (or (eq b a) (guest-flag-field-p insn (car b)) (= (cdr b) 0))
                       (try (cdr b) (if (string< (symbol-name f) (symbol-name (car b)))
                                        `(/= ,f ,(car b))
                                        `(/= ,(car b) ,f))))))))))))

  (defun field-position (isa place)
    "-> width and position (a number, or an expression on fields for an
     element of an arrayed field) of PLACE, (:flag F f [i]) of ISA's
     registers; nil when it is none"
    (let* ((file (and (consp place) (eq (car place) :flag) (core::regs-file isa (second place) nil)))
           (spec (and file (core::rf-field file (third place)))))
      (when spec
        (destructuring-bind (name lsb width count stride) spec
          (declare (ignore name))
          (let ((i (fourth place)))
            (values width
                    ;; element i of an arrayed field, as an MSB-0 manual spells
                    ;; it ((- 31 bi) for a PowerPC CR bit bi)
                    (cond ((null count) lsb)
                          ((integerp i) (+ lsb (* i stride)))
                          ((= stride -1) `(- ,lsb ,i))
                          ((< stride 0) `(- ,lsb (* ,(- stride) ,i)))
                          ((= stride 1) `(+ ,lsb ,i))
                          (t `(+ ,lsb (* ,stride ,i))))))))))

  (defun merge-field-writes (isa w)
    "W (SYMEXEC's writes, newest first) with each register's field writes
     folded into one write of the register, (:place (:rf F)), at the place of
     its last write: the register as the instruction leaves it"
    (let ((regs nil))
      (dolist (p w)
        (let ((place (and (consp (car p)) (eq (car (car p)) :place) (second (car p)))))
          (when (field-position isa place) (pushnew (second place) regs :test #'equal))))
      (dolist (f regs w)
        (let* ((mine (lambda (p) (and (consp (car p)) (eq (car (car p)) :place) (consp (second (car p)))
                                      (member (car (second (car p))) '(:rf :flag))
                                      (equal (second (second (car p))) f))))
               (value (list :rf f)))
          ;; in program order: a whole write replaces, a field write puts its bits in
          (dolist (p (reverse (remove-if-not mine w)))
            (if (eq (car (second (car p))) :rf)
                (setq value (cdr p))
                (multiple-value-bind (width pos) (field-position isa (second (car p)))
                  (setq value `(dpb ,(cdr p) (byte ,width ,pos) ,value)))))
          (let ((at (position-if mine w)))
            (setq w (append (remove-if mine (subseq w 0 at))
                            (list (cons (list :place (list :rf f)) value))
                            (remove-if mine (subseq w at)))))))))

  (defun guest-scratch-registers (isa)
    "the names of ISA's registers DEFREGS declares :scratch: written and
     read within one instruction, so their writes are no result"
    (mapcar #'core::rf-name (remove-if-not #'core::rf-scratch (core::find-regs isa))))

  (defun guest-uwidth-leaf (insn)
    "a function giving the width of a leaf of INSN's expressions: a GPR its
     file's storage, a field of INSN its own; nil for others"
    (let* ((gpr (find :gpr (core::find-regs (insn-isa insn)) :key #'core::rf-role))
           (w (and gpr (or (core::rf-storage gpr) (core::rf-width gpr)))))
      (lambda (x)
        (cond ((and (consp x) (eq (car x) :reg)) (and (integerp w) w))
              ((symbolp x) (third (find x (insn-fields insn) :key #'first)))
              (t nil)))))

  ;; ---- lane maps ---------------------------------------------------------------------

  (defun lane-write (body &optional writes)
    "the value of BODY's one form when it writes a register: (setf (:reg f)
     V), or (W V) for W one of WRITES (the names of a guest's own write
     forms, the RSX programs' VP-VEC-WRITE ...); nil otherwise"
    (let ((form (and (= (length body) 1) (car body))))
      (cond ((and (consp form) (eq (car form) 'setf) (consp (second form)) (eq (car (second form)) :reg)
                  (= (length form) 3))
             (third form))
            ((and (consp form) (symbolp (car form)) (member (symbol-name (car form)) writes :test #'string=)
                  (= (length form) 2))
             (second form))
            (t nil))))

  (defun float-literals (x)
    "X with its float constants (FCONST) as their bits"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          ((eq (car x) 'fconst) (macroexpand-1 x))
          (t (mapcar #'float-literals x))))

  (defun lane-map (value fields &key (width 32) (operand-p (constantly t)))
    "-> the lane variables, the lane body and the operands of VALUE, what a
     vector instruction writes, when it is a map of WIDTH-bit lanes (a VMAP,
     or a whole-register bitwise form) whose operands OPERAND-P accepts; its
     immediates (uses of FIELDS, ((name . width) ...), that are no lane's)
     lifted into splatted operands, its float constants their bits; nil
     otherwise"
    (let* ((v (or (bitwise-as-lanes value) value)) (parts (vmap-parts v)))
      (when (and parts (= (first parts) width))
        (destructuring-bind (w params body args) (vmap-parts (lift-immediates v (mapcar #'car fields) fields))
          (declare (ignore w))
          (when (every operand-p args)
            (values params (float-literals body) args)))))))
