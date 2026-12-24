;;;; android-util.lisp - Java classes of android-util, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/util/" "AttributeSet" "Base64" "DisplayMetrics" "EventLog" "Half" "JsonReader" "JsonReader$Scope"
    "JsonToken" "JsonWriter" "JsonWriter$Scope" "Log" "LruCache" "MalformedJsonException" "Pair" "Patterns"
    "Printer" "Property" "Range" "Rational" "Size" "SizeF" "SparseArray" "SparseBooleanArray" "SparseIntArray"
    "SparseLongArray" "StateSet" "TypedValue" "Xml" "Xml$TextParser" "Xml$TextSerializer")
  ("java/io/" "Closeable" "File" "FileInputStream" "FileOutputStream" "FilterOutputStream" "IOException"
    "InputStream" "OutputStream" "PrintStream" "PrintWriter" "Reader" "StringWriter" "Writer")
  ("java/lang/" "Boolean" "CharSequence" "Class" "Cloneable" "Comparable" "Double" "Enum" "Exception" "Float"
    "IllegalArgumentException" "IllegalStateException" "Integer" "Long" "Math" "NullPointerException" "Number"
    "NumberFormatException" "Object" "RuntimeException" "String" "StringBuilder" "System" "Throwable")
  ("java/nio/charset/" "Charset" "StandardCharsets")
  ("java/util/" "ArrayList" "Arrays" "Base64$Decoder" "Base64$Encoder" "Iterator" "LinkedHashMap" "Map"
    "Map$Entry" "Objects" "Set")
  ("java/util/function/" "Predicate")
  ("java/util/regex/" "Pattern")
  ("javax/xml/stream/" "Location" "XMLInputFactory" "XMLStreamException" "XMLStreamReader")
  ("org/xmlpull/v1/" "XmlPullParser" "XmlPullParserException" "XmlSerializer")
  ("snx/dalvik/" "Digits"))
(java-class "Landroid/util/AndroidException;"
  (:super "~Exception;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (name))
  (:super-init "(~String;~Throwable;)V" (name cause))
  (:method "<init>" "(~Exception;)V" (cause) (:public :constructor)
    (dex-invoke-direct this "~Exception;" "<init>" "(~Throwable;)V" cause)))
(java-class "Landroid/util/AndroidRuntimeException;"
  (:super "~RuntimeException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (name))
  (:super-init "(~String;~Throwable;)V" (name cause))
  (:method "<init>" "(~Exception;)V" (cause) (:public :constructor)
    (dex-invoke-direct this "~RuntimeException;" "<init>" "(~Throwable;)V" cause)))
(java-class "Landroid/util/AtomicFile;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "~File;" (:private :final) "baseName" "newName" "legacyBackupName")
  (:method "<init>" "(~File;)V" (base-name) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "baseName" base-name)
    (java-set-field "newName"
      (java-new "~File;" "(~String;)V"
        (java-string ("~String;" (dex-invoke-virtual base-name "~File;" "getPath" "()~String;")) ".new")))
    (java-set-field "legacyBackupName"
      (java-new "~File;" "(~String;)V"
        (java-string ("~String;" (dex-invoke-virtual base-name "~File;" "getPath" "()~String;")) ".bak"))))
  (:get "getBaseFile" "baseName")
  (:method "delete" "()V" () (:public)
    (dex-invoke-virtual (java-field "baseName") "~File;" "delete" "()Z")
    (dex-invoke-virtual (java-field "newName") "~File;" "delete" "()Z")
    (dex-invoke-virtual (java-field "legacyBackupName") "~File;" "delete" "()Z"))
  (:method "exists" "()Z" () (:public)
    (java-return (b2i (or
                        (dex-if-nez (dex-invoke-virtual (java-field "baseName") "~File;" "exists" "()Z"))
                        (dex-if-nez (dex-invoke-virtual (java-field "legacyBackupName") "~File;" "exists"
                                      "()Z"))))))
  (:method "startWrite" "()~FileOutputStream;" () (:public)
    (when (dex-if-nez (dex-invoke-virtual (java-field "legacyBackupName") "~File;" "exists" "()Z"))
      (dex-invoke-virtual (java-field "legacyBackupName") "~File;" "renameTo" "(~File;)Z"
        (java-field "baseName")))
    (dex-try
      (java-return (java-new "~FileOutputStream;" "(~File;)V" (java-field "newName")))
      (:catch ("Ljava/io/FileNotFoundException;") e
        (let ((parent (dex-invoke-virtual (java-field "newName") "~File;" "getParentFile" "()~File;")))
          (when (or
                  (dex-if-eqz parent)
                  (not (dex-if-nez (dex-invoke-virtual parent "~File;" "mkdirs" "()Z"))))
            (dex-throw (java-new "~IOException;" "(~String;)V"
                         (java-string "Failed to create directory for " ("~Object;" (java-field "newName"))))))
          (java-return (java-new "~FileOutputStream;" "(~File;)V" (java-field "newName")))))))
  (:method "finishWrite" "(~FileOutputStream;)V" (str) (:public)
    (when (dex-if-eqz str) (java-return))
    (dex-try
      (dex-invoke-virtual (dex-invoke-virtual str "~FileOutputStream;" "getFD" "()Ljava/io/FileDescriptor;")
        "Ljava/io/FileDescriptor;" "sync" "()V")
      (:catch ("~IOException;") e))
    (dex-try (dex-invoke-virtual str "~FileOutputStream;" "close" "()V") (:catch ("~IOException;") e-2))
    (when (not (dex-if-nez (dex-invoke-virtual (java-field "newName") "~File;" "renameTo" "(~File;)Z"
                             (java-field "baseName"))))
      (progn
        (dex-invoke-virtual (java-field "baseName") "~File;" "delete" "()Z")
        (dex-invoke-virtual (java-field "newName") "~File;" "renameTo" "(~File;)Z" (java-field "baseName")))))
  (:method "failWrite" "(~FileOutputStream;)V" (str) (:public)
    (when (dex-if-eqz str) (java-return))
    (dex-try (dex-invoke-virtual str "~FileOutputStream;" "close" "()V") (:catch ("~IOException;") e))
    (dex-invoke-virtual (java-field "newName") "~File;" "delete" "()Z"))
  (:method "openRead" "()~FileInputStream;" () (:public)
    (when (dex-if-nez (dex-invoke-virtual (java-field "legacyBackupName") "~File;" "exists" "()Z"))
      (dex-invoke-virtual (java-field "legacyBackupName") "~File;" "renameTo" "(~File;)Z"
        (java-field "baseName")))
    (when (and
            (dex-if-nez (dex-invoke-virtual (java-field "newName") "~File;" "exists" "()Z"))
            (dex-if-nez (dex-invoke-virtual (java-field "baseName") "~File;" "exists" "()Z")))
      (dex-invoke-virtual (java-field "newName") "~File;" "delete" "()Z"))
    (java-return (java-new "~FileInputStream;" "(~File;)V" (java-field "baseName"))))
  (:method "getLastModifiedTime" "()J" () (:public)
    (java-return (dex-invoke-virtual (java-field "baseName") "~File;" "lastModified" "()J")))
  (:method "readFully" "()[B" () (:public)
    (dex-try-with ((in (java-self "openRead" this)))
      (java-return (dex-invoke-virtual in "~FileInputStream;" "readAllBytes" "()[B"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "AtomicFile[" ("~Object;" (java-field "baseName")) "]"))))
(java-class "~AttributeSet;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "getAttributeCount" "()I" () (:public :abstract))
  (:method "getAttributeNamespace" "(I)~String;" (index) (:public) (java-return 0))
  (:method "getAttributeName" "(I)~String;" (index) (:public :abstract))
  (:method "getAttributeValue" "(I)~String;" (index) (:public :abstract))
  (:method "getAttributeValue" "(~String;~String;)~String;" (namespace name) (:public :abstract))
  (:method "getPositionDescription" "()~String;" () (:public :abstract))
  (:method "getAttributeNameResource" "(I)I" (index) (:public :abstract))
  (:method "getAttributeListValue" "(~String;~String;[~String;I)I" (namespace attribute options default-value)
      (:public :abstract))
  (:method "getAttributeBooleanValue" "(~String;~String;Z)Z" (namespace attribute default-value)
      (:public :abstract))
  (:method "getAttributeResourceValue" "(~String;~String;I)I" (namespace attribute default-value)
      (:public :abstract))
  (:method "getAttributeIntValue" "(~String;~String;I)I" (namespace attribute default-value)
      (:public :abstract))
  (:method "getAttributeUnsignedIntValue" "(~String;~String;I)I" (namespace attribute default-value)
      (:public :abstract))
  (:method "getAttributeFloatValue" "(~String;~String;F)F" (namespace attribute default-value)
      (:public :abstract))
  (:method "getAttributeListValue" "(I[~String;I)I" (index options default-value) (:public :abstract))
  (:method "getAttributeBooleanValue" "(IZ)Z" (index default-value) (:public :abstract))
  (:method "getAttributeResourceValue" "(II)I" (index default-value) (:public :abstract))
  (:method "getAttributeIntValue" "(II)I" (index default-value) (:public :abstract))
  (:method "getAttributeUnsignedIntValue" "(II)I" (index default-value) (:public :abstract))
  (:method "getAttributeFloatValue" "(IF)F" (index default-value) (:public :abstract))
  (:method "getIdAttribute" "()~String;" () (:public :abstract))
  (:method "getClassAttribute" "()~String;" () (:public :abstract))
  (:method "getIdAttributeResourceValue" "(I)I" (default-value) (:public :abstract))
  (:method "getStyleAttribute" "()I" () (:public :abstract)))
(java-class "~Base64;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("DEFAULT" 0) ("NO_PADDING" 1) ("NO_WRAP" 2) ("CRLF" 4) ("URL_SAFE" 8) ("NO_CLOSE" 16))
  (:super-init "()V" () (:private :constructor))
  (:method "decode" "(~String;I)[B" (str flags) (:public :static)
    (java-return (dex-invoke-static :self "decode" "([BI)[B"
                   (dex-invoke-virtual str "~String;" "getBytes" "(~Charset;)[B"
                     (dex-sget-object "~StandardCharsets;" "US_ASCII" "~Charset;")) flags)))
  (:method "decode" "([BI)[B" (input flags) (:public :static)
    (java-return (dex-invoke-static :self "decode" "([BIII)[B" input 0 (dex-array-length input) flags)))
  (:method "decode" "([BIII)[B" (input offset len flags) (:public :static)
    (let ((b (java-new "~StringBuilder;" "(I)V" len)))
      (let* ((i offset))
        (java-loop ((dex-if-lt i (dex-add-int offset len)) (setq i (dex-add-int i 1)))
          (let ((c (dex-int-to-char (dex-and-int (dex-aget-byte input i) 255))))
            (when (or (or (or (dex-if-eq c 10) (dex-if-eq c 13)) (dex-if-eq c 32)) (dex-if-eq c 9))
              (return-from continue))
            (when (dex-if-nez (dex-and-int flags (java-sget "URL_SAFE")))
              (setq c (if (dex-if-eq c 45) 43 (if (dex-if-eq c 95) 47 c))))
            (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" c))))
      (java-loop ((dex-if-nez (dex-rem-int (dex-invoke-virtual b "~StringBuilder;" "length" "()I") 4)))
        (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 61))
      (dex-try
        (java-return (dex-invoke-virtual
                       (dex-invoke-static "Ljava/util/Base64;" "getDecoder" "()~Base64$Decoder;")
                       "~Base64$Decoder;" "decode" "(~String;)[B"
                       (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;")))
        (:catch ("~IllegalArgumentException;") e
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;~Throwable;)V"
                       (dex-const-string "bad base-64") e))))))
  (:method "encodeToString" "([BI)~String;" (input flags) (:public :static)
    (java-return (dex-invoke-static :self "encodeToString" "([BIII)~String;" input 0 (dex-array-length input)
                   flags)))
  (:method "encodeToString" "([BIII)~String;" (input offset len flags) (:public :static)
    (java-return (java-new "~String;" "([B~Charset;)V"
                   (dex-invoke-static :self "encode" "([BIII)[B" input offset len flags)
                   (dex-sget-object "~StandardCharsets;" "US_ASCII" "~Charset;"))))
  (:method "encode" "([BI)[B" (input flags) (:public :static)
    (java-return (dex-invoke-static :self "encode" "([BIII)[B" input 0 (dex-array-length input) flags)))
  (:method "encode" "([BIII)[B" (input offset len flags) (:public :static)
    (let ((part (dex-invoke-static "~Arrays;" "copyOfRange" "([BII)[B" input offset (dex-add-int offset len))))
      (let ((e (if (dex-if-nez (dex-and-int flags (java-sget "URL_SAFE")))
                 (dex-invoke-static "Ljava/util/Base64;" "getUrlEncoder" "()~Base64$Encoder;")
                 (dex-invoke-static "Ljava/util/Base64;" "getEncoder" "()~Base64$Encoder;"))))
        (when (dex-if-nez (dex-and-int flags (java-sget "NO_PADDING")))
          (setq e (dex-invoke-virtual e "~Base64$Encoder;" "withoutPadding" "()~Base64$Encoder;")))
        (let ((s (dex-invoke-virtual e "~Base64$Encoder;" "encodeToString" "([B)~String;" part)))
          (when (dex-if-eqz (dex-and-int flags (java-sget "NO_WRAP")))
            (let ((nl (if (dex-if-nez (dex-and-int flags (java-sget "CRLF")))
                        (dex-const-string (dex-utf16 13 10))
                        (dex-const-string (dex-utf16 10)))))
              (let ((b (java-new "~StringBuilder;" "()V")))
                (let* ((i 0))
                  (java-loop ((dex-if-lt i (dex-invoke-virtual s "~String;" "length" "()I"))
                              (setq i (dex-add-int i 76)))
                    (dex-invoke-virtual
                      (dex-invoke-virtual b "~StringBuilder;" "append" "(~CharSequence;II)~StringBuilder;" s i
                        (dex-invoke-static "~Math;" "min" "(II)I"
                          (dex-invoke-virtual s "~String;" "length" "()I") (dex-add-int i 76)))
                      "~StringBuilder;" "append" "(~String;)~StringBuilder;" nl)))
                (setq s (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;")))))
          (java-return (dex-invoke-virtual s "~String;" "getBytes" "(~Charset;)[B"
                         (dex-sget-object "~StandardCharsets;" "US_ASCII" "~Charset;"))))))))
(java-class "Landroid/util/Base64OutputStream;"
  (:super "~FilterOutputStream;" :access (:public) :source t)
  (:field "flags" "I" (:private :final))
  (:field "pending" "Ljava/io/ByteArrayOutputStream;" (:private :final))
  (:field "closed" "Z" (:private))
  (:method "<init>" "(~OutputStream;I)V" (out flags) (:public :constructor)
    (dex-invoke-direct this "~FilterOutputStream;" "<init>" "(~OutputStream;)V" out)
    (java-set-field "pending" (java-new "Ljava/io/ByteArrayOutputStream;" "()V"))
    (java-set-field "flags" flags))
  (:delegate "write" "(I)V" (b) "pending")
  (:delegate "write" "([BII)V" (b off len) "pending")
  (:method "close" "()V" () (:public)
    (when (dex-if-nez (java-field "closed")) (java-return))
    (java-set-field "closed" 1)
    (dex-invoke-virtual (dex-iget-object this "~FilterOutputStream;" "out" "~OutputStream;") "~OutputStream;"
      "write" "([B)V" (dex-invoke-static "~Base64;" "encode" "([BI)[B"
                        (dex-invoke-virtual (java-field "pending") "Ljava/io/ByteArrayOutputStream;"
                          "toByteArray" "()[B") (java-field "flags")))
    (if (dex-if-nez (dex-and-int (java-field "flags") (dex-sget "~Base64;" "NO_CLOSE" "I")))
      (dex-invoke-virtual (dex-iget-object this "~FilterOutputStream;" "out" "~OutputStream;")
        "~OutputStream;" "flush" "()V")
      (dex-invoke-virtual (dex-iget-object this "~FilterOutputStream;" "out" "~OutputStream;")
        "~OutputStream;" "close" "()V"))))
(java-class "~DisplayMetrics;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("DENSITY_LOW" 120) ("DENSITY_MEDIUM" 160) ("DENSITY_TV" 213) ("DENSITY_HIGH" 240)
    ("DENSITY_XHIGH" 320) ("DENSITY_400" 400) ("DENSITY_XXHIGH" 480) ("DENSITY_XXXHIGH" 640)
    ("DENSITY_DEFAULT" 160))
  (:field "DENSITY_DEFAULT_SCALE" "F" (:public :static :final) (dex-const-float #x3BCCCCCD))
  (:field "DENSITY_DEVICE_STABLE" "I" (:public :static))
  (:fields "I" (:public) "widthPixels" "heightPixels")
  (:field "density" "F" (:public))
  (:field "densityDpi" "I" (:public))
  (:fields "F" (:public) "scaledDensity" "xdpi" "ydpi")
  (:super-init "()V" ())
  (:method "setTo" "(~DisplayMetrics;)V" (o) (:public)
    (when (dex-if-eq this o) (java-return))
    (java-set-field "widthPixels" (dex-iget o :self "widthPixels" "I"))
    (java-set-field "heightPixels" (dex-iget o :self "heightPixels" "I"))
    (java-set-field "density" (dex-iget o :self "density" "F"))
    (java-set-field "densityDpi" (dex-iget o :self "densityDpi" "I"))
    (java-set-field "scaledDensity" (dex-iget o :self "scaledDensity" "F"))
    (java-set-field "xdpi" (dex-iget o :self "xdpi" "F"))
    (java-set-field "ydpi" (dex-iget o :self "ydpi" "F")))
  (:method "setToDefaults" "()V" () (:public)
    (java-set-field "widthPixels" 0)
    (java-set-field "heightPixels" 0)
    (java-set-field "density"
      (dex-div-float (dex-int-to-float (java-sget "DENSITY_DEVICE_STABLE"))
        (dex-int-to-float (java-sget "DENSITY_DEFAULT"))))
    (java-set-field "densityDpi" (java-sget "DENSITY_DEVICE_STABLE"))
    (java-set-field "scaledDensity" (java-field "density"))
    (java-set-field "xdpi" (dex-int-to-float (java-sget "DENSITY_DEVICE_STABLE")))
    (java-set-field "ydpi" (dex-int-to-float (java-sget "DENSITY_DEVICE_STABLE"))))
  (:method "equals" "(~DisplayMetrics;)Z" (o) (:public)
    (java-return (b2i (and
                        (and
                          (and
                            (and
                              (and
                                (and
                                  (and
                                    (dex-if-nez o)
                                    (dex-if-eq (java-field "widthPixels") (dex-iget o :self "widthPixels" "I")))
                                  (dex-if-eq (java-field "heightPixels") (dex-iget o :self "heightPixels" "I")))
                                (dex-if-eqz (dex-cmpl-float (java-field "density")
                                              (dex-iget o :self "density" "F"))))
                              (dex-if-eq (java-field "densityDpi") (dex-iget o :self "densityDpi" "I")))
                            (dex-if-eqz (dex-cmpl-float (java-field "scaledDensity")
                                          (dex-iget o :self "scaledDensity" "F"))))
                          (dex-if-eqz (dex-cmpl-float (java-field "xdpi") (dex-iget o :self "xdpi" "F"))))
                        (dex-if-eqz (dex-cmpl-float (java-field "ydpi") (dex-iget o :self "ydpi" "F")))))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((d 0))
      (block method
        (java-return (b2i (and
                            (java-instance d :self o)
                            (dex-if-nez (dex-invoke-virtual this :self "equals" "(~DisplayMetrics;)Z" d))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-mul-int (dex-mul-int (java-field "widthPixels") (java-field "heightPixels"))
                   (java-field "densityDpi"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "DisplayMetrics{density=" ("F" (java-field "density")) ", width="
                   ("I" (java-field "widthPixels")) ", height=" ("I" (java-field "heightPixels"))
                   ", scaledDensity=" ("F" (java-field "scaledDensity")) ", xdpi=" ("F" (java-field "xdpi"))
                   ", ydpi=" ("F" (java-field "ydpi")) "}")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "DENSITY_DEVICE_STABLE" (java-sget "DENSITY_XHIGH"))))
(java-class "~EventLog;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" () (:private :constructor))
  (:method "writeEvent" "(II)I" (tag value) (:public :static) (java-return 0))
  (:method "writeEvent" "(IJ)I" (tag value) (:public :static) (java-return 0))
  (:method "writeEvent" "(IF)I" (tag value) (:public :static) (java-return 0))
  (:method "writeEvent" "(I~String;)I" (tag str) (:public :static) (java-return 0))
  (:method "writeEvent" "(I[~Object;)I" (tag list) (:public :static :varargs) (java-return 0))
  (:method "getTagName" "(I)~String;" (tag) (:public :static) (java-return 0))
  (:method "getTagCode" "(~String;)I" (name) (:public :static) (java-return -1)))
(java-class "~Half;"
  (:super "~Number;" :interfaces ("~Comparable;") :access (:public :final) :source t)
  (:const "SIZE" 16)
  (:field "EPSILON" "S" (:public :static :final) 5120)
  (:field "LOWEST_VALUE" "S" (:public :static :final) -1025)
  (:field "MAX_VALUE" "S" (:public :static :final) 31743)
  (:field "MIN_NORMAL" "S" (:public :static :final) 1024)
  (:field "MIN_VALUE" "S" (:public :static :final) 1)
  (:field "NaN" "S" (:public :static :final) 32256)
  (:field "NEGATIVE_INFINITY" "S" (:public :static :final) -1024)
  (:field "NEGATIVE_ZERO" "S" (:public :static :final) -32768)
  (:field "POSITIVE_INFINITY" "S" (:public :static :final) 31744)
  (:field "POSITIVE_ZERO" "S" (:public :static :final) 0)
  (:consts ("MAX_EXPONENT" 15) ("MIN_EXPONENT" -14))
  (:field "value" "S" (:private :final))
  (:method "<init>" "(S)V" (value) (:public :constructor)
    (dex-invoke-direct this "~Number;" "<init>" "()V")
    (java-set-field "value" value))
  (:method "<init>" "(F)V" (value) (:public :constructor)
    (dex-invoke-direct this "~Number;" "<init>" "()V")
    (java-set-field "value" (java-static "toHalf" value)))
  (:method "<init>" "(D)V" (value) (:public :constructor)
    (dex-invoke-direct this "~Number;" "<init>" "()V")
    (java-set-field "value" (java-static "toHalf" (dex-double-to-float value))))
  (:method "<init>" "(~String;)V" (s) (:public :constructor)
    (dex-invoke-direct this "~Number;" "<init>" "()V")
    (java-set-field "value" (java-static "toHalf" (dex-invoke-static "~Float;" "parseFloat" "(~String;)F" s))))
  (:method "valueOf" "(S)~Half;" (h) (:public :static) (java-return (java-new :self "(S)V" h)))
  (:method "valueOf" "(F)~Half;" (f) (:public :static) (java-return (java-new :self "(F)V" f)))
  (:method "valueOf" "(~String;)~Half;" (s) (:public :static) (java-return (java-new :self "(~String;)V" s)))
  (:get "halfValue" "value")
  (:method "byteValue" "()B" () (:public)
    (java-return (dex-int-to-byte (dex-float-to-int (java-static "toFloat" (java-field "value"))))))
  (:method "shortValue" "()S" () (:public)
    (java-return (dex-int-to-short (dex-float-to-int (java-static "toFloat" (java-field "value"))))))
  (:method "intValue" "()I" () (:public)
    (java-return (dex-float-to-int (java-static "toFloat" (java-field "value")))))
  (:method "longValue" "()J" () (:public)
    (java-return (dex-float-to-long (java-static "toFloat" (java-field "value")))))
  (:method "floatValue" "()F" () (:public) (java-return (java-static "toFloat" (java-field "value"))))
  (:method "doubleValue" "()D" () (:public)
    (java-return (dex-float-to-double (java-static "toFloat" (java-field "value")))))
  (:method "isNaN" "()Z" () (:public)
    (java-return (dex-invoke-static :self "isNaN" "(S)Z" (java-field "value"))))
  (:method "isNaN" "(S)Z" (h) (:public :static) (java-return (b2i (dex-if-gt (dex-and-int h 32767) 31744))))
  (:method "isInfinite" "(S)Z" (h) (:public :static)
    (java-return (b2i (dex-if-eq (dex-and-int h 32767) 31744))))
  (:method "halfToIntBits" "(S)I" (h) (:public :static)
    (java-return (if (dex-if-nez (dex-invoke-static :self "isNaN" "(S)Z" h))
                   (java-sget "NaN")
                   (dex-and-int h 65535))))
  (:method "halfToRawIntBits" "(S)I" (h) (:public :static) (java-return (dex-and-int h 65535)))
  (:method "intBitsToHalf" "(I)S" (bits) (:public :static) (java-return (dex-int-to-short bits)))
  (:method "toFloat" "(S)F" (h) (:public :static)
    (let ((bits (dex-and-int h 65535)))
      (let ((sign (dex-shl-int (dex-and-int bits 32768) 16)))
        (let ((exp (dex-and-int (dex-ushr-int bits 10) 31)))
          (let ((mant (dex-and-int bits 1023)))
            (when (dex-if-eqz exp)
              (let ((f (dex-invoke-static "~Math;" "scalb" "(FI)F" (dex-int-to-float mant) -24)))
                (java-return (if (dex-if-nez sign) (dex-neg-float f) f))))
            (when (dex-if-eq exp 31)
              (java-return (dex-invoke-static "~Float;" "intBitsToFloat" "(I)F"
                             (dex-or-int (dex-or-int sign 2139095040) (dex-shl-int mant 13)))))
            (java-return (dex-invoke-static "~Float;" "intBitsToFloat" "(I)F"
                           (dex-or-int (dex-or-int sign (dex-shl-int (dex-add-int exp 112) 23))
                             (dex-shl-int mant 13)))))))))
  (:method "toHalf" "(F)S" (f) (:public :static)
    (let ((bits (dex-invoke-static "~Float;" "floatToRawIntBits" "(F)I" f)))
      (let ((sign (dex-and-int (dex-ushr-int bits 16) 32768)))
        (let ((exp (dex-and-int (dex-ushr-int bits 23) 255)))
          (let ((mant (dex-and-int bits 8388607)))
            (when (dex-if-eq exp 255)
              (java-return (dex-int-to-short (dex-or-int (dex-or-int sign 31744) (if (dex-if-nez mant) 512 0)))))
            (let ((e (dex-sub-int exp 112)))
              (when (dex-if-ge e 31) (java-return (dex-int-to-short (dex-or-int sign 31744))))
              (when (dex-if-lez e)
                (progn
                  (when (dex-if-lt e -10) (java-return (dex-int-to-short sign)))
                  (setq mant (dex-or-int mant 8388608))
                  (let ((shift (dex-sub-int 14 e)))
                    (let ((half (dex-shr-int mant shift)))
                      (let ((rem (dex-and-int mant (dex-sub-int (dex-shl-int 1 shift) 1))))
                        (let ((mid (dex-shl-int 1 (dex-sub-int shift 1))))
                          (when (or
                                  (dex-if-gt rem mid)
                                  (and (dex-if-eq rem mid) (dex-if-nez (dex-and-int half 1))))
                            (setq half (dex-add-int half 1)))
                          (java-return (dex-int-to-short (dex-or-int sign half)))))))))
              (let ((half-2 (dex-or-int (dex-shl-int e 10) (dex-shr-int mant 13))))
                (let ((rem-2 (dex-and-int mant 8191)))
                  (when (or
                          (dex-if-gt rem-2 4096)
                          (and (dex-if-eq rem-2 4096) (dex-if-nez (dex-and-int half-2 1))))
                    (setq half-2 (dex-add-int half-2 1)))
                  (java-return (dex-int-to-short (dex-or-int sign half-2)))))))))))
  (:method "toString" "(S)~String;" (h) (:public :static)
    (java-return (dex-invoke-static "~Digits;" "toString" "(F)~String;" (java-static "toFloat" h))))
  (:method "compare" "(SS)I" (x y) (:public :static)
    (java-return (dex-invoke-static "~Float;" "compare" "(FF)I" (java-static "toFloat" x)
                   (java-static "toFloat" y))))
  (:method "compareTo" "(~Half;)I" (h) (:public)
    (java-return (java-static "compare" (java-field "value") (dex-iget-short h :self "value" "S"))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((h 0))
      (block method
        (java-return (b2i (and
                            (java-instance h :self o)
                            (dex-if-eq (java-static "halfToIntBits" (dex-iget-short h :self "value" "S"))
                              (java-static "halfToIntBits" (java-field "value")))))))))
  (:method "hashCode" "()I" () (:public) (java-return (java-static "halfToIntBits" (java-field "value"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (dex-invoke-static :self "toString" "(S)~String;" (java-field "value"))))
  (:bridge "compareTo" "(~Object;)I" "(~Half;)I"))
(java-class "~JsonReader;"
  (:super "~Object;" :interfaces ("~Closeable;") :access (:public :final) :source t)
  (:field "in" "~Reader;" (:private :final))
  (:field "stack" "~ArrayList;" (:private :final))
  (:field "lenient" "Z" (:private))
  (:field "lookahead" "I" (:private))
  (:field "token" "~JsonToken;" (:private))
  (:field "value" "~String;" (:private))
  (:method "<init>" "(~Reader;)V" (in) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "stack" (java-new "~ArrayList;" "()V"))
    (java-set-field "lookahead" -2)
    (when (dex-if-eqz in)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "in == null"))))
    (java-set-field "in" in)
    (dex-invoke-virtual (java-field "stack") "~ArrayList;" "add" "(~Object;)Z"
      (dex-sget-object "~JsonReader$Scope;" "EMPTY_DOCUMENT" "~JsonReader$Scope;")))
  (:set "setLenient" "lenient" lenient)
  (:get "isLenient" "lenient")
  (:method "read" "()I" () (:private)
    (when (dex-if-ne (java-field "lookahead") -2)
      (let ((c (java-field "lookahead"))) (java-set-field "lookahead" -2) (java-return c)))
    (java-return (dex-invoke-virtual (java-field "in") "~Reader;" "read" "()I")))
  (:set "unread" "lookahead" c (:private))
  (:method "nextNonWhitespace" "()I" () (:private)
    (let* ((c 0))
      (java-loop ((dex-if-ne (setq c (java-self "read" this)) -1))
        (when (or (or (or (dex-if-eq c 32) (dex-if-eq c 10)) (dex-if-eq c 13)) (dex-if-eq c 9))
          (return-from continue))
        (when (and (dex-if-eq c 47) (dex-if-nez (java-field "lenient")))
          (let ((n (java-self "read" this)))
            (when (dex-if-eq n 42) (progn (java-self "skipComment" this) (return-from continue)))
            (when (dex-if-eq n 47) (progn (java-self "skipLine" this) (return-from continue)))
            (java-self "unread" this n)))
        (when (and (dex-if-eq c 35) (dex-if-nez (java-field "lenient")))
          (progn (java-self "skipLine" this) (return-from continue)))
        (java-return c)))
    (java-return -1))
  (:method "skipLine" "()V" () (:private)
    (let* ((c 0)) (java-loop ((and (dex-if-ne (setq c (java-self "read" this)) -1) (dex-if-ne c 10))))))
  (:method "skipComment" "()V" () (:private)
    (let* ((c 0) (prev 0))
      (java-loop ((dex-if-ne (setq c (java-self "read" this)) -1) (setq prev c))
        (when (and (dex-if-eq prev 42) (dex-if-eq c 47)) (java-return))))
    (dex-throw (java-self "syntaxError" this (dex-const-string "Unterminated comment"))))
  (:method "top" "()~JsonReader$Scope;" () (:private)
    (java-return (dex-check-cast "~JsonReader$Scope;"
                   (dex-invoke-virtual (java-field "stack") "~ArrayList;" "get" "(I)~Object;"
                     (dex-sub-int (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I") 1)))))
  (:method "replaceTop" "(~JsonReader$Scope;)V" (s) (:private)
    (dex-check-cast "~JsonReader$Scope;"
      (dex-invoke-virtual (java-field "stack") "~ArrayList;" "set" "(I~Object;)~Object;"
        (dex-sub-int (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I") 1) s)))
  (:method "syntaxError" "(~String;)~IOException;" (message) (:private)
    (java-return (java-new "~MalformedJsonException;" "(~String;)V" message)))
  (:method "peek" "()~JsonToken;" () (:public)
    (when (dex-if-nez (java-field "token")) (java-return (java-field "token")))
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual (java-self "top" this) "~JsonReader$Scope;" "ordinal" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((5) case-3) ((0) case-4) ((1) case-6) ((2 4) case-8) ((3) case-11)
            ((6) case-12) (:default case-14))
          case-3
          (java-self "replaceTop" this
            (dex-sget-object "~JsonReader$Scope;" "NONEMPTY_DOCUMENT" "~JsonReader$Scope;"))
          (let ((first (java-self "nextValue" this)))
            (when (and
                    (and
                      (not (dex-if-nez (java-field "lenient")))
                      (dex-if-ne first (dex-sget-object "~JsonToken;" "BEGIN_ARRAY" "~JsonToken;")))
                    (dex-if-ne first (dex-sget-object "~JsonToken;" "BEGIN_OBJECT" "~JsonToken;")))
              (dex-throw (java-new "~IOException;" "(~String;)V"
                           (dex-const-string "Expected JSON document to start with '[' or '{'"))))
            (java-return first))
          (return-from break-1)
          case-4
          (java-self "replaceTop" this
            (dex-sget-object "~JsonReader$Scope;" "NONEMPTY_ARRAY" "~JsonReader$Scope;"))
          (let ((c (java-self "nextNonWhitespace" this)))
            (when (dex-if-eq c 93)
              (progn
                (dex-check-cast "~JsonReader$Scope;"
                  (dex-invoke-virtual (java-field "stack") "~ArrayList;" "remove" "(I)~Object;"
                    (dex-sub-int (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I") 1)))
                (java-return (let ((%value-5 (dex-sget-object "~JsonToken;" "END_ARRAY" "~JsonToken;")))
                               (java-set-field "token" %value-5)
                               %value-5))))
            (java-self "unread" this c)
            (java-return (java-self "nextValue" this)))
          (return-from break-1)
          case-6
          (let ((c-2 (java-self "nextNonWhitespace" this)))
            (when (dex-if-eq c-2 93)
              (progn
                (dex-check-cast "~JsonReader$Scope;"
                  (dex-invoke-virtual (java-field "stack") "~ArrayList;" "remove" "(I)~Object;"
                    (dex-sub-int (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I") 1)))
                (java-return (let ((%value-7 (dex-sget-object "~JsonToken;" "END_ARRAY" "~JsonToken;")))
                               (java-set-field "token" %value-7)
                               %value-7))))
            (when (and (dex-if-ne c-2 44) (not (and (dex-if-nez (java-field "lenient")) (dex-if-eq c-2 59))))
              (dex-throw (java-self "syntaxError" this (dex-const-string "Unterminated array"))))
            (java-return (java-self "nextValue" this)))
          (return-from break-1)
          case-8
          (let ((c-3 (java-self "nextNonWhitespace" this)))
            (when (dex-if-eq c-3 125)
              (progn
                (dex-check-cast "~JsonReader$Scope;"
                  (dex-invoke-virtual (java-field "stack") "~ArrayList;" "remove" "(I)~Object;"
                    (dex-sub-int (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I") 1)))
                (java-return (let ((%value-9 (dex-sget-object "~JsonToken;" "END_OBJECT" "~JsonToken;")))
                               (java-set-field "token" %value-9)
                               %value-9))))
            (when (dex-if-eq (java-self "top" this)
                    (dex-sget-object "~JsonReader$Scope;" "NONEMPTY_OBJECT" "~JsonReader$Scope;"))
              (progn
                (when (and
                        (dex-if-ne c-3 44)
                        (not (and (dex-if-nez (java-field "lenient")) (dex-if-eq c-3 59))))
                  (dex-throw (java-self "syntaxError" this (dex-const-string "Unterminated object"))))
                (setq c-3 (java-self "nextNonWhitespace" this))))
            (java-self "replaceTop" this
              (dex-sget-object "~JsonReader$Scope;" "DANGLING_NAME" "~JsonReader$Scope;"))
            (if (or (dex-if-eq c-3 34) (and (dex-if-nez (java-field "lenient")) (dex-if-eq c-3 39)))
              (java-set-field "value" (java-self "readString" this (dex-int-to-char c-3)))
              (if (dex-if-nez (java-field "lenient"))
                (progn (java-self "unread" this c-3) (java-set-field "value" (java-self "readLiteral" this)))
                (dex-throw (java-self "syntaxError" this (dex-const-string "Expected name")))))
            (java-return (let ((%value-10 (dex-sget-object "~JsonToken;" "NAME" "~JsonToken;")))
                           (java-set-field "token" %value-10)
                           %value-10)))
          (return-from break-1)
          case-11
          (let ((c-4 (java-self "nextNonWhitespace" this)))
            (if (and (dex-if-eq c-4 61) (dex-if-nez (java-field "lenient")))
              (let ((n (java-self "read" this))) (when (dex-if-ne n 62) (java-self "unread" this n)))
              (when (dex-if-ne c-4 58)
                (dex-throw (java-self "syntaxError" this (dex-const-string "Expected ':'")))))
            (java-self "replaceTop" this
              (dex-sget-object "~JsonReader$Scope;" "NONEMPTY_OBJECT" "~JsonReader$Scope;"))
            (java-return (java-self "nextValue" this)))
          (return-from break-1)
          case-12
          (let ((c-5 (java-self "nextNonWhitespace" this)))
            (when (dex-if-eq c-5 -1)
              (java-return (let ((%value-13 (dex-sget-object "~JsonToken;" "END_DOCUMENT" "~JsonToken;")))
                             (java-set-field "token" %value-13)
                             %value-13)))
            (when (not (dex-if-nez (java-field "lenient")))
              (dex-throw (java-self "syntaxError" this (dex-const-string "Expected EOF"))))
            (java-self "unread" this c-5)
            (java-return (java-self "nextValue" this)))
          (return-from break-1)
          case-14
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (dex-const-string "JsonReader is closed")))
          (return-from break-1)))))
  (:method "nextValue" "()~JsonToken;" () (:private)
    (let ((c (java-self "nextNonWhitespace" this)))
      (block break-1
        (let ((%switch-2 c))
          (tagbody
            (dex-sparse-switch %switch-2 ((-1) case-3) ((123) case-4) ((91) case-6) ((39) case-8)
              ((34) case-9) (:default case-11))
            case-3
            (dex-throw (java-new "Ljava/io/EOFException;" "(~String;)V" (dex-const-string "End of input")))
            case-4
            (dex-invoke-virtual (java-field "stack") "~ArrayList;" "add" "(~Object;)Z"
              (dex-sget-object "~JsonReader$Scope;" "EMPTY_OBJECT" "~JsonReader$Scope;"))
            (java-return (let ((%value-5 (dex-sget-object "~JsonToken;" "BEGIN_OBJECT" "~JsonToken;")))
                           (java-set-field "token" %value-5)
                           %value-5))
            case-6
            (dex-invoke-virtual (java-field "stack") "~ArrayList;" "add" "(~Object;)Z"
              (dex-sget-object "~JsonReader$Scope;" "EMPTY_ARRAY" "~JsonReader$Scope;"))
            (java-return (let ((%value-7 (dex-sget-object "~JsonToken;" "BEGIN_ARRAY" "~JsonToken;")))
                           (java-set-field "token" %value-7)
                           %value-7))
            case-8
            (when (not (dex-if-nez (java-field "lenient")))
              (dex-throw (java-self "syntaxError" this (dex-const-string "Unexpected '"))))
            case-9
            (java-set-field "value" (java-self "readString" this (dex-int-to-char c)))
            (java-return (let ((%value-10 (dex-sget-object "~JsonToken;" "STRING" "~JsonToken;")))
                           (java-set-field "token" %value-10)
                           %value-10))
            case-11
            (java-self "unread" this c)
            (java-set-field "value" (java-self "readLiteral" this))
            (when (dex-if-nez (dex-invoke-virtual (java-field "value") "~String;" "isEmpty" "()Z"))
              (dex-throw (java-self "syntaxError" this (dex-const-string "Expected literal value"))))
            (when (dex-if-nez (dex-invoke-virtual (java-field "value") "~String;" "equals" "(~Object;)Z"
                                (dex-const-string "null")))
              (java-return (let ((%value-12 (dex-sget-object "~JsonToken;" "NULL" "~JsonToken;")))
                             (java-set-field "token" %value-12)
                             %value-12)))
            (when (or
                    (dex-if-nez (dex-invoke-virtual (java-field "value") "~String;" "equals" "(~Object;)Z"
                                  (dex-const-string "true")))
                    (dex-if-nez (dex-invoke-virtual (java-field "value") "~String;" "equals" "(~Object;)Z"
                                  (dex-const-string "false"))))
              (java-return (let ((%value-13 (dex-sget-object "~JsonToken;" "BOOLEAN" "~JsonToken;")))
                             (java-set-field "token" %value-13)
                             %value-13)))
            (dex-try
              (progn
                (dex-invoke-static "~Double;" "parseDouble" "(~String;)D" (java-field "value"))
                (java-return (let ((%value-14 (dex-sget-object "~JsonToken;" "NUMBER" "~JsonToken;")))
                               (java-set-field "token" %value-14)
                               %value-14)))
              (:catch ("~NumberFormatException;") e
                (when (not (dex-if-nez (java-field "lenient")))
                  (dex-throw (java-self "syntaxError" this
                               (java-string "Unexpected value " ("~String;" (java-field "value"))))))
                (java-return (let ((%value-15 (dex-sget-object "~JsonToken;" "STRING" "~JsonToken;")))
                               (java-set-field "token" %value-15)
                               %value-15)))))))))
  (:method "readString" "(C)~String;" (quote) (:private)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (let* ((c 0))
        (java-loop ((dex-if-ne (setq c (java-self "read" this)) -1))
          (when (dex-if-eq c quote)
            (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;")))
          (if (dex-if-eq c 92)
            (let ((e (java-self "read" this)))
              (block break-3
                (let ((%switch-4 e))
                  (tagbody
                    (dex-sparse-switch %switch-4 ((117) case-5) ((116) case-11) ((98) case-12) ((110) case-13)
                      ((114) case-14) ((102) case-15) ((-1) case-16) (:default case-17))
                    case-5
                    (let ((hex (dex-new-array "[C" 4)))
                      (let* ((i 0))
                        (java-loop ((dex-if-lt i 4) (setq i (dex-add-int i 1)))
                          (let* ((%array-8 hex) (%index-9 i))
                            (dex-aput-char %array-8 %index-9 (dex-int-to-char (java-self "read" this))))))
                      (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;"
                        (dex-int-to-char (dex-invoke-static "~Integer;" "parseInt" "(~String;I)I"
                                           (java-new "~String;" "([C)V" hex) 16))))
                    (return-from break-3)
                    case-11
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 9)
                    (return-from break-3)
                    case-12
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 8)
                    (return-from break-3)
                    case-13
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 10)
                    (return-from break-3)
                    case-14
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 13)
                    (return-from break-3)
                    case-15
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 12)
                    (return-from break-3)
                    case-16
                    (dex-throw (java-self "syntaxError" this (dex-const-string "Unterminated escape sequence")))
                    (return-from break-3)
                    case-17
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" (dex-int-to-char e))
                    (return-from break-3)))))
            (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" (dex-int-to-char c)))))
      (dex-throw (java-self "syntaxError" this (dex-const-string "Unterminated string")))))
  (:method "readLiteral" "()~String;" () (:private)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (let* ((c 0))
        (java-loop ((dex-if-ne (setq c (java-self "read" this)) -1))
          (when (dex-if-gez (dex-invoke-virtual
                              (dex-const-string (dex-utf16 123 125 91 93 58 44 32 9 12 13 10 59 35 61 92 47 39
                                                  34)) "~String;" "indexOf" "(I)I" c))
            (progn (java-self "unread" this c) (return-from break)))
          (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" (dex-int-to-char c))))
      (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;"))))
  (:method "expect" "(~JsonToken;)V" (t%) (:private)
    (when (dex-if-ne (java-self "peek" this) t%)
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "Expected " ("~Object;" t%) " but was " ("~Object;" (java-self "peek" this))))))
    (java-set-field "token" 0))
  (:method "beginArray" "()V" () (:public)
    (java-self "expect" this (dex-sget-object "~JsonToken;" "BEGIN_ARRAY" "~JsonToken;")))
  (:method "endArray" "()V" () (:public)
    (java-self "expect" this (dex-sget-object "~JsonToken;" "END_ARRAY" "~JsonToken;")))
  (:method "beginObject" "()V" () (:public)
    (java-self "expect" this (dex-sget-object "~JsonToken;" "BEGIN_OBJECT" "~JsonToken;")))
  (:method "endObject" "()V" () (:public)
    (java-self "expect" this (dex-sget-object "~JsonToken;" "END_OBJECT" "~JsonToken;")))
  (:method "hasNext" "()Z" () (:public)
    (let ((t% (java-self "peek" this)))
      (java-return (b2i (and
                          (dex-if-ne t% (dex-sget-object "~JsonToken;" "END_OBJECT" "~JsonToken;"))
                          (dex-if-ne t% (dex-sget-object "~JsonToken;" "END_ARRAY" "~JsonToken;")))))))
  (:method "nextName" "()~String;" () (:public)
    (java-self "expect" this (dex-sget-object "~JsonToken;" "NAME" "~JsonToken;"))
    (java-return (java-field "value")))
  (:method "nextString" "()~String;" () (:public)
    (let ((t% (java-self "peek" this)))
      (when (and
              (dex-if-ne t% (dex-sget-object "~JsonToken;" "STRING" "~JsonToken;"))
              (dex-if-ne t% (dex-sget-object "~JsonToken;" "NUMBER" "~JsonToken;")))
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "Expected a string but was " ("~Object;" t%)))))
      (java-set-field "token" 0)
      (java-return (java-field "value"))))
  (:method "nextBoolean" "()Z" () (:public)
    (java-self "expect" this (dex-sget-object "~JsonToken;" "BOOLEAN" "~JsonToken;"))
    (java-return (dex-invoke-virtual (java-field "value") "~String;" "equals" "(~Object;)Z"
                   (dex-const-string "true"))))
  (:method "nextNull" "()V" () (:public)
    (java-self "expect" this (dex-sget-object "~JsonToken;" "NULL" "~JsonToken;")))
  (:method "nextDouble" "()D" () (:public)
    (let ((t% (java-self "peek" this)))
      (when (and
              (dex-if-ne t% (dex-sget-object "~JsonToken;" "STRING" "~JsonToken;"))
              (dex-if-ne t% (dex-sget-object "~JsonToken;" "NUMBER" "~JsonToken;")))
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "Expected a double but was " ("~Object;" t%)))))
      (let ((d (dex-invoke-static "~Double;" "parseDouble" "(~String;)D" (java-field "value"))))
        (java-set-field "token" 0)
        (java-return d))))
  (:method "nextLong" "()J" () (:public)
    (let ((t% (java-self "peek" this)))
      (when (and
              (dex-if-ne t% (dex-sget-object "~JsonToken;" "STRING" "~JsonToken;"))
              (dex-if-ne t% (dex-sget-object "~JsonToken;" "NUMBER" "~JsonToken;")))
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "Expected a long but was " ("~Object;" t%)))))
      (let ((l 0))
        (dex-try
          (setq l (dex-invoke-static "~Long;" "parseLong" "(~String;)J" (java-field "value")))
          (:catch ("~NumberFormatException;") e
            (let ((d (dex-invoke-static "~Double;" "parseDouble" "(~String;)D" (java-field "value"))))
              (setq l (dex-double-to-long d))
              (when (dex-if-nez (dex-cmpl-double (dex-long-to-double l) d))
                (dex-throw (java-new "~NumberFormatException;" "(~String;)V" (java-field "value")))))))
        (java-set-field "token" 0)
        (java-return l))))
  (:method "nextInt" "()I" () (:public)
    (let ((l (java-self "nextLong" this)))
      (when (dex-if-nez (dex-cmp-long (dex-int-to-long (dex-long-to-int l)) l))
        (dex-throw (java-new "~NumberFormatException;" "(~String;)V" (java-field "value"))))
      (java-return (dex-long-to-int l))))
  (:method "skipValue" "()V" () (:public)
    (let ((depth 0))
      (block break-1
        (loop
          (block continue-2
            (let ((t% (java-self "peek" this)))
              (java-set-field "token" 0)
              (if (or
                    (dex-if-eq t% (dex-sget-object "~JsonToken;" "BEGIN_ARRAY" "~JsonToken;"))
                    (dex-if-eq t% (dex-sget-object "~JsonToken;" "BEGIN_OBJECT" "~JsonToken;")))
                (setq depth (dex-add-int depth 1))
                (when (or
                        (dex-if-eq t% (dex-sget-object "~JsonToken;" "END_ARRAY" "~JsonToken;"))
                        (dex-if-eq t% (dex-sget-object "~JsonToken;" "END_OBJECT" "~JsonToken;")))
                  (setq depth (dex-sub-int depth 1))))))
          (unless (dex-if-gtz depth) (return-from break-1))))))
  (:method "close" "()V" () (:public)
    (java-set-field "token" 0)
    (dex-invoke-virtual (java-field "stack") "~ArrayList;" "clear" "()V")
    (dex-invoke-virtual (java-field "stack") "~ArrayList;" "add" "(~Object;)Z"
      (dex-sget-object "~JsonReader$Scope;" "CLOSED" "~JsonReader$Scope;"))
    (dex-invoke-virtual (java-field "in") "~Reader;" "close" "()V")))
(java-class "~JsonReader$Scope;"
  (:super "~Enum;" :access (:private :static :final :enum) :source t :outer "~JsonReader;")
  (:enums "EMPTY_ARRAY" "NONEMPTY_ARRAY" "EMPTY_OBJECT" "DANGLING_NAME" "NONEMPTY_OBJECT" "EMPTY_DOCUMENT"
    "NONEMPTY_DOCUMENT" "CLOSED")
  (:field "$VALUES" "[~JsonReader$Scope;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "EMPTY_ARRAY"
      :self (java-new :self "(~String;I)V" (dex-const-string "EMPTY_ARRAY") 0))
    (dex-sput-object :self "NONEMPTY_ARRAY"
      :self (java-new :self "(~String;I)V" (dex-const-string "NONEMPTY_ARRAY") 1))
    (dex-sput-object :self "EMPTY_OBJECT"
      :self (java-new :self "(~String;I)V" (dex-const-string "EMPTY_OBJECT") 2))
    (dex-sput-object :self "DANGLING_NAME"
      :self (java-new :self "(~String;I)V" (dex-const-string "DANGLING_NAME") 3))
    (dex-sput-object :self "NONEMPTY_OBJECT"
      :self (java-new :self "(~String;I)V" (dex-const-string "NONEMPTY_OBJECT") 4))
    (dex-sput-object :self "EMPTY_DOCUMENT"
      :self (java-new :self "(~String;I)V" (dex-const-string "EMPTY_DOCUMENT") 5))
    (dex-sput-object :self "NONEMPTY_DOCUMENT"
      :self (java-new :self "(~String;I)V" (dex-const-string "NONEMPTY_DOCUMENT") 6))
    (dex-sput-object :self "CLOSED" :self (java-new :self "(~String;I)V" (dex-const-string "CLOSED") 7))
    (let ((%values (dex-new-array "[~JsonReader$Scope;" 8)))
      (dex-aput-object %values 0 (dex-sget-object :self "EMPTY_ARRAY" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "NONEMPTY_ARRAY" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "EMPTY_OBJECT" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "DANGLING_NAME" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "NONEMPTY_OBJECT" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "EMPTY_DOCUMENT" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "NONEMPTY_DOCUMENT" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "CLOSED" :self))
      (java-sput "$VALUES" %values))))
(java-class "~JsonToken;"
  (:super "~Enum;" :access (:public :final :enum) :source t)
  (:enums "BEGIN_ARRAY" "END_ARRAY" "BEGIN_OBJECT" "END_OBJECT" "NAME" "STRING" "NUMBER" "BOOLEAN" "NULL"
    "END_DOCUMENT")
  (:field "$VALUES" "[~JsonToken;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "BEGIN_ARRAY"
      :self (java-new :self "(~String;I)V" (dex-const-string "BEGIN_ARRAY") 0))
    (dex-sput-object :self "END_ARRAY" :self (java-new :self "(~String;I)V" (dex-const-string "END_ARRAY") 1))
    (dex-sput-object :self "BEGIN_OBJECT"
      :self (java-new :self "(~String;I)V" (dex-const-string "BEGIN_OBJECT") 2))
    (dex-sput-object :self "END_OBJECT"
      :self (java-new :self "(~String;I)V" (dex-const-string "END_OBJECT") 3))
    (dex-sput-object :self "NAME" :self (java-new :self "(~String;I)V" (dex-const-string "NAME") 4))
    (dex-sput-object :self "STRING" :self (java-new :self "(~String;I)V" (dex-const-string "STRING") 5))
    (dex-sput-object :self "NUMBER" :self (java-new :self "(~String;I)V" (dex-const-string "NUMBER") 6))
    (dex-sput-object :self "BOOLEAN" :self (java-new :self "(~String;I)V" (dex-const-string "BOOLEAN") 7))
    (dex-sput-object :self "NULL" :self (java-new :self "(~String;I)V" (dex-const-string "NULL") 8))
    (dex-sput-object :self "END_DOCUMENT"
      :self (java-new :self "(~String;I)V" (dex-const-string "END_DOCUMENT") 9))
    (let ((%values (dex-new-array "[~JsonToken;" 10)))
      (dex-aput-object %values 0 (dex-sget-object :self "BEGIN_ARRAY" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "END_ARRAY" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "BEGIN_OBJECT" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "END_OBJECT" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "NAME" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "STRING" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "NUMBER" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "BOOLEAN" :self))
      (dex-aput-object %values 8 (dex-sget-object :self "NULL" :self))
      (dex-aput-object %values 9 (dex-sget-object :self "END_DOCUMENT" :self))
      (java-sput "$VALUES" %values))))
(java-class "~JsonWriter;"
  (:super "~Object;" :interfaces ("~Closeable;") :access (:public :final) :source t)
  (:field "out" "~Writer;" (:private :final))
  (:field "stack" "~ArrayList;" (:private :final))
  (:fields "~String;" (:private) "indent" "separator")
  (:field "lenient" "Z" (:private))
  (:method "<init>" "(~Writer;)V" (out) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "stack" (java-new "~ArrayList;" "()V"))
    (java-set-field "separator" (dex-const-string ":"))
    (when (dex-if-eqz out)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "out == null"))))
    (java-set-field "out" out)
    (dex-invoke-virtual (java-field "stack") "~ArrayList;" "add" "(~Object;)Z"
      (dex-sget-object "~JsonWriter$Scope;" "EMPTY_DOCUMENT" "~JsonWriter$Scope;")))
  (:method "setIndent" "(~String;)V" (indent) (:public)
    (java-set-field "indent" (if (dex-if-nez (dex-invoke-virtual indent "~String;" "isEmpty" "()Z")) 0 indent))
    (java-set-field "separator"
      (if (dex-if-nez (dex-invoke-virtual indent "~String;" "isEmpty" "()Z"))
        (dex-const-string ":")
        (dex-const-string ": "))))
  (:set "setLenient" "lenient" lenient)
  (:get "isLenient" "lenient")
  (:method "beginArray" "()~JsonWriter;" () (:public)
    (java-return (java-self "open" this
                   (dex-sget-object "~JsonWriter$Scope;" "EMPTY_ARRAY" "~JsonWriter$Scope;")
                   (dex-const-string "["))))
  (:method "endArray" "()~JsonWriter;" () (:public)
    (java-return (dex-invoke-direct this :self "close"
                   "(~JsonWriter$Scope;~JsonWriter$Scope;~String;)~JsonWriter;"
                   (dex-sget-object "~JsonWriter$Scope;" "EMPTY_ARRAY" "~JsonWriter$Scope;")
                   (dex-sget-object "~JsonWriter$Scope;" "NONEMPTY_ARRAY" "~JsonWriter$Scope;")
                   (dex-const-string "]"))))
  (:method "beginObject" "()~JsonWriter;" () (:public)
    (java-return (java-self "open" this
                   (dex-sget-object "~JsonWriter$Scope;" "EMPTY_OBJECT" "~JsonWriter$Scope;")
                   (dex-const-string "{"))))
  (:method "endObject" "()~JsonWriter;" () (:public)
    (java-return (dex-invoke-direct this :self "close"
                   "(~JsonWriter$Scope;~JsonWriter$Scope;~String;)~JsonWriter;"
                   (dex-sget-object "~JsonWriter$Scope;" "EMPTY_OBJECT" "~JsonWriter$Scope;")
                   (dex-sget-object "~JsonWriter$Scope;" "NONEMPTY_OBJECT" "~JsonWriter$Scope;")
                   (dex-const-string "}"))))
  (:method "open" "(~JsonWriter$Scope;~String;)~JsonWriter;" (empty bracket) (:private)
    (java-self "beforeValue" this 1)
    (dex-invoke-virtual (java-field "stack") "~ArrayList;" "add" "(~Object;)Z" empty)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" bracket)
    (java-return this))
  (:method "close" "(~JsonWriter$Scope;~JsonWriter$Scope;~String;)~JsonWriter;" (empty nonempty bracket)
      (:private)
    (let ((context (java-self "peek" this)))
      (when (and (dex-if-ne context nonempty) (dex-if-ne context empty))
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "Nesting problem: " ("~Object;" (java-field "stack"))))))
      (dex-check-cast "~JsonWriter$Scope;"
        (dex-invoke-virtual (java-field "stack") "~ArrayList;" "remove" "(I)~Object;"
          (dex-sub-int (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I") 1)))
      (when (dex-if-eq context nonempty) (java-self "newline" this))
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" bracket)
      (java-return this)))
  (:method "peek" "()~JsonWriter$Scope;" () (:private)
    (when (dex-if-nez (dex-invoke-virtual (java-field "stack") "~ArrayList;" "isEmpty" "()Z"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V" (dex-const-string "JsonWriter is closed."))))
    (java-return (dex-check-cast "~JsonWriter$Scope;"
                   (dex-invoke-virtual (java-field "stack") "~ArrayList;" "get" "(I)~Object;"
                     (dex-sub-int (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I") 1)))))
  (:method "replaceTop" "(~JsonWriter$Scope;)V" (s) (:private)
    (dex-check-cast "~JsonWriter$Scope;"
      (dex-invoke-virtual (java-field "stack") "~ArrayList;" "set" "(I~Object;)~Object;"
        (dex-sub-int (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I") 1) s)))
  (:method "name" "(~String;)~JsonWriter;" (name) (:public)
    (when (dex-if-eqz name)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "name == null"))))
    (let ((context (java-self "peek" this)))
      (if (dex-if-eq context (dex-sget-object "~JsonWriter$Scope;" "NONEMPTY_OBJECT" "~JsonWriter$Scope;"))
        (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 44)
        (when (dex-if-ne context (dex-sget-object "~JsonWriter$Scope;" "EMPTY_OBJECT" "~JsonWriter$Scope;"))
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (java-string "Nesting problem: " ("~Object;" (java-field "stack")))))))
      (java-self "newline" this)
      (java-self "replaceTop" this (dex-sget-object "~JsonWriter$Scope;" "DANGLING_NAME" "~JsonWriter$Scope;"))
      (java-self "string" this name)
      (java-return this)))
  (:method "value" "(~String;)~JsonWriter;" (value) (:public)
    (when (dex-if-eqz value) (java-return (java-self "nullValue" this)))
    (java-self "beforeValue" this 0)
    (java-self "string" this value)
    (java-return this))
  (:method "nullValue" "()~JsonWriter;" () (:public)
    (java-self "beforeValue" this 0)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" (dex-const-string "null"))
    (java-return this))
  (:method "value" "(Z)~JsonWriter;" (value) (:public)
    (java-self "beforeValue" this 0)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
      (if (dex-if-nez value) (dex-const-string "true") (dex-const-string "false")))
    (java-return this))
  (:method "value" "(D)~JsonWriter;" (value) (:public)
    (when (and
            (not (dex-if-nez (java-field "lenient")))
            (or
              (dex-if-nez (dex-invoke-static "~Double;" "isNaN" "(D)Z" value))
              (dex-if-nez (dex-invoke-static "~Double;" "isInfinite" "(D)Z" value))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Numeric values must be finite, but was " ("D" value)))))
    (java-self "beforeValue" this 0)
    (dex-invoke-virtual (java-field "out") "~Writer;" "append" "(~CharSequence;)~Writer;"
      (dex-invoke-static "~Digits;" "toString" "(D)~String;" value))
    (java-return this))
  (:method "value" "(J)~JsonWriter;" (value) (:public)
    (java-self "beforeValue" this 0)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
      (dex-invoke-static "~Long;" "toString" "(J)~String;" value))
    (java-return this))
  (:method "value" "(~Number;)~JsonWriter;" (value) (:public)
    (when (dex-if-eqz value) (java-return (java-self "nullValue" this)))
    (let ((string (dex-invoke-static "~Digits;" "valueOf" "(~Object;)~String;" value)))
      (when (and
              (not (dex-if-nez (java-field "lenient")))
              (or
                (or
                  (dex-if-nez (dex-invoke-virtual string "~String;" "equals" "(~Object;)Z"
                                (dex-const-string "-Infinity")))
                  (dex-if-nez (dex-invoke-virtual string "~String;" "equals" "(~Object;)Z"
                                (dex-const-string "Infinity"))))
                (dex-if-nez (dex-invoke-virtual string "~String;" "equals" "(~Object;)Z"
                              (dex-const-string "NaN")))))
        (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                     (java-string "Numeric values must be finite, but was " ("~Object;" value)))))
      (java-self "beforeValue" this 0)
      (dex-invoke-virtual (java-field "out") "~Writer;" "append" "(~CharSequence;)~Writer;" string)
      (java-return this)))
  (:delegate "flush" "()V" () "out")
  (:method "close" "()V" () (:public)
    (dex-invoke-virtual (java-field "out") "~Writer;" "close" "()V")
    (when (dex-if-ne (java-self "peek" this)
            (dex-sget-object "~JsonWriter$Scope;" "NONEMPTY_DOCUMENT" "~JsonWriter$Scope;"))
      (dex-throw (java-new "~IOException;" "(~String;)V" (dex-const-string "Incomplete document"))))
    (dex-invoke-virtual (java-field "stack") "~ArrayList;" "clear" "()V"))
  (:method "string" "(~String;)V" (value) (:private)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 34)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual value "~String;" "length" "()I"))
                  (setq i (dex-add-int i 1)))
        (let ((c (dex-invoke-virtual value "~String;" "charAt" "(I)C" i)))
          (block break-3
            (let ((%switch-4 c))
              (tagbody
                (dex-sparse-switch %switch-4 ((34) case-5) ((92) case-6) ((9) case-7) ((8) case-8)
                  ((10) case-9) ((13) case-10) ((12) case-11) ((8232) case-12) ((8233) case-13)
                  (:default case-14))
                case-5
                case-6
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 92)
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" c)
                (return-from break-3)
                case-7
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-const-string "\\t"))
                (return-from break-3)
                case-8
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-const-string "\\b"))
                (return-from break-3)
                case-9
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-const-string "\\n"))
                (return-from break-3)
                case-10
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-const-string "\\r"))
                (return-from break-3)
                case-11
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-const-string "\\f"))
                (return-from break-3)
                case-12
                case-13
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-invoke-static "~String;" "format" "(~String;[~Object;)~String;"
                    (dex-const-string "\\u%04x")
                    (java-array "[~Object;" (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" c))))
                (return-from break-3)
                case-14
                (if (dex-if-le c 31)
                  (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                    (dex-invoke-static "~String;" "format" "(~String;[~Object;)~String;"
                      (dex-const-string "\\u%04x")
                      (java-array "[~Object;" (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" c))))
                  (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" c))))))))
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 34))
  (:method "newline" "()V" () (:private)
    (when (dex-if-eqz (java-field "indent")) (java-return))
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" (dex-const-string (dex-utf16 10)))
    (let* ((i 1))
      (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "stack") "~ArrayList;" "size" "()I"))
                  (setq i (dex-add-int i 1)))
        (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" (java-field "indent")))))
  (:method "beforeValue" "(Z)V" (root) (:private)
    (block break-1
      (let ((%switch-2 (dex-invoke-virtual (java-self "peek" this) "~JsonWriter$Scope;" "ordinal" "()I")))
        (tagbody
          (dex-sparse-switch %switch-2 ((5) case-3) ((0) case-4) ((1) case-5) ((3) case-6) ((6) case-7)
            (:default case-8))
          case-3
          (when (and (not (dex-if-nez (java-field "lenient"))) (not (dex-if-nez root)))
            (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                         (dex-const-string "JSON must start with an array or an object."))))
          (java-self "replaceTop" this
            (dex-sget-object "~JsonWriter$Scope;" "NONEMPTY_DOCUMENT" "~JsonWriter$Scope;"))
          (return-from break-1)
          case-4
          (java-self "replaceTop" this
            (dex-sget-object "~JsonWriter$Scope;" "NONEMPTY_ARRAY" "~JsonWriter$Scope;"))
          (java-self "newline" this)
          (return-from break-1)
          case-5
          (dex-invoke-virtual (java-field "out") "~Writer;" "append" "(C)~Writer;" 44)
          (java-self "newline" this)
          (return-from break-1)
          case-6
          (dex-invoke-virtual (java-field "out") "~Writer;" "append" "(~CharSequence;)~Writer;"
            (java-field "separator"))
          (java-self "replaceTop" this
            (dex-sget-object "~JsonWriter$Scope;" "NONEMPTY_OBJECT" "~JsonWriter$Scope;"))
          (return-from break-1)
          case-7
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (dex-const-string "JSON must have only one top-level value.")))
          (return-from break-1)
          case-8
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (java-string "Nesting problem: " ("~Object;" (java-field "stack")))))
          (return-from break-1))))))
(java-class "~JsonWriter$Scope;"
  (:super "~Enum;" :access (:private :static :final :enum) :source t :outer "~JsonWriter;")
  (:enums "EMPTY_ARRAY" "NONEMPTY_ARRAY" "EMPTY_OBJECT" "DANGLING_NAME" "NONEMPTY_OBJECT" "EMPTY_DOCUMENT"
    "NONEMPTY_DOCUMENT" "CLOSED")
  (:field "$VALUES" "[~JsonWriter$Scope;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "EMPTY_ARRAY"
      :self (java-new :self "(~String;I)V" (dex-const-string "EMPTY_ARRAY") 0))
    (dex-sput-object :self "NONEMPTY_ARRAY"
      :self (java-new :self "(~String;I)V" (dex-const-string "NONEMPTY_ARRAY") 1))
    (dex-sput-object :self "EMPTY_OBJECT"
      :self (java-new :self "(~String;I)V" (dex-const-string "EMPTY_OBJECT") 2))
    (dex-sput-object :self "DANGLING_NAME"
      :self (java-new :self "(~String;I)V" (dex-const-string "DANGLING_NAME") 3))
    (dex-sput-object :self "NONEMPTY_OBJECT"
      :self (java-new :self "(~String;I)V" (dex-const-string "NONEMPTY_OBJECT") 4))
    (dex-sput-object :self "EMPTY_DOCUMENT"
      :self (java-new :self "(~String;I)V" (dex-const-string "EMPTY_DOCUMENT") 5))
    (dex-sput-object :self "NONEMPTY_DOCUMENT"
      :self (java-new :self "(~String;I)V" (dex-const-string "NONEMPTY_DOCUMENT") 6))
    (dex-sput-object :self "CLOSED" :self (java-new :self "(~String;I)V" (dex-const-string "CLOSED") 7))
    (let ((%values (dex-new-array "[~JsonWriter$Scope;" 8)))
      (dex-aput-object %values 0 (dex-sget-object :self "EMPTY_ARRAY" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "NONEMPTY_ARRAY" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "EMPTY_OBJECT" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "DANGLING_NAME" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "NONEMPTY_OBJECT" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "EMPTY_DOCUMENT" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "NONEMPTY_DOCUMENT" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "CLOSED" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Log;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("VERBOSE" 2) ("DEBUG" 3) ("INFO" 4) ("WARN" 5) ("ERROR" 6) ("ASSERT" 7))
  (:field "LETTERS" "~String;" (:private :static :final) (dex-const-string "??VDIWEA"))
  (:fields "I" (:private :static :final) "LEVEL" "LOGGABLE")
  (:super-init "()V" () (:private :constructor))
  (:method "isLoggable" "(~String;I)Z" (tag level) (:public :static)
    (java-return (b2i (dex-if-ge level (java-sget "LOGGABLE")))))
  (:method "println" "(I~String;~String;)I" (priority tag msg) (:public :static)
    (when (dex-if-lt priority (java-sget "LEVEL")) (java-return 0))
    (let ((line (java-string
                  ("C" (dex-invoke-virtual (java-sget "LETTERS") "~String;" "charAt" "(I)C"
                         (dex-invoke-static "~Math;" "max" "(II)I" 0
                           (dex-invoke-static "~Math;" "min" "(II)I" priority 7)))) "/" ("~String;" tag) ": "
                  ("~String;" msg))))
      (dex-invoke-virtual (dex-sget-object "~System;" "err" "~PrintStream;") "~PrintStream;" "println"
        "(~String;)V" line)
      (java-return (dex-invoke-virtual line "~String;" "length" "()I"))))
  (:method "log" "(I~String;~String;~Throwable;)I" (priority tag msg tr) (:private :static)
    (java-return (java-static "println" priority tag
                   (if (dex-if-eqz tr)
                     msg
                     (java-string ("~String;" msg) ("C" 10)
                       ("~String;" (java-static "getStackTraceString" tr)))))))
  (:method "v" "(~String;~String;)I" (tag msg) (:public :static)
    (java-return (java-static "log" (java-sget "VERBOSE") tag msg 0)))
  (:method "v" "(~String;~String;~Throwable;)I" (tag msg tr) (:public :static)
    (java-return (java-static "log" (java-sget "VERBOSE") tag msg tr)))
  (:method "d" "(~String;~String;)I" (tag msg) (:public :static)
    (java-return (java-static "log" (java-sget "DEBUG") tag msg 0)))
  (:method "d" "(~String;~String;~Throwable;)I" (tag msg tr) (:public :static)
    (java-return (java-static "log" (java-sget "DEBUG") tag msg tr)))
  (:method "i" "(~String;~String;)I" (tag msg) (:public :static)
    (java-return (java-static "log" (java-sget "INFO") tag msg 0)))
  (:method "i" "(~String;~String;~Throwable;)I" (tag msg tr) (:public :static)
    (java-return (java-static "log" (java-sget "INFO") tag msg tr)))
  (:method "w" "(~String;~String;)I" (tag msg) (:public :static)
    (java-return (java-static "log" (java-sget "WARN") tag msg 0)))
  (:method "w" "(~String;~String;~Throwable;)I" (tag msg tr) (:public :static)
    (java-return (java-static "log" (java-sget "WARN") tag msg tr)))
  (:method "w" "(~String;~Throwable;)I" (tag tr) (:public :static)
    (java-return (java-static "log" (java-sget "WARN") tag (dex-const-string "") tr)))
  (:method "e" "(~String;~String;)I" (tag msg) (:public :static)
    (java-return (java-static "log" (java-sget "ERROR") tag msg 0)))
  (:method "e" "(~String;~String;~Throwable;)I" (tag msg tr) (:public :static)
    (java-return (java-static "log" (java-sget "ERROR") tag msg tr)))
  (:method "wtf" "(~String;~String;)I" (tag msg) (:public :static)
    (java-return (java-static "log" (java-sget "ASSERT") tag msg 0)))
  (:method "wtf" "(~String;~Throwable;)I" (tag tr) (:public :static)
    (java-return (java-static "log" (java-sget "ASSERT") tag
                   (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;" tr) tr)))
  (:method "wtf" "(~String;~String;~Throwable;)I" (tag msg tr) (:public :static)
    (java-return (java-static "log" (java-sget "ASSERT") tag msg tr)))
  (:method "getStackTraceString" "(~Throwable;)~String;" (tr) (:public :static)
    (when (dex-if-eqz tr) (java-return (dex-const-string "")))
    (let ((sw (java-new "~StringWriter;" "()V")))
      (dex-invoke-virtual tr "~Throwable;" "printStackTrace" "(~PrintWriter;)V"
        (java-new "~PrintWriter;" "(~Writer;)V" sw))
      (java-return (dex-invoke-virtual sw "~StringWriter;" "toString" "()~String;"))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (let ((l (dex-invoke-static "~System;" "getProperty" "(~String;)~String;"
               (dex-const-string "snx.android.log_level"))))
      (let ((level (java-sget "DEBUG")))
        (let ((loggable (java-sget "INFO")))
          (when (and
                  (and (dex-if-nez l) (dex-if-eq (dex-invoke-virtual l "~String;" "length" "()I") 1))
                  (dex-if-ge
                    (dex-invoke-virtual (java-sget "LETTERS") "~String;" "indexOf" "(I)I"
                      (dex-invoke-virtual l "~String;" "charAt" "(I)C" 0)) (java-sget "VERBOSE")))
            (setq level (setq loggable (dex-invoke-virtual (java-sget "LETTERS") "~String;" "indexOf" "(I)I"
                                         (dex-invoke-virtual l "~String;" "charAt" "(I)C" 0)))))
          (java-sput "LEVEL" level)
          (java-sput "LOGGABLE" loggable))))))
(java-class "Landroid/util/LongSparseArray;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public) :source t)
  (:field "keys" "[J" (:private))
  (:field "values" "[~Object;" (:private))
  (:field "size" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[J" 10))
    (java-set-field "values" (dex-new-array "[~Object;" 10)))
  (:method "<init>" "(I)V" (capacity) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[J" 10))
    (java-set-field "values" (dex-new-array "[~Object;" 10))
    (java-set-field "keys" (dex-new-array "[J" (dex-invoke-static "~Math;" "max" "(II)I" capacity 1)))
    (java-set-field "values" (dex-new-array "[~Object;" (dex-array-length (java-field "keys")))))
  (:method "get" "(J)~Object;" (key) (:public)
    (java-return (dex-invoke-virtual this :self "get" "(J~Object;)~Object;" key 0)))
  (:method "get" "(J~Object;)~Object;" (key def) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([JIIJ)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) (dex-aget-object (java-field "values") i) def))))
  (:method "delete" "(J)V" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([JIIJ)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i) (java-self "removeAt" this i))))
  (:method "remove" "(J)V" (key) (:public) (java-self "delete" this key))
  (:method "removeAt" "(I)V" (index) (:public)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys")
      (dex-add-int index 1) (java-field "keys") index (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values")
      (dex-add-int index 1) (java-field "values") index
      (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (let* ((%array-1 (java-field "values"))
           (%index-2 (let* ((%old-3 (java-field "size")) (%new-4 (dex-sub-int %old-3 1)))
                       (java-set-field "size" %new-4)
                       %new-4)))
      (dex-aput-object %array-1 %index-2 0)))
  (:method "put" "(J~Object;)V" (key value) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([JIIJ)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i)
        (progn
          (let* ((%array-1 (java-field "values")) (%index-2 i)) (dex-aput-object %array-1 %index-2 value))
          (java-return)))
      (setq i (dex-not-int i))
      (when (dex-if-eq (java-field "size") (dex-array-length (java-field "keys")))
        (progn
          (java-set-field "keys" (dex-invoke-static "~Arrays;" "copyOf" "([JI)[J" (java-field "keys")
                                   (dex-mul-int (java-field "size") 2)))
          (java-set-field "values" (dex-invoke-static "~Arrays;" "copyOf" "([~Object;I)[~Object;"
                                     (java-field "values") (dex-mul-int (java-field "size") 2)))))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys") i
        (java-field "keys") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values") i
        (java-field "values") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (let* ((%array-3 (java-field "keys")) (%index-4 i)) (dex-aput-wide %array-3 %index-4 key))
      (let* ((%array-5 (java-field "values")) (%index-6 i)) (dex-aput-object %array-5 %index-6 value))
      (java-set-field "size" (dex-add-int (java-field "size") 1))))
  (:get "size" "size")
  (:method "keyAt" "(I)J" (index) (:public) (java-return (dex-aget-wide (java-field "keys") index)))
  (:method "valueAt" "(I)~Object;" (index) (:public)
    (java-return (dex-aget-object (java-field "values") index)))
  (:method "setValueAt" "(I~Object;)V" (index value) (:public)
    (let* ((%array-1 (java-field "values")) (%index-2 index)) (dex-aput-object %array-1 %index-2 value)))
  (:method "indexOfValue" "(~Object;)I" (value) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "size")) (setq i (dex-add-int i 1)))
        (when (dex-if-eq (dex-aget-object (java-field "values") i) value) (java-return i))))
    (java-return -1))
  (:method "indexOfKey" "(J)I" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([JIIJ)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) i -1))))
  (:method "clear" "()V" () (:public)
    (dex-invoke-static "~Arrays;" "fill" "([~Object;II~Object;)V" (java-field "values") 0 (java-field "size")
      0)
    (java-set-field "size" 0))
  (:method "append" "(J~Object;)V" (key value) (:public) (java-self "put" this key value)))
(java-class "~LruCache;"
  (:super "~Object;" :access (:public) :source t)
  (:field "map" "~LinkedHashMap;" (:private :final))
  (:fields "I" (:private) "size" "maxSize" "putCount" "createCount" "evictionCount" "hitCount" "missCount")
  (:method "<init>" "(I)V" (max-size) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "map" (java-new "~LinkedHashMap;" "(IFZ)V" 0 (dex-const-float #x3F400000) 1))
    (when (dex-if-lez max-size)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "maxSize <= 0"))))
    (java-set-field "maxSize" max-size))
  (:method "resize" "(I)V" (max-size) (:public)
    (when (dex-if-lez max-size)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "maxSize <= 0"))))
    (let ((%monitor-1 this))
      (dex-monitor-enter %monitor-1)
      (unwind-protect (java-set-field "maxSize" max-size) (dex-monitor-exit %monitor-1)))
    (java-self "trimToSize" this max-size))
  (:method "get" "(~Object;)~Object;" (key) (:public :final)
    (when (dex-if-eqz key)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "key == null"))))
    (let ((map-value 0))
      (let ((%monitor-1 this))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (progn
            (setq map-value (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "get"
                              "(~Object;)~Object;" key))
            (when (dex-if-nez map-value)
              (progn
                (java-set-field "hitCount" (dex-add-int (java-field "hitCount") 1))
                (java-return map-value)))
            (java-set-field "missCount" (dex-add-int (java-field "missCount") 1)))
          (dex-monitor-exit %monitor-1)))
      (let ((created (java-self "create" this key)))
        (when (dex-if-eqz created) (java-return 0))
        (let ((%monitor-4 this))
          (dex-monitor-enter %monitor-4)
          (unwind-protect
            (progn
              (java-set-field "createCount" (dex-add-int (java-field "createCount") 1))
              (setq map-value (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "put"
                                "(~Object;~Object;)~Object;" key created))
              (if (dex-if-nez map-value)
                (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "put" "(~Object;~Object;)~Object;"
                  key map-value)
                (java-set-field "size" (dex-add-int (java-field "size")
                                         (java-self "safeSizeOf" this key created)))))
            (dex-monitor-exit %monitor-4)))
        (when (dex-if-nez map-value)
          (progn (java-self "entryRemoved" this 0 key created map-value) (java-return map-value)))
        (java-self "trimToSize" this (java-field "maxSize"))
        (java-return created))))
  (:method "put" "(~Object;~Object;)~Object;" (key value) (:public :final)
    (when (or (dex-if-eqz key) (dex-if-eqz value))
      (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                   (dex-const-string "key == null || value == null"))))
    (let ((previous 0))
      (let ((%monitor-1 this))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (progn
            (java-set-field "putCount" (dex-add-int (java-field "putCount") 1))
            (java-set-field "size" (dex-add-int (java-field "size") (java-self "safeSizeOf" this key value)))
            (setq previous (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "put"
                             "(~Object;~Object;)~Object;" key value))
            (when (dex-if-nez previous)
              (java-set-field "size" (dex-sub-int (java-field "size")
                                       (java-self "safeSizeOf" this key previous)))))
          (dex-monitor-exit %monitor-1)))
      (when (dex-if-nez previous) (java-self "entryRemoved" this 0 key previous value))
      (java-self "trimToSize" this (java-field "maxSize"))
      (java-return previous)))
  (:method "trimToSize" "(I)V" (max-size) (:public)
    (java-loop (t)
      (let ((key 0))
        (let ((value 0))
          (let ((%monitor-3 this))
            (dex-monitor-enter %monitor-3)
            (unwind-protect
              (progn
                (when (or
                        (dex-if-ltz (java-field "size"))
                        (and
                          (dex-if-nez (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "isEmpty" "()Z"))
                          (dex-if-nez (java-field "size"))))
                  (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                               (java-string
                                 ("~String;" (dex-invoke-virtual
                                               (dex-invoke-virtual this :self "getClass" "()~Class;")
                                               "~Class;" "getName" "()~String;"))
                                 ".sizeOf() is reporting inconsistent results!"))))
                (when (or
                        (dex-if-le (java-field "size") max-size)
                        (dex-if-nez (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "isEmpty" "()Z")))
                  (return-from break))
                (let ((eldest (dex-check-cast "~Map$Entry;"
                                (dex-invoke-interface
                                  (dex-invoke-interface
                                    (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "entrySet"
                                      "()~Set;") "~Set;" "iterator" "()~Iterator;") "~Iterator;" "next"
                                  "()~Object;"))))
                  (setq key (dex-invoke-interface eldest "~Map$Entry;" "getKey" "()~Object;"))
                  (setq value (dex-invoke-interface eldest "~Map$Entry;" "getValue" "()~Object;"))
                  (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "remove" "(~Object;)~Object;" key)
                  (java-set-field "size" (dex-sub-int (java-field "size")
                                           (java-self "safeSizeOf" this key value)))
                  (java-set-field "evictionCount" (dex-add-int (java-field "evictionCount") 1))))
              (dex-monitor-exit %monitor-3)))
          (java-self "entryRemoved" this 1 key value 0)))))
  (:method "remove" "(~Object;)~Object;" (key) (:public :final)
    (when (dex-if-eqz key)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "key == null"))))
    (let ((previous 0))
      (let ((%monitor-1 this))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (progn
            (setq previous (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "remove"
                             "(~Object;)~Object;" key))
            (when (dex-if-nez previous)
              (java-set-field "size" (dex-sub-int (java-field "size")
                                       (java-self "safeSizeOf" this key previous)))))
          (dex-monitor-exit %monitor-1)))
      (when (dex-if-nez previous) (java-self "entryRemoved" this 0 key previous 0))
      (java-return previous)))
  (:method "entryRemoved" "(Z~Object;~Object;~Object;)V" (evicted key old-value new-value) (:protected))
  (:method "create" "(~Object;)~Object;" (key) (:protected) (java-return 0))
  (:method "safeSizeOf" "(~Object;~Object;)I" (key value) (:private)
    (let ((result (java-self "sizeOf" this key value)))
      (when (dex-if-ltz result)
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "Negative size: " ("~Object;" key) "=" ("~Object;" value)))))
      (java-return result)))
  (:method "sizeOf" "(~Object;~Object;)I" (key value) (:protected) (java-return 1))
  (:method "evictAll" "()V" () (:public :final) (java-self "trimToSize" this -1))
  (:get "size" "size" (:public :final :synchronized))
  (:get "maxSize" "maxSize" (:public :final :synchronized))
  (:get "hitCount" "hitCount" (:public :final :synchronized))
  (:get "missCount" "missCount" (:public :final :synchronized))
  (:get "createCount" "createCount" (:public :final :synchronized))
  (:get "putCount" "putCount" (:public :final :synchronized))
  (:get "evictionCount" "evictionCount" (:public :final :synchronized))
  (:method "snapshot" "()~Map;" () (:public :final :synchronized)
    (java-return (java-new "~LinkedHashMap;" "(~Map;)V" (java-field "map"))))
  (:method "toString" "()~String;" () (:public :final :synchronized)
    (let ((accesses (dex-add-int (java-field "hitCount") (java-field "missCount"))))
      (let ((hit-percent (if (dex-if-nez accesses)
                           (dex-div-int (dex-mul-int 100 (java-field "hitCount")) accesses)
                           0)))
        (java-return (dex-invoke-static "~String;" "format" "(~String;[~Object;)~String;"
                       (dex-const-string "LruCache[maxSize=%d,hits=%d,misses=%d,hitRate=%d%%]")
                       (java-array "[~Object;"
                         (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "maxSize"))
                         (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "hitCount"))
                         (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "missCount"))
                         (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" hit-percent))))))))
(java-class "~MalformedJsonException;"
  (:super "~IOException;" :access (:public :final) :source t)
  (:super-init "(~String;)V" (message)))
(java-class "~Pair;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "~Object;" (:public :final) "first" "second")
  (:method "<init>" "(~Object;~Object;)V" (first second) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "first" first)
    (java-set-field "second" second))
  (:method "create" "(~Object;~Object;)~Pair;" (a b) (:public :static)
    (java-return (java-new :self "(~Object;~Object;)V" a b)))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((p 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance p :self o)
                              (dex-if-nez (dex-invoke-static "~Objects;" "equals" "(~Object;~Object;)Z"
                                            (dex-iget-object p :self "first" "~Object;") (java-field "first"))))
                            (dex-if-nez (dex-invoke-static "~Objects;" "equals" "(~Object;~Object;)Z"
                                          (dex-iget-object p :self "second" "~Object;") (java-field "second")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-xor-int (dex-invoke-static "~Objects;" "hashCode" "(~Object;)I" (java-field "first"))
                   (dex-invoke-static "~Objects;" "hashCode" "(~Object;)I" (java-field "second")))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Pair{" ("~Object;" (java-field "first")) " " ("~Object;" (java-field "second"))
                   "}"))))
(java-class "~Patterns;"
  (:super "~Object;" :access (:public) :source t)
  (:field "OCTET" "~String;" (:private :static :final)
    (dex-const-string "(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])"))
  (:field "IPV4" "~String;" (:private :static :final)
    (dex-const-string
      "(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])(?:\\.(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])){3}"))
  (:field "LABEL" "~String;" (:private :static :final)
    (dex-const-string "[\\p{L}\\p{N}](?:[\\p{L}\\p{N}\\-]{0,61}[\\p{L}\\p{N}])?"))
  (:field "HOST" "~String;" (:private :static :final)
    (dex-const-string "(?:[\\p{L}\\p{N}](?:[\\p{L}\\p{N}\\-]{0,61}[\\p{L}\\p{N}])?\\.)+[\\p{L}]{2,63}"))
  (:fields "~Pattern;" (:public :static :final) "IP_ADDRESS" "DOMAIN_NAME" "EMAIL_ADDRESS" "WEB_URL" "PHONE")
  (:super-init "()V" () (:private :constructor))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "IP_ADDRESS" (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;" (java-sget "IPV4")))
    (java-sput "DOMAIN_NAME" (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
                               (java-string "(?:" ("~String;" (java-sget "HOST")) "|"
                                 ("~String;" (java-sget "IPV4")) ")")))
    (java-sput "EMAIL_ADDRESS"
      (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
        (dex-const-string
          "[A-Za-z0-9+._%\\-]{1,256}@[A-Za-z0-9][A-Za-z0-9\\-]{0,64}(?:\\.[A-Za-z0-9][A-Za-z0-9\\-]{0,25})+")))
    (java-sput "WEB_URL" (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
                           (java-string "(?:(?i:https?|rtsp|ftp)://(?:[^\\s@/]{1,64}@)?)?(?:"
                             ("~String;" (java-sget "HOST")) "|" ("~String;" (java-sget "IPV4"))
                             ")(?::\\d{1,5})?(?:[/?#][^\\s]*)?(?=\\b|$|\\s)")))
    (java-sput "PHONE" (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
                         (dex-const-string
                           "(?:\\+[0-9]+[\\- .]*)?(?:\\([0-9]+\\)[\\- .]*)?[0-9][0-9\\- .]{3,}[0-9]")))))
(java-class "~Printer;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "println" "(~String;)V" (x) (:public :abstract)))
(java-class "~Property;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:field "name" "~String;" (:private :final))
  (:field "type" "~Class;" (:private :final))
  (:method "<init>" "(~Class;~String;)V" (type name) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "name" name)
    (java-set-field "type" type))
  (:method "isReadOnly" "()Z" () (:public) (java-return 0))
  (:method "set" "(~Object;~Object;)V" (object value) (:public)
    (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;" "(~String;)V"
                 (java-string "Property " ("~String;" (java-field "name")) " is read-only"))))
  (:method "get" "(~Object;)~Object;" (object) (:public :abstract))
  (:get "getName" "name")
  (:get "getType" "type")
  (:method "of" "(~Class;~Class;~String;)~Property;" (host-type value-type name) (:public :static)
    (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "snx: Property.of")))))
(java-class "~Range;"
  (:super "~Object;" :access (:public :final) :source t)
  (:fields "~Comparable;" (:private :final) "lower" "upper")
  (:method "<init>" "(~Comparable;~Comparable;)V" (lower upper) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "lower" (dex-check-cast "~Comparable;"
                              (dex-invoke-static "~Objects;" "requireNonNull" "(~Object;~String;)~Object;"
                                lower (dex-const-string "lower must not be null"))))
    (java-set-field "upper" (dex-check-cast "~Comparable;"
                              (dex-invoke-static "~Objects;" "requireNonNull" "(~Object;~String;)~Object;"
                                upper (dex-const-string "upper must not be null"))))
    (when (dex-if-gtz (dex-invoke-interface lower "~Comparable;" "compareTo" "(~Object;)I" upper))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "lower must be less than or equal to upper")))))
  (:method "create" "(~Comparable;~Comparable;)~Range;" (lower upper) (:public :static)
    (java-return (java-new :self "(~Comparable;~Comparable;)V" lower upper)))
  (:get "getLower" "lower")
  (:get "getUpper" "upper")
  (:method "contains" "(~Comparable;)Z" (value) (:public)
    (dex-check-cast "~Comparable;"
      (dex-invoke-static "~Objects;" "requireNonNull" "(~Object;~String;)~Object;" value
        (dex-const-string "value must not be null")))
    (java-return (b2i (and
                        (dex-if-gez (dex-invoke-interface value "~Comparable;" "compareTo" "(~Object;)I"
                                      (java-field "lower")))
                        (dex-if-lez (dex-invoke-interface value "~Comparable;" "compareTo" "(~Object;)I"
                                      (java-field "upper")))))))
  (:method "contains" "(~Range;)Z" (range) (:public)
    (dex-check-cast
      :self (dex-invoke-static "~Objects;" "requireNonNull" "(~Object;~String;)~Object;" range
              (dex-const-string "value must not be null")))
    (java-return (b2i (and
                        (dex-if-gez (dex-invoke-interface (dex-iget-object range :self "lower" "~Comparable;")
                                      "~Comparable;" "compareTo" "(~Object;)I" (java-field "lower")))
                        (dex-if-lez (dex-invoke-interface (dex-iget-object range :self "upper" "~Comparable;")
                                      "~Comparable;" "compareTo" "(~Object;)I" (java-field "upper")))))))
  (:method "clamp" "(~Comparable;)~Comparable;" (value) (:public)
    (dex-check-cast "~Comparable;"
      (dex-invoke-static "~Objects;" "requireNonNull" "(~Object;~String;)~Object;" value
        (dex-const-string "value must not be null")))
    (when (dex-if-ltz (dex-invoke-interface value "~Comparable;" "compareTo" "(~Object;)I"
                        (java-field "lower")))
      (java-return (java-field "lower")))
    (when (dex-if-gtz (dex-invoke-interface value "~Comparable;" "compareTo" "(~Object;)I"
                        (java-field "upper")))
      (java-return (java-field "upper")))
    (java-return value))
  (:method "intersect" "(~Range;)~Range;" (range) (:public)
    (dex-check-cast
      :self (dex-invoke-static "~Objects;" "requireNonNull" "(~Object;~String;)~Object;" range
              (dex-const-string "range must not be null")))
    (let ((cmp-lower (dex-invoke-interface (dex-iget-object range :self "lower" "~Comparable;") "~Comparable;"
                       "compareTo" "(~Object;)I" (java-field "lower"))))
      (let ((cmp-upper (dex-invoke-interface (dex-iget-object range :self "upper" "~Comparable;")
                         "~Comparable;" "compareTo" "(~Object;)I" (java-field "upper"))))
        (when (and (dex-if-lez cmp-lower) (dex-if-gez cmp-upper)) (java-return this))
        (when (and (dex-if-gez cmp-lower) (dex-if-lez cmp-upper)) (java-return range))
        (java-return (java-static "create"
                       (if (dex-if-lez cmp-lower)
                         (java-field "lower")
                         (dex-iget-object range :self "lower" "~Comparable;"))
                       (if (dex-if-gez cmp-upper)
                         (java-field "upper")
                         (dex-iget-object range :self "upper" "~Comparable;")))))))
  (:method "intersect" "(~Comparable;~Comparable;)~Range;" (lower upper) (:public)
    (java-return (dex-invoke-virtual this :self "intersect" "(~Range;)~Range;"
                   (java-static "create" lower upper))))
  (:method "extend" "(~Range;)~Range;" (range) (:public)
    (dex-check-cast
      :self (dex-invoke-static "~Objects;" "requireNonNull" "(~Object;~String;)~Object;" range
              (dex-const-string "range must not be null")))
    (let ((cmp-lower (dex-invoke-interface (dex-iget-object range :self "lower" "~Comparable;") "~Comparable;"
                       "compareTo" "(~Object;)I" (java-field "lower"))))
      (let ((cmp-upper (dex-invoke-interface (dex-iget-object range :self "upper" "~Comparable;")
                         "~Comparable;" "compareTo" "(~Object;)I" (java-field "upper"))))
        (when (and (dex-if-lez cmp-lower) (dex-if-gez cmp-upper)) (java-return range))
        (when (and (dex-if-gez cmp-lower) (dex-if-lez cmp-upper)) (java-return this))
        (java-return (java-static "create"
                       (if (dex-if-gez cmp-lower)
                         (java-field "lower")
                         (dex-iget-object range :self "lower" "~Comparable;"))
                       (if (dex-if-lez cmp-upper)
                         (java-field "upper")
                         (dex-iget-object range :self "upper" "~Comparable;")))))))
  (:method "extend" "(~Comparable;~Comparable;)~Range;" (lower upper) (:public)
    (java-return (dex-invoke-virtual this :self "extend" "(~Range;)~Range;" (java-static "create" lower upper))))
  (:method "extend" "(~Comparable;)~Range;" (value) (:public)
    (dex-check-cast "~Comparable;"
      (dex-invoke-static "~Objects;" "requireNonNull" "(~Object;~String;)~Object;" value
        (dex-const-string "value must not be null")))
    (java-return (dex-invoke-virtual this :self "extend" "(~Range;)~Range;" (java-static "create" value value))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((r 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance r :self o)
                              (dex-if-nez (dex-invoke-interface (java-field "lower") "~Comparable;" "equals"
                                            "(~Object;)Z" (dex-iget-object r :self "lower" "~Comparable;"))))
                            (dex-if-nez (dex-invoke-interface (java-field "upper") "~Comparable;" "equals"
                                          "(~Object;)Z" (dex-iget-object r :self "upper" "~Comparable;")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~Objects;" "hash" "([~Object;)I"
                   (java-array "[~Object;" (java-field "lower") (java-field "upper")))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "[" ("~Object;" (java-field "lower")) ", " ("~Object;" (java-field "upper")) "]"))))
(java-class "~Rational;"
  (:super "~Number;" :interfaces ("~Comparable;") :access (:public :final) :source t)
  (:fields "I" (:private :final) "numerator" "denominator")
  (:method "<init>" "(II)V" (numerator denominator) (:public :constructor)
    (dex-invoke-direct this "~Number;" "<init>" "()V")
    (java-set-field "numerator" numerator)
    (java-set-field "denominator" denominator))
  (:get "getNumerator" "numerator")
  (:get "getDenominator" "denominator")
  (:method "doubleValue" "()D" () (:public)
    (java-return (dex-div-double (dex-int-to-double (java-field "numerator"))
                   (dex-int-to-double (java-field "denominator")))))
  (:method "floatValue" "()F" () (:public)
    (java-return (dex-div-float (dex-int-to-float (java-field "numerator"))
                   (dex-int-to-float (java-field "denominator")))))
  (:method "intValue" "()I" () (:public)
    (java-return (if (dex-if-eqz (java-field "denominator"))
                   0
                   (dex-div-int (java-field "numerator") (java-field "denominator")))))
  (:method "longValue" "()J" () (:public) (java-return (dex-int-to-long (java-self "intValue" this))))
  (:method "compareTo" "(~Rational;)I" (o) (:public)
    (java-return (dex-invoke-static "~Double;" "compare" "(DD)I" (java-self "doubleValue" this)
                   (java-self "doubleValue" o))))
  (:bridge "compareTo" "(~Object;)I" "(~Rational;)I"))
(java-class "~Size;"
  (:super "~Object;" :access (:public :final) :source t)
  (:fields "I" (:private :final) "width" "height")
  (:method "<init>" "(II)V" (width height) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "width" width)
    (java-set-field "height" height))
  (:get "getWidth" "width")
  (:get "getHeight" "height")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((s 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance s :self o)
                              (dex-if-eq (dex-iget s :self "width" "I") (java-field "width")))
                            (dex-if-eq (dex-iget s :self "height" "I") (java-field "height"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-xor-int (java-field "height")
                   (dex-or-int (dex-shl-int (java-field "width") 16) (dex-ushr-int (java-field "width") 16)))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string ("I" (java-field "width")) "x" ("I" (java-field "height")))))
  (:method "parseSize" "(~String;)~Size;" (s) (:public :static)
    (let ((x (if (dex-if-gez (dex-invoke-virtual s "~String;" "indexOf" "(I)I" 120))
               (dex-invoke-virtual s "~String;" "indexOf" "(I)I" 120)
               (dex-invoke-virtual s "~String;" "indexOf" "(I)I" 42))))
      (when (dex-if-ltz x)
        (dex-throw (java-new "~NumberFormatException;" "(~String;)V"
                     (java-string "Invalid Size: \"" ("~String;" s) "\""))))
      (java-return (java-new :self "(II)V"
                     (dex-invoke-static "~Integer;" "parseInt" "(~String;)I"
                       (dex-invoke-virtual s "~String;" "substring" "(II)~String;" 0 x))
                     (dex-invoke-static "~Integer;" "parseInt" "(~String;)I"
                       (dex-invoke-virtual s "~String;" "substring" "(I)~String;" (dex-add-int x 1))))))))
(java-class "~SizeF;"
  (:super "~Object;" :access (:public :final) :source t)
  (:fields "F" (:private :final) "width" "height")
  (:method "<init>" "(FF)V" (width height) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "width" width)
    (java-set-field "height" height))
  (:get "getWidth" "width")
  (:get "getHeight" "height")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((s 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance s :self o)
                              (dex-if-eqz (dex-cmpl-float (dex-iget s :self "width" "F") (java-field "width"))))
                            (dex-if-eqz (dex-cmpl-float (dex-iget s :self "height" "F") (java-field "height")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-xor-int (dex-invoke-static "~Float;" "floatToIntBits" "(F)I" (java-field "width"))
                   (dex-invoke-static "~Float;" "floatToIntBits" "(F)I" (java-field "height")))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string ("F" (java-field "width")) "x" ("F" (java-field "height"))))))
(java-class "~SparseArray;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public) :source t)
  (:field "keys" "[I")
  (:field "values" "[~Object;")
  (:field "size" "I")
  (:method "<init>" "()V" () (:public :constructor) (dex-invoke-direct this :self "<init>" "(I)V" 10))
  (:method "<init>" "(I)V" (capacity) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[I" (dex-invoke-static "~Math;" "max" "(II)I" capacity 1)))
    (java-set-field "values" (dex-new-array "[~Object;" (dex-array-length (java-field "keys")))))
  (:method "clone" "()~SparseArray;" () (:public)
    (dex-try
      (let ((c (dex-check-cast :self (dex-invoke-super this "~Object;" "clone" "()~Object;"))))
        (dex-iput-object c :self "keys" "[I"
          (dex-check-cast "[I" (dex-invoke-virtual (java-field "keys") "[I" "clone" "()~Object;")))
        (dex-iput-object c :self "values" "[~Object;"
          (dex-check-cast "[~Object;"
            (dex-invoke-virtual (java-field "values") "[~Object;" "clone" "()~Object;")))
        (java-return c))
      (:catch ("Ljava/lang/CloneNotSupportedException;") e
        (dex-throw (java-new "Ljava/lang/AssertionError;" "(~Object;)V" e)))))
  (:method "contains" "(I)Z" (key) (:public)
    (java-return (b2i (dex-if-gez (java-self "indexOfKey" this key)))))
  (:method "get" "(I)~Object;" (key) (:public)
    (java-return (dex-invoke-virtual this :self "get" "(I~Object;)~Object;" key 0)))
  (:method "get" "(I~Object;)~Object;" (key def) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) (dex-aget-object (java-field "values") i) def))))
  (:method "delete" "(I)V" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i) (java-self "removeAt" this i))))
  (:method "remove" "(I)V" (key) (:public) (java-self "delete" this key))
  (:method "removeAt" "(I)V" (index) (:public)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys")
      (dex-add-int index 1) (java-field "keys") index (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values")
      (dex-add-int index 1) (java-field "values") index
      (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (let* ((%array-1 (java-field "values"))
           (%index-2 (let* ((%old-3 (java-field "size")) (%new-4 (dex-sub-int %old-3 1)))
                       (java-set-field "size" %new-4)
                       %new-4)))
      (dex-aput-object %array-1 %index-2 0)))
  (:method "removeAtRange" "(II)V" (index count) (:public)
    (let* ((i 0))
      (java-loop ((and (dex-if-lt i count) (dex-if-lt index (java-field "size"))) (setq i (dex-add-int i 1)))
        (java-self "removeAt" this index))))
  (:method "removeReturnOld" "(I)~Object;" (key) (:public)
    (let ((old (dex-invoke-virtual this :self "get" "(I)~Object;" key)))
      (java-self "delete" this key)
      (java-return old)))
  (:method "set" "(I~Object;)V" (key value) (:public) (java-self "put" this key value))
  (:method "put" "(I~Object;)V" (key value) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i)
        (progn
          (let* ((%array-1 (java-field "values")) (%index-2 i)) (dex-aput-object %array-1 %index-2 value))
          (java-return)))
      (setq i (dex-not-int i))
      (when (dex-if-eq (java-field "size") (dex-array-length (java-field "keys")))
        (progn
          (java-set-field "keys" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "keys")
                                   (dex-mul-int (java-field "size") 2)))
          (java-set-field "values" (dex-invoke-static "~Arrays;" "copyOf" "([~Object;I)[~Object;"
                                     (java-field "values") (dex-mul-int (java-field "size") 2)))))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys") i
        (java-field "keys") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values") i
        (java-field "values") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (let* ((%array-3 (java-field "keys")) (%index-4 i)) (dex-aput %array-3 %index-4 key))
      (let* ((%array-5 (java-field "values")) (%index-6 i)) (dex-aput-object %array-5 %index-6 value))
      (java-set-field "size" (dex-add-int (java-field "size") 1))))
  (:method "putAll" "(~SparseArray;)V" (other) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-self "size" other)) (setq i (dex-add-int i 1)))
        (java-self "put" this (java-self "keyAt" other i) (java-self "valueAt" other i)))))
  (:get "size" "size")
  (:method "keyAt" "(I)I" (index) (:public) (java-return (dex-aget (java-field "keys") index)))
  (:method "valueAt" "(I)~Object;" (index) (:public)
    (java-return (dex-aget-object (java-field "values") index)))
  (:method "setValueAt" "(I~Object;)V" (index value) (:public)
    (let* ((%array-1 (java-field "values")) (%index-2 index)) (dex-aput-object %array-1 %index-2 value)))
  (:method "indexOfKey" "(I)I" (key) (:public)
    (java-return (if (dex-if-gez (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0
                                   (java-field "size") key))
                   (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0
                     (java-field "size") key)
                   -1)))
  (:method "indexOfValue" "(~Object;)I" (value) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "size")) (setq i (dex-add-int i 1)))
        (when (dex-if-eq (dex-aget-object (java-field "values") i) value) (java-return i))))
    (java-return -1))
  (:method "clear" "()V" () (:public)
    (dex-invoke-static "~Arrays;" "fill" "([~Object;II~Object;)V" (java-field "values") 0 (java-field "size")
      0)
    (java-set-field "size" 0))
  (:method "append" "(I~Object;)V" (key value) (:public) (java-self "put" this key value))
  (:method "contentEquals" "(~SparseArray;)Z" (other) (:public)
    (when (or (dex-if-eqz other) (dex-if-ne (dex-iget other :self "size" "I") (java-field "size")))
      (java-return 0))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "size")) (setq i (dex-add-int i 1)))
        (when (or
                (dex-if-ne (dex-aget (java-field "keys") i)
                  (dex-aget (dex-iget-object other :self "keys" "[I") i))
                (not (dex-if-nez (dex-invoke-static "~Objects;" "equals" "(~Object;~Object;)Z"
                                   (dex-aget-object (java-field "values") i)
                                   (dex-aget-object (dex-iget-object other :self "values" "[~Object;") i)))))
          (java-return 0))))
    (java-return 1))
  (:method "toString" "()~String;" () (:public)
    (let ((b (java-new "~StringBuilder;" "(~String;)V" (dex-const-string "{"))))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (java-field "size")) (setq i (dex-add-int i 1)))
          (dex-invoke-virtual
            (dex-invoke-virtual
              (dex-invoke-virtual
                (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                  (if (dex-if-gtz i) (dex-const-string ", ") (dex-const-string ""))) "~StringBuilder;"
                "append" "(I)~StringBuilder;" (dex-aget (java-field "keys") i)) "~StringBuilder;" "append"
              "(C)~StringBuilder;" 61) "~StringBuilder;" "append" "(~Object;)~StringBuilder;"
            (dex-aget-object (java-field "values") i))))
      (java-return (dex-invoke-virtual
                     (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 125)
                     "~StringBuilder;" "toString" "()~String;"))))
  (:bridge "clone" "()~Object;" "()~SparseArray;"))
(java-class "~SparseBooleanArray;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public) :source t)
  (:field "keys" "[I" (:private))
  (:field "values" "[Z" (:private))
  (:field "size" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[I" 10))
    (java-set-field "values" (dex-new-array "[Z" 10)))
  (:method "<init>" "(I)V" (capacity) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[I" 10))
    (java-set-field "values" (dex-new-array "[Z" 10))
    (java-set-field "keys" (dex-new-array "[I" (dex-invoke-static "~Math;" "max" "(II)I" capacity 1)))
    (java-set-field "values" (dex-new-array "[Z" (dex-array-length (java-field "keys")))))
  (:method "clone" "()~SparseBooleanArray;" () (:public)
    (let ((c (java-new :self "()V")))
      (dex-iput-object c :self "keys" "[I"
        (dex-check-cast "[I" (dex-invoke-virtual (java-field "keys") "[I" "clone" "()~Object;")))
      (dex-iput-object c :self "values" "[Z"
        (dex-check-cast "[Z" (dex-invoke-virtual (java-field "values") "[Z" "clone" "()~Object;")))
      (dex-iput c :self "size" "I" (java-field "size"))
      (java-return c)))
  (:method "get" "(I)Z" (key) (:public)
    (java-return (dex-invoke-virtual this :self "get" "(IZ)Z" key
                   (dex-invoke-virtual
                     (dex-check-cast "~Boolean;"
                       (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" (java-static "defaultValue")))
                     "~Boolean;" "booleanValue" "()Z"))))
  (:method "defaultValue" "()Z" () (:private :static)
    (java-return (dex-sget-boolean "Landroid/util/SparseBooleanArray$booleanDefault;" "VALUE" "Z")))
  (:method "get" "(IZ)Z" (key def) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) (dex-aget-boolean (java-field "values") i) def))))
  (:method "delete" "(I)V" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i) (java-self "removeAt" this i))))
  (:method "removeAt" "(I)V" (index) (:public)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys")
      (dex-add-int index 1) (java-field "keys") index (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values")
      (dex-add-int index 1) (java-field "values") index
      (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (java-set-field "size" (dex-sub-int (java-field "size") 1)))
  (:method "put" "(IZ)V" (key value) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i)
        (progn
          (let* ((%array-1 (java-field "values")) (%index-2 i)) (dex-aput-boolean %array-1 %index-2 value))
          (java-return)))
      (setq i (dex-not-int i))
      (when (dex-if-eq (java-field "size") (dex-array-length (java-field "keys")))
        (progn
          (java-set-field "keys" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "keys")
                                   (dex-mul-int (java-field "size") 2)))
          (java-set-field "values" (dex-invoke-static "~Arrays;" "copyOf" "([ZI)[Z" (java-field "values")
                                     (dex-mul-int (java-field "size") 2)))))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys") i
        (java-field "keys") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values") i
        (java-field "values") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (let* ((%array-3 (java-field "keys")) (%index-4 i)) (dex-aput %array-3 %index-4 key))
      (let* ((%array-5 (java-field "values")) (%index-6 i)) (dex-aput-boolean %array-5 %index-6 value))
      (java-set-field "size" (dex-add-int (java-field "size") 1))))
  (:get "size" "size")
  (:method "keyAt" "(I)I" (index) (:public) (java-return (dex-aget (java-field "keys") index)))
  (:method "valueAt" "(I)Z" (index) (:public) (java-return (dex-aget-boolean (java-field "values") index)))
  (:method "setValueAt" "(IZ)V" (index value) (:public)
    (let* ((%array-1 (java-field "values")) (%index-2 index)) (dex-aput-boolean %array-1 %index-2 value)))
  (:method "indexOfKey" "(I)I" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) i -1))))
  (:method "indexOfValue" "(Z)I" (value) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "size")) (setq i (dex-add-int i 1)))
        (when (dex-if-eq (dex-aget-boolean (java-field "values") i) value) (java-return i))))
    (java-return -1))
  (:method "clear" "()V" () (:public) (java-set-field "size" 0))
  (:method "append" "(IZ)V" (key value) (:public) (java-self "put" this key value))
  (:method "copyKeys" "()[I" () (:public)
    (java-return (if (dex-if-eqz (java-field "size"))
                   0
                   (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "keys") (java-field "size")))))
  (:bridge "clone" "()~Object;" "()~SparseBooleanArray;"))
(java-class "Landroid/util/SparseBooleanArray$booleanDefault;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~SparseBooleanArray;")
  (:field "VALUE" "Z" (:static :final) 0)
  (:super-init "()V" () (:private :constructor)))
(java-class "~SparseIntArray;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public) :source t)
  (:fields "[I" (:private) "keys" "values")
  (:field "size" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[I" 10))
    (java-set-field "values" (dex-new-array "[I" 10)))
  (:method "<init>" "(I)V" (capacity) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[I" 10))
    (java-set-field "values" (dex-new-array "[I" 10))
    (java-set-field "keys" (dex-new-array "[I" (dex-invoke-static "~Math;" "max" "(II)I" capacity 1)))
    (java-set-field "values" (dex-new-array "[I" (dex-array-length (java-field "keys")))))
  (:method "clone" "()~SparseIntArray;" () (:public)
    (let ((c (java-new :self "()V")))
      (dex-iput-object c :self "keys" "[I"
        (dex-check-cast "[I" (dex-invoke-virtual (java-field "keys") "[I" "clone" "()~Object;")))
      (dex-iput-object c :self "values" "[I"
        (dex-check-cast "[I" (dex-invoke-virtual (java-field "values") "[I" "clone" "()~Object;")))
      (dex-iput c :self "size" "I" (java-field "size"))
      (java-return c)))
  (:method "get" "(I)I" (key) (:public)
    (java-return (dex-invoke-virtual this :self "get" "(II)I" key
                   (dex-invoke-virtual
                     (dex-check-cast "~Integer;"
                       (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-static "defaultValue")))
                     "~Integer;" "intValue" "()I"))))
  (:method "defaultValue" "()I" () (:private :static)
    (java-return (dex-sget "Landroid/util/SparseIntArray$intDefault;" "VALUE" "I")))
  (:method "get" "(II)I" (key def) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) (dex-aget (java-field "values") i) def))))
  (:method "delete" "(I)V" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i) (java-self "removeAt" this i))))
  (:method "removeAt" "(I)V" (index) (:public)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys")
      (dex-add-int index 1) (java-field "keys") index (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values")
      (dex-add-int index 1) (java-field "values") index
      (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (java-set-field "size" (dex-sub-int (java-field "size") 1)))
  (:method "put" "(II)V" (key value) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i)
        (progn
          (let* ((%array-1 (java-field "values")) (%index-2 i)) (dex-aput %array-1 %index-2 value))
          (java-return)))
      (setq i (dex-not-int i))
      (when (dex-if-eq (java-field "size") (dex-array-length (java-field "keys")))
        (progn
          (java-set-field "keys" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "keys")
                                   (dex-mul-int (java-field "size") 2)))
          (java-set-field "values" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "values")
                                     (dex-mul-int (java-field "size") 2)))))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys") i
        (java-field "keys") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values") i
        (java-field "values") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (let* ((%array-3 (java-field "keys")) (%index-4 i)) (dex-aput %array-3 %index-4 key))
      (let* ((%array-5 (java-field "values")) (%index-6 i)) (dex-aput %array-5 %index-6 value))
      (java-set-field "size" (dex-add-int (java-field "size") 1))))
  (:get "size" "size")
  (:method "keyAt" "(I)I" (index) (:public) (java-return (dex-aget (java-field "keys") index)))
  (:method "valueAt" "(I)I" (index) (:public) (java-return (dex-aget (java-field "values") index)))
  (:method "setValueAt" "(II)V" (index value) (:public)
    (let* ((%array-1 (java-field "values")) (%index-2 index)) (dex-aput %array-1 %index-2 value)))
  (:method "indexOfKey" "(I)I" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) i -1))))
  (:method "indexOfValue" "(I)I" (value) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "size")) (setq i (dex-add-int i 1)))
        (when (dex-if-eq (dex-aget (java-field "values") i) value) (java-return i))))
    (java-return -1))
  (:method "clear" "()V" () (:public) (java-set-field "size" 0))
  (:method "append" "(II)V" (key value) (:public) (java-self "put" this key value))
  (:method "copyKeys" "()[I" () (:public)
    (java-return (if (dex-if-eqz (java-field "size"))
                   0
                   (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "keys") (java-field "size")))))
  (:bridge "clone" "()~Object;" "()~SparseIntArray;"))
(java-class "Landroid/util/SparseIntArray$intDefault;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~SparseIntArray;")
  (:field "VALUE" "I" (:static :final) 0)
  (:super-init "()V" () (:private :constructor)))
(java-class "~SparseLongArray;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public) :source t)
  (:field "keys" "[I" (:private))
  (:field "values" "[J" (:private))
  (:field "size" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[I" 10))
    (java-set-field "values" (dex-new-array "[J" 10)))
  (:method "<init>" "(I)V" (capacity) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keys" (dex-new-array "[I" 10))
    (java-set-field "values" (dex-new-array "[J" 10))
    (java-set-field "keys" (dex-new-array "[I" (dex-invoke-static "~Math;" "max" "(II)I" capacity 1)))
    (java-set-field "values" (dex-new-array "[J" (dex-array-length (java-field "keys")))))
  (:method "clone" "()~SparseLongArray;" () (:public)
    (let ((c (java-new :self "()V")))
      (dex-iput-object c :self "keys" "[I"
        (dex-check-cast "[I" (dex-invoke-virtual (java-field "keys") "[I" "clone" "()~Object;")))
      (dex-iput-object c :self "values" "[J"
        (dex-check-cast "[J" (dex-invoke-virtual (java-field "values") "[J" "clone" "()~Object;")))
      (dex-iput c :self "size" "I" (java-field "size"))
      (java-return c)))
  (:method "get" "(I)J" (key) (:public)
    (java-return (dex-invoke-virtual this :self "get" "(IJ)J" key
                   (dex-invoke-virtual
                     (dex-check-cast "~Long;" (dex-invoke-static "~Long;" "valueOf" "(J)~Long;"
                                                (java-static "defaultValue"))) "~Long;" "longValue" "()J"))))
  (:method "defaultValue" "()J" () (:private :static)
    (java-return (dex-sget-wide "Landroid/util/SparseLongArray$longDefault;" "VALUE" "J")))
  (:method "get" "(IJ)J" (key def) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) (dex-aget-wide (java-field "values") i) def))))
  (:method "delete" "(I)V" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i) (java-self "removeAt" this i))))
  (:method "removeAt" "(I)V" (index) (:public)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys")
      (dex-add-int index 1) (java-field "keys") index (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values")
      (dex-add-int index 1) (java-field "values") index
      (dex-sub-int (dex-sub-int (java-field "size") index) 1))
    (java-set-field "size" (dex-sub-int (java-field "size") 1)))
  (:method "put" "(IJ)V" (key value) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (when (dex-if-gez i)
        (progn
          (let* ((%array-1 (java-field "values")) (%index-2 i)) (dex-aput-wide %array-1 %index-2 value))
          (java-return)))
      (setq i (dex-not-int i))
      (when (dex-if-eq (java-field "size") (dex-array-length (java-field "keys")))
        (progn
          (java-set-field "keys" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "keys")
                                   (dex-mul-int (java-field "size") 2)))
          (java-set-field "values" (dex-invoke-static "~Arrays;" "copyOf" "([JI)[J" (java-field "values")
                                     (dex-mul-int (java-field "size") 2)))))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "keys") i
        (java-field "keys") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" (java-field "values") i
        (java-field "values") (dex-add-int i 1) (dex-sub-int (java-field "size") i))
      (let* ((%array-3 (java-field "keys")) (%index-4 i)) (dex-aput %array-3 %index-4 key))
      (let* ((%array-5 (java-field "values")) (%index-6 i)) (dex-aput-wide %array-5 %index-6 value))
      (java-set-field "size" (dex-add-int (java-field "size") 1))))
  (:get "size" "size")
  (:method "keyAt" "(I)I" (index) (:public) (java-return (dex-aget (java-field "keys") index)))
  (:method "valueAt" "(I)J" (index) (:public) (java-return (dex-aget-wide (java-field "values") index)))
  (:method "setValueAt" "(IJ)V" (index value) (:public)
    (let* ((%array-1 (java-field "values")) (%index-2 index)) (dex-aput-wide %array-1 %index-2 value)))
  (:method "indexOfKey" "(I)I" (key) (:public)
    (let ((i (dex-invoke-static "~Arrays;" "binarySearch" "([IIII)I" (java-field "keys") 0 (java-field "size")
               key)))
      (java-return (if (dex-if-gez i) i -1))))
  (:method "indexOfValue" "(J)I" (value) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "size")) (setq i (dex-add-int i 1)))
        (when (dex-if-eqz (dex-cmp-long (dex-aget-wide (java-field "values") i) value)) (java-return i))))
    (java-return -1))
  (:method "clear" "()V" () (:public) (java-set-field "size" 0))
  (:method "append" "(IJ)V" (key value) (:public) (java-self "put" this key value))
  (:method "copyKeys" "()[I" () (:public)
    (java-return (if (dex-if-eqz (java-field "size"))
                   0
                   (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "keys") (java-field "size")))))
  (:bridge "clone" "()~Object;" "()~SparseLongArray;"))
(java-class "Landroid/util/SparseLongArray$longDefault;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~SparseLongArray;")
  (:field "VALUE" "J" (:static :final) 0)
  (:super-init "()V" () (:private :constructor)))
(java-class "~StateSet;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "[I" (:public :static :final) "WILD_CARD" "NOTHING")
  (:super-init "()V" ())
  (:method "isWildCard" "([I)Z" (state-set-or-spec) (:public :static)
    (java-return (b2i (or
                        (dex-if-eqz (dex-array-length state-set-or-spec))
                        (dex-if-eqz (dex-aget state-set-or-spec 0))))))
  (:method "stateSetMatches" "([I[I)Z" (spec state-set) (:public :static)
    (when (dex-if-eqz state-set)
      (java-return (b2i (or (dex-if-eqz spec) (dex-if-nez (java-static "isWildCard" spec))))))
    (java-for-each (s "[I" spec)
      (when (dex-if-eqz s) (java-return 1))
      (let ((must-match (b2i (dex-if-gtz s))))
        (let ((found 0))
          (let ((want (if (dex-if-nez must-match) s (dex-neg-int s))))
            (java-for-each (t% "[I" state-set)
              (when (dex-if-eqz t%) (return-from break))
              (when (dex-if-eq t% want) (progn (setq found 1) (return-from break))))
            (when (dex-if-ne found must-match) (java-return 0))))))
    (java-return 1))
  (:method "stateSetMatches" "([II)Z" (spec state) (:public :static)
    (java-for-each (s "[I" spec)
      (when (dex-if-eqz s) (java-return 1))
      (when (dex-if-nez (if (dex-if-gtz s) (b2i (dex-if-ne state s)) (b2i (dex-if-eq state (dex-neg-int s)))))
        (java-return 0)))
    (java-return 1))
  (:method "trimStateSet" "([II)[I" (states new-size) (:public :static)
    (when (dex-if-eq (dex-array-length states) new-size) (java-return states))
    (java-return (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" states new-size)))
  (:method "dump" "([I)~String;" (states) (:public :static)
    (java-return (dex-invoke-static "~Arrays;" "toString" "([I)~String;" states)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "WILD_CARD" (dex-new-array "[I" 0))
    (java-sput "NOTHING" (java-array "[I" 0))))
(java-class "~TypedValue;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("TYPE_NULL" 0) ("TYPE_REFERENCE" 1) ("TYPE_ATTRIBUTE" 2) ("TYPE_STRING" 3) ("TYPE_FLOAT" 4)
    ("TYPE_DIMENSION" 5) ("TYPE_FRACTION" 6) ("TYPE_FIRST_INT" 16) ("TYPE_INT_DEC" 16) ("TYPE_INT_HEX" 17)
    ("TYPE_INT_BOOLEAN" 18) ("TYPE_FIRST_COLOR_INT" 28) ("TYPE_INT_COLOR_ARGB8" 28) ("TYPE_INT_COLOR_RGB8" 29)
    ("TYPE_INT_COLOR_ARGB4" 30) ("TYPE_INT_COLOR_RGB4" 31) ("TYPE_LAST_COLOR_INT" 31) ("TYPE_LAST_INT" 31)
    ("COMPLEX_UNIT_SHIFT" 0) ("COMPLEX_UNIT_MASK" 15) ("COMPLEX_UNIT_PX" 0) ("COMPLEX_UNIT_DIP" 1)
    ("COMPLEX_UNIT_SP" 2) ("COMPLEX_UNIT_PT" 3) ("COMPLEX_UNIT_IN" 4) ("COMPLEX_UNIT_MM" 5)
    ("COMPLEX_UNIT_FRACTION" 0) ("COMPLEX_UNIT_FRACTION_PARENT" 1) ("COMPLEX_RADIX_SHIFT" 4)
    ("COMPLEX_RADIX_MASK" 3) ("COMPLEX_RADIX_23p0" 0) ("COMPLEX_RADIX_16p7" 1) ("COMPLEX_RADIX_8p15" 2)
    ("COMPLEX_RADIX_0p23" 3) ("COMPLEX_MANTISSA_SHIFT" 8) ("COMPLEX_MANTISSA_MASK" 16777215)
    ("DATA_NULL_UNDEFINED" 0) ("DATA_NULL_EMPTY" 1) ("DENSITY_DEFAULT" 0) ("DENSITY_NONE" 65535))
  (:field "type" "I" (:public))
  (:field "string" "~CharSequence;" (:public))
  (:fields "I" (:public) "data" "assetCookie" "resourceId" "sourceResourceId" "changingConfigurations"
    "density")
  (:field "MANTISSA_MULT" "F" (:private :static :final) (dex-const-float #x3B800000))
  (:field "RADIX_MULTS" "[F" (:private :static :final))
  (:fields "[~String;" (:private :static :final) "DIMENSION_UNITS" "FRACTION_UNITS")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "changingConfigurations" -1))
  (:method "getFloat" "()F" () (:public :final)
    (java-return (dex-invoke-static "~Float;" "intBitsToFloat" "(I)F" (java-field "data"))))
  (:method "isColorType" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-ge (java-field "type") (java-sget "TYPE_FIRST_COLOR_INT"))
                        (dex-if-le (java-field "type") (java-sget "TYPE_LAST_COLOR_INT"))))))
  (:method "complexToFloat" "(I)F" (complex) (:public :static)
    (java-return (dex-mul-float
                   (dex-int-to-float (dex-and-int complex (dex-shl-int (java-sget "COMPLEX_MANTISSA_MASK")
                                                            (java-sget "COMPLEX_MANTISSA_SHIFT"))))
                   (dex-aget (java-sget "RADIX_MULTS")
                     (dex-and-int (dex-shr-int complex (java-sget "COMPLEX_RADIX_SHIFT"))
                       (java-sget "COMPLEX_RADIX_MASK"))))))
  (:method "complexToDimension" "(I~DisplayMetrics;)F" (data metrics) (:public :static)
    (java-return (java-static "applyDimension"
                   (dex-and-int (dex-shr-int data (java-sget "COMPLEX_UNIT_SHIFT"))
                     (java-sget "COMPLEX_UNIT_MASK")) (java-static "complexToFloat" data) metrics)))
  (:method "complexToDimensionPixelOffset" "(I~DisplayMetrics;)I" (data metrics) (:public :static)
    (java-return (dex-float-to-int (java-static "complexToDimension" data metrics))))
  (:method "complexToDimensionPixelSize" "(I~DisplayMetrics;)I" (data metrics) (:public :static)
    (let ((value (java-static "complexToDimension" data metrics)))
      (let ((res (dex-float-to-int (if (dex-if-gez (dex-cmpl-float value (dex-int-to-float 0)))
                                     (dex-add-float value (dex-const-float #x3F000000))
                                     (dex-sub-float value (dex-const-float #x3F000000))))))
        (when (dex-if-nez res) (java-return res))
        (when (dex-if-eqz (dex-cmpl-float value (dex-int-to-float 0))) (java-return 0))
        (java-return (if (dex-if-gtz (dex-cmpl-float value (dex-int-to-float 0))) 1 -1)))))
  (:method "complexToFraction" "(IFF)F" (data base pbase) (:public :static)
    (block break-1
      (let ((%switch-2 (dex-and-int (dex-shr-int data (java-sget "COMPLEX_UNIT_SHIFT"))
                         (java-sget "COMPLEX_UNIT_MASK"))))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) (:default case-5))
          case-3
          (java-return (dex-mul-float (java-static "complexToFloat" data) base))
          case-4
          (java-return (dex-mul-float (java-static "complexToFloat" data) pbase))
          case-5
          (java-return (dex-int-to-float 0))))))
  (:method "applyDimension" "(IF~DisplayMetrics;)F" (unit value metrics) (:public :static)
    (block break-1
      (let ((%switch-2 unit))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((2) case-5) ((3) case-6) ((4) case-7)
            ((5) case-8) (:default case-9))
          case-3
          (java-return value)
          case-4
          (java-return (dex-mul-float value (dex-iget metrics "~DisplayMetrics;" "density" "F")))
          case-5
          (java-return (dex-mul-float value (dex-iget metrics "~DisplayMetrics;" "scaledDensity" "F")))
          case-6
          (java-return (dex-mul-float (dex-mul-float value (dex-iget metrics "~DisplayMetrics;" "xdpi" "F"))
                         (dex-div-float (dex-const-float #x3F800000) (dex-int-to-float 72))))
          case-7
          (java-return (dex-mul-float value (dex-iget metrics "~DisplayMetrics;" "xdpi" "F")))
          case-8
          (java-return (dex-mul-float (dex-mul-float value (dex-iget metrics "~DisplayMetrics;" "xdpi" "F"))
                         (dex-div-float (dex-const-float #x3F800000) (dex-const-float #x41CB3333))))
          case-9
          (java-return (dex-int-to-float 0))))))
  (:method "deriveDimension" "(IF~DisplayMetrics;)F" (unit value metrics) (:public :static)
    (block break-1
      (let ((%switch-2 unit))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((2) case-5) ((3) case-6) ((4) case-7)
            ((5) case-8) (:default case-9))
          case-3
          (java-return value)
          case-4
          (java-return (if (dex-if-eqz (dex-cmpl-float (dex-iget metrics "~DisplayMetrics;" "density" "F")
                                         (dex-int-to-float 0)))
                         (dex-int-to-float 0)
                         (dex-div-float value (dex-iget metrics "~DisplayMetrics;" "density" "F"))))
          case-5
          (java-return (if (dex-if-eqz (dex-cmpl-float
                                         (dex-iget metrics "~DisplayMetrics;" "scaledDensity" "F")
                                         (dex-int-to-float 0)))
                         (dex-int-to-float 0)
                         (dex-div-float value (dex-iget metrics "~DisplayMetrics;" "scaledDensity" "F"))))
          case-6
          (java-return (if (dex-if-eqz (dex-cmpl-float (dex-iget metrics "~DisplayMetrics;" "xdpi" "F")
                                         (dex-int-to-float 0)))
                         (dex-int-to-float 0)
                         (dex-mul-float (dex-div-float value (dex-iget metrics "~DisplayMetrics;" "xdpi" "F"))
                           (dex-int-to-float 72))))
          case-7
          (java-return (if (dex-if-eqz (dex-cmpl-float (dex-iget metrics "~DisplayMetrics;" "xdpi" "F")
                                         (dex-int-to-float 0)))
                         (dex-int-to-float 0)
                         (dex-div-float value (dex-iget metrics "~DisplayMetrics;" "xdpi" "F"))))
          case-8
          (java-return (if (dex-if-eqz (dex-cmpl-float (dex-iget metrics "~DisplayMetrics;" "xdpi" "F")
                                         (dex-int-to-float 0)))
                         (dex-int-to-float 0)
                         (dex-mul-float (dex-div-float value (dex-iget metrics "~DisplayMetrics;" "xdpi" "F"))
                           (dex-const-float #x41CB3333))))
          case-9
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                       (java-string "Invalid unitToConvertTo " ("I" unit))))))))
  (:method "convertPixelsToDimension" "(IF~DisplayMetrics;)F" (unit pixels metrics) (:public :static)
    (java-return (java-static "deriveDimension" unit pixels metrics)))
  (:method "convertDimensionToPixels" "(IF~DisplayMetrics;)F" (unit value metrics) (:public :static)
    (java-return (java-static "applyDimension" unit value metrics)))
  (:method "getDimension" "(~DisplayMetrics;)F" (metrics) (:public)
    (java-return (java-static "complexToDimension" (java-field "data") metrics)))
  (:method "getComplexUnit" "()I" () (:public)
    (java-return (dex-and-int (dex-shr-int (java-field "data") (java-sget "COMPLEX_UNIT_SHIFT"))
                   (java-sget "COMPLEX_UNIT_MASK"))))
  (:method "getFraction" "(FF)F" (base pbase) (:public)
    (java-return (java-static "complexToFraction" (java-field "data") base pbase)))
  (:method "coerceToString" "()~CharSequence;" () (:public :final)
    (java-return (if (dex-if-eq (java-field "type") (java-sget "TYPE_STRING"))
                   (java-field "string")
                   (dex-invoke-static :self "coerceToString" "(II)~String;" (java-field "type")
                     (java-field "data")))))
  (:method "coerceToString" "(II)~String;" (type data) (:public :static :final)
    (block break-1
      (let ((%switch-2 type))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((2) case-5) ((4) case-6) ((5) case-7)
            ((6) case-8) ((17) case-9) ((18) case-10) (:default case-11))
          case-3
          (java-return 0)
          case-4
          (java-return (java-string "@" ("I" data)))
          case-5
          (java-return (java-string "?" ("I" data)))
          case-6
          (java-return (dex-invoke-static "~Digits;" "toString" "(F)~String;"
                         (dex-invoke-static "~Float;" "intBitsToFloat" "(I)F" data)))
          case-7
          (let ((unit (dex-and-int (dex-shr-int data (java-sget "COMPLEX_UNIT_SHIFT"))
                        (java-sget "COMPLEX_UNIT_MASK"))))
            (java-return (java-string
                           ("~String;" (dex-invoke-static "~Digits;" "toString" "(F)~String;"
                                         (java-static "complexToFloat" data)))
                           ("~String;" (if (dex-if-lt unit (dex-array-length (java-sget "DIMENSION_UNITS")))
                                         (dex-aget-object (java-sget "DIMENSION_UNITS") unit)
                                         (dex-const-string ""))))))
          case-8
          (let ((unit-2 (dex-and-int (dex-shr-int data (java-sget "COMPLEX_UNIT_SHIFT"))
                          (java-sget "COMPLEX_UNIT_MASK"))))
            (java-return (java-string
                           ("~String;" (dex-invoke-static "~Digits;" "toString" "(F)~String;"
                                         (dex-mul-float (java-static "complexToFloat" data)
                                           (dex-int-to-float 100))))
                           ("~String;" (if (dex-if-lt unit-2 (dex-array-length (java-sget "FRACTION_UNITS")))
                                         (dex-aget-object (java-sget "FRACTION_UNITS") unit-2)
                                         (dex-const-string ""))))))
          case-9
          (java-return (java-string "0x" ("~String;" (dex-invoke-static "~Integer;" "toHexString"
                                                       "(I)~String;" data))))
          case-10
          (java-return (if (dex-if-nez data) (dex-const-string "true") (dex-const-string "false")))
          case-11
          (when (and
                  (dex-if-ge type (java-sget "TYPE_FIRST_COLOR_INT"))
                  (dex-if-le type (java-sget "TYPE_LAST_COLOR_INT")))
            (java-return (java-string "#" ("~String;" (dex-invoke-static "~String;" "format"
                                                        "(~String;[~Object;)~String;"
                                                        (dex-const-string "%08x")
                                                        (java-array "[~Object;" (dex-invoke-static "~Integer;"
                                                                                  "valueOf" "(I)~Integer;"
                                                                                  data)))))))
          (when (and
                  (dex-if-ge type (java-sget "TYPE_FIRST_INT"))
                  (dex-if-le type (java-sget "TYPE_LAST_INT")))
            (java-return (dex-invoke-static "~Integer;" "toString" "(I)~String;" data)))
          (java-return 0)))))
  (:method "setTo" "(~TypedValue;)V" (other) (:public)
    (java-set-field "type" (dex-iget other :self "type" "I"))
    (java-set-field "string" (dex-iget-object other :self "string" "~CharSequence;"))
    (java-set-field "data" (dex-iget other :self "data" "I"))
    (java-set-field "assetCookie" (dex-iget other :self "assetCookie" "I"))
    (java-set-field "resourceId" (dex-iget other :self "resourceId" "I"))
    (java-set-field "sourceResourceId" (dex-iget other :self "sourceResourceId" "I"))
    (java-set-field "changingConfigurations" (dex-iget other :self "changingConfigurations" "I"))
    (java-set-field "density" (dex-iget other :self "density" "I")))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "TypedValue{t=0x"
                   ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" (java-field "type")))
                   "/d=0x"
                   ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" (java-field "data")))
                   ("~String;" (if (dex-if-eq (java-field "type") (java-sget "TYPE_STRING"))
                                 (java-string " \"" ("~CharSequence;" (java-field "string")) "\"")
                                 (dex-const-string "")))
                   ("~String;" (if (dex-if-nez (java-field "assetCookie"))
                                 (java-string " a=" ("I" (java-field "assetCookie")))
                                 (dex-const-string "")))
                   ("~String;" (if (dex-if-nez (java-field "resourceId"))
                                 (java-string " r=0x" ("~String;" (dex-invoke-static "~Integer;" "toHexString"
                                                                    "(I)~String;" (java-field "resourceId"))))
                                 (dex-const-string ""))) "}")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "RADIX_MULTS" (java-array "[F"
                               (dex-mul-float (dex-const-float #x3F800000) (java-sget "MANTISSA_MULT"))
                               (dex-mul-float
                                 (dex-div-float (dex-const-float #x3F800000)
                                   (dex-int-to-float (dex-shl-int 1 7))) (java-sget "MANTISSA_MULT"))
                               (dex-mul-float
                                 (dex-div-float (dex-const-float #x3F800000)
                                   (dex-int-to-float (dex-shl-int 1 15))) (java-sget "MANTISSA_MULT"))
                               (dex-mul-float
                                 (dex-div-float (dex-const-float #x3F800000)
                                   (dex-int-to-float (dex-shl-int 1 23))) (java-sget "MANTISSA_MULT"))))
    (java-sput "DIMENSION_UNITS"
      (java-array "[~String;" (dex-const-string "px") (dex-const-string "dip") (dex-const-string "sp")
        (dex-const-string "pt") (dex-const-string "in") (dex-const-string "mm")))
    (java-sput "FRACTION_UNITS" (java-array "[~String;" (dex-const-string "%") (dex-const-string "%p")))))
(java-class "~Xml;"
  (:super "~Object;" :access (:public) :source t)
  (:field "FEATURE_RELAXED" "~String;" (:public :static))
  (:super-init "()V" ())
  (:method "asAttributeSet" "(~XmlPullParser;)~AttributeSet;" (parser) (:public :static)
    :form
    (let ((a 0))
      (block method
        (when (java-instance a "~AttributeSet;" parser) (java-return a))
        (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;" "(~String;)V"
                     (dex-const-string "snx: Xml.asAttributeSet of a text XML parser"))))))
  (:method "newPullParser" "()~XmlPullParser;" () (:public :static)
    (java-return (java-new "~Xml$TextParser;" "()V")))
  (:method "newSerializer" "()~XmlSerializer;" () (:public :static)
    (java-return (java-new "~Xml$TextSerializer;" "()V")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "FEATURE_RELAXED" (dex-const-string "http://xmlpull.org/v1/doc/features.html#relaxed"))))
(java-class "~Xml$TextParser;"
  (:super "~Object;" :interfaces ("~XmlPullParser;") :access (:private :static :final) :source t
    :outer "~Xml;")
  (:field "reader" "~XMLStreamReader;" (:private))
  (:fields "~String;" (:private) "encoding" "text")
  (:fields "I" (:private) "event" "depth")
  (:field "namespaces" "Z" (:private))
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "event" (dex-sget "~XmlPullParser;" "START_DOCUMENT" "I"))
    (java-set-field "namespaces" 1))
  (:method "setFeature" "(~String;Z)V" (name state) (:public)
    (if (dex-if-nez (dex-invoke-virtual
                      (dex-sget-object "~XmlPullParser;" "FEATURE_PROCESS_NAMESPACES" "~String;") "~String;"
                      "equals" "(~Object;)Z" name))
      (progn
        (when (or
                (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "START_DOCUMENT" "I"))
                (dex-if-nez (java-field "reader")))
          (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                       (dex-const-string "namespace processing feature can only be changed before parsing"))))
        (java-set-field "namespaces" state))
      (when (and
              (dex-if-nez (dex-invoke-virtual
                            (dex-sget-object "~XmlPullParser;" "FEATURE_VALIDATION" "~String;") "~String;"
                            "equals" "(~Object;)Z" name))
              (dex-if-nez state))
        (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                     (java-string "unsupported feature: " ("~String;" name)))))))
  (:method "getFeature" "(~String;)Z" (name) (:public)
    (java-return (if (dex-if-nez (dex-invoke-virtual
                                   (dex-sget-object "~XmlPullParser;" "FEATURE_PROCESS_NAMESPACES" "~String;")
                                   "~String;" "equals" "(~Object;)Z" name))
                   (java-field "namespaces")
                   (dex-invoke-virtual
                     (dex-sget-object "~XmlPullParser;" "FEATURE_PROCESS_DOCDECL" "~String;") "~String;"
                     "equals" "(~Object;)Z" name))))
  (:method "setProperty" "(~String;~Object;)V" (name value) (:public)
    (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                 (java-string "unsupported property: " ("~String;" name)))))
  (:method "getProperty" "(~String;)~Object;" (name) (:public) (java-return 0))
  (:method "factory" "()~XMLInputFactory;" () (:private)
    (let ((f (dex-invoke-static "~XMLInputFactory;" "newFactory" "()~XMLInputFactory;")))
      (dex-invoke-virtual f "~XMLInputFactory;" "setProperty" "(~String;~Object;)V"
        (dex-sget-object "~XMLInputFactory;" "IS_NAMESPACE_AWARE" "~String;")
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" (java-field "namespaces")))
      (dex-invoke-virtual f "~XMLInputFactory;" "setProperty" "(~String;~Object;)V"
        (dex-sget-object "~XMLInputFactory;" "IS_COALESCING" "~String;")
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 1))
      (dex-invoke-virtual f "~XMLInputFactory;" "setProperty" "(~String;~Object;)V"
        (dex-sget-object "~XMLInputFactory;" "IS_SUPPORTING_EXTERNAL_ENTITIES" "~String;")
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 0))
      (dex-invoke-virtual f "~XMLInputFactory;" "setProperty" "(~String;~Object;)V"
        (dex-sget-object "~XMLInputFactory;" "IS_REPLACING_ENTITY_REFERENCES" "~String;")
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 1))
      (java-return f)))
  (:method "reset" "()V" () (:private)
    (java-set-field "event" (dex-sget "~XmlPullParser;" "START_DOCUMENT" "I"))
    (java-set-field "depth" 0)
    (java-set-field "text" 0))
  (:method "setInput" "(~Reader;)V" (in) (:public)
    (java-self "reset" this)
    (dex-try
      (progn
        (java-set-field "reader" (if (dex-if-nez in)
                                   (dex-invoke-virtual (java-self "factory" this) "~XMLInputFactory;"
                                     "createXMLStreamReader" "(~Reader;)~XMLStreamReader;" in)
                                   0))
        (java-set-field "encoding" 0))
      (:catch ("~XMLStreamException;") e
        (dex-throw (java-new "~XmlPullParserException;" "(~String;~XmlPullParser;~Throwable;)V"
                     (dex-invoke-virtual e "~XMLStreamException;" "getMessage" "()~String;") this e)))))
  (:method "setInput" "(~InputStream;~String;)V" (in input-encoding) (:public)
    (when (dex-if-eqz in)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "input stream can not be null"))))
    (java-self "reset" this)
    (dex-try
      (progn
        (java-set-field "reader" (if (dex-if-nez input-encoding)
                                   (dex-invoke-virtual (java-self "factory" this) "~XMLInputFactory;"
                                     "createXMLStreamReader" "(~InputStream;~String;)~XMLStreamReader;" in
                                     input-encoding)
                                   (dex-invoke-virtual (java-self "factory" this) "~XMLInputFactory;"
                                     "createXMLStreamReader" "(~InputStream;)~XMLStreamReader;" in)))
        (java-set-field "encoding"
          (if (dex-if-nez input-encoding)
            input-encoding
            (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getEncoding" "()~String;"))))
      (:catch ("~XMLStreamException;") e
        (dex-throw (java-new "~XmlPullParserException;" "(~String;~XmlPullParser;~Throwable;)V"
                     (dex-invoke-virtual e "~XMLStreamException;" "getMessage" "()~String;") this e)))))
  (:get "getInputEncoding" "encoding")
  (:method "defineEntityReplacementText" "(~String;~String;)V" (entity-name replacement-text) (:public))
  (:method "onTag" "()Z" () (:private)
    (java-return (b2i (or
                        (dex-if-eq (java-field "event") (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                        (dex-if-eq (java-field "event") (dex-sget "~XmlPullParser;" "END_TAG" "I"))))))
  (:method "getNamespaceCount" "(I)I" (d) (:public)
    (java-return (if (and
                       (dex-if-eq (java-field "event") (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                       (dex-if-eq d (java-field "depth")))
                   (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getNamespaceCount" "()I")
                   0)))
  (:delegate-i "getNamespacePrefix" "(I)~String;" (pos) "reader")
  (:method "getNamespaceUri" "(I)~String;" (pos) (:public)
    (java-return (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getNamespaceURI"
                   "(I)~String;" pos)))
  (:method "getNamespace" "(~String;)~String;" (prefix) (:public)
    (java-return (if (dex-if-nez (java-self "onTag" this))
                   (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getNamespaceURI"
                     "(~String;)~String;" prefix)
                   0)))
  (:get "getDepth" "depth")
  (:method "getLineNumber" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "reader"))
                   (dex-invoke-interface
                     (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getLocation"
                       "()~Location;") "~Location;" "getLineNumber" "()I")
                   -1)))
  (:method "getColumnNumber" "()I" () (:public)
    (java-return (if (dex-if-nez (java-field "reader"))
                   (dex-invoke-interface
                     (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getLocation"
                       "()~Location;") "~Location;" "getColumnNumber" "()I")
                   -1)))
  (:method "getPositionDescription" "()~String;" () (:public)
    (java-return (java-string
                   ("~String;" (dex-aget-object (dex-sget-object "~XmlPullParser;" "TYPES" "[~String;")
                                 (java-field "event")))
                   ("~String;" (if (dex-if-nez (java-self "onTag" this))
                                 (java-string " <" ("~String;" (java-self "getName" this)) ">")
                                 (dex-const-string ""))) " @" ("I" (java-self "getLineNumber" this)) ":"
                   ("I" (java-self "getColumnNumber" this)))))
  (:method "isWhitespace" "()Z" () (:public)
    (when (and
            (and
              (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "TEXT" "I"))
              (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "IGNORABLE_WHITESPACE" "I")))
            (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "CDSECT" "I")))
      (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                   (dex-const-string "no content available to check for whitespaces"))))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "text") "~String;" "length" "()I"))
                  (setq i (dex-add-int i 1)))
        (let ((c (dex-invoke-virtual (java-field "text") "~String;" "charAt" "(I)C" i)))
          (when (and (and (and (dex-if-ne c 32) (dex-if-ne c 9)) (dex-if-ne c 10)) (dex-if-ne c 13))
            (java-return 0)))))
    (java-return 1))
  (:method "getText" "()~String;" () (:public)
    (java-return (if (dex-if-eq (java-field "event") (dex-sget "~XmlPullParser;" "TEXT" "I"))
                   (java-field "text")
                   0)))
  (:method "getTextCharacters" "([I)[C" (holder) (:public)
    (when (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "TEXT" "I"))
      (progn
        (let* ((%array-1 holder) (%index-2 0)) (dex-aput %array-1 %index-2 -1))
        (let* ((%array-3 holder) (%index-4 1)) (dex-aput %array-3 %index-4 -1))
        (java-return 0)))
    (let* ((%array-5 holder) (%index-6 0)) (dex-aput %array-5 %index-6 0))
    (let* ((%array-7 holder) (%index-8 1))
      (dex-aput %array-7 %index-8 (dex-invoke-virtual (java-field "text") "~String;" "length" "()I")))
    (java-return (dex-invoke-virtual (java-field "text") "~String;" "toCharArray" "()[C")))
  (:method "getNamespace" "()~String;" () (:public)
    (when (not (dex-if-nez (java-self "onTag" this))) (java-return 0))
    (let ((ns (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getNamespaceURI" "()~String;")))
      (java-return (if (dex-if-nez ns) ns (dex-sget-object "~XmlPullParser;" "NO_NAMESPACE" "~String;")))))
  (:method "getName" "()~String;" () (:public)
    (when (not (dex-if-nez (java-self "onTag" this))) (java-return 0))
    (when (dex-if-nez (java-field "namespaces"))
      (java-return (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getLocalName" "()~String;")))
    (let ((prefix (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getPrefix" "()~String;")))
      (java-return (if (and
                         (dex-if-nez prefix)
                         (not (dex-if-nez (dex-invoke-virtual prefix "~String;" "isEmpty" "()Z"))))
                     (java-string ("~String;" prefix) ":"
                       ("~String;" (dex-invoke-interface (java-field "reader") "~XMLStreamReader;"
                                     "getLocalName" "()~String;")))
                     (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getLocalName"
                       "()~String;")))))
  (:method "getPrefix" "()~String;" () (:public)
    (when (not (dex-if-nez (java-self "onTag" this))) (java-return 0))
    (let ((p (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getPrefix" "()~String;")))
      (java-return (if (and
                         (dex-if-nez p)
                         (not (dex-if-nez (dex-invoke-virtual p "~String;" "isEmpty" "()Z"))))
                     p
                     0))))
  (:method "isEmptyElementTag" "()Z" () (:public)
    (when (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "START_TAG" "I"))
      (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                   (dex-const-string "parser must be on START_TAG to check for empty element"))))
    (java-return 0))
  (:method "getAttributeCount" "()I" () (:public)
    (java-return (if (dex-if-eq (java-field "event") (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                   (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getAttributeCount" "()I")
                   -1)))
  (:method "getAttributeNamespace" "(I)~String;" (index) (:public)
    (let ((ns (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getAttributeNamespace"
                "(I)~String;" index)))
      (java-return (if (dex-if-nez ns) ns (dex-sget-object "~XmlPullParser;" "NO_NAMESPACE" "~String;")))))
  (:method "getAttributeName" "(I)~String;" (index) (:public)
    (java-return (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getAttributeLocalName"
                   "(I)~String;" index)))
  (:method "getAttributePrefix" "(I)~String;" (index) (:public)
    (let ((p (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getAttributePrefix"
               "(I)~String;" index)))
      (java-return (if (and
                         (dex-if-nez p)
                         (not (dex-if-nez (dex-invoke-virtual p "~String;" "isEmpty" "()Z"))))
                     p
                     0))))
  (:method "getAttributeType" "(I)~String;" (index) (:public) (java-return (dex-const-string "CDATA")))
  (:method "isAttributeDefault" "(I)Z" (index) (:public) (java-return 0))
  (:delegate-i "getAttributeValue" "(I)~String;" (index) "reader")
  (:method "getAttributeValue" "(~String;~String;)~String;" (namespace name) (:public)
    (when (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "START_TAG" "I"))
      (dex-throw (java-new "Ljava/lang/IndexOutOfBoundsException;" "(~String;)V"
                   (dex-const-string "only START_TAG can have attributes"))))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-interface (java-field "reader") "~XMLStreamReader;"
                                 "getAttributeCount" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (not (dex-if-nez (dex-invoke-virtual name "~String;" "equals" "(~Object;)Z"
                                 (dex-invoke-interface (java-field "reader") "~XMLStreamReader;"
                                   "getAttributeLocalName" "(I)~String;" i))))
          (return-from continue))
        (when (or
                (dex-if-eqz namespace)
                (dex-if-nez (dex-invoke-virtual namespace "~String;" "equals" "(~Object;)Z"
                              (java-self "getAttributeNamespace" this i))))
          (java-return (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getAttributeValue"
                         "(I)~String;" i)))))
    (java-return 0))
  (:get "getEventType" "event")
  (:method "next" "()I" () (:public)
    (when (dex-if-eqz (java-field "reader"))
      (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                   (dex-const-string "setInput() must be called first."))))
    (when (dex-if-eq (java-field "event") (dex-sget "~XmlPullParser;" "END_TAG" "I"))
      (java-set-field "depth" (dex-sub-int (java-field "depth") 1)))
    (java-set-field "text" 0)
    (dex-try
      (java-loop (t)
        (when (not (dex-if-nez (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "hasNext" "()Z")))
          (java-return (let ((%value-4 (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I")))
                         (java-set-field "event" %value-4)
                         %value-4)))
        (block break-5
          (let ((%switch-6 (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "next" "()I")))
            (tagbody
              (dex-sparse-switch %switch-6 ((1) case-7) ((2) case-10) ((4 12 6) case-12) ((8) case-14)
                (:default case-16))
              case-7
              (java-set-field "depth" (dex-add-int (java-field "depth") 1))
              (java-return (let ((%value-9 (dex-sget "~XmlPullParser;" "START_TAG" "I")))
                             (java-set-field "event" %value-9)
                             %value-9))
              (return-from break-5)
              case-10
              (java-return (let ((%value-11 (dex-sget "~XmlPullParser;" "END_TAG" "I")))
                             (java-set-field "event" %value-11)
                             %value-11))
              (return-from break-5)
              case-12
              (java-set-field "text" (dex-invoke-interface (java-field "reader") "~XMLStreamReader;" "getText"
                                       "()~String;"))
              (java-return (let ((%value-13 (dex-sget "~XmlPullParser;" "TEXT" "I")))
                             (java-set-field "event" %value-13)
                             %value-13))
              (return-from break-5)
              case-14
              (java-return (let ((%value-15 (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I")))
                             (java-set-field "event" %value-15)
                             %value-15))
              (return-from break-5)
              case-16
              (return-from break-5)))))
      (:catch ("~XMLStreamException;") e
        (dex-throw (java-new "~XmlPullParserException;" "(~String;~XmlPullParser;~Throwable;)V"
                     (dex-invoke-virtual e "~XMLStreamException;" "getMessage" "()~String;") this e)))))
  (:method "nextToken" "()I" () (:public) (java-return (java-self "next" this)))
  (:method "require" "(I~String;~String;)V" (type namespace name) (:public)
    (when (or
            (or
              (dex-if-ne type (java-field "event"))
              (and
                (dex-if-nez namespace)
                (not (dex-if-nez (dex-invoke-virtual namespace "~String;" "equals" "(~Object;)Z"
                                   (dex-invoke-virtual this :self "getNamespace" "()~String;"))))))
            (and
              (dex-if-nez name)
              (not (dex-if-nez (dex-invoke-virtual name "~String;" "equals" "(~Object;)Z"
                                 (java-self "getName" this))))))
      (dex-throw (java-new "~XmlPullParserException;" "(~String;)V"
                   (java-string "expected "
                     ("~String;" (dex-aget-object (dex-sget-object "~XmlPullParser;" "TYPES" "[~String;") type))
                     " " ("~String;" (java-self "getPositionDescription" this)))))))
  (:method "nextText" "()~String;" () (:public)
    (when (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "START_TAG" "I"))
      (dex-throw (java-new "~XmlPullParserException;" "(~String;~XmlPullParser;~Throwable;)V"
                   (dex-const-string "parser must be on START_TAG to read next text") this 0)))
    (let ((e (java-self "next" this)))
      (when (dex-if-eq e (dex-sget "~XmlPullParser;" "TEXT" "I"))
        (let ((result (java-field "text")))
          (when (dex-if-ne (java-self "next" this) (dex-sget "~XmlPullParser;" "END_TAG" "I"))
            (dex-throw (java-new "~XmlPullParserException;" "(~String;~XmlPullParser;~Throwable;)V"
                         (java-string "TEXT must be immediately followed by END_TAG and not "
                           ("~String;" (dex-aget-object
                                         (dex-sget-object "~XmlPullParser;" "TYPES" "[~String;")
                                         (java-field "event")))) this 0)))
          (java-return result)))
      (when (dex-if-eq e (dex-sget "~XmlPullParser;" "END_TAG" "I")) (java-return (dex-const-string "")))
      (dex-throw (java-new "~XmlPullParserException;" "(~String;~XmlPullParser;~Throwable;)V"
                   (dex-const-string "parser must be on START_TAG or TEXT to read text") this 0))))
  (:method "nextTag" "()I" () (:public)
    (java-self "next" this)
    (when (and
            (dex-if-eq (java-field "event") (dex-sget "~XmlPullParser;" "TEXT" "I"))
            (dex-if-nez (java-self "isWhitespace" this)))
      (java-self "next" this))
    (when (and
            (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "START_TAG" "I"))
            (dex-if-ne (java-field "event") (dex-sget "~XmlPullParser;" "END_TAG" "I")))
      (dex-throw (java-new "~XmlPullParserException;" "(~String;~XmlPullParser;~Throwable;)V"
                   (dex-const-string "expected start or end tag") this 0)))
    (java-return (java-field "event"))))
(java-class "~Xml$TextSerializer;"
  (:super "~Object;" :interfaces ("~XmlSerializer;") :access (:private :static :final) :source t
    :outer "~Xml;")
  (:field "INDENT" "~String;" (:private :static :final)
    (dex-const-string "http://xmlpull.org/v1/doc/features.html#indent-output"))
  (:field "out" "~Writer;" (:private))
  (:fields "Z" (:private) "indent" "open" "afterText" "started")
  (:fields "I" (:private) "depth" "generated")
  (:fields "~ArrayList;" (:private :final) "elements" "bindings" "pending")
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "elements" (java-new "~ArrayList;" "()V"))
    (java-set-field "bindings" (java-new "~ArrayList;" "()V"))
    (java-set-field "pending" (java-new "~ArrayList;" "()V")))
  (:method "setFeature" "(~String;Z)V" (name state) (:public)
    (when (not (dex-if-nez (dex-invoke-virtual (java-sget "INDENT") "~String;" "equals" "(~Object;)Z" name)))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "unsupported feature: " ("~String;" name)))))
    (java-set-field "indent" state))
  (:method "getFeature" "(~String;)Z" (name) (:public)
    (java-return (b2i (and
                        (dex-if-nez (dex-invoke-virtual (java-sget "INDENT") "~String;" "equals" "(~Object;)Z"
                                      name))
                        (dex-if-nez (java-field "indent"))))))
  (:method "setProperty" "(~String;~Object;)V" (name value) (:public)
    (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                 (java-string "unsupported property: " ("~String;" name)))))
  (:method "getProperty" "(~String;)~Object;" (name) (:public) (java-return 0))
  (:method "setOutput" "(~OutputStream;~String;)V" (os encoding) (:public)
    (when (dex-if-eqz os)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "output stream can not be null"))))
    (dex-invoke-virtual this :self "setOutput" "(~Writer;)V"
      (java-new "Ljava/io/BufferedWriter;" "(~Writer;)V"
        (java-new "Ljava/io/OutputStreamWriter;" "(~OutputStream;~Charset;)V" os
          (dex-invoke-static "~Charset;" "forName" "(~String;)~Charset;"
            (if (dex-if-nez encoding) encoding (dex-const-string "UTF-8")))))))
  (:method "setOutput" "(~Writer;)V" (writer) (:public)
    (java-set-field "out" writer)
    (java-set-field "depth" 0)
    (java-set-field "open" (let ((%value-2 (let ((%value-1 0)) (java-set-field "started" %value-1) %value-1)))
                             (java-set-field "afterText" %value-2)
                             %value-2))
    (dex-invoke-virtual (java-field "elements") "~ArrayList;" "clear" "()V")
    (dex-invoke-virtual (java-field "bindings") "~ArrayList;" "clear" "()V")
    (dex-invoke-virtual (java-field "pending") "~ArrayList;" "clear" "()V"))
  (:method "startDocument" "(~String;~Boolean;)V" (encoding standalone) (:public)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
      (java-string "<?xml version='1.0' encoding='"
        ("~String;" (if (dex-if-nez encoding) encoding (dex-const-string "UTF-8"))) "'"
        ("~String;" (if (dex-if-nez standalone)
                      (java-string " standalone='"
                        ("~String;" (if (dex-if-nez (dex-invoke-virtual standalone "~Boolean;" "booleanValue"
                                                      "()Z"))
                                      (dex-const-string "yes")
                                      (dex-const-string "no"))) "'")
                      (dex-const-string ""))) " ?>"))
    (java-set-field "started" 1))
  (:method "endDocument" "()V" () (:public)
    (java-loop ((not (dex-if-nez (dex-invoke-virtual (java-field "elements") "~ArrayList;" "isEmpty" "()Z"))))
      (let ((e (dex-check-cast "[~String;"
                 (dex-invoke-virtual (java-field "elements") "~ArrayList;" "get" "(I)~Object;"
                   (dex-sub-int (dex-invoke-virtual (java-field "elements") "~ArrayList;" "size" "()I") 1)))))
        (java-self "endTag" this (dex-aget-object e 0) (dex-aget-object e 1))))
    (java-self "flush" this))
  (:method "setPrefix" "(~String;~String;)V" (prefix namespace) (:public)
    (dex-invoke-virtual (java-field "pending") "~ArrayList;" "add" "(~Object;)Z"
      (java-array "[~String;" (if (dex-if-nez prefix) prefix (dex-const-string "")) namespace)))
  (:method "find" "(~String;)~String;" (namespace) (:private)
    (let* ((i (dex-sub-int (dex-invoke-virtual (java-field "pending") "~ArrayList;" "size" "()I") 1)))
      (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
        (when (dex-if-nez (dex-invoke-virtual
                            (dex-aget-object
                              (dex-check-cast "[~String;"
                                (dex-invoke-virtual (java-field "pending") "~ArrayList;" "get" "(I)~Object;" i))
                              1) "~String;" "equals" "(~Object;)Z" namespace))
          (java-return (dex-aget-object
                         (dex-check-cast "[~String;"
                           (dex-invoke-virtual (java-field "pending") "~ArrayList;" "get" "(I)~Object;" i)) 0)))))
    (let* ((i-2 (dex-sub-int (dex-invoke-virtual (java-field "bindings") "~ArrayList;" "size" "()I") 1)))
      (java-loop ((dex-if-gez i-2) (setq i-2 (dex-sub-int i-2 1)))
        (when (dex-if-nez (dex-invoke-virtual
                            (dex-aget-object
                              (dex-check-cast "[~String;"
                                (dex-invoke-virtual (java-field "bindings") "~ArrayList;" "get" "(I)~Object;"
                                  i-2)) 1) "~String;" "equals" "(~Object;)Z" namespace))
          (java-return (dex-aget-object
                         (dex-check-cast "[~String;"
                           (dex-invoke-virtual (java-field "bindings") "~ArrayList;" "get" "(I)~Object;" i-2))
                         0)))))
    (java-return 0))
  (:method "getPrefix" "(~String;Z)~String;" (namespace generate-prefix) (:public)
    (let ((p (java-self "find" this namespace)))
      (when (or (dex-if-nez p) (not (dex-if-nez generate-prefix))) (java-return p))
      (setq p (java-string "n" ("I" (let* ((%old-1 (java-field "generated")) (%new-2 (dex-add-int %old-1 1)))
                                      (java-set-field "generated" %new-2)
                                      %old-1))))
      (dex-invoke-virtual (java-field "pending") "~ArrayList;" "add" "(~Object;)Z"
        (java-array "[~String;" p namespace))
      (java-return p)))
  (:get "getDepth" "depth")
  (:method "getNamespace" "()~String;" () (:public)
    (java-return (if (dex-if-nez (dex-invoke-virtual (java-field "elements") "~ArrayList;" "isEmpty" "()Z"))
                   0
                   (dex-aget-object
                     (dex-check-cast "[~String;"
                       (dex-invoke-virtual (java-field "elements") "~ArrayList;" "get" "(I)~Object;"
                         (dex-sub-int (dex-invoke-virtual (java-field "elements") "~ArrayList;" "size" "()I")
                           1))) 0))))
  (:method "getName" "()~String;" () (:public)
    (java-return (if (dex-if-nez (dex-invoke-virtual (java-field "elements") "~ArrayList;" "isEmpty" "()Z"))
                   0
                   (dex-aget-object
                     (dex-check-cast "[~String;"
                       (dex-invoke-virtual (java-field "elements") "~ArrayList;" "get" "(I)~Object;"
                         (dex-sub-int (dex-invoke-virtual (java-field "elements") "~ArrayList;" "size" "()I")
                           1))) 1))))
  (:method "qualify" "(~String;~String;Z)~String;" (namespace name attribute) (:private)
    (when (or (dex-if-eqz namespace) (dex-if-nez (dex-invoke-virtual namespace "~String;" "isEmpty" "()Z")))
      (java-return name))
    (let ((p (java-self "getPrefix" this namespace 1)))
      (when (and (dex-if-nez attribute) (dex-if-nez (dex-invoke-virtual p "~String;" "isEmpty" "()Z")))
        (progn
          (setq p (java-string "n" ("I" (let* ((%old-1 (java-field "generated"))
                                               (%new-2 (dex-add-int %old-1 1)))
                                          (java-set-field "generated" %new-2)
                                          %old-1))))
          (dex-invoke-virtual (java-field "pending") "~ArrayList;" "add" "(~Object;)Z"
            (java-array "[~String;" p namespace))))
      (java-return (if (dex-if-nez (dex-invoke-virtual p "~String;" "isEmpty" "()Z"))
                     name
                     (java-string ("~String;" p) ":" ("~String;" name))))))
  (:method "writeBindings" "()V" () (:private)
    (java-for-each (b "~ArrayList;" (java-field "pending") :as "[~String;" :by dex-invoke-virtual)
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
        (java-string " xmlns"
          ("~String;" (if (dex-if-nez (dex-invoke-virtual (dex-aget-object b 0) "~String;" "isEmpty" "()Z"))
                        (dex-const-string "")
                        (java-string ":" ("~String;" (dex-aget-object b 0))))) "=\""))
      (java-self "escape" this (dex-aget-object b 1) 1)
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 34)
      (dex-invoke-virtual (java-field "bindings") "~ArrayList;" "add" "(~Object;)Z"
        (java-array "[~String;" (dex-aget-object b 0) (dex-aget-object b 1)
          (dex-invoke-static "~Integer;" "toString" "(I)~String;" (java-field "depth")))))
    (dex-invoke-virtual (java-field "pending") "~ArrayList;" "clear" "()V"))
  (:method "closeStart" "()V" () (:private)
    (when (dex-if-nez (java-field "open"))
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 62))
    (java-set-field "open" 0))
  (:method "newline" "()V" () (:private)
    (when (or
            (or (not (dex-if-nez (java-field "indent"))) (dex-if-nez (java-field "afterText")))
            (and (not (dex-if-nez (java-field "started"))) (dex-if-eqz (java-field "depth"))))
      (java-return))
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 10)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (java-field "depth")) (setq i (dex-add-int i 1)))
        (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" (dex-const-string "  ")))))
  (:method "startTag" "(~String;~String;)~XmlSerializer;" (namespace name) (:public)
    (java-self "closeStart" this)
    (java-self "newline" this)
    (java-set-field "started" 1)
    (let ((q (java-self "qualify" this namespace name 0)))
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 60)
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" q)
      (java-set-field "depth" (dex-add-int (java-field "depth") 1))
      (java-self "writeBindings" this)
      (dex-invoke-virtual (java-field "elements") "~ArrayList;" "add" "(~Object;)Z"
        (java-array "[~String;" namespace name q))
      (java-set-field "open" 1)
      (java-set-field "afterText" 0)
      (java-return this)))
  (:method "attribute" "(~String;~String;~String;)~XmlSerializer;" (namespace name value) (:public)
    (when (not (dex-if-nez (java-field "open")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "illegal position for attribute"))))
    (let ((q (java-self "qualify" this namespace name 1)))
      (java-self "writeBindings" this)
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 32)
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" q)
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" (dex-const-string "=\""))
      (java-self "escape" this value 1)
      (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 34)
      (java-return this)))
  (:method "endTag" "(~String;~String;)~XmlSerializer;" (namespace name) (:public)
    (when (dex-if-nez (dex-invoke-virtual (java-field "elements") "~ArrayList;" "isEmpty" "()Z"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "</" ("~String;" name) "> does not close any element"))))
    (let ((e (dex-check-cast "[~String;"
               (dex-invoke-virtual (java-field "elements") "~ArrayList;" "remove" "(I)~Object;"
                 (dex-sub-int (dex-invoke-virtual (java-field "elements") "~ArrayList;" "size" "()I") 1)))))
      (java-set-field "depth" (dex-sub-int (java-field "depth") 1))
      (if (dex-if-nez (java-field "open"))
        (progn
          (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" (dex-const-string " />"))
          (java-set-field "open" 0))
        (progn
          (java-self "newline" this)
          (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" (dex-const-string "</"))
          (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" (dex-aget-object e 2))
          (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" 62)))
      (let ((d (java-field "depth")))
        (dex-invoke-virtual (java-field "bindings") "~ArrayList;" "removeIf" "(~Predicate;)Z"
          (dex-invoke-custom "~Predicate;" "test" "(~Object;)Z"
            (:invoke-static :self "lambda$endTag$0" "(I[~String;)Z") d))
        (java-set-field "afterText" 0)
        (java-return this))))
  (:method "text" "(~String;)~XmlSerializer;" (text) (:public)
    (java-self "closeStart" this)
    (java-self "escape" this text 0)
    (java-set-field "afterText" 1)
    (java-return this))
  (:method "text" "([CII)~XmlSerializer;" (buf start len) (:public)
    (java-return (dex-invoke-virtual this :self "text" "(~String;)~XmlSerializer;"
                   (java-new "~String;" "([CII)V" buf start len))))
  (:method "cdsect" "(~String;)V" (text) (:public)
    (java-self "closeStart" this)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
      (java-string "<![CDATA[" ("~String;" text) "]]>"))
    (java-set-field "afterText" 1))
  (:method "entityRef" "(~String;)V" (text) (:public)
    (java-self "closeStart" this)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
      (java-string "&" ("~String;" text) ";"))
    (java-set-field "afterText" 1))
  (:method "processingInstruction" "(~String;)V" (text) (:public)
    (java-self "closeStart" this)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
      (java-string "<?" ("~String;" text) "?>")))
  (:method "comment" "(~String;)V" (text) (:public)
    (java-self "closeStart" this)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
      (java-string "<!--" ("~String;" text) "-->")))
  (:method "docdecl" "(~String;)V" (text) (:public)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
      (java-string "<!DOCTYPE" ("~String;" text) ">")))
  (:method "ignorableWhitespace" "(~String;)V" (text) (:public)
    (java-self "closeStart" this)
    (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V" text))
  (:method "flush" "()V" () (:public)
    (java-self "closeStart" this)
    (dex-invoke-virtual (java-field "out") "~Writer;" "flush" "()V"))
  (:method "escape" "(~String;Z)V" (s attribute) (:private)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual s "~String;" "length" "()I")) (setq i (dex-add-int i 1)))
        (let ((c (dex-invoke-virtual s "~String;" "charAt" "(I)C" i)))
          (block break-3
            (let ((%switch-4 c))
              (tagbody
                (dex-sparse-switch %switch-4 ((38) case-5) ((60) case-6) ((62) case-7) ((34) case-8)
                  ((10 13 9) case-9) (:default case-10))
                case-5
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-const-string "&amp;"))
                (return-from break-3)
                case-6
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-const-string "&lt;"))
                (return-from break-3)
                case-7
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (dex-const-string "&gt;"))
                (return-from break-3)
                case-8
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                  (if (dex-if-nez attribute) (dex-const-string "&quot;") (dex-const-string "\"")))
                (return-from break-3)
                case-9
                (if (dex-if-nez attribute)
                  (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(~String;)V"
                    (java-string "&#" ("I" c) ";"))
                  (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" c))
                (return-from break-3)
                case-10
                (dex-invoke-virtual (java-field "out") "~Writer;" "write" "(I)V" c)
                (return-from break-3))))))))
  (:method "lambda$endTag$0" "(I[~String;)Z" (d b) (:private :static :synthetic)
    (java-return (b2i (dex-if-gt
                        (dex-invoke-static "~Integer;" "parseInt" "(~String;)I" (dex-aget-object b 2)) d)))))
