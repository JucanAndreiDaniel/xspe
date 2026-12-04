;;;; synth.lisp - CEGIS: the cheapest host program for a guest expression, proved.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Method: counterexample-guided inductive synthesis [SKETCH06] over a
;;;; component library, the host catalogue [GJTV11]: bottom-up enumeration
;;;; with values merged by observational equivalence on the samples, after
;;;; ucas 7677671a src/cf_synth.c (docs/refs.md, docs/meta.md "The search").
;;;;
;;;; SYNTH-COVER looks for a plan (tile.lisp) computing the low W bits of a
;;;; guest expression SPEC under a field assumption, when the tree cover and
;;;; the e-graph tiling found none:
;;;;
;;;;  - the starting values: the guest's own leaves (registers, state
;;;;    slots), every subterm of SPEC the tree cover covers (an address, an
;;;;    operand already sign-extended...), with that cover's cost and plan;
;;;;  - the immediates: SPEC's field-only (static) subterms, which the
;;;;    emitter computes when it translates the instruction, and a few
;;;;    constants (0, 1, the widths and their halves);
;;;;  - the components: the pair's tiles (*TILE-SOURCE*), only those whose
;;;;    operations SPEC's operations or the usual glue (wraps, shifts,
;;;;    masks) cover, one per meaning (the cheapest), memory forms only at
;;;;    SPEC's own access widths and addresses (a program never reads bytes
;;;;    the guest does not), none marked :COVER-ONLY (left to the covers);
;;;;  - level 1 applies every component to the starting values, at most
;;;;    one operand a constant loaded into a register; level 2 applies one
;;;;    more to at least one level-1 value, those tried cheapest first and
;;;;    each on a random sample first (most fail there), then on the
;;;;    others. Values equal on every sample are one (the cheapest is kept);
;;;;    nothing at or above the cost bound (the cheapest program found so
;;;;    far, else *SYNTH-BOUND*: what interpreting the instruction costs) is
;;;;    built;
;;;;  - a program equal to SPEC on every sample is a candidate. The pair's
;;;;    prover (PROVE-SAME with its operand model) decides: a proof ends the
;;;;    search; a counterexample becomes a sample at once and drops the
;;;;    candidates it refutes, and the search runs again when none is left.
;;;;
;;;; SYNTH-PLAN covers a whole write: the pair's cover (tree, then e-graph
;;;; tiling, for PowerPC -> x86-64), a static choice split into its
;;;; branches, else the smallest uncovered values synthesised first and
;;;; used as leaves. Every plan is a candidate the pair proves again whole
;;;; (ppcx86s.lisp: the variant against the PPU semantics).
;;;;
;;;; Samples evaluate tile bodies and SPEC with CL arithmetic; memory is a
;;;; pseudo-random function of the address per sample, overridden by the
;;;; bytes a counterexample names. Nothing here needs to be right: the
;;;; plan is kept only when the prover accepts it.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(synth-cover *synth-bound* *synth-samples* *synth-stats*))

  (defvar *synth-samples* 6 "random samples to start from")
  (defvar *synth-bound* 6000 "cost units: a program at least this dear is not worth more than the interpreter")
  (defvar *synth-iterations* 8 "counterexamples before giving up")
  (defvar *synth-pool* 24 "starting values kept (the cheapest)")
  (defvar *synth-stats* nil "(candidates proofs refutations) of the last SYNTH-COVER")

  (defparameter *synth-glue* '(wrap sext ash logand logior logxor lognot + - b2i if)
    "operations a component may use whatever the spec's are: views, shifts,
     masks and the plain arithmetic")

  ;; ---- samples ------------------------------------------------------------------

  (defvar *synth-mem* (cons 0 nil) "the current sample's memory: (seed . ((address . byte) ...))")

  (defun synth-byte (a)
    (let* ((a (ldb (byte 32 0) a)) (o (assoc a (cdr *synth-mem*))))
      (if o (cdr o) (ldb (byte 8 16) (* (logxor a (car *synth-mem*)) 2654435761)))))

  (defun synth-mem-le (w a)
    (let ((v 0))
      (dotimes (i (floor w 8) v) (setq v (logior v (ash (synth-byte (+ a i)) (* 8 i)))))))

  (defun synth-mem-be (w a)
    (let ((v 0) (k (floor w 8)))
      (dotimes (i k v) (setq v (logior v (ash (synth-byte (+ a i)) (* 8 (- k 1 i))))))))

  (defun synth-code (x)
    "X with its memory reads as the samples' memory"
    (cond ((atom x) x)
          ((eq (car x) 'quote) x)
          ((and (symbolp (car x)) (string= (symbol-name (car x)) "X86-MEM")) (cons 'synth-mem-le (mapcar #'synth-code (cdr x))))
          ((eq (car x) 'mem-read) (cons 'synth-mem-be (mapcar #'synth-code (cdr x))))
          (t (cons (car x) (mapcar #'synth-code (cdr x))))))

  (defparameter *synth-leaf-kinds* '(:reg :slot :fpr)
    "the guest's state as leaves: (:reg r), (:slot s), (:fpr f)")

  (defun dynamic-leaves (x)
    "the register, slot and FPR leaves of X"
    (let ((out nil))
      (labels ((walk (y)
                 (cond ((atom y))
                       ((member (car y) *synth-leaf-kinds*) (pushnew y out :test #'equal))
                       ((eq (car y) 'quote))
                       (t (mapc #'walk (cdr y))))))
        (walk x))
      (nreverse out)))

  (defun leaf-var (i) (intern (format nil "SYNTH-LEAF-~D" i) :isel))

  (defvar *synth-fns* (make-hash-table :test 'equal) "expression -> its function over (dynamic leaves, fields)")

  (defun synth-fn (x leaves fields)
    "X as a function of the values of LEAVES then FIELDS (symbols)"
    (let ((key (list x leaves fields)))
      (or (gethash key *synth-fns*)
          (setf (gethash key *synth-fns*)
                (let ((vars (loop for i from 0 below (length leaves) collect (leaf-var i))))
                  (eval `(function (lambda (,@vars ,@fields)
                                     (declare (ignorable ,@vars ,@fields))
                                     ,(synth-code (sublis (mapcar #'cons leaves vars) x :test #'equal))))))))))

  (defvar *synth-tile-fns* (make-hash-table :test 'equal))

  (defun synth-tile-fn (tile)
    (let ((op (getf tile :op)))
      (or (gethash op *synth-tile-fns*)
          (setf (gethash op *synth-tile-fns*)
                (eval `(function (lambda ,(getf tile :params) ,(synth-code (getf tile :body)))))))))

  (defun operand-number (kind v)
    "V as a host operand of KIND holds it (OPERAND-VALUE's model, numerically)"
    (cond ((eq kind :i64) (ldb (byte 64 0) v))
          ((and (consp kind) (eq (car kind) :imm))
           (let ((u (ldb (byte (second kind) 0) v)))
             (if (and (eq (third kind) :sext) (logbitp (1- (second kind)) u)) (- u (ash 1 (second kind))) u)))
          (t v)))

  (defstruct (sample (:conc-name sample-)) leaves fields mem)

  (defun sample-eval (fn s)
    (let ((*synth-mem* (sample-mem s)))
      (apply fn (append (sample-leaves s) (sample-fields s)))))

  (defun random-sample (leaves fields widths pins test k)
    "a sample: random leaves (edge values in the first few), fields at
     random where not PINNED, satisfying TEST (a function of the fields)"
    (let ((edges (list 0 1 (1- (ash 1 64)) (ash 1 31) (1- (ash 1 32)) (ash 1 63) (1- (ash 1 31)))))
      (dotimes (try 512 nil)
        (let ((fs (mapcar (lambda (f) (let ((p (assoc f pins)))
                                        (if p (cdr p) (rnd (cdr (assoc f widths))))))
                          fields)))
          (when (funcall test fs)
            (return (make-sample :leaves (mapcar (lambda (l)
                                                   (declare (ignore l))
                                                   (if (and (< k 3) (evenp (rnd 2))) (nth (mod (rnd 8) (length edges)) edges) (rnd 64)))
                                                 leaves)
                                 :fields fs
                                 :mem (cons (rnd 32) nil))))))))

  (defun cex-sample (cex leaves fields widths)
    "the sample a counterexample (prove.lisp) names; what it leaves out is
     random"
    (make-sample :leaves (mapcar (lambda (l) (let ((x (assoc l cex :test #'equal)))
                                               (if x (ldb (byte 64 0) (cdr x)) (rnd 64))))
                                 leaves)
                 :fields (mapcar (lambda (f) (let ((x (assoc f cex)))
                                               (if x (cdr x) (rnd (cdr (assoc f widths))))))
                                 fields)
                 :mem (cons (rnd 32) (mapcar (lambda (b) (cons (ldb (byte 32 0) (car b)) (ldb (byte 8 0) (cdr b))))
                                             (cdr (assoc :memory cex))))))

  ;; ---- the search -----------------------------------------------------------------

  (defun subterms (x)
    (let ((out nil))
      (labels ((walk (y)
                 (when (consp y)
                   (unless (member y out :test #'equal) (push y out))
                   (unless (or (member (car y) *synth-leaf-kinds*) (member (car y) '(quote byte)))
                     (mapc #'walk (cdr y))))))
        (walk x))
      out))

  (defun constants-of (x)
    "the integers X names (outside byte specifiers)"
    (let ((out nil))
      (labels ((walk (y)
                 (cond ((integerp y) (pushnew y out))
                       ((atom y))
                       ((member (car y) (append *synth-leaf-kinds* '(quote byte))))
                       (t (mapc #'walk (cdr y))))))
        (walk x))
      (nreverse out)))

  (defun form-ops (x)
    (let ((out nil))
      (labels ((walk (y)
                 (when (and (consp y) (symbolp (car y)) (not (keywordp (car y))) (not (eq (car y) 'quote)))
                   (pushnew (car y) out)
                   (mapc #'walk (cdr y)))))
        (walk x))
      out))

  (defun mem-widths (x)
    "the widths of the memory reads in X"
    (let ((out nil))
      (dolist (s (subterms x) out)
        (when (and (symbolp (car s)) (member (symbol-name (car s)) '("X86-MEM" "MEM-READ") :test #'string=))
          (pushnew (second s) out)))))

  (defun synth-tiles (spec)
    "the components for SPEC: value tiles whose operations SPEC's and the
     glue cover, one per meaning (the cheapest); memory forms only at SPEC's
     access widths"
    (let* ((ops (append (form-ops spec) *synth-glue*))
           (widths (mem-widths spec))
           (compares (intersection (form-ops spec) '(< > <= >= = /= b2i if logbitp bit-at)))
           (best (make-hash-table :test 'equal)) (keys nil))
      (dolist (tl (funcall *tile-source*))
        (let ((body (getf tl :body)) (op (getf tl :op)))
          (when (and (eq (getf tl :rkind) :i64) (not (getf tl :cover-only))
                     (or compares (not (and (consp op) (eq (car op) :cc))))
                     (every (lambda (o) (or (member o ops) (string= (symbol-name o) "X86-MEM"))) (form-ops body))
                     (every (lambda (m) (member m widths)) (mem-widths body)))
            (let* ((key (list body (getf tl :okinds))) (old (gethash key best)))
              (unless old (push key keys))
              (when (or (null old) (< (funcall *tile-cost* op :i64) (funcall *tile-cost* (getf old :op) :i64)))
                (setf (gethash key best) tl))))))
      ;; in the tile source's order, then by cost: the same order on every
      ;; run (a hash table's order may follow addresses)
      (stable-sort (mapcar (lambda (k) (gethash k best)) (nreverse keys))
                   (lambda (a b) (< (funcall *tile-cost* (getf a :op) :i64) (funcall *tile-cost* (getf b :op) :i64))))))

  (defstruct (val (:conc-name val-)) cost plan sig addr)

  (defvar *synth-known* nil
    "((subterm cost . plan) ...): subterms already synthesised, starting values too")

  (defparameter *synth-partial* '(truncate floor ceiling round mod rem /)
    "operations with no value for some operands (a zero divisor)")

  (defun partial-p (x)
    "does X divide by what is not a nonzero constant? Such a term has no
     value on some samples (the guest only reaches it under a test), so it
     is never evaluated on them, nor synthesised"
    (and (consp x) (not (eq (car x) 'quote))
         (or (and (member (car x) *synth-partial*) (cddr x)
                  (not (and (integerp (third x)) (/= (third x) 0))))
             (some #'partial-p (cdr x)))))

  (defun free-symbols (x fields)
    "the symbols X reads that are no field (FIELDS) and no constant: state
     no sample gives, such as the CPU a state reader takes"
    (let ((out nil))
      (labels ((walk (y)
                 (cond ((and (symbolp y) (not (keywordp y)) (not (member y '(t nil))) (not (member y fields))
                             (not (and (constantp y) (boundp y))))
                        (pushnew y out))
                       ((atom y))
                       ((member (car y) (append *synth-leaf-kinds* '(quote))))
                       (t (mapc #'walk (cdr y))))))
        (walk x))
      (nreverse out)))

  (defun unsampled (x fields)
    "why X has no value on the samples, or nil"
    (cond ((partial-p x) "it divides by a value: no value on every sample")
          ((free-symbols x fields)
           (let ((*print-pretty* nil)) (format nil "it reads ~{~S~^ ~}, which no sample gives" (free-symbols x fields))))
          (t nil)))

  (defun synth-start (spec samples leaves fields)
    "-> register values (vals) and immediates ((term . sig) ...)"
    (let ((vals nil) (imms nil) (memo (make-hash-table :test 'equal))
          (addrs (loop for s in (remove-if (lambda (y) (unsampled y fields)) (subterms spec))
                       when (and (symbolp (car s)) (member (symbol-name (car s)) '("X86-MEM" "MEM-READ") :test #'string=))
                         collect (third s))))
      (flet ((sig-of (x) (let ((fn (synth-fn x leaves fields))) (mapcar (lambda (s) (sample-eval fn s)) samples))))
        ;; immediates: static subterms, SPEC's own constants and a few others
        (dolist (x (append (remove-if (lambda (y) (or (not (static-p y)) (unsampled y fields))) (subterms spec))
                           (constants-of spec)
                           '(0 1 2 3 4 8 16 24 31 32 48 56 63 64)))
          (unless (or (assoc x imms :test #'equal) (and (consp x) (eq (car x) 'byte)))
            (let ((sig (sig-of x)))
              (when (every #'integerp sig) (push (cons x sig) imms)))))
        ;; register values: leaves, and every covered dynamic subterm
        (dolist (x (append (dynamic-leaves spec)
                           (remove-if (lambda (y) (or (static-p y) (unsampled y fields))) (subterms spec))))
          (unless (equal x spec)
            (multiple-value-bind (c plan) (let ((k (assoc x *synth-known* :test #'equal)))
                                            (if k (values (second k) (cddr k)) (cover x :i64 nil memo)))
              (when (and c (< c *synth-bound*))
                (let* ((raw (mapcar (lambda (s) (synth-plan-eval plan s leaves fields)) samples))
                       (sig (and (every #'integerp raw) (mapcar (lambda (v) (ldb (byte 64 0) v)) raw)))
                       (addr (and (member x addrs :test #'equal) t))
                       (old (find sig vals :key #'val-sig :test #'equal)))
                  (cond ((null sig))
                        ((null old) (push (make-val :cost c :plan plan :sig sig :addr addr) vals))
                        ((< c (val-cost old)) (setf (val-cost old) c (val-plan old) plan (val-addr old) (or addr (val-addr old))))
                        (addr (setf (val-addr old) t)))))))))
      (values (subseq (stable-sort vals #'< :key #'val-cost) 0 (min *synth-pool* (length vals))) imms)))

  (defun synth-plan-eval (plan s leaves fields)
    (cond ((eq (car plan) :leaf) (sample-eval (synth-fn (second plan) leaves fields) s))
          ((eq (car plan) :static)
           (if (sample-eval (synth-fn (second plan) leaves fields) s)
               (synth-plan-eval (third plan) s leaves fields)
               (synth-plan-eval (fourth plan) s leaves fields)))
          (t (let ((*synth-mem* (sample-mem s)))
               (apply (synth-tile-fn (synth-op-tile (second plan)))
                      (loop for k in (fourth plan) for c in (cddddr plan)
                            collect (operand-number k (synth-plan-eval c s leaves fields))))))))

  (defvar *synth-op-tiles* nil "(tiles . table): the tiles of *TILE-SOURCE* by name")

  (defun synth-op-tile (op)
    (let ((tiles (funcall *tile-source*)))
      (unless (eq (car *synth-op-tiles*) tiles)
        (let ((table (make-hash-table :test 'equal)))
          (dolist (tl (reverse tiles)) (setf (gethash (getf tl :op) table) tl))
          (setq *synth-op-tiles* (cons tiles table))))
      (gethash op (cdr *synth-op-tiles*))))

  (defun imm-fits (term kind) (funcall *leaf-p* term kind nil))

  (defun synth-enumerate (tiles vals imms samples target width bound)
    "-> candidate plans equal to TARGET (the spec's low WIDTH bits per
     sample), cheapest first, below BOUND"
    (let ((seen (make-hash-table :test 'equal)) (level1 nil) (found nil) (best bound)
          (mems (mapcar #'sample-mem samples)))
      (dolist (v vals) (setf (gethash (val-sig v) seen) v))
      (labels ((goal-p (sig) (loop for x in sig for y in target always (= (ldb (byte width 0) x) y)))
               (apply-tile (tile args)
                 ;; ARGS: per operand, a choice; -> the result's signature
                 (let ((fn (synth-tile-fn tile)) (cols (mapcar #'fifth args)))
                   (loop for m in mems
                         collect (let ((*synth-mem* m))
                                   (prog1 (ldb (byte 64 0) (apply fn (mapcar #'car cols)))
                                     (setq cols (mapcar #'cdr cols)))))))
               (rest-p (fn args)
                 ;; does TILE's FN on ARGS (choices) give the target on every
                 ;; sample after the first? Stops at the first that differs
                 (let ((cols (mapcar (lambda (a) (cdr (fifth a))) args)))
                   (loop for m in (cdr mems) for want in (cdr target)
                         always (let ((*synth-mem* m))
                                  (prog1 (= (ldb (byte width 0) (apply fn (mapcar #'car cols))) want)
                                    (setq cols (mapcar #'cdr cols)))))))
               (choice (k cost plan sig &optional loaded)
                 ;; (cost plan sig n1 nums loaded): NUMS the samples' values
                 ;; as an operand of kind K, N1 the first, which level 2 tests
                 ;; alone; LOADED for a constant loaded into a register
                 (let ((nums (mapcar (lambda (x) (operand-number k x)) sig)))
                   (list cost plan sig (first nums) nums loaded)))
               (choices (k p pool imm-ok)
                 ;; the operand choices for parameter P of kind K
                 (cond ((consp k)
                        (loop for (term . sig) in imms
                              when (and imm-ok (imm-fits term k)) collect (choice k 0 (list :leaf term) sig)))
                       ((eq p 'addr)
                        (loop for v in pool when (val-addr v) collect (choice k (val-cost v) (val-plan v) (val-sig v))))
                       (t (append (loop for v in pool collect (choice k (val-cost v) (val-plan v) (val-sig v)))
                                  (loop for (term . sig) in imms
                                        when (imm-fits term :i64)
                                          collect (choice k (funcall *leaf-cost* term :i64) (list :leaf term) sig t))))))
               (each (tile pools fn)
                 ;; every assignment of TILE's operands, the i-th from (nth i pools)
                 (let ((tc (funcall *tile-cost* (getf tile :op) :i64)))
                   ;; at most one operand a constant loaded into a register:
                   ;; two make a constant, which the immediates already offer,
                   ;; and wide forms (a compare and CMOVcc: four operands)
                   ;; would otherwise try every tuple of constants
                   (labels ((rec (ps acc cost loaded)
                              (cond ((>= cost best))
                                    ((> loaded 1))
                                    ((null ps) (funcall fn (reverse acc) cost))
                                    (t (dolist (c (car ps))
                                         (rec (cdr ps) (cons c acc) (+ cost (first c)) (if (sixth c) (1+ loaded) loaded)))))))
                     (rec pools nil tc 0))))
               (plan-of (tile args)
                 (list* :op (getf tile :op) :i64 (getf tile :okinds) (mapcar #'second args)))
               (note (tile args cost sig)
                 (when (goal-p sig)
                   (push (cons cost (plan-of tile args)) found)
                   (setq best (min best (1+ cost))))))
        ;; level 1: components over the starting values
        (dolist (tile tiles)
          (let ((pools (loop for p in (getf tile :params) for k in (getf tile :okinds)
                             collect (choices k p vals t))))
            (each tile pools
                  (lambda (args cost)
                    (let ((sig (apply-tile tile args)))
                      (note tile args cost sig)
                      (let ((old (gethash sig seen)))
                        (when (or (null old) (< cost (val-cost old)))
                          (let ((v (make-val :cost cost :plan (plan-of tile args) :sig sig)))
                            (setf (gethash sig seen) v)
                            (push v level1)))))))))
        ;; level 2: one more component, over at least one level-1 value. For
        ;; each tile, operand I a level-1 value and the others fixed, the
        ;; level-1 values are tried cheapest first until the bound; each is
        ;; tested on the first sample alone (most fail there): the tile's
        ;; function applied to the operands' first values (N1), the first
        ;; sample's memory bound; then on the others, one by one
        (let ((l1 (remove-if-not (lambda (v) (eq (gethash (val-sig v) seen) v)) level1))
              (goal (first target)) (*synth-mem* (first mems)))
          (setq l1 (subseq (stable-sort l1 #'< :key #'val-cost) 0 (min 400 (length l1))))
          (let ((l1c (mapcar (lambda (v) (choice :i64 (val-cost v) (val-plan v) (val-sig v))) l1))
                (hole (list 0 nil nil nil nil nil)))
            (labels ((combos (lists loaded)
                       ;; the cartesian product of LISTS of choices, LOADED
                       ;; constants in registers so far: ((cost choice...) ...)
                       (if (null lists)
                           (list (list 0))
                           (loop for c in (car lists)
                                 for n = (if (sixth c) (1+ loaded) loaded)
                                 when (<= n 1)
                                   nconc (loop for r in (combos (cdr lists) n)
                                               collect (list* (+ (first c) (car r)) c (cdr r)))))))
              (dolist (tile tiles)
                (let ((params (getf tile :params)) (kinds (getf tile :okinds)) (fn (synth-tile-fn tile))
                      (tc (funcall *tile-cost* (getf tile :op) :i64)))
                  (loop for i from 0 below (length params)
                        when (eq (nth i kinds) :i64)
                          do (dolist (o (combos (loop for p in params for k in kinds for j from 0
                                                      collect (if (= j i) (list hole) (choices k p vals t)))
                                                0))
                               (let* ((base (+ tc (car o))) (argl (mapcar #'fourth (cdr o))) (cell (nthcdr i argl)))
                                 (dolist (v l1c)
                                   (when (>= (+ base (first v)) best) (return))
                                   (setf (car cell) (fourth v))
                                   (when (= (ldb (byte width 0) (apply fn argl)) goal)
                                     (let ((args (loop for c in (cdr o) collect (if (eq c hole) v c))))
                                       (when (rest-p fn args)
                                         (note tile args (+ base (first v)) (apply-tile tile args)))))))))))))))
      (stable-sort found #'< :key #'car)))

  ;; the evaluator runs a C version of it (ctil's src/synth.c): the same candidates in the same order, the same
  ;; plans; the Lisp stays what the lowering compiles and what ECL runs
  #+ctil (%native-eval 'synth-enumerate)

  (defun synth-cover (spec width &key fields widths pins test prove)
    "-> cost and plan computing the low WIDTH bits of guest expression SPEC,
     proved by PROVE (a function plan -> (:proved) / (:refuted cex) / ...),
     or nil; nil too when SPEC has no value on the samples (UNSAMPLED) or
     is not an integer on them (a test, t or nil, is no register value). FIELDS: the field symbols SPEC may read,
     WIDTHS their widths, PINS fixed field values, TEST a function of the
     field values (in FIELDS order) that samples must satisfy"
    (let* ((leaves (dynamic-leaves spec))
           ;; the first sample, which level 2 tests alone, is a random
           ;; one: on an edge value (0, -1 ...) too many programs agree
           (samples (loop for k from (1- *synth-samples*) downto 0
                          for s = (random-sample leaves fields widths pins test k)
                          when s collect s))
           (tiles (synth-tiles spec))
           (cands 0) (refuted 0))
      (setq *synth-stats* nil)
      (when (and samples
                 (let ((why (or (unsampled spec fields)
                                (let* ((vs (mapcar (lambda (s) (sample-eval (synth-fn spec leaves fields) s)) samples))
                                       (i (position-if-not #'integerp vs)))
                                  (and i (let ((*print-pretty* nil))
                                           (format nil "its value on a sample is ~S, not an integer" (nth i vs))))))))
                   (when (and why (%getenv-safe "KIT_SYNTH_TRACE"))
                     (let ((*print-pretty* nil)) (format t "synth ~S: ~A~%" spec why)))
                   (null why)))
        (dotimes (iter *synth-iterations* nil)
          (multiple-value-bind (vals imms) (synth-start spec samples leaves fields)
            (when (%getenv-safe "KIT_SYNTH_TRACE")
              (let ((*print-pretty* nil))
                (format t "synth ~S: ~D tiles, ~D values, ~D immediates, ~D samples~%"
                        spec (length tiles) (length vals) (length imms) (length samples)) (finish-output)))
            (let* ((fn (synth-fn spec leaves fields))
                   (target (mapcar (lambda (s) (ldb (byte width 0) (sample-eval fn s))) samples))
                   (found (synth-enumerate tiles vals imms samples target width *synth-bound*))
                   (hole-found (when (and *synth-holes-enabled* (isel-superopt-enabled-p))
                                 (synth-holes-candidates spec leaves fields
                                                         (mapcar (lambda (v) (list (val-plan v) (val-cost v) (val-sig v))) vals)
                                                         target width *synth-bound*)))
                   (stoke-found (when (and *synth-stoke-enabled* (isel-superopt-enabled-p))
                                  (port-stoke-synth-candidates spec leaves fields
                                                               (mapcar #'sample-leaves samples)
                                                               target width *synth-bound*)))
                   (all-found (if (or hole-found stoke-found)
                                  (stable-sort (append found hole-found stoke-found) #'< :key #'car)
                                  found))
                   (cexes nil))
              ;; each counterexample becomes a sample at once: a candidate
              ;; that fails one is dropped without asking the prover
              (dolist (f all-found)
                (when (every (lambda (s) (= (ldb (byte width 0) (synth-plan-eval (cdr f) s leaves fields))
                                            (ldb (byte width 0) (sample-eval fn s))))
                             cexes)
                  (incf cands)
                  (let ((r (funcall prove (cdr f))))
                    (cond ((eq (car r) :proved)
                           (setq *synth-stats* (list cands refuted))
                           (return-from synth-cover (values (car f) (cdr f))))
                          ((eq (car r) :refuted)
                           (incf refuted)
                           (push (cex-sample (second r) leaves fields widths) cexes))))))
              (setq *synth-stats* (list cands refuted))
              (if cexes
                  (setq samples (append samples (reverse cexes)))
                  (return nil))))))))

  ;; ---- whole writes: covers, case splits, synthesised subterms ---------------------

  (defvar *synth-size* 14 "the largest expression (in nodes) enumeration is tried on")

  (defvar *synth-cache* nil
    "nil, or a table (expression width) -> (cost . plan) of what SYNTH-PLAN
     synthesised, shared by its calls while it is bound (an instruction's
     variants spell many values alike): a plan found there is proved again
     under the caller's assumptions before it is used")

  (defparameter *not-values* '(< > <= >= = /= and or not logbitp logtest zerop plusp minusp oddp evenp byte)
    "heads of tests, not values: never a starting value or a placeholder")

  (defun term-size (x) (if (consp x) (1+ (reduce #'+ (mapcar #'term-size (cdr x)))) 1))

  (defun splice-placeholders (plan known)
    "PLAN with each (:leaf (:synth k)) replaced by the plan synthesised for it"
    (cond ((null plan) nil)
          ((eq (car plan) :leaf)
           (let ((x (second plan)))
             (if (and (consp x) (eq (car x) :synth))
                 (splice-placeholders (cddr (nth (second x) known)) known)
                 plan)))
          ((eq (car plan) :static)
           (list :static (second plan) (splice-placeholders (third plan) known) (splice-placeholders (fourth plan) known)))
          (t (list* (first plan) (second plan) (third plan) (fourth plan)
                    (mapcar (lambda (p) (splice-placeholders p known)) (cddddr plan))))))

  (defun synth-plan (x width &key fields widths pins tests prove test-of
                                   (cover-fn (lambda (y) (cover y :i64 nil (make-hash-table :test 'equal)))))
    "-> cost and plan of the low WIDTH bits of X: COVER-FN's (by default the
     tree cover); a static choice split, each branch under its test; else
     the smallest values inside X that nothing covers synthesised first
     (SYNTH-COVER) and used as leaves, then X covered or synthesised whole.
     TESTS: the static tests that hold; PROVE a function (expr width plan
     tests) -> status (the guards are its business), TEST-OF a function
     (tests) -> the test samples' field values must pass (SYNTH-COVER's
     TEST); COVER-FN a function (expr) -> cost and plan of an :i64 operand,
     or nil, called with the cover's hooks"
    (let ((known nil))
      (labels ((with-known (fn)
                 ;; the cover's leaves include the synthesised subterms, as
                 ;; (:synth k): a register holding the term's low 64 bits, so
                 ;; the term itself when it is known to fit them
                 (let* ((leaf-p *leaf-p*) (leaf-cost *leaf-cost*) (plan-cost *plan-cost*) (uwidth-leaf *uwidth-leaf*)
                        (*leaf-p* (lambda (e kind leaves)
                                    (if (and (consp e) (eq (car e) :synth)) (eq kind :i64) (funcall leaf-p e kind leaves))))
                        (*leaf-cost* (lambda (e kind)
                                       (if (and (consp e) (eq (car e) :synth))
                                           (second (nth (second e) known))
                                           (funcall leaf-cost e kind))))
                        (*plan-cost* (and plan-cost
                                          (if known
                                              (lambda (plan &optional (kind :i64))
                                                (funcall plan-cost (splice-placeholders plan known) kind))
                                              plan-cost)))
                        (*uwidth-leaf* (lambda (e)
                                         (if (and (consp e) (eq (car e) :synth))
                                             (let ((w (uwidth (car (nth (second e) known))))) (and w (<= w 64) w))
                                             (and uwidth-leaf (funcall uwidth-leaf e))))))
                   (funcall fn)))
               (placeheld (y)
                 (let ((alist (loop for k in known for i from 0 collect (cons (car k) (list :synth i)))))
                   (sublis alist y :test #'equal)))
               (try-cover (y)
                 (with-known (lambda () (funcall cover-fn (placeheld y)))))
               (value-p (y) (and (consp y) (symbolp (car y)) (not (keywordp (car y)))
                                 (not (member (car y) *not-values*)) (not (static-p y))))
               (enumerate (y w tests)
                 (let ((hit (and *synth-cache* (gethash (list y w) *synth-cache*))))
                   (if (and hit (eq (car (funcall prove y w (cdr hit) tests)) :proved))
                       (values (car hit) (cdr hit))
                       (and (<= (term-size y) *synth-size*)
                            (multiple-value-bind (c plan)
                                (let ((*synth-known* known))
                                  (synth-cover y w :fields fields :widths widths :pins pins :test (funcall test-of tests)
                                                   :prove (lambda (plan) (funcall prove y w plan tests))))
                              (when (and c *synth-cache*)
                                (setf (gethash (list y w) *synth-cache*) (cons c plan)))
                              (values c plan))))))
               (solve (y w tests)
                 (multiple-value-bind (c plan) (try-cover y)
                   (cond
                     (c (values c (splice-placeholders plan known)))
                     ((and (consp y) (eq (car y) 'if) (= (length y) 4) (static-p (second y)))
                      (multiple-value-bind (ca pa) (solve (third y) w (cons (second y) tests))
                        (multiple-value-bind (cb pb) (solve (fourth y) w (cons `(not ,(second y)) tests))
                          (and (or ca cb) (values (max (or ca 0) (or cb 0)) (list :static (second y) pa pb))))))
                     (t
                      ;; the smallest uncovered values inside Y first
                      (let ((progress nil))
                        (dolist (s (stable-sort (remove-if-not #'value-p (subterms y)) #'< :key #'term-size))
                          (unless (or (equal s y) (assoc s known :test #'equal) (try-cover s))
                            (multiple-value-bind (cs ps) (enumerate s 64 tests)
                              ;; the plan computes s's low 64 bits: s where
                              ;; s fits, and (wrap 64 s) always
                              (when cs
                                (setq known (append known (list (list* s cs ps) (list* `(wrap 64 ,s) cs ps)))
                                      progress t)))))
                        (multiple-value-bind (c plan) (if progress (try-cover y) (values nil nil))
                          (if c
                              (values c (splice-placeholders plan known))
                              (enumerate y w tests)))))))))
        (solve x width tests)))))
