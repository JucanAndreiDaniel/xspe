;;;; egraph.lisp - equality saturation over the core primitives, and tiling over its classes.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Method: e-graphs and equality saturation [TATE09] [EGG21] (the op index,
;;;; the parent lists and the deferred, worklist rebuild are egg's), after
;;;; ucas 7677671a src/egraph.c; tiling as costed tree tiling [BURS88]
;;;; [AGT89], each class's best tile chosen over its members (docs/refs.md,
;;;; docs/meta.md).
;;;;
;;;; An e-graph holds an expression as classes of equal terms. An e-node is
;;;; an operation on classes, (op class...), or a leaf kept whole, (:leaf
;;;; x): an integer, a field, a guest register (:reg r), a state slot. Axioms
;;;; (DEFAXIOM, and every DEFREWRITE of tile.lisp) are applied to every
;;;; match: the other side is added and its class merged with the matched
;;;; one. After a round the classes are closed under congruence (two nodes
;;;; with the same operation on the same classes are one class), repairing
;;;; only the parents of the classes merged in that round. Saturation stops
;;;; when a round adds nothing, or at the node or round limit.
;;;;
;;;; Speed (ctil's evaluator costs about 1 us per primitive operation):
;;;;  - an index from each operation to the classes that have a node of it,
;;;;    so an axiom is matched only where its left side's operation is;
;;;;  - each class's parents (the nodes that use it), so a merge repairs
;;;;    only them;
;;;;  - a cap on the matches of one axiom in a round (*EG-MATCHES*), which
;;;;    keeps commutativity and associativity from flooding the graph.
;;;;
;;;; Three analyses ride along, as in egg:
;;;;  - a class's constant value, when a node of it folds (constant
;;;;    folding: the class gets the integer leaf);
;;;;  - "static": the class's value depends on instruction fields and
;;;;    constants only, so a translator computes it when it translates (an
;;;;    immediate, a mask);
;;;;  - an unsigned width bound (UWIDTH of match.lisp, per class): (wrap w c)
;;;;    is c when c is known to fit w bits.
;;;;
;;;; EG-COVER tiles a class: the cheapest of the tiles matching any of its
;;;; members (the tiles' bodies matched against the graph), a leaf, or a
;;;; static choice, with the hooks of the tree cover (tile.lisp): leaves,
;;;; operand targets, the unify hook for immediates' views. So a covering
;;;; whose guest spelling differs from the host's is found when the axioms
;;;; connect the two.
;;;;
;;;; Nothing here must be right for results to be right: whatever the
;;;; search extracts is proved by prove.lisp before it is used. Axioms only
;;;; steer, so a wrong axiom costs search time, never correctness.
;;;; tests/isel/egraph.lisp proves each axiom by SAT for any 72-bit signed
;;;; operands, its widths at 8, 16, 32 and 64; tile.lisp's carry-out-compare
;;;; holds only for operands of its width, which the saturation does not
;;;; check when it applies it.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(defaxiom eg-new eg-add eg-union eg-rebuild eg-saturate eg-find eg-classes eg-term
            eg-static-p eg-const eg-stats eg-cover eg-seed *axioms* *eg-matches*))

  ;; ---- axioms ------------------------------------------------------------------

  (defvar *axioms* nil "((name vars lhs rhs when-fn) ...): equalities for saturation")

  (defmacro defaxiom (name vars lhs rhs &key when both)
    "LHS = RHS for every value of VARS where WHEN (a test over the VARS that
     are constants, others nil) holds; BOTH: also used right to left"
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (setq *axioms*
             (append (remove-if (lambda (a) (member (first a) '(,name ,(intern (format nil "~A<" name)))))
                                *axioms*)
                     (list (list ',name ',vars ',lhs ',rhs
                                 ,(and when `(lambda ,vars (declare (ignorable ,@vars)) ,when))))
                     ,(and both
                           `(list (list ',(intern (format nil "~A<" name)) ',vars ',rhs ',lhs
                                        ,(and when `(lambda ,vars (declare (ignorable ,@vars)) ,when)))))))
       ',name))

  ;; ---- the graph --------------------------------------------------------------

  (defstruct (egraph (:conc-name eg-))
    (memo (make-hash-table :test 'equal))   ; canonical node -> class
    (parent (make-hash-table))              ; class -> class (union-find)
    (nodes (make-hash-table))               ; root class -> its nodes
    (uses (make-hash-table))                ; root class -> ((node . class) ...) that use it
    (ops (make-hash-table :test 'equal))    ; operation -> classes with a node of it
    (konst (make-hash-table))               ; root class -> integer
    (static (make-hash-table))              ; root class -> t
    (uw (make-hash-table))                  ; root class -> unsigned width bound
    (dirty nil)                             ; classes merged since the last rebuild
    (terms (make-hash-table))               ; root class -> (size . term), after a rebuild
    (next 0)
    (count 0)                               ; nodes added
    (fields nil)                            ; alist: field symbol -> width
    (reg-width 64))

  (defun eg-new (&key fields (reg-width 64))
    (make-egraph :fields fields :reg-width reg-width))

  (defun eg-find (g c)
    (let ((p (gethash c (eg-parent g))))
      (if (or (null p) (= p c)) c
          (let ((r (eg-find g p))) (setf (gethash c (eg-parent g)) r) r))))

  (defun eg-canon (g node)
    (if (eq (car node) :leaf) node (cons (car node) (mapcar (lambda (c) (eg-find g c)) (cdr node)))))

  (defun eg-classes (g)
    "the root classes"
    (let ((out nil))
      (maphash (lambda (k v) (declare (ignore v)) (push k out)) (eg-nodes g))
      out))

  (defun eg-class-nodes (g c) (gethash (eg-find g c) (eg-nodes g)))
  (defun eg-const (g c) (gethash (eg-find g c) (eg-konst g)))
  (defun eg-static-p (g c) (gethash (eg-find g c) (eg-static g)))
  (defun eg-uwidth (g c) (gethash (eg-find g c) (eg-uw g)))

  (defun leaf-static-p (g x)
    (or (integerp x) (and (symbolp x) (or (assoc x (eg-fields g)) (static-p x)))))

  (defun eg-node-static-p (g node)
    (if (eq (car node) :leaf)
        (leaf-static-p g (cdr node))
        (and (not (member (car node) *never-static*)) (not (member (car node) *pure-fns*))
             (every (lambda (a) (eg-static-p g a)) (cdr node)))))

  (defun eg-add-node (g node)
    (let* ((node (eg-canon g node)) (hit (gethash node (eg-memo g))))
      (if hit
          (eg-find g hit)
          (let ((c (eg-next g)))
            (incf (eg-next g))
            (incf (eg-count g))
            (setf (gethash node (eg-memo g)) c
                  (gethash c (eg-parent g)) c
                  (gethash c (eg-nodes g)) (list node))
            (push c (gethash (car node) (eg-ops g)))
            (unless (eq (car node) :leaf)
              (dolist (a (cdr node)) (push (cons node c) (gethash a (eg-uses g)))))
            (eg-analyse-node g c node)
            c))))

  (defun eg-add (g x)
    "the class of term X; (:class c) in X is class c"
    (cond ((and (consp x) (eq (car x) :class)) (eg-find g (second x)))
          ((or (atom x) (keywordp (car x)) (eq (car x) 'quote) (not (symbolp (car x))))
           (eg-add-node g (cons :leaf x)))
          (t (eg-add-node g (cons (car x) (mapcar (lambda (y) (eg-add g y)) (cdr x)))))))

  (defun eg-union (g a b)
    "merge the classes of A and B; -> t when they were apart"
    (let ((a (eg-find g a)) (b (eg-find g b)))
      (unless (= a b)
        (when (< b a) (rotatef a b))         ; the older class stays the root
        (setf (gethash b (eg-parent g)) a
              (gethash a (eg-nodes g)) (append (gethash a (eg-nodes g)) (gethash b (eg-nodes g)))
              (gethash a (eg-uses g)) (append (gethash a (eg-uses g)) (gethash b (eg-uses g))))
        (remhash b (eg-nodes g))
        (remhash b (eg-uses g))
        (push a (eg-dirty g))
        (let ((ka (gethash a (eg-konst g))) (kb (gethash b (eg-konst g))))
          (when (and kb (not ka)) (setf (gethash a (eg-konst g)) kb)))
        (when (gethash b (eg-static g)) (setf (gethash a (eg-static g)) t))
        (let ((wa (gethash a (eg-uw g))) (wb (gethash b (eg-uw g))))
          (when (and wb (or (null wa) (< wb wa))) (setf (gethash a (eg-uw g)) wb)))
        t)))

  (defun eg-rebuild (g)
    "close the classes under congruence, repairing the users of the classes
     merged since the last rebuild (egg's rebuild); then each class's
     smallest term"
    (loop while (eg-dirty g)
          do (let ((todo (remove-duplicates (mapcar (lambda (c) (eg-find g c)) (eg-dirty g)))))
               (setf (eg-dirty g) nil)
               (dolist (c todo)
                 (let ((c (eg-find g c)) (seen nil))
                   (dolist (u (gethash c (eg-uses g)))
                     (let* ((n (car u)) (cn (eg-canon g n)) (pc (eg-find g (cdr u))))
                       (remhash n (eg-memo g))
                       (let ((other (gethash cn (eg-memo g))))
                         (when (and other (/= (eg-find g other) pc))
                           (eg-union g other pc)))
                       (setf (gethash cn (eg-memo g)) (eg-find g pc))
                       (unless (find cn seen :key #'car :test #'equal)
                         (push (cons cn (eg-find g pc)) seen))))
                   (setf (gethash (eg-find g c) (eg-uses g)) seen)))))
    ;; canonical, distinct node lists; analyses again on the merged classes
    (dolist (c (eg-classes g))
      (let ((ns (remove-duplicates (mapcar (lambda (n) (eg-canon g n)) (gethash c (eg-nodes g))) :test #'equal)))
        (setf (gethash c (eg-nodes g)) ns)
        (dolist (n ns) (eg-analyse-node g c n))))
    (eg-best-terms g)
    g)

  ;; ---- analyses ------------------------------------------------------------------

  (defparameter *foldable* '(+ - * logand logior logxor lognot ash 1+ 1- min max abs integer-length logcount))

  (defparameter *foldable-core* '("WRAP" "SEXT" "BSWAP" "ROTL" "ROTR" "CLZ" "CTZ" "POPCNT")
    "core forms folded by evaluating them (their arguments all constants)")

  (defun node-uwidth (g node)
    (let ((op (car node)) (args (cdr node)))
      (flet ((uw (c) (eg-uwidth g c))
             (k (c) (eg-const g c)))
        (cond ((eq op :leaf)
               (let ((x args))
                 (cond ((and (integerp x) (>= x 0)) (integer-length x))
                       ((and (consp x) (eq (car x) :reg)) (eg-reg-width g))
                       ((and (symbolp x) (assoc x (eg-fields g))) (cdr (assoc x (eg-fields g))))
                       (*uwidth-leaf* (funcall *uwidth-leaf* x))
                       (t nil))))
              ((and (member (symbol-name op) '("WRAP" "BSWAP" "MEM-READ" "X86-MEM" "CLZ" "POPCNT") :test #'string=)
                    (k (first args)) (>= (k (first args)) 0))
               (let ((n (k (first args))))
                 (if (member (symbol-name op) '("CLZ" "POPCNT") :test #'string=) (integer-length n) n)))
              ((eq op 'ldb)
               (loop for n in (eg-class-nodes g (first args))
                     when (and (eq (car n) 'byte) (k (second n)))
                       return (k (second n))))
              ((string= (symbol-name op) "B2I") 1)
              ((eq op 'logand) (let ((ws (remove nil (mapcar #'uw args)))) (and ws (reduce #'min ws))))
              ((member op '(logior logxor))
               (let ((ws (mapcar #'uw args))) (and (every #'identity ws) (reduce #'max ws))))
              ((and (eq op 'ash) (k (second args)) (uw (first args)))
               (max 0 (+ (uw (first args)) (k (second args)))))
              (t nil)))))

  (defun eg-analyse-node (g c node)
    (let ((args (cdr node)))
      (when (eg-node-static-p g node) (setf (gethash c (eg-static g)) t))
      (cond ((and (eq (car node) :leaf) (integerp args)) (setf (gethash c (eg-konst g)) args))
            ((and (not (eq (car node) :leaf)) (not (gethash c (eg-konst g)))
                  (or (member (car node) *foldable*)
                      (member (symbol-name (car node)) *foldable-core* :test #'string=))
                  (every (lambda (a) (eg-const g a)) args))
             (let ((v (catch 'fold (eval-fold (car node) (mapcar (lambda (a) (eg-const g a)) args)))))
               (when (integerp v) (setf (gethash c (eg-konst g)) v)))))
      (let ((w (node-uwidth g node)) (old (gethash c (eg-uw g))))
        (when (and w (or (null old) (< w old))) (setf (gethash c (eg-uw g)) w)))))

  (defun eval-fold (op vals)
    (cond ((and (eq op 'ash) (> (abs (second vals)) 1024)) (throw 'fold nil))
          ;; a width out of range: not folded (a wrap of 2^64 bits would not end)
          ((and (member (symbol-name op) *foldable-core* :test #'string=) (not (<= 1 (first vals) 1024)))
           (throw 'fold nil))
          ((macro-function op) (eval (cons op vals)))
          (t (apply (symbol-function op) vals))))

  ;; ---- matching -------------------------------------------------------------------

  (defun ematch (g pat c vars b)
    "bindings (alists var -> class) under which PAT matches class C"
    (cond ((member pat vars)
           (let ((x (assoc pat b)))
             (cond ((null x) (list (acons pat (eg-find g c) b)))
                   ((and (integerp (cdr x)) (= (eg-find g (cdr x)) (eg-find g c))) (list b))
                   (t nil))))
          ((integerp pat) (if (eql (eg-const g c) pat) (list b) nil))
          ((or (atom pat) (keywordp (car pat)))
           (if (member (cons :leaf pat) (eg-class-nodes g c) :test #'equal) (list b) nil))
          (t
           (let ((out nil))
             (dolist (n (eg-class-nodes g c) out)
               (when (and (eq (car n) (car pat)) (= (length n) (length pat)))
                 (let ((bs (list b)))
                   (loop for p in (cdr pat) for a in (cdr n)
                         while bs
                         do (setq bs (mapcan (lambda (bb) (ematch g p a vars bb)) bs)))
                   (setq out (append bs out)))))))))

  (defun eg-op-classes (g op)
    "the root classes with a node of operation OP"
    (remove-duplicates (mapcar (lambda (c) (eg-find g c)) (gethash op (eg-ops g)))))

  (defun instantiate (rhs b)
    "RHS with each variable as its class"
    (cond ((assoc rhs b) (list :class (cdr (assoc rhs b))))
          ((atom rhs) rhs)
          ((eq (car rhs) 'quote) rhs)
          (t (cons (car rhs) (mapcar (lambda (x) (instantiate x b)) (cdr rhs))))))

  (defun rewrite-axioms ()
    "the DEFREWRITE identities of tile.lisp, as axioms (left to right)"
    (mapcar (lambda (r) (list (first r) (second r) (third r) (fourth r) nil)) *rewrites*))

  (defvar *eg-matches* 300 "matches of one axiom applied per round (ucas egraph.c's EG_MATCHES)")

  (defun eg-saturate (g &key (rounds 5) (limit 1500) (axioms (append *axioms* (rewrite-axioms))))
    "apply AXIOMS to every match until nothing changes, ROUNDS pass or the
     graph has LIMIT nodes; -> the number of rounds run"
    (eg-rebuild g)
    (dotimes (round rounds rounds)
      (let ((todo nil))
        (dolist (ax axioms)
          (destructuring-bind (name vars lhs rhs when) ax
            (declare (ignore name))
            (let ((n 0))
              (dolist (c (if (and (consp lhs) (not (keywordp (car lhs)))) (eg-op-classes g (car lhs)) (eg-classes g)))
                (when (< n *eg-matches*)
                  (dolist (b (ematch g lhs c vars nil))
                    (when (and (< n *eg-matches*)
                               (or (null when)
                                   (apply when (mapcar (lambda (v) (let ((x (assoc v b))) (and x (eg-const g (cdr x))))) vars))))
                      (incf n)
                      (push (cons c (instantiate rhs b)) todo))))))))
        ;; (wrap w c) is c when c fits w bits; a constant class has its leaf
        (dolist (c (eg-op-classes g 'wrap))
          (dolist (n (eg-class-nodes g c))
            (when (and (eq (car n) 'wrap) (eg-const g (second n)))
              (let ((w (eg-uwidth g (third n))))
                (when (and w (<= w (eg-const g (second n))))
                  (push (cons c (list :class (third n))) todo))))))
        (dolist (c (eg-classes g))
          (let ((k (eg-const g c)))
            (when (and k (not (member (cons :leaf k) (eg-class-nodes g c) :test #'equal)))
              (push (cons c k) todo))))
        (let ((changed nil))
          (dolist (td (nreverse todo))
            (when (< (eg-count g) limit)
              (when (eg-union g (car td) (eg-add g (cdr td))) (setq changed t))))
          (eg-rebuild g)
          (unless changed (return (1+ round)))))))

  ;; ---- extraction --------------------------------------------------------------------

  (defun eg-best-terms (g)
    "each class's smallest term (a static class's from static nodes only, so
     that it is computed when an instruction is translated), into EG-TERMS"
    (let ((best (make-hash-table)) (changed t) (classes (eg-classes g)))
      (loop while changed
            do (setq changed nil)
               (dolist (c classes)
                 (let ((st (eg-static-p g c)))
                   (dolist (n (gethash c (eg-nodes g)))
                     (when (or (not st) (eg-node-static-p g n))
                       (let ((s (if (eq (car n) :leaf)
                                    (cons 1 (cdr n))
                                    (let ((kids (mapcar (lambda (a) (gethash (eg-find g a) best)) (cdr n))))
                                      (and (every #'identity kids)
                                           (cons (1+ (reduce #'+ (mapcar #'car kids)))
                                                 (cons (car n) (mapcar #'cdr kids))))))))
                         (when (and s (let ((old (gethash c best))) (or (null old) (< (car s) (car old)))))
                           (setf (gethash c best) s changed t))))))))
      (setf (eg-terms g) best)))

  (defun eg-term (g c)
    "the smallest term of class C (a class added since the last rebuild: its
     first node's)"
    (let ((hit (gethash (eg-find g c) (eg-terms g))))
      (if hit
          (cdr hit)
          (let ((n (first (eg-class-nodes g c))))
            (if (eq (car n) :leaf) (cdr n) (cons (car n) (mapcar (lambda (a) (eg-term g a)) (cdr n))))))))

  (defun eg-stats (g) (list (length (eg-classes g)) (eg-count g)))

  ;; ---- seeding: the pair's spellings ---------------------------------------------------

  (defun eg-seed (g kind &key (passes 3))
    "add the pair's other spellings of each node (*ALTERNATIVES*, the
     rewrites with explicit conditions, SIMP's normal form) to its class:
     recognisers seed the graph, the tiling chooses. Nodes the seeding adds
     are seeded in the next pass, up to PASSES"
    (let ((done (make-hash-table :test 'equal)))
      (dotimes (pass passes)
        (let ((new nil))
          (dolist (c (eg-classes g))
            (dolist (n (eg-class-nodes g c))
              (unless (or (eq (car n) :leaf) (gethash n done))
                (setf (gethash n done) t)
                (let ((term (cons (car n) (mapcar (lambda (a) (eg-term g a)) (cdr n)))))
                  (dolist (r (append (list (simp term))
                                     (and *alternatives* (funcall *alternatives* term kind))
                                     (mapcar (lambda (r) (simp (explicit-conditions r))) (rewrites-of term))))
                    (unless (equal r term)
                      (when (eg-union g c (eg-add g r)) (setq new t))))))))
          (eg-rebuild g)
          (unless new (return g))))
      g))

  ;; ---- tiling over classes ----------------------------------------------------------------

  (defvar *eg-tile-index* nil "(tiles . table): tiles by the operation of their body's root")

  (defun eg-tiles-for (op)
    (let ((tiles (funcall *tile-source*)))
      (unless (eq (car *eg-tile-index*) tiles)
        (let ((table (make-hash-table :test 'equal)) (any nil))
          (dolist (tl (reverse tiles))
            (let ((b (getf tl :body)))
              (if (and (consp b) (symbolp (car b)))
                  (push tl (gethash (car b) table))
                  (push tl any))))
          (setq *eg-tile-index* (list tiles table any))))
      (gethash op (second *eg-tile-index*))))

  (defun tmatch (g pat c vars b)
    "as EMATCH, a variable bound to a class or to (:term x); a view of a
     variable that does not match as written is the unify hook's (an
     immediate's view, read on the class's static term)"
    (cond ((member pat vars)
           (let ((x (assoc pat b)))
             (cond ((null x) (list (acons pat (eg-find g c) b)))
                   ((and (integerp (cdr x)) (= (eg-find g (cdr x)) (eg-find g c))) (list b))
                   (t nil))))
          ((integerp pat) (if (eql (eg-const g c) pat) (list b) nil))
          ((or (atom pat) (keywordp (car pat)))
           (if (member (cons :leaf pat) (eg-class-nodes g c) :test #'equal) (list b) nil))
          (t
           (let ((out nil))
             (dolist (n (eg-class-nodes g c))
               (when (and (eq (car n) (car pat)) (= (length n) (length pat)))
                 (let ((bs (list b)))
                   (loop for p in (cdr pat) for a in (cdr n)
                         while bs
                         do (setq bs (mapcan (lambda (bb) (tmatch g p a vars bb)) bs)))
                   (setq out (append bs out)))))
             (when (and (null out) *unify-hook* (eg-static-p g c))
               (let* ((tb (mapcar (lambda (x) (cons (car x) (if (integerp (cdr x)) (eg-term g (cdr x)) (second (cdr x))))) b))
                      (h (funcall *unify-hook* pat (eg-term g c) vars tb)))
                 (unless (member h '(:none :fail))
                   (let ((new (find-if-not (lambda (x) (assoc (car x) b)) h)))
                     (when new (push (acons (car new) (list :term (cdr new)) b) out))))))
             out))))

  (defun eg-cover (g c kind memo)
    "-> cost and plan of the cheapest cover of class C as an operand of
     KIND: over every member of the class, the tiles whose body matches it,
     with the hooks of COVER (tile.lisp). Plans as COVER's"
    (let* ((c (eg-find g c)) (key (list c kind)))
      (multiple-value-bind (hit found) (gethash key memo)
        (when found (return-from eg-cover (values (car hit) (cdr hit)))))
      (setf (gethash key memo) (cons nil nil)) ; cycle guard
      (let ((best nil) (best-plan nil) (term (eg-term g c)))
        ;; leaves: the class's static term, or a leaf member
        (dolist (x (cons term (loop for n in (eg-class-nodes g c) when (eq (car n) :leaf) collect (cdr n))))
          (when (funcall *leaf-p* x kind nil)
            (let* ((lp (list :leaf x))
                   (lc (if *plan-cost*
                           (funcall *plan-cost* lp kind)
                           (if *leaf-cost* (funcall *leaf-cost* x kind) 0))))
              (when (or (null best) (< lc best)) (setq best lc best-plan lp)))))
        (when (and (consp kind) (null best))
          (return-from eg-cover (values nil nil)))
        ;; a choice made when the instruction is translated
        (when (null best)
          (dolist (n (eg-class-nodes g c))
            (when (and (eq (car n) 'if) (= (length n) 4) (eg-static-p g (second n)))
              (multiple-value-bind (ca pa) (eg-cover g (third n) kind memo)
                (multiple-value-bind (cb pb) (eg-cover g (fourth n) kind memo)
                  (let ((cost (and (or ca cb) (max (or ca 0) (or cb 0)))))
                    (when (and cost (or (null best) (< cost best)))
                      (setq best cost best-plan (list :static (eg-term g (second n)) pa pb)))))))))
        (unless (eql best 0)
          (dolist (op (remove-duplicates (mapcar #'car (eg-class-nodes g c))))
            (dolist (tile (eg-tiles-for op))
              (when (equal (getf tile :rkind) kind)
                (let ((tc (funcall *tile-cost* (getf tile :op) (getf tile :rkind))))
                  (when (or *plan-cost* (null best) (< tc best))
                    (dolist (b (tmatch g (getf tile :body) c (getf tile :params) nil))
                      (let ((total tc) (plans nil) (ok t))
                        (loop for p in (getf tile :params) for k in (getf tile :okinds)
                              while (and ok (or *plan-cost* (null best) (< total best)))
                              do (let* ((x (cdr (assoc p b)))
                                        (sub (cond ((null x) nil) ((integerp x) (eg-term g x)) (t (second x))))
                                        (target (and x (if *bind-target* (funcall *bind-target* tile p k sub) sub))))
                                   (if (or (null x) (eq target :reject))
                                       (setq ok nil)
                                       (multiple-value-bind (cost plan)
                                           (if (and (integerp x) (equal target sub))
                                               (eg-cover g x k memo)
                                               (eg-cover g (eg-add g target) k memo))
                                         (if cost (progn (incf total cost) (push plan plans)) (setq ok nil))))))
                        (when ok
                          (let* ((cand (list* :op (getf tile :op) kind (getf tile :okinds) (nreverse plans)))
                                 (cost (if *plan-cost* (funcall *plan-cost* cand kind) total)))
                            (when (or (null best) (< cost best))
                              (setq best cost best-plan cand))))))))))))
        (setf (gethash key memo) (cons best best-plan))
        (values best best-plan))))

  ;; The evaluator runs C versions of the busiest of these (ctil's src/egraph.c): the same steps on the same
  ;; tables and lists, so that every result comes out as the Lisp's. The Lisp stays what the lowering compiles
  ;; and what ECL runs.
  #+ctil
  (dolist (f '(eg-find eg-canon eg-classes eg-class-nodes eg-const eg-static-p eg-uwidth eg-node-static-p
               eg-add-node eg-add eg-union eg-rebuild eg-best-terms eg-term eg-op-classes ematch tmatch))
    (%native-eval f)))

;;; ---- the core algebra ------------------------------------------------------------
;;; Ring and lattice laws of the core primitives; WRAP and SEXT absorption.
;;; Commutativity is written for two operands: guest n-ary sums are split
;;; first (+-split). Distributing a wrap over the logic operations is one
;;; way only (both ways cycle).

(defaxiom +-comm (a b) (+ a b) (+ b a))
(defaxiom *-comm (a b) (* a b) (* b a))
(defaxiom and-comm (a b) (logand a b) (logand b a))
(defaxiom or-comm (a b) (logior a b) (logior b a))
(defaxiom xor-comm (a b) (logxor a b) (logxor b a))
(defaxiom +-split (a b c) (+ a b c) (+ (+ a b) c) :both t)
(defaxiom and-split (a b c) (logand a b c) (logand (logand a b) c) :both t)
(defaxiom or-split (a b c) (logior a b c) (logior (logior a b) c) :both t)
(defaxiom +-assoc (a b c) (+ (+ a b) c) (+ a (+ b c)) :both t)
(defaxiom and-assoc (a b c) (logand (logand a b) c) (logand a (logand b c)) :both t)
(defaxiom or-assoc (a b c) (logior (logior a b) c) (logior a (logior b c)) :both t)
(defaxiom sub-is-add-neg (a b) (- a b) (+ a (- b)) :both t)
(defaxiom not-is-neg-minus-1 (a) (lognot a) (- (- a) 1))
(defaxiom neg-neg (a) (- (- a)) a)
(defaxiom de-morgan-and (a b) (lognot (logand a b)) (logior (lognot a) (lognot b)) :both t)
(defaxiom de-morgan-or (a b) (lognot (logior a b)) (logand (lognot a) (lognot b)) :both t)
(defaxiom not-not (a) (lognot (lognot a)) a)
(defaxiom and-or-distrib (a b m) (logand (logior a b) m) (logior (logand a m) (logand b m)) :both t)
(defaxiom shl-is-mul (x k) (ash x k) (* x (ash 1 k)) :when (and k (<= 0 k 63)))
(defaxiom shl-shl (x a b) (ash (ash x a) b) (ash x (+ a b)) :when (and a b (>= a 0) (>= b 0)))
;; under (wrap w ...), a wider wrap of an operand changes nothing
(defaxiom wrap-wrap (w v x) (wrap w (wrap v x)) (wrap w x) :when (and w v (<= w v)))
(defaxiom wrap-narrow (w v x) (wrap w (wrap v x)) (wrap v x) :when (and w v (< v w)))
(defaxiom wrap-+-l (w v a b) (wrap w (+ (wrap v a) b)) (wrap w (+ a b)) :when (and w v (<= w v)))
(defaxiom wrap---l (w v a b) (wrap w (- (wrap v a) b)) (wrap w (- a b)) :when (and w v (<= w v)))
(defaxiom wrap---r (w v a b) (wrap w (- a (wrap v b))) (wrap w (- a b)) :when (and w v (<= w v)))
(defaxiom wrap-*-l (w v a b) (wrap w (* (wrap v a) b)) (wrap w (* a b)) :when (and w v (<= w v)))
(defaxiom wrap-and-l (w v a b) (wrap w (logand (wrap v a) b)) (wrap w (logand a b)) :when (and w v (<= w v)))
(defaxiom wrap-or-l (w v a b) (wrap w (logior (wrap v a) b)) (wrap w (logior a b)) :when (and w v (<= w v)))
(defaxiom wrap-xor-l (w v a b) (wrap w (logxor (wrap v a) b)) (wrap w (logxor a b)) :when (and w v (<= w v)))
(defaxiom wrap-not (w v a) (wrap w (lognot (wrap v a))) (wrap w (lognot a)) :when (and w v (<= w v)))
(defaxiom wrap-neg (w v a) (wrap w (- (wrap v a))) (wrap w (- a)) :when (and w v (<= w v)))
(defaxiom wrap-sext (w v a) (wrap w (sext v a)) (wrap w a) :when (and w v (<= w v)))
(defaxiom wrap-shl (w v x k) (wrap w (ash (wrap v x) k)) (wrap w (ash x k)) :when (and w v k (>= k 0) (<= w (+ v k))))
(defaxiom sext-wrap (n m x) (sext n (wrap m x)) (sext n x) :when (and n m (<= n m)))
(defaxiom sext-sext (n m x) (sext n (sext m x)) (sext n x) :when (and n m (<= n m)))
(defaxiom wrap-and (w a b) (wrap w (logand a b)) (logand (wrap w a) (wrap w b)))
(defaxiom wrap-or (w a b) (wrap w (logior a b)) (logior (wrap w a) (wrap w b)))
