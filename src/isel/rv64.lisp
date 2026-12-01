;;;; rv64.lisp - RV64 as an isel host: its tiles, from the DEFRV semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/rv64 (docs/isa.md, "As a host"): what the
;;;; generic matcher (match.lisp, tile.lisp, symexec.lisp) needs from a host
;;;; ISA, written once for every guest that pairs with RV64. A pair's
;;;; front-end (src/isel/<guest>rv64.lisp) binds these to *TILE-SOURCE*,
;;;; *LEAF-P* ... (tile.lisp).
;;;;
;;;;  - a tile is an instruction that writes one GPR (rd) and nothing else,
;;;;    or guest memory and nothing else, run symbolically (symexec) with rd,
;;;;    rs1, rs2 nonzero and distinct (x0 is the zero register: a guard of
;;;;    the plan, docs/isel.md);
;;;;  - its body is that value, its parameters the register fields it reads
;;;;    (kind :i64, a 64-bit register) and the immediate fields (kind
;;;;    (:field w): an unsigned w-bit field, as encoded);
;;;;  - RV64-NORMAL writes a value in the normal form both sides use: a
;;;;    register value (wrap 64 ...) simplified (SIMP), registers 64 bits
;;;;    wide and fields as wide as they are.
;;;;
;;;; Not done (what a complete RV64 host needs, docs/isa.md): a cost model
;;;; (every tile costs 1 here: tile.lisp's default *TILE-COST*), constants
;;;; in registers (LUI/ADDI sequences as leaves of kind :i64), the memory
;;;; model of a guest whose memory is not RV64's (guest-memory-model in
;;;; ppcx86.lisp is the PowerPC/x86 one), and every RV64 instruction past
;;;; the few that have semantics.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(rv64-tiles rv64-normal rv64-assumptions rv64-writes rv64-leaf-p))

  (defparameter *rv64-assume* '(("RD" . 1) ("RS1" . 2) ("RS2" . 3))
    "the register fields' values assumed when running a body symbolically")

  (defun rv64-assumptions (insn)
    (loop for f in (insn-fields insn)
          for a = (assoc (symbol-name (first f)) *rv64-assume* :test #'string=)
          when a collect (cons (first f) (cdr a))))

  (defun rv64-writes (insn &optional (assume (rv64-assumptions insn)))
    "what INSN writes (symexec) under the field values ASSUME"
    (let ((*assume* assume))
      (symexec (insn-canon insn))))

  (defun rv64-normal (e insn)
    "E as a register value in normal form: (:reg r) is 64 bits, a field of
     INSN as wide as it is"
    (let ((*uwidth-leaf* (lambda (x)
                           (cond ((and (consp x) (eq (car x) :reg)) 64)
                                 ((symbolp x) (third (find x (insn-fields insn) :key #'first)))
                                 (t nil)))))
      (simp (if (and (consp e) (eq (car e) 'mem-write))
                (list (first e) (second e) (simp (third e)) (simp `(wrap ,(second e) ,(fourth e))))
                `(wrap 64 ,e)))))

  (defun rv64-has (x tree)
    "does TREE contain X (EQUAL)?"
    (or (equal x tree) (and (consp tree) (some (lambda (y) (rv64-has x y)) tree))))

  (defun rv64-tile (insn)
    "the tile of INSN, or nil"
    (let* ((w (rv64-writes insn))
           (key (car (first w))) (e (cdr (first w))))
      (when (and (= (length w) 1) (not (eq e :unknown)) (consp key)
                 (or (and (eq (car key) :reg) (eq (second key) 'isa.rv64::rd))
                     (and (eq (car key) :effect) (eq (second key) 'mem-write) (consp e))))
        (let* ((store (eq (car key) :effect))
               (body (rv64-normal e insn))
               (regs (loop for f in (insn-fields insn)
                           when (rv64-has (list :reg (first f)) body) collect (first f)))
               (imms (loop for f in (insn-fields insn)
                           when (and (not (member (first f) regs)) (rv64-has (first f) body))
                             collect f)))
          (list :op (insn-name insn)
                :rkind (if store :effect :i64)
                :params (append regs (mapcar #'first imms))
                :okinds (append (mapcar (lambda (r) (declare (ignore r)) :i64) regs)
                                (mapcar (lambda (f) (list :field (third f))) imms))
                :body (sublis (mapcar (lambda (r) (cons (list :reg r) r)) regs) body :test #'equal))))))

  (defvar *rv64-tiles* nil)

  (defun rv64-tiles ()
    (or *rv64-tiles*
        (setq *rv64-tiles* (remove nil (mapcar #'rv64-tile (isa-insn-list 'isa.rv64::rv64))))))

  (defun rv64-leaf-p (expr kind fields)
    "is EXPR a free operand of KIND: a guest register for :i64; for
     (:field w) a guest field of at most w bits (FIELDS: ((name . width) ...))
     or a constant in [0, 2^w)"
    (cond ((eq kind :i64) (and (consp expr) (eq (car expr) :reg)))
          ((and (consp kind) (eq (car kind) :field))
           (or (and (integerp expr) (<= 0 expr) (< expr (ash 1 (second kind))))
               (and (symbolp expr) (let ((w (cdr (assoc expr fields)))) (and w (<= w (second kind)))))))
          (t nil))))
