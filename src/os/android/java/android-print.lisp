;;;; android-print.lisp - Java classes of android-print, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/content/" "Context")
  ("android/content/pm/" "PackageManager")
  ("android/graphics/" "Rect")
  ("android/graphics/pdf/" "PdfDocument" "PdfDocument$Page" "PdfDocument$PageInfo"
    "PdfDocument$PageInfo$Builder")
  ("android/os/" "Bundle" "CancellationSignal" "Parcel" "Parcelable" "Parcelable$Creator")
  ("android/print/" "PageRange" "PageRange$1" "PrintAttributes" "PrintAttributes$1" "PrintAttributes$Builder"
    "PrintAttributes$Margins" "PrintAttributes$MediaSize" "PrintAttributes$Resolution" "PrintDocumentAdapter"
    "PrintDocumentInfo" "PrintDocumentInfo$1" "PrintDocumentInfo$Builder" "PrintJob")
  ("java/lang/" "CharSequence" "ClassLoader" "IllegalArgumentException" "Integer" "Object" "String")
  ("java/util/" "Objects"))
(java-class "~PageRange;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:field "ALL_PAGES" "~PageRange;" (:public :static :final))
  (:fields "I" (:private :final) "start" "end")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(II)V" (start end) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-ltz start)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "start cannot be less than zero."))))
    (when (dex-if-ltz end)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "end cannot be less than zero."))))
    (when (dex-if-gt start end)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "start must be lesser than end."))))
    (java-set-field "start" start)
    (java-set-field "end" end))
  (:get "getStart" "start")
  (:get "getEnd" "end")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((r 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance r :self o)
                              (dex-if-eq (dex-iget r :self "start" "I") (java-field "start")))
                            (dex-if-eq (dex-iget r :self "end" "I") (java-field "end"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int (dex-mul-int (java-field "start") 31) (java-field "end"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (if (dex-if-eq this (dex-sget-object :self "ALL_PAGES" :self))
                   (dex-const-string "PageRange[<all pages>]")
                   (java-string "PageRange[" ("I" (java-field "start")) " - " ("I" (java-field "end")) "]"))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "ALL_PAGES" :self (java-new :self "(II)V" 0 (dex-sget "~Integer;" "MAX_VALUE" "I")))
    (java-sput "CREATOR" (java-new "~PageRange$1;" "()V"))))
(java-class "~PageRange$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~PageRange;" (in) (:public)
    (java-return (dex-check-cast "~PageRange;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~PageRange;" (size) (:public) (java-return (dex-new-array "[~PageRange;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~PageRange;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~PageRange;"))
(java-class "~PrintAttributes;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:consts ("COLOR_MODE_MONOCHROME" 1) ("COLOR_MODE_COLOR" 2) ("DUPLEX_MODE_NONE" 1)
    ("DUPLEX_MODE_LONG_EDGE" 2) ("DUPLEX_MODE_SHORT_EDGE" 4))
  (:field "mediaSize" "~PrintAttributes$MediaSize;" (:private))
  (:field "resolution" "~PrintAttributes$Resolution;" (:private))
  (:field "minMargins" "~PrintAttributes$Margins;" (:private))
  (:fields "I" (:private) "colorMode" "duplexMode")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:super-init "()V" () (:constructor))
  (:get "getMediaSize" "mediaSize")
  (:get "getResolution" "resolution")
  (:get "getMinMargins" "minMargins")
  (:get "getColorMode" "colorMode")
  (:get "getDuplexMode" "duplexMode")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((a 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (and
                                  (and
                                    (java-instance a :self o)
                                    (dex-if-eq (dex-iget a :self "colorMode" "I") (java-field "colorMode")))
                                  (dex-if-eq (dex-iget a :self "duplexMode" "I") (java-field "duplexMode")))
                                (dex-if-nez (dex-invoke-static "~Objects;" "equals" "(~Object;~Object;)Z"
                                              (dex-iget-object a :self "mediaSize"
                                                "~PrintAttributes$MediaSize;") (java-field "mediaSize"))))
                              (dex-if-nez (dex-invoke-static "~Objects;" "equals" "(~Object;~Object;)Z"
                                            (dex-iget-object a :self "resolution"
                                              "~PrintAttributes$Resolution;") (java-field "resolution"))))
                            (dex-if-nez (dex-invoke-static "~Objects;" "equals" "(~Object;~Object;)Z"
                                          (dex-iget-object a :self "minMargins" "~PrintAttributes$Margins;")
                                          (java-field "minMargins")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~Objects;" "hash" "([~Object;)I"
                   (java-array "[~Object;" (java-field "mediaSize") (java-field "resolution")
                     (java-field "minMargins")
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "colorMode"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "duplexMode"))))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~PrintAttributes$1;" "()V"))))
(java-class "~PrintAttributes$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~PrintAttributes;" (in) (:public)
    (java-return (dex-check-cast "~PrintAttributes;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~PrintAttributes;" (size) (:public)
    (java-return (dex-new-array "[~PrintAttributes;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~PrintAttributes;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~PrintAttributes;"))
(java-class "~PrintAttributes$MediaSize;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PrintAttributes;")
  (:fields "~PrintAttributes$MediaSize;" (:public :static :final) "UNKNOWN_PORTRAIT" "UNKNOWN_LANDSCAPE")
  (:fields "~String;" (:private :final) "id" "label")
  (:fields "I" (:private :final) "widthMils" "heightMils")
  (:method "<init>" "(~String;~String;II)V" (id label width-mils height-mils) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-lez width-mils)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "widthMils cannot be less than or equal to zero."))))
    (when (dex-if-lez height-mils)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "heightMils cannot be less than or equal to zero."))))
    (java-set-field "id" id)
    (java-set-field "label" label)
    (java-set-field "widthMils" width-mils)
    (java-set-field "heightMils" height-mils))
  (:get "getId" "id")
  (:method "getLabel" "(~PackageManager;)~String;" (package-manager) (:public)
    (java-return (java-field "label")))
  (:get "getWidthMils" "widthMils")
  (:get "getHeightMils" "heightMils")
  (:method "isPortrait" "()Z" () (:public)
    (java-return (b2i (dex-if-ge (java-field "heightMils") (java-field "widthMils")))))
  (:method "asPortrait" "()~PrintAttributes$MediaSize;" () (:public)
    (java-return (if (dex-if-nez (java-self "isPortrait" this))
                   this
                   (java-new :self "(~String;~String;II)V" (java-field "id") (java-field "label")
                     (java-field "heightMils") (java-field "widthMils")))))
  (:method "asLandscape" "()~PrintAttributes$MediaSize;" () (:public)
    (java-return (if (dex-if-nez (java-self "isPortrait" this))
                   (java-new :self "(~String;~String;II)V" (java-field "id") (java-field "label")
                     (java-field "heightMils") (java-field "widthMils"))
                   this)))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((m 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance m :self o)
                              (dex-if-eq (dex-iget m :self "widthMils" "I") (java-field "widthMils")))
                            (dex-if-eq (dex-iget m :self "heightMils" "I") (java-field "heightMils"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int (dex-mul-int (java-field "widthMils") 31) (java-field "heightMils"))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "UNKNOWN_PORTRAIT"
      :self (java-new :self "(~String;~String;II)V" (dex-const-string "UNKNOWN_PORTRAIT")
              (dex-const-string "android") 1 (dex-sget "~Integer;" "MAX_VALUE" "I")))
    (dex-sput-object :self "UNKNOWN_LANDSCAPE"
      :self (java-new :self "(~String;~String;II)V" (dex-const-string "UNKNOWN_LANDSCAPE")
              (dex-const-string "android") (dex-sget "~Integer;" "MAX_VALUE" "I") 1))))
(java-class "~PrintAttributes$Resolution;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PrintAttributes;")
  (:fields "~String;" (:private :final) "id" "label")
  (:fields "I" (:private :final) "horizontalDpi" "verticalDpi")
  (:method "<init>" "(~String;~String;II)V" (id label horizontal-dpi vertical-dpi) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "id" id)
    (java-set-field "label" label)
    (java-set-field "horizontalDpi" horizontal-dpi)
    (java-set-field "verticalDpi" vertical-dpi))
  (:get "getId" "id")
  (:get "getLabel" "label")
  (:get "getHorizontalDpi" "horizontalDpi")
  (:get "getVerticalDpi" "verticalDpi")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((r 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance r :self o)
                              (dex-if-eq (dex-iget r :self "horizontalDpi" "I") (java-field "horizontalDpi")))
                            (dex-if-eq (dex-iget r :self "verticalDpi" "I") (java-field "verticalDpi"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int (dex-mul-int (java-field "horizontalDpi") 31) (java-field "verticalDpi")))))
(java-class "~PrintAttributes$Margins;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PrintAttributes;")
  (:field "NO_MARGINS" "~PrintAttributes$Margins;" (:public :static :final))
  (:fields "I" (:private :final) "left" "top" "right" "bottom")
  (:method "<init>" "(IIII)V" (left-mils top-mils right-mils bottom-mils) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "left" left-mils)
    (java-set-field "top" top-mils)
    (java-set-field "right" right-mils)
    (java-set-field "bottom" bottom-mils))
  (:get "getLeftMils" "left")
  (:get "getTopMils" "top")
  (:get "getRightMils" "right")
  (:get "getBottomMils" "bottom")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((m 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (and
                                  (java-instance m :self o)
                                  (dex-if-eq (dex-iget m :self "left" "I") (java-field "left")))
                                (dex-if-eq (dex-iget m :self "top" "I") (java-field "top")))
                              (dex-if-eq (dex-iget m :self "right" "I") (java-field "right")))
                            (dex-if-eq (dex-iget m :self "bottom" "I") (java-field "bottom"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~Objects;" "hash" "([~Object;)I"
                   (java-array "[~Object;"
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "left"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "top"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "right"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "bottom"))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "NO_MARGINS" :self (java-new :self "(IIII)V" 0 0 0 0))))
(java-class "~PrintAttributes$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PrintAttributes;")
  (:field "attributes" "~PrintAttributes;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "attributes" (java-new "~PrintAttributes;" "()V")))
  (:method "setMediaSize" "(~PrintAttributes$MediaSize;)~PrintAttributes$Builder;" (media-size) (:public)
    (let* ((%object-1 (java-field "attributes")))
      (dex-iput-object %object-1 "~PrintAttributes;" "mediaSize" "~PrintAttributes$MediaSize;" media-size))
    (java-return this))
  (:method "setResolution" "(~PrintAttributes$Resolution;)~PrintAttributes$Builder;" (resolution) (:public)
    (let* ((%object-1 (java-field "attributes")))
      (dex-iput-object %object-1 "~PrintAttributes;" "resolution" "~PrintAttributes$Resolution;" resolution))
    (java-return this))
  (:method "setMinMargins" "(~PrintAttributes$Margins;)~PrintAttributes$Builder;" (margins) (:public)
    (let* ((%object-1 (java-field "attributes")))
      (dex-iput-object %object-1 "~PrintAttributes;" "minMargins" "~PrintAttributes$Margins;" margins))
    (java-return this))
  (:method "setColorMode" "(I)~PrintAttributes$Builder;" (color-mode) (:public)
    (let* ((%object-1 (java-field "attributes")))
      (dex-iput %object-1 "~PrintAttributes;" "colorMode" "I" color-mode))
    (java-return this))
  (:method "setDuplexMode" "(I)~PrintAttributes$Builder;" (duplex-mode) (:public)
    (let* ((%object-1 (java-field "attributes")))
      (dex-iput %object-1 "~PrintAttributes;" "duplexMode" "I" duplex-mode))
    (java-return this))
  (:method "build" "()~PrintAttributes;" () (:public)
    (let ((a (java-new "~PrintAttributes;" "()V")))
      (dex-iput-object a "~PrintAttributes;" "mediaSize" "~PrintAttributes$MediaSize;"
        (dex-iget-object (java-field "attributes") "~PrintAttributes;" "mediaSize"
          "~PrintAttributes$MediaSize;"))
      (dex-iput-object a "~PrintAttributes;" "resolution" "~PrintAttributes$Resolution;"
        (dex-iget-object (java-field "attributes") "~PrintAttributes;" "resolution"
          "~PrintAttributes$Resolution;"))
      (dex-iput-object a "~PrintAttributes;" "minMargins" "~PrintAttributes$Margins;"
        (dex-iget-object (java-field "attributes") "~PrintAttributes;" "minMargins"
          "~PrintAttributes$Margins;"))
      (dex-iput a "~PrintAttributes;" "colorMode" "I"
        (dex-iget (java-field "attributes") "~PrintAttributes;" "colorMode" "I"))
      (dex-iput a "~PrintAttributes;" "duplexMode" "I"
        (dex-iget (java-field "attributes") "~PrintAttributes;" "duplexMode" "I"))
      (java-return a))))
(java-class "~PrintDocumentAdapter;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:field "EXTRA_PRINT_PREVIEW" "~String;" (:public :static :final) (dex-const-string "EXTRA_PRINT_PREVIEW"))
  (:super-init "()V" ())
  (:method "onStart" "()V" () (:public))
  (:method "onLayout"
      "(~PrintAttributes;~PrintAttributes;~CancellationSignal;Landroid/print/PrintDocumentAdapter$LayoutResultCallback;~Bundle;)V"
      (old-attributes new-attributes cancellation-signal callback extras) (:public :abstract))
  (:method "onWrite"
      "([~PageRange;Landroid/os/ParcelFileDescriptor;~CancellationSignal;Landroid/print/PrintDocumentAdapter$WriteResultCallback;)V"
      (pages destination cancellation-signal callback) (:public :abstract))
  (:method "onFinish" "()V" () (:public)))
(java-class "Landroid/print/PrintDocumentAdapter$LayoutResultCallback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~PrintDocumentAdapter;")
  (:super-init "()V" ())
  (:method "onLayoutFinished" "(~PrintDocumentInfo;Z)V" (info changed) (:public))
  (:method "onLayoutFailed" "(~CharSequence;)V" (error) (:public))
  (:method "onLayoutCancelled" "()V" () (:public)))
(java-class "Landroid/print/PrintDocumentAdapter$WriteResultCallback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~PrintDocumentAdapter;")
  (:super-init "()V" ())
  (:method "onWriteFinished" "([~PageRange;)V" (pages) (:public))
  (:method "onWriteFailed" "(~CharSequence;)V" (error) (:public))
  (:method "onWriteCancelled" "()V" () (:public)))
(java-class "~PrintDocumentInfo;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:consts ("PAGE_COUNT_UNKNOWN" -1) ("CONTENT_TYPE_UNKNOWN" -1) ("CONTENT_TYPE_DOCUMENT" 0)
    ("CONTENT_TYPE_PHOTO" 1))
  (:field "name" "~String;" (:private :final))
  (:fields "I" (:private :final) "pageCount" "contentType")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~String;II)V" (name page-count content-type) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "name" name)
    (java-set-field "pageCount" page-count)
    (java-set-field "contentType" content-type))
  (:get "getName" "name")
  (:get "getPageCount" "pageCount")
  (:get "getContentType" "contentType")
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~PrintDocumentInfo$1;" "()V"))))
(java-class "~PrintDocumentInfo$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~PrintDocumentInfo;" (in) (:public)
    (java-return (dex-check-cast "~PrintDocumentInfo;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~PrintDocumentInfo;" (size) (:public)
    (java-return (dex-new-array "[~PrintDocumentInfo;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~PrintDocumentInfo;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~PrintDocumentInfo;"))
(java-class "~PrintDocumentInfo$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PrintDocumentInfo;")
  (:field "name" "~String;" (:private :final))
  (:fields "I" (:private) "pageCount" "contentType")
  (:method "<init>" "(~String;)V" (name) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "pageCount" (dex-sget "~PrintDocumentInfo;" "PAGE_COUNT_UNKNOWN" "I"))
    (java-set-field "contentType" (dex-sget "~PrintDocumentInfo;" "CONTENT_TYPE_DOCUMENT" "I"))
    (when (or (dex-if-eqz name) (dex-if-nez (dex-invoke-virtual name "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "name cannot be empty"))))
    (java-set-field "name" name))
  (:method "setPageCount" "(I)~PrintDocumentInfo$Builder;" (page-count) (:public)
    (when (and
            (dex-if-ltz page-count)
            (dex-if-ne page-count (dex-sget "~PrintDocumentInfo;" "PAGE_COUNT_UNKNOWN" "I")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "pageCount must be greater than or equal to zero or PAGE_COUNT_UNKNOWN"))))
    (java-set-field "pageCount" page-count)
    (java-return this))
  (:method "setContentType" "(I)~PrintDocumentInfo$Builder;" (type) (:public)
    (java-set-field "contentType" type)
    (java-return this))
  (:method "build" "()~PrintDocumentInfo;" () (:public)
    (java-return (java-new "~PrintDocumentInfo;" "(~String;II)V" (java-field "name") (java-field "pageCount")
                   (java-field "contentType")))))
(java-class "~PrintJob;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor)))
(java-class "Landroid/print/PrintManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" ())
  (:method "print" "(~String;~PrintDocumentAdapter;~PrintAttributes;)~PrintJob;"
      (print-job-name document-adapter attributes) (:public)
    (java-return 0)))
(java-class "Landroid/print/pdf/PrintedPdfDocument;"
  (:super "~PdfDocument;" :access (:public) :source t)
  (:fields "I" (:private :final) "width" "height")
  (:field "content" "~Rect;" (:private :final))
  (:method "<init>" "(~Context;~PrintAttributes;)V" (context attributes) (:public :constructor)
    (dex-invoke-direct this "~PdfDocument;" "<init>" "()V")
    (let ((size (dex-invoke-virtual attributes "~PrintAttributes;" "getMediaSize"
                  "()~PrintAttributes$MediaSize;")))
      (let ((margins (dex-invoke-virtual attributes "~PrintAttributes;" "getMinMargins"
                       "()~PrintAttributes$Margins;")))
        (java-set-field "width" (java-static "points" (dex-invoke-virtual size "~PrintAttributes$MediaSize;"
                                                        "getWidthMils" "()I")))
        (java-set-field "height" (java-static "points" (dex-invoke-virtual size "~PrintAttributes$MediaSize;"
                                                         "getHeightMils" "()I")))
        (java-set-field "content"
          (if (dex-if-eqz margins)
            (java-new "~Rect;" "(IIII)V" 0 0 (java-field "width") (java-field "height"))
            (java-new "~Rect;" "(IIII)V"
              (java-static "points" (dex-invoke-virtual margins "~PrintAttributes$Margins;" "getLeftMils"
                                      "()I"))
              (java-static "points" (dex-invoke-virtual margins "~PrintAttributes$Margins;" "getTopMils" "()I"))
              (dex-sub-int (java-field "width")
                (java-static "points" (dex-invoke-virtual margins "~PrintAttributes$Margins;" "getRightMils"
                                        "()I")))
              (dex-sub-int (java-field "height")
                (java-static "points" (dex-invoke-virtual margins "~PrintAttributes$Margins;" "getBottomMils"
                                        "()I")))))))))
  (:method "points" "(I)I" (mils) (:private :static)
    (java-return (dex-long-to-int (dex-div-long (dex-mul-long (dex-int-to-long mils) 72)
                                    (dex-int-to-long 1000)))))
  (:method "startPage" "(I)~PdfDocument$Page;" (page-number) (:public)
    (java-return (dex-invoke-virtual this :self "startPage" "(~PdfDocument$PageInfo;)~PdfDocument$Page;"
                   (dex-invoke-virtual
                     (dex-invoke-virtual
                       (java-new "~PdfDocument$PageInfo$Builder;" "(III)V" (java-field "width")
                         (java-field "height") page-number) "~PdfDocument$PageInfo$Builder;" "setContentRect"
                       "(~Rect;)~PdfDocument$PageInfo$Builder;" (java-field "content"))
                     "~PdfDocument$PageInfo$Builder;" "create" "()~PdfDocument$PageInfo;"))))
  (:get "getPageWidth" "width")
  (:get "getPageHeight" "height")
  (:get "getPageContentRect" "content"))
