;;;; attr.lisp - what javac's attribution says: the type of each expression and what each name is
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Names [JLS21] 6.5, field and method members 8.3 and 8.4, method selection 15.12, inference (a unification, far
;;;; less than chapter 18: a program it does not type is refused), lambdas 15.27, method references 15.13,
;;;; operators chapter 15, constant expressions 15.29.

(in-package :dexpar)

(defvar *ty* (make-hash-table :test 'eq) "expression node -> its type")
(defvar *el* (make-hash-table :test 'eq) "node -> the var, fld, mth or cls it names")
(defvar *stops* (make-hash-table :test 'eq) "the statements that cannot complete normally [JLS21] 14.22")

(defun ty (node) (gethash node *ty*))
(defun el (node) (gethash node *el*))
(defun note (node type &optional element)
  (setf (gethash node *ty*) type)
  (when element (setf (gethash node *el*) element))
  type)

(defstruct (pkg-el) name)

;;; ---- members --------------------------------------------------------------------------------

(defun supers-of-cls (c)
  (complete c)
  (let ((s (if (cls-super c) (cons (cls-super c) (cls-ifaces c)) (cls-ifaces c))))
    (mapcar #'ct-cls s)))

(defun find-field (c name)
  "the field NAME of the class C, declared or inherited [JLS21] 8.2, 8.3"
  (complete c)
  (or (find name (cls-fields c) :key #'fld-name :test #'string=)
      (dolist (s (supers-of-cls c) nil)
        (let ((f (find-field s name)))
          (when (and f (inherited-p (fld-mods f) (fld-cls f) c)) (return f))))))

(defun super-chain (ty)
  "TY and its supertypes, the superclasses first and then the interfaces, each class once"
  (let ((classes nil) (ifaces nil) (seen nil) (queue nil))
    (do ((x ty)) ((null x))
      (push x classes)
      (push (ct-cls x) seen)
      (let ((s (direct-supers x)) (c (ct-cls x)))
        (complete c)
        (let ((superclass (and (cls-super c) (not (interface-p c)) (car s))))
          (setq queue (append queue (if superclass (cdr s) s)))
          (setq x superclass))))
    (loop while queue
          do (let ((x (pop queue)))
               (unless (member (ct-cls x) seen)
                 (push (ct-cls x) seen)
                 (push x ifaces)
                 (setq queue (append queue (direct-supers x))))))
    (let ((all (append (nreverse classes) (nreverse ifaces)))
          (obj (need-class "java.lang.Object")))
      (unless (member obj seen) (setq all (append all (list (class-type obj)))))
      all)))

(defun type-env (ty)
  "the class type arguments of TY, as an alist"
  (let ((c (ct-cls ty)))
    (and (ct-args ty)
         (args-env (cls-tparams c) (ct-args ty)))))

(defun raw-p (ty) (and (ct-p ty) (cls-tparams (complete (ct-cls ty))) (null (ct-args ty))))

(defstruct cand m site env raw)

(defun as-ct (ty)
  "the class types a member of an expression of type TY is looked up in"
  (cond ((ct-p ty) ty)
        ((tv-p ty) (if (tv-bounds ty) (as-ct (car (tv-bounds ty))) (object-type)))
        ((wild-p ty) (as-ct (upper ty)))
        ((at-p ty) (object-type))
        (t (cannot "a member of ~A" ty))))

(defun methods-named (ty name)
  (if (and (tv-p ty) (cdr (tv-bounds ty)))
      (loop for b in (tv-bounds ty) append (methods-of-one b name))
      (methods-of-one ty name)))

(defun methods-of-one (ty name)
  "the candidates named NAME among the members of the type TY, an overridden one left out [JLS21] 8.4.8"
  (let ((out nil) (keys nil) (below nil)) ; below: the classes that a member of S has come down through
    (dolist (s (super-chain (as-ct ty)) (nreverse out))
      (complete (ct-cls s))
      (let ((env (type-env s)) (raw (raw-p s)))
        (dolist (m (cls-methods (ct-cls s)))
          (when (and (string= (mth-name m) name)
                     (every (lambda (c) (inherited-p (mth-mods m) (mth-cls m) c)) below))
            (let ((key (mapcar (lambda (p) (desc (subst-type p env))) (mth-params m))))
              (unless (member key keys :test #'equal)
                (push key keys)
                ;; a static member is no part of what its class is raw of [JLS21] 4.8
                (push (make-cand :m m :site s :env env :raw (and raw (not (mod-p :static (mth-mods m))))) out))))))
      (unless (interface-p (ct-cls s)) (push (ct-cls s) below)))))

;;; ---- constants [JLS21] 15.29, 4.12.4 --------------------------------------------------------

(defun wrap-int (v bits)
  (let ((x (logand v (1- (ash 1 bits)))))
    (if (logbitp (1- bits) x) (- x (ash 1 bits)) x)))

(defun const-convert (v from to)
  "the constant V of the type FROM as one of the type TO, or :none"
  (cond ((eq from to) v)
        ((and (member from '(:byte :short :char :int :long)) (member to '(:byte :short :int :long)))
         (wrap-int v (case to (:byte 8) (:short 16) (:int 32) (t 64))))
        ((and (member from '(:byte :short :char :int :long)) (eq to :char)) (logand v #xFFFF))
        ((and (member from '(:byte :short :char :int :long)) (member to '(:float :double)))
         (const-float v from to))
        (t :none)))

;;; floating-point constants, exact over lex.lisp's bignums: a value is its sign, a significand and a power of two

(defun int-bn (n)
  (let ((limbs nil))
    (loop while (> n 0)
          do (push (logand n #xFFFF) limbs)
             (setq n (ash n -16)))
    (nreverse limbs)))

(defun fp-format (p)
  "(values significand bits, the least exponent, the exponent field of infinity, the sign bit) of :float or :double"
  (if (eq p :float)
      (values 24 -149 255 #x80000000)
      (values 53 -1074 2047 #x8000000000000000)))

(defun fp-round (negp num exp den p)
  "the bits of (-1)^NEGP NUM/DEN 2^EXP as a P"
  (multiple-value-bind (mbits emin maxb sign) (fp-format p)
    (let ((s (if negp sign 0)))
      (if (zerop num)
          s
          (let ((n (int-bn num))
                (d (int-bn den)))
            (if (>= exp 0) (setq n (bn-shl n exp)) (setq d (bn-shl d (- exp))))
            (logior s (round-bits n d mbits emin maxb *line*)))))))

(defun fp-parts (bits p)
  "(values negp significand exponent) of the finite BITS"
  (multiple-value-bind (mbits emin maxb sign) (fp-format p)
    (let ((e (logand (ash bits (- (1- mbits))) maxb))
          (f (logand bits (1- (ash 1 (1- mbits))))))
      (when (= e maxb) (cannot "constant arithmetic on an infinity or a NaN"))
      (values (>= bits sign)
              (if (= e 0) f (+ f (ash 1 (1- mbits))))
              (+ emin (max 0 (1- e)))))))

(defun const-float (v from to)
  "the constant V of the type FROM as one of the floating-point type TO"
  (cond ((eq from to) v)
        ((member from '(:float :double))
         (multiple-value-bind (negp m e) (fp-parts v from) (fp-round negp m e 1 to)))
        (t (fp-round (< v 0) (abs v) 0 1 to))))

(defun fp-op (op x y p)
  (multiple-value-bind (xn xm xe) (fp-parts x p)
    (multiple-value-bind (yn ym ye) (fp-parts y p)
      (cond ((string= op "*") (fp-round (not (eq xn yn)) (* xm ym) (+ xe ye) 1 p))
            ((and (string= op "/") (> ym 0)) (fp-round (not (eq xn yn)) xm (- xe ye) ym p))
            ((member op '("+" "-") :test #'string=)
             (let* ((yn (if (string= op "-") (not yn) yn))
                    (e (min xe ye)))
               (when (> (- (max xe ye) e) 800) (cannot "a constant sum of values this far apart"))
               (let ((sum (+ (if xn (- (ash xm (- xe e))) (ash xm (- xe e)))
                             (if yn (- (ash ym (- ye e))) (ash ym (- ye e))))))
                 (fp-round (< sum 0) (abs sum) e 1 p))))
            (t (cannot "the constant ~A of floating-point values" op))))))

(defun fld-constant (f)
  "the value of the field F when it is a constant variable, or :none"
  (let ((c (fld-const f)))
    (cond ((eq c :busy) :none)
          ((not (eq c :none)) (if (eq c :not) :none c))
          (t (setf (fld-const f) :busy)
             (let ((v :none) (ty (fld-type f)) (d (fld-ast f)))
               (when (and (mod-p :final (fld-mods f)) (not (fld-enumc f)) (fld-init f)
                          (or (primitive-p ty) (and (ct-p ty) (string= (cls-bin (ct-cls ty)) "java/lang/String"))))
                 (multiple-value-bind (value vt) (const-eval (fld-init f) (fld-env f))
                   (unless (eq value :none)
                     (setq v (cond ((not (primitive-p ty)) (if (ct-p vt) value :none))
                                   (t (const-convert value vt ty)))))))
               (setf (fld-const f) (if (eq v :none) :not v))
               v)))))

(defun variable-named (name env)
  "the local variable or field the simple name NAME means in ENV, and the class a field was found in: a class's own
members hide the locals of the method around it [JLS21] 6.4.1"
  (do ((c (env-cls env) (cls-encl c))) ((null c) (values (static-import name env) nil))
    (let ((v (find-if (lambda (v) (and (eq (lv-cls (cdr v)) c) (string= (car v) name))) (env-vars env))))
      (when v (return (values (cdr v) nil))))
    (let ((f (find-field c name)))
      (when f (return (values f c))))))

(defun lv-constant (v)
  "the value of the local variable V when it is a constant variable [JLS21] 4.12.4, or :none"
  (let ((ty (lv-type v)))
    (if (and (lv-init v) (or (primitive-p ty) (string-p ty)))
        (multiple-value-bind (value vt) (const-eval (lv-init v) (lv-env v))
          (cond ((eq value :none) :none)
                ((primitive-p ty) (const-convert value vt ty))
                (t value)))
        :none)))

(defun constant-named (node env)
  "the local variable or field a constant expression's name says, or NIL"
  (case (car node)
    (:name (values (variable-named (cadr node) env)))
    (:select (let ((segments (dotted-segments (cadr node))))
               (and segments
                    (not (variable-named (car segments) env))
                    (let ((c (try-class segments env)))
                      (and c (cls-p c) (find-field c (caddr node)))))))
    (t nil)))

(defun dotted-segments (node)
  (case (car node)
    (:name (list (cadr node)))
    (:select (let ((s (dotted-segments (cadr node)))) (and s (append s (list (caddr node))))))
    (t nil)))

(defun try-class (segments env)
  (let ((c (simple-type (car segments) env))
        (rest (cdr segments))
        (prefix (car segments)))
    (loop while (and (null c) rest)
          do (setq prefix (concatenate 'string prefix "." (car rest))
                   rest (cdr rest)
                   c (find-class-named prefix)))
    (dolist (s rest c)
      (when (cls-p c) (setq c (member-class c s))))))

(defun static-import (name env)
  "the field NAME a static import brings [JLS21] 7.5.3, 7.5.4"
  (dolist (i (cdr (unit-imports (env-unit env))) nil)
    (destructuring-bind (segments static-p star-p) i
      (declare (ignore static-p))
      (when (or star-p (string= (car (last segments)) name))
        (let ((c (find-class-named (join (if star-p segments (butlast segments))))))
          (when c
            (let ((f (find-field c name)))
              (when f (return f)))))))))

(defun static-import-class (name env)
  "the class a static import brings the method NAME from"
  (dolist (i (cdr (unit-imports (env-unit env))) nil)
    (destructuring-bind (segments static-p star-p) i
      (declare (ignore static-p))
      (when (or star-p (string= (car (last segments)) name))
        (let ((c (find-class-named (join (if star-p segments (butlast segments))))))
          (when (and c (methods-named (class-type c) name)) (return c)))))))

(defun const-eval (node env)
  "(values value type) of the constant expression NODE, value :none when it is not one"
  (flet ((none () (values :none nil)))
    (case (car node)
      (:lit (destructuring-bind (kind value) (cdr node)
              (case kind
                (:int (values value :int))
                (:long (values value :long))
                (:char (values value :char))
                (:float (values value :float))
                (:double (values value :double))
                (:boolean (values (if value 1 0) :boolean))
                (:string (values value (string-type)))
                (t (none)))))
      (:paren (const-eval (cadr node) env))
      ((:name :select)
       (let* ((x (constant-named node env))
              (v (cond ((null x) :none) ((lv-p x) (lv-constant x)) (t (fld-constant x)))))
         (if (eq v :none) (none) (values v (if (lv-p x) (lv-type x) (fld-type x))))))
      (:cast (multiple-value-bind (v vt) (const-eval (caddr node) env)
               (let ((to (resolve-type (cadr node) env)))
                 (cond ((eq v :none) (none))
                       ((primitive-p to)
                        (let ((r (const-convert v vt to)))
                          (if (eq r :none) (none) (values r to))))
                       (t (values v to))))))
      (:unary (destructuring-bind (op x) (cdr node)
                (multiple-value-bind (v vt) (if (and (string= op "-") (eq (car x) :lit) (member (cadr x) '(:int :long)))
                                                (values (caddr x) (if (eq (cadr x) :int) :int :long))
                                                (const-eval x env))
                  (cond ((eq v :none) (none))
                        ((string= op "-")
                         (case vt
                           ((:float) (values (logxor v #x80000000) vt))
                           ((:double) (values (logxor v #x8000000000000000) vt))
                           (t (let ((p (promote-prims vt :int)))
                                (values (wrap-int (- v) (if (eq p :long) 64 32)) p)))))
                        ((string= op "+") (values v (promote-prims vt :int)))
                        ((string= op "~") (let ((p (promote-prims vt :int)))
                                            (values (wrap-int (lognot v) (if (eq p :long) 64 32)) p)))
                        ((string= op "!") (values (- 1 v) :boolean))
                        (t (none))))))
      (:binary (destructuring-bind (op a b) (cdr node)
                 (multiple-value-bind (x xt) (const-eval a env)
                   (if (eq x :none)
                       (none)
                       (multiple-value-bind (y yt) (const-eval b env)
                         (if (eq y :none) (none) (const-binary op x xt y yt)))))))
      (t (none)))))

(defun const-string-of (v ty)
  (cond ((ct-p ty) v)
        ((eq ty :char) (string (code-char v)))
        ((eq ty :boolean) (if (= v 1) "true" "false"))
        ((member ty '(:int :long :short :byte)) (format nil "~D" v))
        (t (cannot "a constant string of a ~A" ty))))

(defun join-units (a b)
  "two constant strings as one: a string, or a vector when a code unit fits no character (lex.lisp)"
  (string-value (nconc (map 'list #'unit-code a) (map 'list #'unit-code b))))

(defun unit-code (c) (if (characterp c) (char-code c) c))

(defun const-binary (op x xt y yt)
  (cond
    ((or (ct-p xt) (ct-p yt))
     (if (string= op "+")
         (values (join-units (const-string-of x xt) (const-string-of y yt)) (string-type))
         (values :none nil)))
    ((or (member xt '(:float :double)) (member yt '(:float :double)))
     (let ((p (promote-prims xt yt)))
       (values (fp-op op (const-float x xt p) (const-float y yt p) p) p)))
    ((member op '("<<" ">>" ">>>") :test #'string=)
     (let* ((p (promote-prims xt :int))
            (bits (if (eq p :long) 64 32))
            (s (logand y (1- bits))))
       (values (cond ((string= op "<<") (wrap-int (ash x s) bits))
                     ((string= op ">>") (ash x (- s)))
                     (t (wrap-int (ash (logand x (1- (ash 1 bits))) (- s)) bits)))
               p)))
    ((and (eq xt :boolean) (eq yt :boolean))
     (values (cond ((member op '("&" "&&") :test #'string=) (logand x y))
                   ((member op '("|" "||") :test #'string=) (logior x y))
                   ((string= op "^") (logxor x y))
                   ((string= op "==") (if (= x y) 1 0))
                   (t (if (= x y) 0 1)))
             :boolean))
    (t
     (let* ((p (promote-prims xt yt))
            (bits (if (eq p :long) 64 32)))
       (flet ((n (v) (values (wrap-int v bits) p))
              (b (v) (values (if v 1 0) :boolean)))
         (cond ((string= op "+") (n (+ x y)))
               ((string= op "-") (n (- x y)))
               ((string= op "*") (n (* x y)))
               ((and (string= op "/") (/= y 0)) (n (truncate x y)))
               ((and (string= op "%") (/= y 0)) (n (rem x y)))
               ((string= op "&") (n (logand x y)))
               ((string= op "|") (n (logior x y)))
               ((string= op "^") (n (logxor x y)))
               ((string= op "<") (b (< x y)))
               ((string= op ">") (b (> x y)))
               ((string= op "<=") (b (<= x y)))
               ((string= op ">=") (b (>= x y)))
               ((string= op "==") (b (= x y)))
               ((string= op "!=") (b (/= x y)))
               (t (values :none nil))))))))

;;; ---- expressions ----------------------------------------------------------------------------

(defun strip (e)
  (loop while (eq (car e) :paren) do (setq e (cadr e)))
  e)

(defun field-type (f site)
  "the type of the field F read through the type SITE"
  (let ((s (and site (ct-p site) (super-of site (fld-cls f)))))
    (cond ((or (null s) (mod-p :static (fld-mods f))) (fld-type f)) ; also through a raw type [JLS21] 4.8
          ((raw-p s) (erase (fld-type f)))
          (t (upper (subst-type (fld-type f) (type-env s)))))))

(defvar *qualifier* nil "true while the name in hand stands before a `.`, where it may name a package")

(defun attr-qualifier (node env)
  "attribute NODE, what stands before a `.` or `::`"
  (let ((*qualifier* (and (member (car node) '(:name :select)) t)))
    (attr node env)))

(defun package-name (node name)
  (unless *qualifier* (cannot "the name ~A is not known" name))
  (note node nil (make-pkg-el :name name)))

(defun attr-name (node env)
  (let ((name (cadr node)))
    (multiple-value-bind (x c) (variable-named name env)
      (when x
        (return-from attr-name
          (note node
                (cond ((lv-p x) (lv-type x))
                      (c (field-type x (class-type c (cls-tparams c))))
                      (t (fld-type x)))
                x))))
    (let ((c (simple-type name env)))
      (when c (return-from attr-name (note node (if (cls-p c) (class-type c) c) c))))
    (package-name node name)))

(defun attr-select (node env)
  (destructuring-bind (target name) (cdr node)
    (cond
      ((string= name "this") (cannot "a select of this"))
      ((eq (car target) :super)
       (attr target env)
       (let ((f (find-field (ct-cls (ty target)) name)))
         (unless f (cannot "no field ~A" name))
         (note node (field-type f (ty target)) f)))
      (t
       (attr-qualifier target env)
       (let ((e (el target)) (tt (ty target)))
         (cond
           ((pkg-el-p e)
            (let* ((dotted (concatenate 'string (pkg-el-name e) "." name))
                   (c (find-class-named dotted)))
              (if c
                  (note node (class-type c) c)
                  (package-name node dotted))))
           ((and (at-p tt) (string= name "length")) (note node :int))
           (t
            (let* ((typep (cls-p e))
                   (c (if typep e (ct-cls (as-ct tt))))
                   (f (find-field c name)))
              (cond (f (setf (gethash node *open*) (part-open-p target (fld-type f) (fld-cls f)))
                       (note node (field-type f (if typep (class-type c) (as-ct tt))) f))
                    (t (let ((m (member-class c name)))
                         (unless m (cannot "~A has no member ~A" (cls-name c) name))
                         (note node (class-type m) m))))))))))))

;;; method selection

(defun accessible-p (m env site superp)
  "whether the code of ENV may name the method or constructor M [JLS21] 6.6. SITE is the type of the expression before
the `.`, if there is one; SUPERP: it is named for the superclass part of this. What is not from the sources is:
jdk.lisp has no other members."
  (let ((mods (mth-mods m)) (c (mth-cls m)) (here (env-cls env)))
    (flet ((outermost (c) (loop while (cls-encl c) do (setq c (cls-encl c))) c))
      (cond ((not (cls-source c)) t)
            ((mod-p :private mods) (eq (outermost c) (outermost here)))
            ((or (mod-p :public mods) (interface-p c) (string= (cls-package c) (cls-package here))) t)
            ;; a protected constructor for super(...) and new C(...) { } alone 6.6.2.2
            ((string= (mth-name m) "<init>") (and superp (mod-p :protected mods)))
            ((mod-p :protected mods)
             (do ((h here (cls-encl h))) ((null h) nil)
               (when (and (subtype-p (class-type h) (class-type c))
                          (or superp (null site) (mod-p :static mods) (subtype-p (erase site) (class-type h))))
                 (return t))))
            (t nil)))))

(defun accessible (cands env site &optional superp)
  "of the candidates CANDS those that the code of ENV may name [JLS21] 15.12.2.1"
  (remove-if-not (lambda (c) (accessible-p (cand-m c) env site superp)) cands))

(defun pending-p (arg)
  "true when the argument ARG needs its target type before it can be typed [JLS21] 15.12.2.2"
  (case (car arg)
    (:lambda t)
    (:mref t)
    (:paren (pending-p (cadr arg)))
    (:cond (or (pending-p (caddr arg)) (pending-p (cadddr arg))))
    (t nil)))

(defun abstract-methods (c)
  (let ((out nil) (obj-names nil))
    (dolist (s (super-chain (class-type c)))
      (complete (ct-cls s))
      (dolist (m (cls-methods (ct-cls s)))
        (let ((key (cons (mth-name m) (mapcar (lambda (p) (desc (subst-type p (type-env s)))) (mth-params m)))))
          (cond ((not (mod-p :abstract (mth-mods m))) (push key obj-names))
                ((or (member key obj-names :test #'equal)
                     (member key out :key #'car :test #'equal)
                     (object-method-p m)))
                (t (push (cons key m) out))))))
    (mapcar #'cdr (nreverse out))))

(defun object-method-p (m)
  (let ((n (mth-name m)) (k (length (mth-params m))))
    (or (and (string= n "equals") (= k 1))
        (and (string= n "hashCode") (= k 0))
        (and (string= n "toString") (= k 0)))))

(defun sam-of (ty)
  "the single abstract method of the functional interface type TY [JLS21] 9.8, or NIL"
  (and (ct-p ty)
       (interface-p (complete (ct-cls ty)))
       (car (abstract-methods (ct-cls ty)))))

(defun explicit-returns (body)
  "(values a value is returned, a bare return or the end can be reached)"
  (let ((value nil))
    (labels ((walk (x)
               (when (consp x)
                 (case (car x)
                   ((:lambda :class) nil)
                   (:new nil)
                   (:return (when (cadr x) (setq value t)))
                   (:throw nil)
                   (t (do ((r x (cdr r))) ((not (consp r))) (walk (car r))))))))
      (walk body))
    value))

(defun lambda-fits (arg p)
  "whether the lambda or method reference ARG can have the parameter type P"
  (let ((a (strip arg)))
    (case (car a)
      (:lambda (let ((sam (sam-of p)))
                 (and sam
                      (= (length (mth-params sam)) (length (cadr a)))
                      (let ((body (caddr a)))
                        (if (eq (car body) :block)
                            (eq (eq (mth-ret sam) :void) (not (explicit-returns body)))
                            (or (not (eq (mth-ret sam) :void))
                                (member (car (strip body)) '(:call :new :assign))
                                (and (eq (car (strip body)) :unary)
                                     (member (cadr (strip body)) '("++pre" "--pre" "++post" "--post") :test #'string=))))))))
      (:mref (and (sam-of p) t))
      (t t))))

(defun param-erasure (cand p)
  (erase (subst-type p (cand-env cand))))

(defun arg-fits (cand p arg at phase)
  "whether the argument of type AT (NIL: pending) fits the parameter P in PHASE"
  (let ((pe (param-erasure cand p)))
    (cond ((null at) (lambda-fits arg pe))
          ((= phase 1) (if (primitive-p pe)
                           (and (primitive-p at) (widens-p at pe))
                           (and (not (primitive-p at)) (subtype-p (if (tv-p at) at (erase at)) pe))))
          (t (or (assignable-p at pe) (and (tv-p at) (subtype-p at pe)))))))

(defun applicable (cand args types phase)
  (let* ((m (cand-m cand))
         (params (mth-params m))
         (n (length params))
         (k (length args)))
    (if (< phase 3)
        (and (= n k)
             (every (lambda (p a at) (arg-fits cand p a at phase)) params args types))
        (and (mth-varargs m)
             (>= k (1- n))
             (let ((vp (at-elem (car (last params)))))
               (loop for i from 0 below k
                     always (arg-fits cand (if (< i (1- n)) (nth i params) vp) (nth i args) (nth i types) 2)))))))

(defun more-specific (a b args phase)
  "whether the candidate A is at least as specific as B [JLS21] 15.12.2.5"
  (let ((pa (mth-params (cand-m a)))
        (pb (mth-params (cand-m b)))
        (k (length args)))
    (loop for i from 0 below (if (= phase 3) (max k (1- (length pa)) (1- (length pb))) k)
          always (let* ((x (if (and (= phase 3) (>= i (1- (length pa)))) (at-elem (car (last pa))) (nth i pa)))
                        (y (if (and (= phase 3) (>= i (1- (length pb)))) (at-elem (car (last pb))) (nth i pb)))
                        (xe (param-erasure a x))
                        (ye (param-erasure b y)))
                   (cond ((primitive-p xe) (if (primitive-p ye) (widens-p xe ye) t))
                         ((primitive-p ye) nil)
                         (t (subtype-p xe ye)))))))

(defun most-specific (cands args phase name)
  (if (null (cdr cands))
      (car cands)
      (let ((best (remove-if-not (lambda (a) (every (lambda (b) (more-specific a b args phase)) cands)) cands)))
        (unless best (cannot "the call of ~A is ambiguous" name))
        ;; the same signature from two supertypes: one that has a body first
        (or (find-if-not (lambda (c) (mod-p :abstract (mth-mods (cand-m c)))) best)
            (car best)))))

(defvar *switch-values* (make-hash-table :test 'eq) "a switch expression -> the expressions of its values")

(defvar *open* (make-hash-table :test 'eq)
  "the calls and conditionals with no target whose type [JLS21] 18.5.2.1, 15.25.3 takes from the one that they have; the
variables and lambdas that have their type from such a one")

(defun open-p (node)
  (and (consp node)                     ; a method reference has types for nodes
       (let ((x (strip node)))
         (or (gethash x *open*) (and (eq (car x) :name) (lv-p (el x)) (gethash (el x) *open*))))))

(defun part-open-p (site type c)
  "whether a member of the class C with the TYPE has a type that hangs on SITE's, the expression that it is named through"
  (and (open-p site) (some (lambda (v) (names-p type v)) (cls-tparams c))))

(defun select-method (cands args types name)
  "(values the candidate the arguments select, the phase)"
  (loop for phase from 1 to 3
        for any = (mapcar (lambda (a ty) (if (and ty (open-p a)) :null ty)) args types)
        do (let ((fit (remove-if-not (lambda (c) (applicable c args types phase)) cands)))
             (unless (or (equal any types)
                         (= (length fit) (count-if (lambda (c) (applicable c args any phase)) cands)))
               (cannot "the method ~A by an argument whose type depends on it" name))
             (when fit (return-from select-method (values (most-specific fit args phase name) phase)))))
  (cannot "no method ~A fits its ~D arguments" name (length args)))

;;; inference

(defun type-text (ty) (if (ct-p ty) (cls-name (ct-cls ty)) (desc ty)))

(defun infer (formal actual vars bound)
  "BOUND, an alist, with what the type ACTUAL says of the variables VARS in FORMAL"
  (cond
    ((or (null actual) (eq actual :void) (eq actual :null)) bound)
    ((tv-p formal)
     (if (member formal vars)
         (let ((a (if (primitive-p actual) (box-type actual) (upper actual)))
               (old (assoc formal bound)))
           (cond ((null a) bound)
                 ((null old) (cons (cons formal a) bound))
                 ((subtype-p (erase a) (erase (cdr old))) bound)
                 ((subtype-p (erase (cdr old)) (erase a)) (cons (cons formal a) bound))
                 ;; [JLS21] 18.4 has their least upper bound, which can be several types
                 (t (cannot "a type for ~A that ~A and ~A both are" (tv-name formal) (type-text (cdr old))
                            (type-text a)))))
         bound))
    ((ct-p formal)
     (if (and (ct-args formal) (not (primitive-p actual)))
         (let ((s (super-of actual (ct-cls formal))))
           (if (and s (ct-args s))
               (infer-args (ct-args formal) (ct-args s) vars bound)
               bound))
         bound))
    ((at-p formal)
     (if (and (at-p actual) (not (primitive-p (at-elem actual))))
         (infer (at-elem formal) (at-elem actual) vars bound)
         bound))
    (t bound)))

(defun infer-args (formals actuals vars bound)
  "INFER for type arguments, each of ACTUALS contained by its one of FORMALS [JLS21] 18.2.3"
  (loop for f in formals for a in actuals
        for up = (and (wild-p a) (eq (wild-kind a) :super))
        do (setq bound
                 (if (and (wild-p f) (eq (wild-kind f) :super))
                     (infer-below (wild-bound f) (cond (up (wild-bound a)) ((wild-p a) nil) (t a)) vars bound)
                     (infer (if (wild-p f) (wild-bound f) f)
                            (if (and (wild-p a) (not up)) (wild-bound a) a) ; a value of ? super T is an Object
                            vars bound))))
  bound)

(defun infer-below (formal limit vars bound)
  "BOUND with what it says of VARS that FORMAL is a subtype of LIMIT: for a variable (:below LIMIT) under (:below . V),
which SETTLE takes when no argument gives the variable a type"
  (cond ((or (null limit) (null formal)) bound)
        ((tv-p formal)
         (if (member formal vars)
             (let ((old (find-if (lambda (e) (below-p e formal)) bound)))
               (cons (cons (list :below formal) (if old (lower-of formal (cdr old) limit) limit)) bound))
             bound))
        ((and (ct-p formal) (ct-p limit) (ct-args formal) (ct-args limit))
         (let ((s (super-of formal (ct-cls limit))))
           (loop for f in (and s (ct-args s)) for a in (ct-args limit)
                 do (setq f (if (wild-p f) (wild-bound f) f)
                          bound (cond ((null f) bound)
                                      ((not (wild-p a)) (infer f a vars bound))
                                      ((eq (wild-kind a) :super) (infer f (wild-bound a) vars bound))
                                      (t (infer-below f (wild-bound a) vars bound)))))
           bound))
        ((and (at-p formal) (at-p limit)) (infer-below (at-elem formal) (at-elem limit) vars bound))
        (t bound)))

(defun below-p (entry v) (and (consp (car entry)) (eq (cadr (car entry)) v)))

(defun names-p (ty v)
  "whether the type TY names the variable V"
  (cond ((eq ty v) t)
        ((ct-p ty) (some (lambda (a) (names-p a v)) (ct-args ty)))
        ((at-p ty) (names-p (at-elem ty) v))
        ((wild-p ty) (names-p (wild-bound ty) v))
        (t nil)))

(defun lower-of (v a b)
  "the one of A and B, which the variable V is a subtype of, that is a subtype of the other [JLS21] 18.4"
  (cond ((subtype-p (erase a) (erase b)) a)
        ((subtype-p (erase b) (erase a)) b)
        (t (cannot "a type for ~A that is ~A and ~A" (tv-name v) (type-text a) (type-text b)))))

(defun settle (vars bound)
  "BOUND with a type for each of VARS that has only types it is a subtype of: the least of them and of its own bounds"
  (dolist (v vars bound)
    (let ((below (find-if (lambda (e) (below-p e v)) bound)))
      (when (and below (not (assoc v bound)))
        (let ((x (cdr below)))
          (dolist (b (tv-bounds v)) (setq x (lower-of v x b)))
          (setq bound (cons (cons v x) bound)))))))

(defun bound-or-erased (ty vars bound)
  "TY with what BOUND says, a variable of VARS still unknown as its bound"
  (subst-type ty (append bound (mapcar (lambda (v) (cons v (erase v))) vars))))

(defun attr-args (args env)
  "the types of ARGS that need no target, NIL for a pending one"
  (mapcar (lambda (a) (if (pending-p a) nil (attr a env))) args))

(defun hangs-p (a)
  "whether the parameters of a lambda in the expression A, attributed with no target, can have types that hang on the
one that A is given to: A is a generic call with a lambda or such a call as an argument [JLS21] 18.5.2.2"
  (let ((a (strip a)))
    (flet ((inner (x) (or (pending-p x) (hangs-p x))))
      (case (car a)
        (:cond (or (hangs-p (caddr a)) (hangs-p (cadddr a))))
        (:switch-expr (some #'hangs-p (gethash a *switch-values*)))
        (:call (and (null (cadddr a))
                    (some (lambda (v) (names-p (mth-ret (el a)) v)) (mth-tparams (el a)))
                    (some #'inner (nth 4 a))))
        (:new (and (diamond-p (cadr a)) (some #'inner (caddr a))))
        (t nil)))))

(defun operands (a)
  "the expressions that the conditional or switch expression A may be, or A itself"
  (case (car a)
    (:paren (operands (cadr a)))
    (:cond (append (operands (caddr a)) (operands (cadddr a))))
    (:switch-expr (mapcan #'operands (copy-list (gethash a *switch-values*))))
    (t (list a))))

(defun finish-call (cand args types phase vars bound env target ret)
  "attribute the pending arguments with their instantiated types, and infer from them and TARGET;
   (values the return type, the bindings, whether the return type hangs on a target that there is not)"
  (let* ((m (cand-m cand))
         (params (mapcar (lambda (p) (subst-type p (cand-env cand))) (mth-params m)))
         (n (length params))
         (ret (subst-type ret (cand-env cand)))
         (free-ret (do ((r ret (at-elem r))) ((not (at-p r)) r)))
         (formal (lambda (i)
                   (if (and (= phase 3) (>= i (1- n)))
                       (at-elem (car (last params)))
                       (nth i params))))
         (unsure nil))                  ; the arguments that hang on what was not known yet
    ;; the target counts before a lambda is typed [JLS21] 18.5.2.1: List<Object> l = f("s", x -> ...) makes x an Object
    (when (and target (not (primitive-p target)) (not (eq ret :void)))
      (setq bound (infer-below ret target vars bound)))
    (loop for a in args for at in types for i from 0
          do (when (and at (not (hangs-p a))) (setq bound (infer (funcall formal i) at vars bound))))
    (loop for a in args for at in types for i from 0
          do (when (and at (hangs-p a))
               (let ((p (subst-type (funcall formal i) (settle vars bound))))
                 (if (notany (lambda (v) (names-p p v)) vars)
                     (attr a env p)
                     (push (list a at (funcall formal i)) unsure))
                 ;; a conditional has the types of its operands [JLS21] 18.2.1, not P
                 (dolist (x (operands a)) (setq bound (infer (funcall formal i) (ty x) vars bound))))))
    (loop for a in args for at in types for i from 0
          do (unless at
               ;; what its parameters' types name is settled before it is typed [JLS21] 18.5.2.2
               (let ((ptypes (function-type (funcall formal i) nil)))
                 (setq bound (settle (remove-if-not (lambda (v) (some (lambda (p) (names-p p v)) ptypes)) vars)
                                     bound)))
               (let* ((f (funcall formal i))
                      (open (remove-if (lambda (v) (assoc v bound)) vars))
                      (p (subst-type f bound)))
                 (multiple-value-bind (body-types sam-ret) (attr-functional a env p open)
                   (when sam-ret
                     (dolist (body-type body-types) (setq bound (infer sam-ret body-type vars bound))))))))
    ;; into a primitive: its box, when the arguments say nothing [JLS21] 18.5.2.1
    (when (and target (primitive-p target) (member ret vars) (not (assoc ret bound)) (not (unboxed ret)))
      (push (cons ret (box-type target)) bound))
    (setq free-ret (and (null target)
                        (or (and (tv-p free-ret) (member free-ret vars) (not (assoc free-ret bound)))
                            (loop for a in args for i from 0
                                  thereis (and (open-p a)
                                               (some (lambda (v) (and (names-p ret v) (names-p (funcall formal i) v)))
                                                     vars)))))
          bound (settle vars bound))
    (dolist (u unsure)
      (destructuring-bind (a at f) u
        (let* ((p (subst-type f bound)) (s (and (ct-p p) (super-of at (ct-cls p)))))
          (unless (and s (every (lambda (x y) (or (wild-p x) (equal-type-p x y))) (ct-args p) (ct-args s)))
            (cannot "a lambda in the argument ~A, whose types hang on the other arguments"
                    (1+ (position a args)))))))
    ;; a lambda's interface with what was inferred after it was typed
    (loop for a in args for at in types for i from 0
          do (when (and (not at) (member (car (strip a)) '(:lambda :mref)))
               (note (strip a) (bound-or-erased (funcall formal i) vars bound))))
    (values (if (eq ret :void) :void (upper (bound-or-erased ret vars bound))) bound free-ret)))

;;; the lambdas and method references

(defun function-type (p open)
  "(values the parameter types, the return type, the SAM) of the functional interface type P"
  (let ((sam (sam-of p)))
    (unless sam (cannot "~A is not a functional interface" (if (ct-p p) (cls-name (ct-cls p)) p)))
    (let* ((s (super-of p (mth-cls sam)))
           (env (and s (ct-args s)
                     (mapcar (lambda (v a)
                               (cons v (cond ((and (wild-p a) (wild-bound a)) (wild-bound a))
                                             ((wild-p a) (object-type))
                                             (t a))))
                             (cls-tparams (mth-cls sam)) (ct-args s))))
           (raw (raw-p s))
           (close (lambda (ty)
                    (let ((x (subst-type ty env)))
                      (when raw (setq x (erase x)))
                      (subst-type x (mapcar (lambda (v) (cons v (erase v))) open))))))
      (values (mapcar close (mth-params sam))
              (if (eq (mth-ret sam) :void) :void (funcall close (mth-ret sam)))
              sam
              ;; the return type before the open variables are closed
              (if (eq (mth-ret sam) :void) nil (subst-type (mth-ret sam) env))))))

(defun attr-functional (node env p open)
  "attribute the lambda or method reference (or conditional of them) NODE as a P;
   (values the types of what the body returns, the return type it gives inference)"
  (case (car node)
    (:paren (multiple-value-prog1 (attr-functional (cadr node) env p open)
              (note node (ty (cadr node)))))
    (:cond (destructuring-bind (c a b) (cdr node)
             (attr c env :boolean)
             (dolist (x (list a b))
               (if (pending-p x) (attr-functional x env p open) (attr x env p)))
             (note node p)
             (values nil nil)))
    (:lambda (attr-lambda node env p open))
    (:mref (attr-mref node env p open))
    (t (cannot "a ~A where a lambda was" (car node)))))

(defun attr-lambda (node env p open)
  (destructuring-bind (params body line) (cdr node)
    (setq *line* line)
    (multiple-value-bind (ptypes ret sam open-ret) (function-type p open)
      (declare (ignore sam))
      (note node (subst-type p (mapcar (lambda (v) (cons v (erase v))) open)))
      (let ((e (copy-env env)))
        (loop for param in params for pt in ptypes
              do (destructuring-bind (name type) param
                   (let ((v (make-lv :name name :ast param :cls (env-cls env)
                                      :type (if type (resolve-type type env) pt))))
                     (setf (gethash param *decl*) v)
                     (push (cons name v) (env-vars e)))))
        (setf (env-method e) (cons :lambda ret))
        (cond ((eq (car body) :block)
               (let ((seen (list nil)))
                 (attr-stmt-list (cadr body) e seen)
                 (setf (gethash node *open*) (some (lambda (r) (open-p (cdr r))) (cdr seen)))
                 (values (mapcar #'car (reverse (cdr seen))) open-ret)))
              ((eq ret :void) (attr body e) (values nil nil))
              (t (let ((bt (attr body e (if (tv-p open-ret) nil ret))))
                   (setf (gethash node *open*) (open-p body))
                   (values (list bt) open-ret))))))))

(defun attr-mref (node env p open)
  (destructuring-bind (target name line) (cdr node)
    (setq *line* line)
    (multiple-value-bind (ptypes ret sam open-ret) (function-type p open)
      (declare (ignore sam ret))
      (note node (subst-type p (mapcar (lambda (v) (cons v (erase v))) open)))
      (let ((typep nil) (tt nil))
        (cond ((member (car target) '(:type :prim))
               (setq tt (resolve-type target env) typep t)
               (note target tt))
              (t (attr-qualifier target env)
                 (setq tt (ty target))
                 (when (cls-p (el target))
                   (setq typep t tt (class-type (el target))))))
        (when (at-p tt) (cannot "a method reference of an array"))
        (when (string= name "new")
          (let* ((cands (accessible (methods-of-ctor tt) env nil))
                 (cand (select-method cands ptypes ptypes "<init>")))
            (setf (gethash node *el*) (cand-m cand))
            (return-from attr-mref (values (list tt) open-ret))))
        (let* ((cands (accessible (methods-named tt name) env tt (eq (car target) :super)))
               (direct (remove-if-not (lambda (c) (if typep (mod-p :static (mth-mods (cand-m c)))
                                                      (not (mod-p :static (mth-mods (cand-m c))))))
                                      cands))
               (types ptypes)
               (found nil))
          (loop for phase from 1 to 3 until found
                do (let ((fit (remove-if-not (lambda (c) (applicable c types types phase)) direct)))
                     (when fit (setq found (most-specific fit types phase name)))))
          (when (and (not found) typep ptypes)
            ;; the first parameter is the receiver
            (let ((rest (cdr ptypes))
                  (virtual (remove-if (lambda (c) (mod-p :static (mth-mods (cand-m c)))) cands)))
              (loop for phase from 1 to 3 until found
                    do (let ((fit (remove-if-not (lambda (c) (applicable c rest rest phase)) virtual)))
                         (when fit (setq found (most-specific fit rest phase name)))))))
          (unless found (cannot "no method ~A for the method reference" name))
          (setf (gethash node *el*) (cand-m found))
          (let ((r (mth-ret (cand-m found))))
            (values (if (eq r :void) nil (list (subst-type r (cand-env found)))) open-ret)))))))

(defun methods-of-ctor (ty)
  (let ((c (complete (ct-cls (as-ct ty)))))
    (mapcar (lambda (m) (make-cand :m m :site ty :env (type-env (as-ct ty))))
            (remove "<init>" (cls-methods c) :key #'mth-name :test-not #'string=))))

;;; calls

(defun attr-call (node env target)
  (destructuring-bind (recv name targs args line) (cdr node)
    (setq *line* line)
    (let ((cands nil) (site nil))
      (cond
        ((null recv)
         (do ((c (env-cls env) (cls-encl c))) ((null c))
           (let ((cs (methods-named (class-type c (cls-tparams c)) name)))
             (when cs (setq cands cs site (class-type c (cls-tparams c))) (return))))
         (unless cands
           (let ((c (static-import-class name env)))
             (when c (setq cands (methods-named (class-type c) name) site (class-type c))))))
        (t
         (attr-qualifier recv env)
         (let ((e (el recv)))
           (setq site (cond ((cls-p e) (class-type e))
                            ((pkg-el-p e) (cannot "no class ~A" (pkg-el-name e)))
                            (t (ty recv))))
           (setq cands (methods-named site name)))))
      (setq cands (accessible cands env (and recv site) (and recv (eq (car recv) :super))))
      (unless cands (cannot "no method ~A" name))
      (let ((types (attr-args args env)))
        (multiple-value-bind (cand phase) (select-method cands args types name)
          (let* ((m (cand-m cand))
                 (vars (mth-tparams m))
                 (bound (and targs (mapcar (lambda (v a) (cons v (resolve-type a env))) vars targs)))
                 (ret (if (cand-raw cand) (erase (mth-ret m)) (mth-ret m))))
            (multiple-value-bind (r bound open) (finish-call cand args types phase vars bound env target ret)
              (declare (ignore bound))
              (setf (gethash node *open*)
                    (or open (part-open-p recv (mth-ret m) (mth-cls m))))
              (when (polymorphic-p m) (setq m (polymorphic m types) r (mth-ret m)))
              (cond ((and (string= name "getClass") (null args))
                     (setq r (named-type "java.lang.Class")))
                    ;; an array's clone is of its own type [JLS21] 10.7
                    ((and (string= name "clone") (null args) site (at-p site)) (setq r site))
                    ((cand-raw cand) (setq r (if (eq r :void) r (erase r)))))
              (note node r m))))))))

;;; signature polymorphic methods [JLS21] 15.12.3

(defvar *polymorphic* (make-hash-table :test 'eq) "the method that one call's own signature is of -> the one declared")

(defun polymorphic-p (m)
  (and (mth-varargs m) (mod-p :native (mth-mods m)) (null (cdr (mth-params m)))
       (member (cls-bin (mth-cls m)) '("java/lang/invoke/MethodHandle" "java/lang/invoke/VarHandle") :test #'string=)))

(defun polymorphic (m types)
  "M as a call with arguments of TYPES has it"
  (let ((own (make-mth :name (mth-name m) :cls (mth-cls m) :mods (mth-mods m) :ret (mth-ret m)
                       :params (mapcar (lambda (ty) (if (eq ty :null) (named-type "java.lang.Void") (erase ty))) types))))
    (setf (gethash own *polymorphic*) m)
    own))

(defun returns-what (x type)
  "the call X of a signature polymorphic method, cast to TYPE, or a statement and TYPE :void, returns that"
  (when (eq (car (strip x)) :call)
    (let ((m (el (strip x))))
      (when (and m (gethash m *polymorphic*))
        (setf (mth-ret m) (if (eq type :void) :void (erase type)))
        (note (strip x) (mth-ret m))
        (loop while (eq (car x) :paren) do (note x (mth-ret m)) (setq x (cadr x)))))))

(defun diamond-p (type)
  "whether the class of an instance creation, a :type node, is written with <>"
  (equal (cdr (car (last (cadr type)))) '(:diamond)))

(defun constructor-name (ty) (format nil "<init> of ~A" (cls-name (ct-cls ty))))

(defun attr-ctor-call (node env)
  (destructuring-bind (kind outer targs args line) (cdr node)
    (declare (ignore targs))
    (setq *line* line)
    (when outer (attr outer env))
    (let* ((c (env-cls env))
           (site (if (eq kind :this) (class-type c) (cls-super c)))
           (types (attr-args args env))
           (cands (accessible (methods-of-ctor site) env nil t)))
      (multiple-value-bind (cand phase) (select-method cands args types (constructor-name site))
        (finish-call cand args types phase (mth-tparams (cand-m cand)) nil env nil :void)
        (note node :void (cand-m cand))))))

(defun attr-new (node env target)
  (destructuring-bind (type args body outer line) (cdr node)
    (setq *line* line)
    (when outer (attr outer env))
    (let* ((tt (if outer
                   (let* ((oc (ct-cls (as-ct (ty outer))))
                          (seg (car (cadr type)))
                          (c (or (member-class oc (car seg)) (cannot "no inner class ~A" (car seg)))))
                     (make-ct :cls c :args (mapcar (lambda (a) (resolve-arg a env)) (cdr seg))))
                   (resolve-type type env)))
           (c (complete (ct-cls tt)))
           (diamond (diamond-p type))
           (types (attr-args args env)))
      (if (and body (interface-p c))
          (let ((made (make-ct :cls c :args (cls-tparams c)))
                (vars (cls-tparams c)))
            (attr-anon node env
                       (if diamond (diamond-type made (settle vars (infer-below made target vars nil))) tt) nil)
            (note node (class-type (gethash node *anon*))))
          (let ((cands (accessible (methods-of-ctor tt) env nil (and body t))))
            (multiple-value-bind (cand phase) (select-method cands args types (constructor-name tt))
              (let ((vars (append (and diamond (cls-tparams c)) (mth-tparams (cand-m cand))))
                    (ret (if diamond (make-ct :cls c :args (cls-tparams c)) tt)))
                (when diamond (setf (cand-env cand) nil))
                (multiple-value-bind (r bound open) (finish-call cand args types phase vars nil env target ret)
                  (setf (gethash node *open*) open)
                  (cond (body
                         (attr-anon node env (if diamond (diamond-type ret bound) tt) (cand-m cand))
                         (note node (class-type (gethash node *anon*)) (cand-m cand)))
                        (t (note node r (cand-m cand))))))))))))

(defun diamond-type (made bound)
  "the superclass or interface MADE, C<its variables>, of an anonymous class with what BOUND says of them [JLS21] 15.9.5"
  (dolist (v (ct-args made))
    (unless (assoc v bound) (cannot "~A<> { } whose ~A nothing gives" (type-text made) (tv-name v))))
  (subst-type made bound))

(defun attr-anon (node env super ctor)
  "give the anonymous class of NODE its supertype and members, and attribute it"
  (let ((c (gethash node *anon*)))
    (if (interface-p (ct-cls super))
        (setf (cls-super c) (object-type) (cls-ifaces c) (list super))
        (setf (cls-super c) super (cls-ifaces c) nil))
    (let ((e (copy-env env)))
      (setf (env-cls e) c)
      (setf (cls-env c) e))
    (setf (cls-state c) 2)
    (complete-members c)
    (push (anonymous-constructor c ctor) (cls-methods c))
    (attr-class c)))

(defun anonymous-constructor (c ctor)
  "the constructor javac gives an anonymous class: its superclass constructor's parameters, passed on"
  ;; javac knows no parameter names of a class that is not from the sources: arg0, arg1, ...
  (let* ((names (and ctor (if (cls-source (mth-cls ctor))
                              (mapcar #'third (nth 5 (mth-ast ctor)))
                              (loop for i below (length (mth-params ctor)) collect (format nil "arg~D" i)))))
         (params (mapcar (lambda (n) (list nil nil n nil)) names))
         (line (cls-line c))
         (call (list :ctor-call :super nil nil (mapcar (lambda (n) (list :name n)) names) line))
         (node (list :method nil nil nil "<init>" params nil (list :block (list (list :expr call line))) line)))
    (let ((m (make-mth :name "<init>" :cls c :mods nil :ast node :line line :ret :void
                       :params (and ctor (mapcar (lambda (p) (subst-type p (type-env (cls-super c)))) (mth-params ctor)))
                       :varargs (and ctor (mth-varargs ctor)))))
      (setf (gethash node *decl*) m)
      m)))

;;; operators

(defun boolean-type-p (ty) (eq (prim-of ty) :boolean))

(defun string-p (ty) (and (ct-p ty) (string= (cls-bin (ct-cls ty)) "java/lang/String")))

;;; the scope of a pattern variable [JLS21] 6.3

(defun introduced (e when)
  "the pattern variables that the expression E, attributed, introduces when it is true (WHEN is T) or false, as in
ENV-VARS [JLS21] 6.3.1"
  (case (car e)
    (:paren (introduced (cadr e) when))
    (:unary (and (string= (cadr e) "!") (introduced (caddr e) (not when))))
    (:binary (and (string= (cadr e) (if when "&&" "||"))
                  (append (introduced (cadddr e) when) (introduced (caddr e) when))))
    (:instanceof (and when (cadddr e) (list (cons (cadddr e) (gethash e *decl*)))))
    (t nil)))

(defun introduce (e when env)
  "ENV with the pattern variables that E introduces when it is WHEN"
  (let ((vars (introduced e when)))
    (if vars
        (let ((n (copy-env env))) (setf (env-vars n) (append vars (env-vars env))) n)
        env)))

(defun attr-binary (node env)
  (destructuring-bind (op a b) (cdr node)
    (let ((x (attr a env))
          (y (attr b (cond ((string= op "&&") (introduce a t env)) ((string= op "||") (introduce a nil env)) (t env)))))
      (note node
            (cond ((member op '("&&" "||" "==" "!=" "<" ">" "<=" ">=") :test #'string=) :boolean)
                  ((and (string= op "+") (or (string-p x) (string-p y))) (string-type))
                  ((member op '("<<" ">>" ">>>") :test #'string=) (promote-prims (prim-of x) :int))
                  ((and (member op '("&" "|" "^") :test #'string=) (boolean-type-p x)) :boolean)
                  (t (let ((p (prim-of x)) (q (prim-of y)))
                       (unless (and p q) (cannot "~A of references" op))
                       (promote-prims p q))))))))

(defun lub (a b)
  "a type both A and B are [JLS21] 4.10.4, the nearest superclass"
  (cond ((eq a :null) (if (primitive-p b) (box-type b) b))
        ((eq b :null) (if (primitive-p a) (box-type a) a))
        (t (let ((a (if (primitive-p a) (box-type a) a))
                 (b (if (primitive-p b) (box-type b) b)))
             (cond ((assignable-p a b) (as-both a b b))
                   ((assignable-p b a) (as-both a b a))
                   (t (dolist (s (super-chain (as-ct a)) (object-type))
                        (when (and (not (interface-p (ct-cls s))) (subtype-p (erase b) (erase s)))
                          (return (as-both a b s))))))))))

(defun as-both (a b ty)
  "TY, whose class is one that A and B both are, with type arguments that hold for both [JLS21] 4.10.4"
  (if (or (not (ct-p ty)) (null (cls-tparams (complete (ct-cls ty)))))
      ty
      (let ((x (super-of a (ct-cls ty))) (y (super-of b (ct-cls ty))))
        (if (or (null (ct-args x)) (null (ct-args y)))
            (erase ty)
            (make-ct :cls (ct-cls ty)
                     :args (mapcar (lambda (p q)
                                     (cond ((equal-type-p p q) p)
                                           ((or (assignable-p (upper p) (upper q)) (assignable-p (upper q) (upper p)))
                                            (make-wild :kind :extends :bound (lub (upper p) (upper q))))
                                           (t (cannot "a type that ~A of ~A and of ~A both are" (cls-name (ct-cls ty))
                                                      (type-text (upper p)) (type-text (upper q))))))
                                   (ct-args x) (ct-args y)))))))

(defun attr-cond (node env target)
  (destructuring-bind (c a b) (cdr node)
    (attr c env :boolean)
    (let* ((x (attr a (introduce c t env) target))
           (y (attr b (introduce c nil env) target))
           (p (own-prim a))
           (q (own-prim b)))
      (remhash node *open*)
      ;; a numeric or boolean one, null counted: its operands have no target
      (when (and (or p (eq x :null)) (or q (eq y :null))) (setq x (own-type a) y (own-type b)))
      (note node
            (cond ((or (and p (eq y :null)) (and q (eq x :null))) (lub x y)) ; the box: 1 or null is an Integer
                  ((and p q (not (primitive-p x)) (same-type-p x y)) x) ; two of one box stay it [JLS21] 15.25.1, 15.25.2
                  ((and p q (eq p :boolean) (eq q :boolean)) :boolean)
                  ((and p q (numeric-p p) (numeric-p q))
                   (cond ((eq p q) p)
                         ((and (member p '(:byte :short)) (member q '(:byte :short))) :short)
                         ((and (member p '(:byte :short :char)) (eq q :int) (constant-fits b env p)) p)
                         ((and (member q '(:byte :short :char)) (eq p :int) (constant-fits a env q)) q)
                         (t (promote-prims p q))))
                  (target target)
                  (t (join-types node (list a b) (list x y))))))))

(defun join-types (node operands types)
  "a type that each of TYPES, those of the OPERANDS of NODE, is"
  (let ((ty (reduce #'lub types)))
    (when (or (some #'open-p operands) (notany (lambda (x) (same-type-p x ty)) types))
      (setf (gethash node *open*) t))
    ty))

(defun own-prim (node)
  "the primitive type that an operand of a conditional has or unboxes to by itself [JLS21] 15.25, or NIL: a call has none
when its type is the method's own type parameter, a conditional when one of its operands has none"
  (let ((x (strip node)))
    (and (case (car x)
           (:cond (and (own-prim (caddr x)) (own-prim (cadddr x))))
           (:switch-expr (return-from own-prim
                           (let ((ps (mapcar #'own-prim (gethash x *switch-values*))))
                             (and (notany #'null ps)
                                  (if (every (lambda (p) (eq p (car ps))) ps) (car ps) :several)))))
           (:call (not (member (mth-ret (el x)) (mth-tparams (el x)))))
           (t t))
         (prim-of (ty x)))))

(defun own-type (node)
  "the type that the operand NODE of a conditional has with no target, noted for a switch expression too"
  (case (car node)
    (:paren (note node (own-type (cadr node))))
    (:switch-expr (note node (switch-type node (mapcar #'own-type (gethash node *switch-values*)))))
    (t (ty node))))

(defun switch-type (node types)
  "the type of the switch expression NODE with no target, whose values have TYPES [JLS21] 15.28.1"
  (let ((ps (mapcar #'prim-of types)))
    (cond ((null types) (cannot "a switch expression with no value"))
          ((every (lambda (x) (same-type-p x (car types))) types) (car types))
          ((and (car ps) (every (lambda (p) (eq p (car ps))) ps)) (car ps))
          ;; it makes them one primitive type, by their constants too
          ((notany #'null ps) (cannot "a switch expression of several primitive types"))
          (t (join-types node (gethash node *switch-values*) types)))))

(defun constant-fits (node env ty)
  (multiple-value-bind (v vt) (const-eval node env)
    (and (not (eq v :none)) (eq vt :int)
         (case ty (:byte (<= -128 v 127)) (:short (<= -32768 v 32767)) (:char (<= 0 v 65535))))))

(defvar *case-constants* (make-hash-table :test 'eq) "the value of a case label that is no enum constant")

(defun next-group (before after statements)
  "the ENV of the groups of a switch after the one of STATEMENTS, with BEFORE and AFTER its own: it adds the locals that
they declare. A pattern variable and a local class end with their group [JLS21] 6.3, 6.3.2.6"
  (let ((env (copy-env before))
        (declared (loop for s in statements
                        when (eq (car s) :local) append (mapcar (lambda (d) (gethash d *decl*)) (cadddr s)))))
    (setf (env-vars env) (append (loop for v on (env-vars after) until (eq v (env-vars before))
                                       when (member (cdr (car v)) declared) collect (car v))
                                 (env-vars before)))
    env))

(defun attr-switch (selector cases env expr-target node returns)
  "attribute the switch of SELECTOR; the value's type when NODE, a switch expression. RETURNS is a statement's, as in
ATTR-STMT"
  (let* ((st (attr selector env))
         (ec (and (ct-p st) (enum-p (complete (ct-cls st))) (ct-cls st)))
         (cell (if node (list nil) returns))
         (e (copy-env env)))
    (when node (remhash node *open*) (setf (env-yields e) expr-target))
    (dolist (c cases)
      (destructuring-bind (labels arrow body) (cdr c)
        (dolist (l labels)
          (unless (eq l :default)
            (if (and ec (eq (car (strip l)) :name))
                (let ((f (find-field ec (cadr (strip l)))))
                  (unless f (cannot "~A has no constant ~A" (cls-name ec) (cadr (strip l))))
                  (note l st f))
                (progn (attr l e)
                       (cond ((and (eq (car (strip l)) :lit) (eq (cadr (strip l)) :null)))
                             ;; its name with the enum's before it, as Java 21 has it
                             ((and ec (fld-p (el (strip l))) (fld-enumc (el (strip l)))) (note l st (el (strip l))))
                             (t (let ((v (const-eval l e)))
                                  (when (eq v :none) (cannot "a case label that is no constant"))
                                  (setf (gethash l *case-constants*) v))))))))
        (cond ((not arrow) (setq e (next-group e (attr-stmt-list body e cell) body)))
              ((and node (eq (car body) :expr))
               (push (cons (attr (cadr body) e expr-target) (cadr body)) (cdr cell)))
              ((eq (car body) :expr) (attr (cadr body) e) (returns-what (cadr body) :void))
              (t (attr-stmt body e cell)))))
    (when node
      (let ((seen (reverse (cdr cell))))
        (setf (gethash node *switch-values*) (mapcar #'cdr seen))
        (note node (or expr-target (switch-type node (mapcar #'car seen))))))))

;;; ---- the dispatch ---------------------------------------------------------------------------

(defun attr (node env &optional target)
  "the type of the expression NODE; TARGET is the type it is assigned to, when there is one"
  (case (car node)
    (:lit (destructuring-bind (kind value) (cdr node)
            (declare (ignore value))
            (note node (case kind
                         (:string (string-type))
                         (t (intern (symbol-name kind) :keyword))))))
    (:name (attr-name node env))
    (:select (attr-select node env))
    (:this (note node (if (cadr node)
                          (let ((c (resolve-class (cadr node) env))) (class-type c (cls-tparams c)))
                          (class-type (env-cls env) (cls-tparams (env-cls env))))))
    (:super (let ((c (if (cadr node) (resolve-class (cadr node) env) (env-cls env))))
              (cond ((interface-p c) (cannot "~A.super, a superinterface's method" (cls-name c)))
                    ((not (eq c (env-cls env)))
                     (cannot "~A.super, the superclass's member of an outer instance" (cls-name c)))
                    (t (note node (cls-super c))))))
    (:class-lit (let ((tt (resolve-type (cadr node) env)))
                  (note (cadr node) tt)
                  (note node (named-type "java.lang.Class"
                                         (list (if (primitive-p tt) (box-type tt) tt))))))
    (:paren (note node (attr (cadr node) env target)))
    (:call (attr-call node env target))
    (:ctor-call (attr-ctor-call node env))
    (:new (attr-new node env target))
    (:newarray (destructuring-bind (elem dims total init) (cdr node)
                 (let ((tt (wrap-dims (resolve-type elem env) total)))
                   (dolist (d dims) (attr d env :int))
                   (when init (attr init env tt))
                   (note node tt))))
    (:arrayinit (unless (at-p target) (cannot "an array initializer of no array type"))
                (dolist (x (cadr node)) (attr x env (at-elem target)))
                (note node target))
    (:index (destructuring-bind (a i) (cdr node)
              (let ((at (attr a env)))
                (attr i env :int)
                (unless (at-p at) (cannot "an index of no array"))
                (note node (at-elem at)))))
    (:assign (destructuring-bind (op lhs rhs line) (cdr node)
               (setq *line* line)
               (let ((lt (attr lhs env)))
                 (if (pending-p rhs)
                     (attr-functional rhs env lt nil)
                     (attr rhs env (if (string= op "=") lt nil)))
                 (note node lt))))
    (:unary (destructuring-bind (op x) (cdr node)
              (let ((tt (if (and (string= op "-") (eq (car x) :lit) (member (cadr x) '(:int :long)))
                            (attr x env)
                            (attr x env))))
                (note node (cond ((string= op "!") :boolean)
                                 ((member op '("-" "+" "~") :test #'string=)
                                  (promote-prims (or (prim-of tt) (cannot "~A of a reference" op)) :int))
                                 (t tt))))))
    (:binary (attr-binary node env))
    (:instanceof (destructuring-bind (x type binding) (cdr node)
                   (attr x env)
                   (let ((tt (resolve-type type env)))
                     (note type tt)
                     (when binding
                       (setf (gethash node *decl*) (make-lv :name binding :type tt :ast node :cls (env-cls env))))
                     (note node :boolean))))
    (:cond (attr-cond node env target))
    (:cast (destructuring-bind (type x) (cdr node)
             (let ((tt (resolve-type type env)))
               (if (pending-p x)
                   (attr-functional x env tt nil)
                   (progn (attr x env) (returns-what x tt)))
               (note node tt))))
    ((:lambda :mref)
     (unless target (cannot "a lambda with no type"))
     (attr-functional node env target nil)
     (ty node))
    (:switch-expr (destructuring-bind (selector cases line) (cdr node)
                    (setq *line* line)
                    (attr-switch selector cases env target node nil)))
    (t (cannot "the expression ~A" (car node)))))

(defun attr-value (node env type)
  "attribute NODE as a value of TYPE"
  (cond ((pending-p node) (attr-functional node env type nil))
        ((eq (car node) :arrayinit) (attr node env type))
        (t (attr node env type))))

;;; ---- statements -----------------------------------------------------------------------------

(defun declare-var (env key name type)
  (let ((v (make-lv :name name :type type :ast key :cls (env-cls env)))
        (e (copy-env env)))
    (setf (gethash key *decl*) v)
    (push (cons name v) (env-vars e))
    e))

(defun attr-local (node env)
  (destructuring-bind (mods type declarators line) (cdr node)
    (setq *line* line)
    (dolist (d declarators env)
      (destructuring-bind (name dims init) d
        (let* ((varp (eq (car type) :var-type))
               (tt (if varp
                       (attr init env)
                       (wrap-dims (resolve-type type env) dims))))
          (let ((around env))
            (setq env (declare-var env d name tt))
            (when (and varp (open-p init)) (setf (gethash (gethash d *decl*) *open*) t))
            (when (mod-p :final mods)
              (let ((v (gethash d *decl*)))
                (setf (lv-init v) init (lv-env v) around))))
          (when (and init (not varp)) (attr-value init env tt)))))))

(defvar *labels* (make-hash-table :test 'eq) "the labels of a statement")

(defun jumps-p (kind s labels &optional inner)
  "whether the statement S has a KIND, :break or :continue, whose target is the statement around it: one that says one of
LABELS, or that says none in the loop or switch around it; INNER: in a loop or switch of its own, or around none"
  (and (consp s)
       (case (car s)
         ((:break :continue)
          (and (eq (car s) kind) (if (cadr s) (member (cadr s) labels :test #'string=) (not inner))))
         ((:lambda :new :localclass) nil)
         (t (let ((inner (or inner (member (car s) '(:while :do :for :foreach))
                             (and (eq (car s) :switch) (eq kind :break)))))
              (some (lambda (x) (jumps-p kind x labels inner)) s))))))

(defun stops-p (s env)
  "whether the statement S, its parts attributed, cannot complete normally [JLS21] 14.22"
  (flet ((stops (x) (gethash x *stops*))
         (forever (c) (or (null c) (eql 1 (const-eval c env)))))
    (case (car s)
      ((:return :throw :break :continue :yield) t)
      (:block (some #'stops (cadr s)))
      (:if (and (cadddr s) (stops (caddr s)) (stops (cadddr s))))
      (:while (and (forever (cadr s)) (not (jumps-p :break (caddr s) nil))))
      (:do (and (not (jumps-p :break (cadr s) nil))
                (or (forever (caddr s)) (and (stops (cadr s)) (not (jumps-p :continue (cadr s) (gethash s *labels*)))))))
      (:for (and (forever (caddr s)) (not (jumps-p :break (nth 4 s) nil))))
      (:label (and (stops (caddr s)) (not (jumps-p :break (caddr s) (list (cadr s)) t))))
      (:sync (stops (caddr s)))
      (:switch (and (some (lambda (c) (member :default (cadr c))) (caddr s))
                    (not (jumps-p :break (mapcar #'cadddr (caddr s)) nil))
                    (if (caddr (car (caddr s)))
                        (every (lambda (c) (stops (cadddr c))) (caddr s))
                        (some #'stops (cadddr (car (last (caddr s))))))))
      (:try (destructuring-bind (resources block catches finally) (cdr s)
              (declare (ignore resources))
              (or (and finally (stops finally))
                  (and (stops block) (every (lambda (c) (stops (cadddr c))) catches)))))
      (t nil))))

(defun attr-stmt-list (stmts env returns)
  (dolist (s stmts env)
    (setq env (attr-stmt s env returns))))

(defun attr-stmt (s env returns)
  "attribute the statement S in ENV; the ENV after it. The cdr of RETURNS, when there is one, gets a (type . expression)
of each value that a lambda returns or a switch expression yields, the last one first"
  (let ((after (attr-statement s env returns)))
    (when (stops-p s env) (setf (gethash s *stops*) t))
    after))

(defun attr-statement (s env returns)
  (flet ((in (x) (attr-stmt x env returns))
         (when-it-is (c when x) (attr-stmt x (introduce c when env) returns))
         ;; a loop that no break leaves ends when its condition is false [JLS21] 6.3.2
         (after-loop (c body env) (if (jumps-p :break body nil) env (introduce c nil env))))
    (case (car s)
      (:block (attr-stmt-list (cadr s) env returns))
      (:local (setq env (attr-local s env)))
      (:localclass
       (let* ((c (gethash s *decl*))
              (e (copy-env env)))
         (push (cons (cls-name c) c) (env-locals e))
         (let ((ce (copy-env e)))
           (setf (env-cls ce) c)
           (setf (cls-env c) ce))
         (setq env e)
         (attr-class c)))
      (:expr (setq *line* (caddr s)) (attr (cadr s) env) (returns-what (cadr s) :void))
      (:if (destructuring-bind (c then else) (cdr s)
             (attr c env :boolean)
             (when-it-is c t then)
             (when else (when-it-is c nil else))
             (let ((then-stops (gethash then *stops*)) (else-stops (and else (gethash else *stops*))))
               (unless (eq then-stops else-stops)
                 (setq env (introduce c (if else-stops t nil) env))))))
      (:while (attr (cadr s) env :boolean)
              (when-it-is (cadr s) t (caddr s))
              (setq env (after-loop (cadr s) (caddr s) env)))
      (:do (in (cadr s))
           (attr (caddr s) env :boolean)
           (setq env (after-loop (caddr s) (cadr s) env)))
      (:for (destructuring-bind (inits c updates body) (cdr s)
              (let ((e env))
                (dolist (i inits) (setq e (attr-stmt i e returns)))
                (when c (attr c e :boolean) (setq e (introduce c t e)))
                (dolist (u updates) (attr u e))
                (attr-stmt body e returns)
                (when c (setq env (after-loop c body env))))))
      (:foreach (destructuring-bind (mods type name x body) (cdr s)
                  (declare (ignore mods))
                  (let* ((xt (attr x env))
                         (tt (if (eq (car type) :var-type)
                                 (if (at-p xt) (at-elem xt) (element-type xt))
                                 (resolve-type type env))))
                    (let ((e (declare-var env s name tt)))
                      (when (and (eq (car type) :var-type) (open-p x)) (setf (gethash (gethash s *decl*) *open*) t))
                      (attr-stmt body e returns)))))
      (:label (destructuring-bind (label x) (cdr s)
                (setf (gethash x *labels*) (cons label (gethash s *labels*)))
                (let ((after (in x)))
                  (unless (jumps-p :break x (list label) t) (setq env after)))))
      ((:break :continue :empty))
      (:return (when (cadr s)
                 (let* ((m (env-method env))
                        (rt (if (consp m) (cdr m) (and m (mth-ret m))))
                        (x (cadr s))
                        (tt (attr-value x env (if (and (consp m) (tv-p rt)) nil rt))))
                   (when (and returns (consp m)) (push (cons tt x) (cdr returns))))))
      (:throw (attr (cadr s) env))
      (:sync (attr (cadr s) env) (in (caddr s)))
      (:yield (let ((tt (attr (cadr s) env (env-yields env))))
                (when returns (push (cons tt (cadr s)) (cdr returns)))))
      (:assert (attr (cadr s) env :boolean) (when (caddr s) (attr (caddr s) env)))
      (:try (destructuring-bind (resources block catches finally) (cdr s)
              (let ((e env))
                (dolist (r resources)
                  (if (eq (car r) :local)
                      (setq e (attr-local r e))
                      (attr r e)))
                (attr-stmt block e returns)
                (dolist (c catches)
                  (destructuring-bind (mods types name body) c
                    (declare (ignore mods))
                    (let ((ts (mapcar (lambda (x) (note x (resolve-type x env))) types)))
                      (attr-stmt body (declare-var env c name (if (cdr ts) (reduce #'lub ts) (car ts)))
                                 returns))))
                (when finally (in finally)))))
      (:switch (attr-switch (cadr s) (caddr s) env nil nil returns))
      (t (cannot "the statement ~A" (car s))))
    env))

(defun element-type (ty)
  "the element type of an Iterable, by its type argument; Object for a raw one"
  (let ((s (super-of ty (need-class "java.lang.Iterable"))))
    (unless s (cannot "not an Iterable: ~A" (if (ct-p ty) (cls-name (ct-cls ty)) ty)))
    (if (ct-args s) (upper (car (ct-args s))) (object-type))))

;;; ---- classes --------------------------------------------------------------------------------

(defun static-env (env static) (let ((e (copy-env env))) (setf (env-static e) static) e))

(defun attr-method (c m)
  (destructuring-bind (tag mods tparams ret name params throws body line) (mth-ast m)
    (declare (ignore tag mods tparams ret name throws))
    (setq *line* line)
    (let ((env (static-env (cls-env c) (mod-p :static (mth-mods m)))))
      (setf (env-tvars env) (append (mapcar (lambda (v) (cons (tv-name v) v)) (mth-tparams m)) (env-tvars env)))
      (setf (env-method env) m)
      (loop for p in params for pt in (mth-params m)
            do (setq env (declare-var env p (third p) pt)))
      (when (and body (string= (mth-name m) "<init>")) (attr-implicit-super m body env))
      (when body (attr-stmt body env nil)))))

(defun attr-implicit-super (m body env)
  "the call of super() that a constructor with none written begins with [JLS21] 8.8.7, as M's element; an enum's is not
one the language has (8.9.2)"
  (let ((c (mth-cls m)) (first (car (cadr body))))
    (unless (or (enum-p c) (null (cls-super c))
                (and first (eq (car first) :expr) (eq (car (cadr first)) :ctor-call)))
      (let ((call (list :ctor-call :super nil nil nil *line*)))
        (attr call env)
        (setf (gethash m *el*) call)))))

(defun attr-class (c)
  "attribute the bodies of the class C"
  (complete-header c)
  (complete-members c)
  (when (cls-source c) nil)
  (let ((*file* *file*))
    (dolist (m (nth 7 (cls-ast c)))
      (case (car m)
        (:field (dolist (d (cadddr m))
                  (let ((f (gethash d *decl*)))
                    (when (third d)
                      (attr-value (third d) (static-env (cls-env c) (mod-p :static (fld-mods f))) (fld-type f))))))
        (:init (attr-stmt (caddr m) (static-env (cls-env c) (cadr m)) nil))
        (:econst (destructuring-bind (name args body line) (cdr m)
                   (declare (ignore name))
                   (setq *line* line)
                   (let* ((env (static-env (cls-env c) t))
                          (types (attr-args args env))
                          (cands (methods-of-ctor (class-type c))))
                     (multiple-value-bind (cand phase) (select-method cands args types "<init>")
                       (finish-call cand args types phase nil nil env nil :void)
                       (setf (gethash m *el*) (cand-m cand))
                       (when body (attr-anon m env (class-type c) (cand-m cand)))))))
        (:class (attr-class (gethash m *decl*)))))
    ;; every method, the default constructor among them
    (dolist (meth (cls-methods c))
      (when (mth-ast meth) (attr-method c meth)))
    (when (eq (cls-nest c) :local) nil)))
