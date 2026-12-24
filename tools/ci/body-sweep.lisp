;;;; body-sweep.lisp - instructions run on many states, and the edge of each comparison looked for (tools/ci/body-sweep.py).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded after an ISA's files, those of one revision. body-sweep.py says what is compared and what is no pass. Each
;;;; instruction's function and every function that it reaches are defined anew with their comparisons as probes: (< a b)
;;;; is (BS-LT site a b), which notes a - b and answers as < does. A state is a seed and a list of changes, so another
;;;; revision makes the same one from a line of text.

(defpackage :body-sweep
  (:use :cl)
  (:import-from :core #:find-isa #:isa-state #:isa-insn-list #:find-insn #:insn-name #:insn-fields #:insn-match #:insn-fn-name))
(in-package :body-sweep)

(defparameter *type* nil "the structure of the state")
(defparameter *slots* nil "((name accessor bits array-p signed-p) ...)")
(defparameter *varied* nil "those of *SLOTS* that change with every state: the scalars, and the arrays that the code names")
(defparameter *numbers* (list 0 1) "what the code compares with, and its neighbours")
(defparameter *undefined* nil)
(defparameter *globals* nil)

;; ---- the code that an instruction reaches ---------------------------------------------------------------------------

(defparameter *seen* (make-hash-table :test 'eq) "a function -> (parameters . its body with probes), or :none")
(defparameter *callees* (make-hash-table :test 'eq) "a function -> what it calls")
(defparameter *walking* nil "the function that is read")
(defparameter *calls* nil)
(defparameter *names* (make-hash-table :test 'equal) "each symbol's name in the code")
(defparameter *sites* (make-array 65536 :initial-element nil) "a comparison -> (function number-in-it operator form)")
(defparameter *in-function* (make-hash-table :test 'eq) "a function -> how many comparisons of it are read")
(defparameter *nsites* 0)

(defun body-of (f)
  "the parameters and the forms of the function F, or nil"
  (and (symbolp f) (fboundp f) (not (macro-function f)) (%fn-lambda f)))

(defun ours-p (f)
  "is F a name of the ISA's files? CORE's and the reader's are taken as they are: both revisions load the same"
  (let ((p (and (symbolp f) (symbol-package f))))
    (and p (not (member (package-name p) '("CORE" "COMMON-LISP" "KEYWORD" "LIB" "CTIL" "BODY-SWEEP") :test #'string=)))))

(defun note-number (x)
  (when (integerp x) (dolist (y (list (1- x) x (1+ x) (- x))) (pushnew y *numbers*))))

(defun site (op form)
  "a new comparison of the function that is read"
  (let ((n *nsites*))
    (when (>= n (length *sites*)) (error "body-sweep: more than ~D comparisons" (length *sites*)))
    (setf (aref *sites* n) (list *walking* (gethash *walking* *in-function* 0) op form) *nsites* (1+ n))
    (incf (gethash *walking* *in-function* 0))
    n))

(defun probed (op form args)
  "the comparison (OP . ARGS), FORM before it was read, as a probe"
  (mapc #'note-number args)
  (let ((n (site op form)))
    (case op
      (zerop `(bs-eq ,n ,(first args) 0))
      (minusp `(bs-lt ,n ,(first args) 0))
      (plusp `(bs-gt ,n ,(first args) 0))
      (t (if (= (length args) 2)
             (list* (ecase op (< 'bs-lt) (> 'bs-gt) (<= 'bs-le) (>= 'bs-ge) (= 'bs-eq) (/= 'bs-ne) (eql 'bs-eql) (min 'bs-min) (max 'bs-max))
                    n args)
             `(bs-many ,n #',op ,@args))))))

(defun note-symbol (x)
  (when (and x (not (keywordp x)) (symbol-package x))
    (let ((s (symbol-name x)))
      (setf (gethash s *names*) t)
      (when (and (> (length s) 2) (char= (char s 0) #\*) (char= (char s (1- (length s))) #\*) (boundp x) (ours-p x))
        (pushnew x *globals*)))))
(defun note-head (f)
  (note-symbol f)
  (when (and (ours-p f) (not (macro-function f)) (not (special-operator-p f)))
    (pushnew f *calls*)))

(defparameter *local-macros* nil "the MACROLET definitions around the form that is read; CORE's %ISA is one")
(defmacro expand-here (x &environment env) `',(macroexpand-1 x env))
(defun expanded (x) (eval `(macrolet ,*local-macros* (expand-here ,x))))

(defun walk-all (l) (if (consp l) (cons (walk (car l)) (walk-all (cdr l))) l))
(defun walk-body (l) (mapcar (lambda (x) (if (and (consp x) (eq (car x) 'declare)) x (walk x))) l))
(defun walk-binding (b) (if (consp b) (list* (first b) (walk-all (rest b))) b))
(defun walk-place (p)
  (cond ((not (and (consp p) (symbolp (car p)))) (walk p))
        (t (note-head (car p)) (cons (car p) (walk-all (cdr p))))))

(defun walk (x)
  "X with its comparisons as probes, the macros of the ISA's files and of CORE expanded"
  (cond ((symbolp x) (note-symbol x) x)
        ((atom x) x)
        ((and (consp (car x)) (eq (caar x) 'lambda)) (cons (list* 'lambda (cadar x) (walk-body (cddar x))) (walk-all (cdr x))))
        ((not (symbolp (car x))) (walk-all x))
        (t (let ((op (car x)))
             (case op
               ((quote declare go) x)
               (function (cond ((and (consp (second x)) (eq (car (second x)) 'lambda))
                                `(function (lambda ,(second (second x)) ,@(walk-body (cddr (second x))))))
                               (t (when (symbolp (second x)) (note-head (second x))) x)))
               (lambda (list* 'lambda (second x) (walk-body (cddr x))))
               ((let let*) (list* op (mapcar #'walk-binding (second x)) (walk-body (cddr x))))
               ((multiple-value-bind destructuring-bind) (list* op (second x) (walk (third x)) (walk-body (cdddr x))))
               ((dotimes dolist) (list* op (list* (first (second x)) (walk-all (rest (second x)))) (walk-body (cddr x))))
               ((do do*) (list* op (mapcar #'walk-binding (second x)) (walk-all (third x)) (walk-body (cdddr x))))
               ((flet labels) (list* op (mapcar (lambda (f) (list* (first f) (second f) (walk-body (cddr f)))) (second x)) (walk-body (cddr x))))
               (macrolet (let ((*local-macros* (append (second x) *local-macros*))) (cons 'locally (walk-body (cddr x)))))
               (the (list 'the (second x) (walk (third x))))
               ((block return-from) (list* op (second x) (walk-all (cddr x))))
               ((case ecase)
                (let ((keys (case-keys x)))
                  (mapc #'note-number keys)
                  (list* op
                         (if (every #'integerp (remove t keys))
                             (let ((n (site 'case x))) `(bs-case ,n ,(walk (second x)) ',keys))
                             (walk (second x)))
                         (mapcar (lambda (c) (cons (car c) (walk-all (cdr c)))) (cddr x)))))
               (cond (cons 'cond (mapcar #'walk-all (cdr x))))
               (setf (cons op (loop for (p v) on (cdr x) by #'cddr collect (walk-place p) collect (walk v))))
               ((incf decf pop) (list* op (walk-place (second x)) (walk-all (cddr x))))
               ((push pushnew) (list op (walk (second x)) (walk-place (third x))))
               ((< > <= >= = /= eql min max zerop minusp plusp)
                (if (or (cddr x) (member op '(zerop minusp plusp)))
                    (probed op x (walk-all (cdr x)))
                    (cons op (walk-all (cdr x)))))
               (t (cond ((and (or (assoc op *local-macros*) (macro-function op)) (symbol-package op) (string/= (package-name (symbol-package op)) "COMMON-LISP"))
                         (note-symbol op)
                         (walk (expanded x)))
                        (t (note-head op) (cons op (walk-all (cdr x)))))))))))

(defun case-keys (x)
  "the keys of the CASE form X, T for its last clause's"
  (loop for c in (cddr x) append (cond ((member (car c) '(t otherwise)) (list t)) ((listp (car c)) (car c)) (t (list (car c))))))

(defun reach (f)
  "F and what it calls, each read once: *SEEN*"
  (unless (gethash f *seen*)
    (let ((b (body-of f)))
      (setf (gethash f *seen*) :none)
      (if (null b)
          (pushnew f *undefined*)
          (let* ((*walking* f) (*calls* nil) (body (walk-body (cdr b))))
            (setf (gethash f *seen*) (cons (car b) body) (gethash f *callees*) *calls*)
            (mapc #'reach *calls*))))))

(defun closure-of (f)
  "F and every function under it"
  (let ((out nil))
    (labels ((go-in (g) (unless (member g out :test #'eq) (push g out) (mapc #'go-in (gethash g *callees*)))))
      (go-in f))
    out))

;; ---- the probes -----------------------------------------------------------------------------------------------------

(defparameter *near* nil "a comparison -> what this instruction met: bits 0 1 2 for a - b = -1 0 1, 3 for less, 4 for more")
(defparameter *ever* nil "*NEAR* of all the instructions so far: an edge that another one met is not looked for again")
(defparameter *run* nil "the case that runs: (word seed changes)")
(defparameter *met-in* nil "a comparison -> the first and the last case that met it")
(defparameter *below* nil "a comparison -> the largest a - b under -1")
(defparameter *above* nil "a comparison -> the smallest a - b over 1")
(defparameter *keys* nil "a CASE -> the keys that it met")
(defparameter *want* -1 "the comparison that a search looks at")
(defparameter *visit* 0 "which of its visits")
(defparameter *got* nil "a - b there")

(defun met-here (n)
  (let ((l (aref *met-in* n)))
    (cond ((null l) (setf (aref *met-in* n) (list *run* *run*)))
          (t (setf (second l) *run*)))))
(defun note (n a b)
  (met-here n)
  (when (and (integerp a) (integerp b))
    (let* ((d (- a b)) (m (aref *near* n)))
      (cond ((<= -1 d 1) (setf (aref *near* n) (logior m (ash 1 (1+ d)))))
            ((< d 0) (setf (aref *near* n) (logior m 8) (aref *below* n) (if (aref *below* n) (max d (aref *below* n)) d)))
            (t (setf (aref *near* n) (logior m 16) (aref *above* n) (if (aref *above* n) (min d (aref *above* n)) d))))
      (when (= n *want*)
        (when (= *visit* 0) (setq *got* d))
        (setq *visit* (1- *visit*))))))
(defun bs-lt (n a b) (note n a b) (< a b))
(defun bs-gt (n a b) (note n a b) (> a b))
(defun bs-le (n a b) (note n a b) (<= a b))
(defun bs-ge (n a b) (note n a b) (>= a b))
(defun bs-eq (n a b) (note n a b) (= a b))
(defun bs-ne (n a b) (note n a b) (/= a b))
(defun bs-eql (n a b) (note n a b) (eql a b))
(defun bs-min (n a b) (note n a b) (min a b))
(defun bs-max (n a b) (note n a b) (max a b))
(defun bs-many (n f &rest args) (loop for (a b) on args while b do (note n a b)) (apply f args))
(defun bs-case (n x keys) (met-here n) (pushnew (if (member x keys) x t) (aref *keys* n)) x)

(defun clear-probes ()
  (if *ever* (dotimes (n *nsites*) (setf (aref *ever* n) (logior (aref *ever* n) (aref *near* n))))
      (setq *ever* (make-array *nsites* :initial-element 0)))
  (setq *near* (make-array *nsites* :initial-element 0) *below* (make-array *nsites* :initial-element nil)
        *above* (make-array *nsites* :initial-element nil) *keys* (make-array *nsites* :initial-element nil)
        *met-in* (make-array *nsites* :initial-element nil)))

(defun missing-keys (n) (remove-if (lambda (k) (member k (aref *keys* n))) (case-keys (fourth (aref *sites* n)))))
(defun equality-p (n) (member (third (aref *sites* n)) '(= /= eql zerop)))
(defun met-all-p (n &optional (m (aref *near* n)))
  "was each value that comparison N asks for met? An equality: equal and not; an order: a - b = -1, 0 and 1; a CASE: each key"
  (cond ((eq (third (aref *sites* n)) 'case) (null (missing-keys n)))
        ((equality-p n) (and (logtest m 2) (logtest m 29)))
        (t (= (logand m 7) 7))))

;; ---- states ---------------------------------------------------------------------------------------------------------

(defconstant +64+ #xFFFFFFFFFFFFFFFF)
(defparameter *r* 1)
(defun rnd (n)
  "a number under N (splitmix64)"
  (setq *r* (logand (+ *r* #x9E3779B97F4A7C15) +64+))
  (let* ((z *r*)
         (z (logand (* (logxor z (ash z -30)) #xBF58476D1CE4E5B9) +64+))
         (z (logand (* (logxor z (ash z -27)) #x94D049BB133111EB) +64+)))
    (mod (logxor z (ash z -31)) n)))
(defun rnd-bits (w) (let ((v 0)) (loop for p from 0 below w by 32 do (setq v (logior (ash v 32) (rnd 4294967296)))) (ldb (byte w 0) v)))
(defparameter *number-table* #(0))
(defun value (w)
  "W bits: at random; a small number; a number that the code compares with; the end of a power of two; or halves made so"
  (case (rnd 8)
    ((0 1) (rnd-bits w))
    (2 (ldb (byte w 0) (- (rnd 9) 4)))
    (3 (ldb (byte w 0) (aref *number-table* (rnd (length *number-table*)))))
    (4 (ldb (byte w 0) (+ (ash 1 (rnd w)) (- (rnd 3) 1))))
    (t (if (<= w 8) (rnd-bits w) (let* ((h (ash w -1)) (low (value h))) (logior (ash (value (- w h)) h) low))))))
(defun signed (w x) (if (logbitp (1- w) x) (- x (ash 1 w)) x))

(defun type-width (ty)
  "-> the bits of an integer type, and whether it is signed; nil for anything else"
  (cond ((eq ty 'bit) (values 1 nil))
        ((and (consp ty) (member (car ty) '(unsigned-byte signed-byte)) (integerp (second ty))) (values (second ty) (eq (car ty) 'signed-byte)))
        ((and (symbolp ty) (let ((s (symbol-name ty))) (and (> (length s) 1) (find (char s 0) "US") (every #'digit-char-p (subseq s 1)))))
         (values (parse-integer (subseq (symbol-name ty) 1)) (char= (char (symbol-name ty) 0) #\S)))))

(defun read-slots (type)
  "*SLOTS* of the structure TYPE; what holds no integers is told"
  (setq *type* type *slots* nil)
  (dolist (s (get type '%struct-slots))
    (let* ((name (first s)) (ty (third s))
           (acc (intern (format nil "~A~A" (or (get type '%struct-conc) "") name) (symbol-package type)))
           (array (and (consp ty) (member (car ty) '(simple-array array)) t)))
      (multiple-value-bind (w sg) (type-width (if array (second ty) ty))
        (if w
            (push (list name acc w array sg) *slots*)
            (format t "other ~A~%" name)))))
  (setq *slots* (nreverse *slots*)))

(defparameter *drawn* nil "((name bits) ...): the global variables that belong to the state; BITS nil: what the array's elements have")
(defun read-drawn ()
  "*SLOTS* with the variables of *DRAWN* that the code names"
  (dolist (d *drawn*)
    (let ((x (find (first d) *globals* :key #'symbol-name :test #'string-equal)))
      (when x
        (let* ((v (symbol-value x)) (array (and (arrayp v) t)))
          (multiple-value-bind (w sg) (type-width (or (second d) (and array (array-element-type v))))
            (unless (and w (if array (vectorp v) (integerp v)))
              (error "body-sweep: --drawn ~A: say the bits, ~A:16; only a number and a vector of numbers can be drawn" x x))
            (setq *slots* (append *slots* (list (list x x w array sg))))
            (format t "drawn ~A~%" x)))))))

(defun named-p (s) (or (gethash (symbol-name (first s)) *names*) (gethash (symbol-name (second s)) *names*)))
(defun drawn-p (s) (eq (first s) (second s)))
(defun getter (s) (if (drawn-p s) (lambda (cpu) (declare (ignore cpu)) (symbol-value (first s))) (symbol-function (second s))))
(defun setter (s) (if (drawn-p s) (lambda (v cpu) (declare (ignore cpu)) (setf (symbol-value (first s)) v)) (fdefinition (list 'setf (second s)))))
(defun get-slot (cpu s) (funcall (getter s) cpu))
(defun typed (s v) (let ((v (ldb (byte (third s) 0) v))) (if (fifth s) (signed (third s) v) v)))
(defun mix (h x)
  "the number H with X after it, 64 bits of X at a time, each through splitmix64's last steps: a bit's difference
   reaches all bits before the next value comes, so two differences do not cancel each other (a product alone keeps
   one of the top bit there, and the next one takes it away)"
  (loop
    (let* ((z (logand (+ (logxor h (logand x +64+)) #x9E3779B97F4A7C15) +64+))
           (z (logand (* (logxor z (ash z -30)) #xBF58476D1CE4E5B9) +64+))
           (z (logand (* (logxor z (ash z -27)) #x94D049BB133111EB) +64+)))
      (setq h (logxor z (ash z -31)) x (ash x -64)))
    (when (or (= x 0) (= x -1)) (return h))))

(defparameter *base-seed* nil)
(defparameter *base* nil "the state of *BASE-SEED*: a vector or a number for each of *VARIED*")
(defparameter *cpu* nil)
(defparameter *arrays* nil "for each of *VARIED* its array, nil for a scalar")
(defparameter *getters* nil)
(defparameter *setters* nil)
(defparameter *salt* 0 "what guest memory holds depends on it")

(defparameter *stored* nil "((slot index bits [small]) ...): the only bits of an element that are ever set; SMALL: that the states set")
(defun masked (s i v)
  "V as the element I of the slot S may hold it"
  (dolist (m *stored* (typed s v))
    (when (and (string-equal (first m) (symbol-name (first s))) (= (second m) i)) (return (typed s (logand v (third m)))))))

(defun calm-value (w)
  "nought, or a small number, or now and then any: no flag of an accumulator is raised by these"
  (case (rnd 6) (0 (ldb (byte w 0) (- (rnd 9) 4))) (1 (if (= 0 (rnd 6)) (value w) (ldb (byte w 0) (rnd 200)))) (t 0)))
(defun make-base (seed)
  "one state of four is calm"
  (unless (eql seed *base-seed*)
    (setq *r* (* (1+ seed) 7919) *base-seed* seed)
    (setq *base* (mapcar (lambda (s a &aux (value (if (= (mod seed 4) 3) #'calm-value #'value)))
                           (if a
                               (let ((v (make-array (length a)))) (dotimes (i (length a) v) (setf (aref v i) (masked s i (funcall value (third s))))))
                               (masked s 0 (funcall value (third s)))))
                         *varied* *arrays*))))
(defun set-state (seed changes)
  "the state of SEED, then each (slot-number index value) of CHANGES"
  (make-base seed)
  (setq *salt* seed)
  (loop for b in *base* for a in *arrays* for f in *setters* do (if a (replace a b) (funcall f b *cpu*)))
  (dolist (c changes)
    (let ((a (nth (first c) *arrays*)))
      (if a (setf (aref a (second c)) (third c)) (funcall (nth (first c) *setters*) (third c) *cpu*)))))

(defparameter *events* 0)
(defparameter *show* nil)
(defun text-hash (x) (let ((h 5)) (loop for c across (let ((*print-pretty* nil)) (format nil "~S" x)) do (setq h (mix h (char-code c)))) h))
(defun event (&rest args)
  (when *show* (format t "  event~{ ~X~}~%" args))
  (dolist (a args) (setq *events* (mix *events* (if (integerp a) a (text-hash a))))))
(defun loaded (n a)
  (event 'load n a)
  (case (ldb (byte 4 9) (mix (mix 7 *salt*) a))         ; five of sixteen are the edges themselves
    (0 0) (1 (1- (ash 1 n))) (2 (ash 1 (1- n))) (3 1) (4 (1- (ash 1 (1- n))))
    (t (ldb (byte n 0) (logxor (mix (mix 11 *salt*) a) (ash (mix (mix 5 *salt*) a) 64))))))

(defun state-hash ()
  "a number of all that the instruction may have changed, and of its accesses"
  (let ((h (mix *events* 3)))
    (loop for a in *arrays* for g in *getters*
          do (if a (dotimes (i (length a)) (setq h (mix h (aref a i)))) (setq h (mix h (funcall g *cpu*)))))
    h))
(defun global-hashes ()
  "a number of each variable that no state varies"
  (loop for g in *globals* unless (find g *slots* :key #'first) collect (cons g (text-hash (symbol-value g)))))
(defun tell-moved (before)
  "the variables that the instructions changed since BEFORE: what a later case reads there an earlier one left"
  (loop for (g . h) in before for (nil . now) in (global-hashes) do (unless (= h now) (format t "moved ~A~%" g))))
(defun rest-hash ()
  "a number of the arrays that no state changes: the code does not name them"
  (let ((h 9))
    (dolist (s *slots* h) (unless (member s *varied*) (let ((a (get-slot *cpu* s))) (dotimes (i (length a)) (setq h (mix h (aref a i)))))))))

(defparameter *insn* nil "(name function fields match)")
(defparameter *value* t "compare what the instruction's function returns? (--no-value: no)")
(defun value-of (v) (cond ((integerp v) v) ((null v) 'nothing) (t 'something)))
(defun run-case (word seed changes)
  (set-state seed changes)
  (setq *events* 1 *run* (list word seed changes))
  (let ((v (funcall (second *insn*) *cpu* word))) (when *value* (event 'value (value-of v)))))

(defun show-case (word seed changes)
  (set-state seed changes)
  (let ((before (mapcar (lambda (a g) (if a (copy-seq a) (funcall g *cpu*))) *arrays* *getters*)) (*show* t))
    (setq *events* 1)
    (let ((v (value-of (funcall (second *insn*) *cpu* word)))) (when *value* (format t "  value ~A~%" v)))
    (loop for s in *varied* for b in before for a in *arrays* for g in *getters*
          do (if a
                 (dotimes (i (length a)) (unless (= (aref a i) (aref b i)) (format t "  ~A ~D: ~X -> ~X~%" (first s) i (aref b i) (aref a i))))
                 (unless (eql b (funcall g *cpu*)) (format t "  ~A: ~X -> ~X~%" (first s) b (funcall g *cpu*)))))))

;; ---- an instruction's cases -----------------------------------------------------------------------------------------

(defun function-of (isa name)
  "the function of the instruction NAME of ISA, in the package that its DEFINSN stood in"
  (or (some (lambda (p) (let ((f (let ((*package* p)) (insn-fn-name isa name)))) (and (fboundp f) f)))
            (list (symbol-package name) (symbol-package isa)))
      (error "body-sweep: no function for ~S of ~S" name isa)))
(defun word-of (values)
  "the word with VALUES in the instruction's fields"
  (let ((w (fourth *insn*)))
    (loop for (nil pos width) in (third *insn*) for v in values do (setq w (dpb v (byte width pos) w)))
    w))
(defun field-bits () (reduce #'+ (mapcar #'third (third *insn*)) :initial-value 0))
(defun field-values (k)
  "the fields' values of case K: every one of all together up to 10 bits, else each field's own in turn, then at random"
  (if (<= (field-bits) 10)
      (mapcar (lambda (f) (prog1 (ldb (byte (third f) 0) k) (setq k (ash k (- (third f)))))) (third *insn*))
      (loop for f in (third *insn*) for j from 0
            collect (if (< k (ash 1 (min 10 (third f)))) (mod (+ k (* j 7)) (ash 1 (third f))) (value (third f))))))
(defun field-ends ()
  "the values of more fields than one at their ends together, which no field's own turn gives (an immediate in two
   halves): all 0, all ones, and each 1 or all ones with the others 0"
  (let ((ones (mapcar (lambda (f) (1- (ash 1 (third f)))) (third *insn*))))
    (list* (mapcar (constantly 0) ones) ones
           (loop for o in ones for j from 0
                 append (loop for v in (list 1 o) collect (loop for i below (length ones) collect (if (= i j) v 0)))))))

(defparameter *left* nil "((instruction slot index) ...): what is told already")
(defun check-stored ()
  "what the instruction leaves in an element that *STORED* names has to be within its bits as well: then these bits stay
   the only ones, whatever runs after what"
  (dolist (m (remove-if #'fourth *stored*))
    (let ((j (position (first m) *varied* :key (lambda (s) (symbol-name (first s))) :test #'string-equal)))
      (when j
        (let* ((a (nth j *arrays*)) (v (if a (aref a (second m)) (funcall (nth j *getters*) *cpu*))) (key (list (first *insn*) (first m) (second m))))
          (unless (or (= v (typed (nth j *varied*) (logand v (third m)))) (member key *left* :test #'equal))
            (push key *left*)
            (format t "left ~A ~A.~D=~X~%" (first *insn*) (string-upcase (first m)) (second m) v)))))))

(defun told-run (word seed changes)
  (run-case word seed changes)
  (check-stored)
  (format t "c ~A ~X ~D ~A ~X~%" (first *insn*) word seed (or changes "()") (state-hash)))

(defparameter *coordinates* nil "((slot-number index position width) ...): each word of the state that the code names, and its halves")
(defun coordinates ()
  (loop for s in *varied* for a in *arrays* for j from 0
        when (named-p s)
          append (loop for i below (if a (length a) 1)
                       append (cons (list j i 0 (third s)) (and (= (third s) 32) (list (list j i 0 16) (list j i 16 16)))))))
(defun change-at (changes j i) (find-if (lambda (c) (and (= (first c) j) (= (second c) i))) changes))
(defun element (seed changes j i)
  (make-base seed)
  (let ((c (change-at changes j i)) (b (nth j *base*)))
    (cond (c (third c)) ((vectorp b) (aref b i)) (t b))))
(defun part (seed changes co)
  "the value of the coordinate CO, signed"
  (signed (fourth co) (ldb (byte (fourth co) (third co)) (element seed changes (first co) (second co)))))
(defun changed (seed changes co v)
  "CHANGES with V, signed, in the coordinate CO"
  (destructuring-bind (j i pos w &rest step) co
    (declare (ignore step))
    (cons (list j i (masked (nth j *varied*) i (dpb v (byte w pos) (element seed changes j i))))
          (remove (change-at changes j i) changes))))

(defun distance (word seed changes n visit)
  "a - b of the comparison N at its VISIT-th visit, nil where it is not met"
  (setq *want* n *visit* visit *got* nil)
  (run-case word seed changes)
  (setq *want* -1)
  *got*)

(defun coins (a b r)
  "the X, the smallest that is not negative, with A * X + B * Y = R for some Y; nil when there is none"
  (let ((u 1) (v 0) (g a) (h b))
    ;; Euclid's: g = u * A modulo B, h = v * A modulo B
    (loop until (= h 0) do (multiple-value-bind (q m) (floor g h) (psetq g h h m u v v (- u (* q v)))))
    (and (/= g 0) (= (mod r g) 0) (mod (* u (floor r g)) (abs (floor b g))))))

(defun seek (n target word seed visit changes)
  "from the state of SEED with CHANGES, a state in which comparison N meets a - b = TARGET: T when there is one. The slope
   of a - b in each coordinate, by the first step that shows one (a shift hides a step of one); then two coordinates at once that reach the target exactly (COINS);
   then each alone, from the steepest to the flattest, as near as it goes; and again from there"
  (let* ((visit (if (distance word seed changes n visit) visit 0)) (d (distance word seed changes n visit)))
    (labels ((found ()
               (when (eql d target)
                 (told-run word seed changes)
                 (return-from seek t)))
             (limit (co) (ash 1 (1- (fourth co))))
             (try (c)
               (let ((e (distance word seed c n visit)))
                 (when (and e (< (abs (- e target)) (abs (- d target)))) (setq d e changes c))
                 (found)))
             (moved (c co by)
               "C with BY steps more in the coordinate CO: (slot index position width step)"
               (let ((w (+ (part seed c co) (* by (fifth co))))) (and (< (- -1 (limit co)) w (limit co)) (changed seed c co w))))
             (stepped (co step)
               "(how much this step in CO changes a - b . CO with the step), nil when it does not"
               (let* ((co (append co (list step)))
                      (up (if (< (+ (part seed changes co) step) (limit co)) 1 -1))
                      (c (moved changes co up))
                      (e (and c (distance word seed c n visit))))
                 (and e (/= e d) (cons (* up (- e d)) co))))
             (slope (co)
               (or (stepped co 1)
                   (let ((big (stepped co (ash (limit co) -2))))
                     ;; a large step does nothing: smaller ones are not tried
                     (and big (or (some (lambda (step) (and (< step (ash (limit co) -2)) (stepped co step))) '(16 128 1024 65536))
                                  big)))))
             (two (a b)
               (let ((x (coins (car a) (car b) (- target d))))
                 (when x
                   (let ((period (abs (floor (car b) (gcd (car a) (car b))))))
                     (dolist (x (list x (- x period)))
                       (let* ((c (moved changes (cdr a) x))
                              (c (and c (moved c (cdr b) (floor (- target d (* (car a) x)) (car b))))))
                         (when c (try c)))))))))
      (dotimes (pass 6 nil)
        (when (null d) (return nil))
        (found)
        (let ((slopes nil) (start d))
          (dolist (co *coordinates*) (let ((s (slope co))) (when s (push s slopes))))
          (when (null slopes) (return nil))
          (dotimes (k 40)
            (let ((a (nth (rnd (length slopes)) slopes)) (b (nth (rnd (length slopes)) slopes)))
              (unless (equal (subseq (cdr a) 0 2) (subseq (cdr b) 0 2)) (two a b))))
          (dolist (s (sort slopes #'> :key (lambda (s) (abs (car s)))))
            (let* ((co (cdr s)) (v (part seed changes co))
                   (by (max (ceiling (- (- (limit co)) v) (fifth co))
                            (min (floor (- (1- (limit co)) v) (fifth co)) (truncate (- target d) (car s))))))
              (when (/= by 0) (try (moved changes co by)))))
          (when (= d start) (return nil)))))))

(defun read-insn (isa name)
  (let ((i (find-insn isa name)))
    (setq *insn* (list name (function-of isa name) (insn-fields i) (insn-match i)))))

(defparameter *with* nil "states that the caller names: (instruction (slot index value) ...)")
(defun named-changes (l)
  (loop for (name i v) in l collect (list (or (position name *varied* :key (lambda (s) (symbol-name (first s))) :test #'string-equal)
                                              (error "body-sweep: ~A is no slot that the states vary" name))
                                          i v)))

(defun sweep (isa name count efforts seed0)
  "COUNT states of the instruction NAME, at least two for each value of its fields together where they have 10 bits or
   less, those of *WITH*, then up to EFFORTS searches for each edge that no state met"
  (read-insn isa name)
  (clear-probes)
  (format t "in ~A~%" name)
  (dotimes (k (max count (if (<= (field-bits) 10) (* 2 (ash 1 (field-bits))) 0)))
    (setq *r* (+ seed0 k))
    (let ((word (word-of (field-values k)))) (told-run word (+ seed0 k) nil)))
  (when (> (field-bits) 10)
    (loop for v in (field-ends) for k from 0
          do (dotimes (j 4) (told-run (word-of v) (+ seed0 50000 (* 4 k) j) nil))))
  (loop for (n . l) in *with* for k from 0
        do (when (string-equal n (symbol-name name))
             (let ((c (named-changes l)))
               ;; the rest of the state differs in each: a coprocessor is not always usable
               (dotimes (j 16) (let ((word (word-of (field-values (+ j (ash j -3)))))) (told-run word (+ seed0 (* 16 k) j) c))))))
  (dotimes (n *nsites*)
    (unless (or (eql 0 (aref *near* n)) (met-all-p n (logior (aref *near* n) (aref *ever* n))))
      (dolist (target (if (equality-p n) '(0) '(0 -1 1)))
        (dotimes (k efforts)
          (when (logtest (logior (aref *near* n) (aref *ever* n)) (ash 1 (1+ target))) (return))
          (let ((seed (+ seed0 k 100000 (* 131 n))))
            (setq *r* seed)
            ;; from a case that met it, or from any
            (if (logbitp 0 k)
                (destructuring-bind (word seed changes) (nth (rnd 2) (aref *met-in* n)) (seek n target word seed (rnd 3) changes))
                (seek n target (word-of (field-values (rnd 100000))) seed (rnd 3) nil)))))))
  (dotimes (n *nsites*)
    (when (or (/= 0 (aref *near* n)) (aref *keys* n))
      (destructuring-bind (f k op form) (aref *sites* n)
        (let ((text (let ((*print-pretty* nil) (*print-gensym* nil)) (format nil "~S" (plain form)))))
          (format t "s ~A ~A ~D ~A ~A ~D ~A ~A ~A | ~A~%" name f k op (if (met-all-p n) "ok" "no") (aref *near* n)
                  (aref *below* n) (aref *above* n) (or (and (eq op 'case) (missing-keys n)) "-")
                  (subseq text 0 (min 90 (length text)))))))))

;; ---- what the driver asks -------------------------------------------------------------------------------------------

(defun scope (isa) (setq *local-macros* `((core::%isa () '',isa))))
(defun plain (x)
  "X with its uninterned symbols (GENSYM) by one name"
  (cond ((symbolp x) (if (or (null x) (symbol-package x)) x :g)) ((atom x) x) (t (cons (plain (car x)) (plain (cdr x))))))

(defun held-by (x held)
  "a number of what the constants and variables in the code X hold: another number in a DEFCONSTANT or a table changes no
   letter of the functions that read it. HELD: the numbers found so far"
  (cond ((consp x) (logand (+ (held-by (car x) held) (held-by (cdr x) held)) +64+))
        ((not (and (symbolp x) (ours-p x) (boundp x))) 0)
        ((gethash x held))
        (t (setf (gethash x held)
                 (let ((text (let ((*print-pretty* nil)) (format nil "~S" (list x (symbol-value x))))))
                   (if (search "#<" text) 0 (text-hash text))))))) ; an object's print is no two times the same

(defun list-code (isa)
  "a line for each instruction of ISA: its name, its function's own, and a number of all the code that it reaches"
  (scope isa)
  (let ((own (make-hash-table :test 'eq)) (held (make-hash-table :test 'eq)))
    (dolist (i (isa-insn-list isa))
      (let ((f (function-of isa (insn-name i))))
        (reach f)
        (format t "i ~S ~X~%" (insn-name i)
                (reduce (lambda (a b) (logand (+ a b) +64+))
                        (mapcar (lambda (g)
                                  (or (gethash g own)
                                      (let ((body (if (consp (gethash g *seen*)) (cdr (gethash g *seen*)))))
                                        (setf (gethash g own) (logand (+ (text-hash (plain (list g body))) (held-by body held)) +64+)))))
                                (closure-of f))))))))

(defun prepare (isa names &optional numbers slots)
  "the functions of the instructions NAMES of ISA with their probes in place, and the state. NUMBERS and SLOTS: what the
   other side's states were made of, for the same ones here"
  (scope isa)
  (dolist (n names) (reach (function-of isa n)))
  (read-slots (isa-state (find-isa isa)))
  (read-drawn)
  (maphash (lambda (f b)
             ;; a slot's own accessor stays as it is
             (when (and (consp b) (not (find f *slots* :key #'second)))
               (setf (symbol-function f) (eval `(lambda ,(car b) ,@(cdr b))))))
           *seen*)
  (setq *number-table* (coerce (or numbers (sort (copy-list *numbers*) #'<)) 'vector))
  (setq *varied* (remove-if-not (lambda (s) (if slots (member (symbol-name (first s)) slots :test #'string=) (or (not (fourth s)) (named-p s))))
                                *slots*))
  ;; an array that only this side's code names has to be varied as well
  (when slots
    (dolist (s *slots*) (when (and (fourth s) (named-p s) (not (member s *varied*))) (format t "unvaried ~A~%" (first s)))))
  (setq *cpu* (funcall (symbol-function (intern (format nil "MAKE-~A" *type*) (symbol-package *type*)))))
  (setq *arrays* (mapcar (lambda (s) (and (fourth s) (get-slot *cpu* s))) *varied*)
        *getters* (mapcar #'getter *varied*)
        *setters* (mapcar #'setter *varied*)
        *coordinates* (coordinates))
  (dolist (s *slots*)
    (unless (member s *varied*) (let ((a (get-slot *cpu* s))) (dotimes (i (length a)) (setf (aref a i) (typed s (* (+ i 3) 11400714819323198485)))))))
  (dolist (n '(8 16 32 64 128))
    (let ((n n) (rd (find-symbol (format nil "HOST-MEM-READ~D" n) :core)) (wr (find-symbol (format nil "HOST-MEM-WRITE~D" n) :core)))
      (when (and rd (fboundp rd)) (setf (symbol-function rd) (lambda (a) (loaded n a))))
      (when (and wr (fboundp wr)) (setf (symbol-function wr) (lambda (a v) (event 'store n a v) v)))))
  (format t "varied~{ ~A~}~%" (mapcar #'first *varied*))
  (format t "numbers~{ ~D~}~%" (coerce *number-table* 'list))
  (format t "pattern~{ ~A~}~%" (mapcar #'first (remove-if (lambda (s) (member s *varied*)) *slots*)))
  (loop for (g . h) in (global-hashes) do (format t "global ~A ~X~%" g h))
  (dolist (u *undefined*) (format t "undefined ~A~%" u))
  (clear-probes))

(defun find-cases (isa names count efforts seed0)
  (prepare isa names)
  (let ((h (rest-hash)) (globals (global-hashes)))
    (dolist (n names) (sweep isa n count efforts seed0))
    (tell-moved globals)
    (format t "rest ~A~%" (if (= h (rest-hash)) "same" "changed"))))

(defun each-case (isa cases f)
  (let ((name nil))
    (loop for (n . c) in cases
          do (unless (eq name n) (read-insn isa n) (setq name n))
             (apply f c))))
(defun replay (isa names numbers slots cases)
  "each of CASES, (name word seed changes): its line again"
  (prepare isa names numbers slots)
  (let ((h (rest-hash)) (globals (global-hashes)))
    (each-case isa cases #'told-run)
    (tell-moved globals)
    (format t "rest ~A~%" (if (= h (rest-hash)) "same" "changed"))))
(defun show-cases (isa names numbers slots cases)
  (prepare isa names numbers slots)
  (each-case isa cases (lambda (word seed changes)
                         (format t "~A ~X seed ~D ~A~%" (first *insn*) word seed changes)
                         (show-case word seed changes))))
