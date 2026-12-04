;;;; egcore.lisp - the e-graph's store: classes, nodes, congruence, matching, in the static subset.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; What egraph.lisp computes on, written in the static subset (docs/lisp.md) so that ctil lowers it
;;;; to C: no conses, symbols or closures, only integers in typed arrays. egraph.lisp keeps what is
;;;; symbolic (terms, axioms, tiles, hooks) and gives everything here a number:
;;;;
;;;;   class    0, 1, 2 ... in the order they were made
;;;;   op       an operation's symbol; 0 is the leaf
;;;;   leaf     a leaf's value (an integer, a field, (:reg r) ...)
;;;;   node     an operation on classes, or a leaf: one number per distinct node, whatever class has it
;;;;   pattern  a node of an axiom's left side or of a tile's body
;;;;
;;;; There is one store, so one e-graph at a time: EGC-RESET starts the next one.
;;;;
;;;; Lists are cells of three arrays (CAR, AUX, CDR; cell 0 is the empty list), as the conses they
;;;; stand for: a class's nodes, its users (node and class), an operation's classes. The steps are
;;;; those of egg's e-graph [EGG21] as egraph.lisp's header tells them, each list kept in the order
;;;; a list of conses would have, because the order decides which matches a round's limit keeps.
;;;;
;;;; Three things the store cannot do: tell what a new leaf is (static? a constant? how wide?), fold
;;;; an operation on constants (the integers have any size), and ask the pair's unify hook. For
;;;; these it stops and asks: an entry that works returns +EG-DONE+ or a question (+EG-ASK-LEAF+,
;;;; +EG-ASK-FOLD+, +EG-ASK-HOOK+), the caller answers (EGC-TELL-LEAF, EGC-TELL-CONST, EGC-TELL-HOOK)
;;;; and EGC-RUN goes on from where it stopped. A capacity reached is the answer +EG-FULL+, with the
;;;; capacity in EGC-WHAT: the e-graph is then of no use, and egraph.lisp says so.

(in-package :isel)

;;; ---- capacities ---------------------------------------------------------------------------

(defconstant +eg-classes+ 16384)
(defconstant +eg-nodes+ 32768)
(defconstant +eg-args+ 131072 "the operands of all nodes")
(defconstant +eg-table+ 65536 "slots of the node table: a power of two, twice +EG-NODES+")
(defconstant +eg-cells+ 524288 "list cells")
(defconstant +eg-ops+ 4096)
(defconstant +eg-consts+ 49152 "constants told to one e-graph: a leaf's or a fold's")
(defconstant +eg-patterns+ 262144 "pattern nodes, and their operands")
(defconstant +eg-program+ 131072 "instructions of the terms to add")
(defconstant +eg-arena+ 262144 "bindings and lists of bindings of one match")
(defconstant +eg-todo+ 65536 "what a round found to merge")
(defconstant +eg-values+ 262144 "the classes those bind")
(defconstant +eg-stack+ 4096)
(defconstant +eg-hooks+ 64 "unify hook answers within one tile's match")

(defconstant +eg-done+ 0)
(defconstant +eg-ask-leaf+ 1 "what is leaf EGC-ASK-X? -> EGC-TELL-LEAF")
(defconstant +eg-ask-fold+ 2 "node EGC-ASK-X of class EGC-ASK-CLASS has constant operands -> EGC-TELL-CONST, or nothing")
(defconstant +eg-ask-hook+ 3 "pattern EGC-ASK-X against class EGC-ASK-CLASS under binding EGC-ASK-BINDING -> EGC-TELL-HOOK")
(defconstant +eg-full+ 4 "capacity EGC-WHAT (its +EG-...+ value) is reached")
(defconstant +eg-odd-width+ 5 "a width bound of class EGC-ASK-CLASS is negative or 2^31 bits and more")

(defconstant +eg-term+ #x80000000 "in a binding: not a class but the caller's term number, plus this")
(defconstant +eg-unbound+ #xFFFFFFFF)

;; a pattern node's kind
(defconstant +pat-var+ 0 "X: the variable's slot")
(defconstant +pat-int+ 1 "X: the integer's leaf; matches a class whose constant it is")
(defconstant +pat-leaf+ 2 "X: a leaf; matches a class that has it")
(defconstant +pat-op+ 3 "X: the operation, N operands")
(defconstant +pat-never+ 4 "what heads no node: only the unify hook answers it")

;; an instruction of a term to add: each leaves a class on the stack
(defconstant +ins-leaf+ 0 "X: a leaf")
(defconstant +ins-class+ 1 "X: a class")
(defconstant +ins-var+ 2 "X: a slot of the binding")
(defconstant +ins-node+ 3 "X: an operation on the N classes on top")

;; an operation's width rule (NODE-WIDTH)
(defconstant +width-none+ 0)
(defconstant +width-first+ 1 "(wrap n x), (bswap n x), a memory read: n bits")
(defconstant +width-length+ 2 "(clz n x), (popcnt n x): the length of n")
(defconstant +width-ldb+ 3)
(defconstant +width-bit+ 4 "b2i: 1")
(defconstant +width-and+ 5)
(defconstant +width-or+ 6 "logior, logxor")
(defconstant +width-ash+ 7)

;; what the store was doing when it asked
(defconstant +job-none+ 0)
(defconstant +job-add+ 1 "a term's instructions")
(defconstant +job-apply+ 2 "the round's merges")
(defconstant +job-rebuild+ 3)
(defconstant +job-match+ 4 "a group of patterns against a class")

;;; ---- the store ----------------------------------------------------------------------------

(defmacro defstore (name var &rest slots)
  "the struct NAME and the one global VAR that holds it. A slot is (name) for a counter,
   (name size) for an array of 32-bit numbers, (name size type) for another element type"
  (flet ((slot (s)
           (destructuring-bind (slot &optional size (type '(unsigned-byte 32))) s
             (if size
                 (let ((n (symbol-value size)))
                   `(,slot (make-array ,n :element-type ',type :initial-element 0) :type (simple-array ,type (,n))))
                 `(,slot 0 :type (unsigned-byte 32))))))
    `(progn
       (defstruct (,name (:conc-name ,(intern (format nil "~A-" name)))) ,@(mapcar #'slot slots))
       (declaim (type ,name ,var))
       (defvar ,var (,(intern (format nil "MAKE-~A" name)))))))

(defstore egs *egs*
  (generation) (failed) (what)
  ;; classes
  (next) (count)
  (parent +eg-classes+)                 ; union-find
  (live +eg-classes+)                   ; 1: a root with its nodes
  (nodes +eg-classes+) (nodes-end +eg-classes+)   ; root -> its nodes (cells; CAR a node), the last cell
  (uses +eg-classes+) (uses-end +eg-classes+)     ; root -> the nodes that use it (CAR the node, AUX its class)
  (konst +eg-classes+)                  ; root -> its constant (an index of KLEAF) + 1
  (static +eg-classes+)                 ; root -> 1: known when the instruction is translated
  (width +eg-classes+)                  ; root -> its unsigned width bound + 1
  (best +eg-classes+) (best-at +eg-classes+)      ; root -> the node of its smallest term + 1, at rebuild BEST-AT
  (best-size +eg-classes+ (unsigned-byte 64))
  (mark +eg-classes+)                   ; = STAMP: seen in the pass that runs
  (dirty) (rebuilds) (stamp)
  ;; nodes
  (node-next) (arg-next)
  (node-op +eg-nodes+) (node-len +eg-nodes+)
  (node-arg +eg-nodes+)                 ; where its operands start in ARGS; a leaf: the leaf
  (node-class +eg-nodes+)               ; the class it was added to + 1 (egraph.lisp's memo)
  (node-info +eg-nodes+)                ; a leaf: 1 told, 2 static
  (node-konst +eg-nodes+)               ; a leaf that is an integer: its constant + 1
  (node-width +eg-nodes+)               ; a leaf: its width bound + 1
  (node-mark +eg-nodes+) (node-seen +eg-nodes+)
  (args +eg-args+)
  (table +eg-table+) (table-at +eg-table+)        ; node + 1, in e-graph TABLE-AT
  ;; operations
  (op-wrap) (op-byte)
  (op-rule +eg-ops+)                    ; width rule, + 16 when constants fold
  (op-never +eg-ops+)                   ; = GENERATION: never static
  (op-classes +eg-ops+) (op-at +eg-ops+)          ; the classes with a node of it (cells), in e-graph OP-AT
  ;; constants
  (konst-next)
  (kleaf +eg-consts+)                   ; the integer's leaf
  (kvalue +eg-consts+ (signed-byte 64)) ; its value, kept within +-2^62
  (klength +eg-consts+)                 ; its INTEGER-LENGTH
  ;; lists
  (cell-next)
  (car +eg-cells+) (aux +eg-cells+) (cdr +eg-cells+)
  ;; patterns and programs: kept until EGC-FORGET
  (pat-next) (kid-next) (ins-next)
  (pat-kind +eg-patterns+) (pat-x +eg-patterns+) (pat-len +eg-patterns+) (pat-kid +eg-patterns+)
  (kids +eg-patterns+)
  (ins-kind +eg-program+) (ins-x +eg-program+) (ins-len +eg-program+)
  ;; one match: bindings (slot, value, the rest) and lists of them
  (bind-next) (list-next)
  (bind-slot +eg-arena+) (bind-value +eg-arena+) (bind-rest +eg-arena+)
  (list-car +eg-arena+) (list-cdr +eg-arena+)
  (hooks) (hooks-met) (hook-slot +eg-hooks+) (hook-value +eg-hooks+)
  (group-first) (group-len) (group-at) (group-class) (group-hook)
  (hits) (hit-pattern +eg-stack+) (hit-list +eg-stack+)
  (found) (found-class +eg-classes+)    ; the classes a search goes over
  ;; a round's merges: class TODO-CLASS with the program TODO-FROM..TODO-TO run on its values
  (todo-next) (value-next) (round-ins)
  (todo-class +eg-todo+) (todo-from +eg-todo+) (todo-to +eg-todo+) (todo-values +eg-todo+)
  (values +eg-values+)
  ;; the job that runs
  (job) (pc) (pc-end) (frame) (sp) (stack +eg-stack+)
  (apply-at) (apply-limit) (changed)
  (walk-class) (walk-cell) (walk-step)
  (ask-x) (ask-class) (ask-binding) (result))

(defmacro egs (slot &optional (index nil index-p))
  "the store's counter SLOT, or element INDEX of its array SLOT"
  (let ((reader (intern (format nil "EGS-~A" slot) :isel)))
    (if index-p `(aref (,reader *egs*) ,index) `(,reader *egs*))))

(defun eg-fail (what)
  "capacity WHAT is reached: every entry answers +EG-FULL+ from now on"
  (declare (type u32 what))
  (when (= (egs failed) 0)
    (setf (egs failed) +eg-full+ (egs what) what))
  0)

;;; ---- lists ----------------------------------------------------------------------------------

(defun eg-cons (car aux cdr)
  (declare (type u32 car aux cdr))
  (let ((k (egs cell-next)))
    (declare (type u32 k))
    (if (>= k +eg-cells+)
        (eg-fail +eg-cells+)
        (progn
          (setf (egs cell-next) (+ k 1) (egs car k) car (egs aux k) aux (egs cdr k) cdr)
          k))))

;;; ---- classes --------------------------------------------------------------------------------

(defun eg-root (c)
  "the root of C's class; every class on the way is made to point at it"
  (declare (type u32 c))
  (if (>= c (egs next))
      c
      (let ((r c) (x c))
        (declare (type u32 r x))
        (loop while (/= (egs parent r) r) do (setq r (egs parent r)))
        (loop while (/= x r)
              do (let ((p (egs parent x)))
                   (declare (type u32 p))
                   (setf (egs parent x) r)
                   (setq x p)))
        r)))

(defun eg-next-stamp ()
  (setf (egs stamp) (+ (egs stamp) 1))
  (egs stamp))

;;; ---- nodes ----------------------------------------------------------------------------------

(defun eg-node-hash (op len x)
  "of the node OP whose LEN operands start at X in ARGS (a leaf: X is the leaf)"
  (declare (type u32 op len x))
  (let ((h (logand #xFFFFFFFF (+ (* op 40503) len))))
    (declare (type u32 h))
    (if (= op 0)
        (setq h (logand #xFFFFFFFF (+ (* h 31) x)))
        (dotimes (i len)
          (setq h (logand #xFFFFFFFF (+ (* h 31) (egs args (+ x i)) 1)))))
    (logand (logxor h (ash h -15)) (- +eg-table+ 1))))

(defun eg-node-same (n op len x)
  (declare (type u32 n op len x))
  (if (or (/= (egs node-op n) op) (/= (egs node-len n) len))
      nil
      (if (= op 0)
          (= (egs node-arg n) x)
          (let ((same t) (at (egs node-arg n)))
            (declare (type u32 at))
            (dotimes (i len)
              (when (/= (egs args (+ at i)) (egs args (+ x i))) (setq same nil)))
            same))))

(defun eg-node (op len x make)
  "the node OP whose LEN operands are at X in ARGS, the first free ones (a leaf: X is the leaf);
   made when it is new and MAKE; -> the node + 1, or 0"
  (declare (type u32 op len x make))
  (let ((slot (eg-node-hash op len x)) (hit 0))
    (declare (type u32 slot hit))
    (loop while (and (= hit 0) (= (egs table-at slot) (egs generation)) (/= (egs table slot) 0))
          do (if (eg-node-same (- (egs table slot) 1) op len x)
                 (setq hit (egs table slot))
                 (setq slot (logand (+ slot 1) (- +eg-table+ 1)))))
    (cond ((/= hit 0) hit)
          ((= make 0) 0)
          ((>= (egs node-next) +eg-nodes+) (eg-fail +eg-nodes+))
          (t (let ((n (egs node-next)))
               (declare (type u32 n))
               (setf (egs node-next) (+ n 1)
                     (egs node-op n) op (egs node-len n) len (egs node-arg n) x
                     (egs node-class n) 0 (egs node-info n) 0 (egs node-konst n) 0 (egs node-width n) 0
                     (egs node-mark n) 0 (egs node-seen n) 0
                     (egs table slot) (+ n 1) (egs table-at slot) (egs generation))
               (when (/= op 0) (setf (egs arg-next) (+ x len)))
               (+ n 1))))))

(defun eg-canon (n)
  "node N with each operand's root in place of the operand (EG-CANON)"
  (declare (type u32 n))
  (if (= (egs node-op n) 0)
      n
      (let ((len (egs node-len n)) (from (egs node-arg n)) (to (egs arg-next)))
        (declare (type u32 len from to))
        (if (> (+ to len) +eg-args+)
            (progn (eg-fail +eg-args+) n)
            (progn
              (dotimes (i len)
                (setf (egs args (+ to i)) (eg-root (egs args (+ from i)))))
              (let ((hit (eg-node (egs node-op n) len to 1)))
                (declare (type u32 hit))
                (if (= hit 0) n (- hit 1))))))))

;;; ---- analyses -------------------------------------------------------------------------------

(defun eg-konst-of (c)
  "the constant of C's class + 1, or 0"
  (declare (type u32 c))
  (let ((r (eg-root c)))
    (declare (type u32 r))
    (if (>= r (egs next)) 0 (egs konst r))))

(defun eg-width-of (c)
  (declare (type u32 c))
  (let ((r (eg-root c)))
    (declare (type u32 r))
    (if (>= r (egs next)) 0 (egs width r))))

(defun eg-static-of (c)
  (declare (type u32 c))
  (let ((r (eg-root c)))
    (declare (type u32 r))
    (if (>= r (egs next)) 0 (egs static r))))

(defun eg-node-static (n)
  "1 when node N is static: a static leaf, or an operation that may be on static classes"
  (declare (type u32 n))
  (if (= (egs node-op n) 0)
      (ash (egs node-info n) -1)
      (if (= (egs op-never (egs node-op n)) (egs generation))
          0
          (let ((all 1) (at (egs node-arg n)))
            (declare (type u32 all at))
            (dotimes (i (egs node-len n))
              (when (= (eg-static-of (egs args (+ at i))) 0) (setq all 0)))
            all))))

(defun eg-foldable (c n)
  "may node N give class C its constant: C has none, N's operation folds, its operands are constants"
  (declare (type u32 c n))
  (if (or (= (egs node-op n) 0) (/= (egs konst c) 0) (< (egs op-rule (egs node-op n)) 16))
      nil
      (let ((all t) (at (egs node-arg n)))
        (declare (type u32 at))
        (dotimes (i (egs node-len n))
          (when (= (eg-konst-of (egs args (+ at i))) 0) (setq all nil)))
        all)))

(defun eg-odd-width (c)
  (declare (type u32 c))
  (when (= (egs failed) 0)
    (setf (egs failed) +eg-odd-width+ (egs ask-class) c))
  0)

(defun eg-node-width (c n)
  "the unsigned width bound of node N of class C, + 1; 0: none (NODE-UWIDTH)"
  (declare (type u32 c n))
  (let* ((op (egs node-op n)) (len (egs node-len n)) (at (egs node-arg n))
         (rule (if (= op 0) +width-none+ (logand (egs op-rule op) 15)))
         (k1 (if (and (/= op 0) (>= len 1)) (eg-konst-of (egs args at)) 0))
         (w -1))
    (declare (type u32 op len at rule k1) (type s64 w))
    (cond ((= op 0) (setq w (- (egs node-width n) 1)))
          ((and (= rule +width-first+) (/= k1 0) (>= (egs kvalue (- k1 1)) 0))
           (setq w (egs kvalue (- k1 1))))
          ((and (= rule +width-length+) (/= k1 0) (>= (egs kvalue (- k1 1)) 0))
           (setq w (egs klength (- k1 1))))
          ((= rule +width-ldb+)
           ;; the size of the first (byte size position) of its first operand that is a constant
           (when (>= len 1)
             (let ((k (egs nodes (eg-root (egs args at)))) (found nil))
               (declare (type u32 k))
               (when (>= (eg-root (egs args at)) (egs next)) (setq k 0))
               (loop while (and (/= k 0) (not found))
                     do (let ((b (egs car k)))
                          (declare (type u32 b))
                          (when (and (= (egs node-op b) (egs op-byte)) (/= (egs op-byte) 0) (>= (egs node-len b) 1))
                            (let ((ks (eg-konst-of (egs args (egs node-arg b)))))
                              (declare (type u32 ks))
                              (when (/= ks 0)
                                (setq found t)
                                (setq w (egs kvalue (- ks 1)))
                                (when (< w 0) (setq w #x7FFFFFFF)))))
                          (setq k (egs cdr k)))))))
          ((= rule +width-bit+) (setq w 1))
          ((= rule +width-and+)
           (dotimes (i len)
             (let ((wa (eg-width-of (egs args (+ at i)))))
               (declare (type u32 wa))
               (when (and (/= wa 0) (or (< w 0) (< (- wa 1) w))) (setq w (- wa 1))))))
          ((= rule +width-or+)
           (let ((all (> len 0)))
             (dotimes (i len)
               (let ((wa (eg-width-of (egs args (+ at i)))))
                 (declare (type u32 wa))
                 (if (= wa 0)
                     (setq all nil)
                     (when (> (- wa 1) w) (setq w (- wa 1))))))
             (unless all (setq w -1))))
          ((and (= rule +width-ash+) (>= len 2))
           (let ((k2 (eg-konst-of (egs args (+ at 1)))) (wa (eg-width-of (egs args at))))
             (declare (type u32 k2 wa))
             (when (and (/= k2 0) (/= wa 0))
               (setq w (+ (- wa 1) (egs kvalue (- k2 1))))
               (when (< w 0) (setq w 0))))))
    (cond ((< w 0) 0)
          ((>= w #x7FFFFFFF) (eg-odd-width c))
          (t (+ (logand w #x7FFFFFFF) 1)))))

(defun eg-analyse-static (c n)
  "the first part of EG-ANALYSE-NODE: is class C static by N, has it a leaf's constant"
  (declare (type u32 c n))
  (when (/= (eg-node-static n) 0) (setf (egs static c) 1))
  (when (and (= (egs node-op n) 0) (/= (egs node-konst n) 0))
    (setf (egs konst c) (egs node-konst n))))

(defun eg-analyse-width (c n)
  "its last part: C's width bound is at most N's"
  (declare (type u32 c n))
  (let ((w (eg-node-width c n)))
    (declare (type u32 w))
    (when (and (/= w 0) (or (= (egs width c) 0) (< w (egs width c))))
      (setf (egs width c) w))))

;;; ---- adding and merging -----------------------------------------------------------------------

(defun eg-add-node (n)
  "the class of node N (its operands roots already), made when N is new (EG-ADD-NODE); the new
   class is in RESULT with FRAME 1 when a fold may give it its constant"
  (declare (type u32 n))
  (setf (egs frame) 0)
  (if (/= (egs node-class n) 0)
      (eg-root (- (egs node-class n) 1))
      (let ((c (egs next)) (op (egs node-op n)))
        (declare (type u32 c op))
        (if (>= c +eg-classes+)
            (eg-fail +eg-classes+)
            (progn
              (setf (egs next) (+ c 1) (egs count) (+ (egs count) 1)
                    (egs node-class n) (+ c 1)
                    (egs parent c) c (egs live c) 1
                    (egs uses c) 0 (egs uses-end c) 0
                    (egs konst c) 0 (egs static c) 0 (egs width c) 0 (egs best-at c) 0 (egs mark c) 0)
              (let ((k (eg-cons n 0 0)))
                (declare (type u32 k))
                (setf (egs nodes c) k (egs nodes-end c) k))
              (when (/= (egs op-at op) (egs generation))
                (setf (egs op-at op) (egs generation) (egs op-classes op) 0))
              (setf (egs op-classes op) (eg-cons c 0 (egs op-classes op)))
              (when (/= op 0)
                (dotimes (i (egs node-len n))
                  (let* ((a (egs args (+ (egs node-arg n) i))) (k (eg-cons n c (egs uses a))))
                    (declare (type u32 a k))
                    (when (= (egs uses a) 0) (setf (egs uses-end a) k))
                    (setf (egs uses a) k))))
              (eg-analyse-static c n)
              (eg-analyse-width c n)
              (when (eg-foldable c n) (setf (egs frame) 1))
              c)))))

(defun eg-merge (a b)
  "merge the classes of A and B; -> 1 when they were apart (EG-UNION)"
  (declare (type u32 a b))
  (let ((ra (eg-root a)) (rb (eg-root b)))
    (declare (type u32 ra rb))
    (if (or (= ra rb) (>= ra (egs next)) (>= rb (egs next)))
        0
        (progn
          (when (< rb ra)                    ; the older class stays the root
            (let ((x ra)) (declare (type u32 x)) (setq ra rb rb x)))
          (setf (egs parent rb) ra)
          ;; a's nodes, then b's; a's users, then b's
          (when (/= (egs nodes rb) 0)
            (if (= (egs nodes ra) 0)
                (setf (egs nodes ra) (egs nodes rb))
                (setf (egs cdr (egs nodes-end ra)) (egs nodes rb)))
            (setf (egs nodes-end ra) (egs nodes-end rb)))
          (when (/= (egs uses rb) 0)
            (if (= (egs uses ra) 0)
                (setf (egs uses ra) (egs uses rb))
                (setf (egs cdr (egs uses-end ra)) (egs uses rb)))
            (setf (egs uses-end ra) (egs uses-end rb)))
          (setf (egs live rb) 0 (egs nodes rb) 0 (egs nodes-end rb) 0 (egs uses rb) 0 (egs uses-end rb) 0)
          (setf (egs dirty) (eg-cons ra 0 (egs dirty)))
          (when (and (/= (egs konst rb) 0) (= (egs konst ra) 0)) (setf (egs konst ra) (egs konst rb)))
          (when (/= (egs static rb) 0) (setf (egs static ra) 1))
          (when (and (/= (egs width rb) 0) (or (= (egs width ra) 0) (< (egs width rb) (egs width ra))))
            (setf (egs width ra) (egs width rb)))
          1))))

;;; ---- rebuilding -------------------------------------------------------------------------------

(defun eg-find-classes (k)
  "into FOUND-CLASS the roots of the classes of list K, each once, where it comes last
   (REMOVE-DUPLICATES of their roots)"
  (declare (type u32 k))
  (let ((n 0) (stamp (eg-next-stamp)) (kept 0))
    (declare (type u32 n stamp kept))
    (loop while (and (/= k 0) (< n +eg-classes+))
          do (setf (egs found-class n) (eg-root (egs car k)))
             (setq n (+ n 1) k (egs cdr k)))
    ;; from the end: the first time a root is met is its last place
    (let ((i n))
      (declare (type u32 i))
      (loop while (> i 0)
            do (setq i (- i 1))
               (let ((c (egs found-class i)))
                 (declare (type u32 c))
                 (if (or (>= c (egs next)) (/= (egs mark c) stamp))
                     (when (< c (egs next)) (setf (egs mark c) stamp))
                     (setf (egs found-class i) +eg-unbound+)))))
    (dotimes (j n)
      (when (/= (egs found-class j) +eg-unbound+)
        (setf (egs found-class kept) (egs found-class j))
        (setq kept (+ kept 1))))
    (setf (egs found) kept)
    kept))

(defun eg-all-classes ()
  "into FOUND-CLASS the root classes, the newest first (EG-CLASSES)"
  (let ((n 0) (c (egs next)))
    (declare (type u32 n c))
    (loop while (> c 0)
          do (setq c (- c 1))
             (when (/= (egs live c) 0)
               (setf (egs found-class n) c)
               (setq n (+ n 1))))
    (setf (egs found) n)
    n))

(defun eg-repair (c)
  "the users of class C, merged since the last rebuild: each as its canonical node, the classes of
   two that became the same node merged"
  (declare (type u32 c))
  (let* ((r (eg-root c)) (k (egs uses r)) (end (egs uses-end r)) (seen 0) (seen-end 0)
         (stamp (eg-next-stamp)) (more (/= k 0)))
    (declare (type u32 r k end seen seen-end stamp))
    (loop while more
          do (let* ((n (egs car k)) (cn (eg-canon n)) (pc (eg-root (egs aux k))))
               (declare (type u32 n cn pc))
               (setf (egs node-class n) 0)
               (when (and (/= (egs node-class cn) 0) (/= (eg-root (- (egs node-class cn) 1)) pc))
                 (eg-merge (- (egs node-class cn) 1) pc))
               (setf (egs node-class cn) (+ (eg-root pc) 1))
               (when (/= (egs node-mark cn) stamp)
                 (setf (egs node-mark cn) stamp)
                 (setq seen (eg-cons cn (eg-root pc) seen))
                 (when (= seen-end 0) (setq seen-end seen))))
             (if (= k end) (setq more nil) (setq k (egs cdr k))))
    (setq r (eg-root c))
    (setf (egs uses r) seen (egs uses-end r) seen-end)))

(defun eg-close ()
  "close the classes under congruence: the first part of EG-REBUILD"
  (loop while (/= (egs dirty) 0)
        do (let ((n (eg-find-classes (egs dirty))) (base (egs sp)))
             (declare (type u32 n base))
             (setf (egs dirty) 0)
             ;; FOUND-CLASS is used again by nothing below, but EG-REPAIR's merges are: keep the list
             (if (> (+ base n) +eg-stack+)
                 (eg-fail +eg-stack+)
                 (progn
                   (dotimes (i n) (setf (egs stack (+ base i)) (egs found-class i)))
                   (setf (egs sp) (+ base n))
                   (dotimes (i n) (eg-repair (egs stack (+ base i))))
                   (setf (egs sp) base))))))

(defun eg-distinct (c)
  "class C's nodes canonical, each once, where it comes last"
  (declare (type u32 c))
  (let ((stamp (eg-next-stamp)) (k (egs nodes c)) (last 0) (first 0))
    (declare (type u32 stamp k last first))
    (loop while (/= k 0)
          do (let ((n (eg-canon (egs car k))))
               (declare (type u32 n))
               (setf (egs car k) n)
               (if (= (egs node-mark n) stamp)
                   (setf (egs node-seen n) (+ (egs node-seen n) 1))
                   (setf (egs node-mark n) stamp (egs node-seen n) 1))
               (setq k (egs cdr k))))
    (setq k (egs nodes c))
    (loop while (/= k 0)
          do (let ((n (egs car k)))
               (declare (type u32 n))
               (setf (egs node-seen n) (- (egs node-seen n) 1))
               (when (= (egs node-seen n) 0)
                 (if (= last 0) (setq first k) (setf (egs cdr last) k))
                 (setq last k))
               (setq k (egs cdr k))))
    (when (/= last 0) (setf (egs cdr last) 0))
    (setf (egs nodes c) first (egs nodes-end c) last)))

(defun eg-best-terms ()
  "each class's smallest term, a static class's from static nodes only (EG-BEST-TERMS): its node
   in BEST, the term's size in BEST-SIZE"
  (let ((n (eg-all-classes)) (changed t) (now (+ (egs rebuilds) 1)))
    (declare (type u32 n now))
    (setf (egs rebuilds) now)
    (loop while changed
          do (setq changed nil)
             (dotimes (i n)
               (let* ((c (egs found-class i)) (static (egs static c)) (k (egs nodes c)))
                 (declare (type u32 c static k))
                 (loop while (/= k 0)
                       do (let ((node (egs car k)))
                            (declare (type u32 node))
                            (when (or (= static 0) (/= (eg-node-static node) 0))
                              (let ((size 1) (known t) (at (egs node-arg node)))
                                (declare (type u64 size) (type u32 at))
                                (when (/= (egs node-op node) 0)
                                  (dotimes (j (egs node-len node))
                                    (let ((a (eg-root (egs args (+ at j)))))
                                      (declare (type u32 a))
                                      (if (and (< a (egs next)) (= (egs best-at a) now))
                                          (setq size (+ size (egs best-size a)))
                                          (setq known nil)))))
                                (when (and known (or (/= (egs best-at c) now) (< size (egs best-size c))))
                                  (setf (egs best-at c) now (egs best c) (+ node 1) (egs best-size c) size)
                                  (setq changed t))))
                            (setq k (egs cdr k)))))))))

(defun eg-rebuild-walk ()
  "the last part of EG-REBUILD: every class's nodes canonical and distinct, then analysed; it stops
   at a node whose fold may give the class its constant, and goes on from there"
  (let ((status +eg-done+))
    (declare (type u32 status))
    (loop while (and (= status +eg-done+) (< (egs walk-class) (egs found)) (= (egs failed) 0))
          do (let ((c (egs found-class (egs walk-class))))
               (declare (type u32 c))
               (when (= (egs walk-step) 0)
                 (eg-distinct c)
                 (setf (egs walk-cell) (egs nodes c) (egs walk-step) 1))
               (loop while (and (= status +eg-done+) (/= (egs walk-cell) 0))
                     do (let ((n (egs car (egs walk-cell))))
                          (declare (type u32 n))
                          (when (= (egs walk-step) 1)
                            (eg-analyse-static c n)
                            (setf (egs walk-step) 2)
                            (when (eg-foldable c n)
                              (setf (egs ask-class) c (egs ask-x) n)
                              (setq status +eg-ask-fold+)))
                          (when (= status +eg-done+)
                            (eg-analyse-width c n)
                            (setf (egs walk-step) 1 (egs walk-cell) (egs cdr (egs walk-cell))))))
               (when (= status +eg-done+)
                 (setf (egs walk-class) (+ (egs walk-class) 1) (egs walk-step) 0))))
    (when (and (= status +eg-done+) (= (egs failed) 0))
      (eg-best-terms)
      (setf (egs job) +job-none+))
    status))

;;; ---- adding a term ----------------------------------------------------------------------------

(defun eg-push (c)
  (declare (type u32 c))
  (if (>= (egs sp) +eg-stack+)
      (eg-fail +eg-stack+)
      (progn (setf (egs stack (egs sp)) c (egs sp) (+ (egs sp) 1)) 0)))

(defun eg-execute (values)
  "run the instructions PC to PC-END, the variables' classes at VALUES; the term's class is left
   on the stack. It stops at a leaf not told yet (and comes back to it) and after a node whose fold
   may give its new class a constant"
  (declare (type u32 values))
  (let ((status +eg-done+))
    (declare (type u32 status))
    (loop while (and (= status +eg-done+) (< (egs pc) (egs pc-end)) (= (egs failed) 0))
          do (let* ((pc (egs pc)) (kind (egs ins-kind pc)) (x (egs ins-x pc)))
               (declare (type u32 pc kind x))
               (cond ((= kind +ins-class+) (eg-push (eg-root x)))
                     ((= kind +ins-var+) (eg-push (eg-root (egs values (+ values x)))))
                     ((= kind +ins-leaf+)
                      (let ((n (eg-node 0 0 x 1)))
                        (declare (type u32 n))
                        (when (/= n 0)
                          (if (= (egs node-info (- n 1)) 0)
                              (progn (setf (egs ask-x) x (egs result) (- n 1))
                                     (setq status +eg-ask-leaf+))
                              (eg-push (eg-add-node (- n 1)))))))
                     (t
                      (let* ((len (egs ins-len pc)) (to (egs arg-next)) (base (- (egs sp) len)))
                        (declare (type u32 len to base))
                        (if (> (+ to len) +eg-args+)
                            (eg-fail +eg-args+)
                            (progn
                              (dotimes (i len)
                                (setf (egs args (+ to i)) (eg-root (egs stack (+ base i)))))
                              (setf (egs sp) base)
                              (let ((n (eg-node x len to 1)))
                                (declare (type u32 n))
                                (when (/= n 0)
                                  (let ((c (eg-add-node (- n 1))))
                                    (declare (type u32 c))
                                    (eg-push c)
                                    (when (/= (egs frame) 0)
                                      (setf (egs ask-class) c (egs ask-x) (- n 1))
                                      (setq status +eg-ask-fold+))))))))))
               (when (/= status +eg-ask-leaf+) (setf (egs pc) (+ pc 1)))))
    status))

;;; ---- matching ---------------------------------------------------------------------------------

(defun eg-bind (slot value rest)
  (declare (type u32 slot value rest))
  (let ((b (egs bind-next)))
    (declare (type u32 b))
    (if (>= b +eg-arena+)
        (eg-fail +eg-arena+)
        (progn (setf (egs bind-next) (+ b 1) (egs bind-slot b) slot (egs bind-value b) value (egs bind-rest b) rest)
               b))))

(defun eg-list (binding rest)
  (declare (type u32 binding rest))
  (let ((l (egs list-next)))
    (declare (type u32 l))
    (if (>= l +eg-arena+)
        (eg-fail +eg-arena+)
        (progn (setf (egs list-next) (+ l 1) (egs list-car l) binding (egs list-cdr l) rest)
               l))))

(defun eg-bound (slot b)
  "the value of SLOT in binding B, or +EG-UNBOUND+"
  (declare (type u32 slot b))
  (let ((v +eg-unbound+))
    (declare (type u32 v))
    (loop while (and (/= b 0) (= v +eg-unbound+))
          do (if (= (egs bind-slot b) slot)
                 (setq v (egs bind-value b))
                 (setq b (egs bind-rest b))))
    v))

(defun eg-match (p c b)
  "the bindings (a list) under which pattern P matches class C, B being bound (EMATCH; with
   GROUP-HOOK, TMATCH). A unify hook answer not known yet stops the match: ASK-X is not
   +EG-UNBOUND+ and what it returns means nothing"
  (declare (type u32 p c b))
  (let ((kind (egs pat-kind p)) (x (egs pat-x p)) (r (eg-root c)) (out 0))
    (declare (type u32 kind x r out))
    (cond ((or (/= (egs failed) 0) (/= (egs ask-x) +eg-unbound+)) 0)
          ((= kind +pat-var+)
           (let ((v (eg-bound x b)))
             (declare (type u32 v))
             (cond ((= v +eg-unbound+) (eg-list (eg-bind x r b) 0))
                   ((and (< v +eg-term+) (= (eg-root v) r)) (eg-list b 0))
                   (t 0))))
          ((= kind +pat-int+)
           (let ((k (eg-konst-of r)))
             (declare (type u32 k))
             (if (and (/= k 0) (= (egs kleaf (- k 1)) x)) (eg-list b 0) 0)))
          ((= kind +pat-leaf+)
           ;; the leaf's node is in the class it was added to, whatever that was merged into
           (let ((n (eg-node 0 0 x 0)))
             (declare (type u32 n))
             (if (and (/= n 0) (/= (egs node-class (- n 1)) 0) (= (eg-root (- (egs node-class (- n 1)) 1)) r))
                 (eg-list b 0)
                 0)))
          (t
           (when (and (= kind +pat-op+) (< r (egs next)))
             (let ((k (egs nodes r)) (len (egs pat-len p)))
               (declare (type u32 k len))
               (loop while (/= k 0)
                     do (let ((n (egs car k)))
                          (declare (type u32 n))
                          (when (and (= (egs node-op n) x) (= (egs node-len n) len))
                            (let ((bs (eg-list b 0)) (bs-end 0))
                              (declare (type u32 bs bs-end))
                              (dotimes (i len)
                                (when (/= bs 0)
                                  (let ((kid (egs kids (+ (egs pat-kid p) i)))
                                        (arg (egs args (+ (egs node-arg n) i)))
                                        (next 0) (next-end 0) (l bs))
                                    (declare (type u32 kid arg next next-end l))
                                    (loop while (/= l 0)
                                          do (let ((m (eg-match kid arg (egs list-car l))))
                                               (declare (type u32 m))
                                               (when (/= m 0)
                                                 (if (= next 0) (setq next m) (setf (egs list-cdr next-end) m))
                                                 (setq next-end m)
                                                 (loop while (/= (egs list-cdr next-end) 0)
                                                       do (setq next-end (egs list-cdr next-end))))
                                               (setq l (egs list-cdr l))))
                                    (setq bs next bs-end next-end))))
                              (when (= len 0) (setq bs-end bs))
                              ;; this node's bindings, then the ones before
                              (when (/= bs 0)
                                (setf (egs list-cdr bs-end) out)
                                (setq out bs))))
                          (setq k (egs cdr k))))))
           (when (and (= out 0) (/= (egs group-hook) 0) (= (egs ask-x) +eg-unbound+)
                      (/= (eg-static-of r) 0) (= (egs failed) 0))
             (let ((met (egs hooks-met)))
               (declare (type u32 met))
               (setf (egs hooks-met) (+ met 1))
               (cond ((>= met +eg-hooks+) (eg-fail +eg-hooks+))
                     ((< met (egs hooks))
                      (when (/= (egs hook-slot met) +eg-unbound+)
                        (setq out (eg-list (eg-bind (egs hook-slot met) (egs hook-value met) b) 0))))
                     (t (setf (egs ask-x) p (egs ask-class) r (egs ask-binding) b)))))
           out))))

(defun eg-match-group ()
  "patterns GROUP-FIRST ... against class GROUP-CLASS, from GROUP-AT on: each that matches is a hit
   (its place in the group, its bindings). It stops at a unify hook answer it has not"
  (let ((status +eg-done+))
    (declare (type u32 status))
    (loop while (and (= status +eg-done+) (< (egs group-at) (egs group-len)) (= (egs failed) 0))
          do (setf (egs hooks-met) 0 (egs ask-x) +eg-unbound+)
             (let ((l (eg-match (+ (egs group-first) (egs group-at)) (egs group-class) 0)))
               (declare (type u32 l))
               (if (/= (egs ask-x) +eg-unbound+)
                   (setq status +eg-ask-hook+)
                   (progn
                     (when (/= l 0)
                       (if (>= (egs hits) +eg-stack+)
                           (eg-fail +eg-stack+)
                           (progn (setf (egs hit-pattern (egs hits)) (egs group-at)
                                        (egs hit-list (egs hits)) l
                                        (egs hits) (+ (egs hits) 1)))))
                     (setf (egs hooks) 0 (egs group-at) (+ (egs group-at) 1))))))
    (when (= status +eg-done+) (setf (egs job) +job-none+))
    status))

;;; ---- a round's merges ---------------------------------------------------------------------------

(defun eg-todo (c from to values)
  (declare (type u32 c from to values))
  (let ((i (egs todo-next)))
    (declare (type u32 i))
    (if (>= i +eg-todo+)
        (eg-fail +eg-todo+)
        (progn (setf (egs todo-next) (+ i 1) (egs todo-class i) c (egs todo-from i) from (egs todo-to i) to
                     (egs todo-values i) values)
               0))))

(defun eg-todo-binding (c from to slots b)
  "merge class C with the term of program FROM..TO under binding B (SLOTS variables)"
  (declare (type u32 c from to slots b))
  (let ((values (egs value-next)))
    (declare (type u32 values))
    (if (> (+ values slots) +eg-values+)
        (eg-fail +eg-values+)
        (progn
          (dotimes (i slots) (setf (egs values (+ values i)) (eg-bound i b)))
          (setf (egs value-next) (+ values slots))
          (eg-todo c from to values)))))

(defun eg-instruction (kind x len)
  (declare (type u32 kind x len))
  (let ((i (egs ins-next)))
    (declare (type u32 i))
    (if (>= i +eg-program+)
        (eg-fail +eg-program+)
        (progn (setf (egs ins-next) (+ i 1) (egs ins-kind i) kind (egs ins-x i) x (egs ins-len i) len)
               i))))

(defun eg-candidates (p)
  "into FOUND-CLASS the classes a pattern headed as P may match: those with a node of its
   operation, or all"
  (declare (type u32 p))
  (if (= (egs pat-kind p) +pat-op+)
      (let ((op (egs pat-x p)))
        (declare (type u32 op))
        (eg-find-classes (if (= (egs op-at op) (egs generation)) (egs op-classes op) 0)))
      (if (= (egs pat-kind p) +pat-never+)
          (progn (setf (egs found) 0) 0)
          (eg-all-classes))))

(defun eg-apply-walk ()
  "the round's merges in the order they were found, while the e-graph has fewer than APPLY-LIMIT
   nodes; CHANGED when one joined two classes"
  (let ((status +eg-done+))
    (declare (type u32 status))
    (loop while (and (= status +eg-done+) (< (egs apply-at) (egs todo-next)) (= (egs failed) 0))
          do (let ((i (egs apply-at)))
               (declare (type u32 i))
               (when (= (egs walk-step) 0)
                 (if (< (egs count) (egs apply-limit))
                     (setf (egs pc) (egs todo-from i) (egs pc-end) (egs todo-to i) (egs sp) 0 (egs walk-step) 1)
                     (setf (egs walk-step) 2)))
               (when (= (egs walk-step) 1)
                 (setq status (eg-execute (egs todo-values i)))
                 (when (and (/= status +eg-ask-leaf+) (>= (egs pc) (egs pc-end)) (= (egs failed) 0))
                   (when (/= (eg-merge (egs todo-class i) (egs stack 0)) 0) (setf (egs changed) 1))
                   (setf (egs walk-step) 2)))
               (when (= (egs walk-step) 2)
                 (setf (egs walk-step) 0 (egs apply-at) (+ i 1)))))
    (when (and (= status +eg-done+) (>= (egs apply-at) (egs todo-next))) (setf (egs job) +job-none+))
    status))

;;; ---- the entries: what egraph.lisp calls ----------------------------------------------------------

(defun eg-status (status)
  "STATUS, or why the store stopped for good"
  (declare (type u32 status))
  (if (/= (egs failed) 0) (egs failed) status))

(define-entry egc-reset "egc_reset" ()
  "start an empty e-graph; -> its number"
  (setf (egs generation) (+ (egs generation) 1)
        (egs failed) 0 (egs what) 0
        (egs next) 0 (egs count) 0 (egs dirty) 0
        (egs node-next) 0 (egs arg-next) 0 (egs konst-next) 0
        (egs cell-next) 1 (egs job) +job-none+ (egs sp) 0
        (egs todo-next) 0 (egs value-next) 0
        (egs bind-next) 1 (egs list-next) 1 (egs hits) 0 (egs found) 0
        (egs ask-x) +eg-unbound+)
  (egs generation))

(define-entry egc-forget "egc_forget" ()
  "drop every pattern and program"
  (setf (egs pat-next) 0 (egs kid-next) 0 (egs ins-next) 0 (egs round-ins) 0)
  0)

(define-entry egc-generation "egc_generation" () (egs generation))
(define-entry egc-what "egc_what" () (egs what))
(define-entry egc-ask-x "egc_ask_x" () (egs ask-x))
(define-entry egc-ask-class "egc_ask_class" () (egs ask-class))
(define-entry egc-ask-binding "egc_ask_binding" () (egs ask-binding))
(define-entry egc-result "egc_result" () (egs result))
(define-entry egc-count "egc_count" () (egs count))
(define-entry egc-classes "egc_classes" () (egs next))

(define-entry egc-op "egc_op" (op rule folds)
  "operation OP has width rule RULE; FOLDS: 1 when it folds on constants"
  (declare (type u32 op rule folds))
  (if (>= op +eg-ops+)
      (eg-fail +eg-ops+)
      (progn (setf (egs op-rule op) (+ rule (* 16 folds))) 0)))

(define-entry egc-op-names "egc_op_names" (wrap byte)
  "the operations the store knows by name: WRAP (the round's own rule) and BYTE (LDB's width)"
  (declare (type u32 wrap byte))
  (setf (egs op-wrap) wrap (egs op-byte) byte)
  0)

(define-entry egc-never-static "egc_never_static" (op)
  "in this e-graph a node of OP is never static"
  (declare (type u32 op))
  (when (< op +eg-ops+) (setf (egs op-never op) (egs generation)))
  0)

;; -- reading

(define-entry egc-find "egc_find" (c) (declare (type u32 c)) (eg-root c))
(define-entry egc-live "egc_live" (c)
  (declare (type u32 c))
  (if (< c (egs next)) (egs live c) 0))
(define-entry egc-konst "egc_konst" (c)
  "the leaf of the constant of C's class + 1, or 0"
  (declare (type u32 c))
  (let ((k (eg-konst-of c)))
    (declare (type u32 k))
    (if (= k 0) 0 (+ (egs kleaf (- k 1)) 1))))
(define-entry egc-static "egc_static" (c) (declare (type u32 c)) (eg-static-of c))
(define-entry egc-width "egc_width" (c) (declare (type u32 c)) (eg-width-of c))
(define-entry egc-nodes "egc_nodes" (c)
  "the first cell of the nodes of C's class"
  (declare (type u32 c))
  (let ((r (eg-root c)))
    (declare (type u32 r))
    (if (< r (egs next)) (egs nodes r) 0)))
(define-entry egc-car "egc_car" (k) (declare (type u32 k)) (egs car k))
(define-entry egc-cdr "egc_cdr" (k) (declare (type u32 k)) (egs cdr k))
(define-entry egc-node-op "egc_node_op" (n) (declare (type u32 n)) (egs node-op n))
(define-entry egc-node-len "egc_node_len" (n) (declare (type u32 n)) (egs node-len n))
(define-entry egc-node-arg "egc_node_arg" (n i)
  "operand I of node N; a leaf's 0: its leaf"
  (declare (type u32 n i))
  (if (= (egs node-op n) 0) (egs node-arg n) (egs args (+ (egs node-arg n) i))))
(define-entry egc-node-static "egc_node_static" (n) (declare (type u32 n)) (eg-node-static n))
(define-entry egc-best "egc_best" (c)
  "the node of the smallest term of C's class + 1; 0: the class is newer than the last rebuild"
  (declare (type u32 c))
  (let ((r (eg-root c)))
    (declare (type u32 r))
    (if (and (< r (egs next)) (= (egs best-at r) (egs rebuilds)) (/= (egs rebuilds) 0)) (egs best r) 0)))
(define-entry egc-all-classes "egc_all_classes" () (eg-all-classes))
(define-entry egc-op-classes "egc_op_classes" (op)
  "into the found classes those with a node of OP; -> how many"
  (declare (type u32 op))
  (if (and (< op +eg-ops+) (= (egs op-at op) (egs generation)))
      (eg-find-classes (egs op-classes op))
      (progn (setf (egs found) 0) 0)))
(define-entry egc-found "egc_found" (i) (declare (type u32 i)) (egs found-class i))

;; -- the jobs, and the answers to their questions

(define-entry egc-run "egc_run" ()
  "go on with the job that asked"
  (let ((job (egs job)))
    (declare (type u32 job))
    (eg-status
     (cond ((/= (egs failed) 0) +eg-done+)
           ((= job +job-add+)
            (let ((s (eg-execute 0)))
              (declare (type u32 s))
              (when (and (= s +eg-done+) (= (egs failed) 0))
                (setf (egs result) (egs stack 0) (egs job) +job-none+))
              s))
           ((= job +job-apply+) (eg-apply-walk))
           ((= job +job-rebuild+) (eg-rebuild-walk))
           ((= job +job-match+) (eg-match-group))
           (t +eg-done+)))))

(define-entry egc-tell-leaf "egc_tell_leaf" (static konst value length width)
  "the leaf asked about: STATIC 1 or 0; KONST 1 when it is an integer, VALUE (within +-2^62) of
   LENGTH bits; WIDTH: its unsigned width bound + 1, or 0"
  (declare (type u32 static konst length width) (type s64 value))
  (let ((n (egs result)))
    (declare (type u32 n))
    (setf (egs node-info n) (+ 1 (* 2 static)) (egs node-width n) width)
    (when (/= konst 0)
      (let ((k (egs konst-next)))
        (declare (type u32 k))
        (if (>= k +eg-consts+)
            (eg-fail +eg-consts+)
            (setf (egs konst-next) (+ k 1) (egs kleaf k) (egs node-arg n) (egs kvalue k) value (egs klength k) length
                  (egs node-konst n) (+ k 1)))))
    0))

(define-entry egc-tell-const "egc_tell_const" (leaf value length)
  "the fold asked about gave the integer of LEAF: the class has its constant"
  (declare (type u32 leaf length) (type s64 value))
  (let ((k (egs konst-next)))
    (declare (type u32 k))
    (if (>= k +eg-consts+)
        (eg-fail +eg-consts+)
        (progn
          (setf (egs konst-next) (+ k 1) (egs kleaf k) leaf (egs kvalue k) value (egs klength k) length
                (egs konst (egs ask-class)) (+ k 1))
          0))))

(define-entry egc-tell-hook "egc_tell_hook" (slot value)
  "the unify hook asked about binds SLOT to VALUE (a term's number + +EG-TERM+), or nothing
   (SLOT +EG-UNBOUND+): the pattern is matched again with what is known"
  (declare (type u32 slot value))
  (let ((i (egs hooks)))
    (declare (type u32 i))
    (when (< i +eg-hooks+)
      (setf (egs hook-slot i) slot (egs hook-value i) value (egs hooks) (+ i 1)))
    0))

(define-entry egc-instruction "egc_instruction" (kind x len)
  "one more instruction; -> its place"
  (declare (type u32 kind x len))
  (eg-instruction kind x len))

(define-entry egc-program "egc_program" () (egs ins-next))

(define-entry egc-add "egc_add" (from)
  "add the term of the instructions from FROM on, which are dropped; its class is EGC-RESULT"
  (declare (type u32 from))
  (setf (egs job) +job-add+ (egs pc) from (egs pc-end) (egs ins-next) (egs sp) 0
        (egs ins-next) from)
  (egc-run))

(define-entry egc-union "egc_union" (a b)
  "-> 1 when the classes of A and B were apart, 0, or 2 when the store has failed"
  (declare (type u32 a b))
  (let ((r (eg-merge a b)))
    (declare (type u32 r))
    (if (/= (egs failed) 0) 2 r)))

(define-entry egc-rebuild "egc_rebuild" ()
  (eg-close)
  (eg-all-classes)
  (setf (egs job) +job-rebuild+ (egs walk-class) 0 (egs walk-step) 0)
  (egc-run))

;; -- patterns

(define-entry egc-pattern "egc_pattern" (kind x len)
  "a pattern node whose LEN operands are the LEN patterns made last (egc-pattern-kid, in order);
   -> its number"
  (declare (type u32 kind x len))
  (let ((p (egs pat-next)))
    (declare (type u32 p))
    (if (or (>= p +eg-patterns+) (> (+ (egs kid-next) len) +eg-patterns+))
        (eg-fail +eg-patterns+)
        (progn
          (setf (egs pat-next) (+ p 1) (egs pat-kind p) kind (egs pat-x p) x (egs pat-len p) len
                (egs pat-kid p) (egs kid-next))
          (setf (egs kid-next) (+ (egs kid-next) len))
          p))))

(define-entry egc-pattern-kid "egc_pattern_kid" (p i kid)
  (declare (type u32 p i kid))
  (setf (egs kids (+ (egs pat-kid p) i)) kid)
  0)

(define-entry egc-patterns "egc_patterns" () (egs pat-next))

(define-entry egc-match "egc_match" (first len c hook)
  "match the LEN patterns from FIRST against class C, with the unify hook when HOOK is 1; the
   hits are EGC-HITS"
  (declare (type u32 first len c hook))
  (setf (egs job) +job-match+ (egs group-first) first (egs group-len) len (egs group-at) 0
        (egs group-class) c (egs group-hook) hook (egs hooks) 0 (egs hits) 0
        (egs bind-next) 1 (egs list-next) 1)
  (egc-run))

(define-entry egc-hits "egc_hits" () (egs hits))
(define-entry egc-hit-pattern "egc_hit_pattern" (i) (declare (type u32 i)) (egs hit-pattern i))
(define-entry egc-hit-list "egc_hit_list" (i) (declare (type u32 i)) (egs hit-list i))
(define-entry egc-list-binding "egc_list_binding" (l) (declare (type u32 l)) (egs list-car l))
(define-entry egc-list-rest "egc_list_rest" (l) (declare (type u32 l)) (egs list-cdr l))
(define-entry egc-binding-slot "egc_binding_slot" (b) (declare (type u32 b)) (egs bind-slot b))
(define-entry egc-binding-value "egc_binding_value" (b) (declare (type u32 b)) (egs bind-value b))
(define-entry egc-binding-rest "egc_binding_rest" (b) (declare (type u32 b)) (egs bind-rest b))
(define-entry egc-bound-konst "egc_bound_konst" (slot b)
  "the leaf of the constant of the class SLOT is bound to in B, + 1; 0: unbound, or no constant"
  (declare (type u32 slot b))
  (let ((v (eg-bound slot b)))
    (declare (type u32 v))
    (if (>= v +eg-term+) 0 (egc-konst v))))

;; -- a round

(define-entry egc-round "egc_round" ()
  "start a round: nothing to merge yet"
  (setf (egs todo-next) 0 (egs value-next) 0 (egs round-ins) (egs ins-next))
  0)

(define-entry egc-candidates "egc_candidates" (p)
  (declare (type u32 p))
  (eg-candidates p))

(define-entry egc-todo-match "egc_todo_match" (c from to slots l)
  "merge class C with the term of program FROM..TO under the first binding of list L"
  (declare (type u32 c from to slots l))
  (eg-todo-binding c from to slots (egs list-car l)))

(define-entry egc-todo-term "egc_todo_term" (c from)
  "merge class C with the term of the instructions from FROM on, kept for the round"
  (declare (type u32 c from))
  (eg-todo c from (egs ins-next) 0))

(define-entry egc-match-axiom "egc_match_axiom" (p from to slots limit)
  "every match of pattern P, LIMIT at most: its class is to merge with the term of program
   FROM..TO; -> the matches kept (an axiom with no condition, in one call)"
  (declare (type u32 p from to slots limit))
  (let ((n 0) (classes (eg-candidates p)) (base (egs sp)))
    (declare (type u32 n classes base))
    (setf (egs group-hook) 0 (egs ask-x) +eg-unbound+)
    (if (> (+ base classes) +eg-stack+)
        (eg-fail +eg-stack+)
        (progn
          (dotimes (i classes) (setf (egs stack (+ base i)) (egs found-class i)))
          (dotimes (i classes)
            (when (< n limit)
              (setf (egs bind-next) 1 (egs list-next) 1)
              (let ((c (egs stack (+ base i))))
                (declare (type u32 c))
                (let ((l (eg-match p c 0)))
                  (declare (type u32 l))
                  (loop while (and (/= l 0) (< n limit))
                        do (eg-todo-binding c from to slots (egs list-car l))
                           (setq n (+ n 1) l (egs list-cdr l)))))))))
    n))

(define-entry egc-todo-wraps "egc_todo_wraps" ()
  "(wrap w c) is c when c is known to fit w bits: each such class is to merge with c"
  (let ((op (egs op-wrap)) (classes 0) (base (egs sp)))
    (declare (type u32 op classes base))
    (when (and (/= op 0) (= (egs op-at op) (egs generation)))
      (setq classes (eg-find-classes (egs op-classes op))))
    (if (> (+ base classes) +eg-stack+)
        (eg-fail +eg-stack+)
        (progn
          (dotimes (i classes) (setf (egs stack (+ base i)) (egs found-class i)))
          (dotimes (i classes)
            (let* ((c (egs stack (+ base i))) (k (egs nodes (eg-root c))))
              (declare (type u32 c k))
              (loop while (/= k 0)
                    do (let ((n (egs car k)))
                         (declare (type u32 n))
                         (when (and (= (egs node-op n) op) (>= (egs node-len n) 2))
                           (let ((kw (eg-konst-of (egs args (egs node-arg n))))
                                 (x (egs args (+ (egs node-arg n) 1))))
                             (declare (type u32 kw x))
                             (when (and (/= kw 0) (/= (eg-width-of x) 0)
                                        (<= (- (eg-width-of x) 1) (egs kvalue (- kw 1))))
                               (let ((at (eg-instruction +ins-class+ x 0)))
                                 (declare (type u32 at))
                                 (eg-todo c at (+ at 1) 0)))))
                         (setq k (egs cdr k))))))
          0))))

(define-entry egc-todo-consts "egc_todo_consts" ()
  "a class with a constant has its leaf: each without is to merge with it"
  (let ((classes (eg-all-classes)))
    (declare (type u32 classes))
    (dotimes (i classes)
      (let* ((c (egs found-class i)) (k (egs konst c)))
        (declare (type u32 c k))
        (when (/= k 0)
          (let ((n (eg-node 0 0 (egs kleaf (- k 1)) 0)))
            (declare (type u32 n))
            (unless (and (/= n 0) (/= (egs node-class (- n 1)) 0) (= (eg-root (- (egs node-class (- n 1)) 1)) c))
              (let ((at (eg-instruction +ins-leaf+ (egs kleaf (- k 1)) 0)))
                (declare (type u32 at))
                (eg-todo c at (+ at 1) 0)))))))
    0))

(define-entry egc-apply "egc_apply" (limit)
  "do the round's merges while the e-graph has fewer than LIMIT nodes; EGC-CHANGED tells whether
   one joined two classes"
  (declare (type u32 limit))
  (setf (egs job) +job-apply+ (egs apply-at) 0 (egs apply-limit) limit (egs changed) 0 (egs walk-step) 0)
  (egc-run))

(define-entry egc-changed "egc_changed" ()
  "after EGC-APPLY; the round's own instructions are dropped"
  (setf (egs ins-next) (egs round-ins))
  (egs changed))
