;;;; emit.lisp - a class's forms made short (src/os/android/defjava.lisp) and printed
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A form is a list of forms and atoms; an atom is its Lisp text, a string ("x", "\"I\"", ":public", "12"), so that
;;;; nothing depends on a reader or a printer of symbols. SHORTEN-CLASS says each repeated shape of a class once: the
;;;; shape is written only where it expands to exactly what stood there. IMPORTS finds the classes a file names, and
;;;; PRINT-FORM lays a form out.

(in-package :dexpar)

(defun q (s)
  "S as the text of a Lisp string."
  (with-output-to-string (o)
    (write-char #\" o)
    (dotimes (i (length s))
      (let ((c (char s i)))
        (when (or (char= c #\") (char= c #\\)) (write-char #\\ o))
        (write-char c o)))
    (write-char #\" o)))

(defun unq (text)
  "The characters inside the Lisp string TEXT (with no escape in it)."
  (subseq text 1 (- (length text) 1)))

(defun L (&rest xs) (copy-list xs))

;;; ---- layout -------------------------------------------------------------------------------

(defconstant +width+ 110)

;; the arguments of a form that stay on its first line, before a body printed one form a line
(defparameter *head*
  (let ((h (make-hash-table :test 'equal)))
    (dolist (e '(("java-class" . 1) (":method" . 4) ("let" . 1) ("let*" . 1) ("block" . 1) ("when" . 1)
                 ("unless" . 1) ("if" . 1) ("java-loop" . 1) ("java-for-each" . 1) ("loop" . 0) ("progn" . 0)
                 ("tagbody" . 0) ("and" . 0) ("or" . 0) ("dex-try" . 0) ("dex-try-with" . 1) ("unwind-protect" . 0)
                 (":catch" . 2) (":finally" . 0) ("java-imports" . 0))
               h)
      (setf (gethash (car e) h) (cdr e)))))

(defun flat-length (x)
  "The columns X takes on one line."
  (cond ((stringp x) (length x))
        ((null x) 2)
        (t (let ((n 1)) (dolist (e x n) (setq n (+ n 1 (flat-length e))))))))

(defun write-flat (x o)
  (if (stringp x)
      (write-string x o)
      (let ((first t))
        (write-char #\( o)
        (dolist (e x)
          (if first (setq first nil) (write-char #\Space o))
          (write-flat e o))
        (write-char #\) o))))

(defstruct layout (out (make-string-output-stream)) (column 0))

(defun put (p s)
  (write-string s (layout-out p))
  (incf (layout-column p) (length s)))

(defun put-line (p indent)
  (write-char #\Newline (layout-out p))
  (dotimes (i indent) (write-char #\Space (layout-out p)))
  (setf (layout-column p) indent))

(defun item-width (items)
  "The columns the first of ITEMS needs: a keyword's with its value's."
  (let ((x (car items)) (next (cadr items)))
    (if (and (stringp x) (plusp (length x)) (char= (char x 0) #\:) (cdr items)
             (not (and (stringp next) (plusp (length next)) (char= (char next 0) #\:))))
        (+ (length x) 1 (flat-length next))
        (flat-length x))))

(defun layout-form (x p)
  "X at the end of P: on one line if it fits, a body's forms one a line, and other arguments as many as fit."
  (let ((at (layout-column p)))
    (cond ((or (stringp x) (null x) (<= (+ (flat-length x) at) +width+))
           (write-flat x (layout-out p))
           (incf (layout-column p) (flat-length x)))
          ((not (stringp (car x)))
           (put p "(")
           (let ((first t))
             (dolist (e x)
               (if first (setq first nil) (put-line p (+ at 1)))
               (layout-form e p)))
           (put p ")"))
          (t
           (put p "(")
           (put p (car x))
           (let ((head (gethash (car x) *head*)) (i 0))
             (do ((rest (cdr x) (cdr rest))) ((null rest))
               (incf i)
               (let ((e (car rest)))
                 (cond ((and head (> i head)) (put-line p (+ at 2)))
                       ((or (<= (+ (layout-column p) 1 (item-width rest)) +width+)
                            (and head (not (string= (car x) ":method")))
                            (and (null (cdr rest)) (consp e) (<= (- (layout-column p) at) 24)))
                        (put p " "))
                       (t (put-line p (+ at (if head 4 2)))))
                 (layout-form e p))))
           (put p ")")))))

(defun form-text (x)
  (let ((p (make-layout)))
    (layout-form x p)
    (get-output-stream-string (layout-out p))))

;;; ---- descriptors --------------------------------------------------------------------------

(defun sig-params (sig)
  "The parameter descriptors of the method descriptor SIG."
  (let ((i 1) (out nil))
    (loop
      (when (char= (char sig i) #\)) (return (nreverse out)))
      (let ((j i))
        (loop while (char= (char sig j) #\[) do (incf j))
        (when (char= (char sig j) #\L) (setq j (position #\; sig :start j)))
        (push (subseq sig i (+ j 1)) out)
        (setq i (+ j 1))))))

(defun slot-suffix (desc)
  "The suffix of an iget, sget, aget, ... of a value of type DESC [DEX039]."
  (case (char desc 0)
    (#\Z "-boolean") (#\B "-byte") (#\C "-char") (#\S "-short") ((#\J #\D) "-wide") ((#\L #\[) "-object") (t "")))

;;; ---- the shapes ---------------------------------------------------------------------------

(defun assoc-s (name alist) (assoc name alist :test #'string=))

(defstruct view desc options members fields methods super)

(defun bridge-p (m) (and (not (equal (car m) ":field")) (member ":bridge" (nth 4 m) :test #'equal)))

(defun bridge-method (name sig to access call owner &optional cast)
  "The method NAME of the descriptor SIG that casts its arguments and does CALL, an instruction, of OWNER's NAME of the
descriptor TO; CAST: the result too (all quoted)."
  (let* ((i -1)
         (args (mapcar (lambda (p) (declare (ignore p)) (format nil "a~D" (incf i))) (sig-params (unq sig))))
         (form (list* call "this" owner name to
                      (mapcar (lambda (a from as) (if (string= from as) a (L "dex-check-cast" (q as) a)))
                              args (sig-params (unq sig)) (sig-params (unq to)))))
         (ret (subseq sig (1+ (position #\) sig)) (1- (length sig)))))
    (L ":method" name sig args access
       (cond ((string= ret "V") form)
             (cast (L "java-return" (L "dex-check-cast" (q ret) form)))
             (t (L "java-return" form))))))

(defun make-class-of (form)
  (destructuring-bind (desc options &rest members) (cdr form)
    (let ((fields nil) (methods nil) (seen (make-hash-table :test 'equal)) (super nil))
      (dolist (m members)
        (if (equal (car m) ":field")
            (push (cons (cadr m) (caddr m)) fields)
            ;; the short forms never mean a bridge
            (unless (bridge-p m) (incf (gethash (cadr m) seen 0)))))
      (dolist (m members)
        (when (and (not (equal (car m) ":field")) (not (bridge-p m)) (= (gethash (cadr m) seen) 1))
          (push (list (cadr m) (caddr m) (nth 4 m)) methods)))
      (do ((o options (cddr o))) ((null o))
        (when (equal (car o) ":super") (setq super (cadr o))))
      (make-view :desc desc :options options :members members :fields (nreverse fields)
                :methods methods :super super))))

(defun field-is (c name type)
  (let ((f (assoc-s name (view-fields c))))
    (and f (equal (cdr f) type))))

(defun short-body (c x)
  "X with the type or signature of the class C's own members left out."
  (if (atom x)
      x
      (let ((x (mapcar (lambda (e) (short-body c e)) x)))
        (if (not (stringp (car x))) x (short-use c x (car x) (length x))))))

(defun short-use (c x h n)
  (cond ((and (string= h "java-field") (= n 3) (field-is c (cadr x) (caddr x))) (L h (cadr x)))
        ((and (string= h "java-set-field") (= n 4) (field-is c (cadr x) (caddr x))) (L h (cadr x) (cadddr x)))
        ((and (> n 3) (equal (cadr x) ":self") (field-is c (caddr x) (cadddr x))
              (or (and (= n 4) (string= h (concatenate 'string "dex-sget" (slot-suffix (unq (cadddr x))))))
                  (and (= n 5) (string= h (concatenate 'string "dex-sput" (slot-suffix (unq (cadddr x))))))))
         (list* (if (= n 4) "java-sget" "java-sput") (caddr x) (cddddr x)))
        ((and (member h '("dex-invoke-virtual" "dex-invoke-direct") :test #'string=) (>= n 5)
              (equal (caddr x) ":self"))
         (let ((m (assoc-s (cadddr x) (view-methods c))))
           (if (and m (equal (cadr m) (nth 4 x))
                    (string= h (if (or (equal (cadddr x) (q "<init>")) (member ":private" (caddr m) :test #'equal))
                                   "dex-invoke-direct" "dex-invoke-virtual")))
               (list* "java-self" (cadddr x) (cadr x) (nthcdr 5 x))
               x)))
        ((and (string= h "dex-invoke-static") (>= n 4) (equal (cadr x) ":self"))
         (let ((m (assoc-s (caddr x) (view-methods c))))
           (if (and m (equal (cadr m) (cadddr x))) (list* "java-static" (caddr x) (cddddr x)) x)))
        (t x)))

(defun short-member (c m)
  "The shortest shape that says the member M of the class C."
  (cond
    ((equal (car m) ":field")
     (if (and (= (length m) 5) (equal (nth 3 m) '(":public" ":static" ":final")) (equal (caddr m) (q "I")))
         (L ":const" (cadr m) (nth 4 m))
         m))
    ((equal (car m) ":todo")
     (destructuring-bind (head name sig args access) m
       (declare (ignore head))
       (let ((i -1))
         (if (and (= (length args) (length (sig-params (unq sig))))
                  (every (lambda (a) (incf i) (string= a (format nil "a~D" i))) args))
             (list* ":stub" name sig (if access (L access) nil))
             m))))
    ((bridge-p m)
     (destructuring-bind (name sig args access body) (cdr m)
       (declare (ignore args))
       (let* ((call (if (equal (car body) "java-return") (cadr body) body))
              (head (cdr (assoc-s (car call) '(("dex-invoke-virtual" . ":bridge")
                                               ("dex-invoke-interface" . ":bridge-i"))))))
         (if (and head (equal m (bridge-method name sig (nth 4 call) access (car call) ":self")))
             (list* head name sig (nth 4 call)
                    (if (equal access '(":public" ":bridge" ":synthetic")) nil (L access)))
             m))))
    (t
     (destructuring-bind (head name sig args access &rest body) m
       (declare (ignore head))
       (or (and body (null (cdr body)) (consp (car body)) (short-method c name sig args access (car body)))
           (append (subseq m 0 5) (mapcar (lambda (e) (short-body c e)) body)))))))

(defun short-method (c name sig args access b)
  "The shape of the method whose body is the one form B, or NIL."
  (let* ((h (car b))
         (tail (if (equal access '(":public")) nil (L access)))
         (value (and (equal h "java-return") (= (length b) 2) (cadr b))))
    (cond
      ((and (consp value) (equal (car value) "java-field") (null args) (= (length value) 3)
            (field-is c (cadr value) (caddr value)) (equal sig (q (concatenate 'string "()" (unq (caddr value))))))
       (list* ":get" name (cadr value) tail))
      ((and (equal h "java-set-field") (= (length args) 1) (= (length b) 4) (equal (cadddr b) (car args))
            (field-is c (cadr b) (caddr b)) (equal sig (q (format nil "(~A)V" (unq (caddr b))))))
       (list* ":set" name (cadr b) (car args) tail))
      ((and (equal name (q "<init>")) (equal h "dex-invoke-direct") (equal (cadr b) "this")
            (equal (caddr b) (view-super c)) (equal (cadddr b) name) (equal (nth 4 b) sig) (equal (nthcdr 5 b) args))
       (list* ":super-init" sig args (if (equal access '(":public" ":constructor")) nil (L access))))
      (t
       (let ((call (or value b)))
         (when (and (consp call) (member (car call) '("dex-invoke-virtual" "dex-invoke-interface") :test #'equal)
                    (consp (cadr call)) (equal (car (cadr call)) "java-field") (= (length (cadr call)) 3))
           (let ((field (cadr (cadr call))) (type (caddr (cadr call))))
             (when (and (field-is c field type) (equal type (caddr call)) (equal (cadddr call) name)
                        (equal (nth 4 call) sig) (equal (nthcdr 5 call) args)
                        (eq (null value) (equal (subseq sig (- (length sig) 3)) ")V\"")))
               (list* (if (equal (car call) "dex-invoke-virtual") ":delegate" ":delegate-i")
                      name sig args field tail)))))))))

(defun enum-statics (desc)
  "The members values and valueOf of the enum DESC (its quoted descriptor), as javac has them [JLS21] 8.9.3."
  (let ((array (q (concatenate 'string "[" (unq desc)))))
    (L (L ":method" (q "values") (q (concatenate 'string "()[" (unq desc))) nil (L ":public" ":static") ":form"
          (L "dex-check-cast" array
             (L "dex-invoke-virtual" (L "dex-sget-object" ":self" (q "$VALUES") array) array (q "clone")
                (q "()Ljava/lang/Object;"))))
       (L ":method" (q "valueOf") (q (concatenate 'string "(Ljava/lang/String;)" (unq desc))) (L "name")
          (L ":public" ":static") ":form"
          (L "dex-check-cast" ":self"
             (L "dex-invoke-static" (q "Ljava/lang/Enum;") (q "valueOf")
                (q "(Ljava/lang/Class;Ljava/lang/String;)Ljava/lang/Enum;") (L "dex-const-class" ":self") "name"))))))

(defun group-key (m desc)
  (cond ((equal (car m) ":const") :consts)
        ((not (equal (car m) ":field")) nil)
        ((and (= (length m) 5) (equal (caddr m) (q "Ljava/lang/String;"))
              (equal (cadddr m) '(":public" ":static" ":final")) (stringp (nth 4 m))
              (char= (char (nth 4 m) 0) #\"))
         :sconsts)
        ((and (= (length m) 4) (equal (caddr m) desc) (equal (cadddr m) '(":public" ":static" ":final" ":enum")))
         :enums)
        ((= (length m) 4) (list (caddr m) (cadddr m)))
        (t nil)))

(defun group-members (members desc)
  "Runs of constants, of an enum's constants and of fields of one type and access, each as one member."
  (let ((out nil) (rest members))
    (loop
      (unless rest (return (nreverse out)))
      (let* ((k (group-key (car rest) desc)) (run (list (car rest))))
        (setq rest (cdr rest))
        (when k
          (loop while (and rest (equal (group-key (car rest) desc) k)) do (push (pop rest) run)))
        (setq run (nreverse run))
        (cond ((eq k :enums) (push (cons ":enums" (mapcar #'cadr run)) out))
              ((null (cdr run)) (push (car run) out))
              ((eq k :consts) (push (cons ":consts" (mapcar #'cdr run)) out))
              ((eq k :sconsts) (push (cons ":sconsts" (mapcar (lambda (m) (L (cadr m) (nth 4 m))) run)) out))
              (t (push (list* ":fields" (caddr (car run)) (cadddr (car run)) (mapcar #'cadr run)) out)))))))

(defun source-of (desc)
  "The file of the outermost class of DESC (a quoted descriptor), quoted."
  (let* ((d (unq desc))
         (end (or (position #\$ d) (- (length d) 1))))
    (q (concatenate 'string (subseq d 1 end) ".java"))))

(defun shorten-class (form)
  "The java-class FORM in the short forms."
  (let* ((c (make-class-of form))
         (desc (view-desc c))
         (members (view-members c))
         (statics (enum-statics desc))
         (options (copy-list (view-options c))))
    (do ((m members (cdr m))) ((null (cdr m)))
      (when (and (equal (car m) (car statics)) (equal (cadr m) (cadr statics)))
        (setq members (append (butlast members (length m)) (L (L ":enum-methods")) (cddr m)))
        (return)))
    (do ((o options (cddr o))) ((null o))
      (when (and (equal (car o) ":source") (equal (cadr o) (source-of desc)))
        (setf (second o) "t")))
    (list* "java-class" desc options
           (group-members (mapcar (lambda (m) (if (equal (car m) ":enum-methods") m (short-member c m))) members)
                          desc))))

;;; ---- the imports --------------------------------------------------------------------------

(defun name-char-p (c) (or (alphanumericp c) (char= c #\_) (char= c #\$)))

(defun descriptor-at (s i)
  "When a class descriptor with a package begins at I in S: (values its end, the end of its package)."
  (when (char= (char s i) #\L)
    (let ((j (+ i 1)) (slash nil) (start (+ i 1)) (n (length s)))
      (loop
        (cond ((>= j n) (return nil))
              ((name-char-p (char s j)) (incf j))
              ((and (char= (char s j) #\/) (> j start)) (setq slash (+ j 1)) (incf j) (setq start j))
              ((and (char= (char s j) #\;) (> j start) slash) (return (values (+ j 1) slash)))
              (t (return nil)))))))

(defun map-atoms (f x)
  (cond ((stringp x) (funcall f x))
        (t (mapcar (lambda (e) (map-atoms f e)) x))))

(defun count-descriptors (s uses)
  (when (and (plusp (length s)) (char= (char s 0) #\"))
    (let ((i 0))
      (loop while (< i (length s)) do
        (multiple-value-bind (end package) (descriptor-at s i)
          (if end
              (progn (incf (gethash (cons (subseq s package (- end 1)) (subseq s (+ i 1) package)) uses 0))
                     (setq i end))
              (incf i)))))))

(defun list< (a b)
  "The pairs (NAME . PACKAGE) in order."
  (or (string< (car a) (car b)) (and (string= (car a) (car b)) (string< (cdr a) (cdr b)))))

(defun file-imports (classes)
  "(values the java-imports form of the file of CLASSES, a table of the descriptor each imported one is written as)."
  (let ((uses (make-hash-table :test 'equal)) (keys nil) (best (make-hash-table :test 'equal)))
    (labels ((walk (x) (if (stringp x) (count-descriptors x uses) (dolist (e x) (walk e)))))
      (walk classes))
    (maphash (lambda (k v) (declare (ignore v)) (push k keys)) uses)
    (dolist (k (sort keys #'list<))
      (let* ((name (car k)) (package (cdr k)) (n (gethash k uses)) (old (gethash name best)))
        ;; an import costs its quoted name once; each use saves the package and the L for the ~
        (when (and (> (* n (length package)) (+ (length name) 3)) (or (null old) (> n (cdr old))))
          (setf (gethash name best) (cons package n)))))
    (let ((packages (make-hash-table :test 'equal)) (order nil) (table (make-hash-table :test 'equal)))
      (maphash (lambda (name v)
                 (let ((p (car v)))
                   (unless (gethash p packages) (push p order))
                   (push name (gethash p packages))
                   (setf (gethash (concatenate 'string "L" p name ";") table) (concatenate 'string "~" name ";"))))
               best)
      (values (cons "java-imports"
                    (mapcar (lambda (p) (cons (q p) (mapcar #'q (sort (gethash p packages) #'string<))))
                            (sort order #'string<)))
              table))))

(defun rename-atom (s table)
  (if (not (and (plusp (length s)) (char= (char s 0) #\") (find #\; s)))
      s
      (with-output-to-string (o)
        (let ((i 0))
          (loop while (< i (length s)) do
            (multiple-value-bind (end package) (descriptor-at s i)
              (declare (ignore package))
              (if end
                  (let ((d (subseq s i end)))
                    (write-string (gethash d table d) o)
                    (setq i end))
                  (progn (write-char (char s i) o) (incf i)))))))))

(defun lib-text (header classes)
  "The file of CLASSES (java-class forms in the long form), after its HEADER lines."
  (let ((short (mapcar #'shorten-class classes)))
    (multiple-value-bind (imports table) (file-imports short)
      (with-output-to-string (o)
        (write-string header o)
        (format o "~%(in-package :os.android)~%")
        (when (cdr imports) (format o "~%~A" (form-text imports)))
        (dolist (c short)
          (format o "~%~A" (form-text (map-atoms (lambda (s) (rename-atom s table)) c))))
        (terpri o)))))
