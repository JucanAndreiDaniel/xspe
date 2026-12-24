;;;; enter.lisp - the classes of a program entered: their names, headers and members, and type names resolved
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The scopes are [JLS21] 6.3, the shadowing 6.4, the meaning of a name 6.5, the binary names 13.1, and the
;;;; modifiers a declaration has without writing them 8.1.1, 8.3.1, 8.9, 9.3 and 9.4.

(in-package :dexpar)

(defstruct unit pkg imports demand file)
(defstruct env unit cls tvars locals vars static method
  yields)                               ; the type that the switch expression around has its values made

(defvar *decl* (make-hash-table :test 'eq) "a declaration's node -> its cls, fld, mth or var")
(defvar *anon* (make-hash-table :test 'eq) "the node of an anonymous class body -> its cls")

(defun join (segments &optional (sep "."))
  (with-output-to-string (o)
    (do ((s segments (cdr s))) ((null s))
      (write-string (car s) o)
      (when (cdr s) (write-string sep o)))))

(defun make-unit-of (pkg imports file)
  (let ((single (make-hash-table :test 'equal)) (demand nil))
    (dolist (i imports)
      (destructuring-bind (segments static-p star-p) i
        (cond (static-p)          ; a static import: MEMBER-IMPORT finds it through IMPORTS
              (star-p (push (join segments) demand))
              (t (setf (gethash (car (last segments)) single) (join segments))))))
    (make-unit :pkg (if pkg (join pkg) "") :imports (cons single (remove-if-not #'cadr imports))
               :demand (append (nreverse demand) (list "java.lang")) :file file)))

(defun qualify (pkg name) (if (string= pkg "") name (concatenate 'string pkg "." name)))

(defun dotted-name (c)
  (if (cls-encl c)
      (concatenate 'string (dotted-name (cls-encl c)) "." (cls-name c))
      (qualify (unit-pkg (env-unit (cls-env c))) (cls-name c))))

;;; ---- entering -------------------------------------------------------------------------------

(defun class-mods (kind mods outer-kind nest form)
  (let ((m (copy-list mods)))
    (when (eq nest :member)
      (when (member kind '(:interface :enum :annotation :record)) (pushnew :static m))
      (when (member outer-kind '(:interface :annotation)) (pushnew :static m) (pushnew :public m)))
    (when (eq kind :record) (pushnew :final m))
    (when (eq kind :enum)
      ;; final, unless a constant has a body [JLS21] 8.9
      (unless (some (lambda (x) (and (eq (car x) :econst) (cadddr x))) (nth 7 form)) (pushnew :final m)))
    m))

(defun enter-class (form env nest encl bin)
  "the cls of the declaration FORM, with its member classes"
  (destructuring-bind (tag kind name mods tparams extends implements members line) form
    (declare (ignore tag tparams extends implements))
    (let ((c (make-cls :name name :bin bin :kind kind :nest nest :encl encl :ast form :line line
                       :mods (class-mods kind mods (and encl (cls-kind encl)) nest form))))
      (setf (cls-env c) (let ((e (copy-env env))) (setf (env-cls e) c) e))
      (setf (gethash form *decl*) c)
      (dolist (m members)
        (when (eq (car m) :class)
          (push (enter-class m (cls-env c) :member c (concatenate 'string bin "$" (nth 2 m))) (cls-classes c))))
      (setf (cls-classes c) (nreverse (cls-classes c)))
      c)))

(defun register (c)
  (setf (gethash (dotted-name c) *classes*) c)
  (mapc #'register (cls-classes c)))

(defun mark-source (c file)
  (setf (cls-source c) t (cls-file c) file)
  (dolist (m (cls-classes c)) (mark-source m file)))

(defun enter-unit (tree file sourcep)
  "the top classes of the compilation unit TREE, entered and registered"
  (destructuring-bind (tag pkg imports types) tree
    (declare (ignore tag))
    (let* ((u (make-unit-of pkg imports file))
           (env (make-env :unit u)))
      (mapcar (lambda (form)
                (let* ((name (nth 2 form))
                       (bin (if pkg (concatenate 'string (join pkg "/") "/" name) name))
                       (c (enter-class form env :top nil bin)))
                  (register c)
                  (when sourcep (mark-source c file))
                  c))
              types))))

;;; ---- local and anonymous classes, named in the order of the text [JLS21] 13.1 ---------------

(defvar *anon-count* (make-hash-table :test 'equal))

(defun next-local-name (encl name)
  (let ((key (concatenate 'string (cls-bin encl) "$" name)))
    (format nil "~A$~D~A" (cls-bin encl) (incf (gethash key *anon-count* 0)) name)))

(defun anonymous (node members encl line)
  "the cls of an anonymous class body of NODE in the class ENCL; its supertypes are set when it is attributed"
  (let ((c (make-cls :name "" :bin (next-local-name encl "") :kind :class :nest :anon :encl encl :line line
                     :ast (list :class :class "" nil nil nil nil members line) :state 0)))
    (setf (gethash node *anon*) c)
    c))

(defun name-inner (x encl)
  "name the local and anonymous classes written in X, a part of the class ENCL"
  (when (consp x)
    (case (car x)
      (:class (name-inner (nth 7 x) (or (gethash x *decl*)
                                        (let ((*line* (nth 8 x)))
                                          (cannot "~A, a member class of a local or anonymous class" (nth 2 x))))))
      (:new (destructuring-bind (type args body outer line) (cdr x)
              (name-inner type encl)
              (name-inner outer encl)
              (name-inner args encl)
              (when body
                (name-inner (cdr body) (anonymous x (cdr body) encl line)))))
      (:econst (destructuring-bind (name args body line) (cdr x)
                 (declare (ignore name))
                 (name-inner args encl)
                 (when body
                   (name-inner (if (eq (car body) :body) (cdr body) body)
                               (anonymous x (if (eq (car body) :body) (cdr body) body) encl line)))))
      (:localclass (let* ((form (cadr x))
                          (bin (next-local-name encl (nth 2 form)))
                          (c (make-cls :name (nth 2 form) :bin bin :kind (nth 1 form) :nest :local :encl encl
                                       :ast form :line (nth 8 form)
                                       ;; an enum, record or interface is static here as in a class
                                       :mods (class-mods (nth 1 form) (nth 3 form) nil
                                                         (if (eq (nth 1 form) :class) :local :member) form))))
                     (setf (gethash x *decl*) c)
                     (name-inner (nth 7 form) c)))
      (t (do ((r x (cdr r))) ((not (consp r))) (name-inner (car r) encl))))))

;;; ---- type names [JLS21] 6.5.5 ---------------------------------------------------------------

(defun member-class (c name &optional seen)
  "the member type NAME of the class C, declared or inherited"
  (or (find name (cls-classes c) :key #'cls-name :test #'string=)
      (and (not (member c seen))
           (progn (complete-header c) t)
           (dolist (s (if (cls-super c) (cons (cls-super c) (cls-ifaces c)) (cls-ifaces c)) nil)
             (let ((r (member-class (ct-cls s) name (cons c seen))))
               (when (and r (inherited-p (cls-mods r) (cls-encl r) c)) (return r)))))))

(defun local-class (name c env)
  "the local class NAME that a method of the class C declares, or NIL"
  (cdr (find-if (lambda (l) (and (eq (cls-encl (cdr l)) c) (string= (car l) name))) (env-locals env))))

(defun simple-type (name env)
  "the class or type variable NAME means in ENV, or NIL; a class's own members hide the local classes of the method
around it [JLS21] 6.4.1"
  (or (local-class name (env-cls env) env)
      (let ((v (assoc name (env-tvars env) :test #'string=))) (and v (cdr v)))
      (do ((c (env-cls env) (cls-encl c))) ((null c) nil)
        (let ((l (local-class name c env))) (when l (return l)))
        (when (and (string= (cls-name c) name)) (return c))
        (let ((tv (find name (cls-tparams c) :key #'tv-name :test #'string=)))
          (when tv (return tv)))
        ;; a class being completed looks no further into its own supertypes
        (let ((m (if (= (cls-state c) 1)
                     (find name (cls-classes c) :key #'cls-name :test #'string=)
                     (member-class c name))))
          (when m (return m))))
      (let* ((u (env-unit env))
             (single (gethash name (car (unit-imports u)))))
        (or (and single (find-class-named single))
            (find-class-named (qualify (unit-pkg u) name))
            (dolist (d (unit-demand u) nil)
              (let ((c (find-class-named (qualify d name))))
                (when c (return c))))))))

(defun resolve-class (segments env)
  "the class (or type variable) the qualified name SEGMENTS names"
  (let ((c (simple-type (car segments) env))
        (rest (cdr segments))
        (prefix (car segments)))
    (loop while (and (null c) rest)
          do (setq prefix (concatenate 'string prefix "." (car rest))
                   rest (cdr rest)
                   c (find-class-named prefix)))
    (unless c (cannot "the type ~A is not known" (join segments)))
    (dolist (s rest c)
      (setq c (or (member-class c s) (cannot "~A has no member type ~A" (cls-name c) s))))))

(defun resolve-type (node env)
  "the type the type node NODE says"
  (case (car node)
    (:prim (wrap-dims (intern (string-upcase (cadr node)) :keyword) (caddr node)))
    (:type (let* ((segments (cadr node))
                  (c (resolve-class (mapcar #'car segments) env)))
             (if (tv-p c)
                 (wrap-dims c (caddr node))
                 (let ((args (cdr (car (last segments)))))
                   (wrap-dims (make-ct :cls c :args (and args (not (equal args '(:diamond)))
                                                         (mapcar (lambda (a) (resolve-arg a env)) args)))
                              (caddr node))))))
    (:wild (resolve-arg node env))
    (t (cannot "a type ~A" (car node)))))

(defun resolve-arg (node env)
  (if (eq (car node) :wild)
      (if (cadr node)
          (make-wild :kind (cadr node) :bound (resolve-type (caddr node) env))
          (make-wild))
      (resolve-type node env)))

(defun wrap-dims (ty dims)
  (dotimes (i dims ty) (setq ty (make-at :elem ty))))

(defun declare-tvars (params env)
  "(values the type variables of PARAMS, ENV with them)"
  (let* ((tvs (mapcar (lambda (p) (make-tv :name (car p))) params))
         (e (copy-env env)))
    (setf (env-tvars e) (append (mapcar (lambda (v) (cons (tv-name v) v)) tvs) (env-tvars env)))
    (mapc (lambda (p v) (setf (tv-bounds v) (mapcar (lambda (b) (resolve-type b e)) (cdr p)))) params tvs)
    (values tvs e)))

;;; ---- headers and members --------------------------------------------------------------------

(defun complete-header (c)
  (when (eql (cls-state c) 0)
    (setf (cls-state c) 1)
    (destructuring-bind (tag kind name mods tparams extends implements members line) (cls-ast c)
      (declare (ignore tag name mods members))
      (let ((*line* line)               ; of C's text, which is not the reader's
            (env (copy-env (cls-env c))))
        ;; the header sees the enclosing classes and its own type variables, not its own members
        (multiple-value-bind (tvs e) (declare-tvars tparams env)
          (setf (cls-tparams c) tvs env e))
        (setf (env-cls env) (or (cls-encl c) c))
        (unless (eq (cls-nest c) :anon)
          (setf (cls-super c) (cond ((string= (cls-bin c) "java/lang/Object") nil)
                                    (extends (resolve-type extends env))
                                    ((eq kind :enum) (named-type "java.lang.Enum" (list (class-type c))))
                                    ((eq kind :record) (named-type "java.lang.Record"))
                                    ((member kind '(:interface :annotation)) nil)
                                    (t (object-type))))
          (setf (cls-ifaces c) (append (mapcar (lambda (i) (resolve-type i env)) implements)
                                       (and (eq kind :annotation)
                                            (list (named-type "java.lang.annotation.Annotation"))))))
        (setf (env-tvars (cls-env c)) (env-tvars env))))
    (setf (cls-state c) 2)))

(defun method-mods (c mods body ctorp)
  (let ((m (copy-list mods)))
    (cond ((interface-p c)
           (unless (mod-p :private m) (pushnew :public m))
           (when (and (null body) (not (mod-p :static m)) (not (mod-p :default m))) (pushnew :abstract m)))
          (t nil))
    ;; an enum's constructor is private [JLS21] 8.9.2
    (when (and ctorp (enum-p c)) (pushnew :private m))
    m))

(defun enter-method (c node)
  (destructuring-bind (tag mods tparams ret name params throws body line) node
    (declare (ignore tag throws))
    (setq *line* line)
    (multiple-value-bind (tvs env) (declare-tvars tparams (cls-env c))
      (let ((m (make-mth :name name :cls c :tparams tvs :ast node :line line
                         :mods (method-mods c mods body (null ret))
                         :params (mapcar (lambda (p)
                                           (destructuring-bind (pmods type pname varargs) p
                                             (declare (ignore pmods pname))
                                             (let ((ty (resolve-type type env)))
                                               (if varargs (make-at :elem ty) ty))))
                                         params)
                         :ret (if ret (resolve-type ret env) :void)
                         :varargs (and params (fourth (car (last params))) t))))
        (setf (gethash node *decl*) m)
        m))))

(defun components (c)
  "the record components of the record C, as parsed: (:component type name)"
  (remove-if-not (lambda (m) (eq (car m) :component)) (nth 7 (cls-ast c))))

(defun default-constructor (c)
  "the constructor a class without one has [JLS21] 8.8.9: with the class's access, private for an enum. A record's
is the canonical one [JLS21] 8.10.4.1, which assigns each component's field."
  (let* ((line (cls-line c))
         (params (loop for m in (components c) collect (list nil (cadr m) (caddr m) nil)))
         (mods (if (enum-p c)
                   (list :private)
                   (remove-if-not (lambda (m) (member m '(:public :protected :private))) (cls-mods c))))
         (assigns (loop for m in (components c)
                        collect (list :expr (list :assign "=" (list :select (list :this nil) (caddr m))
                                                  (list :name (caddr m)) line)
                                      line)))
         (body (list :block (if (enum-p c)
                                nil
                                (cons (list :expr (list :ctor-call :super nil nil nil line) line) assigns)))))
    (list :method (copy-list mods) nil nil "<init>" params nil body line)))

(defun accessor (c component)
  "the accessor a record has for a component it declares no method for [JLS21] 8.10.3"
  (let ((line (cls-line c))
        (name (caddr component)))
    (list :method (list :public) nil (cadr component) name nil nil
          (list :block (list (list :return (list :select (list :this nil) name) line)))
          line)))

(defun canonical-p (m c)
  "whether the constructor M of the record C is its canonical one [JLS21] 8.10.4"
  (and (string= (mth-name m) "<init>")
       (equal (mapcar #'desc (mth-params m))
              (mapcar (lambda (k) (desc (resolve-type (cadr k) (cls-env c)))) (components c)))))

(defun complete-members (c)
  (when (eql (cls-state c) 2)
    (setf (cls-state c) 3)
    (let ((*line* *line*)               ; the reader's again afterwards
          (env (cls-env c)) (fields nil) (methods nil))
      (dolist (m (nth 7 (cls-ast c)))
        (case (car m)
          (:econst (let ((f (make-fld :name (cadr m) :cls c :enumc t :ast m :mods (list :public :static :final)
                                      :type (class-type c) :env env)))
                     (setf (gethash m *decl*) f)
                     (push f fields)))
          (:field (destructuring-bind (tag mods type declarators line) m
                    (declare (ignore tag))
                    (setq *line* line)
                    (let ((base (resolve-type type env))
                          (mods (if (interface-p c) (union (list :public :static :final) mods) mods)))
                      (dolist (d declarators)
                        (let ((f (make-fld :name (car d) :cls c :mods mods :ast d :env env
                                           :type (wrap-dims base (cadr d)))))
                          (setf (gethash d *decl*) f)
                          (push f fields))))))
          (:method (push (enter-method c m) methods))
          (:component (let ((f (make-fld :name (caddr m) :cls c :mods (list :private :final) :ast m :env env
                                         :type (resolve-type (cadr m) env))))
                        (setf (gethash m *decl*) f)
                        (push f fields)))
          ((:class :init))
          (t (cannot "a member ~A" (car m)))))
      (setf (cls-fields c) (nreverse fields))
      (setq methods (nreverse methods))
      ;; the default constructor comes before the written methods; an anonymous class's is the lowering's
      (unless (or (interface-p c) (eq (cls-nest c) :anon)
                  (if (eq (cls-kind c) :record)
                      (some (lambda (m) (canonical-p m c)) methods)
                      (find "<init>" methods :key #'mth-name :test #'string=)))
        (push (enter-method c (default-constructor c)) methods))
      (when (eq (cls-kind c) :record)
        (dolist (k (components c))
          (unless (find-if (lambda (x) (and (string= (mth-name x) (caddr k)) (null (mth-params x)))) methods)
            (setq methods (append methods (list (enter-method c (accessor c k))))))))
      (when (enum-p c)
        ;; values and valueOf are javac's to make [JLS21] 8.9.3
        (setq methods (append methods
                              (list (make-mth :name "values" :cls c :mods (list :public :static) :line 0
                                              :ret (make-at :elem (class-type c)))
                                    (make-mth :name "valueOf" :cls c :mods (list :public :static) :line 0
                                              :params (list (string-type)) :ret (class-type c))))))
      (setf (cls-methods c) methods))))

(defun complete-class (c)
  (complete-header c)
  (complete-members c))

(setq *complete* #'complete-class)
