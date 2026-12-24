;;;; java_run.lisp - methods of the Java classes in src/os/android/java, run on java_dex.lisp: what they give, against
;;;; what [JLS21] says of their sources
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :os.android)

(defparameter *java-run-count* 0)
(defparameter *java-run-fail* 0)

(defun java-check-run (what expected thunk)
  (let ((got (catch 'java-run (funcall thunk))))
    (setq *java-run-count* (+ *java-run-count* 1))
    (unless (equal got expected)
      (setq *java-run-fail* (+ *java-run-fail* 1))
      (format t "FAIL ~A: ~S, not ~S~%" what got expected))))

;;; get(key) of a sparse array hands its default over as `(int) (Object) defaultValue()`: the box is cast and unboxed
;;; [JLS21] 5.5.
(dolist (c '(("Landroid/util/SparseBooleanArray;" "Z" 1) ("Landroid/util/SparseIntArray;" "I" 30)
             ("Landroid/util/SparseLongArray;" "J" 30)))
  (destructuring-bind (class type value) c
    (flet ((get-of (key)
             (let ((a (dex-new-instance class)))
               (dex-invoke-direct a class "<init>" "()V")
               (dex-invoke-virtual a class "put" (concatenate 'string "(I" type ")V") 3 value)
               (dex-invoke-virtual a class "get" (concatenate 'string "(I)" type) key))))
      (java-check-run (format nil "~A get of a key that is there" class) value (lambda () (get-of 3)))
      (java-check-run (format nil "~A get of a key that is not" class) 0 (lambda () (get-of 4))))))

;;; holds(relation, operands) takes one of the operands n i v w f t by a switch expression of doubles, whose value for e
;;; and c is an int 0: it is made a double [JLS21] 15.28.1.
(dolist (c '(("n = 1" 0) ("n = 21" 1) ("i % 10 = 1" 1) ("v != 0" 1) ("t = 0" 1) ("n = 2..4,20..29" 1) ("n = 2..4" 0)
             ("e = 0" 1) ("c != 0" 0) ("c = 0..5" 1)))
  (java-check-run (format nil "holds ~S" (car c)) (cadr c)
                  (lambda ()
                    (dex-invoke-static "Landroid/icu/text/PluralRules;" "holds" "(Ljava/lang/String;[D)Z" (car c)
                                       (coerce (mapcar #'dex-int-to-double '(21 21 2 0 10 0)) 'vector)))))

;;; a Boolean that is a condition is unboxed [JLS21] 5.1.8: Boolean.FALSE is an object and still not true
(defparameter *java-told* nil "what the methods of other classes were called with, the last first")
(defun java-told (thunk) (setq *java-told* nil) (funcall thunk) (reverse *java-told*))
(defun java-made (class &rest fields) (list* :object class fields))
(defun java-boolean (z) (list :box "Ljava/lang/Boolean;" z))

(defjdk "Lsnx/android/db/SQLite;" "prepare" "(JLjava/lang/String;)J" (:static db sql) 7)
(defjdk "Lsnx/android/db/SQLite;" "bindLong" "(JIJ)V" (:static s i x) (push (list i x) *java-told*))
(defjdk "Lsnx/android/db/SQLite;" "finalizeStatement" "(J)V" (:static s) s)
(defjdk "Landroid/database/sqlite/SQLiteDatabase$Use;" "on" "(J)Ljava/lang/Object;" (this s) 0)
(java-check-run "a bound FALSE and TRUE" '((1 0) (2 1))
                (lambda ()
                  (java-told (lambda ()
                               (dex-invoke-virtual
                                (java-made "Landroid/database/sqlite/SQLiteDatabase;" (cons "handle" 1))
                                "Landroid/database/sqlite/SQLiteDatabase;" "withStatement"
                                "(Ljava/lang/String;[Ljava/lang/Object;Landroid/database/sqlite/SQLiteDatabase$Use;)Ljava/lang/Object;"
                                "insert" (vector (java-boolean 0) (java-boolean 1))
                                (java-made "Landroid/database/sqlite/SQLiteDatabase$Use;"))))))

(dolist (c '(("false" 0) ("0" 0) ("true" 1) ("1" 1)))
  (java-check-run (format nil "getAsBoolean of ~S" (car c)) (java-boolean (cadr c))
                  (lambda ()
                    (let ((v (dex-new-instance "Landroid/content/ContentValues;"))
                          (map (dex-new-instance "Ljava/util/HashMap;")))
                      (dex-invoke-direct map "Ljava/util/HashMap;" "<init>" "()V")
                      (dex-invoke-virtual map "Ljava/util/HashMap;" "put"
                                          "(Ljava/lang/Object;Ljava/lang/Object;)Ljava/lang/Object;" "k" (car c))
                      (dex-iput v nil "values" nil map)
                      (dex-invoke-virtual v "Landroid/content/ContentValues;" "getAsBoolean"
                                          "(Ljava/lang/String;)Ljava/lang/Boolean;" "k")))))

;; an observer registered without the descendants of its address hears nothing of them
(defjdk "Landroid/net/Uri;" "toString" "()Ljava/lang/String;" (this) this)
(defjdk "Landroid/database/ContentObserver;" "dispatchChange" "(ZLandroid/net/Uri;)V" (this self uri)
  (push (list (dex-iget this nil "name" nil) uri) *java-told*))
(java-check-run "the observers of an address below theirs" '(("with" "content://a/b"))
                (lambda ()
                  (let ((r (java-made "Landroid/content/ContentResolver;")) (class "Landroid/content/ContentResolver;")
                        (all (dex-new-instance "Ljava/util/ArrayList;")))
                    (dex-invoke-direct all "Ljava/util/ArrayList;" "<init>" "()V")
                    (push (cons (list class "observers") all) *java-statics*)
                    (dolist (o '(("without" 0) ("with" 1)))
                      (dex-invoke-virtual r class "registerContentObserver"
                                          "(Landroid/net/Uri;ZLandroid/database/ContentObserver;)V" "content://a"
                                          (cadr o) (java-made "Landroid/database/ContentObserver;" (cons "name" (car o)))))
                    (java-told (lambda ()
                                 (dex-invoke-virtual r class "notifyChange"
                                                     "(Landroid/net/Uri;Landroid/database/ContentObserver;I)V"
                                                     "content://a/b" 0 0))))))

(dolist (c '((0 "no") (1 "yes")))
  (java-check-run (format nil "a document that says standalone ~D" (car c))
                  (concatenate 'string "<?xml version='1.0' encoding='UTF-8' standalone='" (cadr c) "' ?>")
                  (lambda ()
                    (let ((out (java-made "Ljava/io/Writer;" (cons "all" ""))))
                      (dex-invoke-virtual (java-made "Landroid/util/Xml$TextSerializer;" (cons "out" out))
                                          "Landroid/util/Xml$TextSerializer;" "startDocument"
                                          "(Ljava/lang/String;Ljava/lang/Boolean;)V" 0 (java-boolean (car c)))
                      (java-all out)))))

(let ((class "Lorg/xmlpull/v1/XmlPullParserFactory;") (factory nil))
  (defjdk "Landroid/util/Xml;" "newPullParser" "()Lorg/xmlpull/v1/XmlPullParser;" (:static)
    (java-made "Lorg/xmlpull/v1/XmlPullParser;"))
  (defjdk "Lorg/xmlpull/v1/XmlPullParser;" "setFeature" "(Ljava/lang/String;Z)V" (this name z)
    (push (list name z) *java-told*))
  (flet ((feature (name z)
           (dex-invoke-virtual factory class "setFeature" "(Ljava/lang/String;Z)V" name z)))
    (java-check-run "a feature that is set, one that is not, one unknown" '(1 0 0)
                    (lambda ()
                      (setq factory (dex-new-instance class))
                      (dex-invoke-direct factory class "<init>" "()V")
                      (feature "on" 1)
                      (feature "off" 0)
                      (mapcar (lambda (name)
                                (dex-invoke-virtual factory class "getFeature" "(Ljava/lang/String;)Z" name))
                              '("on" "off" "none"))))
    (java-check-run "the features of a new parser"
                    '(("http://xmlpull.org/v1/doc/features.html#process-namespaces" 0) ("on" 1))
                    (lambda ()
                      (java-told (lambda ()
                                   (dex-invoke-virtual factory class "newPullParser"
                                                       "()Lorg/xmlpull/v1/XmlPullParser;")))))))

;;; compareTo(Object), which a caller that knows a Comparable calls, is the bridge of compareTo(Rational) [JLS21]
;;; 15.12.4.5: it casts its argument.
(flet ((rational (n d)
         (let ((r (dex-new-instance "Landroid/util/Rational;")))
           (dex-invoke-direct r "Landroid/util/Rational;" "<init>" "(II)V" n d)
           r)))
  (dolist (c '((3 1) (2 0) (1 -1)))
    (java-check-run (format nil "~D compared with 4/2" (car c)) (cadr c)
                    (lambda () (dex-invoke-virtual (rational (* 3 (car c)) 3) "Landroid/util/Rational;" "compareTo"
                                                   "(Ljava/lang/Object;)I" (rational 4 2)))))
  (java-check-run "a rational compared with a string"
                  '(:bad "a check-cast to Landroid/util/Rational; of Ljava/lang/String;")
                  (lambda () (dex-invoke-virtual (rational 1 1) "Landroid/util/Rational;" "compareTo"
                                                 "(Ljava/lang/Object;)I" "1"))))

(format t "android_java_run: ~D runs, ~D failures~%" *java-run-count* *java-run-fail*)
