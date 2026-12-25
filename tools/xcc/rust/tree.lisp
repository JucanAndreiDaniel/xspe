;;;; tree.lisp - the Rust front end's tree and the grammar's predicates and actions
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The tree is a structure of arrays. A node has a kind, flags, the tokens that it covers (from T0 to
;;;; before T1), the token of its operator, and its children (N entries of *LST* from FIRST). Node 0 is no
;;;; one's. The grammar builds it with a stack of nodes and a stack of marks: an action opens a mark, and
;;;; another closes it as a node whose children are what was pushed since.

(in-package :xcc.rust)

;;; ---- shared macros ------------------------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun const-val (x) (if (symbolp x) (symbol-value x) x)))

(defmacro defenum (prefix &rest specs)
  "declare sequential constants +PREFIX-NAME+; optional (:start N) first"
  (let ((start 0))
    (when (and (consp (first specs)) (eq (caar specs) :start))
      (setq start (second (first specs)) specs (rest specs)))
    `(progn
       ,@(loop for spec in specs for i from start
               for name = (if (consp spec) (first spec) spec)
               for doc = (if (consp spec) (second spec) nil)
               for sym = (intern (format nil "+~A-~A+" (string-upcase (string prefix))
                                         (string-upcase (string name))) :xcc.rust)
               collect (if doc `(defconstant ,sym ,i ,doc) `(defconstant ,sym ,i))))))

(defmacro defbits (prefix &rest specs)
  "declare power-of-two bitmask constants +PREFIX-NAME+; optional (:shift N) first"
  (let ((shift 0))
    (when (and (consp (first specs)) (eq (caar specs) :shift))
      (setq shift (second (first specs)) specs (rest specs)))
    `(progn
       ,@(loop for spec in specs for i from shift
               for name = (if (consp spec) (first spec) spec)
               for doc = (if (consp spec) (second spec) nil)
               for sym = (intern (format nil "+~A-~A+" (string-upcase (string prefix))
                                         (string-upcase (string name))) :xcc.rust)
               collect (if doc `(defconstant ,sym ,(ash 1 i) ,doc) `(defconstant ,sym ,(ash 1 i)))))))

(defmacro def-u32s (size &rest names)
  "declare and allocate zeroed u32 arrays of length SIZE"
  (let ((n (const-val size)))
    `(progn
       (declaim (type (simple-array (unsigned-byte 32) (,n)) ,@names))
       ,@(loop for v in names
               collect `(defvar ,v (make-array ,size :element-type '(unsigned-byte 32) :initial-element 0))))))

(defmacro def-u32-vars (&rest specs)
  "declare and define u32 globals: NAME (init 0) or (NAME INIT [DOC])"
  (let ((names (loop for s in specs collect (if (consp s) (first s) s))))
    `(progn
       (declaim (type (unsigned-byte 32) ,@names))
       ,@(loop for s in specs
               collect (if (consp s) `(defvar ,(first s) ,(second s) ,@(cddr s)) `(defvar ,s 0))))))

(defmacro letu (bindings &body body)
  "LET* where every bound variable is declared (unsigned-byte 32)"
  `(let* ,bindings
     (declare (type (unsigned-byte 32) ,@(loop for b in bindings collect (if (consp b) (first b) b))))
     ,@body))

(defmacro kcase (key &rest clauses)
  "CASE whose keys are compile-time integer constants or lists of them"
  `(case ,key
     ,@(loop for (keys . body) in clauses
             collect (cons (cond ((eq keys 't) 't)
                                 ((consp keys) (mapcar #'const-val keys))
                                 (t (list (const-val keys))))
                           body))))

(defmacro in-set (val &rest keys)
  "is VAL equal to one of the compile-time constants KEYS"
  (if (<= (length keys) 3)
      (let ((v (gensym "V")))
        `(letu ((,v ,val))
           (or ,@(loop for k in keys collect `(= ,v ,(const-val k))))))
      `(kcase ,val (,keys t) (t nil))))

(defmacro defpred (name &body body)
  "define a zero-arg grammar predicate returning 1 or 0"
  `(defun ,name () (b2u (progn ,@body))))

(defmacro def-refusals (&rest pairs)
  `(progn ,@(loop for (name why) in pairs collect `(defun ,name () (refuse-here ,why)))))

(defmacro def-cx-actions (&rest specs)
  `(progn ,@(loop for (name flags ictx) in specs collect `(defun ,name () (cx-push ,flags ,ictx)))))

;;; ---- the node kinds -----------------------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *kinds*
    '("none" "file" "ident" "lifetime" "lit" "neg-lit" "doc" "inner-doc" "tt"
      ;; paths, attributes, visibility
      "path" "seg" "gargs" "assoc-eq" "assoc-bound" "qself" "attr" "inner-attr" "attributed" "vis"
      ;; items
      "fn" "params" "param" "self-param" "variadic" "ret" "generics" "lt-param" "ty-param" "const-param"
      "default" "where" "wpred" "bounds" "bound" "use-bound" "for-lts" "struct" "field" "tfield" "enum"
      "variant" "discr" "union" "trait" "impl" "mod" "use" "use-tree" "use-glob" "use-group" "use-global"
      "extern-crate" "extern-block" "type-alias" "const" "static" "macro-rules" "mrule" "item-macro"
      ;; types
      "ty-tuple" "ty-array" "ty-ptr" "ty-ref" "ty-never" "ty-infer" "ty-fn" "ty-impl" "ty-dyn" "ty-macro"
      "fn-sugar"
      ;; statements and expressions
      "block" "let" "expr-stmt" "empty" "unsafe-block" "const-block" "async-block" "loop" "while"
      "for-loop" "if" "match" "arm" "label" "macro-expr" "struct-expr" "field-init" "base" "tuple" "array"
      "index" "call" "field-expr" "tindex" "await" "try" "closure" "cparam" "return" "break" "continue"
      "underscore" "range" "neg" "not" "deref" "addr" "bin" "assign" "and" "or" "cast" "let-expr"
      ;; patterns
      "pat-wild" "pat-rest" "pat-range-to" "pat-range" "pat-lit" "pat-bind" "pat-ref" "pat-tuple"
      "pat-slice" "pat-struct" "pat-tstruct" "pat-macro" "pat-at" "pat-path" "pat-field" "pat-or")))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun node-const (name) (intern (format nil "+N-~A+" (string-upcase name)) :xcc.rust)))

(macrolet ((kinds ()
             `(progn
                ,@(loop for name in *kinds* for i from 0 collect `(defconstant ,(node-const name) ,i))
                (defun kind-write (k)
                  "the name of the node kind K"
                  (declare (type (unsigned-byte 32) k))
                  (case k
                    ,@(loop for name in *kinds* for i from 0 collect `((,i) (host-write-string ,name)))
                    (t (host-write-string "?"))))
                ,@(loop for name in *kinds*
                        collect `(defun ,(intern (format nil "N-~A" (string-upcase name)) :xcc.rust) ()
                                   (close-node ,(node-const name)))))))
  ;; CLOSE-NODE is defined below: the N- functions call it
  (kinds))

;; the flags of a node
(defbits fl
  mut unsafe const async safe move ref
  (comma "a tuple with a trailing comma")
  (haslet "an expression that holds a let")
  (global "a path that starts with ::")
  (body "a body, a value or a result type")
  raw extern
  (maybe "a ?Trait bound")
  (incl "an inclusive range")
  (noleft "a range with no start")
  (trait "a trait impl")
  (tuple "a tuple struct or variant")
  (call "a method call")
  (semi "a statement with its ;")
  (else "let with else")
  (repeat "[x; n]")
  (guard "an arm with a guard")
  neg)

;;; ---- the stores ---------------------------------------------------------------------------------

(defconstant +node-cap+ (let ((s (build-setting "xcc-rust-nodes"))) (if s (parse-integer s) 262144)))
(defconstant +stk-cap+ 65536 "the nodes and the marks that are open")
(defconstant +depth-cap+ 512)
(defconstant +no-stmt+ #xFFFFFFFF)

(def-u32s +node-cap+ *nd-kind* *nd-flags* *nd-t0* *nd-t1* *nd-op* *nd-first* *nd-n* *lst*)
(def-u32s +stk-cap+ *stk* *mk-sp* *mk-t0* *mk-op* *mk-flags*)
(def-u32s 4096 *cx-flags* *cx-stmt* *cx-ictx* *cx-arm*)

;; the context: restrictions, the token that starts the statement, whether the statement ended, and
;; what holds the items
(defbits cx nostruct letok (fnty "the parameters of a function pointer type"))
(defenum in free trait impl trait-impl extern)

(def-u32-vars
  *nnodes* *nlst*
  ;; the parser adds after these: node 0 is none, and check.lisp keeps core's tree below them
  (*nnodes-base* 1) *nlst-base*
  *sp* *nmk* *ncx* *cx* *stmt-start* *stmt-end*
  (*in-arm* 0 "the statement is a match arm's body, where a macro with braces does not end it")
  *ictx* *depth* (*pos* 0 "the parser's token")
  *failed* *fail-pos* *fail-id*
  (*refused* 0 "0, or why an action refused the source") *refused-tok*)

(defun refuse-tok (why tok)
  (declare (type (unsigned-byte 32) why tok))
  (when (= *refused* 0) (setq *refused* why *refused-tok* tok)))

(defun refuse-here (why)
  (declare (type (unsigned-byte 32) why))
  (refuse-tok why *pos*))

;;; ---- the parser's tokens ------------------------------------------------------------------------

(defun g-peek (i)
  (declare (type (unsigned-byte 32) i))
  (let ((k (+ *pos* i)))
    (declare (type (unsigned-byte 32) k))
    (if (< k *ntk*) (aref *tk-kind* k) +k-eof+)))

(defun g-next () (when (< *pos* *ntk*) (setq *pos* (+ *pos* 1))))

(defun g-fail (id)
  (declare (type (unsigned-byte 32) id))
  (when (= *failed* 0)
    (setq *failed* 1 *fail-pos* *pos* *fail-id* id)))

(defun joint-p (i)
  "does token I after this one touch the token after it"
  (declare (type (unsigned-byte 32) i))
  (let ((k (+ *pos* i)))
    (declare (type (unsigned-byte 32) k))
    (and (< k *ntk*) (/= (logand (aref *tk-flags* k) 1) 0))))

(defun weak-at (i)
  (declare (type (unsigned-byte 32) i))
  (if (= (g-peek i) +k-ident+) (logand (ash (aref *tk-flags* (+ *pos* i)) -4) 15) 0))

;;; ---- building -----------------------------------------------------------------------------------

(defun new-node (kind flags t0 t1 op first n)
  (declare (type (unsigned-byte 32) kind flags t0 t1 op first n))
  (if (>= *nnodes* +node-cap+)
      (progn (refuse-here +why-tree-full+) 0)
      (let ((i *nnodes*))
        (declare (type (unsigned-byte 32) i))
        (setf (aref *nd-kind* i) kind (aref *nd-flags* i) flags (aref *nd-t0* i) t0 (aref *nd-t1* i) t1
              (aref *nd-op* i) op (aref *nd-first* i) first (aref *nd-n* i) n)
        (setq *nnodes* (+ i 1))
        i)))

(defun push-node (i)
  (declare (type (unsigned-byte 32) i))
  (if (>= *sp* +stk-cap+)
      (refuse-here +why-tree-full+)
      (progn (setf (aref *stk* *sp*) i) (setq *sp* (+ *sp* 1)))))

(defun open-mark (sp t0)
  (declare (type (unsigned-byte 32) sp t0))
  (if (>= *nmk* +stk-cap+)
      (refuse-here +why-tree-full+)
      (progn (setf (aref *mk-sp* *nmk*) sp (aref *mk-t0* *nmk*) t0 (aref *mk-op* *nmk*) 0
                   (aref *mk-flags* *nmk*) 0)
             (setq *nmk* (+ *nmk* 1)))))

(defun top-node () (if (> *sp* 0) (aref *stk* (- *sp* 1)) 0))

(defun o () "a mark at this token" (open-mark *sp* *pos*))
(defun o-prev () "a mark at the token just consumed" (open-mark *sp* (if (> *pos* 0) (- *pos* 1) 0)))
(defun o1 ()
  "a mark that takes the last node as its first child"
  (if (> *sp* 0)
      (open-mark (- *sp* 1) (aref *nd-t0* (top-node)))
      (open-mark 0 *pos*)))

(defun op () (when (> *nmk* 0) (setf (aref *mk-op* (- *nmk* 1)) *pos*)))

(defun flag (f)
  (declare (type (unsigned-byte 32) f))
  (when (> *nmk* 0)
    (setf (aref *mk-flags* (- *nmk* 1)) (logior (aref *mk-flags* (- *nmk* 1)) f))))

(defun mark-flags () (if (> *nmk* 0) (aref *mk-flags* (- *nmk* 1)) 0))

(defun has-flag (f)
  (declare (type (unsigned-byte 32) f))
  (/= (logand (mark-flags) f) 0))

(macrolet ((flags (&rest names)
             `(progn ,@(loop for n in names
                             collect `(defun ,(intern (format nil "F-~A" n) :xcc.rust) ()
                                        (flag ,(intern (format nil "+FL-~A+" n) :xcc.rust)))))))
  (flags mut unsafe const async safe move ref comma global body raw extern maybe incl noleft trait tuple
         call semi else repeat guard neg))

(defun close-raw (kind)
  "the last mark as a node of KIND, pushed -> the node"
  (declare (type (unsigned-byte 32) kind))
  (if (= *nmk* 0)
      0
      (let ((m (- *nmk* 1)) (first *nlst*) (flags 0))
        (declare (type (unsigned-byte 32) m first flags))
        (setq *nmk* m flags (aref *mk-flags* m))
        (let ((base (aref *mk-sp* m)))
          (declare (type (unsigned-byte 32) base))
          (loop for k from base below *sp*
                do (let ((c (aref *stk* k)))
                     (declare (type (unsigned-byte 32) c))
                     (when (= kind +n-and+) (setq flags (logior flags (logand (aref *nd-flags* c) +fl-haslet+))))
                     (when (< *nlst* +node-cap+) (setf (aref *lst* *nlst*) c) (setq *nlst* (+ *nlst* 1)))))
          (when (= kind +n-let-expr+) (setq flags (logior flags +fl-haslet+)))
          (setq *sp* base)
          (let ((i (new-node kind flags (aref *mk-t0* m) (if (> *pos* (aref *mk-t0* m)) *pos* (aref *mk-t0* m))
                             (aref *mk-op* m) first (- *nlst* first))))
            (declare (type (unsigned-byte 32) i))
            (push-node i)
            i)))))

(defun child (node k)
  (declare (type (unsigned-byte 32) node k))
  (if (< k (aref *nd-n* node)) (aref *lst* (+ (aref *nd-first* node) k)) 0))

(defun tok-kind (i)
  (declare (type (unsigned-byte 32) i))
  (if (< i *ntk*) (aref *tk-kind* i) +k-eof+))

(defun plain-name-p (node)
  "a path of one segment with no ::, no generics and no qualified self"
  (declare (type (unsigned-byte 32) node))
  (and (= (aref *nd-kind* node) +n-path+) (= (aref *nd-n* node) 1)
       (= (logand (aref *nd-flags* node) +fl-global+) 0)
       (= (aref *nd-n* (child node 0)) 1)))

(defun check-node (i)
  "what a node may not be, which the grammar does not say"
  (declare (type (unsigned-byte 32) i))
  (letu ((kind (aref *nd-kind* i)) (flags (aref *nd-flags* i))
         (t0 (aref *nd-t0* i)) (t1 (aref *nd-t1* i)) (body (logand flags +fl-body+)))
    (kcase kind
      ((+n-or+ +n-assign+ +n-range+)
       (dotimes (k (aref *nd-n* i))
         (when (/= (logand (aref *nd-flags* (child i k)) +fl-haslet+) 0) (refuse-tok +why-let-chain+ t0))))
      (+n-let+
       (when (/= (logand flags +fl-else+) 0)
         ;; the initializer is the child before the else block
         (letu ((init (child i (- (aref *nd-n* i) 2))))
           (when (or (= (tok-kind (- (aref *nd-t1* init) 1)) +k-rbrace+)
                     (in-set (aref *nd-kind* init) +n-and+ +n-or+))
             (refuse-tok +why-let-else+ t0)))))
      (+n-fn+
       ;; a ; at the end says that there is no body
       (let ((bare (= (tok-kind (- t1 1)) +k-semi+)))
         (cond ((and bare (/= *ictx* +in-trait+) (/= *ictx* +in-extern+)) (refuse-tok +why-no-body+ t0))
               ((and (not bare) (= *ictx* +in-extern+)) (refuse-tok +why-extern-body+ t0)))))
      ((+n-const+ +n-static+)
       (cond ((and (= body 0) (/= *ictx* +in-trait+) (/= *ictx* +in-extern+)) (refuse-tok +why-no-value+ t0))
             ((and (/= body 0) (= *ictx* +in-extern+)) (refuse-tok +why-extern-body+ t0))))
      (+n-type-alias+
       (cond ((= *ictx* +in-extern+) (refuse-tok +why-extern-type+ t0))
             ((and (= body 0) (/= *ictx* +in-trait+)) (refuse-tok +why-no-alias+ t0))))
      (+n-extern-block+
       (when (= (logand flags +fl-unsafe+) 0) (refuse-tok +why-extern-safe+ t0)))
      (+n-variadic+
       (when (and (/= *ictx* +in-extern+) (/= (logand *cx* +cx-fnty+) +cx-fnty+)) (refuse-tok +why-variadic+ t0)))
      (+n-self-param+
       (letu ((before (tok-kind (- t0 1))))
         (unless (in-set before +k-lparen+ +k-rbrack+ +k-odoc+)
           (refuse-tok +why-self-param+ t0))
         (when (and (/= (logand flags +fl-ref+) 0) (/= body 0)) (refuse-tok +why-self-param+ t0))))
      (+n-vis+
       (when (or (= *ictx* +in-trait+) (= *ictx* +in-trait-impl+)) (refuse-tok +why-vis+ t0)))
      (+n-item-macro+
       (when (= (aref *nd-kind* (child i 0)) +n-vis+) (refuse-tok +why-vis+ t0)))
      (+n-base+
       (when (= (tok-kind t1) +k-comma+) (refuse-tok +why-rest-last+ t0)))
      (+n-pat-ref+
       (when (in-set (aref *nd-kind* (child i 0)) +n-pat-range+ +n-pat-range-to+)
         (refuse-tok +why-ref-range+ t0)))
      (+n-pat-at+
       (unless (plain-name-p (child i 0)) (refuse-tok +why-binding+ t0)))
      (+n-pat-field+
       (when (and (/= body 0) (/= (logand flags (logior +fl-ref+ +fl-mut+)) 0)) (refuse-tok +why-field-mode+ t0)))
      ((+n-assoc-eq+ +n-assoc-bound+)
       (unless (and (= (aref *nd-kind* (child i 0)) +n-path+) (= (aref *nd-n* (child i 0)) 1))
         (refuse-tok +why-assoc+ t0)))
      (t nil))))

(defun close-node (kind)
  (declare (type (unsigned-byte 32) kind))
  (let ((i (close-raw kind)))
    (declare (type (unsigned-byte 32) i))
    (when (> i 0) (check-node i))))

(defun drop () "forget the last mark: its nodes stay" (when (> *nmk* 0) (setq *nmk* (- *nmk* 1))))

(defun w-attributed ()
  "an attributed node when the mark holds more than one node"
  (when (> *nmk* 0)
    (if (> (- *sp* (aref *mk-sp* (- *nmk* 1))) 1) (close-node +n-attributed+) (drop))))

(defun w-macro ()
  (when (> *nmk* 0)
    (if (> (- *sp* (aref *mk-sp* (- *nmk* 1))) 1) (close-node +n-ty-macro+) (drop))))

(defun w-or ()
  (when (> *nmk* 0)
    (if (or (> (- *sp* (aref *mk-sp* (- *nmk* 1))) 1)
            (= (tok-kind (aref *mk-t0* (- *nmk* 1))) +k-pipe+))
        (close-node +n-pat-or+)
        (drop))))

;;; ---- leaves -------------------------------------------------------------------------------------

(defun leaf (kind)
  "a node of the token just consumed"
  (declare (type (unsigned-byte 32) kind))
  (let ((t0 (if (> *pos* 0) (- *pos* 1) 0)))
    (declare (type (unsigned-byte 32) t0))
    (push-node (new-node kind 0 t0 *pos* 0 0 0))))

(defun check-lifetime ()
  "a lifetime or a label is no keyword, but for 'static"
  (when (> *pos* 0)
    (let ((i (- *pos* 1)))
      (declare (type (unsigned-byte 32) i))
      (let ((s (+ (aref *tk-start* i) 1)) (n (- (aref *tk-len* i) 1)))
        (declare (type (unsigned-byte 32) s n))
        (let ((k (word-kind s n)))
          (declare (type (unsigned-byte 32) k))
          (when (and (or (= k +k-reserved+) (>= k +k-as+)) (/= k +k-static+))
            (refuse-tok +why-keyword-lifetime+ i)))))))
(defun l-ident () (leaf +n-ident+))
(defun l-lifetime () (check-lifetime) (leaf +n-lifetime+))
(defun l-doc () (leaf +n-doc+))
(defun l-inner-doc () (leaf +n-inner-doc+))

(defun suffix-at (tok)
  (declare (type (unsigned-byte 32) tok))
  (logand (ash (aref *tk-flags* tok) -1) 7))

(defun l-lit ()
  "a literal of an expression or a pattern, whose suffix must be one of its kind"
  (when (> *pos* 0)
    (let ((t0 (- *pos* 1)))
      (declare (type (unsigned-byte 32) t0))
      (let ((kind (tok-kind t0)) (s (suffix-at t0)))
        (declare (type (unsigned-byte 32) kind s))
        (when (= s +suf-unstable+) (refuse-tok +why-float-type+ t0))
        (unless (or (= s +suf-none+)
                    (and (= kind +k-int+) (or (= s +suf-int+) (= s +suf-float+)))
                    (and (= kind +k-float+) (= s +suf-float+)))
          (refuse-tok +why-suffix+ t0)))))
  (leaf +n-lit+))

(defun l-index ()
  (when (and (> *pos* 0) (/= (suffix-at (- *pos* 1)) +suf-none+)) (refuse-tok +why-suffix+ (- *pos* 1)))
  (leaf +n-lit+))

(defun l-abi () (l-index))

;;; ---- token trees --------------------------------------------------------------------------------

(defconstant +tt-cap+ 4096)
(def-u32s +tt-cap+ *tt-stk*)

(defun closer-of (kind)
  (declare (type (unsigned-byte 32) kind))
  (kcase kind (+k-lparen+ +k-rparen+) (+k-lbrack+ +k-rbrack+) (+k-lbrace+ +k-rbrace+) (t +k-eof+)))

(defun frag-p (i)
  "is token I a fragment specifier"
  (declare (type (unsigned-byte 32) i))
  (and (= (tok-kind i) +k-ident+)
       (letu ((s (aref *tk-start* i)) (n (aref *tk-len* i)))
         (word-in s n "block" "expr" "expr_2021" "ident" "item" "lifetime" "literal" "meta"
                  "pat" "pat_param" "path" "stmt" "tt" "ty" "vis"))))

(defun name-or-keyword-p (kind)
  (declare (type (unsigned-byte 32) kind))
  (or (= kind +k-ident+) (= kind +k-under+) (= kind +k-reserved+) (>= kind +k-as+)))

(defun check-frag (i)
  "a matcher's token I: $name needs :fragment"
  (declare (type (unsigned-byte 32) i))
  (when (and (= (tok-kind i) +k-dollar+) (name-or-keyword-p (tok-kind (+ i 1))))
    (unless (and (= (tok-kind (+ i 2)) +k-colon+) (frag-p (+ i 3))) (refuse-tok +why-frag+ i))))

(defun skip-trees (matcher)
  "from the token after an opening delimiter to its closing one, each tree between balanced"
  (declare (type (unsigned-byte 32) matcher))
  (let ((n 1) (done 0) (t0 *pos*))
    (declare (type (unsigned-byte 32) n done t0))
    (setf (aref *tt-stk* 0) (closer-of (tok-kind (if (> *pos* 0) (- *pos* 1) 0))))
    (loop while (= done 0)
          do (let ((k (g-peek 0)))
               (declare (type (unsigned-byte 32) k))
               (cond ((= k +k-eof+) (refuse-here +why-delims+) (setq done 1))
                     ((/= (closer-of k) +k-eof+)
                      (if (>= n +tt-cap+)
                          (progn (refuse-here +why-too-deep+) (setq done 1))
                          (progn (setf (aref *tt-stk* n) (closer-of k)) (setq n (+ n 1)) (g-next))))
                     ((or (= k +k-rparen+) (= k +k-rbrack+) (= k +k-rbrace+))
                      (cond ((/= k (aref *tt-stk* (- n 1))) (refuse-here +why-delims+) (setq done 1))
                            (t (setq n (- n 1))
                               (if (= n 0) (setq done 1) (g-next)))))
                     (t (when (= matcher 1) (check-frag *pos*))
                        (g-next)))))
    (push-node (new-node +n-tt+ 0 (if (> t0 0) (- t0 1) 0) (+ *pos* 1) 0 0 0))))

(defun tt () (skip-trees 0))
(defun tt-matcher () (skip-trees 1))

;;; ---- the context --------------------------------------------------------------------------------


(defun cx-push (flags ictx)
  (declare (type (unsigned-byte 32) flags ictx))
  (if (>= *ncx* 4096)
      (refuse-here +why-too-deep+)
      (progn (setf (aref *cx-flags* *ncx*) *cx* (aref *cx-stmt* *ncx*) *stmt-start*
                   (aref *cx-ictx* *ncx*) *ictx* (aref *cx-arm* *ncx*) *in-arm*)
             (setq *ncx* (+ *ncx* 1) *cx* flags *ictx* ictx *stmt-start* +no-stmt+ *stmt-end* 0))))

(defun cx-pop ()
  (when (> *ncx* 0)
    (setq *ncx* (- *ncx* 1))
    (setq *cx* (aref *cx-flags* *ncx*) *stmt-start* (aref *cx-stmt* *ncx*) *ictx* (aref *cx-ictx* *ncx*)
          *in-arm* (aref *cx-arm* *ncx*) *stmt-end* 0)))

(def-cx-actions
  (cx-none 0 *ictx*)
  (cx-free 0 +in-free+)
  (cx-cond (logior +cx-nostruct+ +cx-letok+) *ictx*)
  (cx-scrut +cx-nostruct+ *ictx*)
  (cx-guard +cx-letok+ *ictx*)
  (cx-nolet (logand *cx* +cx-nostruct+) *ictx*)
  (cx-trait 0 +in-trait+)
  (cx-impl 0 (if (has-flag +fl-trait+) +in-trait-impl+ +in-impl+))
  (cx-extern 0 +in-extern+)
  (cx-fnty +cx-fnty+ *ictx*))

(defun stmt-begin () (setq *stmt-start* *pos* *stmt-end* 0 *in-arm* 0))
(defun arm-begin () (setq *stmt-start* *pos* *stmt-end* 0 *in-arm* 1))
(defun stmt-fin () (setq *stmt-end* 0))

(defun ends ()
  "after a block-like expression: it ends its statement when it starts it and no . or ? follows"
  (when (and (> *sp* 0) (= (aref *nd-t0* (top-node)) *stmt-start*)
             (/= (g-peek 0) +k-dot+) (/= (g-peek 0) +k-ques+))
    (setq *stmt-end* 1)))

(defun ends-macro ()
  "a macro with braces is block-like"
  (when (and (= *in-arm* 0) (> *pos* 0) (= (tok-kind (- *pos* 1)) +k-rbrace+)) (ends)))

(defun enter ()
  (setq *depth* (+ *depth* 1))
  (when (> *depth* +depth-cap+) (refuse-here +why-too-deep+)))
(defun leave () (setq *depth* (- *depth* 1)))
(defun depth-ok () (if (<= *depth* +depth-cap+) 1 0))

;;; ---- refusals of constructs ---------------------------------------------------------------------

(def-refusals
  (refuse-const-trait +why-const-trait+) (refuse-const-bound +why-const-bound+)
  (refuse-restriction +why-restriction+) (refuse-trait-alias +why-trait-alias+)
  (refuse-const-closure +why-const-closure+) (refuse-super-let +why-super-let+)
  (refuse-neg +why-neg-impl+) (refuse-auto +why-auto-trait+)
  (refuse-default +why-default-impl+) (refuse-tilde +why-tilde-const+)
  (refuse-dots +why-dotdotdot+))
(defun check-rest-last ()
  "the .. of a struct pattern is its last field"
  (when (/= (g-peek 0) +k-rbrace+) (refuse-here +why-rest-last+)))
(defun check-rest-attr ()
  "no attribute is on the .. of a struct pattern"
  (when (> *pos* 1)
    (let ((k (tok-kind (- *pos* 2))))
      (declare (type (unsigned-byte 32) k))
      (when (or (= k +k-rbrack+) (= k +k-odoc+)) (refuse-here +why-rest-attr+)))))
(defun check-turbo ()
  "a field takes no generic arguments"
  (when (and (> *sp* 0) (= (aref *nd-kind* (top-node)) +n-gargs+) (/= (g-peek 0) +k-lparen+))
    (refuse-here +why-field-generics+)))
(defun check-macro-path ()
  "the node before a ! is a path with no generic arguments"
  (when (> *sp* 0)
    (let ((p (top-node)))
      (declare (type (unsigned-byte 32) p))
      (dotimes (k (aref *nd-n* p))
        (when (> (aref *nd-n* (child p k)) 1) (refuse-here +why-macro-generics+))))))

;;; ---- predicates ---------------------------------------------------------------------------------

(defun b2u (b) (if b 1 0))

(defpred struct-ok (= (logand *cx* +cx-nostruct+) 0))
(defpred cont (= *stmt-end* 0))
(defpred let-here (and (= (g-peek 0) +k-let+) (/= (logand *cx* +cx-letok+) 0)))
(defpred is-let (= (g-peek 0) +k-let+))
(defpred at-rbrace (= (g-peek 0) +k-rbrace+))
(defpred stmt-done (or (= (g-peek 0) +k-rbrace+) (/= *stmt-end* 0)))
(defpred ended-block (/= *stmt-end* 0))

(defun literal-kind-p (k)
  (declare (type (unsigned-byte 32) k))
  (or (and (>= k +k-int+) (<= k +k-cstr+)) (= k +k-true+) (= k +k-false+)))

(defun path-word-p (k)
  (declare (type (unsigned-byte 32) k))
  (in-set k +k-ident+ +k-self+ +k-selfty+ +k-super+ +k-crate+))

(defpred expr-start
  (letu ((k (g-peek 0)))
    (or (literal-kind-p k) (path-word-p k)
        (and (= k +k-lbrace+) (= (logand *cx* +cx-nostruct+) 0))
        (in-set k +k-pathsep+ +k-lt+ +k-lparen+ +k-lbrack+ +k-minus+ +k-bang+ +k-star+ +k-amp+
                +k-pipe+ +k-dotdot+ +k-dotdoteq+ +k-pound+ +k-lifetime+ +k-return+ +k-break+
                +k-continue+ +k-async+ +k-move+ +k-unsafe+ +k-const+ +k-loop+ +k-while+ +k-for+
                +k-if+ +k-match+ +k-under+))))

(defpred fn-ahead
  (letu ((i 0))
    (when (= (g-peek i) +k-const+) (setq i (+ i 1)))
    (when (= (g-peek i) +k-async+) (setq i (+ i 1)))
    (when (or (= (g-peek i) +k-unsafe+) (= (weak-at i) +weak-safe+)) (setq i (+ i 1)))
    (when (= (g-peek i) +k-extern+)
      (setq i (+ i 1))
      (when (= (g-peek i) +k-str+) (setq i (+ i 1))))
    (= (g-peek i) +k-fn+)))

(defpred is-union (and (= (weak-at 0) +weak-union+) (= (g-peek 1) +k-ident+)))
(defpred is-auto (and (= (weak-at 0) +weak-auto+) (= (g-peek 1) +k-trait+)))
(defpred is-default (and (= (weak-at 0) +weak-default+) (/= (g-peek 1) +k-bang+) (/= (g-peek 1) +k-pathsep+)))
(defpred is-macro-rules (and (= (weak-at 0) +weak-macro-rules+) (= (g-peek 1) +k-bang+) (= (g-peek 2) +k-ident+)))
(defpred safe-word (= (weak-at 0) +weak-safe+))

(defpred const-trait
  (and (= (g-peek 0) +k-const+)
       (or (in-set (g-peek 1) +k-trait+ +k-impl+)
           (and (= (g-peek 1) +k-unsafe+) (in-set (g-peek 2) +k-trait+ +k-impl+)))))

(defpred impl-restriction
  (and (= (g-peek 0) +k-impl+) (= (g-peek 1) +k-lparen+)
       (in-set (g-peek 2) +k-self+ +k-crate+ +k-super+ +k-in+)))

(defpred item-start
  (letu ((k (g-peek 0)) (n (g-peek 1)))
    (or (/= (fn-ahead) 0)
        (in-set k +k-struct+ +k-enum+ +k-trait+ +k-impl+ +k-mod+ +k-use+ +k-pub+ +k-extern+ +k-type+)
        (and (= k +k-static+) (/= n +k-pipe+) (/= n +k-move+))
        (and (= k +k-const+) (not (in-set n +k-lbrace+ +k-pipe+ +k-move+)))
        (and (= k +k-unsafe+) (in-set n +k-trait+ +k-impl+ +k-mod+ +k-extern+))
        (/= (const-trait) 0) (/= (impl-restriction) 0) (/= (is-union) 0) (/= (is-auto) 0)
        (/= (is-macro-rules) 0))))

(defpred pub-restrict
  (letu ((k (g-peek 1)))
    (and (= (g-peek 0) +k-lparen+)
         (or (= k +k-in+) (and (in-set k +k-crate+ +k-self+ +k-super+) (= (g-peek 2) +k-rparen+))))))

(defpred self-ahead
  (letu ((i 0))
    (when (= (g-peek i) +k-amp+)
      (setq i (+ i 1))
      (when (= (g-peek i) +k-lifetime+) (setq i (+ i 1))))
    (when (= (g-peek i) +k-mut+) (setq i (+ i 1)))
    (and (= (g-peek i) +k-self+) (/= (g-peek (+ i 1)) +k-pathsep+))))

(defpred named-param (and (in-set (g-peek 0) +k-ident+ +k-under+) (= (g-peek 1) +k-colon+)))

(defpred impl-generics
  (letu ((a (g-peek 1)) (b (g-peek 2)))
    (and (= (g-peek 0) +k-lt+)
         (or (in-set a +k-gt+ +k-pound+ +k-const+)
             (and (in-set a +k-ident+ +k-lifetime+) (in-set b +k-gt+ +k-comma+ +k-colon+ +k-eq+))))))

(defun check-where ()
  "where < that looks like generics is reserved for a where clause's own"
  (when (/= (impl-generics) 0) (refuse-here +why-where-generics+)))

(defpred assoc-head (in-set (g-peek 0) +k-eq+ +k-colon+))

(defun joined (second)
  "does this token touch a following token of kind SECOND"
  (declare (type (unsigned-byte 32) second))
  (and (joint-p 0) (= (g-peek 1) second)))

(defun joined3 (second third)
  (declare (type (unsigned-byte 32) second third))
  (and (joined second) (joint-p 1) (= (g-peek 2) third)))

(defpred amp-assign (and (= (g-peek 0) +k-amp+) (joined +k-eq+)))
(defpred pipe-assign (and (= (g-peek 0) +k-pipe+) (joined +k-eq+)))
(defpred shl-assign (and (= (g-peek 0) +k-lt+) (joined3 +k-lt+ +k-eq+)))
(defpred shr-assign (and (= (g-peek 0) +k-gt+) (joined3 +k-gt+ +k-eq+)))

(defpred assign-next
  (letu ((k (g-peek 0)))
    (and (= *stmt-end* 0)
         (or (= k +k-eq+) (and (>= k +k-pluseq+) (<= k +k-careteq+))
             (/= (amp-assign) 0) (/= (pipe-assign) 0) (/= (shl-assign) 0) (/= (shr-assign) 0)))))

(defpred oror (and (= *stmt-end* 0) (= (g-peek 0) +k-pipe+) (joined +k-pipe+)))
(defpred andand (and (= *stmt-end* 0) (= (g-peek 0) +k-amp+) (joined +k-amp+)))
(defpred pipe1 (and (= *stmt-end* 0) (= (g-peek 0) +k-pipe+) (not (joined +k-pipe+)) (not (joined +k-eq+))))
(defpred amp1 (and (= *stmt-end* 0) (= (g-peek 0) +k-amp+) (not (joined +k-amp+)) (not (joined +k-eq+))))
(defpred shiftop
  (letu ((k (g-peek 0)))
    (and (= *stmt-end* 0) (in-set k +k-lt+ +k-gt+) (joined k) (not (joined3 k +k-eq+)))))
(defpred cmpop
  (letu ((k (g-peek 0)))
    (and (= *stmt-end* 0)
         (or (in-set k +k-eqeq+ +k-ne+) (and (in-set k +k-lt+ +k-gt+) (not (joined k)))))))
(defpred eq-joined (and (= (g-peek 0) +k-eq+) (> *pos* 0) (/= (logand (aref *tk-flags* (- *pos* 1)) 1) 0)))
(defpred raw-ref (and (= (weak-at 0) +weak-raw+) (in-set (g-peek 1) +k-const+ +k-mut+)))
(defpred turbofish (and (= (g-peek 0) +k-pathsep+) (= (g-peek 1) +k-lt+)))
(defpred more-seg (and (= (g-peek 0) +k-pathsep+) (path-word-p (g-peek 1))))
(defpred bang-macro (and (= (g-peek 0) +k-bang+) (> *pos* 0) (/= (tok-kind (- *pos* 1)) +k-rbrace+)))
(defpred more-bound
  (letu ((k (g-peek 1)))
    (and (= (g-peek 0) +k-plus+)
         (or (path-word-p k)
             (in-set k +k-lifetime+ +k-pathsep+ +k-ques+ +k-tilde+ +k-lparen+ +k-for+ +k-use+
                     +k-const+ +k-lbrack+)))))
(defpred type-args
  (or (= (g-peek 0) +k-lparen+)
      (and (= (g-peek 0) +k-lt+) (not (and (joint-p 0) (= (g-peek 1) +k-eq+))))))
(defpred inner-ahead (or (= (g-peek 0) +k-idoc+) (and (= (g-peek 0) +k-pound+) (= (g-peek 1) +k-bang+))))
(defpred const-closure (and (= (g-peek 0) +k-const+) (in-set (g-peek 1) +k-pipe+ +k-move+)))
(defpred super-let (and (= (g-peek 0) +k-super+) (= (g-peek 1) +k-let+)))
(defpred colon-args (and (= (g-peek 0) +k-pathsep+) (in-set (g-peek 1) +k-lt+ +k-lparen+)))
(defpred pat-bound-start
  (letu ((k (g-peek 0)))
    (or (literal-kind-p k) (path-word-p k) (in-set k +k-minus+ +k-pathsep+ +k-lt+))))
