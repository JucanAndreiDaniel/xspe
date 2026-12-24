;;;; main.lisp - the generator's run: parse, enter, attribute, lower and write each library's file
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The settings (ctil --set NAME=VALUE): src, the sources' directory; files, a file that names each .java under
;;;; it, one path a line (in any order: they are sorted); out, the directory the files are written to; source, what
;;;; the headers say the sources are; and form=long, which writes each method without the shapes, for a comparison.

(in-package :dexpar)

(defun setting (name)
  #+ctil (cl::%setting name)
  #-ctil (cdr (assoc name (symbol-value (intern "*SETTINGS*" :dexpar)) :test #'string=)))

(defun need-setting (name)
  (or (setting name) (error "dexpar: the setting ~A is not given (--set ~A=...)" name name)))

(defun read-lines (path)
  (with-open-file (s path)
    (let ((out nil))
      (loop (let ((l (read-line s nil nil)))
              (unless l (return (nreverse out)))
              (when (plusp (length l)) (push l out)))))))

(defun header (library source)
  (format nil ";;;; ~A.lisp - Java classes of ~A, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ~A [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.
" library library source))

(defun long-text (head classes)
  (with-output-to-string (o)
    (write-string head o)
    (format o "~%(in-package :os.android)~%")
    (dolist (c classes)
      (format o "~%~A" (form-text c)))
    (terpri o)))

(defun source-classes (c out)
  "C and the classes in it, pushed on OUT in the order of the text"
  (push c out)
  (labels ((walk (x)
             (when (consp x)
               (let ((inner (or (gethash x *anon*)
                                (and (member (car x) '(:class :localclass)) (gethash x *decl*)))))
                 (cond ((and (cls-p inner) (not (eq inner c))) (setq out (source-classes inner out)))
                       (t (do ((r x (cdr r))) ((not (consp r))) (walk (car r)))))))))
    (walk (nth 7 (cls-ast c))))
  out)

(defun load-jdk ()
  (dolist (u *jdk*)
    (destructuring-bind (pkg text) u
      (let ((*file* (concatenate 'string "jdk.lisp:" pkg)))
        (enter-unit (parse-string (concatenate 'string "package " pkg ";
" text) *file*) *file* nil)))))

(defun one-class (tree)
  "the compilation unit TREE, refused when it has no class: a file cut short before its first one"
  (unless (or (cadddr tree)
              (member (subseq *file* (1+ (or (position #\/ *file* :from-end t) -1)))
                      '("package-info.java" "module-info.java") :test #'string=))
    (cannot "no class in the file"))
  tree)

;; with keep=1 each file that is not parsed and each class that is not attributed or not lowered is said, and the run
;; stops after the last, with no file written
(defun parse-units (src files)
  "(path . tree) of each of FILES under SRC, in the order of their paths"
  (loop for f in (sort (copy-list files) #'string<)
        for tree = (catch 'class
                     (let ((*file* f))
                       (one-class (parse-file (concatenate 'string src "/" f)))))
        when tree collect (cons f tree)))

(defun compile-units (units)
  "enter and attribute UNITS, each (path . tree); their classes, each in the order of the text"
  (let ((tops nil)
        (classes nil))
    (dolist (u units)
      (let ((*file* (car u)))
        (setq tops (nconc tops (enter-unit (cdr u) (car u) t)))))
    (dolist (c tops)
      (let ((*file* (cls-file c)))
        (name-inner (cls-ast c) c)))
    (dolist (c tops)
      (let ((*file* (cls-file c)))
        (catch 'class (attr-class c))))
    (dolist (c tops (nreverse classes))
      (setq classes (source-classes c classes)))))

(defun lower-classes (classes)
  "the attributed CLASSES lowered: (values libraries foreign-count), a library (name . forms)"
  (clrhash *libs*)
  (clrhash *foreign*)
  (clrhash *todo*)
  (setq *nclasses* 0 *nmethods* 0 *nbodies* 0)
  (dolist (c classes)
    (unless (cls-file c) (setf (cls-file c) (cls-file (cls-encl c))))
    (setf (cls-source c) t))
  (dolist (c classes)
    (let ((*file* (cls-file c)))
      (class-info c)))
  (dolist (c classes)
    (let ((*file* (cls-file c)))
      (when (setting "trace") (format t "emit ~A~%" (cls-bin c)))
      (catch 'class (emit-class c))))
  (let ((foreign (foreign-classes))
        (names nil))
    (maphash (lambda (k v) (declare (ignore v)) (push k names)) *libs*)
    (values (mapcar (lambda (lib) (cons lib (reverse (gethash lib *libs*))))
                    (sort names #'string<))
            foreign)))

(defun library-text (library forms source long)
  (let ((head (header library source)))
    (if long (long-text head forms) (lib-text head forms))))

(defun stop-if-refused ()
  (when (and *keep* (> *keep* 0)) (error "dexpar: ~D refusals" *keep*)))

(defun run ()
  (let* ((src (need-setting "src"))
         (out (need-setting "out"))
         (source (or (setting "source") src))
         (files (mapcar (lambda (l)
                          (let ((p (concatenate 'string src "/")))
                            (if (prefixp p l) (subseq l (length p)) l)))
                        (read-lines (need-setting "files"))))
         (long (equal (setting "form") "long")))
    (setq *keep* (and (setting "keep") 0))
    (load-jdk)
    (let ((classes (compile-units (parse-units src files))))
      (stop-if-refused)
      (multiple-value-bind (libs foreign) (lower-classes classes)
        (stop-if-refused)
        (dolist (lib libs)
          (with-open-file (o (format nil "~A/~A.lisp" out (car lib)) :direction :output :if-exists :supersede)
            (write-string (library-text (car lib) (cdr lib) source long) o))
          (format t "dexpar: ~A.lisp~%" (car lib)))
        (format t "dexpar: ~D files, ~D classes, ~D methods (~D bodies), ~D foreign classes~%"
                (length files) *nclasses* *nmethods* *nbodies* foreign))
      (maphash (lambda (k v) (format t "dexpar: not translated yet: ~A x~D~%" k v)) *todo*))))
