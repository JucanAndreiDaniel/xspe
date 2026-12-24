;;;; android-database.lisp - Java classes of android-database, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/content/" "ContentResolver" "ContentValues" "Context")
  ("android/database/" "AbstractCursor" "CharArrayBuffer" "ContentObserver" "CrossProcessCursor" "Cursor"
    "CursorIndexOutOfBoundsException" "CursorWindow" "CursorWindow$1" "CursorWrapper" "DataSetObserver"
    "DatabaseErrorHandler" "DatabaseUtils" "DefaultDatabaseErrorHandler" "MatrixCursor"
    "MatrixCursor$RowBuilder" "Observable" "SQLException" "StaleDataException")
  ("android/database/sqlite/" "SQLiteAbortException" "SQLiteCantOpenDatabaseException" "SQLiteClosable"
    "SQLiteConstraintException" "SQLiteCursor" "SQLiteCursorDriver" "SQLiteDatabase" "SQLiteDatabase$1"
    "SQLiteDatabase$CursorFactory" "SQLiteDatabase$OpenParams" "SQLiteDatabase$OpenParams$Builder"
    "SQLiteDatabase$Use" "SQLiteDatabaseCorruptException" "SQLiteDatabaseLockedException"
    "SQLiteDiskIOException" "SQLiteDoneException" "SQLiteException" "SQLiteFullException" "SQLiteOpenHelper"
    "SQLiteProgram" "SQLiteQuery" "SQLiteQueryBuilder" "SQLiteReadOnlyDatabaseException" "SQLiteStatement"
    "SQLiteTransactionListener")
  ("android/net/" "Uri")
  ("android/os/" "Bundle" "CancellationSignal" "Handler" "Parcel" "Parcelable$Creator")
  ("android/util/" "Pair")
  ("java/io/" "Closeable" "File")
  ("java/lang/" "Boolean" "CharSequence" "Double" "Float" "IllegalArgumentException" "IllegalStateException"
    "Integer" "Iterable" "Long" "Math" "Number" "NumberFormatException" "Object" "Runnable" "RuntimeException"
    "Short" "String" "StringBuilder" "System" "Throwable")
  ("java/nio/charset/" "Charset" "StandardCharsets")
  ("java/util/" "ArrayList" "Arrays" "Collection" "List" "Locale" "Set")
  ("java/util/concurrent/locks/" "ReentrantLock")
  ("snx/android/db/" "SQLite"))
(java-class "~AbstractCursor;"
  (:super "~Object;" :interfaces ("~Cursor;") :access (:public :abstract) :source t)
  (:field "mPos" "I" (:protected))
  (:field "mClosed" "Z" (:protected))
  (:fields "~ArrayList;" (:private :final) "contentObservers" "dataSetObservers")
  (:field "notifyUri" "~Uri;" (:private))
  (:field "extras" "~Bundle;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mPos" -1)
    (java-set-field "contentObservers" (java-new "~ArrayList;" "()V"))
    (java-set-field "dataSetObservers" (java-new "~ArrayList;" "()V"))
    (java-set-field "extras" (dex-sget-object "~Bundle;" "EMPTY" "~Bundle;")))
  (:method "getCount" "()I" () (:public :abstract))
  (:method "getColumnNames" "()[~String;" () (:public :abstract))
  (:method "getString" "(I)~String;" (column) (:public :abstract))
  (:method "getShort" "(I)S" (column) (:public :abstract))
  (:method "getInt" "(I)I" (column) (:public :abstract))
  (:method "getLong" "(I)J" (column) (:public :abstract))
  (:method "getFloat" "(I)F" (column) (:public :abstract))
  (:method "getDouble" "(I)D" (column) (:public :abstract))
  (:method "isNull" "(I)Z" (column) (:public :abstract))
  (:method "getType" "(I)I" (column) (:public) (java-return (dex-sget "~Cursor;" "FIELD_TYPE_STRING" "I")))
  (:method "getBlob" "(I)[B" (column) (:public)
    (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "getBlob is not supported"))))
  (:method "onMove" "(II)Z" (old-position new-position) (:public) (java-return 1))
  (:method "getColumnCount" "()I" () (:public)
    (java-return (dex-array-length (java-self "getColumnNames" this))))
  (:method "deactivate" "()V" () (:public))
  (:method "requery" "()Z" () (:public) (java-return 1))
  (:get "isClosed" "mClosed")
  (:method "close" "()V" () (:public)
    (java-set-field "mClosed" 1)
    (dex-invoke-virtual (java-field "contentObservers") "~ArrayList;" "clear" "()V"))
  (:method "copyStringToBuffer" "(I~CharArrayBuffer;)V" (column-index buffer) (:public)
    (let ((s (java-self "getString" this column-index)))
      (let ((c (if (dex-if-nez s)
                 (dex-invoke-virtual s "~String;" "toCharArray" "()[C")
                 (dex-new-array "[C" 0))))
        (if (or
              (dex-if-eqz (dex-iget-object buffer "~CharArrayBuffer;" "data" "[C"))
              (dex-if-lt (dex-array-length (dex-iget-object buffer "~CharArrayBuffer;" "data" "[C"))
                (dex-array-length c)))
          (dex-iput-object buffer "~CharArrayBuffer;" "data" "[C" c)
          (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" c 0
            (dex-iget-object buffer "~CharArrayBuffer;" "data" "[C") 0 (dex-array-length c)))
        (dex-iput buffer "~CharArrayBuffer;" "sizeCopied" "I" (dex-array-length c)))))
  (:get "getPosition" "mPos" (:public :final))
  (:method "moveToPosition" "(I)Z" (position) (:public :final)
    (let ((count (java-self "getCount" this)))
      (when (dex-if-ge position count) (progn (java-set-field "mPos" count) (java-return 0)))
      (when (dex-if-ltz position) (progn (java-set-field "mPos" -1) (java-return 0)))
      (when (dex-if-eq position (java-field "mPos")) (java-return 1))
      (let ((ok (java-self "onMove" this (java-field "mPos") position)))
        (java-set-field "mPos" (if (dex-if-nez ok) position -1))
        (java-return ok))))
  (:method "move" "(I)Z" (offset) (:public :final)
    (java-return (java-self "moveToPosition" this (dex-add-int (java-field "mPos") offset))))
  (:method "moveToFirst" "()Z" () (:public :final) (java-return (java-self "moveToPosition" this 0)))
  (:method "moveToLast" "()Z" () (:public :final)
    (java-return (java-self "moveToPosition" this (dex-sub-int (java-self "getCount" this) 1))))
  (:method "moveToNext" "()Z" () (:public :final)
    (java-return (java-self "moveToPosition" this (dex-add-int (java-field "mPos") 1))))
  (:method "moveToPrevious" "()Z" () (:public :final)
    (java-return (java-self "moveToPosition" this (dex-sub-int (java-field "mPos") 1))))
  (:method "isFirst" "()Z" () (:public :final)
    (java-return (b2i (and (dex-if-eqz (java-field "mPos")) (dex-if-nez (java-self "getCount" this))))))
  (:method "isLast" "()Z" () (:public :final)
    (let ((c (java-self "getCount" this)))
      (java-return (b2i (and (dex-if-eq (java-field "mPos") (dex-sub-int c 1)) (dex-if-nez c))))))
  (:method "isBeforeFirst" "()Z" () (:public :final)
    (java-return (b2i (or (dex-if-eqz (java-self "getCount" this)) (dex-if-eq (java-field "mPos") -1)))))
  (:method "isAfterLast" "()Z" () (:public :final)
    (java-return (b2i (or
                        (dex-if-eqz (java-self "getCount" this))
                        (dex-if-eq (java-field "mPos") (java-self "getCount" this))))))
  (:method "getColumnIndex" "(~String;)I" (column-name) (:public)
    (let ((period (dex-invoke-virtual column-name "~String;" "lastIndexOf" "(I)I" 46)))
      (when (dex-if-ne period -1)
        (setq column-name (dex-invoke-virtual column-name "~String;" "substring" "(I)~String;"
                            (dex-add-int period 1))))
      (let ((names (java-self "getColumnNames" this)))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-array-length names)) (setq i (dex-add-int i 1)))
            (when (dex-if-nez (dex-invoke-virtual (dex-aget-object names i) "~String;" "equalsIgnoreCase"
                                "(~String;)Z" column-name))
              (java-return i))))
        (java-return -1))))
  (:method "getColumnIndexOrThrow" "(~String;)I" (column-name) (:public)
    (let ((i (java-self "getColumnIndex" this column-name)))
      (when (dex-if-ltz i)
        (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                     (java-string "column '" ("~String;" column-name) "' does not exist. Available columns: "
                       ("~String;" (dex-invoke-static "~Arrays;" "toString" "([~Object;)~String;"
                                     (java-self "getColumnNames" this)))))))
      (java-return i)))
  (:method "getColumnName" "(I)~String;" (column-index) (:public)
    (java-return (dex-aget-object (java-self "getColumnNames" this) column-index)))
  (:method "registerContentObserver" "(~ContentObserver;)V" (observer) (:public)
    (dex-invoke-virtual (java-field "contentObservers") "~ArrayList;" "add" "(~Object;)Z" observer))
  (:method "unregisterContentObserver" "(~ContentObserver;)V" (observer) (:public)
    (dex-invoke-virtual (java-field "contentObservers") "~ArrayList;" "remove" "(~Object;)Z" observer))
  (:method "registerDataSetObserver" "(~DataSetObserver;)V" (observer) (:public)
    (dex-invoke-virtual (java-field "dataSetObservers") "~ArrayList;" "add" "(~Object;)Z" observer))
  (:method "unregisterDataSetObserver" "(~DataSetObserver;)V" (observer) (:public)
    (dex-invoke-virtual (java-field "dataSetObservers") "~ArrayList;" "remove" "(~Object;)Z" observer))
  (:method "onChange" "(Z)V" (self-change) (:protected)
    (java-for-each (o "~ArrayList;" (java-new "~ArrayList;" "(~Collection;)V" (java-field "contentObservers"))
                     :as "~ContentObserver;" :by dex-invoke-virtual)
      (dex-invoke-virtual o "~ContentObserver;" "dispatchChange" "(Z~Uri;)V" self-change 0)))
  (:method "setNotificationUri" "(~ContentResolver;~Uri;)V" (cr notify-uri) (:public)
    (java-set-field "notifyUri" notify-uri))
  (:get "getNotificationUri" "notifyUri")
  (:method "getWantsAllOnMoveCalls" "()Z" () (:public) (java-return 0))
  (:method "setExtras" "(~Bundle;)V" (extras) (:public)
    (java-set-field "extras" (if (dex-if-nez extras) extras (dex-sget-object "~Bundle;" "EMPTY" "~Bundle;"))))
  (:get "getExtras" "extras")
  (:method "respond" "(~Bundle;)~Bundle;" (extras) (:public)
    (java-return (dex-sget-object "~Bundle;" "EMPTY" "~Bundle;")))
  (:method "checkPosition" "()V" () (:protected)
    (when (or (dex-if-eq (java-field "mPos") -1) (dex-if-eq (java-field "mPos") (java-self "getCount" this)))
      (dex-throw (java-new "~CursorIndexOutOfBoundsException;" "(II)V" (java-field "mPos")
                   (java-self "getCount" this))))))
(java-class "Landroid/database/AbstractWindowedCursor;"
  (:super "~AbstractCursor;" :interfaces ("~CrossProcessCursor;") :access (:public :abstract) :source t)
  (:field "mWindow" "~CursorWindow;" (:protected))
  (:super-init "()V" ())
  (:method "getCount" "()I" () (:public :abstract))
  (:method "getBlob" "(I)[B" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "getBlob" "(II)[B"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "getString" "(I)~String;" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "getString" "(II)~String;"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "copyStringToBuffer" "(I~CharArrayBuffer;)V" (column-index buffer) (:public)
    (java-self "checkPosition" this)
    (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "copyStringToBuffer" "(II~CharArrayBuffer;)V"
      (dex-iget this "~AbstractCursor;" "mPos" "I") column-index buffer))
  (:method "getShort" "(I)S" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "getShort" "(II)S"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "getInt" "(I)I" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "getInt" "(II)I"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "getLong" "(I)J" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "getLong" "(II)J"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "getFloat" "(I)F" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "getFloat" "(II)F"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "getDouble" "(I)D" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "getDouble" "(II)D"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "isNull" "(I)Z" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "isNull" "(II)Z"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "getType" "(I)I" (column-index) (:public)
    (java-self "checkPosition" this)
    (java-return (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "getType" "(II)I"
                   (dex-iget this "~AbstractCursor;" "mPos" "I") column-index)))
  (:method "checkPosition" "()V" () (:protected)
    (dex-invoke-super this "~AbstractCursor;" "checkPosition" "()V")
    (when (dex-if-eqz (java-field "mWindow"))
      (dex-throw (java-new "~StaleDataException;" "(~String;)V"
                   (dex-const-string "Attempting to access a closed CursorWindow.")))))
  (:get "getWindow" "mWindow")
  (:method "setWindow" "(~CursorWindow;)V" (window) (:public)
    (when (dex-if-eq window (java-field "mWindow")) (java-return))
    (when (dex-if-nez (java-field "mWindow"))
      (dex-invoke-virtual (java-field "mWindow") "~CursorWindow;" "close" "()V"))
    (java-set-field "mWindow" window))
  (:method "hasWindow" "()Z" () (:public) (java-return (b2i (dex-if-nez (java-field "mWindow")))))
  (:method "onMove" "(II)Z" (old-position new-position) (:public) (java-return 1))
  (:method "fillWindow" "(I~CursorWindow;)V" (position window) (:public)
    (when (or (dex-if-ltz position) (dex-if-ge position (java-self "getCount" this))) (java-return))
    (let ((old-pos (dex-invoke-virtual this :self "getPosition" "()I")))
      (let ((columns (dex-invoke-virtual this :self "getColumnCount" "()I")))
        (dex-invoke-virtual window "~CursorWindow;" "clear" "()V")
        (dex-invoke-virtual window "~CursorWindow;" "setStartPosition" "(I)V" position)
        (dex-invoke-virtual window "~CursorWindow;" "setNumColumns" "(I)Z" columns)
        (when (dex-if-nez (dex-invoke-virtual this :self "moveToPosition" "(I)Z" position))
          (block break-1
            (loop
              (block continue-2
                (progn
                  (when (not (dex-if-nez (dex-invoke-virtual window "~CursorWindow;" "allocRow" "()Z")))
                    (return-from break-1))
                  (let ((row (dex-invoke-virtual this :self "getPosition" "()I")))
                    (let ((ok 1))
                      (let* ((i 0))
                        (java-loop ((and (dex-if-lt i columns) (dex-if-nez ok)) (setq i (dex-add-int i 1)))
                          (block break-5
                            (let ((%switch-6 (java-self "getType" this i)))
                              (tagbody
                                (dex-sparse-switch %switch-6 ((0) case-7) ((1) case-8) ((2) case-9)
                                  ((4) case-10) (:default case-11))
                                case-7
                                (setq ok (dex-invoke-virtual window "~CursorWindow;" "putNull" "(II)Z" row i))
                                (return-from break-5)
                                case-8
                                (setq ok (dex-invoke-virtual window "~CursorWindow;" "putLong" "(JII)Z"
                                           (java-self "getLong" this i) row i))
                                (return-from break-5)
                                case-9
                                (setq ok (dex-invoke-virtual window "~CursorWindow;" "putDouble" "(DII)Z"
                                           (java-self "getDouble" this i) row i))
                                (return-from break-5)
                                case-10
                                (let ((b (java-self "getBlob" this i)))
                                  (setq ok (if (dex-if-nez b)
                                             (dex-invoke-virtual window "~CursorWindow;" "putBlob" "([BII)Z" b
                                               row i)
                                             (dex-invoke-virtual window "~CursorWindow;" "putNull" "(II)Z" row
                                               i))))
                                (return-from break-5)
                                case-11
                                (let ((s (java-self "getString" this i)))
                                  (setq ok (if (dex-if-nez s)
                                             (dex-invoke-virtual window "~CursorWindow;" "putString"
                                               "(~String;II)Z" s row i)
                                             (dex-invoke-virtual window "~CursorWindow;" "putNull" "(II)Z" row
                                               i))))
                                (return-from break-5))))))
                      (when (not (dex-if-nez ok))
                        (progn
                          (dex-invoke-virtual window "~CursorWindow;" "freeLastRow" "()V")
                          (return-from break-1)))))))
              (unless (dex-if-nez (dex-invoke-virtual this :self "moveToNext" "()Z")) (return-from break-1)))))
        (dex-invoke-virtual this :self "moveToPosition" "(I)Z" old-pos))))
  (:method "close" "()V" () (:public)
    (dex-invoke-super this "~AbstractCursor;" "close" "()V")
    (java-self "setWindow" this 0)))
(java-class "~CharArrayBuffer;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "data" "[C" (:public))
  (:field "sizeCopied" "I" (:public))
  (:method "<init>" "(I)V" (size) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "data" (dex-new-array "[C" size)))
  (:method "<init>" "([C)V" (buf) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "data" buf)))
(java-class "~ContentObserver;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:field "handler" "~Handler;" (:private :final))
  (:method "<init>" "(~Handler;)V" (handler) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "handler" handler))
  (:method "deliverSelfNotifications" "()Z" () (:public) (java-return 0))
  (:method "onChange" "(Z)V" (self-change) (:public))
  (:method "onChange" "(Z~Uri;)V" (self-change uri) (:public)
    (dex-invoke-virtual this :self "onChange" "(Z)V" self-change))
  (:method "onChange" "(Z~Uri;I)V" (self-change uri flags) (:public)
    (dex-invoke-virtual this :self "onChange" "(Z~Uri;)V" self-change uri))
  (:method "onChange" "(Z~Collection;I)V" (self-change uris flags) (:public)
    (java-for-each (u "~Collection;" uris :as "~Uri;")
      (dex-invoke-virtual this :self "onChange" "(Z~Uri;I)V" self-change u flags)))
  (:method "dispatchChange" "(Z)V" (self-change) (:public :final)
    (dex-invoke-virtual this :self "dispatchChange" "(Z~Uri;)V" self-change 0))
  (:method "dispatchChange" "(Z~Uri;)V" (self-change uri) (:public :final)
    (dex-invoke-virtual this :self "dispatchChange" "(Z~Uri;I)V" self-change uri 0))
  (:method "dispatchChange" "(Z~Uri;I)V" (self-change uri flags) (:public :final)
    (if (dex-if-eqz (java-field "handler"))
      (dex-invoke-virtual this :self "onChange" "(Z~Uri;I)V" self-change uri flags)
      (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-direct :self "lambda$dispatchChange$0" "(Z~Uri;I)V") this self-change uri flags))))
  (:method "lambda$dispatchChange$0" "(Z~Uri;I)V" (self-change uri flags) (:private :synthetic)
    (dex-invoke-virtual this :self "onChange" "(Z~Uri;I)V" self-change uri flags)))
(java-class "~CrossProcessCursor;"
  (:super "~Object;" :interfaces ("~Cursor;") :access (:public :abstract :interface) :source t)
  (:method "getWindow" "()~CursorWindow;" () (:public :abstract))
  (:method "fillWindow" "(I~CursorWindow;)V" (position window) (:public :abstract))
  (:method "onMove" "(II)Z" (old-position new-position) (:public :abstract)))
(java-class "~Cursor;"
  (:super "~Object;" :interfaces ("~Closeable;") :access (:public :abstract :interface) :source t)
  (:consts ("FIELD_TYPE_NULL" 0) ("FIELD_TYPE_INTEGER" 1) ("FIELD_TYPE_FLOAT" 2) ("FIELD_TYPE_STRING" 3)
    ("FIELD_TYPE_BLOB" 4))
  (:method "getCount" "()I" () (:public :abstract))
  (:method "getPosition" "()I" () (:public :abstract))
  (:method "move" "(I)Z" (offset) (:public :abstract))
  (:method "moveToPosition" "(I)Z" (position) (:public :abstract))
  (:method "moveToFirst" "()Z" () (:public :abstract))
  (:method "moveToLast" "()Z" () (:public :abstract))
  (:method "moveToNext" "()Z" () (:public :abstract))
  (:method "moveToPrevious" "()Z" () (:public :abstract))
  (:method "isFirst" "()Z" () (:public :abstract))
  (:method "isLast" "()Z" () (:public :abstract))
  (:method "isBeforeFirst" "()Z" () (:public :abstract))
  (:method "isAfterLast" "()Z" () (:public :abstract))
  (:method "getColumnIndex" "(~String;)I" (column-name) (:public :abstract))
  (:method "getColumnIndexOrThrow" "(~String;)I" (column-name) (:public :abstract))
  (:method "getColumnName" "(I)~String;" (column-index) (:public :abstract))
  (:method "getColumnNames" "()[~String;" () (:public :abstract))
  (:method "getColumnCount" "()I" () (:public :abstract))
  (:method "getBlob" "(I)[B" (column-index) (:public :abstract))
  (:method "getString" "(I)~String;" (column-index) (:public :abstract))
  (:method "copyStringToBuffer" "(I~CharArrayBuffer;)V" (column-index buffer) (:public :abstract))
  (:method "getShort" "(I)S" (column-index) (:public :abstract))
  (:method "getInt" "(I)I" (column-index) (:public :abstract))
  (:method "getLong" "(I)J" (column-index) (:public :abstract))
  (:method "getFloat" "(I)F" (column-index) (:public :abstract))
  (:method "getDouble" "(I)D" (column-index) (:public :abstract))
  (:method "getType" "(I)I" (column-index) (:public :abstract))
  (:method "isNull" "(I)Z" (column-index) (:public :abstract))
  (:method "deactivate" "()V" () (:public :abstract))
  (:method "requery" "()Z" () (:public :abstract))
  (:method "close" "()V" () (:public :abstract))
  (:method "isClosed" "()Z" () (:public :abstract))
  (:method "registerContentObserver" "(~ContentObserver;)V" (observer) (:public :abstract))
  (:method "unregisterContentObserver" "(~ContentObserver;)V" (observer) (:public :abstract))
  (:method "registerDataSetObserver" "(~DataSetObserver;)V" (observer) (:public :abstract))
  (:method "unregisterDataSetObserver" "(~DataSetObserver;)V" (observer) (:public :abstract))
  (:method "setNotificationUri" "(~ContentResolver;~Uri;)V" (cr uri) (:public :abstract))
  (:method "setNotificationUris" "(~ContentResolver;~List;)V" (cr uris) (:public)
    (when (not (dex-if-nez (dex-invoke-interface uris "~List;" "isEmpty" "()Z")))
      (dex-invoke-interface this :self "setNotificationUri" "(~ContentResolver;~Uri;)V" cr
        (dex-check-cast "~Uri;" (dex-invoke-interface uris "~List;" "get" "(I)~Object;" 0)))))
  (:method "getNotificationUri" "()~Uri;" () (:public :abstract))
  (:method "getNotificationUris" "()~List;" () (:public)
    (let ((u (dex-invoke-interface this :self "getNotificationUri" "()~Uri;")))
      (java-return (if (dex-if-nez u) (dex-invoke-static "~List;" "of" "(~Object;)~List;" u) 0))))
  (:method "getWantsAllOnMoveCalls" "()Z" () (:public :abstract))
  (:method "setExtras" "(~Bundle;)V" (extras) (:public :abstract))
  (:method "getExtras" "()~Bundle;" () (:public :abstract))
  (:method "respond" "(~Bundle;)~Bundle;" (extras) (:public :abstract)))
(java-class "~CursorIndexOutOfBoundsException;"
  (:super "Ljava/lang/IndexOutOfBoundsException;" :access (:public) :source t)
  (:method "<init>" "(II)V" (index size) (:public :constructor)
    (dex-invoke-direct this "Ljava/lang/IndexOutOfBoundsException;" "<init>" "(~String;)V"
      (java-string "Index " ("I" index) " requested, with a size of " ("I" size))))
  (:super-init "(~String;)V" (desc)))
(java-class "~CursorWindow;"
  (:super "~SQLiteClosable;" :interfaces ("Landroid/os/Parcelable;") :access (:public) :source t)
  (:field "DEFAULT_SIZE" "J" (:private :static :final) 2097152)
  (:field "name" "~String;" (:private :final))
  (:field "capacity" "J" (:private :final))
  (:field "used" "J" (:private))
  (:fields "I" (:private) "startPos" "numColumns")
  (:field "rows" "~ArrayList;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~String;)V" (name) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~String;J)V" name (java-sget "DEFAULT_SIZE")))
  (:method "<init>" "(~String;J)V" (name window-size-bytes) (:public :constructor)
    (dex-invoke-direct this "~SQLiteClosable;" "<init>" "()V")
    (java-set-field "rows" (java-new "~ArrayList;" "()V"))
    (when (dex-if-ltz (dex-cmp-long window-size-bytes (dex-int-to-long 0)))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Window size cannot be less than 0"))))
    (java-set-field "name" (if (and
                                 (dex-if-nez name)
                                 (not (dex-if-nez (dex-invoke-virtual name "~String;" "isEmpty" "()Z"))))
                             name
                             (dex-const-string "<unnamed>")))
    (java-set-field "capacity" window-size-bytes))
  (:method "<init>" "(Z)V" (local-window) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~String;)V" 0))
  (:get "getName" "name")
  (:get "getStartPosition" "startPos")
  (:set "setStartPosition" "startPos" pos)
  (:method "getNumRows" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "rows") "~ArrayList;" "size" "()I")))
  (:method "clear" "()V" () (:public)
    (java-set-field "startPos" 0)
    (java-set-field "numColumns" 0)
    (java-set-field "used" (dex-int-to-long 0))
    (dex-invoke-virtual (java-field "rows") "~ArrayList;" "clear" "()V"))
  (:method "setNumColumns" "(I)Z" (column-num) (:public)
    (when (and
            (not (dex-if-nez (dex-invoke-virtual (java-field "rows") "~ArrayList;" "isEmpty" "()Z")))
            (dex-if-ne column-num (java-field "numColumns")))
      (java-return 0))
    (java-set-field "numColumns" column-num)
    (java-return 1))
  (:method "allocRow" "()Z" () (:public)
    (let ((size (dex-mul-long 8 (dex-int-to-long (java-field "numColumns")))))
      (when (dex-if-gtz (dex-cmp-long (dex-add-long (java-field "used") size) (java-field "capacity")))
        (java-return 0))
      (java-set-field "used" (dex-add-long (java-field "used") size))
      (dex-invoke-virtual (java-field "rows") "~ArrayList;" "add" "(~Object;)Z"
        (dex-new-array "[~Object;" (java-field "numColumns")))
      (java-return 1)))
  (:method "freeLastRow" "()V" () (:public)
    (when (dex-if-nez (dex-invoke-virtual (java-field "rows") "~ArrayList;" "isEmpty" "()Z")) (java-return))
    (let ((row (dex-check-cast "[~Object;"
                 (dex-invoke-virtual (java-field "rows") "~ArrayList;" "remove" "(I)~Object;"
                   (dex-sub-int (dex-invoke-virtual (java-field "rows") "~ArrayList;" "size" "()I") 1)))))
      (java-set-field "used" (dex-sub-long (java-field "used")
                               (dex-mul-long 8 (dex-int-to-long (java-field "numColumns")))))
      (java-for-each (v "[~Object;" row)
        (java-set-field "used" (dex-sub-long (java-field "used") (java-static "sizeOf" v))))))
  (:method "sizeOf" "(~Object;)J" (v) (:private :static)
    :form
    (let ((b 0) (s 0))
      (block method
        (when (java-instance b "[B" v) (java-return (dex-int-to-long (dex-array-length b))))
        (when (java-instance s "~String;" v)
          (java-return (dex-add-long
                         (dex-mul-long 2 (dex-int-to-long (dex-invoke-virtual s "~String;" "length" "()I")))
                         (dex-int-to-long 1))))
        (java-return (dex-int-to-long 0)))))
  (:method "row" "(I)[~Object;" (row) (:private)
    (let ((r (dex-sub-int row (java-field "startPos"))))
      (when (or
              (dex-if-ltz r)
              (dex-if-ge r (dex-invoke-virtual (java-field "rows") "~ArrayList;" "size" "()I")))
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "Couldn't read row " ("I" row) " from CursorWindow."))))
      (java-return (dex-check-cast "[~Object;"
                     (dex-invoke-virtual (java-field "rows") "~ArrayList;" "get" "(I)~Object;" r)))))
  (:method "value" "(II)~Object;" (row column) (:private)
    (let ((r (java-self "row" this row)))
      (when (or (dex-if-ltz column) (dex-if-ge column (dex-array-length r)))
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "Couldn't read row " ("I" row) ", col " ("I" column) " from CursorWindow."))))
      (java-return (dex-aget-object r column))))
  (:method "put" "(~Object;II)Z" (v row column) (:private)
    (let ((r (dex-sub-int row (java-field "startPos"))))
      (when (or
              (or
                (or
                  (dex-if-ltz r)
                  (dex-if-ge r (dex-invoke-virtual (java-field "rows") "~ArrayList;" "size" "()I")))
                (dex-if-ltz column))
              (dex-if-ge column (java-field "numColumns")))
        (java-return 0))
      (let ((values (dex-check-cast "[~Object;"
                      (dex-invoke-virtual (java-field "rows") "~ArrayList;" "get" "(I)~Object;" r))))
        (let ((grow (dex-sub-long (java-static "sizeOf" v)
                      (java-static "sizeOf" (dex-aget-object values column)))))
          (when (dex-if-gtz (dex-cmp-long (dex-add-long (java-field "used") grow) (java-field "capacity")))
            (java-return 0))
          (java-set-field "used" (dex-add-long (java-field "used") grow))
          (let* ((%array-1 values) (%index-2 column)) (dex-aput-object %array-1 %index-2 v))
          (java-return 1)))))
  (:method "getType" "(II)I" (row column) (:public)
    (let ((v (java-self "value" this row column)))
      (when (dex-if-eqz v) (java-return (dex-sget "~Cursor;" "FIELD_TYPE_NULL" "I")))
      (when (dex-if-nez (dex-instance-of v "~Long;"))
        (java-return (dex-sget "~Cursor;" "FIELD_TYPE_INTEGER" "I")))
      (when (dex-if-nez (dex-instance-of v "~Double;"))
        (java-return (dex-sget "~Cursor;" "FIELD_TYPE_FLOAT" "I")))
      (when (dex-if-nez (dex-instance-of v "~String;"))
        (java-return (dex-sget "~Cursor;" "FIELD_TYPE_STRING" "I")))
      (java-return (dex-sget "~Cursor;" "FIELD_TYPE_BLOB" "I"))))
  (:method "isNull" "(II)Z" (row column) (:public)
    (java-return (b2i (dex-if-eqz (java-self "value" this row column)))))
  (:method "getBlob" "(II)[B" (row column) (:public)
    :form
    (let ((s 0))
      (block method
        (let ((v (java-self "value" this row column)))
          (when (or (dex-if-eqz v) (dex-if-nez (dex-instance-of v "[B")))
            (java-return (dex-check-cast "[B" v)))
          (when (java-instance s "~String;" v)
            (java-return (dex-invoke-virtual s "~String;" "getBytes" "(~Charset;)[B"
                           (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;"))))
          (dex-throw (java-new "~SQLiteException;" "(~String;)V" (dex-const-string "INTEGER data in getBlob ")))))))
  (:method "getString" "(II)~String;" (row column) (:public)
    (let ((v (java-self "value" this row column)))
      (when (or (dex-if-eqz v) (dex-if-nez (dex-instance-of v "~String;")))
        (java-return (dex-check-cast "~String;" v)))
      (when (or (dex-if-nez (dex-instance-of v "~Long;")) (dex-if-nez (dex-instance-of v "~Double;")))
        (java-return (dex-invoke-virtual v "~Object;" "toString" "()~String;")))
      (dex-throw (java-new "~SQLiteException;" "(~String;)V"
                   (dex-const-string "Unable to convert BLOB to string")))))
  (:method "copyStringToBuffer" "(II~CharArrayBuffer;)V" (row column buffer) (:public)
    (when (dex-if-eqz buffer)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "CharArrayBuffer should not be null"))))
    (let ((s (java-self "getString" this row column)))
      (let ((c (if (dex-if-nez s)
                 (dex-invoke-virtual s "~String;" "toCharArray" "()[C")
                 (dex-new-array "[C" 0))))
        (if (or
              (dex-if-eqz (dex-iget-object buffer "~CharArrayBuffer;" "data" "[C"))
              (dex-if-lt (dex-array-length (dex-iget-object buffer "~CharArrayBuffer;" "data" "[C"))
                (dex-array-length c)))
          (dex-iput-object buffer "~CharArrayBuffer;" "data" "[C" c)
          (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" c 0
            (dex-iget-object buffer "~CharArrayBuffer;" "data" "[C") 0 (dex-array-length c)))
        (dex-iput buffer "~CharArrayBuffer;" "sizeCopied" "I" (dex-array-length c)))))
  (:method "getLong" "(II)J" (row column) (:public)
    :form
    (let ((l 0) (d 0) (s 0))
      (block method
        (let ((v (java-self "value" this row column)))
          (when (dex-if-eqz v) (java-return (dex-int-to-long 0)))
          (when (java-instance l "~Long;" v) (java-return (dex-invoke-virtual l "~Long;" "longValue" "()J")))
          (when (java-instance d "~Double;" v)
            (java-return (dex-invoke-virtual d "~Double;" "longValue" "()J")))
          (when (java-instance s "~String;" v)
            (dex-try
              (java-return (dex-invoke-static "~Long;" "parseLong" "(~String;)J"
                             (dex-invoke-virtual s "~String;" "trim" "()~String;")))
              (:catch ("~NumberFormatException;") e (java-return (dex-int-to-long 0)))))
          (dex-throw (java-new "~SQLiteException;" "(~String;)V"
                       (dex-const-string "Unable to convert BLOB to long")))))))
  (:method "getDouble" "(II)D" (row column) (:public)
    :form
    (let ((l 0) (d 0) (s 0))
      (block method
        (let ((v (java-self "value" this row column)))
          (when (dex-if-eqz v) (java-return (dex-int-to-double 0)))
          (when (java-instance l "~Long;" v)
            (java-return (dex-long-to-double (dex-invoke-virtual l "~Long;" "longValue" "()J"))))
          (when (java-instance d "~Double;" v)
            (java-return (dex-invoke-virtual d "~Double;" "doubleValue" "()D")))
          (when (java-instance s "~String;" v)
            (dex-try
              (java-return (dex-invoke-static "~Double;" "parseDouble" "(~String;)D"
                             (dex-invoke-virtual s "~String;" "trim" "()~String;")))
              (:catch ("~NumberFormatException;") e (java-return (dex-int-to-double 0)))))
          (dex-throw (java-new "~SQLiteException;" "(~String;)V"
                       (dex-const-string "Unable to convert BLOB to double")))))))
  (:method "getShort" "(II)S" (row column) (:public)
    (java-return (dex-int-to-short (dex-long-to-int (java-self "getLong" this row column)))))
  (:method "getInt" "(II)I" (row column) (:public)
    (java-return (dex-long-to-int (java-self "getLong" this row column))))
  (:method "getFloat" "(II)F" (row column) (:public)
    (java-return (dex-double-to-float (java-self "getDouble" this row column))))
  (:method "putBlob" "([BII)Z" (value row column) (:public)
    (java-return (java-self "put" this
                   (dex-check-cast "[B" (dex-invoke-virtual value "[B" "clone" "()~Object;")) row column)))
  (:method "putString" "(~String;II)Z" (value row column) (:public)
    (java-return (java-self "put" this value row column)))
  (:method "putLong" "(JII)Z" (value row column) (:public)
    (java-return (java-self "put" this (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" value) row column)))
  (:method "putDouble" "(DII)Z" (value row column) (:public)
    (java-return (java-self "put" this (dex-invoke-static "~Double;" "valueOf" "(D)~Double;" value) row column)))
  (:method "putNull" "(II)Z" (row column) (:public) (java-return (java-self "put" this 0 row column)))
  (:method "onAllReferencesReleased" "()V" () (:protected) (java-self "clear" this))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string ("~String;" (java-self "getName" this)) " {"
                   ("I" (dex-invoke-virtual (java-field "rows") "~ArrayList;" "size" "()I")) " rows}")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual this :self "acquireReference" "()V")
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~CursorWindow$1;" "()V"))))
(java-class "~CursorWindow$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~CursorWindow;" (in) (:public)
    (java-return (dex-check-cast "~CursorWindow;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(Ljava/lang/ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~CursorWindow;" (size) (:public)
    (java-return (dex-new-array "[~CursorWindow;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~CursorWindow;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~CursorWindow;"))
(java-class "~CursorWrapper;"
  (:super "~Object;" :interfaces ("~Cursor;") :access (:public) :source t)
  (:field "mCursor" "~Cursor;" (:protected :final))
  (:method "<init>" "(~Cursor;)V" (cursor) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mCursor" cursor))
  (:get "getWrappedCursor" "mCursor")
  (:delegate-i "close" "()V" () "mCursor")
  (:delegate-i "isClosed" "()Z" () "mCursor")
  (:delegate-i "getCount" "()I" () "mCursor")
  (:delegate-i "deactivate" "()V" () "mCursor")
  (:delegate-i "moveToFirst" "()Z" () "mCursor")
  (:delegate-i "getColumnCount" "()I" () "mCursor")
  (:delegate-i "getColumnIndex" "(~String;)I" (column-name) "mCursor")
  (:delegate-i "getColumnIndexOrThrow" "(~String;)I" (column-name) "mCursor")
  (:delegate-i "getColumnName" "(I)~String;" (column-index) "mCursor")
  (:delegate-i "getColumnNames" "()[~String;" () "mCursor")
  (:delegate-i "getDouble" "(I)D" (column-index) "mCursor")
  (:delegate-i "setExtras" "(~Bundle;)V" (extras) "mCursor")
  (:delegate-i "getExtras" "()~Bundle;" () "mCursor")
  (:delegate-i "getFloat" "(I)F" (column-index) "mCursor")
  (:delegate-i "getInt" "(I)I" (column-index) "mCursor")
  (:delegate-i "getLong" "(I)J" (column-index) "mCursor")
  (:delegate-i "getShort" "(I)S" (column-index) "mCursor")
  (:delegate-i "getString" "(I)~String;" (column-index) "mCursor")
  (:delegate-i "copyStringToBuffer" "(I~CharArrayBuffer;)V" (column-index buffer) "mCursor")
  (:delegate-i "getBlob" "(I)[B" (column-index) "mCursor")
  (:delegate-i "getWantsAllOnMoveCalls" "()Z" () "mCursor")
  (:delegate-i "isAfterLast" "()Z" () "mCursor")
  (:delegate-i "isBeforeFirst" "()Z" () "mCursor")
  (:delegate-i "isFirst" "()Z" () "mCursor")
  (:delegate-i "isLast" "()Z" () "mCursor")
  (:delegate-i "getType" "(I)I" (column-index) "mCursor")
  (:delegate-i "isNull" "(I)Z" (column-index) "mCursor")
  (:delegate-i "moveToLast" "()Z" () "mCursor")
  (:delegate-i "move" "(I)Z" (offset) "mCursor")
  (:delegate-i "moveToPosition" "(I)Z" (position) "mCursor")
  (:delegate-i "moveToNext" "()Z" () "mCursor")
  (:delegate-i "getPosition" "()I" () "mCursor")
  (:delegate-i "moveToPrevious" "()Z" () "mCursor")
  (:delegate-i "registerContentObserver" "(~ContentObserver;)V" (observer) "mCursor")
  (:delegate-i "registerDataSetObserver" "(~DataSetObserver;)V" (observer) "mCursor")
  (:delegate-i "requery" "()Z" () "mCursor")
  (:delegate-i "respond" "(~Bundle;)~Bundle;" (extras) "mCursor")
  (:delegate-i "setNotificationUri" "(~ContentResolver;~Uri;)V" (cr uri) "mCursor")
  (:delegate-i "setNotificationUris" "(~ContentResolver;~List;)V" (cr uris) "mCursor")
  (:delegate-i "getNotificationUri" "()~Uri;" () "mCursor")
  (:delegate-i "getNotificationUris" "()~List;" () "mCursor")
  (:delegate-i "unregisterContentObserver" "(~ContentObserver;)V" (observer) "mCursor")
  (:delegate-i "unregisterDataSetObserver" "(~DataSetObserver;)V" (observer) "mCursor"))
(java-class "Landroid/database/DataSetObservable;"
  (:super "~Observable;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "notifyChanged" "()V" () (:public)
    (let ((%monitor-1 (dex-iget-object this "~Observable;" "mObservers" "~ArrayList;")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (let* ((i (dex-sub-int
                    (dex-invoke-virtual (dex-iget-object this "~Observable;" "mObservers" "~ArrayList;")
                      "~ArrayList;" "size" "()I") 1)))
          (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
            (dex-invoke-virtual
              (dex-check-cast "~DataSetObserver;"
                (dex-invoke-virtual (dex-iget-object this "~Observable;" "mObservers" "~ArrayList;")
                  "~ArrayList;" "get" "(I)~Object;" i)) "~DataSetObserver;" "onChanged" "()V")))
        (dex-monitor-exit %monitor-1))))
  (:method "notifyInvalidated" "()V" () (:public)
    (let ((%monitor-1 (dex-iget-object this "~Observable;" "mObservers" "~ArrayList;")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (let* ((i (dex-sub-int
                    (dex-invoke-virtual (dex-iget-object this "~Observable;" "mObservers" "~ArrayList;")
                      "~ArrayList;" "size" "()I") 1)))
          (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
            (dex-invoke-virtual
              (dex-check-cast "~DataSetObserver;"
                (dex-invoke-virtual (dex-iget-object this "~Observable;" "mObservers" "~ArrayList;")
                  "~ArrayList;" "get" "(I)~Object;" i)) "~DataSetObserver;" "onInvalidated" "()V")))
        (dex-monitor-exit %monitor-1)))))
(java-class "~DataSetObserver;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "onChanged" "()V" () (:public))
  (:method "onInvalidated" "()V" () (:public)))
(java-class "~DatabaseErrorHandler;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "onCorruption" "(~SQLiteDatabase;)V" (db-obj) (:public :abstract)))
(java-class "~DatabaseUtils;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("STATEMENT_SELECT" 1) ("STATEMENT_UPDATE" 2) ("STATEMENT_ATTACH" 3) ("STATEMENT_BEGIN" 4)
    ("STATEMENT_COMMIT" 5) ("STATEMENT_ABORT" 6) ("STATEMENT_PRAGMA" 7) ("STATEMENT_DDL" 8)
    ("STATEMENT_UNPREPARED" 9) ("STATEMENT_OTHER" 99))
  (:super-init "()V" ())
  (:method "getSqlStatementType" "(~String;)I" (sql) (:public :static)
    (let ((s (dex-invoke-virtual sql "~String;" "trim" "()~String;")))
      (when (dex-if-lt (dex-invoke-virtual s "~String;" "length" "()I") 3)
        (java-return (java-sget "STATEMENT_OTHER")))
      (let ((p (dex-invoke-virtual (dex-invoke-virtual s "~String;" "substring" "(II)~String;" 0 3) "~String;"
                 "toUpperCase" "(~Locale;)~String;" (dex-sget-object "~Locale;" "ROOT" "~Locale;"))))
        (block break-1
          (let ((%switch-2 p))
            (tagbody
              (dex-string-switch %switch-2 (("SEL") case-3) (("INS") case-4) (("UPD") case-5) (("REP") case-6)
                (("DEL") case-7) (("ATT") case-8) (("COM") case-9) (("END") case-10) (("ROL") case-11)
                (("BEG") case-12) (("PRA") case-13) (("CRE") case-14) (("DRO") case-15) (("ALT") case-16)
                (("ANA") case-17) (("DET") case-18) (:default case-19))
              case-3
              (java-return (java-sget "STATEMENT_SELECT"))
              case-4
              case-5
              case-6
              case-7
              (java-return (java-sget "STATEMENT_UPDATE"))
              case-8
              (java-return (java-sget "STATEMENT_ATTACH"))
              case-9
              case-10
              (java-return (java-sget "STATEMENT_COMMIT"))
              case-11
              (java-return (if (dex-if-nez (dex-invoke-virtual
                                             (dex-invoke-virtual s "~String;" "toUpperCase"
                                               "(~Locale;)~String;" (dex-sget-object "~Locale;" "ROOT"
                                                                      "~Locale;")) "~String;" "contains"
                                             "(~CharSequence;)Z" (dex-const-string " TO ")))
                             (java-sget "STATEMENT_OTHER")
                             (java-sget "STATEMENT_ABORT")))
              case-12
              (java-return (java-sget "STATEMENT_BEGIN"))
              case-13
              (java-return (java-sget "STATEMENT_PRAGMA"))
              case-14
              case-15
              case-16
              (java-return (java-sget "STATEMENT_DDL"))
              case-17
              case-18
              (java-return (java-sget "STATEMENT_UNPREPARED"))
              case-19
              (java-return (java-sget "STATEMENT_OTHER"))))))))
  (:method "queryNumEntries" "(~SQLiteDatabase;~String;)J" (db table) (:public :static)
    (java-return (java-static "longForQuery" db (java-string "SELECT COUNT(*) FROM " ("~String;" table)) 0)))
  (:method "longForQuery" "(~SQLiteDatabase;~String;[~String;)J" (db query selection-args) (:public :static)
    (dex-try-with ((s (dex-invoke-virtual db "~SQLiteDatabase;" "compileStatement"
                        "(~String;)~SQLiteStatement;" query)))
      (progn
        (when (dex-if-nez selection-args)
          (let* ((i 0))
            (java-loop ((dex-if-lt i (dex-array-length selection-args)) (setq i (dex-add-int i 1)))
              (dex-invoke-virtual s "~SQLiteStatement;" "bindString" "(I~String;)V" (dex-add-int i 1)
                (dex-aget-object selection-args i)))))
        (java-return (dex-invoke-virtual s "~SQLiteStatement;" "simpleQueryForLong" "()J")))))
  (:method "stringForQuery" "(~SQLiteDatabase;~String;[~String;)~String;" (db query selection-args)
      (:public :static)
    (dex-try-with ((s (dex-invoke-virtual db "~SQLiteDatabase;" "compileStatement"
                        "(~String;)~SQLiteStatement;" query)))
      (progn
        (when (dex-if-nez selection-args)
          (let* ((i 0))
            (java-loop ((dex-if-lt i (dex-array-length selection-args)) (setq i (dex-add-int i 1)))
              (dex-invoke-virtual s "~SQLiteStatement;" "bindString" "(I~String;)V" (dex-add-int i 1)
                (dex-aget-object selection-args i)))))
        (java-return (dex-invoke-virtual s "~SQLiteStatement;" "simpleQueryForString" "()~String;")))))
  (:method "appendEscapedSQLString" "(~StringBuilder;~String;)V" (sb sql-string) (:public :static)
    (dex-invoke-virtual
      (dex-invoke-virtual (dex-invoke-virtual sb "~StringBuilder;" "append" "(C)~StringBuilder;" 39)
        "~StringBuilder;" "append" "(~String;)~StringBuilder;"
        (dex-invoke-virtual sql-string "~String;" "replace" "(~CharSequence;~CharSequence;)~String;"
          (dex-const-string "'") (dex-const-string "''"))) "~StringBuilder;" "append" "(C)~StringBuilder;" 39))
  (:method "sqlEscapeString" "(~String;)~String;" (value) (:public :static)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (java-static "appendEscapedSQLString" b value)
      (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;"))))
  (:method "cursorRowToContentValues" "(~Cursor;~ContentValues;)V" (cursor values) (:public :static)
    (let ((columns (dex-invoke-interface cursor "~Cursor;" "getColumnNames" "()[~String;")))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-array-length columns)) (setq i (dex-add-int i 1)))
          (dex-invoke-virtual values "~ContentValues;" "put" "(~String;~String;)V" (dex-aget-object columns i)
            (dex-invoke-interface cursor "~Cursor;" "getString" "(I)~String;" i)))))))
(java-class "~DefaultDatabaseErrorHandler;"
  (:super "~Object;" :interfaces ("~DatabaseErrorHandler;") :access (:public :final) :source t)
  (:super-init "()V" ())
  (:method "onCorruption" "(~SQLiteDatabase;)V" (db-obj) (:public)
    (let ((path (dex-invoke-virtual db-obj "~SQLiteDatabase;" "getPath" "()~String;")))
      (when (and
              (dex-if-nez path)
              (not (dex-if-nez (dex-invoke-virtual path "~String;" "equals" "(~Object;)Z"
                                 (dex-const-string ":memory:")))))
        (dex-invoke-static "~SQLiteDatabase;" "deleteDatabase" "(~File;)Z"
          (java-new "~File;" "(~String;)V" path))))))
(java-class "~MatrixCursor;"
  (:super "~AbstractCursor;" :access (:public) :source t)
  (:field "columns" "[~String;" (:private :final))
  (:field "rows" "~ArrayList;" (:private :final))
  (:method "<init>" "([~String;)V" (column-names) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "([~String;I)V" column-names 16))
  (:method "<init>" "([~String;I)V" (column-names initial-capacity) (:public :constructor)
    (dex-invoke-direct this "~AbstractCursor;" "<init>" "()V")
    (java-set-field "rows" (java-new "~ArrayList;" "()V"))
    (java-set-field "columns" column-names))
  (:method "newRow" "()~MatrixCursor$RowBuilder;" () (:public)
    (let ((r (dex-new-array "[~Object;" (dex-array-length (java-field "columns")))))
      (dex-invoke-virtual (java-field "rows") "~ArrayList;" "add" "(~Object;)Z" r)
      (java-return (java-new "~MatrixCursor$RowBuilder;" "(~MatrixCursor;[~Object;)V" this r))))
  (:method "addRow" "([~Object;)V" (column-values) (:public)
    (when (dex-if-ne (dex-array-length column-values) (dex-array-length (java-field "columns")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "columnNames.length = " ("I" (dex-array-length (java-field "columns")))
                     ", columnValues.length = " ("I" (dex-array-length column-values))))))
    (dex-invoke-virtual (java-field "rows") "~ArrayList;" "add" "(~Object;)Z"
      (dex-check-cast "[~Object;" (dex-invoke-virtual column-values "[~Object;" "clone" "()~Object;"))))
  (:method "addRow" "(~Iterable;)V" (column-values) (:public)
    (let ((v (java-new "~ArrayList;" "()V")))
      (java-for-each (o "~Iterable;" column-values)
        (dex-invoke-virtual v "~ArrayList;" "add" "(~Object;)Z" o))
      (dex-invoke-virtual this :self "addRow" "([~Object;)V"
        (dex-invoke-virtual v "~ArrayList;" "toArray" "()[~Object;"))))
  (:method "get" "(I)~Object;" (column) (:private)
    (when (or (dex-if-ltz column) (dex-if-ge column (dex-array-length (java-field "columns"))))
      (dex-throw (java-new "~CursorIndexOutOfBoundsException;" "(~String;)V"
                   (java-string "Requested column: " ("I" column) ", # of columns: "
                     ("I" (dex-array-length (java-field "columns")))))))
    (dex-invoke-virtual this :self "checkPosition" "()V")
    (java-return (dex-aget-object
                   (dex-check-cast "[~Object;"
                     (dex-invoke-virtual (java-field "rows") "~ArrayList;" "get" "(I)~Object;"
                       (dex-iget this "~AbstractCursor;" "mPos" "I"))) column)))
  (:method "getCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "rows") "~ArrayList;" "size" "()I")))
  (:get "getColumnNames" "columns")
  (:method "getString" "(I)~String;" (column) (:public)
    (let ((v (java-self "get" this column)))
      (java-return (if (dex-if-nez v) (dex-invoke-virtual v "~Object;" "toString" "()~String;") 0))))
  (:method "getShort" "(I)S" (column) (:public)
    :form
    (let ((n 0))
      (block method
        (let ((v (java-self "get" this column)))
          (java-return (if (dex-if-eqz v)
                         0
                         (if (java-instance n "~Number;" v)
                           (dex-invoke-virtual n "~Number;" "shortValue" "()S")
                           (dex-invoke-static "~Short;" "parseShort" "(~String;)S"
                             (dex-invoke-virtual v "~Object;" "toString" "()~String;")))))))))
  (:method "getInt" "(I)I" (column) (:public)
    :form
    (let ((n 0))
      (block method
        (let ((v (java-self "get" this column)))
          (java-return (if (dex-if-eqz v)
                         0
                         (if (java-instance n "~Number;" v)
                           (dex-invoke-virtual n "~Number;" "intValue" "()I")
                           (dex-invoke-static "~Integer;" "parseInt" "(~String;)I"
                             (dex-invoke-virtual v "~Object;" "toString" "()~String;")))))))))
  (:method "getLong" "(I)J" (column) (:public)
    :form
    (let ((n 0))
      (block method
        (let ((v (java-self "get" this column)))
          (java-return (if (dex-if-eqz v)
                         (dex-int-to-long 0)
                         (if (java-instance n "~Number;" v)
                           (dex-invoke-virtual n "~Number;" "longValue" "()J")
                           (dex-invoke-static "~Long;" "parseLong" "(~String;)J"
                             (dex-invoke-virtual v "~Object;" "toString" "()~String;")))))))))
  (:method "getFloat" "(I)F" (column) (:public)
    :form
    (let ((n 0))
      (block method
        (let ((v (java-self "get" this column)))
          (java-return (if (dex-if-eqz v)
                         (dex-int-to-float 0)
                         (if (java-instance n "~Number;" v)
                           (dex-invoke-virtual n "~Number;" "floatValue" "()F")
                           (dex-invoke-static "~Float;" "parseFloat" "(~String;)F"
                             (dex-invoke-virtual v "~Object;" "toString" "()~String;")))))))))
  (:method "getDouble" "(I)D" (column) (:public)
    :form
    (let ((n 0))
      (block method
        (let ((v (java-self "get" this column)))
          (java-return (if (dex-if-eqz v)
                         (dex-int-to-double 0)
                         (if (java-instance n "~Number;" v)
                           (dex-invoke-virtual n "~Number;" "doubleValue" "()D")
                           (dex-invoke-static "~Double;" "parseDouble" "(~String;)D"
                             (dex-invoke-virtual v "~Object;" "toString" "()~String;")))))))))
  (:method "getBlob" "(I)[B" (column) (:public)
    :form
    (let ((b 0))
      (block method (let ((v (java-self "get" this column))) (java-return (if (java-instance b "[B" v) b 0))))))
  (:method "getType" "(I)I" (column) (:public)
    (let ((v (java-self "get" this column)))
      (when (dex-if-eqz v) (java-return (dex-sget "~Cursor;" "FIELD_TYPE_NULL" "I")))
      (when (dex-if-nez (dex-instance-of v "[B")) (java-return (dex-sget "~Cursor;" "FIELD_TYPE_BLOB" "I")))
      (when (or (dex-if-nez (dex-instance-of v "~Float;")) (dex-if-nez (dex-instance-of v "~Double;")))
        (java-return (dex-sget "~Cursor;" "FIELD_TYPE_FLOAT" "I")))
      (when (dex-if-nez (dex-instance-of v "~Number;"))
        (java-return (dex-sget "~Cursor;" "FIELD_TYPE_INTEGER" "I")))
      (java-return (dex-sget "~Cursor;" "FIELD_TYPE_STRING" "I"))))
  (:method "isNull" "(I)Z" (column) (:public) (java-return (b2i (dex-if-eqz (java-self "get" this column))))))
(java-class "~MatrixCursor$RowBuilder;"
  (:super "~Object;" :access (:public) :source t :outer "~MatrixCursor;")
  (:field "this$0" "~MatrixCursor;" (:final :synthetic))
  (:field "row" "[~Object;" (:private :final))
  (:field "index" "I" (:private))
  (:method "<init>" "(~MatrixCursor;[~Object;)V" (%outer row) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "row" row))
  (:method "add" "(~Object;)~MatrixCursor$RowBuilder;" (column-value) (:public)
    (let* ((%array-1 (java-field "row"))
           (%index-2 (let* ((%old-3 (java-field "index")) (%new-4 (dex-add-int %old-3 1)))
                       (java-set-field "index" %new-4)
                       %old-3)))
      (dex-aput-object %array-1 %index-2 column-value))
    (java-return this))
  (:method "add" "(~String;~Object;)~MatrixCursor$RowBuilder;" (column-name value) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-array-length (dex-iget-object (java-field "this$0") "~MatrixCursor;"
                                                   "columns" "[~String;")))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-nez (dex-invoke-virtual
                            (dex-aget-object
                              (dex-iget-object (java-field "this$0") "~MatrixCursor;" "columns" "[~String;") i)
                            "~String;" "equals" "(~Object;)Z" column-name))
          (let* ((%array-3 (java-field "row")) (%index-4 i)) (dex-aput-object %array-3 %index-4 value)))))
    (java-return this)))
(java-class "~Observable;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:field "mObservers" "~ArrayList;" (:protected :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mObservers" (java-new "~ArrayList;" "()V")))
  (:method "registerObserver" "(~Object;)V" (observer) (:public)
    (when (dex-if-eqz observer)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "The observer is null."))))
    (let ((%monitor-1 (java-field "mObservers")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (progn
          (when (dex-if-nez (dex-invoke-virtual (java-field "mObservers") "~ArrayList;" "contains"
                              "(~Object;)Z" observer))
            (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                         (java-string "Observer " ("~Object;" observer) " is already registered."))))
          (dex-invoke-virtual (java-field "mObservers") "~ArrayList;" "add" "(~Object;)Z" observer))
        (dex-monitor-exit %monitor-1))))
  (:method "unregisterObserver" "(~Object;)V" (observer) (:public)
    (when (dex-if-eqz observer)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "The observer is null."))))
    (let ((%monitor-1 (java-field "mObservers")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (let ((index (dex-invoke-virtual (java-field "mObservers") "~ArrayList;" "indexOf" "(~Object;)I"
                       observer)))
          (when (dex-if-eq index -1)
            (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                         (java-string "Observer " ("~Object;" observer) " was not registered."))))
          (dex-invoke-virtual (java-field "mObservers") "~ArrayList;" "remove" "(I)~Object;" index))
        (dex-monitor-exit %monitor-1))))
  (:method "unregisterAll" "()V" () (:public)
    (let ((%monitor-1 (java-field "mObservers")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-virtual (java-field "mObservers") "~ArrayList;" "clear" "()V")
        (dex-monitor-exit %monitor-1)))))
(java-class "~SQLException;"
  (:super "~RuntimeException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~StaleDataException;"
  (:super "~RuntimeException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (description)))
(java-class "~SQLiteAbortException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "Landroid/database/sqlite/SQLiteAccessPermException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "Landroid/database/sqlite/SQLiteBindOrColumnIndexOutOfRangeException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "Landroid/database/sqlite/SQLiteBlobTooBigException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteCantOpenDatabaseException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteClosable;"
  (:super "~Object;" :interfaces ("~Closeable;") :access (:public :abstract) :source t)
  (:field "references" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "references" 1))
  (:method "onAllReferencesReleased" "()V" () (:protected :abstract))
  (:method "acquireReference" "()V" () (:public)
    (let ((%monitor-1 this))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (progn
          (when (dex-if-lez (java-field "references"))
            (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                         (java-string "attempt to re-open an already-closed object: " ("~Object;" this)))))
          (java-set-field "references" (dex-add-int (java-field "references") 1)))
        (dex-monitor-exit %monitor-1))))
  (:method "releaseReference" "()V" () (:public)
    (let ((last 0))
      (let ((%monitor-1 this))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (setq last (b2i (dex-if-eqz (let* ((%old-2 (java-field "references"))
                                             (%new-3 (dex-sub-int %old-2 1)))
                                        (java-set-field "references" %new-3)
                                        %new-3))))
          (dex-monitor-exit %monitor-1)))
      (when (dex-if-nez last) (java-self "onAllReferencesReleased" this))))
  (:method "releaseReferenceFromContainer" "()V" () (:public) (java-self "releaseReference" this))
  (:method "close" "()V" () (:public) (java-self "releaseReference" this)))
(java-class "~SQLiteConstraintException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteCursor;"
  (:super "~AbstractCursor;" :access (:public) :source t)
  (:field "query" "~SQLiteQuery;" (:private :final))
  (:field "driver" "~SQLiteCursorDriver;" (:private :final))
  (:field "columns" "[~String;" (:private :final))
  (:field "rows" "~ArrayList;" (:private))
  (:method "<init>" "(~SQLiteCursorDriver;~String;~SQLiteQuery;)V" (driver edit-table query)
      (:public :constructor)
    (dex-invoke-direct this "~AbstractCursor;" "<init>" "()V")
    (java-set-field "driver" driver)
    (java-set-field "query" query)
    (java-set-field "columns" (dex-invoke-virtual query "~SQLiteQuery;" "getColumnNames" "()[~String;")))
  (:method "<init>" "(~SQLiteDatabase;~SQLiteCursorDriver;~String;~SQLiteQuery;)V"
      (db driver edit-table query) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~SQLiteCursorDriver;~String;~SQLiteQuery;)V" driver edit-table
      query))
  (:method "rows" "()~ArrayList;" () (:private)
    (when (dex-if-eqz (java-field "rows"))
      (java-set-field "rows" (dex-check-cast "~ArrayList;"
                               (dex-invoke-virtual
                                 (dex-iget-object (java-field "query") "~SQLiteProgram;" "database"
                                   "~SQLiteDatabase;") "~SQLiteDatabase;" "withStatement"
                                 "(~String;[~Object;~SQLiteDatabase$Use;)~Object;"
                                 (dex-iget-object (java-field "query") "~SQLiteProgram;" "sql" "~String;")
                                 (dex-iget-object (java-field "query") "~SQLiteProgram;" "args" "[~Object;")
                                 (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
                                   (:invoke-static :self "lambda$rows$0" "(J)~ArrayList;"))))))
    (java-return (java-field "rows")))
  (:method "get" "(I)~Object;" (column) (:private)
    (when (or (dex-if-ltz column) (dex-if-ge column (dex-array-length (java-field "columns"))))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "Couldn't read row " ("I" (dex-iget this "~AbstractCursor;" "mPos" "I"))
                     ", col " ("I" column) " from CursorWindow."))))
    (when (or
            (dex-if-ltz (dex-iget this "~AbstractCursor;" "mPos" "I"))
            (dex-if-ge (dex-iget this "~AbstractCursor;" "mPos" "I")
              (dex-invoke-virtual (java-self "rows" this) "~ArrayList;" "size" "()I")))
      (dex-throw (java-new "~CursorIndexOutOfBoundsException;" "(II)V"
                   (dex-iget this "~AbstractCursor;" "mPos" "I")
                   (dex-invoke-virtual (java-self "rows" this) "~ArrayList;" "size" "()I"))))
    (java-return (dex-aget-object
                   (dex-check-cast "[~Object;"
                     (dex-invoke-virtual (java-self "rows" this) "~ArrayList;" "get" "(I)~Object;"
                       (dex-iget this "~AbstractCursor;" "mPos" "I"))) column)))
  (:method "getDatabase" "()~SQLiteDatabase;" () (:public)
    (java-return (dex-iget-object (java-field "query") "~SQLiteProgram;" "database" "~SQLiteDatabase;")))
  (:method "getCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-self "rows" this) "~ArrayList;" "size" "()I")))
  (:get "getColumnNames" "columns")
  (:method "getString" "(I)~String;" (column) (:public)
    :form
    (let ((b 0) (d 0))
      (block method
        (let ((v (java-self "get" this column)))
          (when (java-instance b "[B" v)
            (java-return (java-new "~String;" "([B~Charset;)V" b
                           (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;"))))
          (when (and
                  (and
                    (java-instance d "~Double;" v)
                    (dex-if-eqz (dex-cmpl-double (dex-invoke-virtual d "~Double;" "doubleValue" "()D")
                                  (dex-invoke-static "~Math;" "rint" "(D)D"
                                    (dex-invoke-virtual d "~Double;" "doubleValue" "()D")))))
                  (not (dex-if-nez (dex-invoke-static "~Double;" "isInfinite" "(D)Z"
                                     (dex-invoke-virtual d "~Double;" "doubleValue" "()D")))))
            (java-return (dex-invoke-static "~Double;" "toString" "(D)~String;"
                           (dex-invoke-virtual d "~Double;" "doubleValue" "()D"))))
          (java-return (if (dex-if-nez v) (dex-invoke-virtual v "~Object;" "toString" "()~String;") 0))))))
  (:method "num" "(~Object;)D" (v) (:private :static)
    :form
    (let ((n 0))
      (block method
        (when (dex-if-eqz v) (java-return (dex-int-to-double 0)))
        (when (java-instance n "~Number;" v)
          (java-return (dex-invoke-virtual n "~Number;" "doubleValue" "()D")))
        (dex-try
          (java-return (dex-invoke-static "~Double;" "parseDouble" "(~String;)D"
                         (dex-invoke-virtual v "~Object;" "toString" "()~String;")))
          (:catch ("~NumberFormatException;") e (java-return (dex-int-to-double 0)))))))
  (:method "getShort" "(I)S" (column) (:public)
    (java-return (dex-int-to-short (dex-long-to-int (java-self "getLong" this column)))))
  (:method "getInt" "(I)I" (column) (:public)
    (java-return (dex-long-to-int (java-self "getLong" this column))))
  (:method "getLong" "(I)J" (column) (:public)
    :form
    (let ((l 0))
      (block method
        (let ((v (java-self "get" this column)))
          (java-return (if (java-instance l "~Long;" v)
                         (dex-invoke-virtual l "~Long;" "longValue" "()J")
                         (dex-double-to-long (java-static "num" v))))))))
  (:method "getFloat" "(I)F" (column) (:public)
    (java-return (dex-double-to-float (java-static "num" (java-self "get" this column)))))
  (:method "getDouble" "(I)D" (column) (:public)
    (java-return (java-static "num" (java-self "get" this column))))
  (:method "getBlob" "(I)[B" (column) (:public)
    :form
    (let ((b 0))
      (block method
        (let ((v (java-self "get" this column)))
          (java-return (if (java-instance b "[B" v)
                         b
                         (if (dex-if-nez v)
                           (dex-invoke-virtual (dex-invoke-virtual v "~Object;" "toString" "()~String;")
                             "~String;" "getBytes" "(~Charset;)[B"
                             (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;"))
                           0)))))))
  (:method "getType" "(I)I" (column) (:public)
    (let ((v (java-self "get" this column)))
      (when (dex-if-eqz v) (java-return (dex-sget "~Cursor;" "FIELD_TYPE_NULL" "I")))
      (when (dex-if-nez (dex-instance-of v "~Long;"))
        (java-return (dex-sget "~Cursor;" "FIELD_TYPE_INTEGER" "I")))
      (when (dex-if-nez (dex-instance-of v "~Double;"))
        (java-return (dex-sget "~Cursor;" "FIELD_TYPE_FLOAT" "I")))
      (when (dex-if-nez (dex-instance-of v "[B")) (java-return (dex-sget "~Cursor;" "FIELD_TYPE_BLOB" "I")))
      (java-return (dex-sget "~Cursor;" "FIELD_TYPE_STRING" "I"))))
  (:method "isNull" "(I)Z" (column) (:public) (java-return (b2i (dex-if-eqz (java-self "get" this column)))))
  (:method "requery" "()Z" () (:public) (java-set-field "rows" 0) (java-return 1))
  (:method "close" "()V" () (:public)
    (dex-invoke-super this "~AbstractCursor;" "close" "()V")
    (java-set-field "rows" 0)
    (when (dex-if-nez (java-field "driver"))
      (dex-invoke-interface (java-field "driver") "~SQLiteCursorDriver;" "cursorClosed" "()V")))
  (:method "setSelectionArguments" "([~String;)V" (selection-args) (:public)
    (dex-invoke-virtual (java-field "query") "~SQLiteQuery;" "bindAllArgsAsStrings" "([~String;)V"
      selection-args)
    (java-set-field "rows" 0))
  (:method "setWindow" "(~Object;)V" (window) (:public))
  (:method "setFillWindowForwardOnly" "(Z)V" (fill-window-forward-only) (:public))
  (:method "lambda$rows$0" "(J)~ArrayList;" (s) (:private :static :synthetic)
    (let ((out (java-new "~ArrayList;" "()V")))
      (let ((n (dex-invoke-static "~SQLite;" "columnCount" "(J)I" s)))
        (java-loop ((dex-if-eq (dex-invoke-static "~SQLite;" "step" "(J)I" s) (dex-sget "~SQLite;" "ROW" "I")))
          (let ((row (dex-new-array "[~Object;" n)))
            (let* ((i 0))
              (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
                (block break-5
                  (let ((%switch-6 (dex-invoke-static "~SQLite;" "columnType" "(JI)I" s i)))
                    (tagbody
                      (dex-sparse-switch %switch-6 ((1) case-7) ((2) case-10) ((3) case-13) ((4) case-16)
                        (:default case-19))
                      case-7
                      (let* ((%array-8 row) (%index-9 i))
                        (dex-aput-object %array-8 %index-9
                          (dex-invoke-static "~Long;" "valueOf" "(J)~Long;"
                            (dex-invoke-static "~SQLite;" "columnLong" "(JI)J" s i))))
                      (return-from break-5)
                      case-10
                      (let* ((%array-11 row) (%index-12 i))
                        (dex-aput-object %array-11 %index-12
                          (dex-invoke-static "~Double;" "valueOf" "(D)~Double;"
                            (dex-invoke-static "~SQLite;" "columnDouble" "(JI)D" s i))))
                      (return-from break-5)
                      case-13
                      (let* ((%array-14 row) (%index-15 i))
                        (dex-aput-object %array-14 %index-15
                          (dex-invoke-static "~SQLite;" "columnString" "(JI)~String;" s i)))
                      (return-from break-5)
                      case-16
                      (let* ((%array-17 row) (%index-18 i))
                        (dex-aput-object %array-17 %index-18
                          (dex-invoke-static "~SQLite;" "columnBlob" "(JI)[B" s i)))
                      (return-from break-5)
                      case-19
                      (let* ((%array-20 row) (%index-21 i)) (dex-aput-object %array-20 %index-21 0))
                      (return-from break-5))))))
            (dex-invoke-virtual out "~ArrayList;" "add" "(~Object;)Z" row)))
        (java-return out)))))
(java-class "~SQLiteCursorDriver;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "query" "(~SQLiteDatabase$CursorFactory;[~String;)~Cursor;" (factory bind-args) (:public :abstract))
  (:method "cursorDeactivated" "()V" () (:public :abstract))
  (:method "cursorRequeried" "(~Cursor;)V" (cursor) (:public :abstract))
  (:method "cursorClosed" "()V" () (:public :abstract))
  (:method "setBindArguments" "([~String;)V" (bind-args) (:public :abstract)))
(java-class "~SQLiteDatabase;"
  (:super "~SQLiteClosable;" :access (:public :final) :source t)
  (:consts ("CONFLICT_ROLLBACK" 1) ("CONFLICT_ABORT" 2) ("CONFLICT_FAIL" 3) ("CONFLICT_IGNORE" 4)
    ("CONFLICT_REPLACE" 5) ("CONFLICT_NONE" 0) ("OPEN_READWRITE" 0) ("OPEN_READONLY" 1)
    ("NO_LOCALIZED_COLLATORS" 16) ("CREATE_IF_NECESSARY" 268435456) ("ENABLE_WRITE_AHEAD_LOGGING" 536870912)
    ("MAX_SQL_CACHE_SIZE" 100) ("SQLITE_MAX_LIKE_PATTERN_LENGTH" 50000))
  (:field "JOURNAL_MODE_WAL" "~String;" (:public :static :final) (dex-const-string "WAL"))
  (:field "JOURNAL_MODE_DELETE" "~String;" (:public :static :final) (dex-const-string "DELETE"))
  (:field "SYNC_MODE_NORMAL" "~String;" (:public :static :final) (dex-const-string "NORMAL"))
  (:field "SYNC_MODE_FULL" "~String;" (:public :static :final) (dex-const-string "FULL"))
  (:field "CONFLICT" "[~String;" (:private :static :final))
  (:field "path" "~String;" (:private :final))
  (:field "flags" "I" (:private :final))
  (:field "errorHandler" "~DatabaseErrorHandler;" (:private :final))
  (:field "handle" "J" (:private))
  (:field "lock" "~ReentrantLock;" (:private :final))
  (:field "depth" "I" (:private))
  (:fields "Z" (:private) "markedSuccessful" "childFailed")
  (:field "listeners" "~ArrayList;" (:private :final))
  (:field "wal" "Z" (:private))
  (:method "<init>" "(~String;I~DatabaseErrorHandler;)V" (path flags error-handler) (:private :constructor)
    (dex-invoke-direct this "~SQLiteClosable;" "<init>" "()V")
    (java-set-field "lock" (java-new "~ReentrantLock;" "(Z)V" 1))
    (java-set-field "listeners" (java-new "~ArrayList;" "()V"))
    (java-set-field "path" path)
    (java-set-field "flags" flags)
    (java-set-field "errorHandler"
      (if (dex-if-nez error-handler) error-handler (java-new "~DefaultDatabaseErrorHandler;" "()V"))))
  (:method "open" "()V" () (:private)
    (let ((f (if (dex-if-nez (dex-and-int (java-field "flags") (java-sget "OPEN_READONLY")))
               (dex-sget "~SQLite;" "OPEN_READONLY" "I")
               (dex-sget "~SQLite;" "OPEN_READWRITE" "I"))))
      (when (dex-if-nez (dex-and-int (java-field "flags") (java-sget "CREATE_IF_NECESSARY")))
        (setq f (dex-or-int f (dex-sget "~SQLite;" "OPEN_CREATE" "I"))))
      (when (not (dex-if-nez (dex-invoke-virtual (java-field "path") "~String;" "equals" "(~Object;)Z"
                               (dex-const-string ":memory:"))))
        (dex-invoke-virtual
          (dex-invoke-virtual
            (dex-invoke-virtual (java-new "~File;" "(~String;)V" (java-field "path")) "~File;"
              "getAbsoluteFile" "()~File;") "~File;" "getParentFile" "()~File;") "~File;" "mkdirs" "()Z"))
      (dex-try
        (java-set-field "handle" (dex-invoke-static "~SQLite;" "open" "(~String;I)J" (java-field "path") f))
        (:catch ("~RuntimeException;") e
          (dex-throw (java-new "~SQLiteCantOpenDatabaseException;" "(~String;~Throwable;)V"
                       (java-string "Cannot open database '" ("~String;" (java-field "path")) "': "
                         ("~String;" (dex-invoke-virtual e "~RuntimeException;" "getMessage" "()~String;"))) e))))))
  (:method "handle" "()J" () ()
    (when (dex-if-eqz (dex-cmp-long (java-field "handle") (dex-int-to-long 0)))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "attempt to re-open an already-closed object: SQLiteDatabase: "
                     ("~String;" (java-field "path"))))))
    (java-return (java-field "handle")))
  (:method "withStatement" "(~String;[~Object;~SQLiteDatabase$Use;)~Object;" (sql args use) ()
    :form
    (let ((b 0) (n 0) (b-2 0))
      (block method
        (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "lock" "()V")
        (dex-try
          (let ((s 0))
            (dex-try
              (setq s (dex-invoke-static "~SQLite;" "prepare" "(J~String;)J" (java-self "handle" this) sql))
              (:catch ("~RuntimeException;") e (dex-throw (java-static "translate" e sql))))
            (dex-try
              (progn
                (when (dex-if-nez args)
                  (let* ((i 0))
                    (java-loop ((dex-if-lt i (dex-array-length args)) (setq i (dex-add-int i 1)))
                      (let ((a (dex-aget-object args i)))
                        (if (dex-if-eqz a)
                          (dex-invoke-static "~SQLite;" "bindNull" "(JI)V" s (dex-add-int i 1))
                          (if (java-instance b "[B" a)
                            (dex-invoke-static "~SQLite;" "bindBlob" "(JI[B)V" s (dex-add-int i 1) b)
                            (if (or
                                  (dex-if-nez (dex-instance-of a "~Double;"))
                                  (dex-if-nez (dex-instance-of a "~Float;")))
                              (dex-invoke-static "~SQLite;" "bindDouble" "(JID)V" s (dex-add-int i 1)
                                (dex-invoke-virtual (dex-check-cast "~Number;" a) "~Number;" "doubleValue"
                                  "()D"))
                              (if (java-instance n "~Number;" a)
                                (dex-invoke-static "~SQLite;" "bindLong" "(JIJ)V" s (dex-add-int i 1)
                                  (dex-invoke-virtual n "~Number;" "longValue" "()J"))
                                (if (java-instance b-2 "~Boolean;" a)
                                  (dex-invoke-static "~SQLite;" "bindLong" "(JIJ)V" s (dex-add-int i 1)
                                    (dex-int-to-long (if (dex-if-nez (dex-invoke-virtual b-2 "~Boolean;"
                                                                       "booleanValue" "()Z"))
                                                       1
                                                       0)))
                                  (dex-invoke-static "~SQLite;" "bindString" "(JI~String;)V" s
                                    (dex-add-int i 1) (dex-invoke-virtual a "~Object;" "toString" "()~String;")))))))))))
                (java-return (dex-invoke-interface use "~SQLiteDatabase$Use;" "on" "(J)~Object;" s)))
              (:catch ("~SQLiteException;") e-2 (dex-throw e-2))
              (:catch ("~RuntimeException;") e-3 (dex-throw (java-static "translate" e-3 sql)))
              (:finally (dex-invoke-static "~SQLite;" "finalizeStatement" "(J)V" s))))
          (:finally (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "unlock" "()V"))))))
  (:method "run" "(~String;[~Object;~SQLiteDatabase$Use;)~Object;" (sql args use) ()
    (java-return (java-self "withStatement" this sql args
                   (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
                     (:invoke-static :self "lambda$run$0" "(~SQLiteDatabase$Use;J)~Object;") use))))
  (:method "translate" "(~RuntimeException;~String;)~SQLiteException;" (e sql) (:private :static)
    (let ((m (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;"
               (dex-invoke-virtual e "~RuntimeException;" "getMessage" "()~String;"))))
      (let ((msg (java-string ("~String;" m) ", while compiling: " ("~String;" sql))))
        (when (or
                (or
                  (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                                (dex-const-string "constraint failed")))
                  (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                                (dex-const-string "UNIQUE"))))
                (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                              (dex-const-string "FOREIGN KEY"))))
          (java-return (java-new "~SQLiteConstraintException;" "(~String;)V" msg)))
        (when (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                            (dex-const-string "database is locked")))
          (java-return (java-new "~SQLiteDatabaseLockedException;" "(~String;)V" msg)))
        (when (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                            (dex-const-string "disk I/O")))
          (java-return (java-new "~SQLiteDiskIOException;" "(~String;)V" msg)))
        (when (or
                (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                              (dex-const-string "malformed")))
                (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                              (dex-const-string "not a database"))))
          (java-return (java-new "~SQLiteDatabaseCorruptException;" "(~String;)V" msg)))
        (when (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                            (dex-const-string "readonly")))
          (java-return (java-new "~SQLiteReadOnlyDatabaseException;" "(~String;)V" msg)))
        (when (dex-if-nez (dex-invoke-virtual m "~String;" "contains" "(~CharSequence;)Z"
                            (dex-const-string "full")))
          (java-return (java-new "~SQLiteFullException;" "(~String;)V" msg)))
        (java-return (java-new "~SQLiteException;" "(~String;~Throwable;)V" msg e)))))
  (:method "openDatabase" "(~String;~SQLiteDatabase$CursorFactory;I)~SQLiteDatabase;" (path factory flags)
      (:public :static)
    (java-return (dex-invoke-static :self "openDatabase"
                   "(~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)~SQLiteDatabase;" path
                   factory flags 0)))
  (:method "openDatabase" "(~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)~SQLiteDatabase;"
      (path factory flags error-handler) (:public :static)
    (let ((db (java-new :self "(~String;I~DatabaseErrorHandler;)V" path flags error-handler)))
      (java-self "open" db)
      (java-return db)))
  (:method "openDatabase" "(~File;~SQLiteDatabase$OpenParams;)~SQLiteDatabase;" (path open-params)
      (:public :static)
    (java-return (dex-invoke-static :self "openDatabase"
                   "(~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)~SQLiteDatabase;"
                   (dex-invoke-virtual path "~File;" "getPath" "()~String;") 0
                   (dex-or-int (dex-iget open-params "~SQLiteDatabase$OpenParams;" "openFlags" "I")
                     (java-sget "CREATE_IF_NECESSARY"))
                   (dex-iget-object open-params "~SQLiteDatabase$OpenParams;" "errorHandler"
                     "~DatabaseErrorHandler;"))))
  (:method "openOrCreateDatabase" "(~File;~SQLiteDatabase$CursorFactory;)~SQLiteDatabase;" (file factory)
      (:public :static)
    (java-return (dex-invoke-static :self "openOrCreateDatabase"
                   "(~String;~SQLiteDatabase$CursorFactory;)~SQLiteDatabase;"
                   (dex-invoke-virtual file "~File;" "getPath" "()~String;") factory)))
  (:method "openOrCreateDatabase" "(~String;~SQLiteDatabase$CursorFactory;)~SQLiteDatabase;" (path factory)
      (:public :static)
    (java-return (dex-invoke-static :self "openDatabase"
                   "(~String;~SQLiteDatabase$CursorFactory;I)~SQLiteDatabase;" path factory
                   (java-sget "CREATE_IF_NECESSARY"))))
  (:method "openOrCreateDatabase"
      "(~String;~SQLiteDatabase$CursorFactory;~DatabaseErrorHandler;)~SQLiteDatabase;"
      (path factory error-handler) (:public :static)
    (java-return (dex-invoke-static :self "openDatabase"
                   "(~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)~SQLiteDatabase;" path
                   factory (java-sget "CREATE_IF_NECESSARY") error-handler)))
  (:method "create" "(~SQLiteDatabase$CursorFactory;)~SQLiteDatabase;" (factory) (:public :static)
    (java-return (dex-invoke-static :self "openDatabase"
                   "(~String;~SQLiteDatabase$CursorFactory;I)~SQLiteDatabase;" (dex-const-string ":memory:")
                   factory (java-sget "CREATE_IF_NECESSARY"))))
  (:method "createInMemory" "(~SQLiteDatabase$OpenParams;)~SQLiteDatabase;" (open-params) (:public :static)
    (java-return (dex-invoke-static :self "openDatabase"
                   "(~String;~SQLiteDatabase$CursorFactory;I)~SQLiteDatabase;" (dex-const-string ":memory:") 0
                   (java-sget "CREATE_IF_NECESSARY"))))
  (:method "deleteDatabase" "(~File;)Z" (file) (:public :static)
    (let ((deleted (dex-invoke-virtual file "~File;" "delete" "()Z")))
      (java-for-each (suffix "[~String;" (java-array "[~String;" (dex-const-string "-journal")
                                           (dex-const-string "-shm") (dex-const-string "-wal")))
        (setq deleted (dex-or-int deleted (dex-invoke-virtual
                                            (java-new "~File;" "(~String;)V"
                                              (java-string
                                                ("~String;" (dex-invoke-virtual file "~File;" "getPath"
                                                              "()~String;")) ("~String;" suffix))) "~File;"
                                            "delete" "()Z"))))
      (java-return deleted)))
  (:method "releaseMemory" "()I" () (:public :static) (java-return 0))
  (:get "getPath" "path")
  (:method "isOpen" "()Z" () (:public)
    (java-return (b2i (dex-if-nez (dex-cmp-long (java-field "handle") (dex-int-to-long 0))))))
  (:method "isReadOnly" "()Z" () (:public)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "OPEN_READONLY"))))))
  (:method "isInMemoryDatabase" "()Z" () (:public)
    (java-return (dex-invoke-virtual (java-field "path") "~String;" "equals" "(~Object;)Z"
                   (dex-const-string ":memory:"))))
  (:method "getVersion" "()I" () (:public)
    (java-return (dex-long-to-int (java-self "longForQuery" this (dex-const-string "PRAGMA user_version;")))))
  (:method "setVersion" "(I)V" (version) (:public)
    (dex-invoke-virtual this :self "execSQL" "(~String;)V"
      (java-string "PRAGMA user_version = " ("I" version))))
  (:method "getMaximumSize" "()J" () (:public)
    (java-return (dex-mul-long (java-self "longForQuery" this (dex-const-string "PRAGMA max_page_count;"))
                   (java-self "getPageSize" this))))
  (:method "setMaximumSize" "(J)J" (num-bytes) (:public) (java-return (java-self "getMaximumSize" this)))
  (:method "getPageSize" "()J" () (:public)
    (java-return (java-self "longForQuery" this (dex-const-string "PRAGMA page_size;"))))
  (:method "setPageSize" "(J)V" (num-bytes) (:public)
    (dex-invoke-virtual this :self "execSQL" "(~String;)V" (java-string "PRAGMA page_size = " ("J" num-bytes))))
  (:method "needUpgrade" "(I)Z" (new-version) (:public)
    (java-return (b2i (dex-if-gt new-version (java-self "getVersion" this)))))
  (:method "setLocale" "(~Locale;)V" (locale) (:public))
  (:method "setMaxSqlCacheSize" "(I)V" (cache-size) (:public))
  (:method "setForeignKeyConstraintsEnabled" "(Z)V" (enable) (:public)
    (dex-invoke-virtual this :self "execSQL" "(~String;)V"
      (java-string "PRAGMA foreign_keys = " ("I" (if (dex-if-nez enable) 1 0)))))
  (:method "enableWriteAheadLogging" "()Z" () (:public)
    (when (or (dex-if-nez (java-self "isInMemoryDatabase" this)) (dex-if-nez (java-self "isReadOnly" this)))
      (java-return 0))
    (dex-try-with ((c (dex-invoke-virtual this :self "rawQuery" "(~String;[~String;)~Cursor;"
                        (dex-const-string "PRAGMA journal_mode = WAL") 0)))
      (java-set-field "wal" (b2i (and
                                   (dex-if-nez (dex-invoke-interface c "~Cursor;" "moveToFirst" "()Z"))
                                   (dex-if-nez (dex-invoke-virtual (dex-const-string "wal") "~String;"
                                                 "equalsIgnoreCase" "(~String;)Z"
                                                 (dex-invoke-interface c "~Cursor;" "getString" "(I)~String;"
                                                   0)))))))
    (java-return (java-field "wal")))
  (:method "disableWriteAheadLogging" "()V" () (:public)
    (dex-try-with ((c (dex-invoke-virtual this :self "rawQuery" "(~String;[~String;)~Cursor;"
                        (dex-const-string "PRAGMA journal_mode = DELETE") 0)))
      (dex-invoke-interface c "~Cursor;" "moveToFirst" "()Z"))
    (java-set-field "wal" 0))
  (:get "isWriteAheadLoggingEnabled" "wal")
  (:method "getAttachedDbs" "()~List;" () (:public)
    (let ((out (java-new "~ArrayList;" "()V")))
      (dex-try-with ((c (dex-invoke-virtual this :self "rawQuery" "(~String;[~String;)~Cursor;"
                          (dex-const-string "PRAGMA database_list;") 0)))
        (java-loop ((dex-if-nez (dex-invoke-interface c "~Cursor;" "moveToNext" "()Z")))
          (dex-invoke-virtual out "~ArrayList;" "add" "(~Object;)Z"
            (java-new "~Pair;" "(~Object;~Object;)V"
              (dex-invoke-interface c "~Cursor;" "getString" "(I)~String;" 1)
              (dex-invoke-interface c "~Cursor;" "getString" "(I)~String;" 2)))))
      (java-return out)))
  (:method "isDatabaseIntegrityOk" "()Z" () (:public)
    (dex-try-with ((c (dex-invoke-virtual this :self "rawQuery" "(~String;[~String;)~Cursor;"
                        (dex-const-string "PRAGMA integrity_check(1);") 0)))
      (java-return (b2i (and
                          (dex-if-nez (dex-invoke-interface c "~Cursor;" "moveToFirst" "()Z"))
                          (dex-if-nez (dex-invoke-virtual (dex-const-string "ok") "~String;"
                                        "equalsIgnoreCase" "(~String;)Z"
                                        (dex-invoke-interface c "~Cursor;" "getString" "(I)~String;" 0))))))))
  (:method "isDbLockedByCurrentThread" "()Z" () (:public)
    (java-return (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "isHeldByCurrentThread" "()Z")))
  (:method "isDbLockedByOtherThreads" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-nez (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "isLocked" "()Z"))
                        (not (dex-if-nez (dex-invoke-virtual (java-field "lock") "~ReentrantLock;"
                                           "isHeldByCurrentThread" "()Z")))))))
  (:method "longForQuery" "(~String;)J" (sql) (:private)
    (java-return (dex-invoke-virtual
                   (java-new "~SQLiteStatement;" "(~SQLiteDatabase;~String;[~Object;)V" this sql 0)
                   "~SQLiteStatement;" "simpleQueryForLong" "()J")))
  (:method "onAllReferencesReleased" "()V" () (:protected)
    (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "lock" "()V")
    (dex-try
      (progn
        (when (dex-if-nez (dex-cmp-long (java-field "handle") (dex-int-to-long 0)))
          (dex-invoke-static "~SQLite;" "close" "(J)V" (java-field "handle")))
        (java-set-field "handle" (dex-int-to-long 0)))
      (:finally (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "unlock" "()V"))))
  (:method "beginTransaction" "()V" () (:public)
    (java-self "begin" this 0 (dex-const-string "BEGIN EXCLUSIVE;")))
  (:method "beginTransactionNonExclusive" "()V" () (:public)
    (java-self "begin" this 0 (dex-const-string "BEGIN IMMEDIATE;")))
  (:method "beginTransactionReadOnly" "()V" () (:public)
    (java-self "begin" this 0 (dex-const-string "BEGIN DEFERRED;")))
  (:method "beginTransactionWithListener" "(~SQLiteTransactionListener;)V" (listener) (:public)
    (java-self "begin" this listener (dex-const-string "BEGIN EXCLUSIVE;")))
  (:method "beginTransactionWithListenerNonExclusive" "(~SQLiteTransactionListener;)V" (listener) (:public)
    (java-self "begin" this listener (dex-const-string "BEGIN IMMEDIATE;")))
  (:method "beginTransactionWithListenerReadOnly" "(~SQLiteTransactionListener;)V" (listener) (:public)
    (java-self "begin" this listener (dex-const-string "BEGIN DEFERRED;")))
  (:method "begin" "(~SQLiteTransactionListener;~String;)V" (listener sql) (:private)
    (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "lock" "()V")
    (let ((ok 0))
      (dex-try
        (progn
          (when (dex-if-eqz (java-field "depth"))
            (progn
              (java-self "run" this sql 0
                (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
                  (:invoke-static :self "lambda$begin$1" "(J)~Object;")))
              (java-set-field "markedSuccessful" 0)
              (java-set-field "childFailed" 0)))
          (java-set-field "markedSuccessful" 0)
          (java-set-field "depth" (dex-add-int (java-field "depth") 1))
          (dex-invoke-virtual (java-field "listeners") "~ArrayList;" "add" "(~Object;)Z" listener)
          (when (dex-if-nez listener)
            (dex-invoke-interface listener "~SQLiteTransactionListener;" "onBegin" "()V"))
          (setq ok 1))
        (:finally
          (when (not (dex-if-nez ok))
            (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "unlock" "()V"))))))
  (:method "setTransactionSuccessful" "()V" () (:public)
    (when (dex-if-eqz (java-field "depth"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Cannot perform this operation because there is no current transaction."))))
    (when (dex-if-nez (java-field "markedSuccessful"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string
                     "Cannot perform this operation because the transaction has already been marked successful."))))
    (java-set-field "markedSuccessful" 1))
  (:method "endTransaction" "()V" () (:public)
    (when (or
            (dex-if-eqz (java-field "depth"))
            (not (dex-if-nez (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "isHeldByCurrentThread"
                               "()Z"))))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Cannot perform this operation because there is no current transaction."))))
    (dex-try
      (let ((listener (dex-check-cast "~SQLiteTransactionListener;"
                        (dex-invoke-virtual (java-field "listeners") "~ArrayList;" "remove" "(I)~Object;"
                          (dex-sub-int
                            (dex-invoke-virtual (java-field "listeners") "~ArrayList;" "size" "()I") 1)))))
        (let ((success (b2i (and
                              (dex-if-nez (java-field "markedSuccessful"))
                              (not (dex-if-nez (java-field "childFailed")))))))
          (when (dex-if-nez listener)
            (if (dex-if-nez success)
              (dex-invoke-interface listener "~SQLiteTransactionListener;" "onCommit" "()V")
              (dex-invoke-interface listener "~SQLiteTransactionListener;" "onRollback" "()V")))
          (when (not (dex-if-nez (java-field "markedSuccessful"))) (java-set-field "childFailed" 1))
          (java-set-field "markedSuccessful" 0)
          (if (dex-if-eqz (let* ((%old-1 (java-field "depth")) (%new-2 (dex-sub-int %old-1 1)))
                            (java-set-field "depth" %new-2)
                            %new-2))
            (java-self "run" this
              (if (dex-if-nez success) (dex-const-string "COMMIT;") (dex-const-string "ROLLBACK;")) 0
              (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
                (:invoke-static :self "lambda$endTransaction$2" "(J)~Object;")))
            (java-set-field "markedSuccessful" 0))))
      (:finally (dex-invoke-virtual (java-field "lock") "~ReentrantLock;" "unlock" "()V"))))
  (:method "inTransaction" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-gtz (java-field "depth"))
                        (dex-if-nez (dex-invoke-virtual (java-field "lock") "~ReentrantLock;"
                                      "isHeldByCurrentThread" "()Z"))))))
  (:method "yieldIfContended" "()Z" () (:public) (java-return 0))
  (:method "yieldIfContendedSafely" "()Z" () (:public) (java-return 0))
  (:method "yieldIfContendedSafely" "(J)Z" (sleep-after-yield-delay) (:public) (java-return 0))
  (:method "compileStatement" "(~String;)~SQLiteStatement;" (sql) (:public)
    (java-return (java-new "~SQLiteStatement;" "(~SQLiteDatabase;~String;[~Object;)V" this sql 0)))
  (:method "execSQL" "(~String;)V" (sql) (:public)
    (java-self "run" this sql 0
      (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
        (:invoke-static :self "lambda$execSQL$3" "(J)~Object;"))))
  (:method "execSQL" "(~String;[~Object;)V" (sql bind-args) (:public)
    (java-self "run" this sql bind-args
      (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
        (:invoke-static :self "lambda$execSQL$4" "(J)~Object;"))))
  (:method "execPerConnectionSQL" "(~String;[~Object;)V" (sql bind-args) (:public)
    (dex-invoke-virtual this :self "execSQL" "(~String;[~Object;)V" sql bind-args))
  (:method "validateSql" "(~String;~CancellationSignal;)V" (sql cancellation-signal) (:public)
    (java-self "withStatement" this sql 0
      (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
        (:invoke-static :self "lambda$validateSql$5" "(J)~Object;"))))
  (:method "rawQuery" "(~String;[~String;)~Cursor;" (sql selection-args) (:public)
    (java-return (dex-invoke-virtual this :self "rawQueryWithFactory"
                   "(~SQLiteDatabase$CursorFactory;~String;[~String;~String;~CancellationSignal;)~Cursor;" 0
                   sql selection-args 0 0)))
  (:method "rawQuery" "(~String;[~String;~CancellationSignal;)~Cursor;"
      (sql selection-args cancellation-signal) (:public)
    (java-return (dex-invoke-virtual this :self "rawQueryWithFactory"
                   "(~SQLiteDatabase$CursorFactory;~String;[~String;~String;~CancellationSignal;)~Cursor;" 0
                   sql selection-args 0 cancellation-signal)))
  (:method "rawQueryWithFactory" "(~SQLiteDatabase$CursorFactory;~String;[~String;~String;)~Cursor;"
      (factory sql selection-args edit-table) (:public)
    (java-return (dex-invoke-virtual this :self "rawQueryWithFactory"
                   "(~SQLiteDatabase$CursorFactory;~String;[~String;~String;~CancellationSignal;)~Cursor;"
                   factory sql selection-args edit-table 0)))
  (:method "rawQueryWithFactory"
      "(~SQLiteDatabase$CursorFactory;~String;[~String;~String;~CancellationSignal;)~Cursor;"
      (factory sql selection-args edit-table cancellation-signal) (:public)
    (let ((query (java-new "~SQLiteQuery;" "(~SQLiteDatabase;~String;[~Object;)V" this sql selection-args)))
      (let ((driver (java-new "~SQLiteDatabase$1;" "(~SQLiteDatabase;)V" this)))
        (java-return (if (dex-if-nez factory)
                       (dex-invoke-interface factory "~SQLiteDatabase$CursorFactory;" "newCursor"
                         "(~SQLiteDatabase;~SQLiteCursorDriver;~String;~SQLiteQuery;)~Cursor;" this driver
                         edit-table query)
                       (java-new "~SQLiteCursor;" "(~SQLiteCursorDriver;~String;~SQLiteQuery;)V" driver
                         edit-table query))))))
  (:method "query" "(Z~String;[~String;~String;[~String;~String;~String;~String;~String;)~Cursor;"
      (distinct table columns selection selection-args group-by having order-by limit) (:public)
    (java-return (dex-invoke-virtual this :self "rawQuery" "(~String;[~String;)~Cursor;"
                   (dex-invoke-static "~SQLiteQueryBuilder;" "buildQueryString"
                     "(Z~String;[~String;~String;~String;~String;~String;~String;)~String;" distinct table
                     columns selection group-by having order-by limit) selection-args)))
  (:method "query"
      "(Z~String;[~String;~String;[~String;~String;~String;~String;~String;~CancellationSignal;)~Cursor;"
      (distinct table columns selection selection-args group-by having order-by limit cancellation-signal)
      (:public)
    (java-return (dex-invoke-virtual this :self "query"
                   "(Z~String;[~String;~String;[~String;~String;~String;~String;~String;)~Cursor;" distinct
                   table columns selection selection-args group-by having order-by limit)))
  (:method "queryWithFactory"
      "(~SQLiteDatabase$CursorFactory;Z~String;[~String;~String;[~String;~String;~String;~String;~String;)~Cursor;"
      (cursor-factory distinct table columns selection selection-args group-by having order-by limit)
      (:public)
    (java-return (dex-invoke-virtual this :self "rawQueryWithFactory"
                   "(~SQLiteDatabase$CursorFactory;~String;[~String;~String;)~Cursor;" cursor-factory
                   (dex-invoke-static "~SQLiteQueryBuilder;" "buildQueryString"
                     "(Z~String;[~String;~String;~String;~String;~String;~String;)~String;" distinct table
                     columns selection group-by having order-by limit) selection-args table)))
  (:method "query" "(~String;[~String;~String;[~String;~String;~String;~String;)~Cursor;"
      (table columns selection selection-args group-by having order-by) (:public)
    (java-return (dex-invoke-virtual this :self "query"
                   "(Z~String;[~String;~String;[~String;~String;~String;~String;~String;)~Cursor;" 0 table
                   columns selection selection-args group-by having order-by 0)))
  (:method "query" "(~String;[~String;~String;[~String;~String;~String;~String;~String;)~Cursor;"
      (table columns selection selection-args group-by having order-by limit) (:public)
    (java-return (dex-invoke-virtual this :self "query"
                   "(Z~String;[~String;~String;[~String;~String;~String;~String;~String;)~Cursor;" 0 table
                   columns selection selection-args group-by having order-by limit)))
  (:method "insert" "(~String;~String;~ContentValues;)J" (table null-column-hack values) (:public)
    (dex-try
      (java-return (java-self "insertWithOnConflict" this table null-column-hack values
                     (java-sget "CONFLICT_NONE")))
      (:catch ("~SQLException;") e (java-return (dex-int-to-long -1)))))
  (:method "insertOrThrow" "(~String;~String;~ContentValues;)J" (table null-column-hack values) (:public)
    (java-return (java-self "insertWithOnConflict" this table null-column-hack values
                   (java-sget "CONFLICT_NONE"))))
  (:method "replace" "(~String;~String;~ContentValues;)J" (table null-column-hack initial-values) (:public)
    (dex-try
      (java-return (java-self "insertWithOnConflict" this table null-column-hack initial-values
                     (java-sget "CONFLICT_REPLACE")))
      (:catch ("~SQLException;") e (java-return (dex-int-to-long -1)))))
  (:method "replaceOrThrow" "(~String;~String;~ContentValues;)J" (table null-column-hack initial-values)
      (:public)
    (java-return (java-self "insertWithOnConflict" this table null-column-hack initial-values
                   (java-sget "CONFLICT_REPLACE"))))
  (:method "insertWithOnConflict" "(~String;~String;~ContentValues;I)J"
      (table null-column-hack initial-values conflict-algorithm) (:public)
    (let ((sql (dex-invoke-virtual
                 (dex-invoke-virtual
                   (dex-invoke-virtual
                     (dex-invoke-virtual
                       (java-new "~StringBuilder;" "(~String;)V" (dex-const-string "INSERT"))
                       "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                       (dex-aget-object (java-sget "CONFLICT") conflict-algorithm)) "~StringBuilder;" "append"
                     "(~String;)~StringBuilder;" (dex-const-string " INTO ")) "~StringBuilder;" "append"
                   "(~String;)~StringBuilder;" table) "~StringBuilder;" "append" "(C)~StringBuilder;" 40)))
      (let ((size (if (dex-if-nez initial-values)
                    (dex-invoke-virtual initial-values "~ContentValues;" "size" "()I")
                    0)))
        (let ((args 0))
          (if (dex-if-gtz size)
            (progn
              (setq args (dex-new-array "[~Object;" size))
              (let ((i 0))
                (java-for-each (col "~Set;"
                                 (dex-invoke-virtual initial-values "~ContentValues;" "keySet" "()~Set;")
                                 :as "~String;")
                  (dex-invoke-virtual
                    (dex-invoke-virtual sql "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (if (dex-if-gtz i) (dex-const-string ",") (dex-const-string ""))) "~StringBuilder;"
                    "append" "(~String;)~StringBuilder;" col)
                  (let* ((%array-3 args)
                         (%index-4 (let* ((%old-5 i) (%new-6 (dex-add-int %old-5 1))) (setq i %new-6) %old-5)))
                    (dex-aput-object %array-3 %index-4
                      (dex-invoke-virtual initial-values "~ContentValues;" "get" "(~String;)~Object;" col))))
                (dex-invoke-virtual
                  (dex-invoke-virtual sql "~StringBuilder;" "append" "(C)~StringBuilder;" 41)
                  "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string " VALUES ("))
                (progn
                  (setq i 0)
                  (java-loop ((dex-if-lt i size) (setq i (dex-add-int i 1)))
                    (dex-invoke-virtual sql "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (if (dex-if-gtz i) (dex-const-string ",?") (dex-const-string "?")))))))
            (dex-invoke-virtual
              (dex-invoke-virtual sql "~StringBuilder;" "append" "(~String;)~StringBuilder;" null-column-hack)
              "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string ") VALUES (NULL")))
          (dex-invoke-virtual sql "~StringBuilder;" "append" "(C)~StringBuilder;" 41)
          (java-return (dex-invoke-virtual
                         (java-new "~SQLiteStatement;" "(~SQLiteDatabase;~String;[~Object;)V" this
                           (dex-invoke-virtual sql "~StringBuilder;" "toString" "()~String;") args)
                         "~SQLiteStatement;" "executeInsert" "()J"))))))
  (:method "delete" "(~String;~String;[~String;)I" (table where-clause where-args) (:public)
    (java-return (dex-invoke-virtual
                   (java-new "~SQLiteStatement;" "(~SQLiteDatabase;~String;[~Object;)V" this
                     (java-string "DELETE FROM " ("~String;" table)
                       ("~String;" (if (and
                                         (dex-if-nez where-clause)
                                         (not (dex-if-nez (dex-invoke-virtual where-clause "~String;"
                                                            "isEmpty" "()Z"))))
                                     (java-string " WHERE " ("~String;" where-clause))
                                     (dex-const-string "")))) where-args) "~SQLiteStatement;"
                   "executeUpdateDelete" "()I")))
  (:method "update" "(~String;~ContentValues;~String;[~String;)I" (table values where-clause where-args)
      (:public)
    (java-return (java-self "updateWithOnConflict" this table values where-clause where-args
                   (java-sget "CONFLICT_NONE"))))
  (:method "updateWithOnConflict" "(~String;~ContentValues;~String;[~String;I)I"
      (table values where-clause where-args conflict-algorithm) (:public)
    (when (or (dex-if-eqz values) (dex-if-nez (dex-invoke-virtual values "~ContentValues;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "Empty values"))))
    (let ((sql (dex-invoke-virtual
                 (dex-invoke-virtual
                   (dex-invoke-virtual
                     (dex-invoke-virtual
                       (java-new "~StringBuilder;" "(~String;)V" (dex-const-string "UPDATE"))
                       "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                       (dex-aget-object (java-sget "CONFLICT") conflict-algorithm)) "~StringBuilder;" "append"
                     "(C)~StringBuilder;" 32) "~StringBuilder;" "append" "(~String;)~StringBuilder;" table)
                 "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string " SET "))))
      (let ((set-values-size (dex-invoke-virtual values "~ContentValues;" "size" "()I")))
        (let ((bind-args-size (if (dex-if-eqz where-args)
                                set-values-size
                                (dex-add-int set-values-size (dex-array-length where-args)))))
          (let ((args (dex-new-array "[~Object;" bind-args-size)))
            (let ((i 0))
              (java-for-each (col "~Set;" (dex-invoke-virtual values "~ContentValues;" "keySet" "()~Set;")
                               :as "~String;")
                (dex-invoke-virtual
                  (dex-invoke-virtual sql "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                    (if (dex-if-gtz i) (dex-const-string ",") (dex-const-string ""))) "~StringBuilder;"
                  "append" "(~String;)~StringBuilder;" col)
                (let* ((%array-3 args)
                       (%index-4 (let* ((%old-5 i) (%new-6 (dex-add-int %old-5 1))) (setq i %new-6) %old-5)))
                  (dex-aput-object %array-3 %index-4
                    (dex-invoke-virtual values "~ContentValues;" "get" "(~String;)~Object;" col)))
                (dex-invoke-virtual sql "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                  (dex-const-string "=?")))
              (when (dex-if-nez where-args)
                (progn
                  (setq i set-values-size)
                  (java-loop ((dex-if-lt i bind-args-size) (setq i (dex-add-int i 1)))
                    (let* ((%array-10 args) (%index-11 i))
                      (dex-aput-object %array-10 %index-11
                        (dex-aget-object where-args (dex-sub-int i set-values-size)))))))
              (when (and
                      (dex-if-nez where-clause)
                      (not (dex-if-nez (dex-invoke-virtual where-clause "~String;" "isEmpty" "()Z"))))
                (dex-invoke-virtual
                  (dex-invoke-virtual sql "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                    (dex-const-string " WHERE ")) "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                  where-clause))
              (java-return (dex-invoke-virtual
                             (java-new "~SQLiteStatement;" "(~SQLiteDatabase;~String;[~Object;)V" this
                               (dex-invoke-virtual sql "~StringBuilder;" "toString" "()~String;") args)
                             "~SQLiteStatement;" "executeUpdateDelete" "()I"))))))))
  (:method "findEditTable" "(~String;)~String;" (tables) (:public :static)
    (let ((spacepos (dex-invoke-virtual tables "~String;" "indexOf" "(I)I" 32)))
      (let ((commapos (dex-invoke-virtual tables "~String;" "indexOf" "(I)I" 44)))
        (when (and (dex-if-gtz spacepos) (or (dex-if-lt spacepos commapos) (dex-if-ltz commapos)))
          (java-return (dex-invoke-virtual tables "~String;" "substring" "(II)~String;" 0 spacepos)))
        (when (and (dex-if-gtz commapos) (or (dex-if-lt commapos spacepos) (dex-if-ltz spacepos)))
          (java-return (dex-invoke-virtual tables "~String;" "substring" "(II)~String;" 0 commapos)))
        (java-return tables))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "SQLiteDatabase: " ("~String;" (java-field "path")))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CONFLICT" (java-array "[~String;" (dex-const-string "") (dex-const-string " OR ROLLBACK ")
                            (dex-const-string " OR ABORT ") (dex-const-string " OR FAIL ")
                            (dex-const-string " OR IGNORE ") (dex-const-string " OR REPLACE "))))
  (:method "lambda$run$0" "(~SQLiteDatabase$Use;J)~Object;" (use s) (:private :static :synthetic)
    (java-loop ((dex-if-eq (dex-invoke-static "~SQLite;" "step" "(J)I" s) (dex-sget "~SQLite;" "ROW" "I"))))
    (java-return (dex-invoke-interface use "~SQLiteDatabase$Use;" "on" "(J)~Object;" s)))
  (:method "lambda$begin$1" "(J)~Object;" (s) (:private :static :synthetic) (java-return 0))
  (:method "lambda$endTransaction$2" "(J)~Object;" (s) (:private :static :synthetic) (java-return 0))
  (:method "lambda$execSQL$3" "(J)~Object;" (s) (:private :static :synthetic) (java-return 0))
  (:method "lambda$execSQL$4" "(J)~Object;" (s) (:private :static :synthetic) (java-return 0))
  (:method "lambda$validateSql$5" "(J)~Object;" (s) (:private :static :synthetic) (java-return 0)))
(java-class "~SQLiteDatabase$CursorFactory;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~SQLiteDatabase;")
  (:method "newCursor" "(~SQLiteDatabase;~SQLiteCursorDriver;~String;~SQLiteQuery;)~Cursor;"
      (db master-query edit-table query) (:public :abstract)))
(java-class "~SQLiteDatabase$Use;"
  (:super "~Object;" :access (:static :abstract :interface) :source t :outer "~SQLiteDatabase;")
  (:method "on" "(J)~Object;" (statement) (:public :abstract)))
(java-class "~SQLiteDatabase$OpenParams;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~SQLiteDatabase;")
  (:field "openFlags" "I" (:final))
  (:field "errorHandler" "~DatabaseErrorHandler;" (:final))
  (:method "<init>" "(~SQLiteDatabase$OpenParams$Builder;)V" (b) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "openFlags" (dex-iget b "~SQLiteDatabase$OpenParams$Builder;" "flags" "I"))
    (java-set-field "errorHandler"
      (dex-iget-object b "~SQLiteDatabase$OpenParams$Builder;" "errorHandler" "~DatabaseErrorHandler;")))
  (:get "getOpenFlags" "openFlags")
  (:get "getErrorHandler" "errorHandler"))
(java-class "~SQLiteDatabase$OpenParams$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~SQLiteDatabase$OpenParams;")
  (:field "flags" "I" (:private))
  (:field "errorHandler" "~DatabaseErrorHandler;" (:private))
  (:super-init "()V" ())
  (:method "<init>" "(~SQLiteDatabase$OpenParams;)V" (params) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "flags" (dex-iget params "~SQLiteDatabase$OpenParams;" "openFlags" "I"))
    (java-set-field "errorHandler"
      (dex-iget-object params "~SQLiteDatabase$OpenParams;" "errorHandler" "~DatabaseErrorHandler;")))
  (:method "setOpenFlags" "(I)~SQLiteDatabase$OpenParams$Builder;" (open-flags) (:public)
    (java-set-field "flags" open-flags)
    (java-return this))
  (:method "addOpenFlags" "(I)~SQLiteDatabase$OpenParams$Builder;" (open-flags) (:public)
    (java-set-field "flags" (dex-or-int (java-field "flags") open-flags))
    (java-return this))
  (:method "removeOpenFlags" "(I)~SQLiteDatabase$OpenParams$Builder;" (open-flags) (:public)
    (java-set-field "flags" (dex-and-int (java-field "flags") (dex-not-int open-flags)))
    (java-return this))
  (:method "setErrorHandler" "(~DatabaseErrorHandler;)~SQLiteDatabase$OpenParams$Builder;" (error-handler)
      (:public)
    (java-set-field "errorHandler" error-handler)
    (java-return this))
  (:method "setCursorFactory" "(~SQLiteDatabase$CursorFactory;)~SQLiteDatabase$OpenParams$Builder;"
      (cursor-factory) (:public)
    (java-return this))
  (:method "setLookasideConfig" "(II)~SQLiteDatabase$OpenParams$Builder;" (slot-size slot-count) (:public)
    (java-return this))
  (:method "setIdleConnectionTimeout" "(J)~SQLiteDatabase$OpenParams$Builder;" (idle-connection-timeout-ms)
      (:public)
    (java-return this))
  (:method "setJournalMode" "(~String;)~SQLiteDatabase$OpenParams$Builder;" (journal-mode) (:public)
    (java-return this))
  (:method "setSynchronousMode" "(~String;)~SQLiteDatabase$OpenParams$Builder;" (sync-mode) (:public)
    (java-return this))
  (:method "build" "()~SQLiteDatabase$OpenParams;" () (:public)
    (java-return (java-new "~SQLiteDatabase$OpenParams;" "(~SQLiteDatabase$OpenParams$Builder;)V" this))))
(java-class "~SQLiteDatabase$1;"
  (:super "~Object;" :interfaces ("~SQLiteCursorDriver;") :source t)
  (:field "this$0" "~SQLiteDatabase;" (:final :synthetic))
  (:method "<init>" "(~SQLiteDatabase;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "query" "(~SQLiteDatabase$CursorFactory;[~String;)~Cursor;" (f bind-args) (:public)
    (java-return 0))
  (:method "cursorDeactivated" "()V" () (:public))
  (:method "cursorRequeried" "(~Cursor;)V" (cursor) (:public))
  (:method "cursorClosed" "()V" () (:public))
  (:method "setBindArguments" "([~String;)V" (bind-args) (:public)))
(java-class "~SQLiteDatabaseCorruptException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteDatabaseLockedException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "Landroid/database/sqlite/SQLiteDatatypeMismatchException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteDiskIOException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteDoneException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteException;"
  (:super "~SQLException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteFullException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "Landroid/database/sqlite/SQLiteMisuseException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteOpenHelper;"
  (:super "~Object;" :interfaces ("Ljava/lang/AutoCloseable;") :access (:public :abstract) :source t)
  (:field "context" "~Context;" (:private :final))
  (:field "name" "~String;" (:private :final))
  (:fields "I" (:private :final) "version" "minimumSupportedVersion")
  (:field "factory" "~SQLiteDatabase$CursorFactory;" (:private :final))
  (:field "errorHandler" "~DatabaseErrorHandler;" (:private :final))
  (:field "database" "~SQLiteDatabase;" (:private))
  (:fields "Z" (:private) "initializing" "wal")
  (:field "params" "~SQLiteDatabase$OpenParams;" (:private))
  (:method "<init>" "(~Context;~String;~SQLiteDatabase$CursorFactory;I)V" (context name factory version)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>"
      "(~Context;~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)V" context name factory version
      0))
  (:method "<init>" "(~Context;~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)V"
      (context name factory version error-handler) (:public :constructor)
    (dex-invoke-direct this :self "<init>"
      "(~Context;~String;~SQLiteDatabase$CursorFactory;II~DatabaseErrorHandler;)V" context name factory
      version 0 error-handler))
  (:method "<init>" "(~Context;~String;I~SQLiteDatabase$OpenParams;)V" (context name version open-params)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>"
      "(~Context;~String;~SQLiteDatabase$CursorFactory;II~DatabaseErrorHandler;)V" context name 0 version 0
      (dex-invoke-virtual open-params "~SQLiteDatabase$OpenParams;" "getErrorHandler"
        "()~DatabaseErrorHandler;"))
    (java-set-field "params" open-params))
  (:method "<init>" "(~Context;~String;~SQLiteDatabase$CursorFactory;II~DatabaseErrorHandler;)V"
      (context name factory version minimum-supported-version error-handler) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-lt version 1)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Version must be >= 1, was " ("I" version)))))
    (java-set-field "context" context)
    (java-set-field "name" name)
    (java-set-field "factory" factory)
    (java-set-field "version" version)
    (java-set-field "minimumSupportedVersion"
      (dex-invoke-static "~Math;" "max" "(II)I" 0 minimum-supported-version))
    (java-set-field "errorHandler" error-handler))
  (:get "getDatabaseName" "name")
  (:method "setWriteAheadLoggingEnabled" "(Z)V" (enabled) (:public)
    (let ((%monitor-1 this))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (progn
          (java-set-field "wal" enabled)
          (when (and
                  (dex-if-nez (java-field "database"))
                  (dex-if-nez (dex-invoke-virtual (java-field "database") "~SQLiteDatabase;" "isOpen" "()Z")))
            (if (dex-if-nez enabled)
              (dex-invoke-virtual (java-field "database") "~SQLiteDatabase;" "enableWriteAheadLogging" "()Z")
              (dex-invoke-virtual (java-field "database") "~SQLiteDatabase;" "disableWriteAheadLogging" "()V"))))
        (dex-monitor-exit %monitor-1))))
  (:method "setLookasideConfig" "(II)V" (slot-size slot-count) (:public))
  (:set "setOpenParams" "params" open-params)
  (:method "setIdleConnectionTimeout" "(J)V" (idle-connection-timeout-ms) (:public))
  (:method "getWritableDatabase" "()~SQLiteDatabase;" () (:public)
    (let ((%monitor-1 this))
      (dex-monitor-enter %monitor-1)
      (unwind-protect (java-return (java-self "getDatabaseLocked" this 1)) (dex-monitor-exit %monitor-1))))
  (:method "getReadableDatabase" "()~SQLiteDatabase;" () (:public)
    (let ((%monitor-1 this))
      (dex-monitor-enter %monitor-1)
      (unwind-protect (java-return (java-self "getDatabaseLocked" this 0)) (dex-monitor-exit %monitor-1))))
  (:method "getDatabaseLocked" "(Z)~SQLiteDatabase;" (writable) (:private)
    (when (and
            (dex-if-nez (java-field "database"))
            (dex-if-nez (dex-invoke-virtual (java-field "database") "~SQLiteDatabase;" "isOpen" "()Z")))
      (java-return (java-field "database")))
    (when (dex-if-nez (java-field "initializing"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "getDatabase called recursively"))))
    (let ((db 0))
      (dex-try
        (progn
          (java-set-field "initializing" 1)
          (if (dex-if-eqz (java-field "name"))
            (setq db (dex-invoke-static "~SQLiteDatabase;" "create"
                       "(~SQLiteDatabase$CursorFactory;)~SQLiteDatabase;" 0))
            (let ((path (dex-invoke-virtual
                          (dex-invoke-virtual (java-field "context") "~Context;" "getDatabasePath"
                            "(~String;)~File;" (java-field "name")) "~File;" "getPath" "()~String;")))
              (setq db (dex-invoke-static "~SQLiteDatabase;" "openDatabase"
                         "(~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)~SQLiteDatabase;"
                         path (java-field "factory") (dex-sget "~SQLiteDatabase;" "CREATE_IF_NECESSARY" "I")
                         (java-field "errorHandler")))))
          (java-self "onConfigure" this db)
          (when (dex-if-nez (java-field "wal"))
            (dex-invoke-virtual db "~SQLiteDatabase;" "enableWriteAheadLogging" "()Z"))
          (let ((current (dex-invoke-virtual db "~SQLiteDatabase;" "getVersion" "()I")))
            (when (dex-if-ne current (java-field "version"))
              (progn
                (when (and (dex-if-gtz current) (dex-if-lt current (java-field "minimumSupportedVersion")))
                  (progn
                    (dex-invoke-virtual db "~SQLiteDatabase;" "close" "()V")
                    (dex-invoke-virtual (java-field "context") "~Context;" "deleteDatabase" "(~String;)Z"
                      (java-field "name"))
                    (setq db (dex-invoke-static "~SQLiteDatabase;" "openDatabase"
                               "(~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)~SQLiteDatabase;"
                               (dex-invoke-virtual
                                 (dex-invoke-virtual (java-field "context") "~Context;" "getDatabasePath"
                                   "(~String;)~File;" (java-field "name")) "~File;" "getPath" "()~String;")
                               (java-field "factory") (dex-sget "~SQLiteDatabase;" "CREATE_IF_NECESSARY" "I")
                               (java-field "errorHandler")))
                    (java-self "onConfigure" this db)
                    (setq current 0)))
                (dex-invoke-virtual db "~SQLiteDatabase;" "beginTransaction" "()V")
                (dex-try
                  (progn
                    (if (dex-if-eqz current)
                      (java-self "onCreate" this db)
                      (if (dex-if-gt current (java-field "version"))
                        (java-self "onDowngrade" this db current (java-field "version"))
                        (java-self "onUpgrade" this db current (java-field "version"))))
                    (dex-invoke-virtual db "~SQLiteDatabase;" "setVersion" "(I)V" (java-field "version"))
                    (dex-invoke-virtual db "~SQLiteDatabase;" "setTransactionSuccessful" "()V"))
                  (:finally (dex-invoke-virtual db "~SQLiteDatabase;" "endTransaction" "()V")))))
            (java-self "onOpen" this db)
            (java-set-field "database" db)
            (java-return db)))
        (:finally
          (java-set-field "initializing" 0)
          (when (and (dex-if-nez db) (dex-if-ne db (java-field "database")))
            (dex-invoke-virtual db "~SQLiteDatabase;" "close" "()V"))))))
  (:method "close" "()V" () (:public :synchronized)
    (when (dex-if-nez (java-field "initializing"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Closed during initialization"))))
    (when (and
            (dex-if-nez (java-field "database"))
            (dex-if-nez (dex-invoke-virtual (java-field "database") "~SQLiteDatabase;" "isOpen" "()Z")))
      (progn
        (dex-invoke-virtual (java-field "database") "~SQLiteDatabase;" "close" "()V")
        (java-set-field "database" 0))))
  (:method "onConfigure" "(~SQLiteDatabase;)V" (db) (:public))
  (:method "onBeforeDelete" "(~SQLiteDatabase;)V" (db) (:public))
  (:method "onCreate" "(~SQLiteDatabase;)V" (db) (:public :abstract))
  (:method "onUpgrade" "(~SQLiteDatabase;II)V" (db old-version new-version) (:public :abstract))
  (:method "onDowngrade" "(~SQLiteDatabase;II)V" (db old-version new-version) (:public)
    (dex-throw (java-new "~SQLiteException;" "(~String;)V"
                 (java-string "Can't downgrade database from version " ("I" old-version) " to "
                   ("I" new-version)))))
  (:method "onOpen" "(~SQLiteDatabase;)V" (db) (:public)))
(java-class "Landroid/database/sqlite/SQLiteOutOfMemoryException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteProgram;"
  (:super "~SQLiteClosable;" :access (:public :abstract) :source t)
  (:field "database" "~SQLiteDatabase;" (:final))
  (:field "sql" "~String;" (:final))
  (:field "args" "[~Object;" (:final))
  (:field "readOnly" "Z" (:final))
  (:field "columns" "[~String;" (:private :final))
  (:method "<init>" "(~SQLiteDatabase;~String;[~Object;)V" (db sql bind-args) (:constructor)
    (dex-invoke-direct this "~SQLiteClosable;" "<init>" "()V")
    (java-set-field "database" db)
    (java-set-field "sql" (dex-invoke-virtual sql "~String;" "trim" "()~String;"))
    (let ((count (dex-new-array "[I" 1)))
      (let ((ro (dex-new-array "[Z" 1)))
        (let ((names (dex-new-array "[[~String;" 1)))
          (dex-invoke-virtual db "~SQLiteDatabase;" "withStatement"
            "(~String;[~Object;~SQLiteDatabase$Use;)~Object;" (java-field "sql") 0
            (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
              (:invoke-static :self "lambda$new$0" "([I[Z[[~String;J)~Object;") count ro names))
          (java-set-field "args" (dex-new-array "[~Object;" (dex-aget count 0)))
          (java-set-field "readOnly" (dex-aget-boolean ro 0))
          (java-set-field "columns" (dex-aget-object names 0))
          (when (dex-if-nez bind-args)
            (progn
              (when (dex-if-gt (dex-array-length bind-args) (dex-array-length (java-field "args")))
                (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                             (java-string "Too many bind arguments.  " ("I" (dex-array-length bind-args))
                               " arguments were provided but the statement needs "
                               ("I" (dex-array-length (java-field "args"))) " arguments."))))
              (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" bind-args 0
                (java-field "args") 0 (dex-array-length bind-args))))))))
  (:get "getDatabase" "database" (:final))
  (:get "getSql" "sql" (:final))
  (:get "getColumnNames" "columns" (:final))
  (:method "getUniqueId" "()I" () (:public :final) (java-return -1))
  (:method "bind" "(I~Object;)V" (index value) (:private)
    (when (or (dex-if-lt index 1) (dex-if-gt index (dex-array-length (java-field "args"))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Cannot bind argument at index " ("I" index)
                     " because the index is out of range.  The statement has "
                     ("I" (dex-array-length (java-field "args"))) " parameters."))))
    (let* ((%array-1 (java-field "args")) (%index-2 (dex-sub-int index 1)))
      (dex-aput-object %array-1 %index-2 value)))
  (:method "bindNull" "(I)V" (index) (:public) (java-self "bind" this index 0))
  (:method "bindLong" "(IJ)V" (index value) (:public)
    (java-self "bind" this index (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" value)))
  (:method "bindDouble" "(ID)V" (index value) (:public)
    (java-self "bind" this index (dex-invoke-static "~Double;" "valueOf" "(D)~Double;" value)))
  (:method "bindString" "(I~String;)V" (index value) (:public)
    (when (dex-if-eqz value)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "the bind value at index " ("I" index) " is null"))))
    (java-self "bind" this index value))
  (:method "bindBlob" "(I[B)V" (index value) (:public)
    (when (dex-if-eqz value)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "the bind value at index " ("I" index) " is null"))))
    (java-self "bind" this index value))
  (:method "clearBindings" "()V" () (:public)
    (dex-invoke-static "~Arrays;" "fill" "([~Object;~Object;)V" (java-field "args") 0))
  (:method "bindAllArgsAsStrings" "([~String;)V" (bind-args) (:public)
    (when (dex-if-nez bind-args)
      (let* ((i (dex-array-length bind-args)))
        (java-loop ((dex-if-nez i) (setq i (dex-sub-int i 1)))
          (java-self "bindString" this i (dex-aget-object bind-args (dex-sub-int i 1)))))))
  (:method "onAllReferencesReleased" "()V" () (:protected) (java-self "clearBindings" this))
  (:method "lambda$new$0" "([I[Z[[~String;J)~Object;" (count ro names statement) (:private :static :synthetic)
    (let* ((%array-1 count) (%index-2 0))
      (dex-aput %array-1 %index-2 (dex-invoke-static "~SQLite;" "parameterCount" "(J)I" statement)))
    (let* ((%array-3 ro) (%index-4 0))
      (dex-aput-boolean %array-3 %index-4 (dex-invoke-static "~SQLite;" "readOnly" "(J)Z" statement)))
    (let ((n (dex-invoke-static "~SQLite;" "columnCount" "(J)I" statement)))
      (let* ((%array-5 names) (%index-6 0)) (dex-aput-object %array-5 %index-6 (dex-new-array "[~String;" n)))
      (let* ((i 0))
        (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
          (let* ((%array-9 (dex-aget-object names 0)) (%index-10 i))
            (dex-aput-object %array-9 %index-10
              (dex-invoke-static "~SQLite;" "columnName" "(JI)~String;" statement i)))))
      (java-return 0))))
(java-class "~SQLiteQuery;"
  (:super "~SQLiteProgram;" :access (:public :final) :source t)
  (:super-init "(~SQLiteDatabase;~String;[~Object;)V" (db query args) (:constructor))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "SQLiteQuery: "
                   ("~String;" (dex-iget-object this "~SQLiteProgram;" "sql" "~String;"))))))
(java-class "~SQLiteQueryBuilder;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "buildQueryString" "(Z~String;[~String;~String;~String;~String;~String;~String;)~String;"
      (distinct tables columns where group-by having order-by limit) (:public :static)
    (when (and
            (and
              (or (dex-if-eqz group-by) (dex-if-nez (dex-invoke-virtual group-by "~String;" "isEmpty" "()Z")))
              (dex-if-nez having))
            (not (dex-if-nez (dex-invoke-virtual having "~String;" "isEmpty" "()Z"))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "HAVING clauses are only permitted when using a groupBy clause"))))
    (let ((q (dex-invoke-virtual (java-new "~StringBuilder;" "(I)V" 120) "~StringBuilder;" "append"
               "(~String;)~StringBuilder;" (dex-const-string "SELECT "))))
      (when (dex-if-nez distinct)
        (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;"
          (dex-const-string "DISTINCT ")))
      (if (and (dex-if-nez columns) (dex-if-nez (dex-array-length columns)))
        (progn
          (let* ((i 0))
            (java-loop ((dex-if-lt i (dex-array-length columns)) (setq i (dex-add-int i 1)))
              (dex-invoke-virtual
                (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                  (if (dex-if-gtz i) (dex-const-string ", ") (dex-const-string ""))) "~StringBuilder;"
                "append" "(~String;)~StringBuilder;" (dex-aget-object columns i))))
          (dex-invoke-virtual q "~StringBuilder;" "append" "(C)~StringBuilder;" 32))
        (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string "* ")))
      (dex-invoke-virtual
        (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;"
          (dex-const-string "FROM ")) "~StringBuilder;" "append" "(~String;)~StringBuilder;" tables)
      (when (and (dex-if-nez where) (not (dex-if-nez (dex-invoke-virtual where "~String;" "isEmpty" "()Z"))))
        (dex-invoke-virtual
          (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;"
            (dex-const-string " WHERE ")) "~StringBuilder;" "append" "(~String;)~StringBuilder;" where))
      (when (and
              (dex-if-nez group-by)
              (not (dex-if-nez (dex-invoke-virtual group-by "~String;" "isEmpty" "()Z"))))
        (dex-invoke-virtual
          (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;"
            (dex-const-string " GROUP BY ")) "~StringBuilder;" "append" "(~String;)~StringBuilder;" group-by))
      (when (and
              (dex-if-nez having)
              (not (dex-if-nez (dex-invoke-virtual having "~String;" "isEmpty" "()Z"))))
        (dex-invoke-virtual
          (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;"
            (dex-const-string " HAVING ")) "~StringBuilder;" "append" "(~String;)~StringBuilder;" having))
      (when (and
              (dex-if-nez order-by)
              (not (dex-if-nez (dex-invoke-virtual order-by "~String;" "isEmpty" "()Z"))))
        (dex-invoke-virtual
          (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;"
            (dex-const-string " ORDER BY ")) "~StringBuilder;" "append" "(~String;)~StringBuilder;" order-by))
      (when (and (dex-if-nez limit) (not (dex-if-nez (dex-invoke-virtual limit "~String;" "isEmpty" "()Z"))))
        (dex-invoke-virtual
          (dex-invoke-virtual q "~StringBuilder;" "append" "(~String;)~StringBuilder;"
            (dex-const-string " LIMIT ")) "~StringBuilder;" "append" "(~String;)~StringBuilder;" limit))
      (java-return (dex-invoke-virtual q "~StringBuilder;" "toString" "()~String;")))))
(java-class "~SQLiteReadOnlyDatabaseException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteStatement;"
  (:super "~SQLiteProgram;" :access (:public :final) :source t)
  (:super-init "(~SQLiteDatabase;~String;[~Object;)V" (db sql bind-args) (:constructor))
  (:method "execute" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object this "~SQLiteProgram;" "database" "~SQLiteDatabase;")
      "~SQLiteDatabase;" "run" "(~String;[~Object;~SQLiteDatabase$Use;)~Object;"
      (dex-iget-object this "~SQLiteProgram;" "sql" "~String;")
      (dex-iget-object this "~SQLiteProgram;" "args" "[~Object;")
      (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
        (:invoke-static :self "lambda$execute$0" "(J)~Object;"))))
  (:method "executeUpdateDelete" "()I" () (:public)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Integer;"
                     (dex-invoke-virtual
                       (dex-iget-object this "~SQLiteProgram;" "database" "~SQLiteDatabase;")
                       "~SQLiteDatabase;" "run" "(~String;[~Object;~SQLiteDatabase$Use;)~Object;"
                       (dex-iget-object this "~SQLiteProgram;" "sql" "~String;")
                       (dex-iget-object this "~SQLiteProgram;" "args" "[~Object;")
                       (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
                         (:invoke-direct :self "lambda$executeUpdateDelete$1" "(J)~Integer;") this)))
                   "~Integer;" "intValue" "()I")))
  (:method "executeInsert" "()J" () (:public)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Long;" (dex-invoke-virtual
                                              (dex-iget-object this "~SQLiteProgram;" "database"
                                                "~SQLiteDatabase;") "~SQLiteDatabase;" "run"
                                              "(~String;[~Object;~SQLiteDatabase$Use;)~Object;"
                                              (dex-iget-object this "~SQLiteProgram;" "sql" "~String;")
                                              (dex-iget-object this "~SQLiteProgram;" "args" "[~Object;")
                                              (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
                                                (:invoke-direct :self "lambda$executeInsert$2" "(J)~Long;")
                                                this))) "~Long;" "longValue" "()J")))
  (:method "simpleQueryForLong" "()J" () (:public)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Long;" (dex-invoke-virtual
                                              (dex-iget-object this "~SQLiteProgram;" "database"
                                                "~SQLiteDatabase;") "~SQLiteDatabase;" "withStatement"
                                              "(~String;[~Object;~SQLiteDatabase$Use;)~Object;"
                                              (dex-iget-object this "~SQLiteProgram;" "sql" "~String;")
                                              (dex-iget-object this "~SQLiteProgram;" "args" "[~Object;")
                                              (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
                                                (:invoke-static :self "lambda$simpleQueryForLong$3"
                                                  "(J)~Long;")))) "~Long;" "longValue" "()J")))
  (:method "simpleQueryForString" "()~String;" () (:public)
    (java-return (dex-check-cast "~String;"
                   (dex-invoke-virtual (dex-iget-object this "~SQLiteProgram;" "database" "~SQLiteDatabase;")
                     "~SQLiteDatabase;" "withStatement" "(~String;[~Object;~SQLiteDatabase$Use;)~Object;"
                     (dex-iget-object this "~SQLiteProgram;" "sql" "~String;")
                     (dex-iget-object this "~SQLiteProgram;" "args" "[~Object;")
                     (dex-invoke-custom "~SQLiteDatabase$Use;" "on" "(J)~Object;"
                       (:invoke-static :self "lambda$simpleQueryForString$4" "(J)~String;"))))))
  (:method "simpleQueryForBlobFileDescriptor" "()Landroid/os/ParcelFileDescriptor;" () (:public)
    (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "snx: blob file descriptors"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "SQLiteProgram: "
                   ("~String;" (dex-iget-object this "~SQLiteProgram;" "sql" "~String;")))))
  (:method "lambda$execute$0" "(J)~Object;" (s) (:private :static :synthetic) (java-return 0))
  (:method "lambda$executeUpdateDelete$1" "(J)~Integer;" (s) (:private :synthetic)
    (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                   (dex-invoke-static "~SQLite;" "changes" "(J)I"
                     (dex-invoke-virtual
                       (dex-iget-object this "~SQLiteProgram;" "database" "~SQLiteDatabase;")
                       "~SQLiteDatabase;" "handle" "()J")))))
  (:method "lambda$executeInsert$2" "(J)~Long;" (s) (:private :synthetic)
    (java-return (dex-invoke-static "~Long;" "valueOf" "(J)~Long;"
                   (if (dex-if-gtz (dex-invoke-static "~SQLite;" "changes" "(J)I"
                                     (dex-invoke-virtual
                                       (dex-iget-object this "~SQLiteProgram;" "database" "~SQLiteDatabase;")
                                       "~SQLiteDatabase;" "handle" "()J")))
                     (dex-invoke-static "~SQLite;" "lastInsertRowId" "(J)J"
                       (dex-invoke-virtual
                         (dex-iget-object this "~SQLiteProgram;" "database" "~SQLiteDatabase;")
                         "~SQLiteDatabase;" "handle" "()J"))
                     -1))))
  (:method "lambda$simpleQueryForLong$3" "(J)~Long;" (s) (:private :static :synthetic)
    (when (dex-if-ne (dex-invoke-static "~SQLite;" "step" "(J)I" s) (dex-sget "~SQLite;" "ROW" "I"))
      (dex-throw (java-new "~SQLiteDoneException;" "()V")))
    (java-return (dex-invoke-static "~Long;" "valueOf" "(J)~Long;"
                   (dex-invoke-static "~SQLite;" "columnLong" "(JI)J" s 0))))
  (:method "lambda$simpleQueryForString$4" "(J)~String;" (s) (:private :static :synthetic)
    (when (dex-if-ne (dex-invoke-static "~SQLite;" "step" "(J)I" s) (dex-sget "~SQLite;" "ROW" "I"))
      (dex-throw (java-new "~SQLiteDoneException;" "()V")))
    (java-return (dex-invoke-static "~SQLite;" "columnString" "(JI)~String;" s 0))))
(java-class "Landroid/database/sqlite/SQLiteTableLockedException;"
  (:super "~SQLiteException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (error))
  (:super-init "(~String;~Throwable;)V" (error cause)))
(java-class "~SQLiteTransactionListener;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "onBegin" "()V" () (:public :abstract))
  (:method "onCommit" "()V" () (:public :abstract))
  (:method "onRollback" "()V" () (:public :abstract)))
