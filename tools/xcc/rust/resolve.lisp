;;;; resolve.lisp - the module tree, visibility, use and paths [RUSTREF names, items/use]
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A definition is a number. A module, a block with items and an enum hold bindings, one for each
;;;; name and namespace. The collection walks the whole tree one time: it makes the definitions, checks
;;;; each attribute and refuses each macro. The imports are then resolved until no binding changes.

(in-package :xcc.rust)

;;; ---- definitions --------------------------------------------------------------------------------

(defenum d
  none mod (block "a block that holds items") struct enum variant field fn const static trait impl
  alias tparam (assoc "an associated type, of a trait or of an impl"))

(defbits df
  unit tuple named unsafe mut
  (foreign "in an extern block")
  body
  (default-self "a type parameter of a trait of core that is Self when not written"))

(defconstant +def-cap+ 65536)
(def-u32s +def-cap+ *df-kind* *df-sym* *df-owner* *df-mod* *df-node* *df-vis* *df-flags* *df-type*
  *df-trait* *df-targs* *df-gens* *df-ngens* *df-bnd* *df-nbnd* *df-nlt* *df-kids* *df-nkids* *df-state*
  *df-recv* *df-first-bind* *df-value*)
(def-u32-vars *ndef* *root-mod*)

(defun dk (d) (declare (type (unsigned-byte 32) d)) (aref *df-kind* d))
(defun df-is (d f)
  (declare (type (unsigned-byte 32) d f))
  (/= (logand (aref *df-flags* d) f) 0))
(defun df-kid (d i)
  (declare (type (unsigned-byte 32) d i))
  (pl (aref *df-kids* d) i))

(defun new-def (kind sym owner mod node vis flags)
  (declare (type (unsigned-byte 32) kind sym owner mod node vis flags))
  (if (>= *ndef* (- +def-cap+ 1))
      (progn (check-fail +r-full+ node) 0)
      (letu ((d (+ *ndef* 1)))
        (setq *ndef* d)
        (setf (aref *df-kind* d) kind (aref *df-sym* d) sym (aref *df-owner* d) owner (aref *df-mod* d) mod
              (aref *df-node* d) node (aref *df-vis* d) vis (aref *df-flags* d) flags
              (aref *df-type* d) 0 (aref *df-trait* d) 0 (aref *df-targs* d) 0 (aref *df-gens* d) 0
              (aref *df-ngens* d) 0 (aref *df-bnd* d) 0 (aref *df-nbnd* d) 0 (aref *df-nlt* d) 0
              (aref *df-kids* d) 0 (aref *df-nkids* d) 0 (aref *df-state* d) 0 (aref *df-recv* d) 0
              (aref *df-first-bind* d) 0 (aref *df-value* d) 0)
        d)))

;; the block module of a block, and the definition of an item node
(def-u32s +node-cap+ *nd-def*)

(defun real-mod (m)
  "the module, not a block, that holds M"
  (declare (type (unsigned-byte 32) m))
  (let ((x m))
    (declare (type (unsigned-byte 32) x))
    (loop while (= (dk x) +d-block+) do (setq x (aref *df-mod* x)))
    x))

(defun within (m outer)
  "is the module M the module OUTER or inside it"
  (declare (type (unsigned-byte 32) m outer))
  (let ((x m))
    (declare (type (unsigned-byte 32) x))
    (loop while (/= x 0)
          do (when (= x outer) (return-from within t))
             (setq x (aref *df-mod* x)))
    nil))

(defun parent-mod (m)
  "the real module above the real module M, or 0"
  (declare (type (unsigned-byte 32) m))
  (if (= (aref *df-mod* m) 0) 0 (real-mod (aref *df-mod* m))))

;;; ---- bindings -----------------------------------------------------------------------------------

(defenum ns type value)
(defenum by (:start 1) item use glob (clash "two globs gave the name two meanings"))

(defconstant +bind-cap+ 262144)
(defconstant +bind-hash+ 524288)
(def-u32s +bind-cap+ *bd-mod* *bd-sym* *bd-ns* *bd-def* *bd-vis* *bd-how* *bd-node* *bd-next* *bd-slot*)
(def-u32s +bind-hash+ *bd-hash*)
(def-u32-vars *nbind* *changed*)

(defun bind-slot (m sym ns)
  "the hash slot of the binding, or of the free place for it"
  (declare (type (unsigned-byte 32) m sym ns))
  (let ((slot (logand (wrap 32 (* (+ (* m 131071) (* sym 2) ns) 2654435761)) (- +bind-hash+ 1))))
    (declare (type (unsigned-byte 32) slot))
    (loop
      (let ((b (aref *bd-hash* slot)))
        (declare (type (unsigned-byte 32) b))
        (when (or (= b 0) (and (= (aref *bd-mod* b) m) (= (aref *bd-sym* b) sym) (= (aref *bd-ns* b) ns)))
          (return-from bind-slot slot)))
      (setq slot (logand (+ slot 1) (- +bind-hash+ 1))))
    0))

(defun lookup (m sym ns)
  "the binding of SYM in the module M, or 0"
  (declare (type (unsigned-byte 32) m sym ns))
  (if (= sym 0) 0 (aref *bd-hash* (bind-slot m sym ns))))

(defun add-binding (m sym ns def vis how node)
  "a new binding, in the module's chain"
  (declare (type (unsigned-byte 32) m sym ns def vis how node))
  (if (>= *nbind* (- +bind-cap+ 1))
      (progn (check-fail +r-full+ node) 0)
      (let ((b (+ *nbind* 1)))
        (declare (type (unsigned-byte 32) b))
        (setq *nbind* b *changed* 1)
        (setf (aref *bd-mod* b) m (aref *bd-sym* b) sym (aref *bd-ns* b) ns (aref *bd-def* b) def
              (aref *bd-vis* b) vis (aref *bd-how* b) how (aref *bd-node* b) node
              (aref *bd-next* b) (aref *df-first-bind* m) (aref *df-first-bind* m) b)
        b)))

(defun define (m sym ns def vis how node)
  "bind SYM in M: an item or a use shadows a glob, two of them clash"
  (declare (type (unsigned-byte 32) m sym ns def vis how node))
  (when (/= sym 0)
    (let ((slot (bind-slot m sym ns)))
      (declare (type (unsigned-byte 32) slot))
      (let ((b (aref *bd-hash* slot)))
        (declare (type (unsigned-byte 32) b))
        (cond
          ((= b 0)
           (let ((new (add-binding m sym ns def vis how node)))
             (declare (type (unsigned-byte 32) new))
             (setf (aref *bd-hash* slot) new (aref *bd-slot* new) slot)))
          ((= how +by-glob+)
           (when (>= (aref *bd-how* b) +by-glob+)
             (cond ((/= (aref *bd-def* b) def)
                    (when (= (aref *bd-how* b) +by-glob+) (setf (aref *bd-how* b) +by-clash+) (setq *changed* 1)))
                   ((not (within (aref *bd-vis* b) vis)) nil)
                   ((/= (aref *bd-vis* b) vis) (setf (aref *bd-vis* b) vis) (setq *changed* 1)))))
          ((>= (aref *bd-how* b) +by-glob+)
           (setf (aref *bd-def* b) def (aref *bd-vis* b) vis (aref *bd-how* b) how (aref *bd-node* b) node)
           (setq *changed* 1))
          ((and (= how +by-use+) (= (aref *bd-node* b) node) (= (aref *bd-def* b) def)) nil)
          (t (check-fail-name (cond ((and (= how +by-use+) (= (aref *bd-how* b) +by-use+)) +r-dup-use+)
                                   ((or (= how +by-use+) (= (aref *bd-how* b) +by-use+)) +r-use-item+)
                                   (t +r-dup-item+))
                             node sym)))))))

;;; ---- visibility ---------------------------------------------------------------------------------

(defun vis-path (path m)
  "the module of pub(in PATH), an ancestor of M"
  (declare (type (unsigned-byte 32) path m))
  (letu ((x (real-mod m)) (n (nn path)) (i 0))
    (when (> n 0)
      (sym-case (node-sym (kid (kid path 0) 0))
        ("crate" (setq x *root-mod* i 1))
        ("self" (setq i 1))
        ("super"
         (loop while (and (< i n) (sym-is (node-sym (kid (kid path i) 0)) "super"))
               do (if (= (parent-mod x) 0)
                      (check-fail +r-unresolved-path+ path)
                      (setq x (parent-mod x)))
                  (setq i (+ i 1))))
        (t (check-fail +r-unresolved-path+ path))))
    (loop while (and (< i n) (= *bad* 0))
          do (letu ((b (lookup x (node-sym (kid (kid path i) 0)) +ns-type+)))
               (if (or (= b 0) (/= (dk (aref *bd-def* b)) +d-mod+))
                   (check-fail +r-unresolved-path+ path)
                   (setq x (aref *bd-def* b))))
             (setq i (+ i 1)))
    (unless (within m x) (check-fail +r-unresolved-path+ path))
    x))

(defun vis-of (item m)
  "the module in which the item node ITEM, declared in M, is visible"
  (declare (type (unsigned-byte 32) item m))
  (letu ((v (if (and (> (nn item) 0) (= (nk (kid item 0)) +n-vis+)) (kid item 0) 0))
         (here (real-mod m)))
    (cond ((= v 0) here)
          ((= (nn v) 0) *root-mod*)
          ((= (nk (kid v 0)) +n-path+) (vis-path (kid v 0) m))
          ((sym-is (node-sym (kid v 0)) "crate") *root-mod*)
          ((sym-is (node-sym (kid v 0)) "super")
           (if (= (parent-mod here) 0)
               (progn (check-fail +r-unresolved-path+ v) here)
               (parent-mod here)))
          (t here))))

(defun narrower (a b)
  (declare (type (unsigned-byte 32) a b))
  (if (within a b) a b))

;;; ---- attributes ---------------------------------------------------------------------------------

(defun check-attribute (a)
  "an attribute that cannot change what a program means, else refused"
  (declare (type (unsigned-byte 32) a))
  (letu ((path (kid a 0)))
    (unless (and (= (nn path) 1)
                 (sym-in (node-sym (kid (kid path 0) 0))
                         "allow" "warn" "inline" "must_use" "cold" "doc" "no_std" "no_main"))
      (check-fail +r-attr+ a))))

;;; ---- core ---------------------------------------------------------------------------------------

;; core's module is in the root that check.lisp makes before a source's, bound in no module: a path
;; reaches it as core::, and its prelude is below each module
(def-u32-vars *core-mod* *prelude-mod*
  (*core-def* 0 "the first definition of core")
  (*core-at* 0 "where core's text starts in *SRC*: the source is below it")
  (*ndef0* 0 "the last definition of core once core is checked, else 0"))

(defun core-p (d)
  "is the definition D one of core's"
  (declare (type (unsigned-byte 32) d))
  (and (/= *core-def* 0) (>= d *core-def*) (or (= *ndef0* 0) (<= d *ndef0*))))

(defmacro core-def (module name)
  "the type, trait or function NAME of core::MODULE (both literals), or 0"
  `(let ((b (aref *df-first-bind* *core-mod*)) (found 0))
     (declare (type (unsigned-byte 32) b found))
     (loop while (/= b 0)
           do (when (sym-is (aref *bd-sym* b) ,module)
                (let ((x (aref *df-first-bind* (aref *bd-def* b))))
                  (declare (type (unsigned-byte 32) x))
                  (loop while (/= x 0)
                        do (when (sym-is (aref *bd-sym* x) ,name) (setq found (aref *bd-def* x)))
                           (setq x (aref *bd-next* x)))))
              (setq b (aref *bd-next* b)))
     found))

;;; ---- the collection -----------------------------------------------------------------------------

(defconstant +im-cap+ 16384)
(defconstant +list-cap+ 16384)
(def-u32s +im-cap+ *im-mod* *im-vis* *im-node* *im-path* *im-n* *im-glob* *im-sym* *im-under* *im-self*)
;; the traits imported as _, and every impl
(def-u32s +list-cap+ *under-mod* *under-def* *impls* *traits* *items*)
(def-u32-vars *nim* *nunder* *nimpls* *ntraits* (*nitems* 0 "every definition that has something to check, in source order"))

(defun add-item (d)
  (declare (type (unsigned-byte 32) d))
  (push-to *nitems* +list-cap+ (check-fail +r-full+ (aref *df-node* d)) *items* d))

(defun name-kid (item)
  "the ident of an item node, or 0"
  (declare (type (unsigned-byte 32) item))
  (find-kid item +n-ident+))

(defun item-kind-p (k)
  (declare (type (unsigned-byte 32) k))
  (in-set k +n-fn+ +n-struct+ +n-enum+ +n-union+ +n-trait+ +n-impl+ +n-mod+ +n-use+ +n-const+ +n-static+
          +n-type-alias+ +n-extern-block+ +n-extern-crate+ +n-macro-rules+ +n-item-macro+))

(defun unwrap (n)
  "what the attributed node N is on"
  (declare (type (unsigned-byte 32) n))
  (if (= (nk n) +n-attributed+) (last-kid n) n))

(defun add-import (m vis node path-from npath glob sym under self)
  (declare (type (unsigned-byte 32) m vis node path-from npath glob sym under self))
  (if (>= *nim* +im-cap+)
      (check-fail +r-full+ node)
      (letu ((i *nim*))
        (setf (aref *im-mod* i) m (aref *im-vis* i) vis (aref *im-node* i) node (aref *im-n* i) npath
              (aref *im-glob* i) glob (aref *im-sym* i) sym (aref *im-under* i) under (aref *im-self* i) self)
        ;; the segments are copied: the stack goes on
        (setf (aref *im-path* i) (with-pool (dotimes (k npath) (tmp-push (aref *tmp* (+ path-from k))))))
        (setq *nim* (+ i 1)))))

(defun collect-use (tree m vis from in-group)
  "the imports of TREE, whose prefix is the segments on *TMP* from FROM"
  (declare (type (unsigned-byte 32) tree m vis from in-group))
  (letu ((k (nk tree)) (n (- *ntmp* from)))
    (kcase k
      (+n-use-global+ (check-fail +r-extern-crate+ tree))
      (+n-use-glob+
       (if (= n 0)
           (check-fail +r-unresolved-use+ tree)
           (add-import m vis tree from n 1 0 0 0)))
      (+n-use-group+
       (letu ((top *ntmp*))
         (do-kids (c tree)
           (collect-use c m vis from 1)
           (setq *ntmp* top))))
      (t
       (letu ((id (kid tree 0)) (s (node-sym id)) (next (if (> (nn tree) 1) (kid tree 1) 0))
              (renamed (if (flag-p tree +fl-body+) 1 0)))
         (cond
           ((and (= in-group 1) (sym-is s "self") (or (= next 0) (= renamed 1)))
            (if (= n 0)
                (check-fail +r-unresolved-use+ tree)
                (letu ((last (if (= renamed 1) (node-sym next) (node-sym (aref *tmp* (- *ntmp* 1))))))
                  (add-import m vis tree from n 0 last 0 1))))
           ((or (= next 0) (= renamed 1))
            (tmp-push id)
            (letu ((alias (if (= renamed 1) (node-sym next) s)))
              (add-import m vis tree from (+ n 1) 0 alias (if (sym-is alias "_") 1 0) 0)))
           (t (tmp-push id)
              (collect-use next m vis from 0))))))))

(defun field-shape (node)
  "the shape of the struct or variant NODE"
  (declare (type (unsigned-byte 32) node))
  (cond ((flag-p node +fl-tuple+) +df-tuple+)
        ((or (flag-p node +fl-body+) (and (= (nk node) +n-struct+) (= (tok-kind (- (aref *nd-t1* node) 1)) +k-rbrace+)))
         +df-named+)
        (t +df-unit+)))

(defun collect-fields (node d m vis-default)
  "the fields of the struct or variant NODE as D's kids; VIS-DEFAULT 0: each field's own visibility"
  (declare (type (unsigned-byte 32) node d m vis-default))
  (letu ((from *ntmp*) (index 0))
    (do-kids (c node)
      (letu ((f (unwrap c)))
        (when (in-set (nk f) +n-field+ +n-tfield+)
          (letu ((sym (if (= (nk f) +n-field+) (node-sym (name-kid f)) 0))
                 (vis (if (= vis-default 0) (vis-of f m) vis-default)))
            (dotimes (k (- *ntmp* from))
              (when (and (/= sym 0) (= (aref *df-sym* (aref *tmp* (+ from k))) sym))
                (check-fail-name +r-dup-field+ f sym)))
            (letu ((fd (new-def +d-field+ sym d m f vis 0)))
              (setf (aref *df-value* fd) index)
              (tmp-push fd)
              (setq index (+ index 1)))
            (walk c m)))))
    (setf (aref *df-nkids* d) (- *ntmp* from)
          (aref *df-kids* d) (pool-take from))))

(defun collect-member (node owner m vis-default)
  "an item of an impl or a trait"
  (declare (type (unsigned-byte 32) node owner m vis-default))
  (letu ((item (unwrap node)) (k (nk item)) (vis vis-default) (d 0))
    (kcase k
      ((+n-doc+ +n-inner-doc+ +n-inner-attr+) (walk node m))
      (+n-item-macro+ (check-fail +r-macro+ item))
      (+n-type-alias+
       (if (= owner 0)
           (check-fail +r-assoc-type+ item)
           (letu ((at (vis-of item m)))
             (when (and (= (dk owner) +d-impl+) (not (flag-p (aref *df-node* owner) +fl-trait+)))
               (check-fail +r-inherent-assoc+ item))
             (when (= vis 0) (setq vis at))
             (when (/= (find-kid item +n-generics+) 0) (check-fail +r-assoc-generics+ item))
             (when (/= (find-kid item +n-where+) 0) (check-fail +r-assoc-generics+ item))
             (setq d (new-def +d-assoc+ (node-sym (name-kid item)) owner m item vis
                              (if (flag-p item +fl-body+) +df-body+ 0)))
             (tmp-push d)
             (setf (aref *nd-def* item) d)
             (add-item d)
             (walk node m))))
      (t
       (when (= vis 0) (setq vis (vis-of item m)))
       (when (and (= k +n-const+) (= (dk owner) +d-trait+)) (check-fail +r-assoc-const+ item))
       (when (and (= k +n-fn+) (or (flag-p item +fl-async+) (flag-p item +fl-const+)))
         (cond ((flag-p item +fl-async+) (check-fail +r-async+ item))
               ((or (= (dk owner) +d-trait+) (flag-p (aref *df-node* owner) +fl-trait+))
                (check-fail +r-const-in-trait+ item))
               (t (check-fail +r-const-fn+ item))))
       (letu ((sym (node-sym (name-kid item))))
         (setq d (new-def (if (= k +n-fn+) +d-fn+ +d-const+) sym owner m item vis
                          (logior (if (flag-p item +fl-unsafe+) +df-unsafe+ 0)
                                  (if (flag-p item +fl-body+) +df-body+ 0))))
         (tmp-push d)
         (setf (aref *nd-def* item) d)
         (add-item d))
       (walk node m)))))

(defun collect-members (node d m vis-default)
  (declare (type (unsigned-byte 32) node d m vis-default))
  (letu ((from *ntmp*))
    (do-kids (c node)
      (when (in-set (nk (unwrap c)) +n-fn+ +n-const+ +n-type-alias+ +n-item-macro+ +n-inner-attr+)
        (collect-member c d m vis-default)))
    (setf (aref *df-nkids* d) (- *ntmp* from)
          (aref *df-kids* d) (pool-take from))
    (dotimes (i (aref *df-nkids* d))
      (letu ((x (df-kid d i)))
        (dotimes (j i)
          ;; a type and a value may share a name
          (when (and (= (aref *df-sym* (df-kid d j)) (aref *df-sym* x))
                     (eq (= (dk (df-kid d j)) +d-assoc+) (= (dk x) +d-assoc+)))
            (check-fail-name +r-dup-method+ (aref *df-node* x) (aref *df-sym* x))))))))

(defun walk-children (n m)
  (declare (type (unsigned-byte 32) n m))
  (do-kids (c n) (walk c m)))

(defun collect-enum (item d m vis)
  (declare (type (unsigned-byte 32) item d m vis))
  (letu ((from *ntmp*))
    (do-ukids (v item)
      (when (= (nk v) +n-variant+)
        (when (and (> (nn v) 0) (= (nk (kid v 0)) +n-vis+)) (check-fail +r-private+ v))
        (letu ((sym (node-sym (name-kid v))) (vd (new-def +d-variant+ sym d m v vis (field-shape v))))
          (tmp-push vd)
          (setf (aref *nd-def* v) vd)
          (define d sym +ns-type+ vd vis +by-item+ v)
          (define d sym +ns-value+ vd vis +by-item+ v))))
    (setf (aref *df-nkids* d) (- *ntmp* from)
          (aref *df-kids* d) (pool-take from))
    (do-kids (c item)
      (letu ((v (unwrap c)))
        (if (= (nk v) +n-variant+)
            (collect-fields v (aref *nd-def* v) m vis)
            (walk c m))))))

(defun collect-item (item m)
  "define the item node ITEM in the module or block M"
  (declare (type (unsigned-byte 32) item m))
  (letu ((k (nk item)))
    (kcase k
      ((+n-macro-rules+ +n-item-macro+) (check-fail +r-macro+ item))
      (+n-union+ (check-fail +r-union+ item))
      (+n-extern-crate+ (check-fail +r-extern-crate+ item))
      (+n-use+
       (letu ((vis (vis-of item m)) (from *ntmp*))
         (collect-use (last-kid item) m vis from 0)
         (setq *ntmp* from)))
      (+n-impl+
       (letu ((d (new-def +d-impl+ 0 0 m item 0 (if (flag-p item +fl-unsafe+) +df-unsafe+ 0))))
         (setf (aref *nd-def* item) d)
         (add-item d)
         (push-to *nimpls* +list-cap+ (check-fail +r-full+ item) *impls* d)
         (do-kids (c item)
           (unless (in-set (nk (unwrap c)) +n-fn+ +n-const+ +n-type-alias+ +n-item-macro+)
             (walk c m)))
         (collect-members item d m (if (flag-p item +fl-trait+) *root-mod* 0))))
      (+n-extern-block+
       (letu ((abi (find-kid item +n-lit+)))
         (when (/= abi 0)
           (letu ((at (aref *tk-start* (aref *nd-t0* abi))))
             (unless (and (= (aref *tk-len* (aref *nd-t0* abi)) 3) (= (aref *src* (+ at 1)) 67))
               (check-fail +r-abi+ item)))))
       (do-kids (c item)
         (letu ((x (unwrap c)) (xk (nk x)))
           (kcase xk
             ((+n-fn+ +n-static+)
              (letu ((sym (node-sym (name-kid x))) (vis (vis-of x m))
                     (d (new-def (if (= xk +n-fn+) +d-fn+ +d-static+) sym 0 m x vis
                                 (logior +df-foreign+
                                         (if (flag-p x +fl-safe+) 0 +df-unsafe+)
                                         (if (flag-p x +fl-mut+) +df-mut+ 0)))))
                (setf (aref *nd-def* x) d)
                (add-item d)
                (define m sym +ns-value+ d vis +by-item+ x))
              (walk c m))
             (+n-item-macro+ (check-fail +r-macro+ x))
             (+n-type-alias+ (check-fail +r-extern-item+ x))
             (t (walk c m))))))
      (t
       (letu ((id (name-kid item)) (vis (vis-of item m)) (sym (node-sym id)) (d 0))
         (kcase k
           (+n-mod+
            (if (not (flag-p item +fl-body+))
                (check-fail +r-mod-file+ item)
                (let ((core (and (= m *root-mod*) (>= (tok-start (aref *nd-t0* item)) *core-at*))))
                  (setq d (new-def +d-mod+ sym 0 m item vis 0))
                  (cond (core (setq *core-mod* d *core-def* d))
                        (t (when (and (= m *root-mod*) (sym-is sym "core"))
                             (check-fail-name +r-core-shadow+ item sym))
                           (define m sym +ns-type+ d vis +by-item+ item)))
                  (when (and (= m *core-mod*) (sym-is sym "prelude")) (setq *prelude-mod* d))
                  (do-kids (c item)
                    (letu ((x (unwrap c)))
                      (if (item-kind-p (nk x))
                          (progn (walk-attrs c) (collect-item x d))
                          (walk c d)))))))
           (+n-struct+
            (letu ((shape (field-shape item)))
              (setq d (new-def +d-struct+ sym 0 m item vis shape))
              (setf (aref *nd-def* item) d)
              (add-item d)
              (do-kids (c item)
                (unless (in-set (nk (unwrap c)) +n-field+ +n-tfield+) (walk c m)))
              (collect-fields item d m 0)
              (define m sym +ns-type+ d vis +by-item+ item)
              (when (/= shape +df-named+)
                (letu ((cvis vis))
                  (do-df-kids (f d) (setq cvis (narrower cvis (aref *df-vis* f))))
                  (define m sym +ns-value+ d cvis +by-item+ item)))))
           (+n-enum+
            (setq d (new-def +d-enum+ sym 0 m item vis 0))
            (setf (aref *nd-def* item) d)
            (add-item d)
            (define m sym +ns-type+ d vis +by-item+ item)
            (collect-enum item d m vis))
           (+n-trait+
            (setq d (new-def +d-trait+ sym 0 m item vis (if (flag-p item +fl-unsafe+) +df-unsafe+ 0)))
            (setf (aref *nd-def* item) d)
            (add-item d)
            (push-to *ntraits* +list-cap+ (check-fail +r-full+ item) *traits* d)
            (define m sym +ns-type+ d vis +by-item+ item)
            (do-kids (c item)
              (unless (in-set (nk (unwrap c)) +n-fn+ +n-const+ +n-type-alias+ +n-item-macro+)
                (walk c m)))
            (collect-members item d m vis))
           (t
            (when (and (= k +n-fn+) (or (flag-p item +fl-async+) (flag-p item +fl-const+)))
              (check-fail (if (flag-p item +fl-async+) +r-async+ +r-const-fn+) item))
            (setq d (new-def (kcase k (+n-fn+ +d-fn+) (+n-const+ +d-const+) (+n-static+ +d-static+) (t +d-alias+))
                             sym 0 m item vis
                             (logior (if (flag-p item +fl-unsafe+) +df-unsafe+ 0)
                                     (if (flag-p item +fl-mut+) +df-mut+ 0)
                                     (if (flag-p item +fl-body+) +df-body+ 0))))
            (setf (aref *nd-def* item) d)
            (add-item d)
            (if (= k +n-type-alias+)
                (define m sym +ns-type+ d vis +by-item+ item)
                (unless (sym-is sym "_") (define m sym +ns-value+ d vis +by-item+ item)))
            (walk-children item m))))))))

(defun walk-attrs (n)
  "check the attributes of the attributed node N"
  (declare (type (unsigned-byte 32) n))
  (when (= (nk n) +n-attributed+)
    (dotimes (i (- (nn n) 1))
      (when (= (nk (kid n i)) +n-attr+) (check-attribute (kid n i))))))

(defun walk (n m)
  "the whole tree below N, in the module or block M: attributes, macros, blocks with items"
  (declare (type (unsigned-byte 32) n m))
  (when (= *bad* 0)
    (kcase (nk n)
      ((+n-attr+ +n-inner-attr+) (check-attribute n))
      ((+n-macro-expr+ +n-ty-macro+ +n-pat-macro+ +n-item-macro+) (check-fail +r-macro+ n))
      (+n-block+
       (letu ((items 0) (in m))
         (do-ukids (c n) (when (item-kind-p (nk c)) (setq items 1)))
         (when (= items 1)
           (setq in (new-def +d-block+ 0 0 m n 0 0))
           (setf (aref *nd-def* n) in))
         (do-kids (c n)
           (letu ((x (unwrap c)))
             (if (item-kind-p (nk x))
                 (progn (walk-attrs c) (collect-item x in))
                 (walk c in))))))
      ((+n-ident+ +n-lit+ +n-tt+) nil)
      (t (walk-children n m)))))

;; how much of each table is core's (check.lisp): a source adds after it, and its reset keeps it
(def-u32-vars *nbind0* *nim0* *nunder0* *nimpls0* *ntraits0* *nitems0* (*npool0* 1)
  (*root-bind0* 0 "the root's bindings before a source adds its own"))

(defun collect-crate (file)
  (declare (type (unsigned-byte 32) file))
  (if (= *ndef0* 0)
      (progn (setq *root-mod* (new-def +d-mod+ 0 0 0 file 0 0))
             (setf (aref *df-vis* *root-mod*) *root-mod*))
      (setf (aref *df-node* *root-mod*) file))
  (do-kids (c file)
    (letu ((x (unwrap c)))
      (if (item-kind-p (nk x))
          (progn (walk-attrs c) (collect-item x *root-mod*))
          (walk c *root-mod*)))))

;;; ---- names of core ------------------------------------------------------------------------------

(defun core-name-p (s)
  "a name of the standard prelude or of core and std"
  (declare (type (unsigned-byte 32) s))
  (sym-in s "Option" "Some" "None" "Result" "Ok" "Err" "Vec" "String" "Box" "Copy" "Clone" "Sized"
          "Send" "Sync" "Drop" "Fn" "FnMut" "FnOnce" "Iterator" "IntoIterator" "Default" "Eq"
          "PartialEq" "Ord" "PartialOrd" "Into" "From" "AsRef" "ToString" "drop" "core" "std" "alloc"))

(defun unresolved-in (x why n sym)
  "SYM is not in the module or enum X: of core's, this checker may only not declare it"
  (declare (type (unsigned-byte 32) x why n sym))
  (if (core-p x)
      (check-fail-name +r-core-name+ n sym)
      (unresolved why n sym)))

(defun unresolved (why n sym)
  "report the unknown name SYM: one of core's is a refusal, not an error"
  (declare (type (unsigned-byte 32) why n sym))
  (check-fail-name (if (core-name-p sym) +r-core-name+ why) n sym))

;;; ---- the imports --------------------------------------------------------------------------------

(defun prim-type (s)
  "the primitive type of the name S, or 0 [RUSTREF types]"
  (declare (type (unsigned-byte 32) s))
  (sym-case s
    ("bool" +ty-bool+) ("char" +ty-char+) ("str" +ty-str+)
    ("i8" (int-ty 0)) ("i16" (int-ty 1)) ("i32" (int-ty 2)) ("i64" (int-ty 3)) ("i128" (int-ty 4)) ("isize" (int-ty 5))
    ("u8" (int-ty 6)) ("u16" (int-ty 7)) ("u32" (int-ty 8)) ("u64" (int-ty 9)) ("u128" (int-ty 10)) ("usize" (int-ty 11))
    ("f32" (float-ty 32)) ("f64" (float-ty 64))
    (t 0)))

(defun lexical (m sym ns)
  "the binding of SYM from the module or block M: through the blocks, up to their module"
  (declare (type (unsigned-byte 32) m sym ns))
  (let ((x m))
    (declare (type (unsigned-byte 32) x))
    (loop
      (let ((b (lookup x sym ns)))
        (declare (type (unsigned-byte 32) b))
        (when (/= b 0) (return-from lexical b))
        (unless (= (dk x) +d-block+)
          (return-from lexical (if (= *prelude-mod* 0) 0 (lookup *prelude-mod* sym ns))))
        (setq x (aref *df-mod* x))))
    0))

(defun seg-sym (path i)
  (declare (type (unsigned-byte 32) path i))
  (node-sym (kid (kid path i) 0)))

(defun resolve-import (i ns final)
  "what the path of the import I names in the namespace NS -> the binding or 0; a glob: the module or
enum. FINAL 1 reports why"
  (declare (type (unsigned-byte 32) i ns final))
  (let ((list (aref *im-path* i)) (n (aref *im-n* i)) (glob (aref *im-glob* i)) (node (aref *im-node* i))
        (from (aref *im-mod* i)) (x 0) (k 0))
    (declare (type (unsigned-byte 32) list n glob node from x k))
    ;; the head
    (let ((s (node-sym (pl list 0))))
      (declare (type (unsigned-byte 32) s))
      (cond ((sym-is s "crate") (setq x *root-mod* k 1))
            ((sym-is s "self") (setq x (real-mod from) k 1))
            ((sym-is s "super")
             (setq x (real-mod from))
             (loop while (and (< k n) (sym-is (node-sym (pl list k)) "super"))
                   do (setq x (parent-mod x) k (+ k 1))
                      (when (= x 0) (when (= final 1) (check-fail +r-unresolved-path+ node))
                            (return-from resolve-import 0))))))
    (when (and (= k 0) (sym-is (node-sym (pl list 0)) "core") (= (lexical from (node-sym (pl list 0)) +ns-type+) 0))
      (setq x *core-mod* k 1))
    (when (and (> k 0) (>= k n))
      (return-from resolve-import (if (= glob 1) x 0)))
    (loop while (< k n)
          do (let ((s (node-sym (pl list k)))
                   (last (if (and (= k (- n 1)) (= glob 0)) 1 0))
                   (b 0))
               (declare (type (unsigned-byte 32) s last b))
               (setq b (if (= x 0)
                           (lexical from s (if (= last 1) ns +ns-type+))
                           (lookup x s (if (= last 1) ns +ns-type+))))
               (when (= b 0)
                 (when (= final 1) (unresolved-in (if (= x 0) 0 x) +r-unresolved-use+ node s))
                 (return-from resolve-import 0))
               (when (= (aref *bd-how* b) +by-clash+)
                 (check-fail-name +r-ambiguous+ node s)
                 (return-from resolve-import 0))
               (unless (within from (aref *bd-vis* b))
                 (check-fail-name +r-private+ node s)
                 (return-from resolve-import 0))
               (when (= last 1) (return-from resolve-import b))
               (setq x (aref *bd-def* b))
               (unless (or (= (dk x) +d-mod+) (= (dk x) +d-enum+))
                 (when (= final 1) (check-fail-name +r-unresolved-use+ node s))
                 (return-from resolve-import 0)))
             (setq k (+ k 1)))
    x))

(defun run-import (i)
  (declare (type (unsigned-byte 32) i))
  (let ((m (aref *im-mod* i)) (vis (aref *im-vis* i)) (node (aref *im-node* i)))
    (declare (type (unsigned-byte 32) m vis node))
    (if (= (aref *im-glob* i) 1)
        (let ((x (resolve-import i +ns-type+ 0)))
          (declare (type (unsigned-byte 32) x))
          (when (and (/= x 0) (/= x m))
            (let ((b (aref *df-first-bind* x)))
              (declare (type (unsigned-byte 32) b))
              (loop while (/= b 0)
                    do (when (and (< (aref *bd-how* b) +by-clash+) (within m (aref *bd-vis* b)))
                         (define m (aref *bd-sym* b) (aref *bd-ns* b) (aref *bd-def* b)
                                 (narrower vis (aref *bd-vis* b)) +by-glob+ node))
                       (setq b (aref *bd-next* b))))))
        (dotimes (ns 2)
          (when (or (= ns +ns-type+) (= (aref *im-self* i) 0))
            (let ((b (resolve-import i ns 0)))
              (declare (type (unsigned-byte 32) b))
              (when (/= b 0)
                (let ((def (aref *bd-def* b)))
                  (declare (type (unsigned-byte 32) def))
                  (when (= (aref *im-under* i) 0)
                    (define m (aref *im-sym* i) ns def (narrower vis (aref *bd-vis* b)) +by-use+ node))))))))))

(defun check-import (i)
  "after the fixed point: the import names something, what it bound still, and no more public"
  (declare (type (unsigned-byte 32) i))
  (let ((m (aref *im-mod* i)) (vis (aref *im-vis* i)) (node (aref *im-node* i)) (found 0) (public 0))
    (declare (type (unsigned-byte 32) m vis node found public))
    (if (= (aref *im-glob* i) 1)
        (when (= (resolve-import i +ns-type+ 1) 0) (check-fail +r-unresolved-use+ node))
        (progn
          (dotimes (ns 2)
            (when (or (= ns +ns-type+) (= (aref *im-self* i) 0))
              (let ((b (resolve-import i ns 0)))
                (declare (type (unsigned-byte 32) b))
                (when (/= b 0)
                  (setq found 1)
                  (when (within vis (aref *bd-vis* b)) (setq public 1))
                  (letu ((def (aref *bd-def* b)))
                    (if (= (aref *im-under* i) 1)
                        (when (= (dk def) +d-trait+)
                          (push-to *nunder* +list-cap+ (check-fail +r-full+ node)
                                   *under-mod* m *under-def* def))
                        (letu ((mine (lookup m (aref *im-sym* i) ns)))
                          (when (or (= mine 0) (/= (aref *bd-def* mine) def))
                            (check-fail-name +r-ambiguous+ node (aref *im-sym* i))))))))))
          (cond ((= found 0)
                 (resolve-import i +ns-type+ 1)
                 (check-fail +r-unresolved-use+ node))
                ;; a re-export of something less public than itself
                ((= public 0) (check-fail +r-reexport+ node)))))))

(defun resolve-imports ()
  (setq *changed* 1)
  (let ((pass 0))
    (declare (type (unsigned-byte 32) pass))
    (loop while (and (= *changed* 1) (= *bad* 0))
          do (setq *changed* 0 pass (+ pass 1))
             (when (> pass 256) (setq *bad* +r-deep+))
             (loop for i from *nim0* below *nim*
                   do (when (= *bad* 0) (run-import i)))))
  (loop for i from *nim0* below *nim*
        do (when (= *bad* 0) (check-import i))))

(defun resolve-reset ()
  "drop each definition and binding after core's"
  (loop for i from (+ *nbind0* 1) to *nbind*
        do (setf (aref *bd-hash* (aref *bd-slot* i)) 0))
  (names-reset)
  (setq *bad* 0 *bad-tok* 0 *bad-sym* 0 *npool* *npool0* *ntmp* 0 *ndef* *ndef0* *nbind* *nbind0*
        *nim* *nim0* *nunder* *nunder0* *nimpls* *nimpls0* *ntraits* *ntraits0* *nitems* *nitems0*)
  (if (= *ndef0* 0)
      (setq *core-mod* 0 *prelude-mod* 0 *core-def* 0)
      (setf (aref *df-first-bind* *root-mod*) *root-bind0*)))
