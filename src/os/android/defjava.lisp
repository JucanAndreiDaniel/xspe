;;;; defjava.lisp - the short forms of src/os/android/java: a class as one form, and the Java shapes of its bodies
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; tools/dexpar writes each class as one JAVA-CLASS. It says once what its members share, and its
;;;; expansion is the DEFJAVA-CLASS, DEFJAVA-FIELD, DEFJAVA and DEFJAVA-TODO forms of dex.lisp:
;;;;
;;;;   (java-class "Lp/C;" (:super "Lp/S;" :access (:public) :source "p/C.java")
;;;;     (:field "count" "I" (:private))
;;;;     (:method "add" "(I)V" (n) (:public) BODY...)
;;;;     (:todo "open" "(Ljava/lang/String;)J" (path) (:public :native)))
;;;;
;;;; A member is also said by one of the shapes of JAVA-MEMBERS (a getter, a setter, a run of constants, ...), each
;;;; the long member it names. A file says its imported classes once, (java-imports ("p/" "C" ...) ...), and writes
;;;; "Lp/C;" as "~C;" in every descriptor and signature. tools/dexpar/emit.lisp writes these short forms.
;;;;
;;;; In a body dex-* is one Dalvik instruction [DEX039] and java-* is a shape javac or d8 makes several of; :self is
;;;; the class's own descriptor. java-field, java-set-field, java-sget and java-sput take a field's type, and
;;;; java-self and java-static a method's signature and invoke instruction, from the class's own members. A name that starts with % (and the blocks break, continue and method) is no Java
;;;; name, so an expansion cannot catch a variable of the program. The test android_java_short expands classes of
;;;; the sources and compares them with their long forms.

(in-package :os.android)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun java-type (desc)
    "The kind of value a type descriptor [DEXFMT] names."
    (case (char desc 0)
      (#\V :void) (#\Z :jboolean) (#\B :jbyte) (#\C :jchar) (#\S :jshort) (#\I :jint) (#\J :jlong)
      (#\F :jfloat) (#\D :jdouble) (#\[ :jarray)
      (t (cond ((string= desc "Ljava/lang/String;") :jstring)
               ((string= desc "Ljava/lang/Class;") :jclass)
               (t :jobject)))))

  (defun java-sig-descs (sig)
    "The type descriptors of a method descriptor's parameters, and after them its return type's."
    (let ((i 1) (n (length sig)) (out nil))
      (loop while (< i n) do
        (if (char= (char sig i) #\))
            (setq i (+ i 1))
            (let ((j i))
              (loop while (char= (char sig j) #\[) do (setq j (+ j 1)))
              (when (char= (char sig j) #\L) (setq j (position #\; sig :start j)))
              (push (subseq sig i (+ j 1)) out)
              (setq i (+ j 1)))))
      (nreverse out)))

  (defun java-sig-types (sig)
    "The kinds of a method descriptor's parameters, and after them its return type's."
    (mapcar #'java-type (java-sig-descs sig)))

  (defun java-stub-args (types)
    "a0, a1, ... for each of TYPES but the last, a method's return type."
    (let ((i -1))
      (mapcar (lambda (k) (declare (ignore k)) (setq i (+ i 1)) (intern (format nil "A~D" i) :os.android))
              (butlast types))))

  (defun java-op (op desc)
    "OP (dex-iget, dex-aput, ...) with the suffix the instruction has for a value of type DESC."
    (case (char desc 0)
      (#\I op) (#\F op)
      (t (intern (concatenate 'string (symbol-name op)
                              (case (char desc 0)
                                (#\Z "-BOOLEAN") (#\B "-BYTE") (#\C "-CHAR") (#\S "-SHORT")
                                (#\J "-WIDE") (#\D "-WIDE") (t "-OBJECT")))
                 :os.android))))

  (defparameter *java-imports* nil "The import list of the file being expanded, as JAVA-IMPORTS had it.")
  (defparameter *java-names* (list :none nil nil)
    "The import list whose tables were made last, its table of names, and what JAVA-NAME gave each string.")

  (defun java-names-table (imports)
    "IMPORTS, a list of (PACKAGE-PREFIX NAME...), as (IMPORTS TABLE CACHE): TABLE is simple name to descriptor."
    (unless (eq (car *java-names*) imports)
      (let ((table (make-hash-table :test 'equal)))
        (dolist (group imports)
          (dolist (name (cdr group))
            (setf (gethash name table) (concatenate 'string "L" (car group) name ";"))))
        (setq *java-names* (list imports table (make-hash-table :test 'equal)))))
    *java-names*)

  (defun java-name (string imports)
    "STRING with each ~Name; of an imported class as its descriptor."
    (if (null imports)
        string
        (destructuring-bind (table cache) (cdr (java-names-table imports))
          (or (gethash string cache)
              (let ((start (position #\~ string)) (from 0) (parts nil))
                (loop while start do
                  (let* ((end (position #\; string :start start))
                         (full (and end (gethash (subseq string (+ start 1) end) table))))
                    (when full
                      (push (subseq string from start) parts)
                      (push full parts)
                      (setq from (+ end 1)))
                    (setq start (position #\~ string :start (+ start 1)))))
                (setf (gethash string cache)
                      (if parts
                          (apply #'concatenate 'string (nreverse (cons (subseq string from) parts)))
                          string)))))))

  (defun java-names (x imports)
    "X with JAVA-NAME of every string in it."
    (cond ((stringp x) (java-name x imports))
          ((consp x) (mapcar (lambda (e) (java-names e imports)) x))
          (t x)))

  (defun java-fields-of (members)
    "(NAME TYPE) of each :field of MEMBERS."
    (let ((out nil))
      (dolist (m members (nreverse out))
        (when (eq (car m) :field) (push (list (cadr m) (caddr m)) out)))))

  (defun java-methods-of (members)
    "(NAME TYPE ACCESS) of each method of MEMBERS but the bridges, which the short forms never mean."
    (let ((out nil))
      (dolist (m members (nreverse out))
        (unless (or (eq (car m) :field) (member :bridge (nth 4 m)))
          (push (list (cadr m) (caddr m) (nth 4 m)) out)))))

  (defun java-type-of (fields name)
    (let ((f (assoc name fields :test #'string=)))
      (unless f (error "java-class: no field ~A" name))
      (cadr f)))

  (defun java-method-of (methods name)
    (let ((m (assoc name methods :test #'string=)))
      (unless m (error "java-class: no method ~A" name))
      (when (assoc name (cdr (member m methods)) :test #'string=) (error "java-class: two methods ~A" name))
      m))

  (defun java-resolve (x fields methods)
    "X with the short field and own-method forms given the types of FIELDS and the signatures of METHODS."
    (cond
      ((atom x) x)
      (t
       (let ((args (mapcar (lambda (e) (java-resolve e fields methods)) (cdr x))))
         (case (car x)
           (java-field (if (cdr args) (cons 'java-field args)
                           (list 'java-field (car args) (java-type-of fields (car args)))))
           (java-set-field (if (cddr args) (cons 'java-set-field args)
                               (list 'java-set-field (car args) (java-type-of fields (car args)) (cadr args))))
           (java-sget (let ((type (java-type-of fields (car args))))
                        (list (java-op 'dex-sget type) :self (car args) type)))
           (java-sput (let ((type (java-type-of fields (car args))))
                        (list (java-op 'dex-sput type) :self (car args) type (cadr args))))
           (java-self (destructuring-bind (name object &rest more) args
                        (let ((m (java-method-of methods name)))
                          (list* (if (or (string= name "<init>") (member :private (caddr m)))
                                     'dex-invoke-direct 'dex-invoke-virtual)
                                 object :self name (cadr m) more))))
           (java-static (let ((m (java-method-of methods (car args))))
                          (list* 'dex-invoke-static :self (car args) (cadr m) (cdr args))))
           (t (cons (java-resolve (car x) fields methods) args)))))))

  (defun java-accessor (name type args access body)
    (list* :method name type args access body))

  (defun java-members (desc super members imports)
    "MEMBERS of the class DESC, a subclass of SUPER, with each shape as the :field, :method or :todo members it says:
  (:const NAME VALUE) (:consts (NAME VALUE)...)  public static final int constants; :sconsts, Strings
  (:fields TYPE ACCESS NAME...)                  fields of one type and access
  (:enums NAME...)                               an enum's constants
  (:enum-methods)                                an enum's values and valueOf
  (:get NAME FIELD [ACCESS])                     the getter of FIELD; ACCESS is public unless given
  (:set NAME FIELD ARG [ACCESS])                 the setter of FIELD
  (:super-init TYPE ARGS [ACCESS])               the constructor that only calls SUPER's of the same TYPE
  (:delegate NAME TYPE ARGS FIELD [ACCESS])      NAME called on FIELD's object; :delegate-i, an interface's
  (:stub NAME TYPE [ACCESS])                     a :todo whose arguments are a0, a1, ...
  (:bridge NAME TYPE TO [ACCESS])                the bridge of TYPE that calls this class's NAME of the type TO, its
                                                 arguments a0, a1, ... cast; :bridge-i, an interface's"
    (let ((fields (java-fields-of (java-plain-fields desc members))) (out nil))
      (dolist (m members (nreverse out))
        (case (car m)
          ((:field :const :consts :sconsts :fields :enums)
           (dolist (f (java-plain-fields desc (list m))) (push f out)))
          (:enum-methods
           (let ((array (concatenate 'string "[" desc)))
             (push `(:method "values" ,(concatenate 'string "()" array) () (:public :static) :form
                      (dex-check-cast ,array
                        (dex-invoke-virtual (dex-sget-object :self "$VALUES" ,array) ,array "clone"
                                            "()Ljava/lang/Object;")))
                   out)
             (push `(:method "valueOf" ,(concatenate 'string "(Ljava/lang/String;)" desc) (name) (:public :static)
                      :form
                      (dex-check-cast :self
                        (dex-invoke-static "Ljava/lang/Enum;" "valueOf"
                                           "(Ljava/lang/Class;Ljava/lang/String;)Ljava/lang/Enum;"
                                           (dex-const-class :self) name)))
                   out)))
          (:get
           (destructuring-bind (name field &optional (access '(:public))) (cdr m)
             (push (java-accessor name (concatenate 'string "()" (java-type-of fields field)) nil access
                                  `((java-return (java-field ,field))))
                   out)))
          (:set
           (destructuring-bind (name field arg &optional (access '(:public))) (cdr m)
             (push (java-accessor name (concatenate 'string "(" (java-type-of fields field) ")V") (list arg) access
                                  `((java-set-field ,field ,arg)))
                   out)))
          (:super-init
           (destructuring-bind (type args &optional (access '(:public :constructor))) (cdr m)
             (push (java-accessor "<init>" type args access
                                  `((dex-invoke-direct this ,super "<init>" ,type ,@args)))
                   out)))
          ((:delegate :delegate-i)
           (destructuring-bind (name type args field &optional (access '(:public))) (cdr m)
             (let* ((class (java-type-of fields field))
                    (call `(,(if (eq (car m) :delegate) 'dex-invoke-virtual 'dex-invoke-interface)
                            (java-field ,field) ,class ,name ,type ,@args)))
               (push (java-accessor name type args access
                                    (list (if (char= (char type (- (length type) 1)) #\V)
                                              call
                                              `(java-return ,call))))
                     out))))
          (:stub
           (destructuring-bind (name type &optional access) (cdr m)
             (push (list :todo name type (java-stub-args (java-sig-descs (java-name type imports))) access) out)))
          ((:bridge :bridge-i)
           (destructuring-bind (name type to &optional (access '(:public :bridge :synthetic))) (cdr m)
             (let* ((from (java-sig-descs (java-name type imports)))
                    (args (java-stub-args from))
                    (call `(,(if (eq (car m) :bridge) 'dex-invoke-virtual 'dex-invoke-interface) this :self ,name ,to
                            ,@(mapcar (lambda (a d as) (if (string= d as) a `(dex-check-cast ,as ,a)))
                                      args from (java-sig-descs (java-name to imports))))))
               (push (java-accessor name type args access
                                    (list (if (string= (car (last from)) "V") call `(java-return ,call))))
                     out))))
          (t (push m out))))))

  (defun java-plain-fields (desc members)
    "The :field members that the field shapes among MEMBERS, of the class DESC, say."
    (let ((out nil))
      (dolist (m members (nreverse out))
        (case (car m)
          (:field (push m out))
          (:const (push `(:field ,(cadr m) "I" (:public :static :final) ,(caddr m)) out))
          ((:consts :sconsts)
           (dolist (c (cdr m))
             (push `(:field ,(car c) ,(if (eq (car m) :consts) "I" "Ljava/lang/String;") (:public :static :final)
                            ,(cadr c))
                   out)))
          (:fields
           (destructuring-bind (type access &rest names) (cdr m)
             (dolist (n names) (push `(:field ,n ,type ,@(when access (list access))) out))))
          (:enums
           (dolist (n (cdr m)) (push `(:field ,n ,desc (:public :static :final :enum)) out)))))))

  (defun java-source (desc)
    "The source file of the class DESC: its outermost class's."
    (concatenate 'string
                 (subseq desc 1 (or (position #\$ desc) (- (length desc) 1)))
                 ".java"))

  (defun java-progn (forms)
    (if (and forms (null (cdr forms))) (car forms) `(progn ,@forms)))

  (defun java-long (x self)
    "X with each java-* shape expanded and :self as SELF. A binding's name is not an operator."
    (cond ((eq x :self) self)
          ((atom x) x)
          ((member (car x) '(let let* dex-try-with))
           (list* (car x)
                  (mapcar (lambda (b) (cons (car b) (java-long (cdr b) self))) (cadr x))
                  (java-long (cddr x) self)))
          ((and (symbolp (car x)) (get (car x) 'java-shape)) (java-long (macroexpand-1 x) self))
          (t (let ((out nil))
               (dolist (e x (nreverse out)) (push (java-long e self) out))))))

  (defun java-member (desc member context)
    "A member of the class DESC as its long form; its body stays short, in a JAVA-BODY with CONTEXT."
    (destructuring-bind (kind name type &rest rest) member
      (let ((name (java-name name (car context)))
            (type (java-name type (car context))))
        (if (eq kind :field)
            `(defjava-field ,desc ,name ,type :type ,(java-type type)
               ,@(when rest `(:access ,(car rest)))
               ,@(when (cdr rest) `(:value ,(java-names (cadr rest) (car context)))))
            (destructuring-bind (args access &rest body) rest
              (let ((kinds (java-sig-types type)))
                `(,(ecase kind (:method 'defjava) (:todo 'defjava-todo)) ,desc ,name ,type
                  :ret ,(car (last kinds)) :args ,(mapcar #'list args kinds)
                  ,@(when access `(:access ,access))
                  ,@(unless (or (eq kind :todo) (member :abstract access))
                      `((java-body ,desc ,context ,@body))))))))))

  (defun java-class-forms (desc options members imports)
    "The expansion of JAVA-CLASS."
    (let* ((desc (java-name desc imports))
           (options (java-names options imports))
           (members (java-members desc (getf options :super) members imports))
           (context (list imports members)))   ; a body's own to take apart: most are never expanded
      (when (eq (getf options :source) t)
        (setf (getf options :source) (java-source desc)))
      `(progn (defjava-class ,desc ,@options)
              ,@(mapcar (lambda (m) (java-member desc m context)) members)))))

(defmacro java-imports (&rest groups)
  "The classes this file writes as ~Name; a group is (PACKAGE-PREFIX NAME...)."
  `(eval-when (:compile-toplevel :load-toplevel :execute) (setq *java-imports* ',groups)))

(defmacro java-class (desc options &rest members)
  "The class DESC: OPTIONS are DEFJAVA-CLASS's; :source t is the file of the outermost class. A member is (:field NAME TYPE [ACCESS [VALUE]]), (:method NAME TYPE ARGS ACCESS BODY...), (:todo
NAME TYPE ARGS ACCESS), a native method or one the sources only call, or a shape of JAVA-MEMBERS. The kinds of the
arguments and of the result are the type's. An :abstract method has no body; a body that starts with :form is one
form, not the statements of the block METHOD."
  (java-class-forms desc options members *java-imports*))

(defmacro java-body (desc context &rest body)
  "A method's body in the class DESC, in its long form. CONTEXT is the class's imports and members."
  (destructuring-bind (imports members) context
    (let ((body (java-resolve (java-names body imports)
                              (java-names (java-fields-of members) imports)
                              (java-names (java-methods-of members) imports))))
      (if (eq (car body) :form)
          (java-long (subst desc :self (cadr body)) desc)
          `(block method ,@(java-long (subst desc :self body) desc))))))

(defmacro defjava-shape (name args &body body)
  "NAME a macro that JAVA-LONG expands."
  `(progn (eval-when (:compile-toplevel :load-toplevel :execute) (setf (get ',name 'java-shape) t))
          (defmacro ,name ,args ,@body)))

(defjava-shape java-return (&rest value)
  "Return from the method."
  `(return-from method ,@value))

(defjava-shape java-field (name type)
  "The field NAME of this."
  `(,(java-op 'dex-iget type) this :self ,name ,type))

(defjava-shape java-set-field (name type value)
  `(,(java-op 'dex-iput type) this :self ,name ,type ,value))

(defjava-shape java-new (class sig &rest args)
  "A new CLASS, made by its constructor SIG."
  `(let ((%new (dex-new-instance ,class)))
     (dex-invoke-direct %new ,class "<init>" ,sig ,@args)
     %new))

(defjava-shape java-array (type &rest elements)
  "A new array of TYPE that holds ELEMENTS: an initializer's, or variable arguments."
  (let ((i -1) (op (java-op 'dex-aput (subseq type 1))))
    `(let ((%array (dex-new-array ,type ,(length elements))))
       ,@(mapcar (lambda (e) (setq i (+ i 1)) `(,op %array ,i ,e)) elements)
       %array)))

(defjava-shape java-string (&rest parts)
  "PARTS joined by a StringBuilder. A part is (TYPE VALUE), TYPE as append takes it, or a constant string."
  `(let ((%builder (dex-new-instance "Ljava/lang/StringBuilder;")))
     (dex-invoke-direct %builder "Ljava/lang/StringBuilder;" "<init>" "()V")
     ,@(mapcar (lambda (p)
                 (destructuring-bind (type value)
                     (if (stringp p) `("Ljava/lang/String;" (dex-const-string ,p)) p)
                   `(dex-invoke-virtual %builder "Ljava/lang/StringBuilder;" "append"
                                        ,(concatenate 'string "(" type ")Ljava/lang/StringBuilder;") ,value)))
               parts)
     (dex-invoke-virtual %builder "Ljava/lang/StringBuilder;" "toString" "()Ljava/lang/String;")))

(defjava-shape java-instance (var type value)
  "True when VALUE is an instance of TYPE; VAR is then VALUE."
  `(let ((%object ,value))
     (and (dex-if-nez (dex-instance-of %object ,type))
          (progn (setq ,var (dex-check-cast ,type %object)) t))))

(defjava-shape java-loop ((test &rest update) &rest body)
  "Java's while and for: BODY, a continue's block, then UPDATE, while TEST holds; the block BREAK ends it."
  `(block break
     (loop (unless ,test (return-from break))
           (block continue ,(java-progn body))
           ,@update)))

(defjava-shape java-for-each ((var type value &key as (by 'dex-invoke-interface)) &rest body)
  "BODY for each element VAR of VALUE: an array, or what its class TYPE gives an iterator of by the call BY, each
element cast to the class AS (none: Object)."
  (if (char= (char type 0) #\[)
      `(let ((%array ,value) (%i 0) (,var 0))
         (block break
           (loop (unless (dex-if-lt %i (dex-array-length %array)) (return-from break))
                 (setq ,var (,(java-op 'dex-aget (subseq type 1)) %array %i))
                 (block continue ,(java-progn body))
                 (setq %i (dex-add-int %i 1)))))
      `(let ((%iterator (,by ,value ,type "iterator" "()Ljava/util/Iterator;")) (,var 0))
         (block break
           (loop (unless (dex-if-nez (dex-invoke-interface %iterator "Ljava/util/Iterator;" "hasNext" "()Z"))
                   (return-from break))
                 (setq ,var ,(let ((next '(dex-invoke-interface %iterator "Ljava/util/Iterator;" "next"
                                                                "()Ljava/lang/Object;")))
                               (if as `(dex-check-cast ,as ,next) next)))
                 (block continue ,(java-progn body)))))))
