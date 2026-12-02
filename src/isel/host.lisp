;;;; host.lisp - an ISA written with definsn as a host: its instructions as tiles, one normal form by register width.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A host whose instructions are DEFINSNs (MIPS, RV64 ...) needs no table of
;;;; its own: an instruction that writes one register field, or memory and
;;;; nothing else (INSN-RESULT, from the guest front's writes), is a tile
;;;; whose operands are its register fields (:i64) and its other fields
;;;; (immediates, (:field w)), and whose body is that write's value in the
;;;; normal form below. Its trap conditions come with it (a tile that can trap
;;;; costs 2, the others 1, until the host has a cost model).
;;;;
;;;; The normal form: a register value is (wrap W x), W the width of the GPR
;;;; file's slot (guest-uwidth-leaf); wraps and sign extensions that cannot
;;;; change what is read are dropped (WIDTH-TIDY), as SIMP does, until neither
;;;; changes it. Guest values compared with these tiles are put in the same
;;;; form.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(tree-has reads-other-state-p width-normal width-tidy insn-result insn-tile insn-tiles
            insn-leaf-p insn-tile-cost insn-operand-value insn-host))

  (defun tree-has (x tree)
    "does TREE contain X (EQUAL)?"
    (or (equal x tree) (and (consp tree) (some (lambda (y) (tree-has x y)) tree))))

  (defun reads-other-state-p (x)
    "does X read a register other than a GPR ((:rf F ...), (:flag F ...)),
     which tiles do not carry as operands?"
    (and (consp x) (not (eq (car x) 'quote))
         (or (member (car x) '(:rf :flag)) (some #'reads-other-state-p x))))

  (defun strip-low (x n)
    "X with the wraps and sign extensions of width >= N removed where only
     X's low N bits are read: through + - * and the logic operations and
     left shifts by a constant"
    (cond ((atom x) x)
          ((and (member (car x) '(wrap sext)) (integerp (second x)) (>= (second x) n))
           (strip-low (third x) n))
          ((member (car x) '(+ - * logand logior logxor lognot))
           (cons (car x) (mapcar (lambda (y) (strip-low y n)) (cdr x))))
          ((and (eq (car x) 'ash) (integerp (third x)) (>= (third x) 0))
           (list 'ash (strip-low (second x) n) (third x)))
          (t x)))

  (defun width-tidy (x)
    "X with the wraps and sign extensions that cannot change their value
     dropped, bottom up (under *UWIDTH-LEAF*)"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          (t (let ((x (cons (car x) (mapcar #'width-tidy (cdr x)))))
               (cond ((and (member (car x) '(wrap sext)) (integerp (second x)))
                      (let* ((n (second x)) (y (strip-low (third x) n)) (w (uwidth y)))
                        (cond ((and (eq (car x) 'sext) w (< w n)) y)
                              ((and (eq (car x) 'wrap) w (<= w n)) y)
                              (t (list (car x) n y)))))
                     (t x))))))

  (defun gpr-slot-width (insn)
    (funcall (guest-uwidth-leaf insn) '(:reg 0)))

  (defun width-normal (e insn)
    "E, a register value or a store (mem-write n a v) of INSN, in normal form:
     a GPR is its slot's width, a field of INSN as wide as it is"
    (let ((*uwidth-leaf* (guest-uwidth-leaf insn)))
      (flet ((norm (x) (let ((y (simp (width-tidy (simp x)))))
                         (loop for z = (simp (width-tidy y)) until (equal z y) do (setq y z))
                         y)))
        (if (and (consp e) (eq (car e) 'mem-write))
            (list (first e) (second e) (norm (third e)) (norm `(wrap ,(second e) ,(fourth e))))
            (norm `(wrap ,(gpr-slot-width insn) ,e))))))

  (defun insn-result (insn)
    "-> the key of INSN's one write ((:reg f) or (:effect mem-write)), its
     value, and the trap conditions (GUEST-WRITES with the traps apart); nil
     when it writes anything else, or reads a register other than a GPR"
    (multiple-value-bind (w traps) (guest-writes insn (guest-assumptions insn) :traps t)
      (let ((key (car (first w))) (e (cdr (first w))))
        (when (and (= (length w) 1) (not (eq e :unknown)) (consp key) (not (member :unknown traps))
                   (not (reads-other-state-p e)) (notany #'reads-other-state-p traps)
                   (or (and (eq (car key) :reg) (symbolp (second key)))
                       (and (eq (car key) :effect) (eq (second key) 'mem-write) (consp e))))
          (values key e traps)))))

  (defun insn-tile (insn)
    "the tile of INSN (a DEFINSN instruction of a host), or nil"
    (multiple-value-bind (key e traps) (insn-result insn)
      (when key
        (let* ((store (eq (car key) :effect))
               (body (width-normal e insn))
               (tr (mapcar (lambda (x) (width-normal `(b2i ,x) insn)) traps))
               (regs (loop for f in (insn-fields insn)
                           when (or (tree-has (list :reg (first f)) body) (tree-has (list :reg (first f)) tr))
                             collect (first f)))
               (imms (loop for f in (insn-fields insn)
                           when (and (not (member (first f) regs))
                                     (or (tree-has (first f) body) (tree-has (first f) tr)))
                             collect f))
               (vars (mapcar (lambda (r) (cons (list :reg r) r)) regs)))
          (list :op (insn-name insn)
                :rkind (if store :effect :i64)
                :params (append regs (mapcar #'first imms))
                :okinds (append (mapcar (lambda (r) (declare (ignore r)) :i64) regs)
                                (mapcar (lambda (f) (list :field (third f))) imms))
                :body (sublis vars body :test #'equal)
                :traps (sublis vars tr :test #'equal))))))

  (defvar *insn-tiles* (make-hash-table :test 'eq) "an ISA -> its tiles")

  (defun insn-tiles (isa)
    "the tiles of the DEFINSN ISA ISA (a MIPS model, RV64 ...)"
    (or (gethash isa *insn-tiles*)
        (setf (gethash isa *insn-tiles*) (remove nil (mapcar #'insn-tile (isa-insn-list isa))))))

  (defun insn-leaf-p (expr kind fields)
    "is EXPR a free operand of KIND: a register for :i64; for (:field w) a
     guest field of at most w bits (FIELDS: ((name . width) ...)) or a
     constant in [0, 2^w)"
    (cond ((eq kind :i64) (and (consp expr) (eq (car expr) :reg)))
          ((and (consp kind) (eq (car kind) :field))
           (or (and (integerp expr) (<= 0 expr) (< expr (ash 1 (second kind))))
               (and (symbolp expr) (let ((w (cdr (assoc expr fields)))) (and w (<= w (second kind)))))))
          (t nil)))

  (defun insn-operand-value (kind x)
    "operand X as a DEFINSN host's tile sees it, for an operand of KIND
     (PLAN-EXPR's OPERAND): a register its 64 bits, a field of w bits its
     low w bits"
    (cond ((eq kind :i64) `(wrap 64 ,x))
          ((and (consp kind) (eq (car kind) :field)) `(wrap ,(second kind) ,x))
          (t x)))

  (defun insn-tile-cost (isa)
    "the cost of a tile of ISA while it has no cost model: 1, 2 for one that
     can trap"
    (lambda (op kind)
      (declare (ignore kind))
      (let ((tl (find op (insn-tiles isa) :key (lambda (x) (getf x :op)))))
        (if (and tl (getf tl :traps)) 2 1))))

  (defun insn-host (isa &rest entries)
    "the host table (tile.lisp) of the DEFINSN ISA ISA: its tiles, leaf
     kinds, cost and operand view; ENTRIES, a table's keys, add to them (an
     ISA's own layer: MIPS's bind target). Its memory is the guest's: the
     same accesses, no map"
    (append entries
            (list :tiles (lambda () (insn-tiles isa)) :leaf-p #'insn-leaf-p :cost (insn-tile-cost isa)
                  :operand #'insn-operand-value))))
