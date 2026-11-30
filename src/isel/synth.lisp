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
;;;;    the guest does not);
;;;;  - level 1 applies every component to the starting values; level 2
;;;;    applies one more to at least one level-1 value. Values equal on
;;;;    every sample are one (the cheapest is kept); nothing at or above the
;;;;    cost bound (the cheapest program found so far, else
;;;;    *SYNTH-BOUND*: what interpreting the instruction costs) is built;
;;;;  - a program equal to SPEC on every sample is a candidate. The pair's
;;;;    prover (PROVE-SAME with its operand model) decides: a proof ends the
;;;;    search, a counterexample becomes a sample and the search runs again.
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

  (defun dynamic-leaves (x)
    "the register and slot leaves of X"
    (let ((out nil))
      (labels ((walk (y)
                 (cond ((atom y))
                       ((member (car y) '(:reg :slot)) (pushnew y out :test #'equal))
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
                   (unless (member (car y) '(:reg :slot quote byte))
                     (mapc #'walk (cdr y))))))
        (walk x))
      out))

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
           (best (make-hash-table :test 'equal)))
      (dolist (tl (funcall *tile-source*))
        (let ((body (getf tl :body)) (op (getf tl :op)))
          (when (and (eq (getf tl :rkind) :i64)
                     (or compares (not (and (consp op) (eq (car op) :cc))))
                     (every (lambda (o) (or (member o ops) (string= (symbol-name o) "X86-MEM"))) (form-ops body))
                     (every (lambda (m) (member m widths)) (mem-widths body)))
            (let* ((key (list body (getf tl :okinds))) (old (gethash key best)))
              (when (or (null old) (< (funcall *tile-cost* op :i64) (funcall *tile-cost* (getf old :op) :i64)))
                (setf (gethash key best) tl))))))
      (let ((out nil)) (maphash (lambda (k v) (declare (ignore k)) (push v out)) best)
        (sort out (lambda (a b) (< (funcall *tile-cost* (getf a :op) :i64) (funcall *tile-cost* (getf b :op) :i64)))))))

  (defstruct (val (:conc-name val-)) cost plan sig addr)

  (defvar *synth-known* nil
    "((subterm cost . plan) ...): subterms already synthesised, starting values too")

  (defun synth-start (spec samples leaves fields)
    "-> register values (vals) and immediates ((term . sig) ...)"
    (let ((vals nil) (imms nil) (memo (make-hash-table :test 'equal))
          (addrs (loop for s in (subterms spec)
                       when (and (symbolp (car s)) (member (symbol-name (car s)) '("X86-MEM" "MEM-READ") :test #'string=))
                         collect (third s))))
      (flet ((sig-of (x) (let ((fn (synth-fn x leaves fields))) (mapcar (lambda (s) (sample-eval fn s)) samples))))
        ;; immediates: static subterms and a few constants
        (dolist (x (append (remove-if-not #'static-p (subterms spec)) '(0 1 2 3 4 8 16 24 31 32 48 56 63 64)))
          (unless (or (assoc x imms :test #'equal) (and (consp x) (eq (car x) 'byte)))
            (let ((sig (sig-of x)))
              (when (every #'integerp sig) (push (cons x sig) imms)))))
        ;; register values: leaves, and every covered dynamic subterm
        (dolist (x (append (dynamic-leaves spec) (remove-if #'static-p (subterms spec))))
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
      (values (subseq (sort vals #'< :key #'val-cost) 0 (min *synth-pool* (length vals))) imms)))

  (defun synth-plan-eval (plan s leaves fields)
    (cond ((eq (car plan) :leaf) (sample-eval (synth-fn (second plan) leaves fields) s))
          ((eq (car plan) :static)
           (if (sample-eval (synth-fn (second plan) leaves fields) s)
               (synth-plan-eval (third plan) s leaves fields)
               (synth-plan-eval (fourth plan) s leaves fields)))
          (t (let ((tile (find (second plan) (funcall *tile-source*) :key (lambda (x) (getf x :op)) :test #'equal)))
               (let ((*synth-mem* (sample-mem s)))
                 (apply (synth-tile-fn tile)
                        (loop for k in (fourth plan) for c in (cddddr plan)
                              collect (operand-number k (synth-plan-eval c s leaves fields)))))))))

  (defun imm-fits (term kind) (funcall *leaf-p* term kind nil))

  (defun synth-enumerate (tiles vals imms samples target width bound)
    "-> candidate plans equal to TARGET (the spec's low WIDTH bits per
     sample), cheapest first, below BOUND"
    (let ((seen (make-hash-table :test 'equal)) (level1 nil) (found nil) (best bound)
          (mems (mapcar #'sample-mem samples)))
      (dolist (v vals) (setf (gethash (val-sig v) seen) v))
      (labels ((goal-p (sig) (loop for x in sig for y in target always (= (ldb (byte width 0) x) y)))
               (apply-tile (tile args)
                 ;; ARGS: per operand, (cost plan sig); -> the result's signature
                 (let ((fn (synth-tile-fn tile)))
                   (loop for i from 0 below (length samples)
                         for m in mems
                         collect (let ((*synth-mem* m))
                                   (ldb (byte 64 0)
                                        (apply fn (loop for a in args for k in (getf tile :okinds)
                                                        collect (operand-number k (nth i (third a))))))))))
               (choices (tile k p pool imm-ok)
                 ;; the operand choices for parameter P of kind K: (cost plan sig)
                 (cond ((consp k)
                        (loop for (term . sig) in imms
                              when (and imm-ok (imm-fits term k)) collect (list 0 (list :leaf term) sig)))
                       ((eq p 'addr)
                        (loop for v in pool when (val-addr v) collect (list (val-cost v) (val-plan v) (val-sig v))))
                       (t (append (loop for v in pool collect (list (val-cost v) (val-plan v) (val-sig v)))
                                  (loop for (term . sig) in imms
                                        when (imm-fits term :i64)
                                          collect (list (funcall *leaf-cost* term :i64) (list :leaf term) sig))))))
               (each (tile pools fn)
                 ;; every assignment of TILE's operands, the i-th from (nth i pools)
                 (let ((tc (funcall *tile-cost* (getf tile :op) :i64)))
                   (labels ((rec (ps acc cost)
                              (cond ((>= cost best))
                                    ((null ps) (funcall fn (reverse acc) cost))
                                    (t (dolist (c (car ps)) (rec (cdr ps) (cons c acc) (+ cost (first c))))))))
                     (rec pools nil tc))))
               (plan-of (tile args)
                 (list* :op (getf tile :op) :i64 (getf tile :okinds) (mapcar #'second args)))
               (note (tile args cost sig)
                 (when (goal-p sig)
                   (push (cons cost (plan-of tile args)) found)
                   (setq best (min best (1+ cost))))))
        ;; level 1: components over the starting values
        (dolist (tile tiles)
          (let ((pools (loop for p in (getf tile :params) for k in (getf tile :okinds)
                             collect (choices tile k p vals t))))
            (each tile pools
                  (lambda (args cost)
                    (let ((sig (apply-tile tile args)))
                      (note tile args cost sig)
                      (let ((old (gethash sig seen)))
                        (when (or (null old) (< cost (val-cost old)))
                          (let ((v (make-val :cost cost :plan (plan-of tile args) :sig sig)))
                            (setf (gethash sig seen) v)
                            (push v level1)))))))))
        ;; level 2: one more component, over at least one level-1 value
        (let ((l1 (remove-if-not (lambda (v) (eq (gethash (val-sig v) seen) v)) level1)))
          (setq l1 (subseq (sort l1 #'< :key #'val-cost) 0 (min 400 (length l1))))
          (dolist (tile tiles)
            (let ((params (getf tile :params)) (kinds (getf tile :okinds)))
              (loop for i from 0 below (length params)
                    when (eq (nth i kinds) :i64)
                      do (let ((pools (loop for p in params for k in kinds for j from 0
                                            collect (if (= j i)
                                                        (loop for v in l1 collect (list (val-cost v) (val-plan v) (val-sig v)))
                                                        (choices tile k p vals t)))))
                           (each tile pools
                                 (lambda (args cost)
                                   ;; the first sample first: most fail there
                                   (let ((fn (synth-tile-fn tile)))
                                     (when (= (ldb (byte width 0)
                                                   (let ((*synth-mem* (first mems)))
                                                     (apply fn (loop for a in args for k in kinds
                                                                     collect (operand-number k (first (third a)))))))
                                              (first target))
                                       (note tile args cost (apply-tile tile args))))))))))))
      (sort found #'< :key #'car)))

  (defun synth-cover (spec width &key fields widths pins test prove)
    "-> cost and plan computing the low WIDTH bits of guest expression SPEC,
     proved by PROVE (a function plan -> (:proved) / (:refuted cex) / ...),
     or nil. FIELDS: the field symbols SPEC may read, WIDTHS their widths,
     PINS fixed field values, TEST a function of the field values (in
     FIELDS order) that samples must satisfy"
    (let* ((leaves (dynamic-leaves spec))
           (samples (loop for k from 0 below *synth-samples*
                          for s = (random-sample leaves fields widths pins test k)
                          when s collect s))
           (tiles (synth-tiles spec))
           (cands 0) (refuted 0))
      (setq *synth-stats* nil)
      (when samples
        (dotimes (iter *synth-iterations* nil)
          (multiple-value-bind (vals imms) (synth-start spec samples leaves fields)
            (when (%getenv-safe "KIT_SYNTH_TRACE")
              (let ((*print-pretty* nil))
                (format t "synth ~S: ~D tiles, ~D values, ~D immediates, ~D samples~%"
                        spec (length tiles) (length vals) (length imms) (length samples)) (finish-output)))
            (let* ((fn (synth-fn spec leaves fields))
                   (target (mapcar (lambda (s) (ldb (byte width 0) (sample-eval fn s))) samples))
                   (found (synth-enumerate tiles vals imms samples target width *synth-bound*))
                   (cex nil))
              (dolist (f found)
                (incf cands)
                (let ((r (funcall prove (cdr f))))
                  (cond ((eq (car r) :proved)
                         (setq *synth-stats* (list cands refuted))
                         (return-from synth-cover (values (car f) (cdr f))))
                        ((eq (car r) :refuted)
                         (incf refuted)
                         (unless cex (setq cex (second r)))))))
              (setq *synth-stats* (list cands refuted))
              (if cex
                  (setq samples (append samples (list (cex-sample cex leaves fields widths))))
                  (return nil))))))))

  ;; ---- whole writes: covers, case splits, synthesised subterms ---------------------

  (defvar *synth-size* 14 "the largest expression (in nodes) enumeration is tried on")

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

  (defun synth-plan (x width &key fields widths pins tests prove test-of)
    "-> cost and plan of the low WIDTH bits of X: the tree cover; a static
     choice split, each branch under its test; else the smallest values
     inside X that nothing covers synthesised first (SYNTH-COVER) and used
     as leaves, then X covered or synthesised whole. TESTS: the static tests
     that hold; PROVE a function (expr width plan tests) -> status (the
     guards are its business), TEST-OF a function (tests) -> the test
     samples' field values must pass (SYNTH-COVER's TEST)"
    (let ((known nil))
      (labels ((with-known (fn)
                 ;; the cover's leaves include the synthesised subterms, as (:synth k)
                 (let* ((leaf-p *leaf-p*) (leaf-cost *leaf-cost*)
                        (*leaf-p* (lambda (e kind leaves)
                                    (if (and (consp e) (eq (car e) :synth)) (eq kind :i64) (funcall leaf-p e kind leaves))))
                        (*leaf-cost* (lambda (e kind)
                                       (if (and (consp e) (eq (car e) :synth))
                                           (second (nth (second e) known))
                                           (funcall leaf-cost e kind)))))
                   (funcall fn)))
               (placeheld (y)
                 (let ((alist (loop for k in known for i from 0 collect (cons (car k) (list :synth i)))))
                   (sublis alist y :test #'equal)))
               (try-cover (y)
                 (with-known (lambda () (cover (placeheld y) :i64 nil (make-hash-table :test 'equal)))))
               (value-p (y) (and (consp y) (symbolp (car y)) (not (keywordp (car y)))
                                 (not (member (car y) *not-values*)) (not (static-p y))))
               (enumerate (y w tests)
                 (and (<= (term-size y) *synth-size*)
                      (let ((*synth-known* known))
                        (synth-cover y w :fields fields :widths widths :pins pins :test (funcall test-of tests)
                                         :prove (lambda (plan) (funcall prove y w plan tests))))))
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
                        (dolist (s (sort (remove-if-not #'value-p (subterms y)) #'< :key #'term-size))
                          (unless (or (equal s y) (assoc s known :test #'equal) (try-cover s))
                            (multiple-value-bind (cs ps) (enumerate s 64 tests)
                              (when cs
                                (setq known (append known (list (list* s cs ps))) progress t)))))
                        (multiple-value-bind (c plan) (if progress (try-cover y) (values nil nil))
                          (if c
                              (values c (splice-placeholders plan known))
                              (enumerate y w tests)))))))))
        (solve x width tests)))))
