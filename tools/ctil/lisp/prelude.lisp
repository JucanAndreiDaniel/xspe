;;;; prelude.lisp - the standard Common Lisp macros and library functions that
;;;; ctil's evaluator does not implement in C. Loaded by ctil only: a real CL
;;;; (ECL) already has all of this.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

;;; ---- string comparison with bounds ----------------------------------------
;;; (the C primitives compare whole strings; the keyword bounds are here)

(%defun string= (a b &key (start1 0) end1 (start2 0) end2)
  (if (if (eql start1 0) (if (null end1) (if (eql start2 0) (null end2) nil) nil) nil)
      (%string= a b)
      (%string= (subseq (string a) start1 end1) (subseq (string b) start2 end2))))

(%defun string-equal (a b &key (start1 0) end1 (start2 0) end2)
  (if (if (eql start1 0) (if (null end1) (if (eql start2 0) (null end2) nil) nil) nil)
      (%string-equal a b)
      (%string-equal (subseq (string a) start1 end1) (subseq (string b) start2 end2))))

;;; ---- definers -------------------------------------------------------------

(%defun %strip-doc (body)
  ;; keep declarations in front of the block body (they are ignored there)
  (if (if (stringp (car body)) (cdr body) nil)
      (cdr body)
      body))

(%defun %split-decls (body)
  (let ((decls nil))
    (tagbody
     again
       (if (if (consp (car body)) (eq (car (car body)) 'declare) nil)
           (progn (setq decls (cons (car body) decls))
                  (setq body (cdr body))
                  (go again))))
    (values (nreverse decls) body)))

(%defmacro defmacro (name lambda-list &body body)
  (multiple-value-bind (decls forms) (%split-decls (%strip-doc body))
    (list 'eval-when '(:compile-toplevel :load-toplevel :execute)
          (list* '%defmacro name lambda-list
                 (append decls (list (list* 'block name forms))))
          (list 'quote name))))

(defmacro defun (name lambda-list &body body)
  (let ((block-name (if (consp name) (car (cdr name)) name)))
    (multiple-value-bind (decls forms) (%split-decls (%strip-doc body))
      (list 'progn
            (list* '%defun name lambda-list
                   (append decls (list (list* 'block block-name forms))))
            (list 'quote name)))))

;;; ---- basic control ------------------------------------------------------------

(defmacro when (test &body body) (list 'if test (cons 'progn body)))
(defmacro unless (test &body body) (list 'if test nil (cons 'progn body)))

(defmacro cond (&rest clauses)
  (if (null clauses)
      nil
      (let ((c (car clauses)))
        (if (null (cdr c))
            (let ((g (gensym)))
              (list 'let (list (list g (car c)))
                    (list 'if g g (cons 'cond (cdr clauses)))))
            (list 'if (car c) (cons 'progn (cdr c)) (cons 'cond (cdr clauses)))))))

(defmacro and (&rest forms)
  (cond ((null forms) t)
        ((null (cdr forms)) (car forms))
        (t (list 'if (car forms) (cons 'and (cdr forms)) nil))))

(defmacro or (&rest forms)
  (cond ((null forms) nil)
        ((null (cdr forms)) (car forms))
        (t (let ((g (gensym)))
             (list 'let (list (list g (car forms)))
                   (list 'if g g (cons 'or (cdr forms))))))))

(defmacro return (&optional value) (list 'return-from nil value))

(defmacro prog1 (first &body rest)
  (let ((g (gensym)))
    `(let ((,g ,first)) ,@rest ,g)))

(defmacro prog2 (first second &body rest)
  `(progn ,first (prog1 ,second ,@rest)))

(defmacro prog (vars &body body)
  `(block nil (let ,vars (tagbody ,@body))))

(defmacro prog* (vars &body body)
  `(block nil (let* ,vars (tagbody ,@body))))

(defmacro nth-value (n form)
  `(nth ,n (multiple-value-list ,form)))

(defmacro multiple-value-setq (vars form)
  (let ((temps (mapcar (lambda (v) (declare (ignore v)) (gensym)) vars)))
    `(multiple-value-bind ,temps ,form
       ,@(mapcar (lambda (v tm) `(setq ,v ,tm)) vars temps)
       ,(car temps))))

(defmacro psetq (&rest pairs)
  (let ((binds nil) (sets nil))
    (tagbody
     again
       (when pairs
         (let ((g (gensym)))
           (setq binds (cons (list g (car (cdr pairs))) binds))
           (setq sets (cons (list 'setq (car pairs) g) sets)))
         (setq pairs (cdr (cdr pairs)))
         (go again)))
    `(let ,(nreverse binds) ,@(nreverse sets) nil)))

;; destructuring-bind binds like a macro lambda list (C: %destructure-values)
(defmacro destructuring-bind (lambda-list expression &body body)
  (let ((vars (%ll-vars lambda-list)))
    `(multiple-value-bind ,vars
         (values-list (%destructure-values ',lambda-list ,expression ',vars))
       ,@body)))

(%defun %ll-vars (ll)
  ;; every variable a (macro) lambda list binds, in binding order
  (let ((out nil))
    (labels ((walk (x)
               (cond ((null x))
                     ((symbolp x)
                      (unless (member x '(&optional &rest &body &key &aux &whole
                                          &allow-other-keys &environment))
                        (setq out (cons x out))))
                     ((consp x)
                      (let ((p x) (state nil))
                        (tagbody
                         next
                           (when (consp p)
                             (let ((e (car p)))
                               (cond ((member e '(&optional &key &aux))
                                      (setq state e))
                                     ((member e '(&rest &body &whole &environment))
                                      nil)
                                     ((eq e '&allow-other-keys))
                                     ((and (consp e) (member state '(&optional &key &aux)))
                                      (let ((v (car e)))
                                        (if (and (eq state '&key) (consp v))
                                            (walk (car (cdr v)))
                                            (walk v)))
                                      (when (cdr (cdr e)) (walk (car (cdr (cdr e))))))
                                     (t (walk e))))
                             (setq p (cdr p))
                             (go next))
                           (when (and p (symbolp p)) (walk p))))))))
      (walk ll))
    (nreverse out)))

;;; ---- setf ------------------------------------------------------------------

(%defun %place-temps (args)
  (let ((r nil))
    (tagbody
     next
       (when args
         (setq r (cons (gensym) r))
         (setq args (cdr args))
         (go next)))
    (nreverse r)))

(%defun get-setf-expansion (place &optional env)
  (declare (ignore env))
  (cond ((symbolp place)
         (let ((g (gensym "NEW")))
           (values nil nil (list g) (list 'setq place g) place)))
        ((and (consp place) (get (car place) '%setf-expander))
         (funcall (get (car place) '%setf-expander) place))
        ((and (consp place) (macro-function (car place))
              (not (fboundp (list 'setf (car place)))))
         (get-setf-expansion (macroexpand-1 place)))
        ((consp place)
         (let* ((args (cdr place))
                (temps (%place-temps args))
                (g (gensym "NEW")))
           (values temps args (list g)
                   (list* 'funcall (list 'function (list 'setf (car place))) g temps)
                   (cons (car place) temps))))
        (t (error "invalid place ~S" place))))

(defmacro define-setf-expander (name lambda-list &body body)
  `(progn (%put ',name '%setf-expander
                (lambda (%place) (destructuring-bind ,lambda-list (cdr %place) ,@body)))
          ',name))

(defmacro defsetf (name setter)
  ;; short form only: (defsetf access update)
  `(define-setf-expander ,name (&rest args)
     (let ((temps (%place-temps args)) (g (gensym "NEW")))
       (values temps args (list g)
               (append (list ',setter) temps (list g))
               (cons ',name temps)))))

(defmacro setf (&rest pairs)
  (cond ((null pairs) nil)
        ((null (cdr (cdr pairs)))
         (let ((place (car pairs)) (value (car (cdr pairs))))
           (if (symbolp place)
               (list 'setq place value)
               (multiple-value-bind (temps vals stores setter) (get-setf-expansion place)
                 (if (and (null temps) (null (cdr stores)))
                     `(let ((,(car stores) ,value)) ,setter)
                     `(let* (,@(mapcar #'list temps vals) (,(car stores) ,value))
                        ,setter))))))
        (t `(progn (setf ,(car pairs) ,(car (cdr pairs)))
                   (setf ,@(cdr (cdr pairs)))))))

(defmacro psetf (&rest pairs)
  (let ((binds nil) (sets nil))
    (tagbody
     again
       (when pairs
         (let ((g (gensym)))
           (setq binds (cons (list g (car (cdr pairs))) binds))
           (setq sets (cons (list 'setf (car pairs) g) sets)))
         (setq pairs (cdr (cdr pairs)))
         (go again)))
    `(let ,(nreverse binds) ,@(nreverse sets) nil)))

(%defun %modify (place fn-form)
  ;; fn-form is a function of the current value form -> new value form
  (multiple-value-bind (temps vals stores setter getter) (get-setf-expansion place)
    `(let* (,@(mapcar #'list temps vals)
            (,(car stores) ,(funcall fn-form getter)))
       ,setter)))

(defmacro incf (place &optional (delta 1))
  (%modify place (lambda (g) (list '+ g delta))))

(defmacro decf (place &optional (delta 1))
  (%modify place (lambda (g) (list '- g delta))))

(defmacro push (item place)
  (let ((i (gensym)))
    `(let ((,i ,item)) ,(%modify place (lambda (g) (list 'cons i g))))))

(defmacro pushnew (item place &rest keys)
  (let ((i (gensym)))
    `(let ((,i ,item)) ,(%modify place (lambda (g) (list* 'adjoin i g keys))))))

(defmacro pop (place)
  (multiple-value-bind (temps vals stores setter getter) (get-setf-expansion place)
    (let ((g (gensym)))
      `(let* (,@(mapcar #'list temps vals)
              (,g ,getter)
              (,(car stores) (cdr ,g)))
         ,setter
         (car ,g)))))

(defmacro rotatef (&rest places)
  (when (cdr places)
    (let ((g (gensym)))
      `(let ((,g ,(car places)))
         ,@(let ((r nil) (p places))
             (tagbody
              next
                (when (cdr p)
                  (setq r (cons `(setf ,(car p) ,(car (cdr p))) r))
                  (setq p (cdr p))
                  (go next)))
             (nreverse r))
         (setf ,(car (last places)) ,g)
         nil))))

(defmacro shiftf (&rest places-and-value)
  (let ((g (gensym)) (places (butlast places-and-value)))
    `(let ((,g ,(car places)))
       ,@(let ((r nil) (p places-and-value))
           (tagbody
            next
              (when (cdr p)
                (setq r (cons `(setf ,(car p) ,(car (cdr p))) r))
                (setq p (cdr p))
                (go next)))
           (nreverse r))
       ,g)))

;; ldb and getf are places of places
(define-setf-expander ldb (bytespec place)
  (multiple-value-bind (temps vals stores setter getter) (get-setf-expansion place)
    (let ((b (gensym "BYTE")) (g (gensym "NEW")))
      (values (cons b temps) (cons bytespec vals) (list g)
              `(let ((,(car stores) (dpb ,g ,b ,getter))) ,setter ,g)
              `(ldb ,b ,getter)))))

(define-setf-expander getf (place indicator &optional default)
  (multiple-value-bind (temps vals stores setter getter) (get-setf-expansion place)
    (let ((i (gensym)) (d (gensym)) (g (gensym "NEW")))
      (values (append temps (list i d)) (append vals (list indicator default)) (list g)
              `(let ((,(car stores) (%putf ,getter ,i ,g))) ,setter ,g)
              `(getf ,getter ,i ,d)))))

(define-setf-expander the (type place)
  (multiple-value-bind (temps vals stores setter getter) (get-setf-expansion place)
    (values temps vals stores
            `(let ((,(car stores) (the ,type ,(car stores)))) ,setter)
            `(the ,type ,getter))))

(%defun (setf car) (v x) (rplaca x v) v)
(%defun (setf cdr) (v x) (rplacd x v) v)
(%defun (setf first) (v x) (rplaca x v) v)
(%defun (setf rest) (v x) (rplacd x v) v)
(%defun (setf second) (v x) (rplaca (cdr x) v) v)
(%defun (setf third) (v x) (rplaca (cdr (cdr x)) v) v)
(%defun (setf fourth) (v x) (rplaca (nthcdr 3 x) v) v)
(%defun (setf fifth) (v x) (rplaca (nthcdr 4 x) v) v)
(%defun (setf sixth) (v x) (rplaca (nthcdr 5 x) v) v)
(%defun (setf seventh) (v x) (rplaca (nthcdr 6 x) v) v)
(%defun (setf eighth) (v x) (rplaca (nthcdr 7 x) v) v)
(%defun (setf ninth) (v x) (rplaca (nthcdr 8 x) v) v)
(%defun (setf tenth) (v x) (rplaca (nthcdr 9 x) v) v)
(%defun (setf nth) (v n x) (rplaca (nthcdr n x) v) v)
(%defun (setf svref) (v a i) (%set-svref a i v))
(%defun (setf char) (v s i) (%set-char s i v))
(%defun (setf schar) (v s i) (%set-char s i v))
(%defun (setf gethash) (v key table &optional default)
  (declare (ignore default))
  (%puthash key table v))
(%defun (setf get) (v sym ind &optional default)
  (declare (ignore default))
  (%put sym ind v))
(%defun (setf symbol-value) (v sym) (set sym v))
(%defun (setf symbol-function) (v sym) (%set-fdefinition sym v))
(%defun (setf fdefinition) (v name) (%set-fdefinition name v))
(%defun (setf elt) (v seq i)
  (if (listp seq) (progn (rplaca (nthcdr i seq) v) v) (%set-svref seq i v)))

;;; ---- definers: variables, constants, types ----------------------------------

(defmacro defvar (name &optional (value nil value-p) doc)
  (declare (ignore doc))
  `(progn (%mark-special ',name)
          ,@(when value-p `((unless (boundp ',name) (set ',name ,value))))
          ',name))

(defmacro defparameter (name value &optional doc)
  (declare (ignore doc))
  `(progn (%mark-special ',name) (set ',name ,value) ',name))

(defmacro defconstant (name value &optional doc)
  (declare (ignore doc))
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (unless (boundp ',name) (set ',name ,value))
     (%mark-constant ',name)
     ',name))

(defmacro deftype (name lambda-list &body body)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (%put ',name '%deftype (lambda ,(%deftype-ll lambda-list) ,@(%strip-doc body)))
     ',name))

(%defun %deftype-ll (ll)
  ;; optional parameters of deftype default to *
  (let ((state nil))
    (mapcar (lambda (x)
              (cond ((member x '(&optional &key)) (setq state x) x)
                    ((and state (symbolp x) (not (member x '(&rest &body &aux))))
                     (list x ''*))
                    (t x)))
            ll)))

(defvar *%declaims* nil)

(defmacro declaim (&rest specs)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (%declaim-specs ',specs)))

(%defun %declaim-specs (specs)
  (mapc (lambda (spec)
          (setq *%declaims* (cons spec *%declaims*))
          (case (car spec)
            ((inline) (mapc (lambda (f) (%put (%fn-name-sym f) '%inline t)) (cdr spec)))
            ((notinline) (mapc (lambda (f) (%put (%fn-name-sym f) '%inline nil)) (cdr spec)))
            ((ftype) (mapc (lambda (f) (%put (%fn-name-sym f) '%ftype (car (cdr spec))))
                           (cdr (cdr spec))))
            ((type) (mapc (lambda (v) (%put v '%type (car (cdr spec)))) (cdr (cdr spec))))
            ((special) (mapc #'%mark-special (cdr spec)))
            (t nil)))
        specs)
  nil)

(defmacro proclaim (spec) `(%declaim-specs (list ,spec)))

(defmacro in-package (name)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *package* (or (find-package ',name) (error "there is no package named ~A" ',name)))))

(defmacro defpackage (name &rest options)
  (let ((nicknames nil) (uses nil) (exports nil) (shadows nil) (imports nil))
    (dolist (o options)
      (case (car o)
        (:nicknames (setq nicknames (append nicknames (mapcar #'string (cdr o)))))
        (:use (setq uses (append uses (cdr o))))
        (:export (setq exports (append exports (mapcar #'string (cdr o)))))
        (:shadow (setq shadows (append shadows (mapcar #'string (cdr o)))))
        ;; an imported symbol is present, so it shadows an inherited one of the
        ;; same name: :shadowing-import-from is :import-from here
        ((:import-from :shadowing-import-from)
         (setq imports (append imports (list (cons (cadr o) (mapcar #'string (cddr o)))))))
        (t nil)))
    `(eval-when (:compile-toplevel :load-toplevel :execute)
       (%defpackage ,(string name) ',nicknames ',uses ',exports ',shadows ',imports))))

;;; ---- case / typecase -------------------------------------------------------------

(defmacro case (key &rest clauses)
  (let ((k (gensym)))
    `(let ((,k ,key))
       (cond ,@(mapcar (lambda (c)
                         (let ((keys (car c)))
                           (cond ((member keys '(t otherwise)) `(t ,@(cdr c)))
                                 ((listp keys)
                                  `((or ,@(mapcar (lambda (x) `(eql ,k ',x)) keys)) ,@(cdr c)))
                                 (t `((eql ,k ',keys) ,@(cdr c))))))
                       clauses)))))

(defmacro ecase (key &rest clauses)
  (let ((k (gensym)))
    `(let ((,k ,key))
       (case ,k ,@clauses
         (otherwise (error "~S fell through ECASE expression" ,k))))))

(defmacro typecase (key &rest clauses)
  (let ((k (gensym)))
    `(let ((,k ,key))
       (cond ,@(mapcar (lambda (c)
                         (if (member (car c) '(t otherwise))
                             `(t ,@(cdr c))
                             `((typep ,k ',(car c)) ,@(cdr c))))
                       clauses)))))

(defmacro etypecase (key &rest clauses)
  (let ((k (gensym)))
    `(let ((,k ,key))
       (typecase ,k ,@clauses
         (otherwise (error "~S fell through ETYPECASE expression" ,k))))))

;;; ---- iteration --------------------------------------------------------------------

(defmacro dolist ((var list &optional result) &body body)
  (let ((tail (gensym "TAIL")))
    (multiple-value-bind (decls forms) (%split-decls body)
      `(block nil
         (let ((,tail ,list))
           (tagbody
            next
              (unless (endp ,tail)
                (let ((,var (car ,tail)))
                  ,@decls
                  (tagbody ,@forms))
                (setq ,tail (cdr ,tail))
                (go next))))
         (let ((,var nil)) (declare (ignorable ,var)) ,result)))))

;; N bytes of A from B, big-endian, after V shifted left by as many bytes, cut to W bits: the form ctil's
;; lowering gives a loop gathering bytes (be_gather_rewrite, lower.c), here as that loop
(defun %be-gather (w v a b n)
  (dotimes (k n (ldb (byte w 0) v))
    (setq v (logior (ash v 8) (aref a (+ b k))))))

;; the low N bytes of V into A from B, big-endian: the form ctil's lowering gives a loop storing bytes
;; (be_scatter_rewrite, lower.c), here as that loop
(defun %be-scatter (a b n v)
  (dotimes (k n nil)
    (setf (aref a (+ b k)) (ldb (byte 8 (* 8 (- n 1 k))) v))))

(defmacro dotimes ((var count &optional result) &body body)
  (let ((n (gensym "N")))
    (multiple-value-bind (decls forms) (%split-decls body)
      ;; the counter never exceeds the count: (%below n) tells ctil's lowering
      ;; to give it the count's width (the evaluator ignores declarations);
      ;; a declaration of the body comes first and wins
      `(block nil
         (let* ((,n ,count) (,var 0))
           ,@decls
           (declare (type (%below ,n) ,var))
           (tagbody
            next
              (when (< ,var ,n)
                (tagbody ,@forms)
                (setq ,var (1+ ,var))
                (go next)))
           ,result)))))

(%defun %do-expand (specs end body par)
  (let ((binds (mapcar (lambda (s) (if (consp s) (list (car s) (car (cdr s))) (list s nil))) specs))
        (steps (let ((r nil))
                 (mapc (lambda (s)
                         (when (and (consp s) (cdr (cdr s)))
                           (setq r (cons (car s) r))
                           (setq r (cons (car (cdr (cdr s))) r))))
                       specs)
                 (nreverse r))))
    (multiple-value-bind (decls forms) (%split-decls body)
      `(block nil
         (,(if par 'let 'let*) ,binds
          ,@decls
          (tagbody
           next
             (when ,(car end) (return-from nil (progn ,@(cdr end))))
             (tagbody ,@forms)
             (,(if par 'psetq 'setq) ,@steps)
             (go next)))))))

(defmacro do (specs end &body body) (%do-expand specs end body t))
(defmacro do* (specs end &body body) (%do-expand specs end body nil))

;;; ---- loop (the common subset of ANSI LOOP) ---------------------------------------

(%defun %loop-kw-p (x name)
  (and (symbolp x) (not (null x)) (string= (symbol-name x) name)))

(%defun %loop-kw-in (x names)
  (and (symbolp x) x (member (symbol-name x) names :test #'string=)))

(defmacro loop (&rest clauses)
  (if (and clauses (every (lambda (c) (consp c)) clauses))
      `(block nil (tagbody next ,@clauses (go next)))
      (%loop-expand clauses)))

(%defun %loop-expand (clauses)
  (let ((name nil) (binds nil) (pre nil) (body nil) (steps nil) (init nil) (fin nil) (tails nil)
        (result-var nil) (result-kind nil) (into-vars nil)
        (end (gensym "END")))
    (labels ((peek () (car clauses))
             (next () (prog1 (car clauses) (setq clauses (cdr clauses))))
             (kw (n) (%loop-kw-p (peek) n))
             (bind (v val) (setq binds (append binds (list (list v val)))))
             (acc-var (kind into)
               (cond (into
                      (unless (assoc into into-vars)
                        (setq into-vars (cons (cons into kind) into-vars))
                        (bind into (if (member kind '(:sum :count)) 0 nil)))
                      into)
                     (t
                      (unless result-var
                        (setq result-var (gensym "RESULT"))
                        (setq result-kind kind)
                        (bind result-var (if (member kind '(:sum :count)) 0 nil)))
                      result-var)))
             (parse-for ()
               (let ((var (next)))
                 (when (%loop-kw-in (peek) '("OF-TYPE")) (next) (next))
                 (when (and (peek) (not (symbolp (peek))) (not (eq var nil))) nil)
                 (let ((how (next)))
                   (cond
                     ((%loop-kw-p how "IN")
                      (let ((tail (gensym "TAIL")) (by nil))
                        (bind tail (next))
                        (when (kw "BY") (next) (setq by (next)))
                        (%loop-bind-var var nil #'bind)
                        (setq pre (append pre `((when (endp ,tail) (go ,end))
                                                ,(%loop-setq-var var `(car ,tail)))))
                        (setq steps (append steps `((setq ,tail ,(if by `(funcall ,by ,tail) `(cdr ,tail))))))))
                     ((%loop-kw-p how "ON")
                      (let ((tail (gensym "TAIL")) (by nil))
                        (bind tail (next))
                        (when (kw "BY") (next) (setq by (next)))
                        (%loop-bind-var var nil #'bind)
                        (setq pre (append pre `((when (atom ,tail) (go ,end))
                                                ,(%loop-setq-var var tail))))
                        (setq steps (append steps `((setq ,tail ,(if by `(funcall ,by ,tail) `(cdr ,tail))))))))
                     ((%loop-kw-p how "ACROSS")
                      (let ((vec (gensym "VEC")) (i (gensym "I")))
                        (bind vec (next))
                        (bind i 0)
                        (%loop-bind-var var nil #'bind)
                        (setq pre (append pre `((when (>= ,i (length ,vec)) (go ,end))
                                                ,(%loop-setq-var var `(aref ,vec ,i)))))
                        (setq steps (append steps `((setq ,i (1+ ,i)))))))
                     ((%loop-kw-p how "=")
                      (let ((first (next)))
                        (if (kw "THEN")
                            (progn (next)
                                   (let ((then (next)))
                                     (%loop-bind-var var first #'bind)
                                     (setq steps (append steps (list (%loop-setq-var var then))))))
                            (progn (%loop-bind-var var nil #'bind)
                                   (setq pre (append pre (list (%loop-setq-var var first))))))))
                     ((%loop-kw-in how '("BEING"))
                      ;; being the hash-keys/hash-values of table
                      (next) ; the/each
                      (let* ((what (symbol-name (next)))
                             (tbl (progn (next) (next)))
                             (pairs (gensym "PAIRS")))
                        (bind pairs `(%hash-pairs ,tbl))
                        (%loop-bind-var var nil #'bind)
                        (setq pre (append pre `((when (endp ,pairs) (go ,end))
                                                ,(%loop-setq-var var
                                                   (if (member what '("HASH-KEY" "HASH-KEYS") :test #'string=)
                                                       `(car (car ,pairs))
                                                       `(cdr (car ,pairs)))))))
                        (setq steps (append steps `((setq ,pairs (cdr ,pairs)))))))
                     ((%loop-kw-in how '("FROM" "UPFROM" "DOWNFROM" "TO" "UPTO" "BELOW" "DOWNTO" "ABOVE" "BY"))
                      (let ((start 0) (limit nil) (limit-kind nil) (by 1)
                            (down (%loop-kw-p how "DOWNFROM")))
                        (setq clauses (cons how clauses))
                        (tagbody
                         again
                           (cond ((%loop-kw-in (peek) '("FROM" "UPFROM" "DOWNFROM"))
                                  (when (%loop-kw-p (next) "DOWNFROM") (setq down t))
                                  (setq start (next)) (go again))
                                 ((%loop-kw-in (peek) '("TO" "UPTO" "BELOW" "DOWNTO" "ABOVE"))
                                  (setq limit-kind (symbol-name (next)))
                                  (when (member limit-kind '("DOWNTO" "ABOVE") :test #'string=) (setq down t))
                                  (setq limit (next)) (go again))
                                 ((kw "BY") (next) (setq by (next)) (go again))))
                        (let ((lim (gensym "LIMIT")) (step (gensym "STEP")))
                          (bind var start)
                          (when limit (bind lim limit))
                          (bind step by)
                          (when limit
                            (setq pre (append pre
                                              `((when ,(cond ((member limit-kind '("BELOW") :test #'string=) `(>= ,var ,lim))
                                                             ((member limit-kind '("ABOVE") :test #'string=) `(<= ,var ,lim))
                                                             (down `(< ,var ,lim))
                                                             (t `(> ,var ,lim)))
                                                  (go ,end))))))
                          (setq steps (append steps `((setq ,var (,(if down '- '+) ,var ,step))))))))
                     (t (error "LOOP: unsupported FOR clause ~S" how))))))
             (parse-action ()
               ;; one selectable clause -> a form
               (let ((k (next)))
                 (cond
                   ((%loop-kw-in k '("DO" "DOING"))
                    (let ((forms nil))
                      (tagbody
                       again
                         (when (consp (peek))
                           (setq forms (cons (next) forms))
                           (go again)))
                      `(progn ,@(nreverse forms))))
                   ((%loop-kw-in k '("COLLECT" "COLLECTING" "APPEND" "APPENDING" "NCONC" "NCONCING"))
                    (let* ((x (next))
                           (into (when (kw "INTO") (next) (next)))
                           (v (acc-var :list into))
                           (kind (symbol-name k)))
                      ;; a tail pointer per list keeps accumulation linear
                      (let ((tl (or (cdr (assoc v tails))
                                    (let ((g (gensym "TAIL")))
                                      (bind g nil)
                                      (push (cons v g) tails)
                                      g)))
                            (c (gensym "CELLS")))
                        `(let ((,c ,(cond ((member kind '("COLLECT" "COLLECTING") :test #'string=) `(list ,x))
                                          ((member kind '("APPEND" "APPENDING") :test #'string=) `(copy-list ,x))
                                          (t x))))
                           (when ,c
                             (if ,v (rplacd ,tl ,c) (setq ,v ,c))
                             (setq ,tl (last ,c)))))))
                   ((%loop-kw-in k '("SUM" "SUMMING"))
                    (let* ((x (next)) (into (when (kw "INTO") (next) (next))) (v (acc-var :sum into)))
                      `(setq ,v (+ ,v ,x))))
                   ((%loop-kw-in k '("COUNT" "COUNTING"))
                    (let* ((x (next)) (into (when (kw "INTO") (next) (next))) (v (acc-var :count into)))
                      `(when ,x (setq ,v (1+ ,v)))))
                   ((%loop-kw-in k '("MAXIMIZE" "MAXIMIZING" "MINIMIZE" "MINIMIZING"))
                    (let* ((x (next)) (into (when (kw "INTO") (next) (next))) (v (acc-var :max into))
                           (g (gensym)))
                      `(let ((,g ,x))
                         (when (or (null ,v) (,(if (%loop-kw-in k '("MAXIMIZE" "MAXIMIZING")) '> '<) ,g ,v))
                           (setq ,v ,g)))))
                   ((%loop-kw-p k "RETURN")
                    `(return-from ,name ,(next)))
                   ((%loop-kw-in k '("WHEN" "IF" "UNLESS"))
                    (let* ((test (next))
                           (then (list (parse-action)))
                           (else nil))
                      (tagbody
                       again
                         (when (kw "AND") (next) (setq then (append then (list (parse-action)))) (go again)))
                      (when (kw "ELSE")
                        (next)
                        (setq else (list (parse-action)))
                        (tagbody
                         again
                           (when (kw "AND") (next) (setq else (append else (list (parse-action)))) (go again))))
                      (when (kw "END") (next))
                      (if (%loop-kw-p k "UNLESS")
                          `(if ,test (progn ,@else) (progn ,@then))
                          `(if ,test (progn ,@then) (progn ,@else)))))
                   (t (error "LOOP: unknown clause ~S" k))))))
      (when (kw "NAMED") (next) (setq name (next)))
      (tagbody
       again
         (when clauses
           (cond
             ((kw "WITH")
              (next)
              (let ((v (next)))
                (when (kw "OF-TYPE") (next) (next))
                (bind v (when (kw "=") (next) (next))))
              (when (kw "AND") (next) (setq clauses (cons 'with clauses)))
              (go again))
             ((%loop-kw-in (peek) '("FOR" "AS"))
              (next) (parse-for)
              (when (kw "AND") (next) (setq clauses (cons 'for clauses)))
              (go again))
             ((kw "REPEAT")
              (next)
              (let ((n (gensym "N")))
                (bind n (next))
                (setq pre (append pre `((when (<= ,n 0) (go ,end)) (setq ,n (1- ,n))))))
              (go again))
             ((kw "WHILE") (next) (setq body (append body `((unless ,(next) (go ,end))))) (go again))
             ((kw "UNTIL") (next) (setq body (append body `((when ,(next) (go ,end))))) (go again))
             ((kw "ALWAYS") (next) (setq result-kind :always)
              (setq body (append body `((unless ,(next) (return-from ,name nil))))) (go again))
             ((kw "NEVER") (next) (setq result-kind :always)
              (setq body (append body `((when ,(next) (return-from ,name nil))))) (go again))
             ((kw "THEREIS") (next)
              (let ((g (gensym)))
                (setq body (append body `((let ((,g ,(next))) (when ,g (return-from ,name ,g)))))))
              (go again))
             ((kw "INITIALLY") (next)
              (tagbody i2 (when (consp (peek)) (setq init (append init (list (next)))) (go i2)))
              (go again))
             ((kw "FINALLY") (next)
              (tagbody f2 (when (consp (peek)) (setq fin (append fin (list (next)))) (go f2)))
              (go again))
             (t (setq body (append body (list (parse-action)))) (go again)))))
      `(block ,name
         (let* ,binds
           (tagbody
              ,@init
            next
              ,@pre
              ,@body
              ,@steps
              (go next)
            ,end
              ,@fin
              (return-from ,name ,(cond ((eq result-kind :always) t)
                                        (result-var result-var)
                                        (t nil)))))))))

(%defun %loop-bind-var (var init bind)
  (cond ((null var))
        ((symbolp var) (funcall bind var init))
        ((consp var)
         (%loop-bind-var (car var) nil bind)
         (%loop-bind-var (cdr var) nil bind))))

(%defun %loop-setq-var (var val)
  (cond ((null var) val)
        ((symbolp var) `(setq ,var ,val))
        (t (let ((g (gensym)))
             `(let ((,g ,val))
                ,(%loop-setq-var (car var) `(car ,g))
                ,(%loop-setq-var (cdr var) `(cdr ,g)))))))

;;; ---- lists --------------------------------------------------------------------

(%defun first (x) (car x))
(%defun rest (x) (cdr x))
(%defun second (x) (car (cdr x)))
(%defun third (x) (car (cdr (cdr x))))
(%defun fourth (x) (nth 3 x))
(%defun fifth (x) (nth 4 x))
(%defun sixth (x) (nth 5 x))
(%defun seventh (x) (nth 6 x))
(%defun eighth (x) (nth 7 x))
(%defun ninth (x) (nth 8 x))
(%defun tenth (x) (nth 9 x))
(%defun caar (x) (car (car x)))
(%defun cadr (x) (car (cdr x)))
(%defun cdar (x) (cdr (car x)))
(%defun cddr (x) (cdr (cdr x)))
(%defun caddr (x) (car (cdr (cdr x))))
(%defun cdddr (x) (cdr (cdr (cdr x))))
(%defun cddddr (x) (cdr (cdr (cdr (cdr x)))))
(%defun caaar (x) (car (car (car x))))
(%defun cdaar (x) (cdr (car (car x))))
(%defun cddadr (x) (cdr (cdr (car (cdr x)))))
(%defun cadddr (x) (car (cdr (cdr (cdr x)))))
(%defun caadr (x) (car (car (cdr x))))
(%defun cddar (x) (cdr (cdr (car x))))
(%defun cdadr (x) (cdr (car (cdr x))))
(%defun cadar (x) (car (cdr (car x))))
(%defun endp (x) (if (listp x) (null x) (error "~S is not a list" x)))
(%native-eval 'endp)                    ; the evaluator runs builtin.c's C version (natives)
(%defun list-length (x) (length x))
(%defun make-list (n &key initial-element)
  (let ((r nil)) (dotimes (i n) (push initial-element r)) r))

(%defun butlast (x &optional (n 1))
  (let ((len (length x)))
    (if (<= len n) nil (subseq x 0 (- len n)))))
(%defun nbutlast (x &optional (n 1)) (butlast x n))

(%defun %test-fn (test test-not)
  (cond (test-not (lambda (a b) (not (funcall test-not a b))))
        (test test)
        (t #'eql)))

(%defun %key-fn (key) (or key #'identity))

(%defun member (item list &key key test test-not)
  (let ((tf (%test-fn test test-not)) (kf (%key-fn key)))
    (do ((l list (cdr l))) ((endp l) nil)
      (when (funcall tf item (funcall kf (car l))) (return l)))))
(%native-eval 'member)

(%defun member-if (pred list &key key)
  (let ((kf (%key-fn key)))
    (do ((l list (cdr l))) ((endp l) nil)
      (when (funcall pred (funcall kf (car l))) (return l)))))

(%defun assoc (item alist &key key test test-not)
  (let ((tf (%test-fn test test-not)) (kf (%key-fn key)))
    (dolist (p alist nil)
      (when (and p (funcall tf item (funcall kf (car p)))) (return p)))))
(%native-eval 'assoc)

(%defun assoc-if (pred alist &key key)
  (let ((kf (%key-fn key)))
    (dolist (p alist nil)
      (when (and p (funcall pred (funcall kf (car p)))) (return p)))))

(%defun rassoc (item alist &key key test test-not)
  (let ((tf (%test-fn test test-not)) (kf (%key-fn key)))
    (dolist (p alist nil)
      (when (and p (funcall tf item (funcall kf (cdr p)))) (return p)))))

(%defun acons (k v alist) (cons (cons k v) alist))
(%defun pairlis (keys vals &optional alist)
  (append (mapcar #'cons keys vals) alist))

(%defun getf (plist indicator &optional default)
  (do ((p plist (cddr p))) ((endp p) default)
    (when (eq (car p) indicator) (return (cadr p)))))
(%native-eval 'getf)

(%defun %putf (plist indicator value)
  (do ((p plist (cddr p))) ((endp p) (list* indicator value plist))
    (when (eq (car p) indicator) (rplaca (cdr p) value) (return plist))))

(%defun adjoin (item list &key key test test-not)
  (if (member (funcall (%key-fn key) item) list :key key :test test :test-not test-not)
      list
      (cons item list)))

(%defun union (a b &key key test test-not)
  (let ((r b))
    (dolist (x a r)
      (unless (member (funcall (%key-fn key) x) b :key key :test test :test-not test-not)
        (push x r)))))

(%defun intersection (a b &key key test test-not)
  (let ((r nil))
    (dolist (x a (nreverse r))
      (when (member (funcall (%key-fn key) x) b :key key :test test :test-not test-not)
        (push x r)))))

(%defun set-difference (a b &key key test test-not)
  (let ((r nil))
    (dolist (x a (nreverse r))
      (unless (member (funcall (%key-fn key) x) b :key key :test test :test-not test-not)
        (push x r)))))

(%defun subsetp (a b &key key test test-not)
  (every (lambda (x) (member (funcall (%key-fn key) x) b :key key :test test :test-not test-not)) a))

(%defun tree-equal (a b &key test)
  (cond ((and (consp a) (consp b))
         (and (tree-equal (car a) (car b) :test test) (tree-equal (cdr a) (cdr b) :test test)))
        ((or (consp a) (consp b)) nil)
        (t (funcall (or test #'eql) a b))))

(%defun subst (new old tree &key test)
  (cond ((funcall (or test #'eql) old tree) new)
        ((consp tree) (cons (subst new old (car tree) :test test) (subst new old (cdr tree) :test test)))
        (t tree)))

(%defun sublis (alist tree &key test)
  (let ((p (assoc tree alist :test test)))
    (cond (p (cdr p))
          ((consp tree) (cons (sublis alist (car tree) :test test) (sublis alist (cdr tree) :test test)))
          (t tree))))

;;; ---- mapping ----------------------------------------------------------------------

(%defun %any-endp (lists) (some #'endp lists))

(%defun mapcar (fn list &rest more)
  (if (null more)
      (let ((r nil)) (dolist (x list (nreverse r)) (push (funcall fn x) r)))
      (let ((lists (cons list more)) (r nil))
        (loop (when (%any-endp lists) (return (nreverse r)))
              (push (apply fn (%cars lists)) r)
              (setq lists (%cdrs lists))))))

(%defun %cars (lists) (let ((r nil)) (dolist (l lists (nreverse r)) (push (car l) r))))
(%defun %cdrs (lists) (let ((r nil)) (dolist (l lists (nreverse r)) (push (cdr l) r))))

(%defun mapc (fn list &rest more)
  (if (null more)
      (dolist (x list list) (funcall fn x))
      (let ((lists (cons list more)))
        (loop (when (%any-endp lists) (return list))
              (apply fn (%cars lists))
              (setq lists (%cdrs lists))))))

(%defun mapcan (fn list &rest more)
  (apply #'nconc (apply #'mapcar fn list more)))

(%defun maplist (fn list &rest more)
  (let ((lists (cons list more)) (r nil))
    (loop (when (%any-endp lists) (return (nreverse r)))
          (push (apply fn lists) r)
          (setq lists (%cdrs lists)))))

(%defun mapl (fn list &rest more)
  (let ((lists (cons list more)))
    (loop (when (%any-endp lists) (return list))
          (apply fn lists)
          (setq lists (%cdrs lists)))))

(%defun mapcon (fn list &rest more)
  (apply #'nconc (apply #'maplist fn list more)))

(%defun maphash (fn table)
  (dolist (p (%hash-pairs table) nil) (funcall fn (car p) (cdr p))))

;;; ---- sequences ----------------------------------------------------------------------

(%defun %seq-list (seq) (if (listp seq) seq (%seq-to-list seq)))

(%defun %list-as (proto list)
  (cond ((listp proto) list)
        ((stringp proto) (%chars-to-string list))
        (t (%list-to-vector list))))

(%defun %subrange (seq start end)
  (let ((l (%seq-list seq)))
    (if (or (/= start 0) end) (subseq l start end) l)))

(%defun every (pred seq &rest more)
  (if more
      (let ((lists (mapcar #'%seq-list (cons seq more))))
        (loop (when (%any-endp lists) (return t))
              (unless (apply pred (%cars lists)) (return nil))
              (setq lists (%cdrs lists))))
      (dolist (x (%seq-list seq) t) (unless (funcall pred x) (return nil)))))

(%defun some (pred seq &rest more)
  (if more
      (let ((lists (mapcar #'%seq-list (cons seq more))))
        (loop (when (%any-endp lists) (return nil))
              (let ((v (apply pred (%cars lists)))) (when v (return v)))
              (setq lists (%cdrs lists))))
      (dolist (x (%seq-list seq) nil) (let ((v (funcall pred x))) (when v (return v))))))

(%defun notany (pred seq &rest more) (not (apply #'some pred seq more)))
(%defun notevery (pred seq &rest more) (not (apply #'every pred seq more)))

(%defun find-if (pred seq &key key (start 0) end from-end)
  (let ((l (%subrange seq start end)) (kf (%key-fn key)))
    (when from-end (setq l (reverse l)))
    (dolist (x l nil) (when (funcall pred (funcall kf x)) (return x)))))
(%native-eval 'find-if)

(%defun find-if-not (pred seq &rest keys)
  (apply #'find-if (lambda (x) (not (funcall pred x))) seq keys))

(%defun find (item seq &key key test test-not (start 0) end from-end)
  (let ((tf (%test-fn test test-not)))
    (find-if (lambda (x) (funcall tf item x)) seq :key key :start start :end end :from-end from-end)))

(%defun position-if (pred seq &key key (start 0) end from-end)
  (let ((l (%subrange seq start end)) (kf (%key-fn key)) (i start) (r nil))
    (dolist (x l r)
      (when (funcall pred (funcall kf x))
        (setq r i)
        (unless from-end (return r)))
      (setq i (1+ i)))))

(%defun position-if-not (pred seq &rest keys)
  (apply #'position-if (lambda (x) (not (funcall pred x))) seq keys))

(%defun position (item seq &key key test test-not (start 0) end from-end)
  (let ((tf (%test-fn test test-not)))
    (position-if (lambda (x) (funcall tf item x)) seq :key key :start start :end end :from-end from-end)))

(%defun count-if-not (pred seq &rest keys)
  (apply #'count-if (lambda (x) (not (funcall pred x))) seq keys))

(%defun make-string (n &key initial-element element-type)
  (declare (ignore element-type))
  (%make-string n initial-element))

(%defun count-if (pred seq &key key (start 0) end)
  (let ((n 0) (kf (%key-fn key)))
    (dolist (x (%subrange seq start end) n) (when (funcall pred (funcall kf x)) (incf n)))))

(%defun count (item seq &key key test test-not (start 0) end)
  (let ((tf (%test-fn test test-not)))
    (count-if (lambda (x) (funcall tf item x)) seq :key key :start start :end end)))

(%defun remove-if (pred seq &key key count from-end)
  (declare (ignore from-end))
  (let ((r nil) (kf (%key-fn key)) (n 0))
    (dolist (x (%seq-list seq))
      (if (and (funcall pred (funcall kf x)) (or (null count) (< n count)))
          (incf n)
          (push x r)))
    (%list-as seq (nreverse r))))

(%defun remove-if-not (pred seq &rest keys)
  (apply #'remove-if (lambda (x) (not (funcall pred x))) seq keys))

(%defun remove (item seq &key key test test-not count from-end)
  (let ((tf (%test-fn test test-not)))
    (remove-if (lambda (x) (funcall tf item x)) seq :key key :count count :from-end from-end)))

(%defun delete (item seq &rest keys) (apply #'remove item seq keys))
(%defun delete-if (pred seq &rest keys) (apply #'remove-if pred seq keys))
(%defun delete-if-not (pred seq &rest keys) (apply #'remove-if-not pred seq keys))

(%defun remove-duplicates (seq &key key test test-not from-end)
  (let ((tf (%test-fn test test-not)) (kf (%key-fn key)) (r nil)
        (l (%seq-list seq)))
    (if from-end
        (dolist (x l)
          (unless (member (funcall kf x) r :key kf :test tf) (push x r)))
        (do ((p l (cdr p))) ((endp p))
          (unless (member (funcall kf (car p)) (cdr p) :key kf :test tf) (push (car p) r))))
    (%list-as seq (nreverse r))))

(%defun delete-duplicates (seq &rest keys) (apply #'remove-duplicates seq keys))

(%defun substitute (new old seq &key key test test-not)
  (let ((tf (%test-fn test test-not)) (kf (%key-fn key)))
    (%list-as seq (mapcar (lambda (x) (if (funcall tf old (funcall kf x)) new x)) (%seq-list seq)))))

(%defun substitute-if (new pred seq &key key)
  (let ((kf (%key-fn key)))
    (%list-as seq (mapcar (lambda (x) (if (funcall pred (funcall kf x)) new x)) (%seq-list seq)))))

(%defun reduce (fn seq &key key from-end (start 0) end (initial-value nil iv-p))
  (let ((l (mapcar (%key-fn key) (%subrange seq start end))))
    (when from-end (setq l (reverse l)))
    (let ((acc (cond (iv-p initial-value)
                     ((null l) (return-from reduce (funcall fn)))
                     (t (pop l)))))
      (dolist (x l acc)
        (setq acc (if from-end (funcall fn x acc) (funcall fn acc x)))))))

(%defun sort (seq pred &key key) (%list-as seq (%sort (%seq-list seq) pred key)))
(%defun stable-sort (seq pred &key key) (sort seq pred :key key))

(%defun map (result-type fn seq &rest more)
  (let ((r (apply #'mapcar fn (%seq-list seq) (mapcar #'%seq-list more))))
    (cond ((null result-type) nil)
          ((member result-type '(list cons)) r)
          ((member result-type '(string simple-string)) (%chars-to-string r))
          (t (%list-to-vector r)))))

(%defun concatenate (result-type &rest seqs)
  (cond ((member result-type '(string simple-string base-string))
         (apply #'%string-concat (mapcar (lambda (s) (if (stringp s) s (%chars-to-string (%seq-list s)))) seqs)))
        ((member result-type '(list cons)) (apply #'append (mapcar #'%seq-list seqs)))
        (t (%list-to-vector (apply #'append (mapcar #'%seq-list seqs))))))

(%defun search (needle haystack &key test (start2 0))
  (let ((n (length needle)) (h (length haystack)) (tf (or test #'eql)))
    (do ((i start2 (1+ i))) ((> (+ i n) h) nil)
      (when (every tf (%seq-list needle) (%seq-list (subseq haystack i (+ i n))))
        (return i)))))

(%defun mismatch (a b &key test)
  (let ((la (%seq-list a)) (lb (%seq-list b)) (i 0) (tf (or test #'eql)))
    (loop (cond ((and (endp la) (endp lb)) (return nil))
                ((or (endp la) (endp lb)) (return i))
                ((not (funcall tf (car la) (car lb))) (return i)))
          (setq la (cdr la) lb (cdr lb) i (1+ i)))))

(%defun fill (seq item &key (start 0) end)
  (let ((e (or end (length seq))))
    (do ((i start (1+ i))) ((>= i e) seq)
      (setf (elt seq i) item))))

(%defun replace (dst src &key (start1 0) end1 (start2 0) end2)
  (let* ((e1 (or end1 (length dst))) (e2 (or end2 (length src)))
         (n (min (- e1 start1) (- e2 start2))))
    (dotimes (i n dst)
      (setf (elt dst (+ start1 i)) (elt src (+ start2 i))))))

(%defun copy-seq (seq) (if (listp seq) (copy-list seq) (subseq seq 0)))

;;; ---- arrays --------------------------------------------------------------------------

(%defun make-array (dims &key element-type (initial-element nil ie-p) initial-contents
                          adjustable fill-pointer)
  (declare (ignore adjustable fill-pointer))
  (let ((n (if (consp dims) (if (cdr dims) (error "multidimensional arrays are not supported") (car dims)) dims)))
    (cond ((member element-type '(character base-char standard-char))
           (let ((s (make-string n)))
             (when ie-p (fill s initial-element))
             (when initial-contents (replace s initial-contents))
             s))
          (t
           (let ((v (%make-vector n (cond (ie-p initial-element)
                                          ((and (consp element-type)
                                                (member (car element-type) '(unsigned-byte signed-byte integer mod)))
                                           0)
                                          ((member element-type '(fixnum bit integer single-float double-float)) 
                                           (case element-type (single-float 0.0) (double-float 0.0d0) (t 0)))
                                          (t (if (and element-type (%deftype-int-p element-type)) 0 nil))))))
             (when initial-contents (replace v initial-contents))
             v)))))

(%defun %deftype-int-p (type)
  (let ((e (%expand-type type)))
    (and (consp e) (member (car e) '(unsigned-byte signed-byte integer mod)))))

(%defun aref (a &rest subs) (svref a (car subs)))
(%defun (setf aref) (v a &rest subs) (%set-svref a (car subs) v))
(%defun row-major-aref (a i) (svref a i))
(%defun array-dimension (a n) (declare (ignore n)) (length a))
(%defun array-dimensions (a) (list (length a)))
(%defun array-total-size (a) (length a))
(%defun arrayp (a) (vectorp a))

;;; ---- strings ------------------------------------------------------------------------------

(%defun string-trim (bag s)
  (string-left-trim bag (string-right-trim bag s)))
(%defun string-left-trim (bag s)
  (let ((s (string s)) (i 0))
    (loop (when (or (>= i (length s)) (not (find (char s i) bag))) (return (subseq s i)))
          (incf i))))
(%defun string-right-trim (bag s)
  (let* ((s (string s)) (i (length s)))
    (loop (when (or (<= i 0) (not (find (char s (1- i)) bag))) (return (subseq s 0 i)))
          (decf i))))
(%defun string/= (a b) (not (string= a b)))
(%defun string> (a b) (string< b a))
(%defun string-capitalize (s)
  (let ((r (string-downcase s)) (start t))
    (dotimes (i (length r) r)
      (let ((c (char r i)))
        (if (alphanumericp c)
            (progn (when start (setf (char r i) (char-upcase c))) (setq start nil))
            (setq start t))))))
(%defun parse-integer (s &key (radix 10) (start 0) end junk-allowed)
  (%parse-integer s radix start end junk-allowed))
(%defun digit-char (weight &optional (radix 10))
  (when (< weight radix) (char "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ" weight)))
(%defun char/= (a b) (not (char= a b)))
(%defun char> (a b) (char< b a))
(%defun char<= (a b) (not (char< b a)))
(%defun char>= (a b) (not (char< a b)))
(%defun char-equal (a b) (char= (char-upcase a) (char-upcase b)))

(defmacro with-output-to-string ((var &optional string) &body body)
  (declare (ignore string))
  `(let ((,var (make-string-output-stream)))
     ,@body
     (get-output-stream-string ,var)))

(%defun read-sequence (seq stream &key (start 0) end) (%read-sequence seq stream start end))
(%defun write-sequence (seq stream &key (start 0) end) (%write-sequence seq stream start end))

(defmacro with-open-file ((var path &key (direction :input) element-type if-exists
                                (if-does-not-exist nil idne-p))
                          &body body)
  (declare (ignore if-exists))
  `(let ((,var (%open ,path ,(eq direction :output) ',element-type
                      ,(and idne-p (null if-does-not-exist)))))
     (unwind-protect (progn ,@body) (close ,var))))

;;; ---- numbers -------------------------------------------------------------------------------

(%defun signum (x) (cond ((plusp x) (if (floatp x) (float 1 x) 1)) ((minusp x) (if (floatp x) (float -1 x) -1)) (t x)))
(%defun gcd (&rest ns)
  (let ((g 0))
    (dolist (n ns g)
      (let ((a (abs g)) (b (abs n)))
        (loop (when (zerop b) (return)) (psetq a b b (mod a b)))
        (setq g a)))))
(%defun lcm (&rest ns)
  (let ((l 1)) (dolist (n ns l) (setq l (/ (abs (* l n)) (gcd l n))))))
(%defun isqrt (n)
  ;; Newton's iteration from 2^ceil(len/2) >= sqrt(n): it falls monotonically
  ;; to floor(sqrt(n)) in about log2(len) steps (from n it took len/2)
  (if (< n 2) n
      (let* ((x (ash 1 (ceiling (integer-length n) 2))) (y (floor (+ x (floor n x)) 2)))
        (loop (when (>= y x) (return x))
              (setq x y y (floor (+ x (floor n x)) 2))))))
(%defun ldb-test (bytespec n) (/= 0 (ldb bytespec n)))
(%defun mask-field (bytespec n) (logand n (ash (1- (ash 1 (byte-size bytespec))) (byte-position bytespec))))
(%defun deposit-field (new bytespec n)
  (let ((m (ash (1- (ash 1 (byte-size bytespec))) (byte-position bytespec))))
    (logior (logand n (lognot m)) (logand new m))))
(%defun logandc1 (a b) (logand (lognot a) b))
(%defun logandc2 (a b) (logand a (lognot b)))
(%defun logorc1 (a b) (logior (lognot a) b))
(%defun logorc2 (a b) (logior a (lognot b)))
(%defun lognand (a b) (lognot (logand a b)))
(%defun lognor (a b) (lognot (logior a b)))
(%defun logeqv (a b) (lognot (logxor a b)))
(%defun logtest (a b) (/= 0 (logand a b)))
(%defun ffloor (x &optional (d 1)) (multiple-value-bind (q r) (floor x d) (values (float q x) r)))
(%defun ftruncate (x &optional (d 1)) (multiple-value-bind (q r) (truncate x d) (values (float q x) r)))

;;; ---- types ----------------------------------------------------------------------------------

(%defun %expand-type (type)
  ;; expand deftype'd names until a standard type remains
  (let ((name (if (consp type) (car type) type)))
    (if (and (symbolp name) (get name '%deftype))
        (%expand-type (apply (get name '%deftype) (if (consp type) (cdr type) nil)))
        type)))

(%defun %int-range-ok (x lo hi)
  (and (or (eq lo '*) (>= x (if (consp lo) (1+ (car lo)) lo)))
       (or (eq hi '*) (<= x (if (consp hi) (1- (car hi)) hi)))))

(%defun typep (x type &optional env)
  (declare (ignore env))
  (let* ((type (%expand-type type))
         (head (if (consp type) (car type) type))
         (args (if (consp type) (cdr type) nil)))
    (case head
      ((t) t)
      ((nil) nil)
      ((null) (null x))
      ((symbol) (symbolp x))
      ((keyword) (keywordp x))
      ((boolean) (or (eq x t) (eq x nil)))
      ((list) (listp x))
      ((cons) (consp x))
      ((atom) (atom x))
      ((number real) (numberp x))
      ((integer)
       (and (integerp x) (%int-range-ok x (if args (car args) '*) (if (cdr args) (cadr args) '*))))
      ((fixnum) (and (integerp x) (<= (- (ash 1 62)) x (1- (ash 1 62)))))
      ((bit) (and (integerp x) (<= 0 x 1)))
      ((unsigned-byte)
       (and (integerp x) (>= x 0) (or (null args) (eq (car args) '*) (< x (ash 1 (car args))))))
      ((signed-byte)
       (and (integerp x) (or (null args) (eq (car args) '*)
                             (<= (- (ash 1 (1- (car args)))) x (1- (ash 1 (1- (car args))))))))
      ((mod) (and (integerp x) (<= 0 x) (< x (car args))))
      ((float) (floatp x))
      ((single-float short-float) (eq (%kind x) :single-float))
      ((double-float long-float) (eq (%kind x) :double-float))
      ((string simple-string base-string) (stringp x))
      ((character base-char standard-char) (characterp x))
      ((function compiled-function) (functionp x))
      ((vector simple-vector array simple-array) (vectorp x))
      ((sequence) (or (listp x) (vectorp x)))
      ((hash-table) (hash-table-p x))
      ((or) (some (lambda (ty) (typep x ty)) args))
      ((and) (every (lambda (ty) (typep x ty)) args))
      ((not) (not (typep x (car args))))
      ((member) (member x args))
      ((eql) (eql x (car args)))
      ((satisfies) (funcall (car args) x))
      (otherwise
       (if (and (symbolp head) (get head '%struct-slots))
           (%struct-typep x head)
           (error "TYPEP: unknown type ~S" type))))))

(%defun type-of (x)
  (case (%kind x)
    (:null 'null) (:cons 'cons) (:symbol (if (keywordp x) 'keyword 'symbol))
    (:integer 'integer) (:single-float 'single-float) (:double-float 'double-float)
    (:string 'string) (:character 'character) (:function 'function) (:vector 'simple-vector)
    (:hash-table 'hash-table) (:struct (%struct-type x)) (t t)))

(%defun subtypep (a b) (values (equal (%expand-type a) (%expand-type b)) t))

(%defun coerce (x type)
  (let ((type (%expand-type type)))
    (cond ((and (eq type 'function) (consp x) (eq (car x) 'lambda)) (eval (list 'function x)))
          ((and (eq type 'function) (symbolp x)) (symbol-function x))
          ((typep x type) x)
          ((member type '(list cons)) (%seq-list x))
          ((member type '(string simple-string)) (%chars-to-string (%seq-list x)))
          ((member type '(vector simple-vector)) (%list-to-vector (%seq-list x)))
          ((member type '(single-float short-float)) (float x 1.0))
          ((member type '(double-float long-float)) (float x 1.0d0))
          ((eq type 'float) (float x))
          ((eq type 'character) (char (string x) 0))
          (t (error "cannot coerce ~S to ~S" x type)))))

(defmacro check-type (place type &optional string)
  (declare (ignore string))
  `(unless (typep ,place ',type)
     (error "The value of ~S is ~S, which is not of type ~S" ',place ,place ',type)))

(defmacro assert (test &optional places string &rest args)
  (declare (ignore places))
  `(unless ,test
     ,(if string
          `(error ,string ,@args)
          `(error "The assertion ~S failed." ',test))))

;;; ---- defstruct ------------------------------------------------------------------------------

(%defun %struct-all-slots (name)
  ;; slots of the struct, those of included structs first
  (when name
    (append (%struct-all-slots (get name '%struct-include))
            (get name '%struct-own-slots))))

(defmacro defstruct (name-and-options &rest slot-descs)
  (let* ((name (if (consp name-and-options) (car name-and-options) name-and-options))
         (options (if (consp name-and-options) (cdr name-and-options) nil))
         (sname (symbol-name name))
         (conc (concatenate 'string sname "-"))
         (constructors nil) (default-ctor t)
         (predicate (intern (concatenate 'string sname "-P")))
         (copier (intern (concatenate 'string "COPY-" sname)))
         (include nil))
    (dolist (o options)
      (let ((k (if (consp o) (car o) o)) (args (if (consp o) (cdr o) nil)))
        (case k
          (:conc-name (setq conc (if (and args (car args)) (string (car args)) "")))
          (:constructor
           (cond ((null args))
                 ((null (car args)) (setq default-ctor nil))
                 (t (setq default-ctor nil)
                    (push (cons (car args) (cdr args)) constructors))))
          (:predicate (setq predicate (car args)))
          (:copier (setq copier (car args)))
          (:include (setq include (car args)))
          (t nil))))
    (when (stringp (car slot-descs)) (pop slot-descs))
    (let* ((own (mapcar (lambda (s)
                          (if (consp s)
                              (list (car s) (cadr s) (getf (cddr s) :type t) (getf (cddr s) :read-only))
                              (list s nil t nil)))
                        slot-descs))
           (all (append (%struct-all-slots include) own))
           (ctors (append (when default-ctor
                            (list (list (intern (concatenate 'string "MAKE-" sname)))))
                          constructors)))
      `(progn
         (eval-when (:compile-toplevel :load-toplevel :execute)
           (%put ',name '%struct-include ',include)
           (%put ',name '%struct-own-slots ',own)
           (%put ',name '%struct-slots ',all)
           (%put ',name '%struct-conc ,conc))
         ,@(mapcar (lambda (c)
                     (let ((cname (car c)))
                       (if (cdr c)
                           ;; BOA constructor: (:constructor name (args...))
                           (let* ((ll (cadr c)) (vars (%ll-vars ll)))
                             `(defun ,cname ,ll
                                (%make-struct ',name
                                              ,@(mapcar (lambda (s) (if (member (car s) vars) (car s) (cadr s)))
                                                        all))))
                           `(defun ,cname (&key ,@(mapcar (lambda (s) (list (car s) (cadr s))) all))
                              (%make-struct ',name ,@(mapcar #'car all))))))
                   ctors)
         ,@(let ((i 0) (r nil))
             (dolist (s all (nreverse r))
               (let ((acc (intern (concatenate 'string conc (symbol-name (car s))))))
                 (push `(declaim (inline ,acc (setf ,acc))) r)
                 (push `(defun ,acc (obj) (declare (type ,name obj))
                          (the ,(third s) (%struct-ref obj ',name ,i)))
                       r)
                 (unless (fourth s)
                   (push `(defun (setf ,acc) (value obj) (declare (type ,name obj))
                            (%struct-set obj ',name ,i (the ,(third s) value)))
                         r)))
               (setq i (1+ i))))
         ,@(when predicate `((defun ,predicate (obj) (%struct-typep obj ',name))))
         ,@(when copier `((defun ,copier (obj) (%copy-struct obj))))
         ',name))))

;;; ---- misc ----------------------------------------------------------------------------

(defmacro ignore-errors (&body body) `(progn ,@body))

(%defun complement (fn) (lambda (&rest args) (not (apply fn args))))
(%defun constantly (v) (lambda (&rest args) (declare (ignore args)) v))

;;; ---- hash tables ------------------------------------------------------------------------

(%defun make-hash-table (&key (test 'eql) size rehash-size rehash-threshold)
  (declare (ignore size rehash-size rehash-threshold))
  (%make-hash-table
   (cond ((symbolp test) test)
         ((eq test #'eq) 'eq)
         ((eq test #'equal) 'equal)
         ((eq test #'equalp) 'equalp)
         (t 'eql))))

;;; ---- time ----------------------------------------------------------------------------------
;;; GET-INTERNAL-REAL-TIME (a primitive, tools/ctil/src/sat.c) counts microseconds of a
;;; monotonic clock: for build-time reports (proof and synthesis times), never for results

(defconstant internal-time-units-per-second 1000000)
