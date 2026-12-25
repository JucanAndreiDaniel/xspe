;;;; region.lisp - the borrow checker's lifetimes: written types, signatures, variance, outlives [RUSTREF]
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A type has one region for each reference and each lifetime argument in it, in the order of a
;;;; preorder walk. A type parameter and a projection have none: they are opaque. The regions of a
;;;; value are a span of *RP*. What a struct, an enum or a function writes is a template: a span of
;;;; *RT*, whose codes stand for its lifetimes (0 is 'static).

(in-package :xcc.rust)

(defconstant +rp-cap+ 262144)
(defconstant +rt-cap+ 65536)
(defconstant +rs-cap+ 4096)

(def-u32s +rp-cap+ *rp*)
(def-u32s +rt-cap+ *rt*)
(def-u32s +rs-cap+ *rs*)
(def-u32-vars *nrp* *nrt* (*nrs* 0 "the walker's stack"))

;; per definition: a template's place in *RT* (0: none yet), the codes it uses, a function's parts
(def-u32s +def-cap+ *sg-at* *sg-ncode* *sg-self* *sg-npair* *sg-pair* *var-at* *io-at* *io-n*)

(defun bk-fail (why n)
  (declare (type (unsigned-byte 32) why n))
  (check-fail why n))

;;; ---- the size of a type's span ------------------------------------------------------------------

(defun nslots (ty)
  "how many regions a value of TY has"
  (declare (type (unsigned-byte 32) ty))
  (letu ((n 0))
    (kcase (tk ty)
      (+ty-ref+ (+ 1 (nslots (elem ty))))
      (+ty-adt+
       (setq n (aref *df-nlt* (ta ty)))
       (dotimes (i (tn ty)) (setq n (+ n (nslots (targ ty i)))))
       n)
      ;; a function item's first entry is its signature
      (+ty-fnitem+
       (loop for i from 1 below (tn ty) do (setq n (+ n (nslots (targ ty i)))))
       n)
      (t (dotimes (i (tn ty)) (setq n (+ n (nslots (targ ty i)))))
         n))))

(defun targ-offset (ty i)
  "where the regions of the argument I start in TY's span"
  (declare (type (unsigned-byte 32) ty i))
  (letu ((n (kcase (tk ty) (+ty-adt+ (aref *df-nlt* (ta ty))) (+ty-ref+ 1) (t 0))))
    (dotimes (j i) (setq n (+ n (nslots (targ ty j)))))
    n))

(defun rs-push (x)
  (declare (type (unsigned-byte 32) x))
  (push-to *nrs* +rs-cap+ (bk-fail +r-full+ 0) *rs* x))

(defun rp-take (from)
  "the walker's entries from FROM, moved to *RP* -> their place"
  (declare (type (unsigned-byte 32) from))
  (letu ((at *nrp*) (n (- *nrs* from)))
    (if (>= (+ at n) +rp-cap+)
        (progn (bk-fail +r-full+ 0) (setq *nrs* from) 0)
        (progn (dotimes (i n) (setf (aref *rp* (+ at i)) (aref *rs* (+ from i))))
               (setq *nrp* (+ at n) *nrs* from)
               at))))

(defun rt-take (from)
  (declare (type (unsigned-byte 32) from))
  (letu ((at *nrt*) (n (- *nrs* from)))
    (if (>= (+ at n) +rt-cap+)
        (progn (bk-fail +r-full+ 0) (setq *nrs* from) 1)
        (progn (dotimes (i n) (setf (aref *rt* (+ at i)) (aref *rs* (+ from i))))
               (setq *nrt* (+ at n) *nrs* from)
               at))))

(defmacro with-rp (&body body)
  "collect RS-PUSHes in BODY into *RP* -> span offset"
  (let ((f (gensym "FR")))
    `(letu ((,f *nrs*)) ,@body (rp-take ,f))))

(defmacro with-rt (&body body)
  "collect RS-PUSHes in BODY into *RT* -> template offset"
  (let ((f (gensym "FR")))
    `(letu ((,f *nrs*)) ,@body (rt-take ,f))))

;;; ---- the walk of a written type -----------------------------------------------------------------

(defenum el
  (new "an elided lifetime is one more")
  (fixed "it is *TW-FIXED*")
  (none "it cannot be decided"))

(defconstant +tl-cap+ 256)
(def-u32s +tl-cap+ *tl-sym* *tl-val*)
(def-u32-vars
  (*ntl* 0 "the lifetime names in scope")
  (*tw-body* 0 "1: the walk makes regions of a body, 0: codes of a template")
  *tw-elide* *tw-fixed*
  (*tw-self-at* 0 "the template of Self, in *RT*, or the body's span of Self in *RP*")
  *tw-self-n* (*tw-code* 0 "the codes of the template so far")
  (*tw-one* #xFFFFFFFF "the one lifetime that the walk saw, if *TW-MANY* is 0")
  *tw-many* (*tw-node* 0 "a node to report at")
  (*nrg* 1 "the regions of the body; 0 is 'static"))

(defun tw-seen (v)
  (declare (type (unsigned-byte 32) v))
  (cond ((= *tw-one* #xFFFFFFFF) (setq *tw-one* v))
        ((/= *tw-one* v) (setq *tw-many* 1))
        (t nil)))

(defun new-region ()
  (let ((r *nrg*))
    (declare (type (unsigned-byte 32) r))
    (setq *nrg* (+ r 1))
    r))

(defun tw-new ()
  (cond ((= *tw-body* 1) (new-region))
        (t (setq *tw-code* (+ *tw-code* 1))
           *tw-code*)))

(defun tw-elided ()
  (cond ((= *tw-elide* +el-new+) (let ((v (tw-new))) (declare (type (unsigned-byte 32) v)) (tw-seen v) v))
        ((= *tw-elide* +el-fixed+) *tw-fixed*)
        (t (bk-fail +r-bk-lifetime+ *tw-node*) 0)))

(defun tw-lifetime (lt)
  "the value of the written lifetime node LT"
  (declare (type (unsigned-byte 32) lt))
  (let ((s (node-sym lt)))
    (declare (type (unsigned-byte 32) s))
    (cond ((sym-is s "'static") (tw-seen 0) 0)
          ((sym-is s "'_") (tw-elided))
          (t (let ((i *ntl*))
               (declare (type (unsigned-byte 32) i))
               (loop while (> i 0)
                     do (setq i (- i 1))
                        (when (= (aref *tl-sym* i) s)
                          (tw-seen (aref *tl-val* i))
                          (return-from tw-lifetime (aref *tl-val* i))))
               (bk-fail +r-bk-lifetime+ lt)
               0)))))

(defun tl-bind (sym val)
  (declare (type (unsigned-byte 32) sym val))
  (push-to *ntl* +tl-cap+ (bk-fail +r-full+ *tw-node*) *tl-sym* sym *tl-val* val))

(defun tw-absent (ty)
  "a type that is not written: each region is one more"
  (declare (type (unsigned-byte 32) ty))
  (dotimes (i (nslots ty))
    (rs-push (if (= *tw-body* 1) (new-region) (tw-elided)))))

(defun self-path-p (path)
  (declare (type (unsigned-byte 32) path))
  (and (= (nn path) 1) (/= (nk (kid path 0)) +n-qself+) (= (nn (kid path 0)) 1)
       (sym-is (seg-sym path 0) "Self")))

(defun tw-self ()
  (dotimes (i *tw-self-n*)
    (rs-push (if (= *tw-body* 1) (aref *rp* (+ *tw-self-at* i)) (aref *rt* (+ *tw-self-at* i))))))

(defun tw-path (path ty)
  (declare (type (unsigned-byte 32) path ty))
  (cond
    ((self-path-p path)
     (if (= *tw-self-n* (nslots ty)) (tw-self) (bk-fail +r-bk-lifetime+ path)))
    ((/= (tk ty) +ty-adt+) (bk-fail +r-bk-lifetime+ path))
    ((= (nk (kid path 0)) +n-qself+) (bk-fail +r-bk-assoc+ path))
    ((sym-is (seg-sym path 0) "Self") (bk-fail +r-bk-assoc+ path))
    (t
     (rpath path +ns-type+)
     (cond
       ((or (/= *bad* 0) (< *r-next* (nn path)) (= *r-def* 0) (/= *r-def* (ta ty)))
        ;; an alias, or a projection that is the type
        (bk-fail +r-bk-alias+ path))
       (t
        (let ((seg (kid path (- (nn path) 1))) (d (ta ty)) (nlt 0) (given 0) (types 0) (args 0))
          (declare (type (unsigned-byte 32) seg d nlt given types args))
          (setq nlt (aref *df-nlt* d) args (seg-args seg))
          (when (/= args 0)
            (dotimes (i (nn args))
              (when (= (nk (kid args i)) +n-lifetime+)
                (rs-push (tw-lifetime (kid args i)))
                (setq given (+ given 1)))))
          (when (= given 0)
            (dotimes (i nlt)
              (rs-push (tw-elided))))
          (when (/= args 0)
            (dotimes (i (nn args))
              (let ((a (kid args i)))
                (declare (type (unsigned-byte 32) a))
                (when (and (/= (nk a) +n-lifetime+) (< types (tn ty)))
                  (if (or (= (nk a) +n-assoc-eq+) (= (nk a) +n-assoc-bound+))
                      (bk-fail +r-bk-assoc+ a)
                      (tw a (targ ty types)))
                  (setq types (+ types 1))))))
          (loop while (< types (tn ty))
                do (tw-absent (targ ty types))
                   (setq types (+ types 1)))))))))

(defun tw (ast ty)
  "push the regions, or the codes, of TY as AST writes it; AST 0: not written"
  (declare (type (unsigned-byte 32) ast ty))
  (when (and (> (nslots ty) 0) (= *bad* 0))
    (if (= ast 0)
        (tw-absent ty)
        (progn
          (setq *tw-node* ast)
          (kcase (nk ast)
            (+n-attributed+ (tw (last-kid ast) ty))
            (+n-path+ (tw-path ast ty))
            (+n-ty-infer+ (tw-absent ty))
            (+n-ty-tuple+
             (if (and (= (nn ast) 1) (not (flag-p ast +fl-comma+)))
                 (tw (kid ast 0) ty)
                 (dotimes (i (nn ast)) (tw (kid ast i) (targ ty i)))))
            (+n-ty-ref+
             (if (= (tk ty) +ty-ref+)
                 (progn
                   (rs-push (if (= (nk (kid ast 0)) +n-lifetime+) (tw-lifetime (kid ast 0)) (tw-elided)))
                   (tw (last-kid ast) (elem ty)))
                 (bk-fail +r-bk-lifetime+ ast)))
            (+n-ty-array+
             (if (in-set (tk ty) +ty-array+ +ty-slice+) (tw (kid ast 0) (elem ty)) (bk-fail +r-bk-lifetime+ ast)))
            (+n-ty-ptr+
             (if (= (tk ty) +ty-ptr+) (tw (kid ast 0) (elem ty)) (bk-fail +r-bk-lifetime+ ast)))
            (t (bk-fail +r-bk-lifetime+ ast)))))))

;;; ---- the generic arguments of an instantiation -------------------------------------------------

(defconstant +pm-cap+ 256)
(def-u32s +pm-cap+ *pm-def-a* *pm-span* *cm-val*)
(def-u32-vars (*npmap* 0 "the type parameters whose arguments' spans are known"))

(defun pm-find (p)
  "the span of the arguments of the parameter P, or #xFFFFFFFF"
  (declare (type (unsigned-byte 32) p))
  (dotimes (i *npmap*)
    (when (= (aref *pm-def-a* i) p) (return-from pm-find (aref *pm-span* i))))
  #xFFFFFFFF)

(defun pm-add (p span)
  (declare (type (unsigned-byte 32) p span))
  (push-to *npmap* +pm-cap+ (bk-fail +r-full+ *tw-node*) *pm-def-a* p *pm-span* span))

(defun copy-span (sp n)
  (declare (type (unsigned-byte 32) sp n))
  (dotimes (i n) (rs-push (aref *rp* (+ sp i)))))

(defun inst (gty cty at)
  "push the regions of the concrete type CTY, an instance of the generic GTY whose template starts at
*RT* AT: codes map by *CM-VAL*, parameters by the spans of PM-FIND -> the template's place after GTY"
  (declare (type (unsigned-byte 32) gty cty at))
  (let ((g (tk gty)) (p at))
    (declare (type (unsigned-byte 32) g p))
    (cond
      ((= g +ty-param+)
       (let ((n (nslots cty)) (s (pm-find (ta gty))))
         (declare (type (unsigned-byte 32) n s))
         (cond ((= n 0) nil)
               ((= s #xFFFFFFFF) (bk-fail +r-bk-lifetime+ *tw-node*))
               (t (copy-span s n)))
         p))
      ((= g +ty-proj+)
       (when (> (nslots cty) 0) (bk-fail +r-bk-assoc+ *tw-node*))
       p)
      ((= (nslots cty) 0) (+ p (nslots gty)))
      ((/= g (tk cty)) (bk-fail +r-bk-lifetime+ *tw-node*) p)
      ((= g +ty-ref+)
       (rs-push (aref *cm-val* (aref *rt* p)))
       (inst (elem gty) (elem cty) (+ p 1)))
      (t
       (when (= g +ty-adt+)
         (dotimes (i (aref *df-nlt* (ta gty)))
           (rs-push (aref *cm-val* (aref *rt* p)))
           (setq p (+ p 1))))
       (dotimes (i (tn gty))
         (setq p (inst (targ gty i) (targ cty i) p)))
       p))))

;;; ---- the templates of fields --------------------------------------------------------------------

(defun lt-names (node)
  "bind the lifetime parameters of the item NODE, numbered after *TW-CODE* -> how many"
  (declare (type (unsigned-byte 32) node))
  (let ((g (find-kid node +n-generics+)) (n 0))
    (declare (type (unsigned-byte 32) g n))
    (when (/= g 0)
      (dotimes (i (nn g))
        (let ((p (unwrap (kid g i))))
          (declare (type (unsigned-byte 32) p))
          (when (= (nk p) +n-lt-param+)
            (tl-bind (node-sym (kid p 0)) (tw-new))
            (setq n (+ n 1))))))
    n))

(defun lifetime-bounds (node)
  "has NODE a bound that a lifetime is in"
  (declare (type (unsigned-byte 32) node))
  (let ((k (nk node)))
    (declare (type (unsigned-byte 32) k))
    (cond ((= k +n-lt-param+) (> (nn node) 1))
          ((= k +n-bound+) (or (= (nk (kid node 0)) +n-lifetime+) (lifetime-bounds (kid node 0))))
          ((= k +n-wpred+)
           (if (= (nk (kid node 0)) +n-lifetime+)
               (> (nn node) 1)
               (progn (dotimes (i (nn node))
                        (when (lifetime-bounds (kid node i)) (return-from lifetime-bounds t)))
                      nil)))
          ((or (= k +n-generics+) (= k +n-where+) (= k +n-bounds+) (= k +n-attributed+) (= k +n-ty-param+)
               (= k +n-path+) (= k +n-seg+) (= k +n-gargs+) (= k +n-assoc-eq+) (= k +n-assoc-bound+))
           (dotimes (i (nn node))
             (let ((c (kid node i)))
               (declare (type (unsigned-byte 32) c))
               (when (lifetime-bounds c) (return-from lifetime-bounds t))
               ;; a lifetime or a reference in the arguments of a bound's trait
               (when (and (= k +n-gargs+) (or (= (nk c) +n-lifetime+) (= (nk c) +n-ty-ref+)))
                 (return-from lifetime-bounds t))))
           nil)
          (t nil))))

(defun item-lifetime-bounds (node)
  (declare (type (unsigned-byte 32) node))
  (let ((g (find-kid node +n-generics+)) (w (find-kid node +n-where+)) (b (find-kid node +n-bounds+)))
    (declare (type (unsigned-byte 32) g w b))
    (or (and (/= g 0) (lifetime-bounds g)) (and (/= w 0) (lifetime-bounds w))
        (and (/= b 0) (lifetime-bounds b)))))

(defun adt-fields-template (d owner)
  "the templates of the fields of the struct or variant D of the struct or enum OWNER"
  (declare (type (unsigned-byte 32) d owner))
  (do-df-kids (f d)
    (setq *cur-mod* (aref *df-mod* owner))
    (setf (aref *sg-at* f) (with-rt (tw (last-kid (aref *df-node* f)) (aref *df-type* f))))))

(defun adt-template (d)
  "lower the fields of the struct or enum D to templates, once a source"
  (declare (type (unsigned-byte 32) d))
  (when (= (aref *sg-at* d) 0)
    (setf (aref *sg-at* d) 1)
    (with-saved (*cur-mod* *ngs* *nls* *self-ty*)
      (enter-item d)
      (setq *ntl* 0 *tw-body* 0 *tw-elide* +el-none+ *tw-code* 0 *tw-self-n* 0)
      (when (item-lifetime-bounds (aref *df-node* d)) (bk-fail +r-bk-bound+ (aref *df-node* d)))
      (lt-names (aref *df-node* d))
      ;; Self: the lifetimes in their order; the parameters have no regions
      (setq *tw-self-n* *tw-code*
            *tw-self-at* (with-rt (dotimes (i *tw-code*) (rs-push (+ i 1)))))
      (if (= (dk d) +d-enum+)
          (do-df-kids (v d) (adt-fields-template v d))
          (adt-fields-template d d)))))

;;; ---- variance and the outlives that fields imply ------------------------------------------------

(defenum var bi co contra inv)
(def-u32-vars *var-changed* *var-adt*)

(defun compose (a b)
  "the variance of B's place inside A's [RUSTREF subtyping and variance]"
  (declare (type (unsigned-byte 32) a b))
  (cond ((or (= a +var-bi+) (= b +var-bi+)) +var-bi+)
        ((= a +var-co+) b)
        ((= b +var-co+) a)
        ((or (= a +var-inv+) (= b +var-inv+)) +var-inv+)
        (t +var-co+)))

(defun var-of (d i)
  "the variance of the struct or enum D in its lifetime or (after them) type parameter I"
  (declare (type (unsigned-byte 32) d i))
  (aref *rt* (+ (aref *var-at* d) i)))

(defun var-note (i v)
  (declare (type (unsigned-byte 32) i v))
  (let ((at (+ (aref *var-at* *var-adt*) i)))
    (declare (type (unsigned-byte 32) at))
    (let ((new (logior (aref *rt* at) v)))
      (declare (type (unsigned-byte 32) new))
      (unless (= new (aref *rt* at))
        (setf (aref *rt* at) new)
        (setq *var-changed* 1)))))

(defun param-index (d p)
  "which parameter of D is the definition P, or #xFFFFFFFF"
  (declare (type (unsigned-byte 32) d p))
  (dotimes (i (aref *df-ngens* d))
    (when (= (pl (aref *df-gens* d) i) p) (return-from param-index i)))
  #xFFFFFFFF)

(defun vwalk (ty at v)
  "note the variance of *VAR-ADT*'s parameters in TY, whose template is at *RT* AT, under V"
  (declare (type (unsigned-byte 32) ty at v))
  (letu ((p at))
    (kcase (tk ty)
      (+ty-param+
       (letu ((i (param-index *var-adt* (ta ty))))
         (when (/= i #xFFFFFFFF) (var-note (+ (aref *df-nlt* *var-adt*) i) v)))
       p)
      (+ty-ref+
       (letu ((code (aref *rt* p)))
         (when (> code 0) (var-note (- code 1) v)))
       (vwalk (elem ty) (+ p 1) (compose v (if (= (ta ty) 1) +var-inv+ +var-co+))))
      (+ty-ptr+ (vwalk (elem ty) p (compose v (if (= (ta ty) 1) +var-inv+ +var-co+))))
      (+ty-fnptr+
       (dotimes (i (tn ty))
         (setq p (vwalk (targ ty i) p (compose v (if (< (+ i 1) (tn ty)) +var-contra+ +var-co+)))))
       p)
      (+ty-proj+
       (dotimes (i (tn ty)) (setq p (vwalk (targ ty i) p +var-inv+)))
       p)
      (+ty-adt+
       (letu ((e (ta ty)) (nlt (aref *df-nlt* e)))
         (dotimes (j nlt)
           (letu ((code (aref *rt* p)))
             (when (> code 0) (var-note (- code 1) (compose v (var-of e j)))))
           (setq p (+ p 1)))
         (dotimes (j (tn ty))
           (setq p (vwalk (targ ty j) p (compose v (var-of e (+ nlt j)))))))
       p)
      (t (dotimes (i (tn ty)) (setq p (vwalk (targ ty i) p v)))
         p))))

;; the outlives that an ADT's fields imply: pairs (source, target) in *IO*; a source is a lifetime's
;; code or +SRC-PARAM+ and a parameter's index, a target is a lifetime's code or 0 for 'static
(defconstant +src-param+ 1024)
(defconstant +io-max+ 32)
(defconstant +io-cap+ 65536)
(def-u32s +io-cap+ *io-src* *io-tgt*)
(def-u32s 64 *under*)
(def-u32-vars *nio* (*nunder-r* 0 "the targets that a walk is under"))

(defun io-note (src tgt)
  (declare (type (unsigned-byte 32) src tgt))
  (unless (= src tgt)
    (letu ((at (aref *io-at* *var-adt*)) (n (aref *io-n* *var-adt*)))
      (dotimes (i n)
        (when (and (= (aref *io-src* (+ at i)) src) (= (aref *io-tgt* (+ at i)) tgt))
          (return-from io-note nil)))
      (if (>= n +io-max+)
          (bk-fail +r-full+ (aref *df-node* *var-adt*))
          (progn (setf (aref *io-src* (+ at n)) src (aref *io-tgt* (+ at n)) tgt
                       (aref *io-n* *var-adt*) (+ n 1))
                 (setq *var-changed* 1))))))

(defun io-source (src)
  "SRC is under each target that the walk is under"
  (declare (type (unsigned-byte 32) src))
  (dotimes (i *nunder-r*)
    (io-note src (aref *under* i))))

(defun under-push (x)
  (declare (type (unsigned-byte 32) x))
  (push-to *nunder-r* 64 (bk-fail +r-deep+ 0) *under* x))

(defun owalk (ty at)
  "note the outlives that TY, whose template is at *RT* AT, asks of *VAR-ADT*'s parameters"
  (declare (type (unsigned-byte 32) ty at))
  (letu ((p at))
    (kcase (tk ty)
      (+ty-param+
       (letu ((i (param-index *var-adt* (ta ty))))
         (when (/= i #xFFFFFFFF) (io-source (+ +src-param+ i))))
       p)
      (+ty-ref+
       (letu ((code (aref *rt* p)))
         (io-source code)
         (with-saved (*nunder-r*)
           (under-push code)
           (setq p (owalk (elem ty) (+ p 1))))
         p))
      (+ty-adt+
       (letu ((e (ta ty)) (nlt (aref *df-nlt* e)) (start at))
         (dotimes (j nlt)
           (io-source (aref *rt* p))
           (setq p (+ p 1)))
         (dotimes (j (tn ty))
           (setq p (owalk (targ ty j) p)))
         ;; E's own pairs, with its parameters replaced
         (dotimes (i (aref *io-n* e))
           (letu ((src (aref *io-src* (+ (aref *io-at* e) i)))
                  (tgt (aref *io-tgt* (+ (aref *io-at* e) i)))
                  (t2 (if (= tgt 0) 0 (aref *rt* (+ start (- tgt 1))))))
             ;; the pair alone, not what the walk is under
             (with-saved ((*nunder-r* 0))
               (under-push t2)
               (if (< src +src-param+)
                   (io-source (if (= src 0) 0 (aref *rt* (+ start (- src 1)))))
                   (letu ((j (- src +src-param+)) (q (+ start nlt)))
                     (dotimes (m j) (setq q (+ q (nslots (targ ty m)))))
                     (owalk (targ ty j) q))))))
         p))
      (t (dotimes (i (tn ty)) (setq p (owalk (targ ty i) p)))
         p))))

(defun variances ()
  "each struct's and enum's variance and implied outlives, after their templates"
  (setq *nio* 0)
  (do-items (d)
    (when (and (= *bad* 0) (in-set (dk d) +d-struct+ +d-enum+))
      (adt-template d)
      (setf (aref *var-at* d) (with-rt (dotimes (j (+ (aref *df-nlt* d) (aref *df-ngens* d))) (rs-push 0))))
      (if (>= (+ *nio* +io-max+) +io-cap+)
          (bk-fail +r-full+ (aref *df-node* d))
          (progn (setf (aref *io-at* d) *nio* (aref *io-n* d) 0)
                 (setq *nio* (+ *nio* +io-max+))))))
  (setq *var-changed* 1)
  (letu ((rounds 0))
    (loop while (and (= *var-changed* 1) (= *bad* 0) (< rounds 64))
          do (setq *var-changed* 0 rounds (+ rounds 1))
             (do-items (d)
               (when (in-set (dk d) +d-struct+ +d-enum+)
                 (setq *var-adt* d)
                 (letu ((nv (if (= (dk d) +d-enum+) (aref *df-nkids* d) 1)))
                   (dotimes (v nv)
                     (do-df-kids (f (if (= (dk d) +d-enum+) (df-kid d v) d))
                       (vwalk (aref *df-type* f) (aref *sg-at* f) +var-co+)
                       (setq *nunder-r* 0)
                       (owalk (aref *df-type* f) (aref *sg-at* f))))))))
    (when (= *var-changed* 1) (bk-fail +r-deep+ 0))))

;;; ---- the templates of functions -----------------------------------------------------------------

;; a function's template: its parameters then its result, at *SG-AT*; its impl's Self at *SG-SELF*; the
;; declared 'a: 'b of codes, at *SG-PAIR*
(defun pair-note (d a b)
  (declare (type (unsigned-byte 32) d a b))
  (cond ((>= (+ *nrt* 2) +rt-cap+) (bk-fail +r-full+ (aref *df-node* d)))
        (t (when (= (aref *sg-npair* d) 0) (setf (aref *sg-pair* d) *nrt*))
           (setf (aref *rt* *nrt*) a (aref *rt* (+ *nrt* 1)) b)
           (setq *nrt* (+ *nrt* 2))
           (setf (aref *sg-npair* d) (+ (aref *sg-npair* d) 1)))))

(defun lt-code (lt)
  (declare (type (unsigned-byte 32) lt))
  (let ((s (node-sym lt)))
    (declare (type (unsigned-byte 32) s))
    (cond ((sym-is s "'static") 0)
          (t (let ((i *ntl*))
               (declare (type (unsigned-byte 32) i))
               (loop while (> i 0)
                     do (setq i (- i 1))
                        (when (= (aref *tl-sym* i) s) (return-from lt-code (aref *tl-val* i))))
               (bk-fail +r-bk-bound+ lt)
               0)))))

(defun outlives-decls (d node)
  "note the 'a: 'b that NODE's generics and where clause declare; refuse any other bound on a lifetime"
  (declare (type (unsigned-byte 32) d node))
  (let ((g (find-kid node +n-generics+)) (w (find-kid node +n-where+)))
    (declare (type (unsigned-byte 32) g w))
    (when (/= g 0)
      (dotimes (i (nn g))
        (let ((p (unwrap (kid g i))))
          (declare (type (unsigned-byte 32) p))
          (cond ((= (nk p) +n-lt-param+)
                 (loop for j from 1 below (nn p)
                       do (pair-note d (lt-code (kid p 0)) (lt-code (kid p j)))))
                (t (when (lifetime-bounds p) (bk-fail +r-bk-bound+ p)))))))
    (when (/= w 0)
      (dotimes (i (nn w))
        (let ((p (kid w i)))
          (declare (type (unsigned-byte 32) p))
          (cond ((= (nk (kid p 0)) +n-lifetime+)
                 (loop for j from 1 below (nn p)
                       do (pair-note d (lt-code (kid p 0)) (lt-code (kid p j)))))
                (t (when (lifetime-bounds p) (bk-fail +r-bk-bound+ p)))))))))

(defun impl-self-node (impl)
  "the node that writes the Self type of the impl IMPL"
  (declare (type (unsigned-byte 32) impl))
  (let ((node (aref *df-node* impl)) (first 0) (second 0))
    (declare (type (unsigned-byte 32) node first second))
    (dotimes (i (nn node))
      (let ((c (kid node i)))
        (declare (type (unsigned-byte 32) c))
        (let ((k (nk c)))
          (declare (type (unsigned-byte 32) k))
          (when (or (= k +n-path+) (and (>= k +n-ty-tuple+) (<= k +n-ty-macro+)))
            (if (= first 0) (setq first c) (setq second c))))))
    (if (flag-p node +fl-trait+) second first)))

(defun distinct-span (from)
  "are the walker's codes from FROM all different, none 'static"
  (declare (type (unsigned-byte 32) from))
  (loop for i from from below *nrs*
        do (when (= (aref *rs* i) 0) (return-from distinct-span nil))
           (loop for j from from below i
                 do (when (= (aref *rs* i) (aref *rs* j)) (return-from distinct-span nil))))
  t)

(defun impl-scope (o)
  "bind the lifetimes of the impl O and make Self's template"
  (declare (type (unsigned-byte 32) o))
  (let ((node (aref *df-node* o)) (from *nrs*))
    (declare (type (unsigned-byte 32) node from))
    (lt-names node)
    (setq *tw-self-n* 0 *tw-elide* +el-new+)
    (tw (impl-self-node o) (aref *df-type* o))
    (unless (distinct-span from) (bk-fail +r-bk-impl+ node))
    (setq *tw-self-n* (- *nrs* from))
    (setq *tw-self-at* (rt-take from))
    ;; the trait's arguments borrow nothing
    (when (/= (aref *df-trait* o) 0)
      (dotimes (i (aref *df-ngens* (aref *df-trait* o)))
        (when (> (nslots (pl (aref *df-targs* o) i)) 0) (bk-fail +r-bk-impl+ node))))))

(defun self-param-template (p sty)
  "push the codes of the self parameter P, whose type is STY -> the code of its reference, or #xFFFFFFFF"
  (declare (type (unsigned-byte 32) p sty))
  (cond ((flag-p p +fl-body+)
         (let ((from *nrs*) (w (last-kid p)))
           (declare (type (unsigned-byte 32) from w))
           (tw w sty)
           (if (and (= (tk sty) +ty-ref+) (> *nrs* from)) (aref *rs* from) #xFFFFFFFF)))
        ((flag-p p +fl-ref+)
         (let ((lt (find-kid p +n-lifetime+)) (v 0))
           (declare (type (unsigned-byte 32) lt v))
           (setq v (if (= lt 0) (tw-elided) (tw-lifetime lt)))
           (rs-push v)
           (tw-self)
           v))
        (t (tw-self) #xFFFFFFFF)))

(defun fn-template (d)
  "lower the signature of the function D to its template, once a source"
  (declare (type (unsigned-byte 32) d))
  (when (= (aref *sg-at* d) 0)
    (setf (aref *sg-npair* d) 0)
    (letu ((node (aref *df-node* d)) (o (aref *df-owner* d)) (sig (aref *df-type* d)))
      (with-saved (*cur-mod* *ngs* *nls* *self-ty*)
        (enter-item d)
        (setq *ntl* 0 *tw-body* 0 *tw-code* 0 *tw-self-n* 0 *tw-self-at* 0)
        (when (and (/= o 0) (= (dk o) +d-impl+))
          (impl-scope o)
          (outlives-decls d (aref *df-node* o)))
        (when (and (/= o 0) (= (dk o) +d-trait+) (> (aref *df-nlt* o) 0)) (bk-fail +r-bk-bound+ node))
        (when (and (/= o 0) (= (dk o) +d-trait+) (item-lifetime-bounds (aref *df-node* o)))
          (bk-fail +r-bk-bound+ (aref *df-node* o)))
        (setf (aref *sg-self* d) *tw-self-at*)
        (lt-names node)
        (outlives-decls d node)
        (letu ((params (find-kid node +n-params+)) (ret (find-kid node +n-ret+)) (at 0)
               (selfref #xFFFFFFFF))
          (setq *tw-elide* +el-new+ *tw-one* #xFFFFFFFF *tw-many* 0)
          (setf (aref *sg-at* d)
                (with-rt
                  (do-ukids (p params)
                    (when (= *bad* 0)
                      (setq *tw-node* p)
                      (if (= (nk p) +n-self-param+)
                          (setq selfref (self-param-template p (targ sig at)))
                          (tw (last-kid p) (targ sig at)))
                      (setq at (+ at 1))))
                  (cond ((/= selfref #xFFFFFFFF) (setq *tw-elide* +el-fixed+ *tw-fixed* selfref))
                        ((and (/= *tw-one* #xFFFFFFFF) (= *tw-many* 0)) (setq *tw-elide* +el-fixed+ *tw-fixed* *tw-one*))
                        (t (setq *tw-elide* +el-none+)))
                  (when (/= ret 0) (tw (kid ret 0) (targ sig at)))))
          (setf (aref *sg-ncode* d) *tw-code*))))))
