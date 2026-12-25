;;;; alpha.lisp - the Alpha as an isel host: tiles from any model's DEFALPHA semantics, for any guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/alpha (docs/isa.md, "As a host"), written
;;;; once for every Alpha model: a model's tiles are made from its own
;;;; semantics by the builder of every host whose instructions write side
;;;; state (host.lisp: INSN-HOST, HOST-INSN-TILE, DEFREGS :codes), with
;;;; what is the Alpha's own:
;;;;
;;;;  - The registers R0-R31 are the GPRs (:reg n), 64 bits; R31 reads as
;;;;    zero and a write to it is dropped (core's :zero). A form with R31
;;;;    or F31 as an operand is a tile of its own (ZERO-ALIAS-TILES), each
;;;;    the cheapest instruction's on the model. No condition codes: a
;;;;    compare writes a register.
;;;;  - Side-effect writes (DEFREGS :codes). Every instruction advances PCC
;;;;    (lat.lisp), a store clears LOCK when it hits the locked range
;;;;    (state.lisp), and an FP operation sets FPCR's exception bits
;;;;    (ieee.lisp). Those writes fall away from a tile as :clobbers
;;;;    (:pcc, :lock, :fpcr); instructions that read PCC, LOCK or FPCR
;;;;    (RPCC, STx_C, MF_FPCR) read other state and are no tiles
;;;;    (CODE-READER).
;;;;  - Traps. An integer /V instruction on a model with :precise-traps
;;;;    (ev6 and later) raises: a tile with its trap condition. Before the
;;;;    EV6 the trap is held in the shadow (state.lisp): the instruction
;;;;    writes the summary and the shadow flag, other state, and is no
;;;;    tile.
;;;;  - Floating point. F0-F31 are the ISA's second register class (DEFREGS
;;;;    :role :fpr; host.lisp): an F register numbered by a field is an
;;;;    operand or result of kind :fpr.
;;;;  - Constants. A value of the instruction's fields alone (IMPLVER's and
;;;;    AMASK's of another model, a literal) is known when it is translated:
;;;;    a register operand takes it as a leaf (ALPHA-LEAF-P), which the
;;;;    translator loads from R31 and pays for (ALPHA-LEAF-COST: LDA, LDAH
;;;;    and LDA, or the five of a 64-bit value). The pair reads the guest's
;;;;    fields as known (INSN-PAIR-TILINGS :static-fields).
;;;;
;;;; Prices: src/isa/alpha/cost.lisp (each model's repeat rate and
;;;; latency, decision J).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(alpha-insn-result alpha-host alpha-tiles alpha-tile-of alpha-gpr-width alpha-sampled-files))

  (defun alpha-gpr-width (isa) (host-gpr-width isa))

  (defvar *alpha-insn-results* (make-hash-table :test 'eq)
    "an instruction -> ALPHA-INSN-RESULT's values, as a list: the pair asks for an instruction's
     several times (its tile, its guest side, its clobbers)")

  (defun alpha-insn-result (insn)
    (values-list (or (gethash insn *alpha-insn-results*)
                     (setf (gethash insn *alpha-insn-results*)
                           (multiple-value-list (host-insn-result insn))))))

  (defvar *alpha-tiles* (make-hash-table :test 'eq) "a model's ISA -> its tiles")
  (defvar *alpha-tile-index* (make-hash-table :test 'eq) "a model's ISA -> hash table of :op -> tile")

  (defun alpha-tiles (isa)
    "the tiles of Alpha model ISA, derived from its DEFINSNs by HOST-INSN-TILE, and the aliases of R31 and
     F31 (DEFREGS :zero: ZERO-ALIAS-TILES), each the cheapest instruction's on the model"
    (or (gethash isa *alpha-tiles*)
        (let* ((m (intern (symbol-name isa) :keyword))
               (base (remove nil (mapcar #'host-insn-tile (isa-insn-list isa))))
               (aliases (zero-alias-tiles
                         isa base
                         (lambda (i assume op fixed)
                           (multiple-value-bind (key e traps clobbers) (insn-result-under i assume t)
                             (when key
                               (build-insn-tile i key e traps :op op :clobbers clobbers :fixed fixed :encode t))))
                         :cost (lambda (name) (or (isa.alpha::alpha-insn-cost-units m name) 1))))
               (all (append base aliases))
               (idx (make-hash-table :test #'equal)))
          (dolist (tl all) (setf (gethash (getf tl :op) idx) tl))
          (setf (gethash isa *alpha-tile-index*) idx
                (gethash isa *alpha-tiles*) all))))

  (defun alpha-tile-of (isa op)
    (alpha-tiles isa)
    (gethash op (gethash isa *alpha-tile-index*)))

  (defun alpha-tile-cost (isa)
    "a tile's price: its instruction's price on the model (src/isa/alpha/cost.lisp),
     2 more for one that can trap"
    (let ((m (intern (symbol-name isa) :keyword)))
      (lambda (op kind)
        (declare (ignore kind))
        (let* ((tl (alpha-tile-of isa op))
               (insn-op (or (and tl (getf tl :insn)) op)))
          (+ (or (isa.alpha::alpha-insn-cost-units m insn-op) 1)
             (if (and tl (getf tl :traps)) 2 0))))))

  (defun alpha-leaf-p (expr kind fields)
    "INSN-LEAF-P, and for a register operand a constant: a value of the
     instruction's fields alone, known when it is translated (STATIC-P under
     the pair's *FIELD-WIDTHS*), which the translator loads (header)"
    (or (insn-leaf-p expr kind fields)
        (and (eq kind :i64) (static-p expr))))

  (defun alpha-leaf-cost (isa)
    "a leaf's price on model ISA: a register and an immediate field nothing;
     a constant its load from R31 by the values it can take (EXPR-FIELD-RANGE /
     CONST-RANGE): LDA's 16-bit displacement, LDAH and LDA for 32 bits, else
     the two halves and the shift between (LDAH LDA SLL LDAH LDA)"
    (let ((m (intern (symbol-name isa) :keyword)))
      (flet ((price (op) (or (isa.alpha::alpha-insn-cost-units m (intern (symbol-name op) :isa.alpha)) 1)))
        (lambda (expr kind)
          (if (or (not (eq kind :i64)) (insn-leaf-p expr kind nil))
              0
              (multiple-value-bind (lo hi) (expr-field-range expr *field-widths*)
                (unless lo (multiple-value-setq (lo hi) (const-range expr)))
                (cond ((and lo (<= (- (ash 1 15)) lo) (< hi (ash 1 15))) (price 'lda))
                      ((and lo (<= (- (ash 1 31)) lo) (< hi (ash 1 31))) (+ (price 'ldah) (price 'lda)))
                      (t (+ (* 2 (+ (price 'ldah) (price 'lda))) (price 'sll.i))))))))))

  (defun alpha-host (isa)
    "the host table (tile.lisp) of Alpha model ISA: a DEFINSN host's, with its tiles (DEFREGS :codes),
     its constants (ALPHA-LEAF-P), and its prices (src/isa/alpha/cost.lisp)"
    (insn-host isa :tiles (lambda () (alpha-tiles isa)) :cost (alpha-tile-cost isa)
                   :leaf-p #'alpha-leaf-p :leaf-cost (alpha-leaf-cost isa)))

  (defun tree-has-head-p (x head name)
    "does X hold a form (HEAD NAME ...)?"
    (and (consp x) (not (eq (car x) 'quote))
         (or (and (eq (car x) head) (eq (second x) name))
             (some (lambda (y) (tree-has-head-p y head name)) x))))

  (defun alpha-sampled-files (guest name)
    "the files a sample of Alpha GUEST instruction NAME sets besides the GPRs:
     the F registers and FPCR when it reads or writes them"
    (let* ((insn (find-insn guest name)) (body (insn-canon insn)) (fname (fpr-file-name guest)))
      (append (and (tree-has-head-p body :rf fname) (list fname))
              (and (or (tree-has-head-p body :rf 'isa.alpha::fpcr) (tree-has-head-p body :flag 'isa.alpha::fpcr))
                   (list 'isa.alpha::fpcr))))))
