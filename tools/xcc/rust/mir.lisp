;;;; mir.lisp - the borrow checker's flow graph: locals, places, statements, region constraints
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A body is basic blocks of statements. A statement's number is a point of the region analysis. A
;;;; place is a local and its projections, one number for each, so that places are compared by their
;;;; parents. "A outlives B" is a constraint: A's value holds B's (*CS-A*, *CS-B*).

(in-package :xcc.rust)

;;; ---- the stores ---------------------------------------------------------------------------------

(defconstant +lv-cap+ 4096)
(defconstant +pc-cap+ 4096)
(defconstant +st-cap+ 8192)
(defconstant +bb-cap+ 4096)
(defconstant +opd-cap+ 16384)
(defconstant +cs-cap+ 65536)
(defconstant +ln-cap+ 1024)
(defconstant +rg-cap+ 4096)
(defconstant +uv-cap+ 64 "universal regions")

(def-u32s +lv-cap+ *lv-ty* *lv-sp* *lv-kind* *lv-flags* *lv-pl* *lv-node*)
(def-u32s +pc-cap+ *pl-up* *pl-kind* *pl-arg* *pl-ty* *pl-sp* *pl-kid* *pl-sib*)
(def-u32s +bb-cap+ *bb-first* *bb-last* *bb-end*)
(def-u32s +st-cap+ *st-kind* *st-a* *st-b* *st-c* *st-d* *st-e* *st-node* *st-next* *st-bb*)
(def-u32s +opd-cap+ *opd-kind* *opd-val* *opd-ty*)
(def-u32s +cs-cap+ *cs-a* *cs-b*)
(def-u32s +ln-cap+ *ln-st* *ln-pl* *ln-mut* *ln-reg* *ln-act*)
(def-u32s +rg-cap+ *rg-univ*)
(def-u32s +uv-cap+ *uv-rg* *ur-lo* *ur-hi* *rho-ty* *rho-rg*)
(def-u32-vars
  (*nlv* 1 "locals; 0 is none") (*npc* 1 "places; 0 is none")
  (*nst* 1 "statements; 0 is none") (*nbb* 1 "blocks; 0 is none")
  *nopd* *ncs* (*nln* 1 "loans; 0 is none") (*nuv* 0 "universal regions")
  *nrho* *cur-bb* *under-floor*
  (*wf-mode* 0 "1: a signature's outlives hold among universal regions")
  (*here* 0 "the node being built"))

;; a local's kind and flags
(defenum lv (:start 1) return param user temp static promoted)
(defbits lf mut
  (maybe-promoted "a temporary that rustc may make 'static")
  (raw "a static mut: it is reached through a raw pointer, so its borrows are not followed"))

(defenum pj base deref field variant index)

(defenum s (:start 1)
  (assign "A: place; B: +RV-...+; C, D: operands; E: an operator, loan or variant")
  (dead "A: local")
  (read "A: place, which must be initialised")
  (goto "A: block")
  (switch "C: the operand; A: the block if it is true, E: if false")
  (call "A: place; B: the function, or 0: operand C is it; C, D: operands; E: the next block or 0")
  return unreach
  (access "A: place; B: 0 read, 1 write (a raw borrow)")
  (fake "A: a shallow loan that the statement E starts, or ends when B is 1")
  (bounds "A: the index's local; C: the array's length, D: 1 when it is a slice"))

(defenum rv (:start 1)
  use (ref "C: the place; E: the loan, or 0") bin un agg cast
  (discr "C: the place; E: the variant")
  (test "C: the place; E: the node of the literal or constant")
  (next "C: the place of the iterator")
  (raw "C: the place"))

(defenum o (const "VAL: a node, or 0") (copy "VAL: a place") (move "VAL: a place"))

(defmacro do-place-kids ((var place) &body body)
  "iterate VAR over direct child places of PLACE"
  `(letu ((,var (aref *pl-kid* ,place)))
     (loop while (/= ,var 0)
           do (progn ,@body)
              (setq ,var (aref *pl-sib* ,var)))))

(defmacro do-place-up ((var place) &body body)
  "walk VAR upward from PLACE while (aref *pl-up* VAR) /= 0"
  `(letu ((,var ,place))
     (loop while (/= (aref *pl-up* ,var) 0)
           do (progn ,@body)
              (setq ,var (aref *pl-up* ,var)))))

(defun mir-full ()
  (check-fail +r-full+ *here*))

;;; ---- statements and blocks ----------------------------------------------------------------------

(defun new-block ()
  (if (>= *nbb* +bb-cap+)
      (progn (mir-full) 1)
      (let ((b *nbb*))
        (declare (type (unsigned-byte 32) b))
        (setq *nbb* (+ b 1))
        (setf (aref *bb-first* b) 0 (aref *bb-last* b) 0 (aref *bb-end* b) 0)
        b)))

(defun switch-to (b)
  (declare (type (unsigned-byte 32) b))
  (setq *cur-bb* b))

(defun terminator-p (k)
  (declare (type (unsigned-byte 32) k))
  (in-set k +s-goto+ +s-switch+ +s-call+ +s-return+ +s-unreach+))

(defun emit (kind a b c d e)
  "a statement at the end of the current block -> its number"
  (declare (type (unsigned-byte 32) kind a b c d e))
  ;; what follows a terminator is never reached
  (when (= (aref *bb-end* *cur-bb*) 1) (switch-to (new-block)))
  (if (>= *nst* +st-cap+)
      (progn (mir-full) 0)
      (let ((s *nst*) (bb *cur-bb*))
        (declare (type (unsigned-byte 32) s bb))
        (setq *nst* (+ s 1))
        (setf (aref *st-kind* s) kind (aref *st-a* s) a (aref *st-b* s) b (aref *st-c* s) c
              (aref *st-d* s) d (aref *st-e* s) e (aref *st-node* s) *here* (aref *st-next* s) 0
              (aref *st-bb* s) bb)
        (if (= (aref *bb-first* bb) 0)
            (setf (aref *bb-first* bb) s)
            (setf (aref *st-next* (aref *bb-last* bb)) s))
        (setf (aref *bb-last* bb) s)
        (when (terminator-p kind) (setf (aref *bb-end* bb) 1))
        s)))

(defun go-to (b)
  (declare (type (unsigned-byte 32) b))
  (emit +s-goto+ b 0 0 0 0))

(defun new-operand (kind val ty)
  (declare (type (unsigned-byte 32) kind val ty))
  (if (>= *nopd* +opd-cap+)
      (progn (mir-full) 0)
      (let ((o *nopd*))
        (declare (type (unsigned-byte 32) o))
        (setq *nopd* (+ o 1))
        (setf (aref *opd-kind* o) kind (aref *opd-val* o) val (aref *opd-ty* o) ty)
        o)))

;;; ---- regions ------------------------------------------------------------------------------------

(defun outlives (a b)
  "the region A outlives the region B: A's value holds B's"
  (declare (type (unsigned-byte 32) a b))
  (unless (= a b)
    (push-to *ncs* +cs-cap+ (mir-full) *cs-a* a *cs-b* b)))

(defun new-universal ()
  (if (>= *nuv* +uv-cap+)
      (progn (bk-fail +r-bk-full+ *here*) 0)
      (let ((r (new-region)) (u *nuv*))
        (declare (type (unsigned-byte 32) r u))
        (if (>= r +rg-cap+)
            (progn (bk-fail +r-bk-full+ *here*) 0)
            (progn (setq *nuv* (+ u 1))
                   (setf (aref *rg-univ* r) (+ u 1) (aref *uv-rg* u) r)
                   r)))))

(defun declare-outlives (a b)
  "the universal region A outlives the universal region B, as the signature says"
  (declare (type (unsigned-byte 32) a b))
  (let ((u (aref *rg-univ* a)) (v (aref *rg-univ* b)))
    (declare (type (unsigned-byte 32) u v))
    (cond ((or (= u 0) (= v 0)) (bk-fail +r-bk-lifetime+ *here*))
          ((< (- v 1) 32)
           (setf (aref *ur-lo* (- u 1)) (logior (aref *ur-lo* (- u 1)) (ash 1 (- v 1)))))
          (t (setf (aref *ur-hi* (- u 1)) (logior (aref *ur-hi* (- u 1)) (ash 1 (- v 33))))))))

(defun rho-of (ty)
  "the region that the opaque type TY outlives"
  (declare (type (unsigned-byte 32) ty))
  (dotimes (i *nrho*)
    (when (= (aref *rho-ty* i) ty) (return-from rho-of (aref *rho-rg* i))))
  (if (>= *nrho* +uv-cap+)
      (progn (bk-fail +r-bk-full+ *here*) 0)
      (let ((r (new-universal)))
        (declare (type (unsigned-byte 32) r))
        (setf (aref *rho-ty* *nrho*) ty (aref *rho-rg* *nrho*) r)
        (setq *nrho* (+ *nrho* 1))
        r)))

(defun wf-rel (a b)
  (declare (type (unsigned-byte 32) a b))
  (cond ((= a b) nil)
        ((= *wf-mode* 0) (outlives a b))
        ((= b 0) (when (/= a 0) (declare-outlives a b)))
        (t (declare-outlives a b))))

(defun wf-under (r)
  "R outlives each region that the walk is under"
  (declare (type (unsigned-byte 32) r))
  (loop for i from *under-floor* below *nunder-r*
        do (wf-rel r (aref *under* i))))

(defun wf (ty sp)
  "the outlives that make a value of TY with the regions at SP well formed [RUSTREF type outlives]"
  (declare (type (unsigned-byte 32) ty sp))
  (letu ((q sp))
    (kcase (tk ty)
      ((+ty-param+ +ty-proj+)
       (when (> *nunder-r* *under-floor*) (wf-under (rho-of ty))))
      (+ty-ref+
       (letu ((r (aref *rp* sp)))
         (wf-under r)
         (with-saved (*nunder-r*)
           (under-push r)
           (wf (elem ty) (+ sp 1)))))
      (+ty-adt+
       (letu ((d (ta ty)))
         (dotimes (i (aref *df-nlt* d))
           (wf-under (aref *rp* (+ sp i))))
         (dotimes (i (tn ty))
           (wf (targ ty i) (+ sp (targ-offset ty i))))
         (dotimes (i (aref *io-n* d))
           (letu ((src (aref *io-src* (+ (aref *io-at* d) i)))
                  (tgt (aref *io-tgt* (+ (aref *io-at* d) i)))
                  (r (if (= tgt 0) 0 (aref *rp* (+ sp (- tgt 1))))))
             (with-saved ((*under-floor* *nunder-r*) *nunder-r*)
               (under-push r)
               (if (< src +src-param+)
                   (wf-under (if (= src 0) 0 (aref *rp* (+ sp (- src 1)))))
                   (letu ((j (- src +src-param+)))
                     (wf (targ ty j) (+ sp (targ-offset ty j))))))))))
      (+ty-fnptr+ (when (> (nslots ty) 0) (bk-fail +r-bk-lifetime+ *here*)))
      (+ty-fnitem+ nil)
      (t (dotimes (i (tn ty))
           (wf (targ ty i) q)
           (setq q (+ q (nslots (targ ty i)))))))))

(defun wf-type (ty sp)
  (declare (type (unsigned-byte 32) ty sp))
  (setq *nunder-r* 0 *under-floor* 0)
  (wf ty sp))

(defun relate-regions (a b v)
  "a value's region A goes where the region B is, under the variance V"
  (declare (type (unsigned-byte 32) a b v))
  (when (in-set v +var-co+ +var-inv+) (outlives a b))
  (when (in-set v +var-contra+ +var-inv+) (outlives b a)))

(defun relate (ty a b v)
  "a value of TY with the regions at A goes where one with the regions at B is (a subtype of it under V)
[RUSTREF subtyping and variance]"
  (declare (type (unsigned-byte 32) ty a b v))
  (when (and (/= v +var-bi+) (= *bad* 0))
    (kcase (tk ty)
      (+ty-ref+
       (relate-regions (aref *rp* a) (aref *rp* b) v)
       (relate (elem ty) (+ a 1) (+ b 1) (compose v (if (= (ta ty) 1) +var-inv+ +var-co+))))
      (+ty-ptr+ (relate (elem ty) a b (compose v (if (= (ta ty) 1) +var-inv+ +var-co+))))
      (+ty-adt+
       (letu ((d (ta ty)) (nlt (aref *df-nlt* d)))
         (dotimes (i nlt)
           (relate-regions (aref *rp* (+ a i)) (aref *rp* (+ b i)) (compose v (var-of d i))))
         (dotimes (i (tn ty))
           (letu ((off (targ-offset ty i)))
             (relate (targ ty i) (+ a off) (+ b off) (compose v (var-of d (+ nlt i))))))))
      (+ty-fnitem+
       (loop for i from 1 below (tn ty)
             do (relate (targ ty i) a b +var-inv+)
                (setq a (+ a (nslots (targ ty i))) b (+ b (nslots (targ ty i))))))
      (t (dotimes (i (tn ty))
           (relate (targ ty i) a b v)
           (setq a (+ a (nslots (targ ty i))) b (+ b (nslots (targ ty i)))))))))

(defun check-fnptrs (ty)
  "a function pointer that borrows is higher-ranked: it is not followed"
  (declare (type (unsigned-byte 32) ty))
  (if (= (tk ty) +ty-fnptr+)
      (when (> (nslots ty) 0) (bk-fail +r-bk-lifetime+ *here*))
      (unless (= (tk ty) +ty-fnitem+)
        (dotimes (i (tn ty)) (check-fnptrs (targ ty i))))))

(defun fresh-span (ty)
  "new regions for a value of TY"
  (declare (type (unsigned-byte 32) ty))
  (check-fnptrs ty)
  (letu ((n (nslots ty)))
    (if (>= (+ *nrg* n) +rg-cap+)
        (progn (bk-fail +r-bk-full+ *here*) 0)
        (with-rp (dotimes (i n) (rs-push (new-region)))))))

(defun static-span (ty)
  (declare (type (unsigned-byte 32) ty))
  (with-rp (dotimes (i (nslots ty)) (rs-push 0))))

;;; ---- which types are Copy -----------------------------------------------------------------------

(defun copy-ty (ty depth)
  "is TY Copy [RUSTREF special types and traits, Copy]"
  (declare (type (unsigned-byte 32) ty depth))
  (kcase (tk ty)
    ((+ty-bool+ +ty-char+ +ty-never+ +ty-int+ +ty-float+ +ty-ptr+ +ty-fnptr+ +ty-fnitem+) t)
    (+ty-ref+ (= (ta ty) 0))
    (+ty-array+ (copy-ty (elem ty) depth))
    (+ty-tuple+
     (dotimes (i (tn ty)) (unless (copy-ty (targ ty i) depth) (return-from copy-ty nil)))
     t)
    ((+ty-param+ +ty-proj+) (env-has ty *l-copy* 0))
    (+ty-adt+
     (when (> depth 8) (bk-fail +r-deep+ *here*) (return-from copy-ty nil))
     (dotimes (j *nimpls*)
       (letu ((im (aref *impls* j)))
         (when (= (aref *df-trait* im) *l-copy*)
           (letu ((ok 0))
             (with-trial
               (letu ((list (fresh-list im (aref *df-node* im)))
                      (s (instance-type im list (aref *df-type* im))))
                 (when (unify s ty)
                   (setq ok 1)
                   (do-bounds (b im)
                     (letu ((tr (aref *bn-trait* b))
                            (bs (zonk (instance-type im list (aref *bn-self* b)))))
                       (cond ((or (= tr *l-copy*) (= tr *l-clone*))
                              (unless (copy-ty bs (+ depth 1)) (setq ok 0)))
                             ((= (dk tr) +d-trait+)
                              (unless (may-impl bs tr 0) (setq ok 0)))
                             (t (bk-fail +r-bk-assoc+ *here*))))))))
             (when (= ok 1) (return-from copy-ty t))))))
     nil)
    (t nil)))

;;; ---- places -------------------------------------------------------------------------------------

(defun place-new (up kind arg ty sp)
  (declare (type (unsigned-byte 32) up kind arg ty sp))
  (if (>= *npc* +pc-cap+)
      (progn (mir-full) 1)
      (letu ((p *npc*))
        (setq *npc* (+ p 1))
        (setf (aref *pl-up* p) up (aref *pl-kind* p) kind (aref *pl-arg* p) arg (aref *pl-ty* p) ty
              (aref *pl-sp* p) sp (aref *pl-kid* p) 0 (aref *pl-sib* p) 0)
        (when (/= up 0)
          (setf (aref *pl-sib* p) (aref *pl-kid* up) (aref *pl-kid* up) p))
        p)))

(defun place-find (up kind arg)
  (declare (type (unsigned-byte 32) up kind arg))
  (do-place-kids (c up)
    (when (and (= (aref *pl-kind* c) kind) (= (aref *pl-arg* c) arg)) (return-from place-find c)))
  0)

(defun place-local (p)
  "the local of the place P"
  (declare (type (unsigned-byte 32) p))
  (letu ((q p))
    (loop while (/= (aref *pl-up* q) 0) do (setq q (aref *pl-up* q)))
    (aref *pl-arg* q)))

(defun place-deref (p)
  (declare (type (unsigned-byte 32) p))
  (letu ((c (place-find p +pj-deref+ 0)) (ty (aref *pl-ty* p)))
    (cond ((/= c 0) c)
          ((= (tk ty) +ty-ref+) (place-new p +pj-deref+ 0 (elem ty) (+ (aref *pl-sp* p) 1)))
          ((= (tk ty) +ty-ptr+) (place-new p +pj-deref+ 0 (elem ty) (aref *pl-sp* p)))
          (t (bk-fail +r-bk-lifetime+ *here*) p))))

(defun field-span (adt sp f)
  "the regions of the field F of a value of the struct or enum type ADT, whose regions are at SP"
  (declare (type (unsigned-byte 32) adt sp f))
  (letu ((d (ta adt)) (cty (field-type f adt)))
    (with-rp
      (setq *npmap* 0)
      (dotimes (i (tn adt))
        (pm-add (pl (aref *df-gens* d) i) (+ sp (targ-offset adt i))))
      (setf (aref *cm-val* 0) 0)
      (dotimes (i (aref *df-nlt* d))
        (if (< (+ i 1) +pm-cap+)
            (setf (aref *cm-val* (+ i 1)) (aref *rp* (+ sp i)))
            (bk-fail +r-bk-full+ *here*)))
      (inst (aref *df-type* f) cty (aref *sg-at* f)))))

(defun place-field (p i)
  "the field I of P, a tuple, a struct or a variant"
  (declare (type (unsigned-byte 32) p i))
  (letu ((c (place-find p +pj-field+ i)) (ty (aref *pl-ty* p)) (sp (aref *pl-sp* p)))
    (cond ((/= c 0) c)
          ((= (tk ty) +ty-tuple+) (place-new p +pj-field+ i (targ ty i) (+ sp (targ-offset ty i))))
          ((= (tk ty) +ty-adt+)
           (letu ((d (if (= (aref *pl-kind* p) +pj-variant+)
                         (df-kid (ta ty) (aref *pl-arg* p))
                         (ta ty)))
                  (f (df-kid d i))
                  (span (field-span ty sp f)))
             (place-new p +pj-field+ i (field-type f ty) span)))
          (t (bk-fail +r-bk-lifetime+ *here*) p))))

(defun place-variant (p v)
  "P as the variant number V of its enum"
  (declare (type (unsigned-byte 32) p v))
  (let ((c (place-find p +pj-variant+ v)))
    (declare (type (unsigned-byte 32) c))
    (if (/= c 0) c (place-new p +pj-variant+ v (aref *pl-ty* p) (aref *pl-sp* p)))))

(defun place-index (p idx)
  "an element of the array or slice P; IDX: the local of the index, or 0"
  (declare (type (unsigned-byte 32) p idx))
  (let ((c (place-find p +pj-index+ idx)) (ty (aref *pl-ty* p)))
    (declare (type (unsigned-byte 32) c ty))
    (cond ((/= c 0) c)
          ((or (= (tk ty) +ty-array+) (= (tk ty) +ty-slice+))
           (place-new p +pj-index+ idx (elem ty) (aref *pl-sp* p)))
          (t (bk-fail +r-bk-lifetime+ *here*) p))))

;;; ---- locals -------------------------------------------------------------------------------------

(defun new-local-at (kind ty sp node flags)
  "a local of TY with the regions at SP -> its number"
  (declare (type (unsigned-byte 32) kind ty sp node flags))
  (if (>= *nlv* +lv-cap+)
      (progn (mir-full) 1)
      (let ((v *nlv*))
        (declare (type (unsigned-byte 32) v))
        (setq *nlv* (+ v 1))
        (setf (aref *lv-ty* v) ty (aref *lv-sp* v) sp (aref *lv-kind* v) kind (aref *lv-node* v) node
              (aref *lv-flags* v) flags)
        (setf (aref *lv-pl* v) (place-new 0 +pj-base+ v ty sp))
        v)))

(defun new-mir-local (kind ty node flags)
  "a local of the body, its regions new and well formed"
  (declare (type (unsigned-byte 32) kind ty node flags))
  (let ((sp (fresh-span ty)))
    (declare (type (unsigned-byte 32) sp))
    (setq *wf-mode* 0)
    (wf-type ty sp)
    (new-local-at kind ty sp node flags)))

(defun lv-place (v)
  (declare (type (unsigned-byte 32) v))
  (aref *lv-pl* v))
