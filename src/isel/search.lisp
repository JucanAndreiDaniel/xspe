;;;; search.lisp - one search driver for every pair: a guest instruction's variants, each write planned by a strategy.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A pair gives a front: for a guest instruction, its cases, each the field
;;;; values it is made under (ASSUME), what it writes there in the host's
;;;; terms ((target . expr) ...) and the field tests under which that holds
;;;; (GUARDS). SEARCH-VARIANTS plans every write of every case with one
;;;; strategy, and a case all of whose writes have a plan is a variant
;;;; (cost guards writes assume), the plans' static choices' conditions
;;;; added to its guards. The strategies, for any pair (Liz's choice 8):
;;;;
;;;;   :cover    the tree cover (tile.lisp): the cheapest tiling by dynamic
;;;;             programming, memoised per field widths
;;;;   :egraph   the e-graph (egraph.lisp): saturated with the axioms, then
;;;;             tiled over its classes
;;;;   :synth    CEGIS (synth.lisp): host programs found on samples and
;;;;             proved, for what the covers leave; the pair gives the proof
;;;;
;;;; under the cover's hooks as the pair bound them (WITH-ISEL-HOST and its
;;;; guest's).

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(search-variants cover-strategy normal-cover-strategy egraph-strategy synth-strategy one-write-result
            eg-tile *eg-rounds* *eg-limit*))

  (defun search-variants (insn front strategy)
    "-> INSN's variants (cost guards writes assume): each case of FRONT
     (insn -> ((assume effects guards) ...), GUARDS a list or a function
     giving it, called once when a strategy or the variant needs it) whose
     every write STRATEGY ((target expr assume guards-fn) -> cost and plan,
     a nil cost when it has none) plans"
    (let ((variants nil) (*static-memo* (make-hash-table :test 'eq)) (*uwidth-memo* (make-hash-table :test 'eq)))
      (dolist (item (funcall front insn) (nreverse variants))
        (destructuring-bind (assume effects guards) item
          (let* ((writes nil) (cost 0) (ok t) (known :unset)
                 (guards-fn (lambda ()
                              (when (eq known :unset)
                                (setq known (if (functionp guards) (funcall guards) guards)))
                              known)))
            (dolist (e effects)
              (when ok
                (multiple-value-bind (c plan) (funcall strategy (car e) (cdr e) assume guards-fn)
                  (if c
                      (progn (incf cost c) (push (cons (car e) plan) writes))
                      (setq ok nil)))))
            (when ok
              (setq writes (nreverse writes))
              (push (list cost (append (funcall guards-fn) (mapcan (lambda (w) (plan-static-guards (cdr w))) writes))
                          writes assume)
                    variants)))))))

  (defun write-kind (target)
    "the cover's kind of a write to TARGET: :effect for memory, :v128 for a
     128-bit target (when *PROVE-ISA* or the target declares width 128), else :i64"
    (cond ((member (car target) '(:store :sstore)) :effect)
          ((and (eq (car target) :slot) (eql (third target) 128)) :v128)
          ((and *prove-isa* (eql (target-width *prove-isa* target) 128)) :v128)
          (t :i64)))

  (defun cover-strategy (memo)
    "the tree cover as a strategy: a write's expression (wrapped to 64 or 128
     bits by target kind, its static choices lifted) covered with the memo
     table MEMO"
    (lambda (target e assume guards)
      (declare (ignore assume guards))
      (let* ((kind (write-kind target))
             (store (eq kind :effect))
             (w (if (eq kind :v128) 128 64)))
        (cover (static-split (simp (if store e `(wrap ,w ,e)))) kind nil memo))))

  (defun normal-cover-strategy (leaves)
    "the tree cover as a strategy for a front whose expressions are already
     in their normal form (a DEFINSN host's, WIDTH-NORMAL): covered as they
     are, LEAVES ((field . width) ...) the free operands, a fresh memo table
     per write"
    (lambda (target e assume guards-fn)
      (declare (ignore assume guards-fn))
      (cover e (write-kind target) leaves (make-hash-table :test 'equal))))

  (defun one-write-result (insn front strategy)
    "for a front of one case with one write ((:gpr dest) or (:store)):
     -> cost, plan and guards of its variant (SEARCH-VARIANTS), or nil"
    (let ((v (first (search-variants insn front strategy))))
      (and v (values (first v) (cdr (first (third v))) (second v)))))

  (defvar *eg-rounds* 4 "rounds of saturation per write's e-graph")
  (defvar *eg-limit* 1500 "nodes per write's e-graph")

  (defun eg-tile (x kind &optional also)
    "-> cost and plan of expression X as an operand of KIND (:i64, or
     :effect for a store), tiled over its e-graph: saturated with the
     axioms, seeded with the pair's spellings. ALSO: another spelling of X,
     put in its class first"
    (let* ((g (eg-new :fields *field-widths*)) (root (eg-add g x)))
      (when also (eg-union g root (eg-add g also)))
      (eg-saturate g :rounds *eg-rounds* :limit *eg-limit*)
      (eg-seed g kind)
      (eg-cover g root kind (make-hash-table :test 'equal))))

  (defun egraph-strategy ()
    "the e-graph as a strategy: a write's expression, the tree cover's
     spelling (static choices lifted) and the raw one in one class, tiled
     over its saturated e-graph"
    (lambda (target e assume guards)
      (declare (ignore assume guards))
      (let* ((kind (write-kind target))
             (store (eq kind :effect))
             (w (if (eq kind :v128) 128 64)))
        (eg-tile (static-split (simp (if store e `(wrap ,w ,e)))) kind
                 (and (not store) `(wrap ,w ,e))))))

  (defun synth-strategy (&key slots isa)
    "CEGIS as a strategy: a write's expression (wrapped to 64 bits, static
     choices lifted) synthesised from the host's tiles (the tree cover, then
     the e-graph, trying each subterm), every candidate proved against it at
     the width of its place, under the case's guards and the register fields
     it pins (SLOTS: the pair's (:slot s) widths; ISA: the guest's registers)"
    (lambda (target e assume guards-fn)
      (let* ((host *isel-host*) (guards (funcall guards-fn))
             (w (if (eq (car target) :slot) (third target) 64))
             (fields (mapcar #'car *field-widths*))
             (pins (remove-if-not (lambda (a) (member (car a) fields)) assume)))
        (flet ((pre (tests) `(and ,@guards ,@tests ,@(mapcar (lambda (a) `(= ,(car a) ,(cdr a))) pins))))
          (synth-plan (static-split (simp `(wrap 64 ,e))) w
                      :fields fields :widths *field-widths* :pins pins
                      :cover-fn (lambda (y)
                                  (multiple-value-bind (c plan) (cover y :i64 nil (make-hash-table :test 'equal))
                                    (if c (values c plan) (eg-tile y :i64))))
                      :test-of (lambda (tests)
                                 (let ((fn (eval `(function (lambda ,fields (declare (ignorable ,@fields)) ,(pre tests))))))
                                   (lambda (vs) (apply fn vs))))
                      :prove (lambda (x xw plan tests)
                               (let ((h (catch 'unprovable (host-plan-expr plan host))))
                                 (if (and (consp h) (eq (car h) :unsupported))
                                     h
                                     (prove-same `(wrap ,xw ,x) `(wrap ,xw (wrap 64 ,h))
                                                 :fields *field-widths* :slots slots :assume (pre tests)
                                                 :isa isa))))))))))
