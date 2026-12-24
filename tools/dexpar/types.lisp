;;;; types.lisp - the symbols and types of a Java program: descriptors, erasure, subtyping, boxing
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A type is a keyword (a primitive [JLS21] 4.2, :void, or :null), a CT (a class with its type arguments, 4.5), an AT
;;;; (an array, chapter 10), a TV (a type variable, 4.4) or a WILD (a wildcard, 4.5.1).

(in-package :dexpar)

(defstruct cls
  name bin kind mods tparams super ifaces fields methods classes encl nest source file ast pkg env
  (state 0) outer captures (lambdas 0) extra line (bridges :none))
(defstruct mth name cls mods tparams params ret varargs ast line)
(defstruct fld name cls mods type (const :none) ast enumc env)
(defstruct lv name type ast cls init env) ; cls: the class whose body it is in; init, env: a final one's value
(defstruct ct cls args outer)
(defstruct at elem)
(defstruct tv name bounds)
(defstruct wild kind bound)

(defvar *line* 0 "the line being read, for a refusal")

(defun cannot (fmt &rest args)
  "stop the run: the generator does not say what it cannot attribute"
  (when *keep*
    (incf *keep*)
    (format t "dexpar: ~A:~D: ~?~%" *file* *line* fmt args)
    (throw 'class nil))
  (error "dexpar: ~A:~D: ~?" *file* *line* fmt args))

(defun mod-p (m mods) (member m mods))

(defun primitive-p (ty) (member ty '(:boolean :byte :char :short :int :long :float :double)))
(defun numeric-p (ty) (member ty '(:byte :char :short :int :long :float :double)))

;;; ---- well-known classes ---------------------------------------------------------------------

(defvar *classes* (make-hash-table :test 'equal) "dotted canonical name -> cls, the sources' and the JDK's")

;; the loader of a class by its dotted name (enter.lisp)
(defvar *lookup* nil)

(defun find-class-named (dotted)
  (or (gethash dotted *classes*)
      (and *lookup* (funcall *lookup* dotted))))

(defun need-class (dotted)
  (or (find-class-named dotted) (cannot "the class ~A is not declared (tools/dexpar/jdk.lisp)" dotted)))

(defun class-type (c &optional args) (make-ct :cls c :args args))
(defun named-type (dotted &optional args) (class-type (need-class dotted) args))
(defun object-type () (named-type "java.lang.Object"))
(defun string-type () (named-type "java.lang.String"))

;;; ---- erasure and descriptors [JLS21] 4.6, [DEXFMT] ------------------------------------------

(defun erase (ty)
  (cond ((keywordp ty) ty)
        ((ct-p ty) (if (ct-args ty) (make-ct :cls (ct-cls ty)) ty))
        ((at-p ty) (make-at :elem (erase (at-elem ty))))
        ((tv-p ty) (if (tv-bounds ty) (erase (car (tv-bounds ty))) (object-type)))
        ((wild-p ty) (if (eq (wild-kind ty) :extends) (erase (wild-bound ty)) (object-type)))
        (t (cannot "a type that is not known"))))

(defun desc (ty)
  (case ty
    (:boolean "Z") (:byte "B") (:char "C") (:short "S") (:int "I") (:long "J") (:float "F") (:double "D") (:void "V")
    (:null "Ljava/lang/Object;")
    (t (cond ((ct-p ty) (cls-desc (ct-cls ty)))
             ((at-p ty) (concatenate 'string "[" (desc (at-elem ty))))
             ((or (tv-p ty) (wild-p ty)) (desc (erase ty)))
             (t (cannot "a type that is not known"))))))

(defun cls-desc (c) (concatenate 'string "L" (cls-bin c) ";"))

(defun cls-package (c) (subseq (cls-bin c) 0 (or (position #\/ (cls-bin c) :from-end t) 0)))

(defun interface-p (c) (member (cls-kind c) '(:interface :annotation)))
(defun enum-p (c) (eq (cls-kind c) :enum))

;;; ---- boxing [JLS21] 5.1.7, 5.1.8 ------------------------------------------------------------

(defparameter *boxes*
  '((:boolean . "java.lang.Boolean") (:byte . "java.lang.Byte") (:char . "java.lang.Character")
    (:short . "java.lang.Short") (:int . "java.lang.Integer") (:long . "java.lang.Long")
    (:float . "java.lang.Float") (:double . "java.lang.Double")))

(defun box-type (p) (named-type (cdr (assoc p *boxes*))))

(defun unboxed (ty)
  "the primitive TY unboxes to, or NIL"
  (cond ((ct-p ty)
         (let ((bin (cls-bin (ct-cls ty))))
           (dolist (b *boxes* nil)
             (when (string= bin (substitute #\/ #\. (cdr b))) (return (car b))))))
        ((tv-p ty) (and (tv-bounds ty) (unboxed (car (tv-bounds ty)))))
        ((wild-p ty) (and (eq (wild-kind ty) :extends) (unboxed (wild-bound ty))))
        (t nil)))

(defun prim-of (ty)
  "TY as a primitive: itself, or what it unboxes to"
  (if (primitive-p ty) ty (unboxed ty)))

;; widening primitive conversions [JLS21] 5.1.2
(defun widens-p (a b)
  (or (eq a b)
      (member b (case a
                  (:byte '(:short :int :long :float :double))
                  (:short '(:int :long :float :double))
                  (:char '(:int :long :float :double))
                  (:int '(:long :float :double))
                  (:long '(:float :double))
                  (:float '(:double))
                  (t nil)))))

(defun promote-prims (a b)
  "binary numeric promotion [JLS21] 5.6"
  (cond ((or (eq a :double) (eq b :double)) :double)
        ((or (eq a :float) (eq b :float)) :float)
        ((or (eq a :long) (eq b :long)) :long)
        (t :int)))

;;; ---- type variables ------------------------------------------------------------------------

(defun subst-type (ty env)
  "TY with the type variables of ENV (an alist tv -> type) put in"
  (cond ((null env) ty)
        ((keywordp ty) ty)
        ((tv-p ty) (let ((e (assoc ty env))) (if e (cdr e) ty)))
        ((ct-p ty) (if (ct-args ty)
                       (make-ct :cls (ct-cls ty) :args (mapcar (lambda (a) (subst-type a env)) (ct-args ty)))
                       ty))
        ((at-p ty) (make-at :elem (subst-type (at-elem ty) env)))
        ((wild-p ty) (if (wild-bound ty)
                         (make-wild :kind (wild-kind ty) :bound (subst-type (wild-bound ty) env))
                         ty))
        (t ty)))

(defun upper (ty)
  "the type a value of the type argument TY has"
  (cond ((wild-p ty) (if (eq (wild-kind ty) :extends) (wild-bound ty) (object-type)))
        (t ty)))

(defun args-env (vars args)
  "the alist that puts the type arguments ARGS in for VARS, a class's; for a wildcard the type its values have, by its
own bound and the variable's [JLS21] 5.1.10"
  (let ((env (mapcar #'cons vars args)))
    (mapcar (lambda (v a) (cons v (if (wild-p a) (captured v a env) a))) vars args)))

(defun captured (v a env)
  "the type of a value of the variable V, for which ENV has the wildcard A: one of its bounds that is all the others too,
or else a new variable with them all"
  (let* ((own (mapcar (lambda (b) (upper (subst-type b env))) (tv-bounds v)))
         (all (if (and (eq (wild-kind a) :extends) (not (some (lambda (b) (subtype-p (erase b) (erase (wild-bound a)))) own)))
                  (append own (list (wild-bound a)))
                  own))
         (least (find-if (lambda (x) (every (lambda (y) (subtype-p (erase x) (erase y))) all)) all)))
    (cond ((null all) (object-type))
          (least least)
          (t (make-tv :name (tv-name v)
                      :bounds (append (remove-if #'interface-type-p all) (remove-if-not #'interface-type-p all)))))))

(defun interface-type-p (ty) (and (ct-p ty) (interface-p (ct-cls ty))))

;;; ---- supertypes [JLS21] 4.10 ---------------------------------------------------------------

(defvar *complete* nil "gives a class its supertypes and members (enter.lisp)")

(defun complete (c)
  (when (and *complete* (< (cls-state c) 3)) (funcall *complete* c))
  c)

(defun direct-supers (ty)
  "the direct supertypes of the class type TY, with its type arguments put in"
  (let* ((c (complete (ct-cls ty)))
         (raw (and (cls-tparams c) (null (ct-args ty))))
         (env (and (not raw) (args-env (cls-tparams c) (ct-args ty))))
         (supers (if (cls-super c) (cons (cls-super c) (cls-ifaces c)) (cls-ifaces c))))
    (when (and (null supers) (interface-p c)) (setq supers (list (object-type))))
    (mapcar (lambda (s) (if raw (erase s) (subst-type s env))) supers)))

(defun inherited-p (mods owner c)
  "whether the class C inherits the member with MODS of the class OWNER, when its direct supertype has it [JLS21] 8.2:
one of package access only in its package. What is not from the sources is: jdk.lisp has no other members."
  (and (not (mod-p :private mods))
       (or (mod-p :public mods) (mod-p :protected mods) (interface-p owner) (not (cls-source owner))
           (string= (cls-package owner) (cls-package c)))))

(defun super-of (ty c)
  "the supertype of TY whose class is C, or NIL"
  (cond ((ct-p ty)
         (if (eq (ct-cls ty) c)
             ty
             (dolist (s (direct-supers ty) nil)
               (let ((r (super-of s c))) (when r (return r))))))
        ((tv-p ty)
         (dolist (b (or (tv-bounds ty) (list (object-type))) nil)
           (let ((r (super-of b c))) (when r (return r)))))
        ((wild-p ty) (super-of (upper ty) c))
        ((at-p ty)
         (let ((bin (cls-bin c)))
           (cond ((string= bin "java/lang/Object") (object-type))
                 ((string= bin "java/lang/Cloneable") (named-type "java.lang.Cloneable"))
                 ((string= bin "java/io/Serializable") (named-type "java.io.Serializable"))
                 (t nil))))
        (t nil)))

(defun subclass-p (a c)
  "true when the class A is C or a subclass of it"
  (and (super-of (class-type a) c) t))

(defun subtype-p (a b)
  "true when the reference type A is a subtype of B, both erased"
  (cond ((eq a :null) (not (primitive-p b)))
        ((or (keywordp a) (keywordp b)) (eq a b))
        ((at-p b) (and (at-p a)
                       (let ((x (at-elem a)) (y (at-elem b)))
                         (if (or (keywordp x) (keywordp y)) (eq x y) (subtype-p x y)))))
        ((ct-p b) (and (super-of a (ct-cls b)) t))
        ((tv-p b) (eq a b))
        ((wild-p b) (subtype-p a (upper b)))
        (t nil)))

(defun assignable-p (a b)
  "assignability of the erased types A to B [JLS21] 5.2"
  (let ((a (erase a)) (b (erase b)))
    (cond ((keywordp a)
           (cond ((eq a :null) (not (primitive-p b)))
                 ((keywordp b) (widens-p a b))
                 ((primitive-p a) (subtype-p (box-type a) b))
                 (t nil)))
          ((keywordp b) (let ((p (unboxed a))) (and p (widens-p p b))))
          (t (subtype-p a b)))))

(defun same-type-p (a b)
  (cond ((or (keywordp a) (keywordp b)) (eq a b))
        ((and (ct-p a) (ct-p b)) (eq (ct-cls a) (ct-cls b)))
        ((and (at-p a) (at-p b)) (same-type-p (at-elem a) (at-elem b)))
        (t (eq a b))))

(defun equal-type-p (a b)
  "whether A and B are one type, their type arguments too"
  (cond ((and (ct-p a) (ct-p b)) (and (eq (ct-cls a) (ct-cls b)) (= (length (ct-args a)) (length (ct-args b)))
                                      (every #'equal-type-p (ct-args a) (ct-args b))))
        ((and (at-p a) (at-p b)) (equal-type-p (at-elem a) (at-elem b)))
        ((and (wild-p a) (wild-p b)) (and (eq (wild-kind a) (wild-kind b)) (equal-type-p (wild-bound a) (wild-bound b))))
        (t (eq a b))))

(defun fld-init (f)
  "the initializer written with the field F, or NIL"
  (let ((d (fld-ast f)))
    (and (consp d) (stringp (car d)) (third d))))
