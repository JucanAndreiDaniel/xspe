;;;; android-text.lisp - Java classes of android-text, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/content/" "Context" "Intent")
  ("android/content/res/" "ColorStateList" "Resources")
  ("android/graphics/" "Bitmap" "Canvas" "Color" "Paint" "Paint$FontMetrics" "Paint$FontMetricsInt" "Path"
    "Path$Direction" "Rect" "RectF" "Typeface")
  ("android/graphics/drawable/" "BitmapDrawable" "ColorDrawable" "Drawable")
  ("android/graphics/text/" "LineBreakConfig")
  ("android/net/" "Uri")
  ("android/os/" "LocaleList" "Parcel" "Parcelable$Creator" "PersistableBundle")
  ("android/text/" "BoringLayout" "BoringLayout$Metrics" "Editable" "Editable$Factory" "GetChars" "Html"
    "Html$ImageGetter" "Html$Open" "Html$TagHandler" "InputFilter" "InputType" "Layout" "Layout$Alignment"
    "Layout$TextInclusionStrategy" "NoCopySpan" "NoCopySpan$Concrete" "ParcelableSpan" "PrecomputedText"
    "PrecomputedText$Params" "PrecomputedText$Params$Builder" "SegmentFinder" "Selection" "SpanSet"
    "Spannable" "Spannable$Factory" "SpannableString" "SpannableStringBuilder" "Spanned" "SpannedString"
    "StaticLayout" "StaticLayout$Builder" "TextDirectionHeuristic" "TextDirectionHeuristics"
    "TextDirectionHeuristics$Heuristic" "TextPaint" "TextUtils" "TextUtils$1" "TextUtils$EllipsizeCallback"
    "TextUtils$TruncateAt" "TextWatcher")
  ("android/text/format/" "DateUtils" "Formatter")
  ("android/text/method/" "BaseKeyListener" "KeyListener" "LinkMovementMethod" "MetaKeyKeyListener"
    "MovementMethod" "PasswordTransformationMethod" "PasswordTransformationMethod$Dots"
    "ReplacementTransformationMethod" "SingleLineTransformationMethod" "TransformationMethod")
  ("android/text/style/" "CharacterStyle" "ClickableSpan" "DynamicDrawableSpan" "ForegroundColorSpan"
    "ImageSpan" "LeadingMarginSpan" "LineHeightSpan" "LineHeightSpan$WithDensity" "LocaleSpan"
    "MetricAffectingSpan" "ParagraphStyle" "RelativeSizeSpan" "ReplacementSpan" "ScaleXSpan"
    "StrikethroughSpan" "StyleSpan" "SubscriptSpan" "SuperscriptSpan" "TtsSpan" "TtsSpan$Builder"
    "TypefaceSpan" "URLSpan" "UnderlineSpan" "UpdateAppearance" "UpdateLayout" "WrapTogetherSpan")
  ("android/text/util/" "Linkify" "Linkify$MatchFilter" "Linkify$TransformFilter")
  ("android/view/" "KeyEvent" "View")
  ("android/widget/" "TextView")
  ("java/lang/" "Appendable" "CharSequence" "Character" "Class" "Double" "Enum" "IllegalArgumentException"
    "Integer" "Iterable" "Long" "Math" "Object" "Record" "String" "StringBuilder" "System")
  ("java/lang/reflect/" "Array")
  ("java/text/" "BreakIterator" "DateFormat" "SimpleDateFormat")
  ("java/time/" "Instant" "LocalDate" "ZoneId" "ZonedDateTime")
  ("java/util/" "ArrayList" "Arrays" "Calendar" "Date" "Iterator" "Locale" "Map")
  ("java/util/regex/" "Matcher" "Pattern")
  ("org/xml/sax/" "XMLReader"))
(java-class "Landroid/text/AndroidCharacter;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("EAST_ASIAN_WIDTH_NEUTRAL" 0) ("EAST_ASIAN_WIDTH_AMBIGUOUS" 1) ("EAST_ASIAN_WIDTH_HALF_WIDTH" 2)
    ("EAST_ASIAN_WIDTH_FULL_WIDTH" 3) ("EAST_ASIAN_WIDTH_NARROW" 4) ("EAST_ASIAN_WIDTH_WIDE" 5))
  (:field "MIRRORS" "~String;" (:private :static :final)
    (dex-const-string (dex-utf16 40 41 60 62 91 93 123 125 171 187 8249 8250 8261 8262 8317 8318 8333 8334
                        8804 8805 8712 8715 8834 8835 8838 8839 9001 9002 10214 10215 10216 10217 10218 10219
                        12296 12297 12298 12299 12300 12301 12302 12303 12304 12305 12308 12309 12310 12311
                        12312 12313 12314 12315 65288 65289 65308 65310 65339 65341 65371 65373 65375 65376
                        65378 65379)))
  (:super-init "()V" ())
  (:method "getMirror" "(C)C" (ch) (:public :static)
    (let ((i (dex-invoke-virtual (java-sget "MIRRORS") "~String;" "indexOf" "(I)I" ch)))
      (java-return (if (dex-if-ltz i)
                     ch
                     (dex-invoke-virtual (java-sget "MIRRORS") "~String;" "charAt" "(I)C" (dex-xor-int i 1))))))
  (:method "mirror" "([CII)Z" (text start count) (:public :static)
    (let ((changed 0))
      (let* ((i start))
        (java-loop ((dex-if-lt i (dex-add-int start count)) (setq i (dex-add-int i 1)))
          (let ((m (java-static "getMirror" (dex-aget-char text i))))
            (when (dex-if-ne m (dex-aget-char text i))
              (progn
                (let* ((%array-3 text) (%index-4 i)) (dex-aput-char %array-3 %index-4 m))
                (setq changed 1))))))
      (java-return changed))))
(java-class "Landroid/text/Annotation;"
  (:super "~Object;" :interfaces ("~ParcelableSpan;") :access (:public) :source t)
  (:fields "~String;" (:private :final) "key" "value")
  (:method "<init>" "(~String;~String;)V" (key value) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "key" key)
    (java-set-field "value" value))
  (:get "getKey" "key")
  (:get "getValue" "value")
  (:method "getSpanTypeId" "()I" () (:public) (java-return 18))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeString" "(~String;)V" (java-field "key"))
    (dex-invoke-virtual dest "~Parcel;" "writeString" "(~String;)V" (java-field "value"))))
(java-class "~BoringLayout;"
  (:super "~Layout;" :access (:public) :source t)
  (:method "<init>" "(~CharSequence;~TextPaint;I~Layout$Alignment;FF~BoringLayout$Metrics;Z)V"
      (source paint outerwidth align spacing-mult spacing-add metrics include-pad) (:public :constructor)
    (dex-invoke-direct this :self "<init>"
      "(~CharSequence;~TextPaint;I~Layout$Alignment;FF~BoringLayout$Metrics;Z~TextUtils$TruncateAt;I)V" source
      paint outerwidth align spacing-mult spacing-add metrics include-pad 0 outerwidth))
  (:method "<init>"
      "(~CharSequence;~TextPaint;I~Layout$Alignment;FF~BoringLayout$Metrics;Z~TextUtils$TruncateAt;I)V"
      (source paint outerwidth align spacing-mult spacing-add metrics include-pad ellipsize ellipsized-width)
      (:public :constructor)
    (dex-invoke-direct this "~Layout;" "<init>" "(~CharSequence;~TextPaint;I~Layout$Alignment;FF)V" source
      paint outerwidth align spacing-mult spacing-add)
    (dex-invoke-virtual this :self "generate" "(III~TextUtils$TruncateAt;IZ[I[I)V" 0
      (dex-invoke-interface source "~CharSequence;" "length" "()I") 1 ellipsize ellipsized-width include-pad 0
      0))
  (:method "<init>"
      "(~CharSequence;~TextPaint;I~Layout$Alignment;FF~BoringLayout$Metrics;Z~TextUtils$TruncateAt;IZ)V"
      (source paint outer-width align spacing-mult spacing-add metrics include-pad ellipsize ellipsized-width
        use-fallback-line-spacing) (:public :constructor)
    (dex-invoke-direct this :self "<init>"
      "(~CharSequence;~TextPaint;I~Layout$Alignment;FF~BoringLayout$Metrics;Z~TextUtils$TruncateAt;I)V" source
      paint outer-width align spacing-mult spacing-add metrics include-pad ellipsize ellipsized-width))
  (:method "make" "(~CharSequence;~TextPaint;I~Layout$Alignment;FF~BoringLayout$Metrics;Z)~BoringLayout;"
      (source paint outer-width align spacing-mult spacing-add metrics include-pad) (:public :static)
    (java-return (java-new :self "(~CharSequence;~TextPaint;I~Layout$Alignment;FF~BoringLayout$Metrics;Z)V"
                   source paint outer-width align spacing-mult spacing-add metrics include-pad)))
  (:method "isBoring" "(~CharSequence;~TextPaint;)~BoringLayout$Metrics;" (text paint) (:public :static)
    (java-return (dex-invoke-static :self "isBoring"
                   "(~CharSequence;~TextPaint;~BoringLayout$Metrics;)~BoringLayout$Metrics;" text paint 0)))
  (:method "isBoring" "(~CharSequence;~TextPaint;~BoringLayout$Metrics;)~BoringLayout$Metrics;"
      (text paint metrics) (:public :static)
    (java-return (dex-invoke-static :self "isBoring"
                   "(~CharSequence;~TextPaint;~TextDirectionHeuristic;Z~BoringLayout$Metrics;)~BoringLayout$Metrics;"
                   text paint
                   (dex-sget-object "~TextDirectionHeuristics;" "FIRSTSTRONG_LTR" "~TextDirectionHeuristic;")
                   0 metrics)))
  (:method "isBoring"
      "(~CharSequence;~TextPaint;~TextDirectionHeuristic;~BoringLayout$Metrics;)~BoringLayout$Metrics;"
      (text paint text-dir metrics) (:public :static)
    (java-return (dex-invoke-static :self "isBoring"
                   "(~CharSequence;~TextPaint;~TextDirectionHeuristic;Z~BoringLayout$Metrics;)~BoringLayout$Metrics;"
                   text paint text-dir 0 metrics)))
  (:method "isBoring"
      "(~CharSequence;~TextPaint;~TextDirectionHeuristic;Z~BoringLayout$Metrics;)~BoringLayout$Metrics;"
      (text paint text-dir use-fallback-line-spacing metrics) (:public :static)
    :form
    (let ((s 0) (s-2 0))
      (block method
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-invoke-interface text "~CharSequence;" "length" "()I"))
                      (setq i (dex-add-int i 1)))
            (let ((c (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C" i)))
              (when (or
                      (or
                        (or (or (dex-if-eq c 10) (dex-if-eq c 9)) (and (dex-if-ge c 1424) (dex-if-le c 2303)))
                        (and (dex-if-ge c 55296) (dex-if-le c 57343)))
                      (and (dex-if-ge c 64285) (dex-if-le c 65276)))
                (java-return 0)))))
        (when (and
                (java-instance s "~Spanned;" text)
                (dex-if-gtz (dex-array-length (dex-check-cast "[~ParagraphStyle;"
                                                (dex-invoke-interface s "~Spanned;" "getSpans"
                                                  "(II~Class;)[~Object;" 0
                                                  (dex-invoke-interface text "~CharSequence;" "length" "()I")
                                                  (dex-const-class "~ParagraphStyle;"))))))
          (java-return 0))
        (when (and
                (java-instance s-2 "~Spanned;" text)
                (dex-if-gtz (dex-array-length (dex-check-cast "[~MetricAffectingSpan;"
                                                (dex-invoke-interface s-2 "~Spanned;" "getSpans"
                                                  "(II~Class;)[~Object;" 0
                                                  (dex-invoke-interface text "~CharSequence;" "length" "()I")
                                                  (dex-const-class "~MetricAffectingSpan;"))))))
          (java-return 0))
        (let ((m (if (dex-if-nez metrics) metrics (java-new "~BoringLayout$Metrics;" "()V"))))
          (dex-invoke-virtual paint "~TextPaint;" "getFontMetricsInt" "(~Paint$FontMetricsInt;)I" m)
          (dex-iput m "~BoringLayout$Metrics;" "width" "I"
            (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                 (dex-float-to-double (dex-invoke-virtual paint "~TextPaint;" "measureText"
                                                        "(~CharSequence;II)F" text 0
                                                        (dex-invoke-interface text "~CharSequence;" "length"
                                                          "()I"))))))
          (java-return m)))))
  (:method "isBoring"
      "(~CharSequence;~TextPaint;~TextDirectionHeuristic;Z~Paint$FontMetrics;~BoringLayout$Metrics;)~BoringLayout$Metrics;"
      (text paint text-dir use-fallback-line-spacing minimum-font-metrics metrics) (:public :static)
    (java-return (dex-invoke-static :self "isBoring"
                   "(~CharSequence;~TextPaint;~TextDirectionHeuristic;Z~BoringLayout$Metrics;)~BoringLayout$Metrics;"
                   text paint text-dir use-fallback-line-spacing metrics))))
(java-class "~BoringLayout$Metrics;"
  (:super "~Paint$FontMetricsInt;" :access (:public :static) :source t :outer "~BoringLayout;")
  (:field "width" "I" (:public))
  (:super-init "()V" ())
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string
                   ("~String;" (dex-invoke-super this "~Paint$FontMetricsInt;" "toString" "()~String;"))
                   " width=" ("I" (java-field "width"))))))
(java-class "Landroid/text/ClipboardManager;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "getText" "()~CharSequence;" () (:public :abstract))
  (:method "setText" "(~CharSequence;)V" (text) (:public :abstract))
  (:method "hasText" "()Z" () (:public :abstract)))
(java-class "~Editable;"
  (:super "~Object;" :interfaces ("~CharSequence;" "~GetChars;" "~Spannable;" "~Appendable;")
    :access (:public :abstract :interface) :source t)
  (:method "replace" "(II~CharSequence;II)~Editable;" (st en source start end) (:public :abstract))
  (:method "replace" "(II~CharSequence;)~Editable;" (st en text) (:public :abstract))
  (:method "insert" "(I~CharSequence;II)~Editable;" (where text start end) (:public :abstract))
  (:method "insert" "(I~CharSequence;)~Editable;" (where text) (:public :abstract))
  (:method "delete" "(II)~Editable;" (st en) (:public :abstract))
  (:method "append" "(~CharSequence;)~Editable;" (text) (:public :abstract))
  (:method "append" "(~CharSequence;II)~Editable;" (text start end) (:public :abstract))
  (:method "append" "(C)~Editable;" (text) (:public :abstract))
  (:method "clear" "()V" () (:public :abstract))
  (:method "clearSpans" "()V" () (:public :abstract))
  (:method "setFilters" "([~InputFilter;)V" (filters) (:public :abstract))
  (:method "getFilters" "()[~InputFilter;" () (:public :abstract))
  (:bridge-i "append" "(C)~Appendable;" "(C)~Editable;")
  (:bridge-i "append" "(~CharSequence;)~Appendable;" "(~CharSequence;)~Editable;")
  (:bridge-i "append" "(~CharSequence;II)~Appendable;" "(~CharSequence;II)~Editable;"))
(java-class "~Editable$Factory;"
  (:super "~Object;" :access (:public :static) :source t :outer "~Editable;")
  (:field "INSTANCE" "~Editable$Factory;" (:private :static :final))
  (:super-init "()V" ())
  (:method "getInstance" "()~Editable$Factory;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "newEditable" "(~CharSequence;)~Editable;" (source) (:public)
    (java-return (java-new "~SpannableStringBuilder;" "(~CharSequence;)V" source)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))))
(java-class "~GetChars;"
  (:super "~Object;" :interfaces ("~CharSequence;") :access (:public :abstract :interface) :source t)
  (:method "getChars" "(II[CI)V" (start end dest destoff) (:public :abstract)))
(java-class "Landroid/text/GraphemeClusterSegmentFinder;"
  (:super "~SegmentFinder;" :access (:public) :source t)
  (:field "it" "~BreakIterator;" (:private :final))
  (:field "length" "I" (:private :final))
  (:method "<init>" "(~CharSequence;~TextPaint;)V" (text paint) (:public :constructor)
    (dex-invoke-direct this "~SegmentFinder;" "<init>" "()V")
    (java-set-field "it" (dex-invoke-static "~BreakIterator;" "getCharacterInstance" "()~BreakIterator;"))
    (dex-invoke-virtual (java-field "it") "~BreakIterator;" "setText" "(~String;)V"
      (dex-invoke-interface text "~CharSequence;" "toString" "()~String;"))
    (java-set-field "length" (dex-invoke-interface text "~CharSequence;" "length" "()I")))
  (:method "previousStartBoundary" "(I)I" (offset) (:public)
    (java-return (if (dex-if-lez offset)
                   (dex-sget "~SegmentFinder;" "DONE" "I")
                   (dex-invoke-virtual (java-field "it") "~BreakIterator;" "preceding" "(I)I"
                     (dex-invoke-static "~Math;" "min" "(II)I" offset (java-field "length"))))))
  (:method "previousEndBoundary" "(I)I" (offset) (:public)
    (java-return (if (dex-if-lez offset)
                   (dex-sget "~SegmentFinder;" "DONE" "I")
                   (if (dex-if-eqz (dex-invoke-virtual (java-field "it") "~BreakIterator;" "preceding" "(I)I"
                                     (dex-invoke-static "~Math;" "min" "(II)I" offset (java-field "length"))))
                     (dex-sget "~SegmentFinder;" "DONE" "I")
                     (dex-invoke-virtual (java-field "it") "~BreakIterator;" "current" "()I")))))
  (:method "nextStartBoundary" "(I)I" (offset) (:public)
    (let ((n (if (dex-if-ge offset (java-field "length"))
               (dex-sget "~SegmentFinder;" "DONE" "I")
               (dex-invoke-virtual (java-field "it") "~BreakIterator;" "following" "(I)I" offset))))
      (java-return (if (dex-if-ge n (java-field "length")) (dex-sget "~SegmentFinder;" "DONE" "I") n))))
  (:method "nextEndBoundary" "(I)I" (offset) (:public)
    (java-return (if (dex-if-ge offset (java-field "length"))
                   (dex-sget "~SegmentFinder;" "DONE" "I")
                   (dex-invoke-virtual (java-field "it") "~BreakIterator;" "following" "(I)I" offset)))))
(java-class "~Html;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("TO_HTML_PARAGRAPH_LINES_CONSECUTIVE" 0) ("TO_HTML_PARAGRAPH_LINES_INDIVIDUAL" 1)
    ("FROM_HTML_SEPARATOR_LINE_BREAK_PARAGRAPH" 1) ("FROM_HTML_SEPARATOR_LINE_BREAK_HEADING" 2)
    ("FROM_HTML_SEPARATOR_LINE_BREAK_LIST_ITEM" 4) ("FROM_HTML_SEPARATOR_LINE_BREAK_LIST" 8)
    ("FROM_HTML_SEPARATOR_LINE_BREAK_DIV" 16) ("FROM_HTML_SEPARATOR_LINE_BREAK_BLOCKQUOTE" 32)
    ("FROM_HTML_OPTION_USE_CSS_COLORS" 256) ("FROM_HTML_MODE_LEGACY" 0) ("FROM_HTML_MODE_COMPACT" 63))
  (:field "HEADING_SIZES" "[F" (:private :static :final))
  (:fields "~Pattern;" (:private :static :final) "ATTR" "ENTITY")
  (:super-init "()V" () (:private :constructor))
  (:method "fromHtml" "(~String;)~Spanned;" (source) (:public :static)
    (java-return (dex-invoke-static :self "fromHtml" "(~String;I~Html$ImageGetter;~Html$TagHandler;)~Spanned;"
                   source (java-sget "FROM_HTML_MODE_LEGACY") 0 0)))
  (:method "fromHtml" "(~String;I)~Spanned;" (source flags) (:public :static)
    (java-return (dex-invoke-static :self "fromHtml" "(~String;I~Html$ImageGetter;~Html$TagHandler;)~Spanned;"
                   source flags 0 0)))
  (:method "fromHtml" "(~String;~Html$ImageGetter;~Html$TagHandler;)~Spanned;"
      (source image-getter tag-handler) (:public :static)
    (java-return (dex-invoke-static :self "fromHtml" "(~String;I~Html$ImageGetter;~Html$TagHandler;)~Spanned;"
                   source (java-sget "FROM_HTML_MODE_LEGACY") image-getter tag-handler)))
  (:method "fromHtml" "(~String;I~Html$ImageGetter;~Html$TagHandler;)~Spanned;"
      (source flags image-getter tag-handler) (:public :static)
    (let ((out (java-new "~SpannableStringBuilder;" "()V")))
      (let ((open (java-new "~ArrayList;" "()V")))
        (let ((i 0))
          (let ((n (dex-invoke-virtual source "~String;" "length" "()I")))
            (java-loop ((dex-if-lt i n))
              (let ((c (dex-invoke-virtual source "~String;" "charAt" "(I)C" i)))
                (when (dex-if-eq c 60)
                  (progn
                    (when (dex-if-nez (dex-invoke-virtual source "~String;" "startsWith" "(~String;I)Z"
                                        (dex-const-string "<!--") i))
                      (let ((e (dex-invoke-virtual source "~String;" "indexOf" "(~String;I)I"
                                 (dex-const-string "-->") (dex-add-int i 4))))
                        (setq i (if (dex-if-ltz e) n (dex-add-int e 3)))
                        (return-from continue)))
                    (let ((e-2 (dex-invoke-virtual source "~String;" "indexOf" "(II)I" 62 i)))
                      (when (dex-if-ltz e-2) (setq e-2 n))
                      (let ((body (dex-invoke-virtual
                                    (dex-invoke-virtual source "~String;" "substring" "(II)~String;"
                                      (dex-add-int i 1) e-2) "~String;" "trim" "()~String;")))
                        (setq i (dex-add-int e-2 1))
                        (let ((closing (dex-invoke-virtual body "~String;" "startsWith" "(~String;)Z"
                                         (dex-const-string "/"))))
                          (when (dex-if-nez closing)
                            (setq body (dex-invoke-virtual body "~String;" "substring" "(I)~String;" 1)))
                          (let ((self-closing (dex-invoke-virtual body "~String;" "endsWith" "(~String;)Z"
                                                (dex-const-string "/"))))
                            (when (dex-if-nez self-closing)
                              (setq body (dex-invoke-virtual body "~String;" "substring" "(II)~String;" 0
                                           (dex-sub-int (dex-invoke-virtual body "~String;" "length" "()I") 1))))
                            (let ((sp 0))
                              (java-loop ((and
                                            (dex-if-lt sp (dex-invoke-virtual body "~String;" "length" "()I"))
                                            (not (dex-if-nez (dex-invoke-static "~Character;" "isWhitespace"
                                                               "(C)Z" (dex-invoke-virtual body "~String;"
                                                                        "charAt" "(I)C" sp))))))
                                (setq sp (dex-add-int sp 1)))
                              (let ((tag (dex-invoke-virtual
                                           (dex-invoke-virtual body "~String;" "substring" "(II)~String;" 0 sp)
                                           "~String;" "toLowerCase" "(~Locale;)~String;"
                                           (dex-sget-object "~Locale;" "ROOT" "~Locale;"))))
                                (when (or
                                        (or
                                          (dex-if-nez (dex-invoke-virtual tag "~String;" "isEmpty" "()Z"))
                                          (dex-if-nez (dex-invoke-virtual tag "~String;" "startsWith"
                                                        "(~String;)Z" (dex-const-string "!"))))
                                        (dex-if-nez (dex-invoke-virtual tag "~String;" "startsWith"
                                                      "(~String;)Z" (dex-const-string "?"))))
                                  (return-from continue))
                                (if (dex-if-nez closing)
                                  (java-static "end" out open tag flags tag-handler)
                                  (let ((attrs (java-new "Ljava/util/HashMap;" "()V")))
                                    (let ((m (dex-invoke-virtual (java-sget "ATTR") "~Pattern;" "matcher"
                                               "(~CharSequence;)~Matcher;"
                                               (dex-invoke-virtual body "~String;" "substring" "(I)~String;"
                                                 sp))))
                                      (java-loop ((dex-if-nez (dex-invoke-virtual m "~Matcher;" "find" "()Z")))
                                        (let ((v (if (dex-if-nez (dex-invoke-virtual m "~Matcher;" "group"
                                                                   "(I)~String;" 2))
                                                   (dex-invoke-virtual m "~Matcher;" "group" "(I)~String;" 2)
                                                   (if (dex-if-nez (dex-invoke-virtual m "~Matcher;" "group"
                                                                     "(I)~String;" 3))
                                                     (dex-invoke-virtual m "~Matcher;" "group" "(I)~String;" 3)
                                                     (dex-invoke-virtual m "~Matcher;" "group" "(I)~String;" 4)))))
                                          (dex-check-cast "~String;"
                                            (dex-invoke-interface attrs "~Map;" "put"
                                              "(~Object;~Object;)~Object;"
                                              (dex-invoke-virtual
                                                (dex-invoke-virtual m "~Matcher;" "group" "(I)~String;" 1)
                                                "~String;" "toLowerCase" "(~Locale;)~String;"
                                                (dex-sget-object "~Locale;" "ROOT" "~Locale;"))
                                              (if (dex-if-nez v)
                                                (java-static "decode" v)
                                                (dex-const-string ""))))))
                                      (java-static "start" out open tag attrs flags image-getter tag-handler)
                                      (when (dex-if-nez self-closing)
                                        (java-static "end" out open tag flags tag-handler)))))
                                (return-from continue)))))))))
                (let ((e-3 (dex-invoke-virtual source "~String;" "indexOf" "(II)I" 60 i)))
                  (when (dex-if-ltz e-3) (setq e-3 n))
                  (let ((text (java-static "decode" (dex-invoke-virtual source "~String;" "substring"
                                                      "(II)~String;" i e-3))))
                    (setq i e-3)
                    (let* ((k 0))
                      (java-loop ((dex-if-lt k (dex-invoke-virtual text "~String;" "length" "()I"))
                                  (setq k (dex-add-int k 1)))
                        (let ((t% (dex-invoke-virtual text "~String;" "charAt" "(I)C" k)))
                          (if (or
                                (or (or (dex-if-eq t% 32) (dex-if-eq t% 10)) (dex-if-eq t% 9))
                                (dex-if-eq t% 13))
                            (let ((len (dex-invoke-virtual out "~SpannableStringBuilder;" "length" "()I")))
                              (let ((last (if (dex-if-eqz len)
                                            10
                                            (dex-invoke-virtual out "~SpannableStringBuilder;" "charAt" "(I)C"
                                              (dex-sub-int len 1)))))
                                (when (and (dex-if-ne last 32) (dex-if-ne last 10))
                                  (dex-invoke-virtual out "~SpannableStringBuilder;" "append"
                                    "(C)~SpannableStringBuilder;" 32))))
                            (dex-invoke-virtual out "~SpannableStringBuilder;" "append"
                              "(C)~SpannableStringBuilder;" t%)))))))))
            (java-return out))))))
  (:method "separator" "(~String;I)I" (tag flags) (:private :static)
    (let ((bit 0))
      (block break-1
        (let ((%switch-2 tag))
          (tagbody
            (dex-string-switch %switch-2 (("p") case-3) (("div") case-4) (("li") case-5) (("ul") case-6)
              (("ol") case-7) (("blockquote") case-8) (:default case-9))
            case-3
            (setq bit (java-sget "FROM_HTML_SEPARATOR_LINE_BREAK_PARAGRAPH"))
            (return-from break-1)
            case-4
            (setq bit (java-sget "FROM_HTML_SEPARATOR_LINE_BREAK_DIV"))
            (return-from break-1)
            case-5
            (setq bit (java-sget "FROM_HTML_SEPARATOR_LINE_BREAK_LIST_ITEM"))
            (return-from break-1)
            case-6
            case-7
            (setq bit (java-sget "FROM_HTML_SEPARATOR_LINE_BREAK_LIST"))
            (return-from break-1)
            case-8
            (setq bit (java-sget "FROM_HTML_SEPARATOR_LINE_BREAK_BLOCKQUOTE"))
            (return-from break-1)
            case-9
            (when (and
                    (and
                      (and
                        (dex-if-eq (dex-invoke-virtual tag "~String;" "length" "()I") 2)
                        (dex-if-eq (dex-invoke-virtual tag "~String;" "charAt" "(I)C" 0) 104))
                      (dex-if-ge (dex-invoke-virtual tag "~String;" "charAt" "(I)C" 1) 49))
                    (dex-if-le (dex-invoke-virtual tag "~String;" "charAt" "(I)C" 1) 54))
              (progn (setq bit (java-sget "FROM_HTML_SEPARATOR_LINE_BREAK_HEADING")) (return-from break-1)))
            (java-return 0))))
      (java-return (if (dex-if-nez (dex-and-int flags bit)) 1 2))))
  (:method "newlines" "(~SpannableStringBuilder;I)V" (out count) (:private :static)
    (let ((len (dex-invoke-virtual out "~SpannableStringBuilder;" "length" "()I")))
      (when (dex-if-eqz len) (java-return))
      (let ((have 0))
        (java-loop ((and
                      (dex-if-lt have len)
                      (dex-if-eq
                        (dex-invoke-virtual out "~SpannableStringBuilder;" "charAt" "(I)C"
                          (dex-sub-int (dex-sub-int len 1) have)) 10)))
          (setq have (dex-add-int have 1)))
        (when (and
                (dex-if-eqz have)
                (dex-if-eq
                  (dex-invoke-virtual out "~SpannableStringBuilder;" "charAt" "(I)C" (dex-sub-int len 1)) 32))
          (dex-invoke-virtual out "~SpannableStringBuilder;" "delete" "(II)~SpannableStringBuilder;"
            (dex-sub-int len 1) len))
        (java-loop ((dex-if-lt have count) (setq have (dex-add-int have 1)))
          (dex-invoke-virtual out "~SpannableStringBuilder;" "append" "(C)~SpannableStringBuilder;" 10)))))
  (:method "start" "(~SpannableStringBuilder;~ArrayList;~String;~Map;I~Html$ImageGetter;~Html$TagHandler;)V"
      (out open tag attrs flags getter handler) (:private :static)
    (let ((sep (java-static "separator" tag flags)))
      (when (dex-if-gtz sep) (java-static "newlines" out sep))
      (block break-1
        (let ((%switch-2 tag))
          (tagbody
            (dex-string-switch %switch-2 (("br") case-3) (("img") case-4) (("p") case-5) (("div") case-6)
              (("ul") case-7) (("ol") case-8) (("li") case-9) (("blockquote") case-10) (("b") case-11)
              (("strong") case-12) (("i") case-13) (("em") case-14) (("cite") case-15) (("dfn") case-16)
              (("u") case-17) (("ins") case-18) (("s") case-19) (("strike") case-20) (("del") case-21)
              (("sub") case-22) (("sup") case-23) (("big") case-24) (("small") case-25) (("tt") case-26)
              (("a") case-27) (("font") case-28) (("span") case-29) (("h1") case-30) (("h2") case-31)
              (("h3") case-32) (("h4") case-33) (("h5") case-34) (("h6") case-35) (:default case-36))
            case-3
            (dex-invoke-virtual out "~SpannableStringBuilder;" "append" "(C)~SpannableStringBuilder;" 10)
            (java-return)
            case-4
            (let ((src (dex-check-cast "~String;"
                         (dex-invoke-interface attrs "~Map;" "get" "(~Object;)~Object;"
                           (dex-const-string "src")))))
              (let ((d (if (dex-if-nez getter)
                         (dex-invoke-interface getter "~Html$ImageGetter;" "getDrawable"
                           "(~String;)~Drawable;" src)
                         0)))
                (when (dex-if-eqz d) (setq d (java-new "~ColorDrawable;" "(I)V" 0)))
                (let ((len (dex-invoke-virtual out "~SpannableStringBuilder;" "length" "()I")))
                  (dex-invoke-virtual out "~SpannableStringBuilder;" "append" "(C)~SpannableStringBuilder;"
                    65532)
                  (dex-invoke-virtual out "~SpannableStringBuilder;" "setSpan" "(~Object;III)V"
                    (java-new "~ImageSpan;" "(~Drawable;~String;)V" d src) len (dex-add-int len 1)
                    (dex-sget "~Spanned;" "SPAN_EXCLUSIVE_EXCLUSIVE" "I"))
                  (java-return))))
            case-5
            case-6
            case-7
            case-8
            case-9
            case-10
            case-11
            case-12
            case-13
            case-14
            case-15
            case-16
            case-17
            case-18
            case-19
            case-20
            case-21
            case-22
            case-23
            case-24
            case-25
            case-26
            case-27
            case-28
            case-29
            case-30
            case-31
            case-32
            case-33
            case-34
            case-35
            (dex-invoke-virtual open "~ArrayList;" "add" "(~Object;)Z"
              (java-new "~Html$Open;" "(~String;I~Map;)V" tag
                (dex-invoke-virtual out "~SpannableStringBuilder;" "length" "()I") attrs))
            (java-return)
            case-36
            (when (dex-if-nez handler)
              (dex-invoke-interface handler "~Html$TagHandler;" "handleTag"
                "(Z~String;~Editable;~XMLReader;)V" 1 tag out 0)))))))
  (:method "end" "(~SpannableStringBuilder;~ArrayList;~String;I~Html$TagHandler;)V"
      (out open tag flags handler) (:private :static)
    (when (or
            (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z" (dex-const-string "br")))
            (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z" (dex-const-string "img"))))
      (java-return))
    (let ((at (dex-sub-int (dex-invoke-virtual open "~ArrayList;" "size" "()I") 1)))
      (java-loop ((and
                    (dex-if-gez at)
                    (not (dex-if-nez (dex-invoke-virtual
                                       (dex-iget-object
                                         (dex-check-cast "~Html$Open;"
                                           (dex-invoke-virtual open "~ArrayList;" "get" "(I)~Object;" at))
                                         "~Html$Open;" "tag" "~String;") "~String;" "equals" "(~Object;)Z" tag)))))
        (setq at (dex-sub-int at 1)))
      (when (dex-if-ltz at)
        (progn
          (when (and (dex-if-nez handler) (dex-if-eqz (java-static "separator" tag flags)))
            (dex-invoke-interface handler "~Html$TagHandler;" "handleTag" "(Z~String;~Editable;~XMLReader;)V"
              0 tag out 0))
          (java-return)))
      (let ((o (dex-check-cast "~Html$Open;" (dex-invoke-virtual open "~ArrayList;" "remove" "(I)~Object;" at))))
        (let ((sep (java-static "separator" tag flags)))
          (when (dex-if-gtz sep) (java-static "newlines" out sep))
          (let ((s (dex-iget o "~Html$Open;" "start" "I")))
            (let ((e (dex-invoke-virtual out "~SpannableStringBuilder;" "length" "()I")))
              (when (dex-if-eq s e) (java-return))
              (block break-4
                (let ((%switch-5 tag))
                  (tagbody
                    (dex-string-switch %switch-5 (("b") case-6) (("strong") case-7) (("i") case-8)
                      (("em") case-9) (("cite") case-10) (("dfn") case-11) (("u") case-12) (("ins") case-13)
                      (("s") case-14) (("strike") case-15) (("del") case-16) (("sub") case-17)
                      (("sup") case-18) (("big") case-19) (("small") case-20) (("tt") case-21) (("a") case-22)
                      (("font") case-23) (("span") case-24) (("p") case-25) (("div") case-26)
                      (:default case-27))
                    case-6
                    case-7
                    (java-static "span" out (java-new "~StyleSpan;" "(I)V" (dex-sget "~Typeface;" "BOLD" "I"))
                      s e)
                    (return-from break-4)
                    case-8
                    case-9
                    case-10
                    case-11
                    (java-static "span" out
                      (java-new "~StyleSpan;" "(I)V" (dex-sget "~Typeface;" "ITALIC" "I")) s e)
                    (return-from break-4)
                    case-12
                    case-13
                    (java-static "span" out (java-new "~UnderlineSpan;" "()V") s e)
                    (return-from break-4)
                    case-14
                    case-15
                    case-16
                    (java-static "span" out (java-new "~StrikethroughSpan;" "()V") s e)
                    (return-from break-4)
                    case-17
                    (java-static "span" out (java-new "~SubscriptSpan;" "()V") s e)
                    (return-from break-4)
                    case-18
                    (java-static "span" out (java-new "~SuperscriptSpan;" "()V") s e)
                    (return-from break-4)
                    case-19
                    (java-static "span" out
                      (java-new "~RelativeSizeSpan;" "(F)V" (dex-const-float #x3FA00000)) s e)
                    (return-from break-4)
                    case-20
                    (java-static "span" out
                      (java-new "~RelativeSizeSpan;" "(F)V" (dex-const-float #x3F4CCCCD)) s e)
                    (return-from break-4)
                    case-21
                    (java-static "span" out
                      (java-new "~TypefaceSpan;" "(~String;)V" (dex-const-string "monospace")) s e)
                    (return-from break-4)
                    case-22
                    (when (dex-if-nez (dex-check-cast "~String;"
                                        (dex-invoke-interface
                                          (dex-iget-object o "~Html$Open;" "attrs" "~Map;") "~Map;" "get"
                                          "(~Object;)~Object;" (dex-const-string "href"))))
                      (java-static "span" out
                        (java-new "~URLSpan;" "(~String;)V"
                          (dex-check-cast "~String;"
                            (dex-invoke-interface (dex-iget-object o "~Html$Open;" "attrs" "~Map;") "~Map;"
                              "get" "(~Object;)~Object;" (dex-const-string "href")))) s e))
                    (return-from break-4)
                    case-23
                    (let ((face (dex-check-cast "~String;"
                                  (dex-invoke-interface (dex-iget-object o "~Html$Open;" "attrs" "~Map;")
                                    "~Map;" "get" "(~Object;)~Object;" (dex-const-string "face")))))
                      (when (and
                              (dex-if-nez face)
                              (not (dex-if-nez (dex-invoke-virtual face "~String;" "isEmpty" "()Z"))))
                        (java-static "span" out (java-new "~TypefaceSpan;" "(~String;)V" face) s e))
                      (java-static "color" out
                        (dex-check-cast "~String;"
                          (dex-invoke-interface (dex-iget-object o "~Html$Open;" "attrs" "~Map;") "~Map;"
                            "get" "(~Object;)~Object;" (dex-const-string "color"))) s e)
                      (return-from break-4))
                    case-24
                    case-25
                    case-26
                    (let ((style (dex-check-cast "~String;"
                                   (dex-invoke-interface (dex-iget-object o "~Html$Open;" "attrs" "~Map;")
                                     "~Map;" "get" "(~Object;)~Object;" (dex-const-string "style")))))
                      (let ((m (if (dex-if-nez style)
                                 (dex-invoke-virtual
                                   (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
                                     (dex-const-string "(?:^|;)\\s*color\\s*:\\s*([^;]+)")) "~Pattern;"
                                   "matcher" "(~CharSequence;)~Matcher;" style)
                                 0)))
                        (when (and
                                (dex-if-nez m)
                                (dex-if-nez (dex-invoke-virtual m "~Matcher;" "find" "()Z")))
                          (java-static "color" out
                            (dex-invoke-virtual (dex-invoke-virtual m "~Matcher;" "group" "(I)~String;" 1)
                              "~String;" "trim" "()~String;") s e))
                        (return-from break-4)))
                    case-27
                    (when (and
                            (dex-if-eq (dex-invoke-virtual tag "~String;" "length" "()I") 2)
                            (dex-if-eq (dex-invoke-virtual tag "~String;" "charAt" "(I)C" 0) 104))
                      (let ((end e))
                        (java-loop ((and
                                      (dex-if-gt end s)
                                      (dex-if-eq
                                        (dex-invoke-virtual out "~SpannableStringBuilder;" "charAt" "(I)C"
                                          (dex-sub-int end 1)) 10)))
                          (setq end (dex-sub-int end 1)))
                        (when (dex-if-gt end s)
                          (progn
                            (java-static "span" out
                              (java-new "~RelativeSizeSpan;" "(F)V"
                                (dex-aget (java-sget "HEADING_SIZES")
                                  (dex-sub-int (dex-invoke-virtual tag "~String;" "charAt" "(I)C" 1) 49))) s
                              end)
                            (java-static "span" out
                              (java-new "~StyleSpan;" "(I)V" (dex-sget "~Typeface;" "BOLD" "I")) s end))))))))))))))
  (:method "span" "(~SpannableStringBuilder;~Object;II)V" (out what start end) (:private :static)
    (dex-invoke-virtual out "~SpannableStringBuilder;" "setSpan" "(~Object;III)V" what start end
      (dex-sget "~Spanned;" "SPAN_EXCLUSIVE_EXCLUSIVE" "I")))
  (:method "color" "(~SpannableStringBuilder;~String;II)V" (out c start end) (:private :static)
    (when (or (dex-if-eqz c) (dex-if-nez (dex-invoke-virtual c "~String;" "isEmpty" "()Z"))) (java-return))
    (dex-try
      (java-static "span" out
        (java-new "~ForegroundColorSpan;" "(I)V"
          (dex-or-int (dex-invoke-static "~Color;" "parseColor" "(~String;)I" c) -16777216)) start end)
      (:catch ("~IllegalArgumentException;") e)))
  (:method "decode" "(~String;)~String;" (s) (:private :static)
    (when (dex-if-ltz (dex-invoke-virtual s "~String;" "indexOf" "(I)I" 38)) (java-return s))
    (let ((m (dex-invoke-virtual (java-sget "ENTITY") "~Pattern;" "matcher" "(~CharSequence;)~Matcher;" s)))
      (let ((b (java-new "~StringBuilder;" "()V")))
        (let ((last 0))
          (java-loop ((dex-if-nez (dex-invoke-virtual m "~Matcher;" "find" "()Z")))
            (dex-invoke-virtual b "~StringBuilder;" "append" "(~CharSequence;II)~StringBuilder;" s last
              (dex-invoke-virtual m "~Matcher;" "start" "()I"))
            (let ((name (dex-invoke-virtual m "~Matcher;" "group" "(I)~String;" 1)))
              (let ((r 0))
                (dex-try
                  (if (or
                        (dex-if-nez (dex-invoke-virtual name "~String;" "startsWith" "(~String;)Z"
                                      (dex-const-string "#x")))
                        (dex-if-nez (dex-invoke-virtual name "~String;" "startsWith" "(~String;)Z"
                                      (dex-const-string "#X"))))
                    (setq r (java-new "~String;" "([C)V"
                              (dex-invoke-static "~Character;" "toChars" "(I)[C"
                                (dex-invoke-static "~Integer;" "parseInt" "(~String;I)I"
                                  (dex-invoke-virtual name "~String;" "substring" "(I)~String;" 2) 16))))
                    (if (dex-if-nez (dex-invoke-virtual name "~String;" "startsWith" "(~String;)Z"
                                      (dex-const-string "#")))
                      (setq r (java-new "~String;" "([C)V"
                                (dex-invoke-static "~Character;" "toChars" "(I)[C"
                                  (dex-invoke-static "~Integer;" "parseInt" "(~String;)I"
                                    (dex-invoke-virtual name "~String;" "substring" "(I)~String;" 1)))))
                      (setq r (block switch-3
                                (let ((%switch-4 name))
                                  (tagbody
                                    (dex-string-switch %switch-4 (("lt") case-5) (("gt") case-6)
                                      (("amp") case-7) (("quot") case-8) (("apos") case-9) (("nbsp") case-10)
                                      (("copy") case-11) (("reg") case-12) (:default case-13))
                                    case-5
                                    (return-from switch-3 (dex-const-string "<"))
                                    case-6
                                    (return-from switch-3 (dex-const-string ">"))
                                    case-7
                                    (return-from switch-3 (dex-const-string "&"))
                                    case-8
                                    (return-from switch-3 (dex-const-string "\""))
                                    case-9
                                    (return-from switch-3 (dex-const-string "'"))
                                    case-10
                                    (return-from switch-3 (dex-const-string (dex-utf16 160)))
                                    case-11
                                    (return-from switch-3 (dex-const-string (dex-utf16 169)))
                                    case-12
                                    (return-from switch-3 (dex-const-string (dex-utf16 174)))
                                    case-13
                                    (return-from switch-3 (dex-invoke-virtual m "~Matcher;" "group"
                                                            "()~String;"))))))))
                  (:catch ("~IllegalArgumentException;") e
                    (setq r (dex-invoke-virtual m "~Matcher;" "group" "()~String;"))))
                (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;" r)
                (setq last (dex-invoke-virtual m "~Matcher;" "end" "()I")))))
          (java-return (dex-invoke-virtual
                         (dex-invoke-virtual b "~StringBuilder;" "append" "(~CharSequence;II)~StringBuilder;"
                           s last (dex-invoke-virtual s "~String;" "length" "()I")) "~StringBuilder;"
                         "toString" "()~String;"))))))
  (:method "toHtml" "(~Spanned;)~String;" (text) (:public :static)
    (java-return (dex-invoke-static :self "toHtml" "(~Spanned;I)~String;" text
                   (java-sget "TO_HTML_PARAGRAPH_LINES_CONSECUTIVE"))))
  (:method "toHtml" "(~Spanned;I)~String;" (text option) (:public :static)
    (let ((out (java-new "~StringBuilder;" "()V")))
      (let ((len (dex-invoke-interface text "~Spanned;" "length" "()I")))
        (when (dex-if-nez (dex-and-int option (java-sget "TO_HTML_PARAGRAPH_LINES_INDIVIDUAL")))
          (progn
            (let* ((i 0))
              (java-loop ((dex-if-le i len))
                (let ((nl (dex-invoke-static "~TextUtils;" "indexOf" "(~CharSequence;CII)I" text 10 i len)))
                  (let ((end (if (dex-if-ltz nl) len nl)))
                    (if (dex-if-eq end i)
                      (when (dex-if-gez nl)
                        (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                          (dex-const-string (dex-utf16 60 98 114 62 10))))
                      (progn
                        (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                          (dex-const-string "<p dir=\"ltr\">"))
                        (java-static "withinStyle" out text i end)
                        (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                          (dex-const-string (dex-utf16 60 47 112 62 10)))))
                    (when (dex-if-ltz nl) (return-from break))
                    (setq i (dex-add-int nl 1))))))
            (java-return (dex-invoke-virtual out "~StringBuilder;" "toString" "()~String;"))))
        (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
          (dex-const-string "<p dir=\"ltr\">"))
        (let* ((i-2 0))
          (java-loop ((dex-if-lt i-2 len))
            (let ((nl-2 (dex-invoke-static "~TextUtils;" "indexOf" "(~CharSequence;CII)I" text 10 i-2 len)))
              (let ((end-2 (if (dex-if-ltz nl-2) len nl-2)))
                (java-static "withinStyle" out text i-2 end-2)
                (when (dex-if-ltz nl-2) (return-from break))
                (let ((count 0))
                  (java-loop ((and
                                (dex-if-lt end-2 len)
                                (dex-if-eq (dex-invoke-interface text "~Spanned;" "charAt" "(I)C" end-2) 10)))
                    (setq count (dex-add-int count 1))
                    (setq end-2 (dex-add-int end-2 1)))
                  (if (dex-if-eq count 1)
                    (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (dex-const-string (dex-utf16 60 98 114 62 10)))
                    (if (dex-if-eq end-2 len)
                      (progn
                        (let* ((k 2))
                          (java-loop ((dex-if-lt k count) (setq k (dex-add-int k 1)))
                            (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string "<br>"))))
                        (java-return (dex-invoke-virtual
                                       (dex-invoke-virtual out "~StringBuilder;" "append"
                                         "(~String;)~StringBuilder;"
                                         (dex-const-string (dex-utf16 60 47 112 62 10))) "~StringBuilder;"
                                       "toString" "()~String;")))
                      (progn
                        (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                          (dex-const-string (dex-utf16 60 47 112 62 10)))
                        (let* ((k-2 2))
                          (java-loop ((dex-if-lt k-2 count) (setq k-2 (dex-add-int k-2 1)))
                            (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string "<br>"))))
                        (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                          (dex-const-string "<p dir=\"ltr\">")))))
                  (setq i-2 end-2))))))
        (java-return (dex-invoke-virtual
                       (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                         (dex-const-string (dex-utf16 60 47 112 62 10))) "~StringBuilder;" "toString"
                       "()~String;")))))
  (:method "withinStyle" "(~StringBuilder;~Spanned;II)V" (out text start end) (:private :static)
    :form
    (let ((st 0) (t% 0) (u 0) (f 0) (img 0))
      (block method
        (let* ((i start) (next 0))
          (java-loop ((dex-if-lt i end) (setq i next))
            (setq next (dex-invoke-interface text "~Spanned;" "nextSpanTransition" "(II~Class;)I" i end
                         (dex-const-class "~CharacterStyle;")))
            (let ((spans (dex-check-cast "[~CharacterStyle;"
                           (dex-invoke-interface text "~Spanned;" "getSpans" "(II~Class;)[~Object;" i next
                             (dex-const-class "~CharacterStyle;")))))
              (let ((closes (java-new "~ArrayList;" "()V")))
                (let ((replaced 0))
                  (java-for-each (s "[~CharacterStyle;" spans)
                    (if (java-instance st "~StyleSpan;" s)
                      (progn
                        (when (dex-if-nez (dex-and-int (dex-invoke-virtual st "~StyleSpan;" "getStyle" "()I")
                                            (dex-sget "~Typeface;" "BOLD" "I")))
                          (progn
                            (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string "<b>"))
                            (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                              (dex-const-string "</b>"))))
                        (when (dex-if-nez (dex-and-int (dex-invoke-virtual st "~StyleSpan;" "getStyle" "()I")
                                            (dex-sget "~Typeface;" "ITALIC" "I")))
                          (progn
                            (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string "<i>"))
                            (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                              (dex-const-string "</i>")))))
                      (if (and
                            (java-instance t% "~TypefaceSpan;" s)
                            (dex-if-nez (dex-invoke-virtual (dex-const-string "monospace") "~String;" "equals"
                                          "(~Object;)Z" (dex-invoke-virtual t% "~TypefaceSpan;" "getFamily"
                                                          "()~String;"))))
                        (progn
                          (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                            (dex-const-string "<tt>"))
                          (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                            (dex-const-string "</tt>")))
                        (if (dex-if-nez (dex-instance-of s "~SuperscriptSpan;"))
                          (progn
                            (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string "<sup>"))
                            (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                              (dex-const-string "</sup>")))
                          (if (dex-if-nez (dex-instance-of s "~SubscriptSpan;"))
                            (progn
                              (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                (dex-const-string "<sub>"))
                              (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                                (dex-const-string "</sub>")))
                            (if (dex-if-nez (dex-instance-of s "~UnderlineSpan;"))
                              (progn
                                (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                  (dex-const-string "<u>"))
                                (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                                  (dex-const-string "</u>")))
                              (if (dex-if-nez (dex-instance-of s "~StrikethroughSpan;"))
                                (progn
                                  (dex-invoke-virtual out "~StringBuilder;" "append"
                                    "(~String;)~StringBuilder;"
                                    (dex-const-string "<span style=\"text-decoration:line-through;\">"))
                                  (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                                    (dex-const-string "</span>")))
                                (if (java-instance u "~URLSpan;" s)
                                  (progn
                                    (dex-invoke-virtual
                                      (dex-invoke-virtual
                                        (dex-invoke-virtual out "~StringBuilder;" "append"
                                          "(~String;)~StringBuilder;" (dex-const-string "<a href=\""))
                                        "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                        (dex-invoke-virtual u "~URLSpan;" "getURL" "()~String;"))
                                      "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                      (dex-const-string "\">"))
                                    (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                                      (dex-const-string "</a>")))
                                  (if (java-instance f "~ForegroundColorSpan;" s)
                                    (progn
                                      (dex-invoke-virtual out "~StringBuilder;" "append"
                                        "(~String;)~StringBuilder;"
                                        (dex-invoke-static "~String;" "format" "(~String;[~Object;)~String;"
                                          (dex-const-string "<span style=\"color:#%06X;\">")
                                          (java-array "[~Object;" (dex-invoke-static "~Integer;" "valueOf"
                                                                    "(I)~Integer;" (dex-and-int
                                                                                     (dex-invoke-virtual f
                                                                                       "~ForegroundColorSpan;"
                                                                                       "getForegroundColor"
                                                                                       "()I") 16777215)))))
                                      (dex-invoke-virtual closes "~ArrayList;" "add" "(~Object;)Z"
                                        (dex-const-string "</span>")))
                                    (when (java-instance img "~ImageSpan;" s)
                                      (progn
                                        (dex-invoke-virtual
                                          (dex-invoke-virtual
                                            (dex-invoke-virtual out "~StringBuilder;" "append"
                                              "(~String;)~StringBuilder;" (dex-const-string "<img src=\""))
                                            "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                            (dex-invoke-virtual img "~ImageSpan;" "getSource" "()~String;"))
                                          "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                          (dex-const-string "\">"))
                                        (setq replaced 1))))))))))))
                  (when (not (dex-if-nez replaced)) (java-static "escape" out text i next))
                  (let* ((k (dex-sub-int (dex-invoke-virtual closes "~ArrayList;" "size" "()I") 1)))
                    (java-loop ((dex-if-gez k) (setq k (dex-sub-int k 1)))
                      (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                        (dex-check-cast "~String;"
                          (dex-invoke-virtual closes "~ArrayList;" "get" "(I)~Object;" k)))))))))))))
  (:method "escapeHtml" "(~CharSequence;)~String;" (text) (:public :static)
    (let ((out (java-new "~StringBuilder;" "()V")))
      (java-static "escape" out text 0 (dex-invoke-interface text "~CharSequence;" "length" "()I"))
      (java-return (dex-invoke-virtual out "~StringBuilder;" "toString" "()~String;"))))
  (:method "escape" "(~StringBuilder;~CharSequence;II)V" (out text start end) (:private :static)
    (let* ((i start))
      (java-loop ((dex-if-lt i end) (setq i (dex-add-int i 1)))
        (let ((c (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C" i)))
          (if (dex-if-eq c 60)
            (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
              (dex-const-string "&lt;"))
            (if (dex-if-eq c 62)
              (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-const-string "&gt;"))
              (if (dex-if-eq c 38)
                (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                  (dex-const-string "&amp;"))
                (if (and
                      (and
                        (dex-if-nez (dex-invoke-static "~Character;" "isHighSurrogate" "(C)Z" c))
                        (dex-if-lt (dex-add-int i 1) end))
                      (dex-if-nez (dex-invoke-static "~Character;" "isLowSurrogate" "(C)Z"
                                    (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C"
                                      (dex-add-int i 1)))))
                  (dex-invoke-virtual
                    (dex-invoke-virtual
                      (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                        (dex-const-string "&#")) "~StringBuilder;" "append" "(I)~StringBuilder;"
                      (dex-invoke-static "~Character;" "toCodePoint" "(CC)I" c
                        (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C" (setq i (dex-add-int i 1)))))
                    "~StringBuilder;" "append" "(C)~StringBuilder;" 59)
                  (if (or (dex-if-gt c 126) (dex-if-lt c 32))
                    (dex-invoke-virtual
                      (dex-invoke-virtual
                        (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                          (dex-const-string "&#")) "~StringBuilder;" "append" "(I)~StringBuilder;" c)
                      "~StringBuilder;" "append" "(C)~StringBuilder;" 59)
                    (if (dex-if-eq c 32)
                      (progn
                        (java-loop ((and
                                      (dex-if-lt (dex-add-int i 1) end)
                                      (dex-if-eq
                                        (dex-invoke-interface text "~CharSequence;" "charAt" "(I)C"
                                          (dex-add-int i 1)) 32)))
                          (dex-invoke-virtual out "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                            (dex-const-string "&nbsp;"))
                          (setq i (dex-add-int i 1)))
                        (dex-invoke-virtual out "~StringBuilder;" "append" "(C)~StringBuilder;" 32))
                      (dex-invoke-virtual out "~StringBuilder;" "append" "(C)~StringBuilder;" c)))))))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "HEADING_SIZES"
      (java-array "[F" (dex-const-float #x3FC00000) (dex-const-float #x3FB33333) (dex-const-float #x3FA66666)
        (dex-const-float #x3F99999A) (dex-const-float #x3F8CCCCD) (dex-const-float #x3F800000)))
    (java-sput "ATTR" (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
                        (dex-const-string
                          "([A-Za-z_:][-\\w:.]*)\\s*(?:=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s\"'>]+)))?")))
    (java-sput "ENTITY" (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
                          (dex-const-string "&(#[0-9]+|#[xX][0-9a-fA-F]+|[A-Za-z]+);")))))
(java-class "~Html$ImageGetter;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Html;")
  (:method "getDrawable" "(~String;)~Drawable;" (source) (:public :abstract)))
(java-class "~Html$TagHandler;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Html;")
  (:method "handleTag" "(Z~String;~Editable;~XMLReader;)V" (opening tag output xml-reader) (:public :abstract)))
(java-class "~Html$Open;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~Html;")
  (:field "tag" "~String;" (:final))
  (:field "start" "I" (:final))
  (:field "attrs" "~Map;" (:final))
  (:method "<init>" "(~String;I~Map;)V" (tag start attrs) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "tag" tag)
    (java-set-field "start" start)
    (java-set-field "attrs" attrs)))
(java-class "~InputFilter;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "filter" "(~CharSequence;II~Spanned;II)~CharSequence;" (source start end dest dstart dend)
      (:public :abstract)))
(java-class "Landroid/text/InputFilter$LengthFilter;"
  (:super "~Object;" :interfaces ("~InputFilter;") :access (:public :static) :source t :outer "~InputFilter;")
  (:field "max" "I" (:private :final))
  (:method "<init>" "(I)V" (max) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "max" max))
  (:get "getMax" "max")
  (:method "filter" "(~CharSequence;II~Spanned;II)~CharSequence;" (source start end dest dstart dend)
      (:public)
    (let ((keep (dex-sub-int (java-field "max")
                  (dex-sub-int (dex-invoke-interface dest "~Spanned;" "length" "()I")
                    (dex-sub-int dend dstart)))))
      (when (dex-if-lez keep) (java-return (dex-const-string "")))
      (when (dex-if-ge keep (dex-sub-int end start)) (java-return 0))
      (setq keep (dex-add-int keep start))
      (when (and
              (dex-if-nez (dex-invoke-static "~Character;" "isHighSurrogate" "(C)Z"
                            (dex-invoke-interface source "~CharSequence;" "charAt" "(I)C" (dex-sub-int keep 1))))
              (dex-if-eq (setq keep (dex-sub-int keep 1)) start))
        (java-return (dex-const-string "")))
      (java-return (dex-invoke-interface source "~CharSequence;" "subSequence" "(II)~CharSequence;" start keep)))))
(java-class "Landroid/text/InputFilter$AllCaps;"
  (:super "~Object;" :interfaces ("~InputFilter;") :access (:public :static) :source t :outer "~InputFilter;")
  (:field "locale" "~Locale;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "locale" 0))
  (:method "<init>" "(~Locale;)V" (locale) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "locale" locale))
  (:method "filter" "(~CharSequence;II~Spanned;II)~CharSequence;" (source start end dest dstart dend)
      (:public)
    (let ((in (dex-invoke-interface
                (dex-invoke-interface source "~CharSequence;" "subSequence" "(II)~CharSequence;" start end)
                "~CharSequence;" "toString" "()~String;")))
      (let ((up (dex-invoke-virtual in "~String;" "toUpperCase" "(~Locale;)~String;"
                  (if (dex-if-nez (java-field "locale"))
                    (java-field "locale")
                    (dex-invoke-static "~Locale;" "getDefault" "()~Locale;")))))
        (java-return (if (dex-if-nez (dex-invoke-virtual up "~String;" "equals" "(~Object;)Z" in)) 0 up))))))
(java-class "~InputType;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:consts ("TYPE_MASK_CLASS" 15) ("TYPE_MASK_VARIATION" 4080) ("TYPE_MASK_FLAGS" 16773120) ("TYPE_NULL" 0)
    ("TYPE_CLASS_TEXT" 1) ("TYPE_TEXT_FLAG_CAP_CHARACTERS" 4096) ("TYPE_TEXT_FLAG_CAP_WORDS" 8192)
    ("TYPE_TEXT_FLAG_CAP_SENTENCES" 16384) ("TYPE_TEXT_FLAG_AUTO_CORRECT" 32768)
    ("TYPE_TEXT_FLAG_AUTO_COMPLETE" 65536) ("TYPE_TEXT_FLAG_MULTI_LINE" 131072)
    ("TYPE_TEXT_FLAG_IME_MULTI_LINE" 262144) ("TYPE_TEXT_FLAG_NO_SUGGESTIONS" 524288)
    ("TYPE_TEXT_VARIATION_NORMAL" 0) ("TYPE_TEXT_VARIATION_URI" 16) ("TYPE_TEXT_VARIATION_EMAIL_ADDRESS" 32)
    ("TYPE_TEXT_VARIATION_PASSWORD" 128) ("TYPE_TEXT_VARIATION_VISIBLE_PASSWORD" 144)
    ("TYPE_TEXT_VARIATION_WEB_PASSWORD" 224) ("TYPE_CLASS_NUMBER" 2) ("TYPE_NUMBER_FLAG_SIGNED" 4096)
    ("TYPE_NUMBER_FLAG_DECIMAL" 8192) ("TYPE_NUMBER_VARIATION_NORMAL" 0) ("TYPE_NUMBER_VARIATION_PASSWORD" 16)
    ("TYPE_CLASS_PHONE" 3) ("TYPE_CLASS_DATETIME" 4) ("TYPE_DATETIME_VARIATION_NORMAL" 0)
    ("TYPE_DATETIME_VARIATION_DATE" 16) ("TYPE_DATETIME_VARIATION_TIME" 32)))
(java-class "~Layout;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:consts ("DIR_LEFT_TO_RIGHT" 1) ("DIR_RIGHT_TO_LEFT" -1) ("BREAK_STRATEGY_SIMPLE" 0)
    ("BREAK_STRATEGY_HIGH_QUALITY" 1) ("BREAK_STRATEGY_BALANCED" 2) ("HYPHENATION_FREQUENCY_NONE" 0)
    ("HYPHENATION_FREQUENCY_NORMAL" 1) ("HYPHENATION_FREQUENCY_FULL" 2)
    ("HYPHENATION_FREQUENCY_NORMAL_FAST" 3) ("HYPHENATION_FREQUENCY_FULL_FAST" 4)
    ("JUSTIFICATION_MODE_NONE" 0) ("JUSTIFICATION_MODE_INTER_WORD" 1) ("JUSTIFICATION_MODE_INTER_CHARACTER" 2))
  (:field "DEFAULT_LINESPACING_MULTIPLIER" "F" (:public :static :final) (dex-const-float #x3F800000))
  (:field "DEFAULT_LINESPACING_ADDITION" "F" (:public :static :final) (dex-const-float #x0))
  (:fields "~Layout$TextInclusionStrategy;" (:public :static :final) "INCLUSION_STRATEGY_ANY_OVERLAP"
    "INCLUSION_STRATEGY_CONTAINS_CENTER" "INCLUSION_STRATEGY_CONTAINS_ALL")
  (:field "text" "~CharSequence;" (:private))
  (:field "paint" "~TextPaint;" (:private))
  (:field "width" "I" (:private))
  (:field "alignment" "~Layout$Alignment;" (:private))
  (:fields "F" (:private) "spacingMult" "spacingAdd")
  (:field "lineCount" "I")
  (:field "starts" "[I")
  (:field "tops" "[I")
  (:field "ascents" "[I")
  (:field "descents" "[I")
  (:field "ellipsisStarts" "[I")
  (:field "ellipsisCounts" "[I")
  (:field "margins" "[I")
  (:field "lineWidths" "[F")
  (:field "advances" "[F")
  (:field "topPadding" "I")
  (:field "bottomPadding" "I")
  (:fields "[I" (:private) "leftIndents" "rightIndents")
  (:method "<init>" "(~CharSequence;~TextPaint;I~Layout$Alignment;FF)V"
      (text paint width align spacing-mult spacing-add) (:protected :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "starts" (dex-new-array "[I" 2))
    (java-set-field "tops" (dex-new-array "[I" 2))
    (java-set-field "ascents" (dex-new-array "[I" 1))
    (java-set-field "descents" (dex-new-array "[I" 1))
    (java-set-field "ellipsisStarts" (dex-new-array "[I" 1))
    (java-set-field "ellipsisCounts" (dex-new-array "[I" 1))
    (java-set-field "margins" (dex-new-array "[I" 1))
    (java-set-field "lineWidths" (dex-new-array "[F" 1))
    (java-set-field "advances" (dex-new-array "[F" 0))
    (when (dex-if-ltz width)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Layout: " ("I" width) " < 0"))))
    (java-set-field "text" text)
    (java-set-field "paint" paint)
    (java-set-field "width" width)
    (java-set-field "alignment"
      (if (dex-if-nez align) align (dex-sget-object "~Layout$Alignment;" "ALIGN_NORMAL" "~Layout$Alignment;")))
    (java-set-field "spacingMult" spacing-mult)
    (java-set-field "spacingAdd" spacing-add))
  (:method "measuring" "(~TextPaint;~Spanned;IIZ)~TextPaint;" (base sp start end draw) (:private :static)
    (let ((wp (java-new "~TextPaint;" "()V")))
      (dex-invoke-virtual wp "~TextPaint;" "set" "(~TextPaint;)V" base)
      (when (dex-if-eqz sp) (java-return wp))
      (java-for-each (s "[~MetricAffectingSpan;"
                       (dex-check-cast "[~MetricAffectingSpan;"
                         (java-static "covering" sp start end (dex-const-class "~MetricAffectingSpan;"))))
        (dex-invoke-virtual s "~MetricAffectingSpan;" "updateMeasureState" "(~TextPaint;)V" wp))
      (when (dex-if-nez draw)
        (java-for-each (s-2 "[~CharacterStyle;" (dex-check-cast "[~CharacterStyle;"
                                                  (java-static "covering" sp start end
                                                    (dex-const-class "~CharacterStyle;"))))
          (dex-invoke-virtual s-2 "~CharacterStyle;" "updateDrawState" "(~TextPaint;)V" wp)))
      (java-return wp)))
  (:method "covering" "(~Spanned;II~Class;)[~Object;" (sp start end type) (:private :static)
    (let ((all (dex-invoke-interface sp "~Spanned;" "getSpans" "(II~Class;)[~Object;" start end type)))
      (let ((n 0))
        (java-for-each (s "[~Object;" all)
          (let ((a (dex-invoke-interface sp "~Spanned;" "getSpanStart" "(~Object;)I" s)))
            (let ((b (dex-invoke-interface sp "~Spanned;" "getSpanEnd" "(~Object;)I" s)))
              (when (and (and (dex-if-lt a b) (dex-if-lt a end)) (dex-if-gt b start))
                (let* ((%array-3 all)
                       (%index-4 (let* ((%old-5 n) (%new-6 (dex-add-int %old-5 1))) (setq n %new-6) %old-5)))
                  (dex-aput-object %array-3 %index-4 s))))))
        (java-return (if (dex-if-eq n (dex-array-length all))
                       all
                       (dex-invoke-static "~Arrays;" "copyOf" "([~Object;I)[~Object;" all n))))))
  (:method "measure" "(~CharSequence;II)[~Paint$FontMetricsInt;" (t% start end) (:private)
    :form
    (let ((s 0))
      (block method
        (java-set-field "advances"
          (dex-new-array "[F" (dex-invoke-interface t% "~CharSequence;" "length" "()I")))
        (let ((fm (dex-new-array "[~Paint$FontMetricsInt;"
                    (dex-add-int (dex-invoke-interface t% "~CharSequence;" "length" "()I") 1))))
          (let ((sp (if (java-instance s "~Spanned;" t%) s 0)))
            (let ((chars (dex-new-array "[C" (dex-invoke-interface t% "~CharSequence;" "length" "()I"))))
              (dex-invoke-static "~TextUtils;" "getChars" "(~CharSequence;II[CI)V" t% 0
                (dex-invoke-interface t% "~CharSequence;" "length" "()I") chars 0)
              (let ((base (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getFontMetricsInt"
                            "()~Paint$FontMetricsInt;")))
                (let* ((i start))
                  (java-loop ((dex-if-lt i end))
                    (let ((next (if (dex-if-nez sp)
                                  (dex-invoke-interface sp "~Spanned;" "nextSpanTransition" "(II~Class;)I" i
                                    end (dex-const-class "~MetricAffectingSpan;"))
                                  end)))
                      (let ((wp (java-static "measuring" (java-field "paint") sp i next 0)))
                        (let ((m (dex-invoke-virtual wp "~TextPaint;" "getFontMetricsInt"
                                   "()~Paint$FontMetricsInt;")))
                          (let ((rep (if (dex-if-nez sp)
                                       (dex-check-cast "[~ReplacementSpan;"
                                         (java-static "covering" sp i next
                                           (dex-const-class "~ReplacementSpan;")))
                                       (dex-new-array "[~ReplacementSpan;" 0))))
                            (if (dex-if-gtz (dex-array-length rep))
                              (let ((rm (java-new "~Paint$FontMetricsInt;" "()V")))
                                (dex-invoke-virtual rm "~Paint$FontMetricsInt;" "set"
                                  "(~Paint$FontMetricsInt;)V" m)
                                (let* ((%array-3 (java-field "advances")) (%index-4 i))
                                  (dex-aput %array-3 %index-4
                                    (dex-int-to-float (dex-invoke-virtual (dex-aget-object rep 0)
                                                        "~ReplacementSpan;" "getSize"
                                                        "(~Paint;~CharSequence;II~Paint$FontMetricsInt;)I" wp
                                                        t% i next rm))))
                                (setq m rm))
                              (let* ((p i))
                                (java-loop ((dex-if-lt p next))
                                  (let ((nl p))
                                    (java-loop ((and
                                                  (dex-if-lt nl next)
                                                  (dex-if-ne (dex-aget-char chars nl) 10)))
                                      (setq nl (dex-add-int nl 1)))
                                    (when (dex-if-gt nl p)
                                      (dex-invoke-virtual wp "~TextPaint;" "getTextRunAdvances"
                                        "([CIIIIZ[FI)F" chars p (dex-sub-int nl p) p (dex-sub-int nl p) 0
                                        (java-field "advances") p))
                                    (setq p (if (dex-if-lt nl next) (dex-add-int nl 1) next))))))
                            (let* ((k i))
                              (java-loop ((dex-if-lt k next) (setq k (dex-add-int k 1)))
                                (let* ((%array-12 fm) (%index-13 k)) (dex-aput-object %array-12 %index-13 m))))
                            (setq i next)))))))
                (let* ((%array-15 fm) (%index-16 (dex-invoke-interface t% "~CharSequence;" "length" "()I")))
                  (dex-aput-object %array-15 %index-16 base))
                (let* ((k-2 0))
                  (java-loop ((dex-if-lt k-2 (dex-invoke-interface t% "~CharSequence;" "length" "()I"))
                              (setq k-2 (dex-add-int k-2 1)))
                    (when (dex-if-eqz (dex-aget-object fm k-2))
                      (let* ((%array-19 fm) (%index-20 k-2)) (dex-aput-object %array-19 %index-20 base)))))
                (java-return fm))))))))
  (:method "ensure" "(I)V" (lines) (:private)
    (when (dex-if-lt (dex-add-int lines 1) (dex-array-length (java-field "starts"))) (java-return))
    (let ((n (dex-invoke-static "~Math;" "max" "(II)I" (dex-add-int lines 2)
               (dex-mul-int (dex-array-length (java-field "starts")) 2))))
      (java-set-field "starts" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "starts") n))
      (java-set-field "tops" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "tops") n))
      (java-set-field "ascents" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "ascents") n))
      (java-set-field "descents" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "descents") n))
      (java-set-field "ellipsisStarts"
        (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "ellipsisStarts") n))
      (java-set-field "ellipsisCounts"
        (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "ellipsisCounts") n))
      (java-set-field "margins" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" (java-field "margins") n))
      (java-set-field "lineWidths"
        (dex-invoke-static "~Arrays;" "copyOf" "([FI)[F" (java-field "lineWidths") n))))
  (:method "generate" "(III~TextUtils$TruncateAt;IZ[I[I)V"
      (start end max-lines ellipsize ellipsized-width include-pad left-indents right-indents) ()
    :form
    (let ((s 0) (wd 0))
      (block method
        (java-set-field "leftIndents" left-indents)
        (java-set-field "rightIndents" right-indents)
        (let ((t% (java-field "text")))
          (let ((fm (java-self "measure" this t% start end)))
            (let ((sp (if (java-instance s "~Spanned;" t%) s 0)))
              (let ((str (dex-invoke-interface t% "~CharSequence;" "toString" "()~String;")))
                (let ((break-before (dex-new-array "[Z" (dex-add-int
                                                          (dex-invoke-interface t% "~CharSequence;" "length"
                                                            "()I") 1))))
                  (let ((lb (dex-invoke-static "~BreakIterator;" "getLineInstance" "(~Locale;)~BreakIterator;"
                              (dex-invoke-virtual (java-field "paint") "~TextPaint;" "getTextLocale"
                                "()~Locale;"))))
                    (dex-invoke-virtual lb "~BreakIterator;" "setText" "(~String;)V" str)
                    (let* ((b (dex-invoke-virtual lb "~BreakIterator;" "first" "()I")))
                      (java-loop ((dex-if-ne b (dex-sget "~BreakIterator;" "DONE" "I"))
                                  (setq b (dex-invoke-virtual lb "~BreakIterator;" "next" "()I")))
                        (let* ((%array-3 break-before) (%index-4 b)) (dex-aput-boolean %array-3 %index-4 1))))
                    (java-set-field "lineCount" 0)
                    (let ((pos start))
                      (let ((v 0))
                        (when (dex-if-lez max-lines) (setq max-lines (dex-sget "~Integer;" "MAX_VALUE" "I")))
                        (block break-5
                          (loop
                            (block continue-6
                              (progn
                                (java-self "ensure" this (java-field "lineCount"))
                                (let ((para-start pos))
                                  (java-loop ((and
                                                (dex-if-gt para-start start)
                                                (dex-if-ne
                                                  (dex-invoke-virtual str "~String;" "charAt" "(I)C"
                                                    (dex-sub-int para-start 1)) 10)))
                                    (setq para-start (dex-sub-int para-start 1)))
                                  (let ((para-end (dex-invoke-virtual str "~String;" "indexOf" "(II)I" 10 pos)))
                                    (when (or (dex-if-ltz para-end) (dex-if-ge para-end end))
                                      (setq para-end end))
                                    (let ((margin 0))
                                      (when (dex-if-nez sp)
                                        (java-for-each (m "[~LeadingMarginSpan;"
                                                         (dex-check-cast "[~LeadingMarginSpan;"
                                                           (dex-invoke-interface sp "~Spanned;" "getSpans"
                                                             "(II~Class;)[~Object;" para-start para-end
                                                             (dex-const-class "~LeadingMarginSpan;"))))
                                          (setq margin (dex-add-int margin (dex-invoke-interface m
                                                                             "~LeadingMarginSpan;"
                                                                             "getLeadingMargin" "(Z)I"
                                                                             (b2i (dex-if-eq pos para-start)))))))
                                      (let ((indent (dex-add-int
                                                      (java-static "indent" left-indents
                                                        (java-field "lineCount"))
                                                      (java-static "indent" right-indents
                                                        (java-field "lineCount")))))
                                        (let ((avail (dex-int-to-float (dex-invoke-static "~Math;" "max"
                                                                         "(II)I" 1 (dex-sub-int
                                                                                     (dex-sub-int
                                                                                       (java-field "width")
                                                                                       margin) indent)))))
                                          (let ((i pos))
                                            (let ((w (dex-int-to-float 0)))
                                              (let ((last-break -1))
                                                (java-loop ((dex-if-lt i para-end))
                                                  (let ((ch (dex-invoke-virtual str "~String;" "charAt" "(I)C"
                                                              i)))
                                                    (when (and
                                                            (and
                                                              (dex-if-gtz (dex-cmpl-float
                                                                            (dex-add-float w (dex-aget
                                                                                               (java-field
                                                                                                 "advances") i))
                                                                            avail))
                                                              (not (dex-if-nez (dex-invoke-static
                                                                                 "~Character;" "isWhitespace"
                                                                                 "(C)Z" ch))))
                                                            (dex-if-gt i pos))
                                                      (return-from break))
                                                    (setq w (dex-add-float w (dex-aget (java-field "advances")
                                                                               i)))
                                                    (setq i (dex-add-int i 1))
                                                    (when (and
                                                            (dex-if-nez (dex-aget-boolean break-before i))
                                                            (dex-if-lt i para-end))
                                                      (setq last-break i))))
                                                (let ((line-end 0))
                                                  (if (dex-if-lt i para-end)
                                                    (setq line-end (if (dex-if-gt last-break pos)
                                                                     last-break
                                                                     (dex-invoke-static "~Math;" "max" "(II)I"
                                                                       i (dex-add-int pos 1))))
                                                    (setq line-end (if (dex-if-lt para-end end)
                                                                     (dex-add-int para-end 1)
                                                                     para-end)))
                                                  (let ((last (b2i (dex-if-ge line-end end))))
                                                    (let ((ell-start 0))
                                                      (let ((ell-count 0))
                                                        (when (and
                                                                (dex-if-eq (java-field "lineCount")
                                                                  (dex-sub-int max-lines 1))
                                                                (not (dex-if-nez last)))
                                                          (progn
                                                            (when (or
                                                                    (dex-if-eq ellipsize (dex-sget-object
                                                                                           "~TextUtils$TruncateAt;"
                                                                                           "END"
                                                                                           "~TextUtils$TruncateAt;"))
                                                                    (dex-if-eq ellipsize (dex-sget-object
                                                                                           "~TextUtils$TruncateAt;"
                                                                                           "END_SMALL"
                                                                                           "~TextUtils$TruncateAt;")))
                                                              (let ((ell-w (dex-invoke-virtual
                                                                             (java-field "paint")
                                                                             "~TextPaint;" "measureText"
                                                                             "(~String;)F" (dex-const-string (dex-utf16
                                                                                                               8230)))))
                                                                (let ((room (dex-sub-float
                                                                              (if (dex-if-gtz ellipsized-width)
                                                                                (dex-invoke-static "~Math;"
                                                                                  "min" "(FF)F"
                                                                                  (dex-int-to-float
                                                                                    ellipsized-width) avail)
                                                                                avail) ell-w)))
                                                                  (let ((visible line-end))
                                                                    (java-loop ((and
                                                                                  (dex-if-gt visible pos)
                                                                                  (or
                                                                                    (dex-if-eq
                                                                                      (dex-invoke-virtual str
                                                                                        "~String;" "charAt"
                                                                                        "(I)C" (dex-sub-int
                                                                                                 visible 1))
                                                                                      10)
                                                                                    (dex-if-nez (dex-invoke-static
                                                                                                  "~Character;"
                                                                                                  "isWhitespace"
                                                                                                  "(C)Z" (dex-invoke-virtual
                                                                                                           str
                                                                                                           "~String;"
                                                                                                           "charAt"
                                                                                                           "(I)C" (dex-sub-int
                                                                                                                    visible
                                                                                                                    1)))))))
                                                                      (setq visible (dex-sub-int visible 1)))
                                                                    (let ((sum (dex-int-to-float 0)))
                                                                      (let ((k pos))
                                                                        (java-loop ((and
                                                                                      (dex-if-lt k visible)
                                                                                      (dex-if-lez (dex-cmpg-float
                                                                                                    (dex-add-float
                                                                                                      sum (dex-aget
                                                                                                            (java-field
                                                                                                              "advances")
                                                                                                            k))
                                                                                                    room))))
                                                                          (setq sum (dex-add-float sum (dex-aget
                                                                                                         (java-field
                                                                                                           "advances") (let* ((%old-20
                                                                                                                                k)
                                                                                                                              (%new-21 (dex-add-int
                                                                                                                                         %old-20
                                                                                                                                         1)))
                                                                                                                         (setq
                                                                                                                           k
                                                                                                                           %new-21)
                                                                                                                         %old-20)))))
                                                                        (let ((text-end para-end))
                                                                          (when (or
                                                                                  (dex-if-lt k text-end)
                                                                                  (dex-if-lt line-end end))
                                                                            (progn
                                                                              (setq ell-start (dex-sub-int k
                                                                                                pos))
                                                                              (setq ell-count (dex-sub-int
                                                                                                text-end k))
                                                                              (setq line-end text-end))))))))))
                                                            (setq last 1)))
                                                        (let ((m-2 (java-new "~Paint$FontMetricsInt;" "()V")))
                                                          (dex-invoke-virtual m-2 "~Paint$FontMetricsInt;"
                                                            "set" "(~Paint$FontMetricsInt;)V"
                                                            (dex-aget-object fm (dex-invoke-static "~Math;"
                                                                                  "min" "(II)I" pos (dex-invoke-interface
                                                                                                      t%
                                                                                                      "~CharSequence;"
                                                                                                      "length"
                                                                                                      "()I"))))
                                                          (let* ((k-2 pos))
                                                            (java-loop ((and
                                                                          (dex-if-lt k-2 line-end)
                                                                          (dex-if-lt k-2 (dex-invoke-interface
                                                                                           t% "~CharSequence;"
                                                                                           "length" "()I")))
                                                                        (setq k-2 (dex-add-int k-2 1)))
                                                              (dex-iput m-2 "~Paint$FontMetricsInt;" "ascent"
                                                                "I" (dex-invoke-static "~Math;" "min" "(II)I"
                                                                      (dex-iget m-2 "~Paint$FontMetricsInt;"
                                                                        "ascent" "I") (dex-iget
                                                                                        (dex-aget-object fm
                                                                                          k-2)
                                                                                        "~Paint$FontMetricsInt;"
                                                                                        "ascent" "I")))
                                                              (dex-iput m-2 "~Paint$FontMetricsInt;" "descent"
                                                                "I" (dex-invoke-static "~Math;" "max" "(II)I"
                                                                      (dex-iget m-2 "~Paint$FontMetricsInt;"
                                                                        "descent" "I") (dex-iget
                                                                                         (dex-aget-object fm
                                                                                           k-2)
                                                                                         "~Paint$FontMetricsInt;"
                                                                                         "descent" "I")))
                                                              (dex-iput m-2 "~Paint$FontMetricsInt;" "top" "I"
                                                                (dex-invoke-static "~Math;" "min" "(II)I"
                                                                  (dex-iget m-2 "~Paint$FontMetricsInt;" "top"
                                                                    "I") (dex-iget (dex-aget-object fm k-2)
                                                                           "~Paint$FontMetricsInt;" "top" "I")))
                                                              (dex-iput m-2 "~Paint$FontMetricsInt;" "bottom"
                                                                "I" (dex-invoke-static "~Math;" "max" "(II)I"
                                                                      (dex-iget m-2 "~Paint$FontMetricsInt;"
                                                                        "bottom" "I") (dex-iget
                                                                                        (dex-aget-object fm
                                                                                          k-2)
                                                                                        "~Paint$FontMetricsInt;"
                                                                                        "bottom" "I")))))
                                                          (when (dex-if-nez sp)
                                                            (java-for-each (h "[~LineHeightSpan;" (dex-check-cast
                                                                                                    "[~LineHeightSpan;" (dex-invoke-interface
                                                                                                                          sp
                                                                                                                          "~Spanned;"
                                                                                                                          "getSpans"
                                                                                                                          "(II~Class;)[~Object;"
                                                                                                                          pos
                                                                                                                          line-end (dex-const-class
                                                                                                                                     "~LineHeightSpan;"))))
                                                              (let ((span-start (dex-invoke-interface sp
                                                                                  "~Spanned;" "getSpanStart"
                                                                                  "(~Object;)I" h)))
                                                                (let ((span-top (dex-aget (java-field "tops")
                                                                                  (dex-invoke-static "~Math;"
                                                                                    "max" "(II)I" 0 (if (dex-if-eqz (java-field
                                                                                                                      "lineCount"))
                                                                                                      0
                                                                                                      (java-self
                                                                                                        "getLineForOffsetIn"
                                                                                                        this
                                                                                                        span-start (java-field
                                                                                                                     "lineCount")))))))
                                                                  (if (java-instance wd
                                                                        "~LineHeightSpan$WithDensity;" h)
                                                                    (dex-invoke-interface wd
                                                                      "~LineHeightSpan$WithDensity;"
                                                                      "chooseHeight"
                                                                      "(~CharSequence;IIII~Paint$FontMetricsInt;~TextPaint;)V"
                                                                      t% pos line-end span-top v m-2
                                                                      (java-field "paint"))
                                                                    (dex-invoke-interface h "~LineHeightSpan;"
                                                                      "chooseHeight"
                                                                      "(~CharSequence;IIII~Paint$FontMetricsInt;)V"
                                                                      t% pos line-end span-top v m-2))))))
                                                          (let ((ascent (dex-iget m-2 "~Paint$FontMetricsInt;"
                                                                          "ascent" "I")))
                                                            (let ((descent (dex-iget m-2
                                                                             "~Paint$FontMetricsInt;"
                                                                             "descent" "I")))
                                                              (when (and
                                                                      (dex-if-nez include-pad)
                                                                      (dex-if-eqz (java-field "lineCount")))
                                                                (progn
                                                                  (java-set-field "topPadding"
                                                                    (dex-sub-int
                                                                      (dex-iget m-2 "~Paint$FontMetricsInt;"
                                                                        "top" "I") (dex-iget m-2
                                                                                     "~Paint$FontMetricsInt;"
                                                                                     "ascent" "I")))
                                                                  (setq ascent (dex-iget m-2
                                                                                 "~Paint$FontMetricsInt;"
                                                                                 "top" "I"))))
                                                              (when (and
                                                                      (dex-if-nez include-pad)
                                                                      (dex-if-nez last))
                                                                (progn
                                                                  (java-set-field "bottomPadding"
                                                                    (dex-sub-int
                                                                      (dex-iget m-2 "~Paint$FontMetricsInt;"
                                                                        "bottom" "I") (dex-iget m-2
                                                                                        "~Paint$FontMetricsInt;"
                                                                                        "descent" "I")))
                                                                  (setq descent (dex-iget m-2
                                                                                  "~Paint$FontMetricsInt;"
                                                                                  "bottom" "I"))))
                                                              (let ((extra (if (dex-if-nez last)
                                                                             0
                                                                             (dex-invoke-static "~Math;"
                                                                               "round" "(F)I" (dex-add-float
                                                                                                (dex-mul-float
                                                                                                  (dex-int-to-float (dex-sub-int
                                                                                                                      descent
                                                                                                                      ascent))
                                                                                                  (dex-sub-float
                                                                                                    (java-field
                                                                                                      "spacingMult") (dex-int-to-float
                                                                                                                       1)))
                                                                                                (java-field
                                                                                                  "spacingAdd"))))))
                                                                (let* ((%array-27 (java-field "starts"))
                                                                       (%index-28 (java-field "lineCount")))
                                                                  (dex-aput %array-27 %index-28 pos))
                                                                (let* ((%array-29 (java-field "tops"))
                                                                       (%index-30 (java-field "lineCount")))
                                                                  (dex-aput %array-29 %index-30 v))
                                                                (let* ((%array-31 (java-field "ascents"))
                                                                       (%index-32 (java-field "lineCount")))
                                                                  (dex-aput %array-31 %index-32 ascent))
                                                                (let* ((%array-33 (java-field "descents"))
                                                                       (%index-34 (java-field "lineCount")))
                                                                  (dex-aput %array-33 %index-34
                                                                    (dex-add-int descent extra)))
                                                                (let* ((%array-35 (java-field "ellipsisStarts"))
                                                                       (%index-36 (java-field "lineCount")))
                                                                  (dex-aput %array-35 %index-36 ell-start))
                                                                (let* ((%array-37 (java-field "ellipsisCounts"))
                                                                       (%index-38 (java-field "lineCount")))
                                                                  (dex-aput %array-37 %index-38 ell-count))
                                                                (let* ((%array-39 (java-field "margins"))
                                                                       (%index-40 (java-field "lineCount")))
                                                                  (dex-aput %array-39 %index-40 margin))
                                                                (let ((lw (dex-int-to-float 0)))
                                                                  (let ((visible-end (if (dex-if-gtz ell-count)
                                                                                       (dex-add-int pos
                                                                                         ell-start)
                                                                                       line-end)))
                                                                    (let ((trim visible-end))
                                                                      (java-loop ((and
                                                                                    (dex-if-gt trim pos)
                                                                                    (or
                                                                                      (dex-if-eq
                                                                                        (dex-invoke-virtual
                                                                                          str "~String;"
                                                                                          "charAt" "(I)C" (dex-sub-int
                                                                                                            trim
                                                                                                            1))
                                                                                        10)
                                                                                      (dex-if-nez (dex-invoke-static
                                                                                                    "~Character;"
                                                                                                    "isWhitespace"
                                                                                                    "(C)Z" (dex-invoke-virtual
                                                                                                             str
                                                                                                             "~String;"
                                                                                                             "charAt"
                                                                                                             "(I)C" (dex-sub-int
                                                                                                                      trim
                                                                                                                      1)))))))
                                                                        (setq trim (dex-sub-int trim 1)))
                                                                      (let* ((k-3 pos))
                                                                        (java-loop ((dex-if-lt k-3 trim)
                                                                                    (setq k-3 (dex-add-int k-3
                                                                                                1)))
                                                                          (setq lw (dex-add-float lw (dex-aget
                                                                                                       (java-field
                                                                                                         "advances")
                                                                                                       k-3)))))
                                                                      (when (dex-if-gtz ell-count)
                                                                        (setq lw (dex-add-float lw (dex-invoke-virtual
                                                                                                     (java-field
                                                                                                       "paint")
                                                                                                     "~TextPaint;"
                                                                                                     "measureText"
                                                                                                     "(~String;)F" (dex-const-string (dex-utf16
                                                                                                                                       8230))))))
                                                                      (let* ((%array-47 (java-field
                                                                                          "lineWidths"))
                                                                             (%index-48 (java-field
                                                                                          "lineCount")))
                                                                        (dex-aput %array-47 %index-48 lw))
                                                                      (setq v (dex-add-int v (dex-sub-int
                                                                                               (dex-add-int
                                                                                                 descent extra)
                                                                                               ascent)))
                                                                      (java-set-field "lineCount"
                                                                        (dex-add-int (java-field "lineCount")
                                                                          1))
                                                                      (setq pos line-end)
                                                                      (when (dex-if-nez last)
                                                                        (return-from break-5)))))))))))))))))))))))
                            (unless (or
                                      (dex-if-lt pos end)
                                      (and
                                        (and
                                          (and (dex-if-eq pos end) (dex-if-gt end start))
                                          (dex-if-eq
                                            (dex-invoke-virtual str "~String;" "charAt" "(I)C"
                                              (dex-sub-int end 1)) 10))
                                        (dex-if-lt (java-field "lineCount") max-lines)))
                              (return-from break-5))))
                        (java-self "ensure" this (java-field "lineCount"))
                        (let* ((%array-50 (java-field "starts")) (%index-51 (java-field "lineCount")))
                          (dex-aput %array-50 %index-51 pos))
                        (let* ((%array-52 (java-field "tops")) (%index-53 (java-field "lineCount")))
                          (dex-aput %array-52 %index-53 v)))))))))))))
  (:method "getLineForOffsetIn" "(II)I" (offset count) (:private)
    (let ((line 0))
      (java-loop ((and
                    (dex-if-lt (dex-add-int line 1) count)
                    (dex-if-le (dex-aget (java-field "starts") (dex-add-int line 1)) offset)))
        (setq line (dex-add-int line 1)))
      (java-return line)))
  (:method "indent" "([II)I" (indents line) (:private :static)
    (when (or (dex-if-eqz indents) (dex-if-eqz (dex-array-length indents))) (java-return 0))
    (java-return (dex-aget indents (dex-invoke-static "~Math;" "min" "(II)I" line
                                     (dex-sub-int (dex-array-length indents) 1)))))
  (:get "getText" "text" (:public :final))
  (:get "getPaint" "paint" (:public :final))
  (:get "getWidth" "width" (:public :final))
  (:get "getEllipsizedWidth" "width")
  (:method "increaseWidthTo" "(I)V" (wid) (:public :final)
    (java-set-field "width" (dex-invoke-static "~Math;" "max" "(II)I" (java-field "width") wid)))
  (:method "getHeight" "()I" () (:public)
    (java-return (java-self "getLineTop" this (java-self "getLineCount" this))))
  (:method "getHeight" "(Z)I" (cap) (:public) (java-return (dex-invoke-virtual this :self "getHeight" "()I")))
  (:get "getAlignment" "alignment" (:public :final))
  (:get "getSpacingMultiplier" "spacingMult" (:public :final))
  (:get "getSpacingAdd" "spacingAdd" (:public :final))
  (:get "getLineSpacingMultiplier" "spacingMult" (:public :final))
  (:get "getLineSpacingAmount" "spacingAdd" (:public :final))
  (:get "getLineCount" "lineCount")
  (:method "getLineTop" "(I)I" (line) (:public)
    (java-return (dex-aget (java-field "tops")
                   (dex-invoke-static "~Math;" "max" "(II)I" 0
                     (dex-invoke-static "~Math;" "min" "(II)I" line (java-field "lineCount"))))))
  (:method "getLineDescent" "(I)I" (line) (:public) (java-return (dex-aget (java-field "descents") line)))
  (:method "getLineAscent" "(I)I" (line) (:public) (java-return (dex-aget (java-field "ascents") line)))
  (:method "getLineStart" "(I)I" (line) (:public)
    (java-return (dex-aget (java-field "starts")
                   (dex-invoke-static "~Math;" "max" "(II)I" 0
                     (dex-invoke-static "~Math;" "min" "(II)I" line (java-field "lineCount"))))))
  (:method "getLineEnd" "(I)I" (line) (:public :final)
    (java-return (java-self "getLineStart" this (dex-add-int line 1))))
  (:method "getLineVisibleEnd" "(I)I" (line) (:public)
    (let ((end (java-self "getLineEnd" this line)))
      (let ((start (java-self "getLineStart" this line)))
        (when (dex-if-gtz (dex-aget (java-field "ellipsisCounts") line))
          (java-return (dex-add-int start (dex-aget (java-field "ellipsisStarts") line))))
        (java-loop ((and
                      (dex-if-gt end start)
                      (or
                        (dex-if-eq
                          (dex-invoke-interface (java-field "text") "~CharSequence;" "charAt" "(I)C"
                            (dex-sub-int end 1)) 10)
                        (dex-if-nez (dex-invoke-static "~Character;" "isWhitespace" "(C)Z"
                                      (dex-invoke-interface (java-field "text") "~CharSequence;" "charAt"
                                        "(I)C" (dex-sub-int end 1)))))))
          (setq end (dex-sub-int end 1)))
        (java-return end))))
  (:method "getLineBottom" "(I)I" (line) (:public :final)
    (java-return (java-self "getLineTop" this (dex-add-int line 1))))
  (:method "getLineBottom" "(IZ)I" (line include-line-spacing) (:public :final)
    (java-return (dex-invoke-virtual this :self "getLineBottom" "(I)I" line)))
  (:method "getLineBaseline" "(I)I" (line) (:public :final)
    (java-return (dex-sub-int (java-self "getLineTop" this (dex-add-int line 1))
                   (java-self "getLineDescent" this line))))
  (:method "getLineBounds" "(I~Rect;)I" (line bounds) (:public)
    (when (dex-if-nez bounds)
      (dex-invoke-virtual bounds "~Rect;" "set" "(IIII)V" 0 (java-self "getLineTop" this line)
        (java-field "width") (java-self "getLineTop" this (dex-add-int line 1))))
    (java-return (java-self "getLineBaseline" this line)))
  (:get "getTopPadding" "topPadding")
  (:get "getBottomPadding" "bottomPadding")
  (:method "getEllipsisStart" "(I)I" (line) (:public)
    (java-return (dex-aget (java-field "ellipsisStarts") line)))
  (:method "getEllipsisCount" "(I)I" (line) (:public)
    (java-return (dex-aget (java-field "ellipsisCounts") line)))
  (:method "getParagraphDirection" "(I)I" (line) (:public) (java-return (java-sget "DIR_LEFT_TO_RIGHT")))
  (:method "getParagraphAlignment" "(I)~Layout$Alignment;" (line) (:public :final)
    (java-return (java-field "alignment")))
  (:method "getParagraphLeft" "(I)I" (line) (:public :final) (java-return 0))
  (:method "getParagraphRight" "(I)I" (line) (:public :final) (java-return (java-field "width")))
  (:method "getLineContainsTab" "(I)Z" (line) (:public) (java-return 0))
  (:method "isRtlCharAt" "(I)Z" (offset) (:public) (java-return 0))
  (:method "isLevelBoundary" "(I)Z" (offset) (:public) (java-return 0))
  (:method "isFallbackLineSpacingEnabled" "()Z" () (:public) (java-return 0))
  (:method "getLineMax" "(I)F" (line) (:public) (java-return (dex-aget (java-field "lineWidths") line)))
  (:method "getLineWidth" "(I)F" (line) (:public) (java-return (dex-aget (java-field "lineWidths") line)))
  (:method "getIndentAdjust" "(I~Layout$Alignment;)I" (line alignment) (:public) (java-return 0))
  (:method "getLineLeft" "(I)F" (line) (:public)
    (let ((left (dex-add-int (java-static "indent" (java-field "leftIndents") line)
                  (dex-aget (java-field "margins") line))))
      (let ((right (java-static "indent" (java-field "rightIndents") line)))
        (let ((lw (dex-aget (java-field "lineWidths") line)))
          (block break-1
            (let ((%switch-2 (dex-invoke-virtual (java-field "alignment") "~Layout$Alignment;" "ordinal" "()I")))
              (tagbody
                (dex-sparse-switch %switch-2 ((1) case-3) ((4) case-4) ((2) case-5) (:default case-6))
                case-3
                case-4
                (java-return (dex-sub-float (dex-int-to-float (dex-sub-int (java-field "width") right)) lw))
                case-5
                (java-return (dex-add-float (dex-int-to-float left)
                               (dex-div-float
                                 (dex-sub-float
                                   (dex-int-to-float (dex-sub-int (dex-sub-int (java-field "width") left)
                                                       right)) lw) (dex-const-float #x40000000))))
                case-6
                (java-return (dex-int-to-float left)))))))))
  (:method "getLineRight" "(I)F" (line) (:public)
    (java-return (dex-add-float (java-self "getLineLeft" this line) (dex-aget (java-field "lineWidths") line))))
  (:method "getLineForOffset" "(I)I" (offset) (:public)
    (let ((low 0))
      (let ((high (dex-sub-int (java-field "lineCount") 1)))
        (java-loop ((dex-if-lt low high))
          (let ((mid (dex-ushr-int (dex-add-int (dex-add-int low high) 1) 1)))
            (if (dex-if-le (dex-aget (java-field "starts") mid) offset)
              (setq low mid)
              (setq high (dex-sub-int mid 1)))))
        (java-return (dex-invoke-static "~Math;" "max" "(II)I" 0 low)))))
  (:method "getLineForVertical" "(I)I" (vertical) (:public)
    (let ((low 0))
      (let ((high (dex-sub-int (java-field "lineCount") 1)))
        (java-loop ((dex-if-lt low high))
          (let ((mid (dex-ushr-int (dex-add-int (dex-add-int low high) 1) 1)))
            (if (dex-if-le (dex-aget (java-field "tops") mid) vertical)
              (setq low mid)
              (setq high (dex-sub-int mid 1)))))
        (java-return (dex-invoke-static "~Math;" "max" "(II)I" 0 low)))))
  (:method "getPrimaryHorizontal" "(I)F" (offset) (:public)
    (let ((line (java-self "getLineForOffset" this offset)))
      (let ((x (java-self "getLineLeft" this line)))
        (let ((end (dex-invoke-static "~Math;" "min" "(II)I" offset
                     (dex-add-int (java-self "getLineVisibleEnd" this line)
                       (if (dex-if-gtz (dex-aget (java-field "ellipsisCounts") line)) 0 1)))))
          (let* ((k (java-self "getLineStart" this line)))
            (java-loop ((and
                          (and (dex-if-lt k end) (dex-if-lt k offset))
                          (dex-if-lt k (dex-array-length (java-field "advances"))))
                        (setq k (dex-add-int k 1)))
              (setq x (dex-add-float x (dex-aget (java-field "advances") k)))))
          (java-return x)))))
  (:method "getPrimaryHorizontal" "(IZ)F" (offset clamped) (:public)
    (java-return (dex-invoke-virtual this :self "getPrimaryHorizontal" "(I)F" offset)))
  (:method "getSecondaryHorizontal" "(I)F" (offset) (:public)
    (java-return (dex-invoke-virtual this :self "getPrimaryHorizontal" "(I)F" offset)))
  (:method "getSecondaryHorizontal" "(IZ)F" (offset clamped) (:public)
    (java-return (dex-invoke-virtual this :self "getPrimaryHorizontal" "(I)F" offset)))
  (:method "getOffsetForHorizontal" "(IF)I" (line horiz) (:public)
    (let ((start (java-self "getLineStart" this line)))
      (let ((end (java-self "getLineVisibleEnd" this line)))
        (let ((x (java-self "getLineLeft" this line)))
          (let* ((k start))
            (java-loop ((dex-if-lt k end) (setq k (dex-add-int k 1)))
              (let ((a (dex-aget (java-field "advances") k)))
                (when (dex-if-ltz (dex-cmpg-float horiz (dex-add-float x (dex-div-float a (dex-int-to-float 2)))))
                  (java-return k))
                (setq x (dex-add-float x a)))))
          (java-return end)))))
  (:method "getOffsetForHorizontal" "(IFZ)I" (line horiz primary) (:public)
    (java-return (dex-invoke-virtual this :self "getOffsetForHorizontal" "(IF)I" line horiz)))
  (:method "getOffsetToLeftOf" "(I)I" (offset) (:public)
    (java-return (dex-invoke-static "~Math;" "max" "(II)I" 0 (dex-sub-int offset 1))))
  (:method "getOffsetToRightOf" "(I)I" (offset) (:public)
    (java-return (dex-invoke-static "~Math;" "min" "(II)I"
                   (dex-invoke-interface (java-field "text") "~CharSequence;" "length" "()I")
                   (dex-add-int offset 1))))
  (:method "getDesiredWidth" "(~CharSequence;~TextPaint;)F" (source paint) (:public :static)
    (java-return (dex-invoke-static :self "getDesiredWidth" "(~CharSequence;II~TextPaint;)F" source 0
                   (dex-invoke-interface source "~CharSequence;" "length" "()I") paint)))
  (:method "getDesiredWidth" "(~CharSequence;II~TextPaint;)F" (source start end paint) (:public :static)
    (let ((max (dex-int-to-float 0)))
      (let ((l (java-new "~StaticLayout;" "(~CharSequence;~TextPaint;I~Layout$Alignment;FFZ)V"
                 (dex-invoke-interface source "~CharSequence;" "subSequence" "(II)~CharSequence;" start end)
                 paint (dex-div-int (dex-sget "~Integer;" "MAX_VALUE" "I") 4)
                 (dex-sget-object "~Layout$Alignment;" "ALIGN_NORMAL" "~Layout$Alignment;")
                 (dex-int-to-float 1) (dex-int-to-float 0) 0)))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-invoke-virtual l "~StaticLayout;" "getLineCount" "()I"))
                      (setq i (dex-add-int i 1)))
            (setq max (dex-invoke-static "~Math;" "max" "(FF)F" max
                        (dex-invoke-virtual l "~StaticLayout;" "getLineWidth" "(I)F" i)))))
        (java-return max))))
  (:method "getDesiredWidth" "(~CharSequence;II~TextPaint;~TextDirectionHeuristic;)F"
      (source start end paint text-dir) (:public :static)
    (java-return (dex-invoke-static :self "getDesiredWidth" "(~CharSequence;II~TextPaint;)F" source start end
                   paint)))
  (:method "getRangeForRect" "(~RectF;~SegmentFinder;~Layout$TextInclusionStrategy;)[I"
      (area segment-finder inclusion-strategy) (:public)
    (let ((first (java-self "getLineForVertical" this (dex-float-to-int (dex-iget area "~RectF;" "top" "F")))))
      (let ((last (java-self "getLineForVertical" this
                    (dex-float-to-int (dex-iget area "~RectF;" "bottom" "F")))))
        (let ((start -1))
          (let ((end -1))
            (let* ((line first))
              (java-loop ((dex-if-le line last) (setq line (dex-add-int line 1)))
                (let ((a (dex-invoke-virtual this :self "getOffsetForHorizontal" "(IF)I" line
                           (dex-iget area "~RectF;" "left" "F"))))
                  (let ((b (dex-invoke-virtual this :self "getOffsetForHorizontal" "(IF)I" line
                             (dex-iget area "~RectF;" "right" "F"))))
                    (when (dex-if-lt a b) (progn (when (dex-if-ltz start) (setq start a)) (setq end b)))))))
            (java-return (if (dex-if-ltz start) 0 (java-array "[I" start end))))))))
  (:method "getSelectionPath" "(II~Path;)V" (start end dest) (:public)
    (dex-invoke-virtual dest "~Path;" "reset" "()V")
    (when (dex-if-eq start end) (java-return))
    (when (dex-if-lt end start) (let ((t% end)) (setq end start) (setq start t%)))
    (let ((first (java-self "getLineForOffset" this start)))
      (let ((last (java-self "getLineForOffset" this end)))
        (let* ((line first))
          (java-loop ((dex-if-le line last) (setq line (dex-add-int line 1)))
            (let ((l (if (dex-if-eq line first)
                       (dex-invoke-virtual this :self "getPrimaryHorizontal" "(I)F" start)
                       (java-self "getLineLeft" this line))))
              (let ((r (if (dex-if-eq line last)
                         (dex-invoke-virtual this :self "getPrimaryHorizontal" "(I)F" end)
                         (java-self "getLineRight" this line))))
                (dex-invoke-virtual dest "~Path;" "addRect" "(FFFF~Path$Direction;)V" l
                  (dex-int-to-float (java-self "getLineTop" this line))
                  (dex-invoke-static "~Math;" "max" "(FF)F" l r)
                  (dex-int-to-float (dex-invoke-virtual this :self "getLineBottom" "(I)I" line))
                  (dex-sget-object "~Path$Direction;" "CW" "~Path$Direction;")))))))))
  (:method "getCursorPath" "(I~Path;~CharSequence;)V" (point dest editing-buffer) (:public)
    (dex-invoke-virtual dest "~Path;" "reset" "()V")
    (let ((line (java-self "getLineForOffset" this point)))
      (let ((x (dex-sub-float (dex-invoke-virtual this :self "getPrimaryHorizontal" "(I)F" point)
                 (dex-const-float #x3F000000))))
        (dex-invoke-virtual dest "~Path;" "moveTo" "(FF)V" x
          (dex-int-to-float (java-self "getLineTop" this line)))
        (dex-invoke-virtual dest "~Path;" "lineTo" "(FF)V" x
          (dex-int-to-float (dex-invoke-virtual this :self "getLineBottom" "(I)I" line))))))
  (:method "draw" "(~Canvas;)V" (canvas) (:public)
    (dex-invoke-virtual this :self "draw" "(~Canvas;~Path;~Paint;I)V" canvas 0 0 0))
  (:method "draw" "(~Canvas;~Path;~Paint;I)V" (c highlight highlight-paint cursor-offset-vertical) (:public)
    :form
    (let ((s 0))
      (block method
        (when (and (dex-if-nez highlight) (dex-if-nez highlight-paint))
          (progn
            (dex-invoke-virtual c "~Canvas;" "translate" "(FF)V" (dex-int-to-float 0)
              (dex-int-to-float cursor-offset-vertical))
            (dex-invoke-virtual c "~Canvas;" "drawPath" "(~Path;~Paint;)V" highlight highlight-paint)
            (dex-invoke-virtual c "~Canvas;" "translate" "(FF)V" (dex-int-to-float 0)
              (dex-int-to-float (dex-neg-int cursor-offset-vertical)))))
        (let ((sp (if (java-instance s "~Spanned;" (java-field "text")) s 0)))
          (let* ((line 0))
            (java-loop ((dex-if-lt line (java-field "lineCount")) (setq line (dex-add-int line 1)))
              (let ((start (java-self "getLineStart" this line)))
                (let ((end (java-self "getLineVisibleEnd" this line)))
                  (let ((top (java-self "getLineTop" this line)))
                    (let ((bottom (dex-invoke-virtual this :self "getLineBottom" "(I)I" line)))
                      (let ((baseline (java-self "getLineBaseline" this line)))
                        (let ((x (java-self "getLineLeft" this line)))
                          (let ((last-paint (java-field "paint")))
                            (let* ((i start))
                              (java-loop ((dex-if-lt i end))
                                (let ((next (if (dex-if-nez sp)
                                              (dex-invoke-interface sp "~Spanned;" "nextSpanTransition"
                                                "(II~Class;)I" i end (dex-const-class "~CharacterStyle;"))
                                              end)))
                                  (let ((wp (java-static "measuring" (java-field "paint") sp i next 1)))
                                    (setq last-paint wp)
                                    (let ((w (dex-int-to-float 0)))
                                      (let* ((k i))
                                        (java-loop ((dex-if-lt k next) (setq k (dex-add-int k 1)))
                                          (setq w (dex-add-float w (dex-aget (java-field "advances") k)))))
                                      (when (dex-if-nez (dex-iget wp "~TextPaint;" "bgColor" "I"))
                                        (let ((bg (java-new "~Paint;" "()V")))
                                          (dex-invoke-virtual bg "~Paint;" "setColor" "(I)V"
                                            (dex-iget wp "~TextPaint;" "bgColor" "I"))
                                          (dex-invoke-virtual c "~Canvas;" "drawRect" "(FFFF~Paint;)V" x
                                            (dex-int-to-float top) (dex-add-float x w)
                                            (dex-int-to-float bottom) bg)))
                                      (let ((rep (if (dex-if-nez sp)
                                                   (dex-check-cast "[~ReplacementSpan;"
                                                     (java-static "covering" sp i next
                                                       (dex-const-class "~ReplacementSpan;")))
                                                   (dex-new-array "[~ReplacementSpan;" 0))))
                                        (if (dex-if-gtz (dex-array-length rep))
                                          (dex-invoke-virtual (dex-aget-object rep 0) "~ReplacementSpan;"
                                            "draw" "(~Canvas;~CharSequence;IIFIII~Paint;)V" c
                                            (java-field "text") i next x top baseline bottom wp)
                                          (dex-invoke-virtual c "~Canvas;" "drawTextRun"
                                            "(~CharSequence;IIIIFFZ~Paint;)V" (java-field "text") i next i
                                            next x
                                            (dex-int-to-float (dex-add-int baseline (dex-iget wp "~TextPaint;"
                                                                                      "baselineShift" "I"))) 0
                                            wp))
                                        (setq x (dex-add-float x w))
                                        (setq i next)))))))
                            (when (dex-if-gtz (dex-aget (java-field "ellipsisCounts") line))
                              (dex-invoke-virtual c "~Canvas;" "drawText" "(~String;FF~Paint;)V"
                                (dex-const-string (dex-utf16 8230)) x (dex-int-to-float baseline) last-paint)))))))))))))))
  (:method "drawText" "(~Canvas;)V" (canvas) (:public)
    (dex-invoke-virtual this :self "draw" "(~Canvas;)V" canvas))
  (:method "drawBackground" "(~Canvas;)V" (canvas) (:public))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "INCLUSION_STRATEGY_ANY_OVERLAP"
      (dex-invoke-custom "~Layout$TextInclusionStrategy;" "isSegmentInside" "(~RectF;~RectF;)Z"
        (:invoke-static "~RectF;" "intersects" "(~RectF;~RectF;)Z")))
    (java-sput "INCLUSION_STRATEGY_CONTAINS_CENTER"
      (dex-invoke-custom "~Layout$TextInclusionStrategy;" "isSegmentInside" "(~RectF;~RectF;)Z"
        (:invoke-static :self "lambda$static$0" "(~RectF;~RectF;)Z")))
    (java-sput "INCLUSION_STRATEGY_CONTAINS_ALL"
      (dex-invoke-custom "~Layout$TextInclusionStrategy;" "isSegmentInside" "(~RectF;~RectF;)Z"
        (:invoke-static :self "lambda$static$1" "(~RectF;~RectF;)Z"))))
  (:method "lambda$static$0" "(~RectF;~RectF;)Z" (s a) (:private :static :synthetic)
    (java-return (dex-invoke-virtual a "~RectF;" "contains" "(FF)Z"
                   (dex-invoke-virtual s "~RectF;" "centerX" "()F")
                   (dex-invoke-virtual s "~RectF;" "centerY" "()F"))))
  (:method "lambda$static$1" "(~RectF;~RectF;)Z" (s a) (:private :static :synthetic)
    (java-return (dex-invoke-virtual a "~RectF;" "contains" "(~RectF;)Z" s))))
(java-class "~Layout$Alignment;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~Layout;")
  (:enums "ALIGN_NORMAL" "ALIGN_OPPOSITE" "ALIGN_CENTER" "ALIGN_LEFT" "ALIGN_RIGHT")
  (:field "$VALUES" "[~Layout$Alignment;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "ALIGN_NORMAL"
      :self (java-new :self "(~String;I)V" (dex-const-string "ALIGN_NORMAL") 0))
    (dex-sput-object :self "ALIGN_OPPOSITE"
      :self (java-new :self "(~String;I)V" (dex-const-string "ALIGN_OPPOSITE") 1))
    (dex-sput-object :self "ALIGN_CENTER"
      :self (java-new :self "(~String;I)V" (dex-const-string "ALIGN_CENTER") 2))
    (dex-sput-object :self "ALIGN_LEFT"
      :self (java-new :self "(~String;I)V" (dex-const-string "ALIGN_LEFT") 3))
    (dex-sput-object :self "ALIGN_RIGHT"
      :self (java-new :self "(~String;I)V" (dex-const-string "ALIGN_RIGHT") 4))
    (let ((%values (dex-new-array "[~Layout$Alignment;" 5)))
      (dex-aput-object %values 0 (dex-sget-object :self "ALIGN_NORMAL" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "ALIGN_OPPOSITE" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "ALIGN_CENTER" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "ALIGN_LEFT" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "ALIGN_RIGHT" :self))
      (java-sput "$VALUES" %values))))
(java-class "~Layout$TextInclusionStrategy;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Layout;")
  (:method "isSegmentInside" "(~RectF;~RectF;)Z" (segment-bounds area) (:public :abstract)))
(java-class "~NoCopySpan;" (:super "~Object;" :access (:public :abstract :interface) :source t))
(java-class "~NoCopySpan$Concrete;"
  (:super "~Object;" :interfaces ("~NoCopySpan;") :access (:public :static) :source t :outer "~NoCopySpan;")
  (:super-init "()V" ()))
(java-class "~ParcelableSpan;"
  (:super "~Object;" :interfaces ("Landroid/os/Parcelable;") :access (:public :abstract :interface) :source t)
  (:method "getSpanTypeId" "()I" () (:public :abstract)))
(java-class "~PrecomputedText;"
  (:super "~Object;" :interfaces ("~Spannable;") :access (:public) :source t)
  (:field "text" "~SpannableString;" (:private :final))
  (:field "params" "~PrecomputedText$Params;" (:private :final))
  (:field "paragraphEnds" "[I" (:private :final))
  (:method "<init>" "(~CharSequence;~PrecomputedText$Params;)V" (text params) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "text" (java-new "~SpannableString;" "(~CharSequence;)V" text))
    (java-set-field "params" params)
    (let ((n 0))
      (let ((len (dex-invoke-interface text "~CharSequence;" "length" "()I")))
        (let ((ends (dex-new-array "[I" 4)))
          (let* ((start 0))
            (java-loop ((dex-if-lt start len))
              (let ((lf (dex-invoke-static "~TextUtils;" "indexOf" "(~CharSequence;CI)I" text 10 start)))
                (let ((end (if (dex-if-ltz lf) len (dex-add-int lf 1))))
                  (when (dex-if-eq n (dex-array-length ends))
                    (setq ends (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" ends (dex-mul-int n 2))))
                  (let* ((%array-3 ends)
                         (%index-4 (let* ((%old-5 n) (%new-6 (dex-add-int %old-5 1))) (setq n %new-6) %old-5)))
                    (dex-aput %array-3 %index-4 end))
                  (setq start end)))))
          (java-set-field "paragraphEnds" (dex-invoke-static "~Arrays;" "copyOf" "([II)[I" ends n))))))
  (:method "create" "(~CharSequence;~PrecomputedText$Params;)~PrecomputedText;" (text params)
      (:public :static)
    (java-return (java-new :self "(~CharSequence;~PrecomputedText$Params;)V" text params)))
  (:get "getParams" "params")
  (:method "getParagraphCount" "()I" () (:public)
    (java-return (dex-array-length (java-field "paragraphEnds"))))
  (:method "getParagraphStart" "(I)I" (para-index) (:public)
    (java-self "checkParagraph" this para-index)
    (java-return (if (dex-if-eqz para-index)
                   0
                   (dex-aget (java-field "paragraphEnds") (dex-sub-int para-index 1)))))
  (:method "getParagraphEnd" "(I)I" (para-index) (:public)
    (java-self "checkParagraph" this para-index)
    (java-return (dex-aget (java-field "paragraphEnds") para-index)))
  (:method "checkParagraph" "(I)V" (i) (:private)
    (when (or (dex-if-ltz i) (dex-if-ge i (dex-array-length (java-field "paragraphEnds"))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "paraIndex must be in [0, "
                     ("I" (dex-array-length (java-field "paragraphEnds"))) ")")))))
  (:delegate "length" "()I" () "text")
  (:delegate "charAt" "(I)C" (i) "text")
  (:delegate "subSequence" "(II)~CharSequence;" (start end) "text")
  (:delegate "toString" "()~String;" () "text")
  (:delegate "setSpan" "(~Object;III)V" (what start end flags) "text")
  (:delegate "removeSpan" "(~Object;)V" (what) "text")
  (:delegate "getSpans" "(II~Class;)[~Object;" (start end type) "text")
  (:delegate "getSpanStart" "(~Object;)I" (tag) "text")
  (:delegate "getSpanEnd" "(~Object;)I" (tag) "text")
  (:delegate "getSpanFlags" "(~Object;)I" (tag) "text")
  (:delegate "nextSpanTransition" "(II~Class;)I" (start limit type) "text"))
(java-class "~PrecomputedText$Params;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PrecomputedText;")
  (:field "paint" "~TextPaint;" (:private :final))
  (:field "textDir" "~TextDirectionHeuristic;" (:private :final))
  (:fields "I" (:private :final) "breakStrategy" "hyphenationFrequency")
  (:method "<init>" "(~TextPaint;~TextDirectionHeuristic;II)V"
      (paint text-dir break-strategy hyphenation-frequency) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "paint" paint)
    (java-set-field "textDir" text-dir)
    (java-set-field "breakStrategy" break-strategy)
    (java-set-field "hyphenationFrequency" hyphenation-frequency))
  (:get "getTextPaint" "paint")
  (:get "getTextDirection" "textDir")
  (:get "getBreakStrategy" "breakStrategy")
  (:get "getHyphenationFrequency" "hyphenationFrequency"))
(java-class "~PrecomputedText$Params$Builder;"
  (:super "~Object;" :access (:public :static) :source t :outer "~PrecomputedText$Params;")
  (:field "paint" "~TextPaint;" (:private :final))
  (:field "textDir" "~TextDirectionHeuristic;" (:private))
  (:fields "I" (:private) "breakStrategy" "hyphenationFrequency")
  (:method "<init>" "(~TextPaint;)V" (paint) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "textDir"
      (dex-sget-object "~TextDirectionHeuristics;" "FIRSTSTRONG_LTR" "~TextDirectionHeuristic;"))
    (java-set-field "breakStrategy" (dex-sget "~Layout;" "BREAK_STRATEGY_HIGH_QUALITY" "I"))
    (java-set-field "hyphenationFrequency" (dex-sget "~Layout;" "HYPHENATION_FREQUENCY_NORMAL" "I"))
    (java-set-field "paint" paint))
  (:method "<init>" "(~PrecomputedText$Params;)V" (params) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "textDir"
      (dex-sget-object "~TextDirectionHeuristics;" "FIRSTSTRONG_LTR" "~TextDirectionHeuristic;"))
    (java-set-field "breakStrategy" (dex-sget "~Layout;" "BREAK_STRATEGY_HIGH_QUALITY" "I"))
    (java-set-field "hyphenationFrequency" (dex-sget "~Layout;" "HYPHENATION_FREQUENCY_NORMAL" "I"))
    (java-set-field "paint" (dex-iget-object params "~PrecomputedText$Params;" "paint" "~TextPaint;"))
    (java-set-field "textDir"
      (dex-iget-object params "~PrecomputedText$Params;" "textDir" "~TextDirectionHeuristic;"))
    (java-set-field "breakStrategy" (dex-iget params "~PrecomputedText$Params;" "breakStrategy" "I"))
    (java-set-field "hyphenationFrequency"
      (dex-iget params "~PrecomputedText$Params;" "hyphenationFrequency" "I")))
  (:method "setBreakStrategy" "(I)~PrecomputedText$Params$Builder;" (strategy) (:public)
    (java-set-field "breakStrategy" strategy)
    (java-return this))
  (:method "setHyphenationFrequency" "(I)~PrecomputedText$Params$Builder;" (frequency) (:public)
    (java-set-field "hyphenationFrequency" frequency)
    (java-return this))
  (:method "setTextDirection" "(~TextDirectionHeuristic;)~PrecomputedText$Params$Builder;" (text-dir)
      (:public)
    (java-set-field "textDir" text-dir)
    (java-return this))
  (:method "build" "()~PrecomputedText$Params;" () (:public)
    (java-return (java-new "~PrecomputedText$Params;" "(~TextPaint;~TextDirectionHeuristic;II)V"
                   (java-field "paint") (java-field "textDir") (java-field "breakStrategy")
                   (java-field "hyphenationFrequency")))))
(java-class "~SegmentFinder;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:const "DONE" -1)
  (:super-init "()V" ())
  (:method "previousStartBoundary" "(I)I" (offset) (:public :abstract))
  (:method "previousEndBoundary" "(I)I" (offset) (:public :abstract))
  (:method "nextStartBoundary" "(I)I" (offset) (:public :abstract))
  (:method "nextEndBoundary" "(I)I" (offset) (:public :abstract)))
(java-class "Landroid/text/SegmentFinder$PrescribedSegmentFinder;"
  (:super "~SegmentFinder;" :access (:public :static) :source t :outer "~SegmentFinder;")
  (:field "segments" "[I" (:private :final))
  (:method "<init>" "([I)V" (segments) (:public :constructor)
    (dex-invoke-direct this "~SegmentFinder;" "<init>" "()V")
    (java-set-field "segments" (dex-check-cast "[I" (dex-invoke-virtual segments "[I" "clone" "()~Object;"))))
  (:method "previousStartBoundary" "(I)I" (offset) (:public)
    (let* ((i (dex-sub-int (dex-array-length (java-field "segments")) 2)))
      (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 2)))
        (when (dex-if-lt (dex-aget (java-field "segments") i) offset)
          (java-return (dex-aget (java-field "segments") i)))))
    (java-return (dex-sget "~SegmentFinder;" "DONE" "I")))
  (:method "previousEndBoundary" "(I)I" (offset) (:public)
    (let* ((i (dex-sub-int (dex-array-length (java-field "segments")) 1)))
      (java-loop ((dex-if-ge i 1) (setq i (dex-sub-int i 2)))
        (when (dex-if-lt (dex-aget (java-field "segments") i) offset)
          (java-return (dex-aget (java-field "segments") i)))))
    (java-return (dex-sget "~SegmentFinder;" "DONE" "I")))
  (:method "nextStartBoundary" "(I)I" (offset) (:public)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-array-length (java-field "segments"))) (setq i (dex-add-int i 2)))
        (when (dex-if-gt (dex-aget (java-field "segments") i) offset)
          (java-return (dex-aget (java-field "segments") i)))))
    (java-return (dex-sget "~SegmentFinder;" "DONE" "I")))
  (:method "nextEndBoundary" "(I)I" (offset) (:public)
    (let* ((i 1))
      (java-loop ((dex-if-lt i (dex-array-length (java-field "segments"))) (setq i (dex-add-int i 2)))
        (when (dex-if-gt (dex-aget (java-field "segments") i) offset)
          (java-return (dex-aget (java-field "segments") i)))))
    (java-return (dex-sget "~SegmentFinder;" "DONE" "I"))))
(java-class "~Selection;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "~Object;" (:public :static :final) "SELECTION_START" "SELECTION_END")
  (:super-init "()V" () (:private :constructor))
  (:method "getSelectionStart" "(~CharSequence;)I" (text) (:public :static :final)
    :form
    (let ((s 0))
      (block method
        (java-return (if (java-instance s "~Spanned;" text)
                       (dex-invoke-interface s "~Spanned;" "getSpanStart" "(~Object;)I"
                         (java-sget "SELECTION_START"))
                       -1)))))
  (:method "getSelectionEnd" "(~CharSequence;)I" (text) (:public :static :final)
    :form
    (let ((s 0))
      (block method
        (java-return (if (java-instance s "~Spanned;" text)
                       (dex-invoke-interface s "~Spanned;" "getSpanStart" "(~Object;)I"
                         (java-sget "SELECTION_END"))
                       -1)))))
  (:method "setSelection" "(~Spannable;II)V" (text start stop) (:public :static)
    (when (or
            (dex-if-ne (java-static "getSelectionStart" text) start)
            (dex-if-ne (java-static "getSelectionEnd" text) stop))
      (progn
        (dex-invoke-interface text "~Spannable;" "setSpan" "(~Object;III)V" (java-sget "SELECTION_START")
          start start (dex-or-int (dex-sget "~Spanned;" "SPAN_POINT_POINT" "I")
                        (dex-sget "~Spanned;" "SPAN_INTERMEDIATE" "I")))
        (dex-invoke-interface text "~Spannable;" "setSpan" "(~Object;III)V" (java-sget "SELECTION_END") stop
          stop (dex-sget "~Spanned;" "SPAN_POINT_POINT" "I")))))
  (:method "setSelection" "(~Spannable;I)V" (text index) (:public :static :final)
    (dex-invoke-static :self "setSelection" "(~Spannable;II)V" text index index))
  (:method "selectAll" "(~Spannable;)V" (text) (:public :static :final)
    (dex-invoke-static :self "setSelection" "(~Spannable;II)V" text 0
      (dex-invoke-interface text "~Spannable;" "length" "()I")))
  (:method "extendSelection" "(~Spannable;I)V" (text index) (:public :static :final)
    (when (dex-if-ne
            (dex-invoke-interface text "~Spannable;" "getSpanStart" "(~Object;)I" (java-sget "SELECTION_END"))
            index)
      (dex-invoke-interface text "~Spannable;" "setSpan" "(~Object;III)V" (java-sget "SELECTION_END") index
        index (dex-sget "~Spanned;" "SPAN_POINT_POINT" "I"))))
  (:method "removeSelection" "(~Spannable;)V" (text) (:public :static :final)
    (dex-invoke-interface text "~Spannable;" "removeSpan" "(~Object;)V" (java-sget "SELECTION_START"))
    (dex-invoke-interface text "~Spannable;" "removeSpan" "(~Object;)V" (java-sget "SELECTION_END")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "SELECTION_START" (java-new "~NoCopySpan$Concrete;" "()V"))
    (java-sput "SELECTION_END" (java-new "~NoCopySpan$Concrete;" "()V"))))
(java-class "~SpanSet;"
  (:super "~Object;" :access (:final) :source t)
  (:fields "~ArrayList;" (:final) "spans" "ranges")
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "spans" (java-new "~ArrayList;" "()V"))
    (java-set-field "ranges" (java-new "~ArrayList;" "()V")))
  (:method "<init>" "(~SpanSet;)V" (o) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "spans" (java-new "~ArrayList;" "()V"))
    (java-set-field "ranges" (java-new "~ArrayList;" "()V"))
    (dex-invoke-virtual (java-field "spans") "~ArrayList;" "addAll" "(Ljava/util/Collection;)Z"
      (dex-iget-object o :self "spans" "~ArrayList;"))
    (java-for-each (r "~ArrayList;" (dex-iget-object o :self "ranges" "~ArrayList;") :as "[I"
                     :by dex-invoke-virtual)
      (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "add" "(~Object;)Z"
        (dex-check-cast "[I" (dex-invoke-virtual r "[I" "clone" "()~Object;")))))
  (:method "set" "(~Object;IIII)V" (what start end flags length) ()
    (when (or (or (dex-if-gt start end) (dex-if-ltz start)) (dex-if-gt end length))
      (dex-throw (java-new "Ljava/lang/IndexOutOfBoundsException;" "(~String;)V"
                   (java-string "setSpan (" ("I" start) " ... " ("I" end) ") ends beyond length " ("I" length)))))
    (let ((i (dex-invoke-virtual (java-field "spans") "~ArrayList;" "indexOf" "(~Object;)I" what)))
      (when (dex-if-gez i)
        (progn
          (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "set"
                                 "(I~Object;)~Object;" i (java-array "[I" start end flags)))
          (java-return)))
      (let ((priority (dex-and-int flags (dex-sget "~Spanned;" "SPAN_PRIORITY" "I"))))
        (let ((at (dex-invoke-virtual (java-field "spans") "~ArrayList;" "size" "()I")))
          (when (dex-if-nez priority)
            (progn
              (setq at 0)
              (java-loop ((dex-if-lt at (dex-invoke-virtual (java-field "spans") "~ArrayList;" "size" "()I"))
                          (setq at (dex-add-int at 1)))
                (when (dex-if-lt
                        (dex-and-int
                          (dex-aget
                            (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "get"
                                                   "(I)~Object;" at)) 2)
                          (dex-sget "~Spanned;" "SPAN_PRIORITY" "I")) priority)
                  (return-from break)))))
          (dex-invoke-virtual (java-field "spans") "~ArrayList;" "add" "(I~Object;)V" at what)
          (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "add" "(I~Object;)V" at
            (java-array "[I" start end flags))))))
  (:method "remove" "(~Object;)V" (what) ()
    (let ((i (dex-invoke-virtual (java-field "spans") "~ArrayList;" "indexOf" "(~Object;)I" what)))
      (when (dex-if-gez i)
        (progn
          (dex-invoke-virtual (java-field "spans") "~ArrayList;" "remove" "(I)~Object;" i)
          (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "remove" "(I)~Object;"
                                 i))))))
  (:method "start" "(~Object;)I" (what) ()
    (let ((i (dex-invoke-virtual (java-field "spans") "~ArrayList;" "indexOf" "(~Object;)I" what)))
      (java-return (if (dex-if-gez i)
                     (dex-aget
                       (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "get"
                                              "(I)~Object;" i)) 0)
                     -1))))
  (:method "end" "(~Object;)I" (what) ()
    (let ((i (dex-invoke-virtual (java-field "spans") "~ArrayList;" "indexOf" "(~Object;)I" what)))
      (java-return (if (dex-if-gez i)
                     (dex-aget
                       (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "get"
                                              "(I)~Object;" i)) 1)
                     -1))))
  (:method "flags" "(~Object;)I" (what) ()
    (let ((i (dex-invoke-virtual (java-field "spans") "~ArrayList;" "indexOf" "(~Object;)I" what)))
      (java-return (if (dex-if-gez i)
                     (dex-aget
                       (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "get"
                                              "(I)~Object;" i)) 2)
                     0))))
  (:method "get" "(II~Class;)[~Object;" (start end type) ()
    (let ((out (java-new "~ArrayList;" "()V")))
      (let ((k (if (dex-if-nez type) type (dex-const-class "~Object;"))))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "spans") "~ArrayList;" "size" "()I"))
                      (setq i (dex-add-int i 1)))
            (let ((s (dex-invoke-virtual (java-field "spans") "~ArrayList;" "get" "(I)~Object;" i)))
              (when (not (dex-if-nez (dex-invoke-virtual k "~Class;" "isInstance" "(~Object;)Z" s)))
                (return-from continue))
              (let ((r (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "get"
                                              "(I)~Object;" i))))
                (let ((ss (dex-aget r 0)))
                  (let ((se (dex-aget r 1)))
                    (when (or (dex-if-gt ss end) (dex-if-lt se start)) (return-from continue))
                    (when (and (dex-if-ne ss se) (dex-if-ne start end))
                      (when (or (dex-if-eq ss end) (dex-if-eq se start)) (return-from continue)))
                    (dex-invoke-virtual out "~ArrayList;" "add" "(~Object;)Z" s)))))))
        (java-return (dex-invoke-virtual out "~ArrayList;" "toArray" "([~Object;)[~Object;"
                       (dex-check-cast "[~Object;"
                         (dex-invoke-static "~Array;" "newInstance" "(~Class;I)~Object;" k
                           (dex-invoke-virtual out "~ArrayList;" "size" "()I"))))))))
  (:method "nextTransition" "(II~Class;)I" (start limit type) ()
    (let ((k (if (dex-if-nez type) type (dex-const-class "~Object;"))))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "spans") "~ArrayList;" "size" "()I"))
                    (setq i (dex-add-int i 1)))
          (when (not (dex-if-nez (dex-invoke-virtual k "~Class;" "isInstance" "(~Object;)Z"
                                   (dex-invoke-virtual (java-field "spans") "~ArrayList;" "get" "(I)~Object;"
                                     i))))
            (return-from continue))
          (let ((r (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "get"
                                          "(I)~Object;" i))))
            (when (and (dex-if-gt (dex-aget r 0) start) (dex-if-lt (dex-aget r 0) limit))
              (setq limit (dex-aget r 0)))
            (when (and (dex-if-gt (dex-aget r 1) start) (dex-if-lt (dex-aget r 1) limit))
              (setq limit (dex-aget r 1))))))
      (java-return limit)))
  (:method "replace" "(III)V" (start end count) ()
    (let ((delta (dex-sub-int count (dex-sub-int end start))))
      (let* ((i (dex-sub-int (dex-invoke-virtual (java-field "spans") "~ArrayList;" "size" "()I") 1)))
        (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
          (let ((r (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "get"
                                          "(I)~Object;" i))))
            (let* ((%array-3 r) (%index-4 0))
              (dex-aput %array-3 %index-4
                (java-static "move" (dex-aget r 0) start end delta
                  (b2i (dex-if-eq (dex-and-int (dex-aget r 2) 240) 32)))))
            (let* ((%array-5 r) (%index-6 1))
              (dex-aput %array-5 %index-6
                (java-static "move" (dex-aget r 1) start end delta
                  (b2i (dex-if-eq (dex-and-int (dex-aget r 2) 15) 2)))))
            (when (dex-if-gt (dex-aget r 0) (dex-aget r 1))
              (let* ((%array-7 r) (%index-8 0)) (dex-aput %array-7 %index-8 (dex-aget r 1))))
            (when (and
                    (and
                      (and
                        (and
                          (dex-if-eq (dex-aget r 0) (dex-aget r 1))
                          (dex-if-eq
                            (dex-and-int (dex-aget r 2) (dex-sget "~Spanned;" "SPAN_POINT_MARK_MASK" "I"))
                            (dex-sget "~Spanned;" "SPAN_EXCLUSIVE_EXCLUSIVE" "I")))
                        (dex-if-gt end start))
                      (dex-if-eqz count))
                    (dex-if-eq (dex-aget r 0) start))
              (progn
                (dex-invoke-virtual (java-field "spans") "~ArrayList;" "remove" "(I)~Object;" i)
                (dex-check-cast "[I" (dex-invoke-virtual (java-field "ranges") "~ArrayList;" "remove"
                                       "(I)~Object;" i)))))))))
  (:method "move" "(IIIIZ)I" (at start end delta point) (:private :static)
    (when (dex-if-lt at start) (java-return at))
    (when (dex-if-gt at end) (java-return (dex-add-int at delta)))
    (when (and (dex-if-eq at start) (dex-if-eq start end))
      (java-return (if (dex-if-nez point) (dex-add-int at delta) at)))
    (when (dex-if-eq at end) (java-return (dex-add-int at delta)))
    (java-return (if (dex-if-nez point) (dex-add-int end delta) start))))
(java-class "Landroid/text/SpanWatcher;"
  (:super "~Object;" :interfaces ("~NoCopySpan;") :access (:public :abstract :interface) :source t)
  (:method "onSpanAdded" "(~Spannable;~Object;II)V" (text what start end) (:public :abstract))
  (:method "onSpanRemoved" "(~Spannable;~Object;II)V" (text what start end) (:public :abstract))
  (:method "onSpanChanged" "(~Spannable;~Object;IIII)V" (text what ostart oend nstart nend)
      (:public :abstract)))
(java-class "~Spannable;"
  (:super "~Object;" :interfaces ("~Spanned;") :access (:public :abstract :interface) :source t)
  (:method "setSpan" "(~Object;III)V" (what start end flags) (:public :abstract))
  (:method "removeSpan" "(~Object;)V" (what) (:public :abstract))
  (:method "removeSpan" "(~Object;I)V" (what flags) (:public)
    (dex-invoke-interface this :self "removeSpan" "(~Object;)V" what)))
(java-class "~Spannable$Factory;"
  (:super "~Object;" :access (:public :static) :source t :outer "~Spannable;")
  (:field "INSTANCE" "~Spannable$Factory;" (:private :static :final))
  (:super-init "()V" ())
  (:method "getInstance" "()~Spannable$Factory;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "newSpannable" "(~CharSequence;)~Spannable;" (source) (:public)
    (java-return (java-new "~SpannableString;" "(~CharSequence;)V" source)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))))
(java-class "~SpannableString;"
  (:super "~Object;" :interfaces ("~Spannable;" "~GetChars;") :access (:public) :source t)
  (:field "text" "~String;" (:private :final))
  (:field "spans" "~SpanSet;" (:private :final))
  (:method "<init>" "(~CharSequence;)V" (source) (:public :constructor)
    :form
    (let ((s 0))
      (block method
        (dex-invoke-direct this "~Object;" "<init>" "()V")
        (java-set-field "spans" (java-new "~SpanSet;" "()V"))
        (java-set-field "text" (dex-invoke-interface source "~CharSequence;" "toString" "()~String;"))
        (when (java-instance s "~Spanned;" source)
          (dex-invoke-static "~SpannedString;" "copySpans" "(~Spanned;II~SpanSet;I)V" s 0
            (dex-invoke-interface source "~CharSequence;" "length" "()I") (java-field "spans") 0)))))
  (:method "<init>" "(~CharSequence;Z)V" (source ignore-no-copy-span) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~CharSequence;)V" source))
  (:method "valueOf" "(~CharSequence;)~SpannableString;" (source) (:public :static)
    :form
    (let ((s 0))
      (block method
        (java-return (if (java-instance s :self source) s (java-new :self "(~CharSequence;)V" source))))))
  (:delegate "length" "()I" () "text")
  (:delegate "charAt" "(I)C" (i) "text")
  (:method "subSequence" "(II)~CharSequence;" (start end) (:public)
    (java-return (java-new :self "(~CharSequence;)V"
                   (java-new "~SpannableStringBuilder;" "(~CharSequence;II)V" this start end))))
  (:get "toString" "text")
  (:delegate "getChars" "(II[CI)V" (start end dest off) "text")
  (:method "setSpan" "(~Object;III)V" (what start end flags) (:public)
    (dex-invoke-virtual (java-field "spans") "~SpanSet;" "set" "(~Object;IIII)V" what start end flags
      (dex-invoke-virtual (java-field "text") "~String;" "length" "()I")))
  (:method "removeSpan" "(~Object;)V" (what) (:public)
    (dex-invoke-virtual (java-field "spans") "~SpanSet;" "remove" "(~Object;)V" what))
  (:method "getSpans" "(II~Class;)[~Object;" (start end type) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "get" "(II~Class;)[~Object;" start end
                   type)))
  (:method "getSpanStart" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "start" "(~Object;)I" tag)))
  (:method "getSpanEnd" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "end" "(~Object;)I" tag)))
  (:method "getSpanFlags" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "flags" "(~Object;)I" tag)))
  (:method "nextSpanTransition" "(II~Class;)I" (start limit type) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "nextTransition" "(II~Class;)I" start
                   limit type)))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((s 0))
      (block method
        (java-return (b2i (and
                            (java-instance s "~Spanned;" o)
                            (dex-if-nez (dex-invoke-virtual
                                          (dex-invoke-interface s "~Spanned;" "toString" "()~String;")
                                          "~String;" "equals" "(~Object;)Z" (java-field "text")))))))))
  (:delegate "hashCode" "()I" () "text"))
(java-class "~SpannableStringBuilder;"
  (:super "~Object;" :interfaces ("~CharSequence;" "~GetChars;" "~Spannable;" "~Editable;" "~Appendable;")
    :access (:public) :source t)
  (:field "text" "~StringBuilder;" (:private :final))
  (:field "spans" "~SpanSet;" (:private))
  (:field "filters" "[~InputFilter;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "text" (java-new "~StringBuilder;" "()V"))
    (java-set-field "spans" (java-new "~SpanSet;" "()V"))
    (java-set-field "filters" (dex-new-array "[~InputFilter;" 0)))
  (:method "<init>" "(~CharSequence;)V" (text) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~CharSequence;II)V" text 0
      (dex-invoke-interface text "~CharSequence;" "length" "()I")))
  (:method "<init>" "(~CharSequence;II)V" (text start end) (:public :constructor)
    :form
    (let ((s 0))
      (block method
        (dex-invoke-direct this "~Object;" "<init>" "()V")
        (java-set-field "text" (java-new "~StringBuilder;" "()V"))
        (java-set-field "spans" (java-new "~SpanSet;" "()V"))
        (java-set-field "filters" (dex-new-array "[~InputFilter;" 0))
        (dex-invoke-virtual (java-field "text") "~StringBuilder;" "append" "(~CharSequence;II)~StringBuilder;"
          text start end)
        (when (java-instance s "~Spanned;" text)
          (dex-invoke-static "~SpannedString;" "copySpans" "(~Spanned;II~SpanSet;I)V" s start end
            (java-field "spans") 0)))))
  (:method "valueOf" "(~CharSequence;)~SpannableStringBuilder;" (source) (:public :static)
    :form
    (let ((s 0))
      (block method
        (java-return (if (java-instance s :self source) s (java-new :self "(~CharSequence;)V" source))))))
  (:delegate "length" "()I" () "text")
  (:delegate "charAt" "(I)C" (i) "text")
  (:method "subSequence" "(II)~CharSequence;" (start end) (:public)
    (java-return (java-new :self "(~CharSequence;II)V" this start end)))
  (:delegate "toString" "()~String;" () "text")
  (:delegate "getChars" "(II[CI)V" (start end dest off) "text")
  (:method "replace" "(II~CharSequence;II)~SpannableStringBuilder;" (start end tb tbstart tbend) (:public)
    :form
    (let ((s 0))
      (block method
        (java-for-each (f "[~InputFilter;" (java-field "filters"))
          (let ((r (dex-invoke-interface f "~InputFilter;" "filter"
                     "(~CharSequence;II~Spanned;II)~CharSequence;" tb tbstart tbend this start end)))
            (when (dex-if-nez r)
              (progn
                (setq tb r)
                (setq tbstart 0)
                (setq tbend (dex-invoke-interface r "~CharSequence;" "length" "()I"))))))
        (let ((watchers (dex-check-cast "[~TextWatcher;"
                          (dex-invoke-virtual this :self "getSpans" "(II~Class;)[~Object;" start
                            (dex-add-int start (dex-sub-int end start)) (dex-const-class "~TextWatcher;")))))
          (let ((count (dex-sub-int tbend tbstart)))
            (java-for-each (w "[~TextWatcher;" watchers)
              (dex-invoke-interface w "~TextWatcher;" "beforeTextChanged" "(~CharSequence;III)V" this start
                (dex-sub-int end start) count))
            (dex-invoke-virtual (java-field "text") "~StringBuilder;" "replace" "(II~String;)~StringBuilder;"
              start end (dex-invoke-interface
                          (dex-invoke-interface tb "~CharSequence;" "subSequence" "(II)~CharSequence;" tbstart
                            tbend) "~CharSequence;" "toString" "()~String;"))
            (dex-invoke-virtual (java-field "spans") "~SpanSet;" "replace" "(III)V" start end count)
            (when (java-instance s "~Spanned;" tb)
              (dex-invoke-static "~SpannedString;" "copySpans" "(~Spanned;II~SpanSet;I)V" s tbstart tbend
                (java-field "spans") start))
            (java-for-each (w-2 "[~TextWatcher;" watchers)
              (dex-invoke-interface w-2 "~TextWatcher;" "onTextChanged" "(~CharSequence;III)V" this start
                (dex-sub-int end start) count))
            (java-for-each (w-3 "[~TextWatcher;" watchers)
              (dex-invoke-interface w-3 "~TextWatcher;" "afterTextChanged" "(~Editable;)V" this))
            (java-return this))))))
  (:method "replace" "(II~CharSequence;)~SpannableStringBuilder;" (start end tb) (:public)
    (java-return (dex-invoke-virtual this :self "replace" "(II~CharSequence;II)~SpannableStringBuilder;" start
                   end tb 0 (dex-invoke-interface tb "~CharSequence;" "length" "()I"))))
  (:method "insert" "(I~CharSequence;II)~SpannableStringBuilder;" (where tb start end) (:public)
    (java-return (dex-invoke-virtual this :self "replace" "(II~CharSequence;II)~SpannableStringBuilder;" where
                   where tb start end)))
  (:method "insert" "(I~CharSequence;)~SpannableStringBuilder;" (where tb) (:public)
    (java-return (dex-invoke-virtual this :self "replace" "(II~CharSequence;II)~SpannableStringBuilder;" where
                   where tb 0 (dex-invoke-interface tb "~CharSequence;" "length" "()I"))))
  (:method "delete" "(II)~SpannableStringBuilder;" (start end) (:public)
    (java-return (dex-invoke-virtual this :self "replace" "(II~CharSequence;II)~SpannableStringBuilder;" start
                   end (dex-const-string "") 0 0)))
  (:method "append" "(~CharSequence;)~SpannableStringBuilder;" (t%) (:public)
    (let ((n (java-self "length" this)))
      (java-return (dex-invoke-virtual this :self "replace" "(II~CharSequence;II)~SpannableStringBuilder;" n n
                     t% 0 (dex-invoke-interface t% "~CharSequence;" "length" "()I")))))
  (:method "append" "(~CharSequence;~Object;I)~SpannableStringBuilder;" (t% what flags) (:public)
    (let ((start (java-self "length" this)))
      (dex-invoke-virtual this :self "append" "(~CharSequence;)~SpannableStringBuilder;" t%)
      (java-self "setSpan" this what start (java-self "length" this) flags)
      (java-return this)))
  (:method "append" "(~CharSequence;II)~SpannableStringBuilder;" (t% start end) (:public)
    (let ((n (java-self "length" this)))
      (java-return (dex-invoke-virtual this :self "replace" "(II~CharSequence;II)~SpannableStringBuilder;" n n
                     t% start end))))
  (:method "append" "(C)~SpannableStringBuilder;" (t%) (:public)
    (java-return (dex-invoke-virtual this :self "append" "(~CharSequence;)~SpannableStringBuilder;"
                   (dex-invoke-static "~String;" "valueOf" "(C)~String;" t%))))
  (:method "clear" "()V" () (:public)
    (dex-invoke-virtual this :self "replace" "(II~CharSequence;II)~SpannableStringBuilder;" 0
      (java-self "length" this) (dex-const-string "") 0 0))
  (:method "clearSpans" "()V" () (:public) (java-set-field "spans" (java-new "~SpanSet;" "()V")))
  (:set "setFilters" "filters" filters)
  (:get "getFilters" "filters")
  (:method "setSpan" "(~Object;III)V" (what start end flags) (:public)
    (dex-invoke-virtual (java-field "spans") "~SpanSet;" "set" "(~Object;IIII)V" what start end flags
      (dex-invoke-virtual (java-field "text") "~StringBuilder;" "length" "()I")))
  (:method "removeSpan" "(~Object;)V" (what) (:public)
    (dex-invoke-virtual (java-field "spans") "~SpanSet;" "remove" "(~Object;)V" what))
  (:method "getSpans" "(II~Class;)[~Object;" (start end type) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "get" "(II~Class;)[~Object;" start end
                   type)))
  (:method "getSpans" "(II~Class;Z)[~Object;" (start end type sort-by-insertion-order) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "get" "(II~Class;)[~Object;" start end
                   type)))
  (:method "getSpanStart" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "start" "(~Object;)I" tag)))
  (:method "getSpanEnd" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "end" "(~Object;)I" tag)))
  (:method "getSpanFlags" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "flags" "(~Object;)I" tag)))
  (:method "nextSpanTransition" "(II~Class;)I" (start limit type) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "nextTransition" "(II~Class;)I" start
                   limit type)))
  (:method "getTextWatcherDepth" "()I" () (:public) (java-return 0))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((s 0))
      (block method
        (java-return (b2i (and
                            (java-instance s "~Spanned;" o)
                            (dex-if-nez (dex-invoke-virtual
                                          (dex-invoke-interface s "~Spanned;" "toString" "()~String;")
                                          "~String;" "equals" "(~Object;)Z" (java-self "toString" this)))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-self "toString" this) "~String;" "hashCode" "()I")))
  (:bridge "replace" "(II~CharSequence;II)~Editable;" "(II~CharSequence;II)~SpannableStringBuilder;")
  (:bridge "replace" "(II~CharSequence;)~Editable;" "(II~CharSequence;)~SpannableStringBuilder;")
  (:bridge "insert" "(I~CharSequence;II)~Editable;" "(I~CharSequence;II)~SpannableStringBuilder;")
  (:bridge "insert" "(I~CharSequence;)~Editable;" "(I~CharSequence;)~SpannableStringBuilder;")
  (:bridge "delete" "(II)~Editable;" "(II)~SpannableStringBuilder;")
  (:bridge "append" "(~CharSequence;)~Editable;" "(~CharSequence;)~SpannableStringBuilder;")
  (:bridge "append" "(~CharSequence;II)~Editable;" "(~CharSequence;II)~SpannableStringBuilder;")
  (:bridge "append" "(C)~Editable;" "(C)~SpannableStringBuilder;")
  (:bridge "append" "(C)~Appendable;" "(C)~SpannableStringBuilder;")
  (:bridge "append" "(~CharSequence;)~Appendable;" "(~CharSequence;)~SpannableStringBuilder;")
  (:bridge "append" "(~CharSequence;II)~Appendable;" "(~CharSequence;II)~SpannableStringBuilder;"))
(java-class "~Spanned;"
  (:super "~Object;" :interfaces ("~CharSequence;") :access (:public :abstract :interface) :source t)
  (:consts ("SPAN_POINT_MARK_MASK" 51) ("SPAN_MARK_MARK" 17) ("SPAN_MARK_POINT" 18) ("SPAN_POINT_MARK" 33)
    ("SPAN_POINT_POINT" 34) ("SPAN_PARAGRAPH" 51) ("SPAN_INCLUSIVE_EXCLUSIVE" 17)
    ("SPAN_INCLUSIVE_INCLUSIVE" 18) ("SPAN_EXCLUSIVE_EXCLUSIVE" 33) ("SPAN_EXCLUSIVE_INCLUSIVE" 34)
    ("SPAN_COMPOSING" 256) ("SPAN_INTERMEDIATE" 512) ("SPAN_USER_SHIFT" 24) ("SPAN_USER" -16777216)
    ("SPAN_PRIORITY_SHIFT" 16) ("SPAN_PRIORITY" 16711680))
  (:method "getSpans" "(II~Class;)[~Object;" (start end type) (:public :abstract))
  (:method "getSpanStart" "(~Object;)I" (tag) (:public :abstract))
  (:method "getSpanEnd" "(~Object;)I" (tag) (:public :abstract))
  (:method "getSpanFlags" "(~Object;)I" (tag) (:public :abstract))
  (:method "nextSpanTransition" "(II~Class;)I" (start limit type) (:public :abstract)))
(java-class "~SpannedString;"
  (:super "~Object;" :interfaces ("~Spanned;" "~GetChars;") :access (:public :final) :source t)
  (:field "text" "~String;" (:private :final))
  (:field "spans" "~SpanSet;" (:private :final))
  (:method "<init>" "(~CharSequence;)V" (source) (:public :constructor)
    :form
    (let ((s 0))
      (block method
        (dex-invoke-direct this "~Object;" "<init>" "()V")
        (java-set-field "text" (dex-invoke-interface source "~CharSequence;" "toString" "()~String;"))
        (java-set-field "spans" (java-new "~SpanSet;" "()V"))
        (when (java-instance s "~Spanned;" source)
          (java-static "copySpans" s 0 (dex-invoke-interface source "~CharSequence;" "length" "()I")
            (java-field "spans") 0)))))
  (:method "copySpans" "(~Spanned;II~SpanSet;I)V" (s start end into offset) (:static)
    (java-for-each (o "[~Object;" (dex-invoke-interface s "~Spanned;" "getSpans" "(II~Class;)[~Object;" start
                                    end (dex-const-class "~Object;")))
      (when (dex-if-nez (dex-instance-of o "~NoCopySpan;")) (return-from continue))
      (let ((st (dex-add-int
                  (dex-sub-int
                    (dex-invoke-static "~Math;" "max" "(II)I"
                      (dex-invoke-interface s "~Spanned;" "getSpanStart" "(~Object;)I" o) start) start) offset)))
        (let ((en (dex-add-int
                    (dex-sub-int
                      (dex-invoke-static "~Math;" "min" "(II)I"
                        (dex-invoke-interface s "~Spanned;" "getSpanEnd" "(~Object;)I" o) end) start) offset)))
          (dex-invoke-virtual (dex-iget-object into "~SpanSet;" "spans" "~ArrayList;") "~ArrayList;" "add"
            "(~Object;)Z" o)
          (dex-invoke-virtual (dex-iget-object into "~SpanSet;" "ranges" "~ArrayList;") "~ArrayList;" "add"
            "(~Object;)Z" (java-array "[I" st en (dex-invoke-interface s "~Spanned;" "getSpanFlags"
                                                   "(~Object;)I" o)))))))
  (:method "valueOf" "(~CharSequence;)~SpannedString;" (source) (:public :static)
    :form
    (let ((s 0))
      (block method
        (java-return (if (java-instance s :self source) s (java-new :self "(~CharSequence;)V" source))))))
  (:delegate "length" "()I" () "text")
  (:delegate "charAt" "(I)C" (i) "text")
  (:method "subSequence" "(II)~CharSequence;" (start end) (:public)
    (let ((b (java-new "~SpannableStringBuilder;" "(~CharSequence;II)V" this start end)))
      (java-return (java-new :self "(~CharSequence;)V" b))))
  (:get "toString" "text")
  (:delegate "getChars" "(II[CI)V" (start end dest off) "text")
  (:method "getSpans" "(II~Class;)[~Object;" (start end type) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "get" "(II~Class;)[~Object;" start end
                   type)))
  (:method "getSpanStart" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "start" "(~Object;)I" tag)))
  (:method "getSpanEnd" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "end" "(~Object;)I" tag)))
  (:method "getSpanFlags" "(~Object;)I" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "flags" "(~Object;)I" tag)))
  (:method "nextSpanTransition" "(II~Class;)I" (start limit type) (:public)
    (java-return (dex-invoke-virtual (java-field "spans") "~SpanSet;" "nextTransition" "(II~Class;)I" start
                   limit type)))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((s 0))
      (block method
        (java-return (b2i (and
                            (java-instance s "~Spanned;" o)
                            (dex-if-nez (dex-invoke-virtual
                                          (dex-invoke-interface s "~Spanned;" "toString" "()~String;")
                                          "~String;" "equals" "(~Object;)Z" (java-field "text")))))))))
  (:delegate "hashCode" "()I" () "text"))
(java-class "~StaticLayout;"
  (:super "~Layout;" :access (:public) :source t)
  (:method "<init>" "(~CharSequence;~TextPaint;I~Layout$Alignment;FFZ)V"
      (source paint width align spacingmult spacingadd includepad) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~CharSequence;II~TextPaint;I~Layout$Alignment;FFZ)V" source 0
      (dex-invoke-interface source "~CharSequence;" "length" "()I") paint width align spacingmult spacingadd
      includepad))
  (:method "<init>" "(~CharSequence;II~TextPaint;I~Layout$Alignment;FFZ)V"
      (source bufstart bufend paint outerwidth align spacingmult spacingadd includepad) (:public :constructor)
    (dex-invoke-direct this :self "<init>"
      "(~CharSequence;II~TextPaint;I~Layout$Alignment;FFZ~TextUtils$TruncateAt;I)V" source bufstart bufend
      paint outerwidth align spacingmult spacingadd includepad 0 0))
  (:method "<init>" "(~CharSequence;II~TextPaint;I~Layout$Alignment;FFZ~TextUtils$TruncateAt;I)V"
      (source bufstart bufend paint outerwidth align spacingmult spacingadd includepad ellipsize
        ellipsized-width) (:public :constructor)
    (dex-invoke-direct this "~Layout;" "<init>" "(~CharSequence;~TextPaint;I~Layout$Alignment;FF)V" source
      paint outerwidth align spacingmult spacingadd)
    (dex-invoke-virtual this :self "generate" "(III~TextUtils$TruncateAt;IZ[I[I)V" bufstart bufend
      (if (dex-if-nez ellipsize) 1 0) ellipsize ellipsized-width includepad 0 0))
  (:method "<init>" "(~StaticLayout$Builder;)V" (b) (:private :constructor)
    (dex-invoke-direct this "~Layout;" "<init>" "(~CharSequence;~TextPaint;I~Layout$Alignment;FF)V"
      (dex-iget-object b "~StaticLayout$Builder;" "text" "~CharSequence;")
      (dex-iget-object b "~StaticLayout$Builder;" "paint" "~TextPaint;")
      (dex-iget b "~StaticLayout$Builder;" "width" "I")
      (dex-iget-object b "~StaticLayout$Builder;" "alignment" "~Layout$Alignment;")
      (dex-iget b "~StaticLayout$Builder;" "spacingMult" "F")
      (dex-iget b "~StaticLayout$Builder;" "spacingAdd" "F"))
    (dex-invoke-virtual this :self "generate" "(III~TextUtils$TruncateAt;IZ[I[I)V"
      (dex-iget b "~StaticLayout$Builder;" "start" "I") (dex-iget b "~StaticLayout$Builder;" "end" "I")
      (dex-iget b "~StaticLayout$Builder;" "maxLines" "I")
      (dex-iget-object b "~StaticLayout$Builder;" "ellipsize" "~TextUtils$TruncateAt;")
      (dex-iget b "~StaticLayout$Builder;" "ellipsizedWidth" "I")
      (dex-iget-boolean b "~StaticLayout$Builder;" "includePad" "Z")
      (dex-iget-object b "~StaticLayout$Builder;" "leftIndents" "[I")
      (dex-iget-object b "~StaticLayout$Builder;" "rightIndents" "[I"))))
(java-class "~StaticLayout$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~StaticLayout;")
  (:field "text" "~CharSequence;")
  (:field "start" "I")
  (:field "end" "I")
  (:field "width" "I")
  (:field "maxLines" "I")
  (:field "ellipsizedWidth" "I")
  (:field "paint" "~TextPaint;")
  (:field "alignment" "~Layout$Alignment;")
  (:field "spacingMult" "F")
  (:field "spacingAdd" "F")
  (:field "includePad" "Z")
  (:field "ellipsize" "~TextUtils$TruncateAt;")
  (:field "leftIndents" "[I")
  (:field "rightIndents" "[I")
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "maxLines" (dex-sget "~Integer;" "MAX_VALUE" "I"))
    (java-set-field "alignment" (dex-sget-object "~Layout$Alignment;" "ALIGN_NORMAL" "~Layout$Alignment;"))
    (java-set-field "spacingMult" (dex-int-to-float 1))
    (java-set-field "includePad" 1))
  (:method "obtain" "(~CharSequence;II~TextPaint;I)~StaticLayout$Builder;" (source start end paint width)
      (:public :static)
    (let ((b (java-new :self "()V")))
      (dex-iput-object b :self "text" "~CharSequence;" source)
      (dex-iput b :self "start" "I" start)
      (dex-iput b :self "end" "I" end)
      (dex-iput-object b :self "paint" "~TextPaint;" paint)
      (dex-iput b :self "width" "I" width)
      (dex-iput b :self "ellipsizedWidth" "I" width)
      (java-return b)))
  (:method "setText" "(~CharSequence;)~StaticLayout$Builder;" (source) (:public)
    (java-return (dex-invoke-virtual this :self "setText" "(~CharSequence;II)~StaticLayout$Builder;" source 0
                   (dex-invoke-interface source "~CharSequence;" "length" "()I"))))
  (:method "setText" "(~CharSequence;II)~StaticLayout$Builder;" (source start end) (:public)
    (java-set-field "text" source)
    (java-set-field "start" start)
    (java-set-field "end" end)
    (java-return this))
  (:method "setPaint" "(~TextPaint;)~StaticLayout$Builder;" (paint) (:public)
    (java-set-field "paint" paint)
    (java-return this))
  (:method "setWidth" "(I)~StaticLayout$Builder;" (width) (:public)
    (java-set-field "width" width)
    (java-return this))
  (:method "setAlignment" "(~Layout$Alignment;)~StaticLayout$Builder;" (alignment) (:public)
    (java-set-field "alignment" alignment)
    (java-return this))
  (:method "setTextDirection" "(~TextDirectionHeuristic;)~StaticLayout$Builder;" (text-dir) (:public)
    (java-return this))
  (:method "setLineSpacing" "(FF)~StaticLayout$Builder;" (spacing-add spacing-mult) (:public)
    (java-set-field "spacingAdd" spacing-add)
    (java-set-field "spacingMult" spacing-mult)
    (java-return this))
  (:method "setIncludePad" "(Z)~StaticLayout$Builder;" (include-pad) (:public)
    (java-set-field "includePad" include-pad)
    (java-return this))
  (:method "setUseLineSpacingFromFallbacks" "(Z)~StaticLayout$Builder;" (use-line-spacing-from-fallbacks)
      (:public)
    (java-return this))
  (:method "setEllipsizedWidth" "(I)~StaticLayout$Builder;" (ellipsized-width) (:public)
    (java-set-field "ellipsizedWidth" ellipsized-width)
    (java-return this))
  (:method "setEllipsize" "(~TextUtils$TruncateAt;)~StaticLayout$Builder;" (ellipsize) (:public)
    (java-set-field "ellipsize" ellipsize)
    (java-return this))
  (:method "setMaxLines" "(I)~StaticLayout$Builder;" (max-lines) (:public)
    (java-set-field "maxLines" max-lines)
    (java-return this))
  (:method "setBreakStrategy" "(I)~StaticLayout$Builder;" (break-strategy) (:public) (java-return this))
  (:method "setHyphenationFrequency" "(I)~StaticLayout$Builder;" (hyphenation-frequency) (:public)
    (java-return this))
  (:method "setIndents" "([I[I)~StaticLayout$Builder;" (left-indents right-indents) (:public)
    (java-set-field "leftIndents" left-indents)
    (java-set-field "rightIndents" right-indents)
    (java-return this))
  (:method "setJustificationMode" "(I)~StaticLayout$Builder;" (justification-mode) (:public)
    (java-return this))
  (:method "setLineBreakConfig" "(~LineBreakConfig;)~StaticLayout$Builder;" (line-break-config) (:public)
    (java-return this))
  (:method "setUseBoundsForWidth" "(Z)~StaticLayout$Builder;" (use-bounds-for-width) (:public)
    (java-return this))
  (:method "setShiftDrawingOffsetForStartOverhang" "(Z)~StaticLayout$Builder;" (shift) (:public)
    (java-return this))
  (:method "setMinimumFontMetrics" "(~Paint$FontMetrics;)~StaticLayout$Builder;" (minimum-font-metrics)
      (:public)
    (java-return this))
  (:method "build" "()~StaticLayout;" () (:public)
    (java-return (java-new "~StaticLayout;" "(~StaticLayout$Builder;)V" this))))
(java-class "~TextDirectionHeuristic;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "isRtl" "([CII)Z" (array start count) (:public :abstract))
  (:method "isRtl" "(~CharSequence;II)Z" (cs start count) (:public :abstract)))
(java-class "~TextDirectionHeuristics;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "~TextDirectionHeuristic;" (:public :static :final) "LTR" "RTL" "FIRSTSTRONG_LTR" "FIRSTSTRONG_RTL"
    "ANYRTL_LTR" "LOCALE")
  (:super-init "()V" ())
  (:method "rtl" "(C)Z" (c) (:private :static)
    (let ((d (dex-invoke-static "~Character;" "getDirectionality" "(C)B" c)))
      (java-return (b2i (or
                          (dex-if-eq d (dex-sget-byte "~Character;" "DIRECTIONALITY_RIGHT_TO_LEFT" "B"))
                          (dex-if-eq d (dex-sget-byte "~Character;" "DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC" "B")))))))
  (:method "ltr" "(C)Z" (c) (:private :static)
    (java-return (b2i (dex-if-eq (dex-invoke-static "~Character;" "getDirectionality" "(C)B" c)
                        (dex-sget-byte "~Character;" "DIRECTIONALITY_LEFT_TO_RIGHT" "B")))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "LTR" (java-new "~TextDirectionHeuristics$Heuristic;" "(IZ)V" 0 0))
    (java-sput "RTL" (java-new "~TextDirectionHeuristics$Heuristic;" "(IZ)V" 1 1))
    (java-sput "FIRSTSTRONG_LTR" (java-new "~TextDirectionHeuristics$Heuristic;" "(IZ)V" 3 0))
    (java-sput "FIRSTSTRONG_RTL" (java-new "~TextDirectionHeuristics$Heuristic;" "(IZ)V" 3 1))
    (java-sput "ANYRTL_LTR" (java-new "~TextDirectionHeuristics$Heuristic;" "(IZ)V" 2 0))
    (java-sput "LOCALE" (java-sget "FIRSTSTRONG_LTR"))))
(java-class "~TextDirectionHeuristics$Heuristic;"
  (:super "~Record;" :interfaces ("~TextDirectionHeuristic;") :access (:private :static :final) :source t
    :outer "~TextDirectionHeuristics;")
  (:field "kind" "I" (:private :final))
  (:field "fallback" "Z" (:private :final))
  (:method "<init>" "(IZ)V" (kind fallback) (:private :constructor)
    (dex-invoke-direct this "~Record;" "<init>" "()V")
    (java-set-field "kind" kind)
    (java-set-field "fallback" fallback))
  (:method "isRtl" "([CII)Z" (array start count) (:public)
    (java-return (dex-invoke-virtual this :self "isRtl" "(~CharSequence;II)Z"
                   (java-new "~String;" "([CII)V" array start count) 0 count)))
  (:method "isRtl" "(~CharSequence;II)Z" (cs start count) (:public)
    (block break-1
      (let ((%switch-2 (java-field "kind")))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((2) case-5) (:default case-9))
          case-3
          (java-return 0)
          case-4
          (java-return 1)
          case-5
          (let* ((i start))
            (java-loop ((dex-if-lt i (dex-add-int start count)) (setq i (dex-add-int i 1)))
              (when (dex-if-nez (dex-invoke-static "~TextDirectionHeuristics;" "rtl" "(C)Z"
                                  (dex-invoke-interface cs "~CharSequence;" "charAt" "(I)C" i)))
                (java-return 1))))
          (java-return (java-field "fallback"))
          case-9
          (let* ((i-2 start))
            (java-loop ((dex-if-lt i-2 (dex-add-int start count)) (setq i-2 (dex-add-int i-2 1)))
              (let ((c (dex-invoke-interface cs "~CharSequence;" "charAt" "(I)C" i-2)))
                (when (dex-if-nez (dex-invoke-static "~TextDirectionHeuristics;" "rtl" "(C)Z" c))
                  (java-return 1))
                (when (dex-if-nez (dex-invoke-static "~TextDirectionHeuristics;" "ltr" "(C)Z" c))
                  (java-return 0)))))
          (java-return (java-field "fallback"))))))
  (:get "kind" "kind")
  (:get "fallback" "fallback"))
(java-class "~TextPaint;"
  (:super "~Paint;" :access (:public) :source t)
  (:fields "I" (:public) "bgColor" "baselineShift" "linkColor")
  (:field "drawableState" "[I" (:public))
  (:field "density" "F" (:public))
  (:field "underlineColor" "I" (:public))
  (:field "underlineThickness" "F" (:public))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Paint;" "<init>" "()V")
    (java-set-field "density" (dex-const-float #x3F800000)))
  (:method "<init>" "(I)V" (flags) (:public :constructor)
    (dex-invoke-direct this "~Paint;" "<init>" "(I)V" flags)
    (java-set-field "density" (dex-const-float #x3F800000)))
  (:method "<init>" "(~Paint;)V" (p) (:public :constructor)
    (dex-invoke-direct this "~Paint;" "<init>" "(~Paint;)V" p)
    (java-set-field "density" (dex-const-float #x3F800000)))
  (:method "set" "(~TextPaint;)V" (tp) (:public)
    (dex-invoke-super this "~Paint;" "set" "(~Paint;)V" tp)
    (java-set-field "bgColor" (dex-iget tp :self "bgColor" "I"))
    (java-set-field "baselineShift" (dex-iget tp :self "baselineShift" "I"))
    (java-set-field "linkColor" (dex-iget tp :self "linkColor" "I"))
    (java-set-field "drawableState" (dex-iget-object tp :self "drawableState" "[I"))
    (java-set-field "density" (dex-iget tp :self "density" "F"))
    (java-set-field "underlineColor" (dex-iget tp :self "underlineColor" "I"))
    (java-set-field "underlineThickness" (dex-iget tp :self "underlineThickness" "F")))
  (:method "setUnderlineText" "(IF)V" (color thickness) (:public)
    (java-set-field "underlineColor" color)
    (java-set-field "underlineThickness" thickness)))
(java-class "~TextUtils;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("CAP_MODE_CHARACTERS" 4096) ("CAP_MODE_WORDS" 8192) ("CAP_MODE_SENTENCES" 16384)
    ("SAFE_STRING_FLAG_TRIM" 1) ("SAFE_STRING_FLAG_SINGLE_LINE" 2) ("SAFE_STRING_FLAG_FIRST_LINE" 4))
  (:field "CHAR_SEQUENCE_CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "isEmpty" "(~CharSequence;)Z" (s) (:public :static)
    (java-return (b2i (or
                        (dex-if-eqz s)
                        (dex-if-eqz (dex-invoke-interface s "~CharSequence;" "length" "()I"))))))
  (:method "isGraphic" "(~CharSequence;)Z" (s) (:public :static)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-interface s "~CharSequence;" "length" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (and
                (not (dex-if-nez (dex-invoke-static "~Character;" "isWhitespace" "(C)Z"
                                   (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" i))))
                (not (dex-if-nez (dex-invoke-static "~Character;" "isISOControl" "(C)Z"
                                   (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" i)))))
          (java-return 1))))
    (java-return 0))
  (:method "isDigitsOnly" "(~CharSequence;)Z" (s) (:public :static)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-interface s "~CharSequence;" "length" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (not (dex-if-nez (dex-invoke-static "~Character;" "isDigit" "(C)Z"
                                 (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" i))))
          (java-return 0))))
    (java-return 1))
  (:method "getTrimmedLength" "(~CharSequence;)I" (s) (:public :static)
    (let ((start 0))
      (let ((end (dex-invoke-interface s "~CharSequence;" "length" "()I")))
        (java-loop ((and
                      (dex-if-lt start end)
                      (dex-if-le (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" start) 32)))
          (setq start (dex-add-int start 1)))
        (java-loop ((and
                      (dex-if-gt end start)
                      (dex-if-le (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" (dex-sub-int end 1))
                        32)))
          (setq end (dex-sub-int end 1)))
        (java-return (dex-sub-int end start)))))
  (:method "equals" "(~CharSequence;~CharSequence;)Z" (a b) (:public :static)
    (when (dex-if-eq a b) (java-return 1))
    (when (or
            (or (dex-if-eqz a) (dex-if-eqz b))
            (dex-if-ne (dex-invoke-interface a "~CharSequence;" "length" "()I")
              (dex-invoke-interface b "~CharSequence;" "length" "()I")))
      (java-return 0))
    (when (and (dex-if-nez (dex-instance-of a "~String;")) (dex-if-nez (dex-instance-of b "~String;")))
      (java-return (dex-invoke-interface a "~CharSequence;" "equals" "(~Object;)Z" b)))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-interface a "~CharSequence;" "length" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-ne (dex-invoke-interface a "~CharSequence;" "charAt" "(I)C" i)
                (dex-invoke-interface b "~CharSequence;" "charAt" "(I)C" i))
          (java-return 0))))
    (java-return 1))
  (:method "join" "(~CharSequence;[~Object;)~String;" (delimiter tokens) (:public :static)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-array-length tokens)) (setq i (dex-add-int i 1)))
          (dex-invoke-virtual
            (dex-invoke-virtual b "~StringBuilder;" "append" "(~CharSequence;)~StringBuilder;"
              (if (dex-if-gtz i) delimiter (dex-const-string ""))) "~StringBuilder;" "append"
            "(~Object;)~StringBuilder;" (dex-aget-object tokens i))))
      (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;"))))
  (:method "join" "(~CharSequence;~Iterable;)~String;" (delimiter tokens) (:public :static)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (let ((it (dex-invoke-interface tokens "~Iterable;" "iterator" "()~Iterator;")))
        (java-loop ((dex-if-nez (dex-invoke-interface it "~Iterator;" "hasNext" "()Z")))
          (dex-invoke-virtual b "~StringBuilder;" "append" "(~Object;)~StringBuilder;"
            (dex-invoke-interface it "~Iterator;" "next" "()~Object;"))
          (when (dex-if-nez (dex-invoke-interface it "~Iterator;" "hasNext" "()Z"))
            (dex-invoke-virtual b "~StringBuilder;" "append" "(~CharSequence;)~StringBuilder;" delimiter)))
        (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;")))))
  (:method "split" "(~String;~String;)[~String;" (text expression) (:public :static)
    (java-return (if (dex-if-nez (dex-invoke-virtual text "~String;" "isEmpty" "()Z"))
                   (dex-new-array "[~String;" 0)
                   (dex-invoke-virtual text "~String;" "split" "(~String;I)[~String;" expression -1))))
  (:method "expandTemplate" "(~CharSequence;[~CharSequence;)~CharSequence;" (template values)
      (:public :static :varargs)
    (when (dex-if-gt (dex-array-length values) 9)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "max of 9 values are supported"))))
    (let ((b (java-new "~StringBuilder;" "()V")))
      (let ((t% (dex-invoke-interface template "~CharSequence;" "toString" "()~String;")))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-invoke-virtual t% "~String;" "length" "()I"))
                      (setq i (dex-add-int i 1)))
            (let ((c (dex-invoke-virtual t% "~String;" "charAt" "(I)C" i)))
              (when (or
                      (dex-if-ne c 94)
                      (dex-if-ge (dex-add-int i 1) (dex-invoke-virtual t% "~String;" "length" "()I")))
                (progn
                  (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" c)
                  (return-from continue)))
              (let ((next (dex-invoke-virtual t% "~String;" "charAt" "(I)C" (dex-add-int i 1))))
                (when (dex-if-eq next 94)
                  (progn
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 94)
                    (setq i (dex-add-int i 1))
                    (return-from continue)))
                (when (dex-if-nez (dex-invoke-static "~Character;" "isDigit" "(C)Z" next))
                  (let ((which (dex-sub-int next 49)))
                    (when (or (dex-if-ltz which) (dex-if-ge which (dex-array-length values)))
                      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                                   (java-string "template requests value ^" ("I" (dex-add-int which 1))
                                     "; only " ("I" (dex-array-length values)) " provided"))))
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(~CharSequence;)~StringBuilder;"
                      (dex-aget-object values which))
                    (setq i (dex-add-int i 1))
                    (return-from continue)))
                (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" c)))))
        (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;")))))
  (:method "concat" "([~CharSequence;)~CharSequence;" (text) (:public :static :varargs)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (java-for-each (t% "[~CharSequence;" text)
        (dex-invoke-virtual b "~StringBuilder;" "append" "(~CharSequence;)~StringBuilder;" t%))
      (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;"))))
  (:method "substring" "(~CharSequence;II)~String;" (source start end) (:public :static)
    (java-return (dex-invoke-interface
                   (dex-invoke-interface source "~CharSequence;" "subSequence" "(II)~CharSequence;" start end)
                   "~CharSequence;" "toString" "()~String;")))
  (:method "getChars" "(~CharSequence;II[CI)V" (s start end dest destoff) (:public :static)
    :form
    (let ((str 0) (g 0))
      (block method
        (when (java-instance str "~String;" s)
          (progn
            (dex-invoke-virtual str "~String;" "getChars" "(II[CI)V" start end dest destoff)
            (java-return)))
        (when (java-instance g "~GetChars;" s)
          (progn
            (dex-invoke-interface g "~GetChars;" "getChars" "(II[CI)V" start end dest destoff)
            (java-return)))
        (let* ((i start))
          (java-loop ((dex-if-lt i end) (setq i (dex-add-int i 1)))
            (let* ((%array-3 dest)
                   (%index-4 (let* ((%old-5 destoff) (%new-6 (dex-add-int %old-5 1)))
                               (setq destoff %new-6)
                               %old-5)))
              (dex-aput-char %array-3 %index-4 (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" i))))))))
  (:method "indexOf" "(~CharSequence;C)I" (s ch) (:public :static)
    (java-return (dex-invoke-static :self "indexOf" "(~CharSequence;CI)I" s ch 0)))
  (:method "indexOf" "(~CharSequence;CI)I" (s ch start) (:public :static)
    (let* ((i start))
      (java-loop ((dex-if-lt i (dex-invoke-interface s "~CharSequence;" "length" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-eq (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" i) ch) (java-return i))))
    (java-return -1))
  (:method "indexOf" "(~CharSequence;CII)I" (s ch start end) (:public :static)
    (let* ((i (dex-invoke-static "~Math;" "max" "(II)I" start 0))
           (n (dex-invoke-static "~Math;" "min" "(II)I" end
                (dex-invoke-interface s "~CharSequence;" "length" "()I"))))
      (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
        (when (dex-if-eq (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" i) ch) (java-return i))))
    (java-return -1))
  (:method "lastIndexOf" "(~CharSequence;C)I" (s ch) (:public :static)
    (java-return (dex-invoke-static :self "lastIndexOf" "(~CharSequence;CII)I" s ch 0
                   (dex-sub-int (dex-invoke-interface s "~CharSequence;" "length" "()I") 1))))
  (:method "lastIndexOf" "(~CharSequence;CI)I" (s ch last) (:public :static)
    (java-return (dex-invoke-static :self "lastIndexOf" "(~CharSequence;CII)I" s ch 0 last)))
  (:method "lastIndexOf" "(~CharSequence;CII)I" (s ch start last) (:public :static)
    (when (dex-if-ltz last) (java-return -1))
    (let* ((i (dex-invoke-static "~Math;" "min" "(II)I" last
                (dex-sub-int (dex-invoke-interface s "~CharSequence;" "length" "()I") 1))))
      (java-loop ((dex-if-ge i (dex-invoke-static "~Math;" "max" "(II)I" start 0)) (setq i (dex-sub-int i 1)))
        (when (dex-if-eq (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" i) ch) (java-return i))))
    (java-return -1))
  (:method "indexOf" "(~CharSequence;~CharSequence;)I" (s needle) (:public :static)
    (java-return (dex-invoke-static :self "indexOf" "(~CharSequence;~CharSequence;II)I" s needle 0
                   (dex-invoke-interface s "~CharSequence;" "length" "()I"))))
  (:method "indexOf" "(~CharSequence;~CharSequence;I)I" (s needle start) (:public :static)
    (java-return (dex-invoke-static :self "indexOf" "(~CharSequence;~CharSequence;II)I" s needle start
                   (dex-invoke-interface s "~CharSequence;" "length" "()I"))))
  (:method "indexOf" "(~CharSequence;~CharSequence;II)I" (s needle start end) (:public :static)
    (let ((n (dex-invoke-interface needle "~CharSequence;" "length" "()I")))
      (when (dex-if-eqz n) (java-return start))
      (setq end (dex-invoke-static "~Math;" "min" "(II)I" end
                  (dex-invoke-interface s "~CharSequence;" "length" "()I")))
      (let* ((i (dex-invoke-static "~Math;" "max" "(II)I" start 0)))
        (block break-1
          (loop
            (unless (dex-if-le (dex-add-int i n) end) (return-from break-1))
            (block continue-2
              (progn
                (let* ((k 0))
                  (java-loop ((dex-if-lt k n) (setq k (dex-add-int k 1)))
                    (when (dex-if-ne
                            (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" (dex-add-int i k))
                            (dex-invoke-interface needle "~CharSequence;" "charAt" "(I)C" k))
                      (return-from continue-2))))
                (java-return i)))
            (setq i (dex-add-int i 1)))))
      (java-return -1)))
  (:method "getOffsetAfter" "(~CharSequence;I)I" (text offset) (:public :static)
    :form
    (let ((sp 0))
      (block method
        (let ((len (dex-invoke-interface text "~CharSequence;" "length" "()I")))
          (when (dex-if-ge offset len) (java-return len))
          (setq offset (dex-add-int offset (if (and
                                                 (and
                                                   (dex-if-nez (dex-invoke-static "~Character;"
                                                                 "isHighSurrogate" "(C)Z"
                                                                 (dex-invoke-interface text "~CharSequence;"
                                                                   "charAt" "(I)C" offset)))
                                                   (dex-if-lt (dex-add-int offset 1) len))
                                                 (dex-if-nez (dex-invoke-static "~Character;" "isLowSurrogate"
                                                               "(C)Z" (dex-invoke-interface text
                                                                        "~CharSequence;" "charAt" "(I)C"
                                                                        (dex-add-int offset 1)))))
                                             2
                                             1)))
          (when (java-instance sp "~Spanned;" text)
            (java-for-each (r "[~ReplacementSpan;" (dex-check-cast "[~ReplacementSpan;"
                                                     (dex-invoke-interface sp "~Spanned;" "getSpans"
                                                       "(II~Class;)[~Object;" offset offset
                                                       (dex-const-class "~ReplacementSpan;"))))
              (let ((a (dex-invoke-interface sp "~Spanned;" "getSpanStart" "(~Object;)I" r)))
                (let ((b (dex-invoke-interface sp "~Spanned;" "getSpanEnd" "(~Object;)I" r)))
                  (when (and (dex-if-lt a offset) (dex-if-gt b offset)) (setq offset b))))))
          (java-return offset)))))
  (:method "getOffsetBefore" "(~CharSequence;I)I" (text offset) (:public :static)
    :form
    (let ((sp 0))
      (block method
        (when (dex-if-lez offset) (java-return 0))
        (when (dex-if-eq offset 1) (java-return 0))
        (setq offset (dex-sub-int offset (if (and
                                               (dex-if-nez (dex-invoke-static "~Character;" "isLowSurrogate"
                                                             "(C)Z" (dex-invoke-interface text
                                                                      "~CharSequence;" "charAt" "(I)C"
                                                                      (dex-sub-int offset 1))))
                                               (dex-if-nez (dex-invoke-static "~Character;" "isHighSurrogate"
                                                             "(C)Z" (dex-invoke-interface text
                                                                      "~CharSequence;" "charAt" "(I)C"
                                                                      (dex-sub-int offset 2)))))
                                           2
                                           1)))
        (when (java-instance sp "~Spanned;" text)
          (java-for-each (r "[~ReplacementSpan;" (dex-check-cast "[~ReplacementSpan;"
                                                   (dex-invoke-interface sp "~Spanned;" "getSpans"
                                                     "(II~Class;)[~Object;" offset offset
                                                     (dex-const-class "~ReplacementSpan;"))))
            (let ((a (dex-invoke-interface sp "~Spanned;" "getSpanStart" "(~Object;)I" r)))
              (let ((b (dex-invoke-interface sp "~Spanned;" "getSpanEnd" "(~Object;)I" r)))
                (when (and (dex-if-lt a offset) (dex-if-gt b offset)) (setq offset a))))))
        (java-return offset))))
  (:method "stringOrSpannedString" "(~CharSequence;)~CharSequence;" (source) (:public :static)
    (when (dex-if-eqz source) (java-return 0))
    (when (dex-if-nez (dex-instance-of source "~SpannedString;")) (java-return source))
    (when (dex-if-nez (dex-instance-of source "~Spanned;"))
      (java-return (java-new "~SpannedString;" "(~CharSequence;)V" source)))
    (java-return (dex-invoke-interface source "~CharSequence;" "toString" "()~String;")))
  (:method "htmlEncode" "(~String;)~String;" (s) (:public :static)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (java-for-each (c "[C" (dex-invoke-virtual s "~String;" "toCharArray" "()[C"))
        (block break-3
          (let ((%switch-4 c))
            (tagbody
              (dex-sparse-switch %switch-4 ((60) case-5) ((62) case-6) ((38) case-7) ((39) case-8)
                ((34) case-9) (:default case-10))
              case-5
              (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-const-string "&lt;"))
              (return-from break-3)
              case-6
              (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-const-string "&gt;"))
              (return-from break-3)
              case-7
              (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-const-string "&amp;"))
              (return-from break-3)
              case-8
              (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-const-string "&#39;"))
              (return-from break-3)
              case-9
              (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-const-string "&quot;"))
              (return-from break-3)
              case-10
              (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" c)
              (return-from break-3)))))
      (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;"))))
  (:method "getLayoutDirectionFromLocale" "(~Locale;)I" (locale) (:public :static)
    (when (dex-if-eqz locale) (java-return 0))
    (let ((d (dex-invoke-static "~Character;" "getDirectionality" "(I)B"
               (dex-invoke-static "~Character;" "codePointAt" "(~CharSequence;I)I"
                 (java-string
                   ("~String;" (dex-invoke-virtual locale "~Locale;" "getDisplayName" "(~Locale;)~String;"
                                 locale)) " ") 0))))
      (let ((lang (dex-invoke-virtual locale "~Locale;" "getLanguage" "()~String;")))
        (java-return (if (or
                           (or
                             (or
                               (or
                                 (or
                                   (dex-if-nez (dex-invoke-virtual lang "~String;" "equals" "(~Object;)Z"
                                                 (dex-const-string "ar")))
                                   (dex-if-nez (dex-invoke-virtual lang "~String;" "equals" "(~Object;)Z"
                                                 (dex-const-string "fa"))))
                                 (dex-if-nez (dex-invoke-virtual lang "~String;" "equals" "(~Object;)Z"
                                               (dex-const-string "he"))))
                               (dex-if-nez (dex-invoke-virtual lang "~String;" "equals" "(~Object;)Z"
                                             (dex-const-string "iw"))))
                             (dex-if-nez (dex-invoke-virtual lang "~String;" "equals" "(~Object;)Z"
                                           (dex-const-string "ur"))))
                           (dex-if-eq d (dex-sget-byte "~Character;" "DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC" "B")))
                       1
                       0)))))
  (:method "ellipsize" "(~CharSequence;~TextPaint;F~TextUtils$TruncateAt;)~CharSequence;" (text p avail where)
      (:public :static)
    (java-return (dex-invoke-static :self "ellipsize"
                   "(~CharSequence;~TextPaint;F~TextUtils$TruncateAt;Z~TextUtils$EllipsizeCallback;)~CharSequence;"
                   text p avail where 0 0)))
  (:method "ellipsize"
      "(~CharSequence;~TextPaint;F~TextUtils$TruncateAt;Z~TextUtils$EllipsizeCallback;)~CharSequence;"
      (text paint avail where preserve-length callback) (:public :static)
    (when (dex-if-lez (dex-cmpg-float
                        (dex-invoke-virtual paint "~TextPaint;" "measureText" "(~CharSequence;II)F" text 0
                          (dex-invoke-interface text "~CharSequence;" "length" "()I")) avail))
      (java-return text))
    (let ((e (dex-const-string (dex-utf16 8230))))
      (let ((end (dex-invoke-interface text "~CharSequence;" "length" "()I")))
        (java-loop ((and
                      (dex-if-gtz end)
                      (dex-if-gtz (dex-cmpl-float
                                    (dex-add-float
                                      (dex-invoke-virtual paint "~TextPaint;" "measureText"
                                        "(~CharSequence;II)F" text 0 end)
                                      (dex-invoke-virtual paint "~TextPaint;" "measureText" "(~String;)F" e))
                                    avail))))
          (setq end (dex-sub-int end 1)))
        (java-return (java-string
                       ("~CharSequence;" (dex-invoke-interface text "~CharSequence;" "subSequence"
                                           "(II)~CharSequence;" 0 end)) ("~String;" e))))))
  (:method "getCapsMode" "(~CharSequence;II)I" (cs off req-modes) (:public :static) (java-return 0))
  (:method "writeToParcel" "(~CharSequence;~Parcel;I)V" (cs p parcelable-flags) (:public :static)
    (dex-invoke-virtual p "~Parcel;" "writeValue" "(~Object;)V" cs))
  (:method "nullIfEmpty" "(~String;)~String;" (str) (:public :static)
    (java-return (if (dex-if-nez (java-static "isEmpty" str)) 0 str)))
  (:method "emptyIfNull" "(~String;)~String;" (str) (:public :static)
    (java-return (if (dex-if-eqz str) (dex-const-string "") str)))
  (:method "trimToSize" "(~CharSequence;I)~CharSequence;" (text size) (:public :static)
    (java-return (if (or
                       (dex-if-eqz text)
                       (dex-if-le (dex-invoke-interface text "~CharSequence;" "length" "()I") size))
                   text
                   (dex-invoke-interface text "~CharSequence;" "subSequence" "(II)~CharSequence;" 0 size))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CHAR_SEQUENCE_CREATOR" (java-new "~TextUtils$1;" "()V"))))
(java-class "~TextUtils$TruncateAt;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~TextUtils;")
  (:enums "START" "MIDDLE" "END" "MARQUEE" "END_SMALL")
  (:field "$VALUES" "[~TextUtils$TruncateAt;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "START" :self (java-new :self "(~String;I)V" (dex-const-string "START") 0))
    (dex-sput-object :self "MIDDLE" :self (java-new :self "(~String;I)V" (dex-const-string "MIDDLE") 1))
    (dex-sput-object :self "END" :self (java-new :self "(~String;I)V" (dex-const-string "END") 2))
    (dex-sput-object :self "MARQUEE" :self (java-new :self "(~String;I)V" (dex-const-string "MARQUEE") 3))
    (dex-sput-object :self "END_SMALL" :self (java-new :self "(~String;I)V" (dex-const-string "END_SMALL") 4))
    (let ((%values (dex-new-array "[~TextUtils$TruncateAt;" 5)))
      (dex-aput-object %values 0 (dex-sget-object :self "START" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "MIDDLE" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "END" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "MARQUEE" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "END_SMALL" :self))
      (java-sput "$VALUES" %values))))
(java-class "~TextUtils$EllipsizeCallback;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~TextUtils;")
  (:method "ellipsized" "(II)V" (start end) (:public :abstract)))
(java-class "~TextUtils$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~CharSequence;" (p) (:public)
    (java-return (dex-check-cast "~CharSequence;"
                   (dex-invoke-virtual p "~Parcel;" "readValue" "(Ljava/lang/ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~CharSequence;" (size) (:public)
    (java-return (dex-new-array "[~CharSequence;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~CharSequence;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~CharSequence;"))
(java-class "~TextWatcher;"
  (:super "~Object;" :interfaces ("~NoCopySpan;") :access (:public :abstract :interface) :source t)
  (:method "beforeTextChanged" "(~CharSequence;III)V" (s start count after) (:public :abstract))
  (:method "onTextChanged" "(~CharSequence;III)V" (s start before count) (:public :abstract))
  (:method "afterTextChanged" "(~Editable;)V" (s) (:public :abstract)))
(java-class "Landroid/text/format/DateFormat;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "format" "(~CharSequence;~Date;)~CharSequence;" (in-format in-date) (:public :static)
    (java-return (dex-invoke-virtual
                   (java-new "~SimpleDateFormat;" "(~String;)V"
                     (dex-invoke-interface in-format "~CharSequence;" "toString" "()~String;"))
                   "~SimpleDateFormat;" "format" "(~Date;)~String;" in-date)))
  (:method "format" "(~CharSequence;J)~CharSequence;" (in-format in-time-in-millis) (:public :static)
    (java-return (dex-invoke-static :self "format" "(~CharSequence;~Date;)~CharSequence;" in-format
                   (java-new "~Date;" "(J)V" in-time-in-millis))))
  (:method "format" "(~CharSequence;~Calendar;)~CharSequence;" (in-format in-date) (:public :static)
    (java-return (dex-invoke-static :self "format" "(~CharSequence;~Date;)~CharSequence;" in-format
                   (dex-invoke-virtual in-date "~Calendar;" "getTime" "()~Date;"))))
  (:method "is24HourFormat" "(~Context;)Z" (context) (:public :static) (java-return 1))
  (:method "getDateFormat" "(~Context;)~DateFormat;" (context) (:public :static)
    (java-return (dex-invoke-static "~DateFormat;" "getDateInstance" "(I)~DateFormat;"
                   (dex-sget "~DateFormat;" "SHORT" "I"))))
  (:method "getTimeFormat" "(~Context;)~DateFormat;" (context) (:public :static)
    (java-return (dex-invoke-static "~DateFormat;" "getTimeInstance" "(I)~DateFormat;"
                   (dex-sget "~DateFormat;" "SHORT" "I"))))
  (:method "getBestDateTimePattern" "(~Locale;~String;)~String;" (locale skeleton) (:public :static)
    (java-return skeleton)))
(java-class "~DateUtils;"
  (:super "~Object;" :access (:public) :source t)
  (:field "SECOND_IN_MILLIS" "J" (:public :static :final) 1000)
  (:field "MINUTE_IN_MILLIS" "J" (:public :static :final) 60000)
  (:field "HOUR_IN_MILLIS" "J" (:public :static :final) 3600000)
  (:field "DAY_IN_MILLIS" "J" (:public :static :final) 86400000)
  (:field "WEEK_IN_MILLIS" "J" (:public :static :final) 604800000)
  (:super-init "()V" ())
  (:method "isToday" "(J)Z" (when) (:public :static)
    (let ((z (dex-invoke-static "~ZoneId;" "systemDefault" "()~ZoneId;")))
      (java-return (dex-invoke-virtual
                     (dex-invoke-virtual
                       (dex-invoke-virtual (dex-invoke-static "~Instant;" "ofEpochMilli" "(J)~Instant;" when)
                         "~Instant;" "atZone" "(~ZoneId;)~ZonedDateTime;" z) "~ZonedDateTime;" "toLocalDate"
                       "()~LocalDate;") "~LocalDate;" "equals" "(~Object;)Z"
                     (dex-invoke-static "~LocalDate;" "now" "(~ZoneId;)~LocalDate;" z)))))
  (:method "getRelativeTimeSpanString" "(JJJ)~CharSequence;" (time now min-resolution) (:public :static)
    (let ((d (dex-sub-long now time)))
      (let ((a (dex-invoke-static "~Math;" "abs" "(J)J" d)))
        (let ((unit 0))
          (let ((n 0))
            (if (and
                  (dex-if-ltz (dex-cmp-long a (java-sget "MINUTE_IN_MILLIS")))
                  (dex-if-ltz (dex-cmp-long min-resolution (java-sget "MINUTE_IN_MILLIS"))))
              (progn
                (setq n (dex-div-long a (java-sget "SECOND_IN_MILLIS")))
                (setq unit (if (dex-if-eqz (dex-cmp-long n (dex-int-to-long 1)))
                             (dex-const-string "second")
                             (dex-const-string "seconds"))))
              (if (and
                    (dex-if-ltz (dex-cmp-long a (java-sget "HOUR_IN_MILLIS")))
                    (dex-if-ltz (dex-cmp-long min-resolution (java-sget "HOUR_IN_MILLIS"))))
                (progn
                  (setq n (dex-div-long a (java-sget "MINUTE_IN_MILLIS")))
                  (setq unit (if (dex-if-eqz (dex-cmp-long n (dex-int-to-long 1)))
                               (dex-const-string "minute")
                               (dex-const-string "minutes"))))
                (if (and
                      (dex-if-ltz (dex-cmp-long a (java-sget "DAY_IN_MILLIS")))
                      (dex-if-ltz (dex-cmp-long min-resolution (java-sget "DAY_IN_MILLIS"))))
                  (progn
                    (setq n (dex-div-long a (java-sget "HOUR_IN_MILLIS")))
                    (setq unit (if (dex-if-eqz (dex-cmp-long n (dex-int-to-long 1)))
                                 (dex-const-string "hour")
                                 (dex-const-string "hours"))))
                  (if (dex-if-ltz (dex-cmp-long a (java-sget "WEEK_IN_MILLIS")))
                    (progn
                      (setq n (dex-div-long a (java-sget "DAY_IN_MILLIS")))
                      (when (dex-if-eqz (dex-cmp-long n (dex-int-to-long 1)))
                        (java-return (if (dex-if-gez (dex-cmp-long d (dex-int-to-long 0)))
                                       (dex-const-string "Yesterday")
                                       (dex-const-string "Tomorrow"))))
                      (setq unit (dex-const-string "days")))
                    (java-return (dex-invoke-virtual
                                   (dex-invoke-static "~DateFormat;" "getDateInstance" "(I)~DateFormat;"
                                     (dex-sget "~DateFormat;" "MEDIUM" "I")) "~DateFormat;" "format"
                                   "(~Date;)~String;" (java-new "~Date;" "(J)V" time)))))))
            (java-return (if (dex-if-gez (dex-cmp-long d (dex-int-to-long 0)))
                           (java-string ("J" n) " " ("~String;" unit) " ago")
                           (java-string "In " ("J" n) " " ("~String;" unit)))))))))
  (:method "getRelativeTimeSpanString" "(J)~CharSequence;" (start-time) (:public :static)
    (java-return (dex-invoke-static :self "getRelativeTimeSpanString" "(JJJ)~CharSequence;" start-time
                   (dex-invoke-static "~System;" "currentTimeMillis" "()J") (java-sget "MINUTE_IN_MILLIS"))))
  (:method "formatElapsedTime" "(J)~String;" (elapsed-seconds) (:public :static)
    (let ((h (dex-div-long elapsed-seconds (dex-int-to-long 3600))))
      (let ((m (dex-rem-long (dex-div-long elapsed-seconds (dex-int-to-long 60)) (dex-int-to-long 60))))
        (let ((s (dex-rem-long elapsed-seconds (dex-int-to-long 60))))
          (java-return (if (dex-if-gtz (dex-cmp-long h (dex-int-to-long 0)))
                         (dex-invoke-static "~String;" "format" "(~String;[~Object;)~String;"
                           (dex-const-string "%d:%02d:%02d")
                           (java-array "[~Object;" (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" h)
                             (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" m)
                             (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" s)))
                         (dex-invoke-static "~String;" "format" "(~String;[~Object;)~String;"
                           (dex-const-string "%02d:%02d")
                           (java-array "[~Object;" (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" m)
                             (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" s))))))))))
(java-class "~Formatter;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "UNITS" "[~String;" (:private :static :final))
  (:super-init "()V" ())
  (:method "formatFileSize" "(~Context;J)~String;" (context size-bytes) (:public :static)
    (java-return (java-static "format" context size-bytes 0)))
  (:method "formatShortFileSize" "(~Context;J)~String;" (context size-bytes) (:public :static)
    (java-return (java-static "format" context size-bytes 1)))
  (:method "formatIpAddress" "(I)~String;" (ipv4-address) (:public :static)
    (java-return (java-string ("I" (dex-and-int ipv4-address 255)) "."
                   ("I" (dex-and-int (dex-shr-int ipv4-address 8) 255)) "."
                   ("I" (dex-and-int (dex-shr-int ipv4-address 16) 255)) "."
                   ("I" (dex-and-int (dex-ushr-int ipv4-address 24) 255)))))
  (:method "format" "(~Context;JZ)~String;" (context size-bytes shorter) (:private :static)
    (when (dex-if-eqz context) (java-return (dex-const-string "")))
    (let ((negative (b2i (dex-if-ltz (dex-cmp-long size-bytes (dex-int-to-long 0))))))
      (let ((result (if (dex-if-nez negative)
                      (dex-neg-double (dex-long-to-double size-bytes))
                      (dex-long-to-double size-bytes))))
        (let ((unit 0))
          (java-loop ((and
                        (dex-if-gtz (dex-cmpl-double result (dex-int-to-double 900)))
                        (dex-if-lt unit (dex-sub-int (dex-array-length (java-sget "UNITS")) 1))))
            (setq result (dex-div-double result (dex-int-to-double 1000)))
            (setq unit (dex-add-int unit 1)))
          (let ((number 0))
            (if (or (dex-if-eqz unit) (dex-if-gez (dex-cmpl-double result (dex-int-to-double 100))))
              (setq number (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                             (dex-invoke-static "~Locale;" "getDefault" "()~Locale;")
                             (dex-const-string "%.0f")
                             (java-array "[~Object;" (dex-invoke-static "~Double;" "valueOf" "(D)~Double;"
                                                       result))))
              (if (dex-if-ltz (dex-cmpg-double result (dex-int-to-double 1)))
                (setq number (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                               (dex-invoke-static "~Locale;" "getDefault" "()~Locale;")
                               (dex-const-string "%.2f")
                               (java-array "[~Object;" (dex-invoke-static "~Double;" "valueOf" "(D)~Double;"
                                                         result))))
                (if (dex-if-ltz (dex-cmpg-double result (dex-int-to-double 10)))
                  (setq number (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                                 (dex-invoke-static "~Locale;" "getDefault" "()~Locale;")
                                 (if (dex-if-nez shorter) (dex-const-string "%.1f") (dex-const-string "%.2f"))
                                 (java-array "[~Object;" (dex-invoke-static "~Double;" "valueOf" "(D)~Double;"
                                                           result))))
                  (setq number (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                                 (dex-invoke-static "~Locale;" "getDefault" "()~Locale;")
                                 (if (dex-if-nez shorter) (dex-const-string "%.0f") (dex-const-string "%.2f"))
                                 (java-array "[~Object;" (dex-invoke-static "~Double;" "valueOf" "(D)~Double;"
                                                           result)))))))
            (java-return (java-string
                           ("~String;" (if (dex-if-nez negative) (dex-const-string "-") (dex-const-string "")))
                           ("~String;" number) " " ("~String;" (dex-aget-object (java-sget "UNITS") unit)))))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "UNITS" (java-array "[~String;" (dex-const-string "B") (dex-const-string "kB")
                         (dex-const-string "MB") (dex-const-string "GB") (dex-const-string "TB")
                         (dex-const-string "PB")))))
(java-class "~BaseKeyListener;"
  (:super "~MetaKeyKeyListener;" :interfaces ("~KeyListener;") :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "backspace" "(~View;~Editable;I~KeyEvent;)Z" (view content key-code event) (:public)
    (java-return (java-static "delete" content 0)))
  (:method "forwardDelete" "(~View;~Editable;I~KeyEvent;)Z" (view content key-code event) (:public)
    (java-return (java-static "delete" content 1)))
  (:method "delete" "(~Editable;Z)Z" (content forward) (:private :static)
    (let ((a (dex-invoke-static "~Selection;" "getSelectionStart" "(~CharSequence;)I" content)))
      (let ((b (dex-invoke-static "~Selection;" "getSelectionEnd" "(~CharSequence;)I" content)))
        (when (or (dex-if-ltz a) (dex-if-ltz b)) (java-return 0))
        (let ((start (dex-invoke-static "~Math;" "min" "(II)I" a b)))
          (let ((end (dex-invoke-static "~Math;" "max" "(II)I" a b)))
            (when (dex-if-eq start end)
              (progn
                (if (dex-if-nez forward)
                  (setq end (dex-invoke-static "~TextUtils;" "getOffsetAfter" "(~CharSequence;I)I" content
                              start))
                  (setq start (dex-invoke-static "~TextUtils;" "getOffsetBefore" "(~CharSequence;I)I" content
                                start)))
                (when (dex-if-eq start end) (java-return 0))))
            (dex-invoke-interface content "~Editable;" "delete" "(II)~Editable;" start end)
            (java-return 1))))))
  (:method "onKeyDown" "(~View;~Editable;I~KeyEvent;)Z" (view content key-code event) (:public)
    (let ((handled 0))
      (if (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_DEL" "I"))
        (setq handled (java-self "backspace" this view content key-code event))
        (if (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_FORWARD_DEL" "I"))
          (setq handled (java-self "forwardDelete" this view content key-code event))
          (java-return (dex-invoke-super this "~MetaKeyKeyListener;" "onKeyDown"
                         "(~View;~Editable;I~KeyEvent;)Z" view content key-code event))))
      (when (dex-if-nez handled)
        (dex-invoke-static "~MetaKeyKeyListener;" "adjustMetaAfterKeypress" "(~Spannable;)V" content))
      (java-return handled)))
  (:method "onKeyOther" "(~View;~Editable;~KeyEvent;)Z" (view content event) (:public) (java-return 0)))
(java-class "~KeyListener;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "getInputType" "()I" () (:public :abstract))
  (:method "onKeyDown" "(~View;~Editable;I~KeyEvent;)Z" (view text key-code event) (:public :abstract))
  (:method "onKeyUp" "(~View;~Editable;I~KeyEvent;)Z" (view text key-code event) (:public :abstract))
  (:method "onKeyOther" "(~View;~Editable;~KeyEvent;)Z" (view text event) (:public :abstract))
  (:method "clearMetaKeyState" "(~View;~Editable;I)V" (view content states) (:public :abstract)))
(java-class "~LinkMovementMethod;"
  (:super "~Object;" :interfaces ("~MovementMethod;") :access (:public) :source t)
  (:field "INSTANCE" "~LinkMovementMethod;" (:private :static :final))
  (:super-init "()V" ())
  (:method "getInstance" "()~MovementMethod;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))))
(java-class "~MetaKeyKeyListener;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:consts ("META_SHIFT_ON" 1) ("META_ALT_ON" 2) ("META_SYM_ON" 4) ("META_CAP_LOCKED" 256)
    ("META_ALT_LOCKED" 512) ("META_SYM_LOCKED" 1024))
  (:fields "~Object;" (:private :static :final) "CAP" "ALT" "SYM")
  (:field "PRESSED" "I" (:private :static :final) 16777233)
  (:field "RELEASED" "I" (:private :static :final) 33554449)
  (:field "USED" "I" (:private :static :final) 50331665)
  (:field "LOCKED" "I" (:private :static :final) 67108881)
  (:super-init "()V" ())
  (:method "state" "(~CharSequence;~Object;II)I" (text what on locked) (:private :static)
    :form
    (let ((sp 0))
      (block method
        (when (not (java-instance sp "~Spanned;" text)) (java-return 0))
        (let ((flags (dex-invoke-interface sp "~Spanned;" "getSpanFlags" "(~Object;)I" what)))
          (java-return (if (dex-if-eq flags (java-sget "LOCKED")) locked (if (dex-if-nez flags) on 0)))))))
  (:method "getMetaState" "(~CharSequence;)I" (text) (:public :static :final)
    (java-return (dex-or-int
                   (dex-or-int
                     (java-static "state" text (java-sget "CAP") (java-sget "META_SHIFT_ON")
                       (java-sget "META_CAP_LOCKED"))
                     (java-static "state" text (java-sget "ALT") (java-sget "META_ALT_ON")
                       (java-sget "META_ALT_LOCKED")))
                   (java-static "state" text (java-sget "SYM") (java-sget "META_SYM_ON")
                     (java-sget "META_SYM_LOCKED")))))
  (:method "getMetaState" "(~CharSequence;~KeyEvent;)I" (text event) (:public :static :final)
    (let ((meta (dex-invoke-virtual event "~KeyEvent;" "getMetaState" "()I")))
      (java-return (if (dex-if-nez (dex-instance-of text "~Spanned;"))
                     (dex-or-int meta (dex-invoke-static :self "getMetaState" "(~CharSequence;)I" text))
                     meta))))
  (:method "getMetaState" "(~CharSequence;I)I" (text meta) (:public :static :final)
    (block break-1
      (let ((%switch-2 meta))
        (tagbody
          (dex-sparse-switch %switch-2 ((1) case-3) ((2) case-4) ((4) case-5) (:default case-6))
          case-3
          (java-return (java-static "state" text (java-sget "CAP") 1 2))
          case-4
          (java-return (java-static "state" text (java-sget "ALT") 1 2))
          case-5
          (java-return (java-static "state" text (java-sget "SYM") 1 2))
          case-6
          (java-return 0)))))
  (:method "adjustMetaAfterKeypress" "(~Spannable;)V" (content) (:public :static)
    (java-static "adjust" content (java-sget "CAP"))
    (java-static "adjust" content (java-sget "ALT"))
    (java-static "adjust" content (java-sget "SYM")))
  (:method "adjust" "(~Spannable;~Object;)V" (content what) (:private :static)
    (let ((flags (dex-invoke-interface content "~Spannable;" "getSpanFlags" "(~Object;)I" what)))
      (if (dex-if-eq flags (java-sget "PRESSED"))
        (dex-invoke-interface content "~Spannable;" "setSpan" "(~Object;III)V" what 0 0 (java-sget "USED"))
        (when (dex-if-eq flags (java-sget "RELEASED"))
          (dex-invoke-interface content "~Spannable;" "removeSpan" "(~Object;)V" what)))))
  (:method "isMetaTracker" "(~CharSequence;~Object;)Z" (text what) (:public :static)
    (java-return (b2i (or
                        (or (dex-if-eq what (java-sget "CAP")) (dex-if-eq what (java-sget "ALT")))
                        (dex-if-eq what (java-sget "SYM"))))))
  (:method "resetMetaState" "(~Spannable;)V" (text) (:public :static)
    (dex-invoke-interface text "~Spannable;" "removeSpan" "(~Object;)V" (java-sget "CAP"))
    (dex-invoke-interface text "~Spannable;" "removeSpan" "(~Object;)V" (java-sget "ALT"))
    (dex-invoke-interface text "~Spannable;" "removeSpan" "(~Object;)V" (java-sget "SYM")))
  (:method "resetLockedMeta" "(~Spannable;)V" (content) (:protected :static)
    (java-for-each (what "[~Object;" (java-array "[~Object;" (java-sget "CAP") (java-sget "ALT")
                                       (java-sget "SYM")))
      (when (dex-if-eq (dex-invoke-interface content "~Spannable;" "getSpanFlags" "(~Object;)I" what)
              (java-sget "LOCKED"))
        (dex-invoke-interface content "~Spannable;" "removeSpan" "(~Object;)V" what))))
  (:method "tracker" "(I)~Object;" (key-code) (:private :static)
    (when (or
            (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_SHIFT_LEFT" "I"))
            (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_SHIFT_RIGHT" "I")))
      (java-return (java-sget "CAP")))
    (when (or
            (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_ALT_LEFT" "I"))
            (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_ALT_RIGHT" "I")))
      (java-return (java-sget "ALT")))
    (java-return (if (dex-if-eq key-code (dex-sget "~KeyEvent;" "KEYCODE_SYM" "I")) (java-sget "SYM") 0)))
  (:method "onKeyDown" "(~View;~Editable;I~KeyEvent;)Z" (view content key-code event) (:public)
    (let ((what (java-static "tracker" key-code)))
      (when (dex-if-eqz what) (java-return 0))
      (let ((flags (dex-invoke-interface content "~Editable;" "getSpanFlags" "(~Object;)I" what)))
        (if (dex-if-eq flags (java-sget "RELEASED"))
          (dex-invoke-interface content "~Editable;" "setSpan" "(~Object;III)V" what 0 0 (java-sget "LOCKED"))
          (if (dex-if-eq flags (java-sget "LOCKED"))
            (dex-invoke-interface content "~Editable;" "removeSpan" "(~Object;)V" what)
            (when (and (dex-if-ne flags (java-sget "PRESSED")) (dex-if-ne flags (java-sget "USED")))
              (dex-invoke-interface content "~Editable;" "setSpan" "(~Object;III)V" what 0 0
                (java-sget "PRESSED")))))
        (java-return 1))))
  (:method "onKeyUp" "(~View;~Editable;I~KeyEvent;)Z" (view content key-code event) (:public)
    (let ((what (java-static "tracker" key-code)))
      (when (dex-if-eqz what) (java-return 0))
      (let ((flags (dex-invoke-interface content "~Editable;" "getSpanFlags" "(~Object;)I" what)))
        (if (dex-if-eq flags (java-sget "USED"))
          (dex-invoke-interface content "~Editable;" "removeSpan" "(~Object;)V" what)
          (when (dex-if-eq flags (java-sget "PRESSED"))
            (dex-invoke-interface content "~Editable;" "setSpan" "(~Object;III)V" what 0 0
              (java-sget "RELEASED"))))
        (java-return 1))))
  (:method "clearMetaKeyState" "(~View;~Editable;I)V" (view content states) (:public)
    (dex-invoke-static :self "clearMetaKeyState" "(~Editable;I)V" content states))
  (:method "clearMetaKeyState" "(~Editable;I)V" (content states) (:public :static)
    (when (dex-if-nez (dex-and-int states (java-sget "META_SHIFT_ON")))
      (dex-invoke-interface content "~Editable;" "removeSpan" "(~Object;)V" (java-sget "CAP")))
    (when (dex-if-nez (dex-and-int states (java-sget "META_ALT_ON")))
      (dex-invoke-interface content "~Editable;" "removeSpan" "(~Object;)V" (java-sget "ALT")))
    (when (dex-if-nez (dex-and-int states (java-sget "META_SYM_ON")))
      (dex-invoke-interface content "~Editable;" "removeSpan" "(~Object;)V" (java-sget "SYM"))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CAP" (java-new "~NoCopySpan$Concrete;" "()V"))
    (java-sput "ALT" (java-new "~NoCopySpan$Concrete;" "()V"))
    (java-sput "SYM" (java-new "~NoCopySpan$Concrete;" "()V"))))
(java-class "~MovementMethod;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "canSelectArbitrarily" "()Z" () (:public) (java-return 0)))
(java-class "Landroid/text/method/NumberKeyListener;"
  (:super "~BaseKeyListener;" :interfaces ("~InputFilter;") :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "getAcceptedChars" "()[C" () (:protected :abstract))
  (:method "lookup" "(~KeyEvent;~Spannable;)I" (event content) (:protected)
    (java-return (dex-invoke-virtual event "~KeyEvent;" "getMatch" "([CI)C"
                   (java-self "getAcceptedChars" this)
                   (dex-invoke-static "~MetaKeyKeyListener;" "getMetaState" "(~CharSequence;~KeyEvent;)I"
                     content event))))
  (:method "ok" "([CC)Z" (accept c) (:protected :static)
    (java-for-each (a "[C" accept) (when (dex-if-eq a c) (java-return 1)))
    (java-return 0))
  (:method "filter" "(~CharSequence;II~Spanned;II)~CharSequence;" (source start end dest dstart dend)
      (:public)
    (let ((accept (java-self "getAcceptedChars" this)))
      (let ((i start))
        (java-loop ((and
                      (dex-if-lt i end)
                      (dex-if-nez (java-static "ok" accept (dex-invoke-interface source "~CharSequence;"
                                                             "charAt" "(I)C" i)))))
          (setq i (dex-add-int i 1)))
        (when (dex-if-eq i end) (java-return 0))
        (when (dex-if-eq (dex-sub-int end start) 1) (java-return (dex-const-string "")))
        (let ((filtered (java-new "~SpannableStringBuilder;" "(~CharSequence;II)V" source start end)))
          (let* ((k (dex-sub-int (dex-sub-int end start) 1)))
            (java-loop ((dex-if-ge k (dex-sub-int i start)) (setq k (dex-sub-int k 1)))
              (when (not (dex-if-nez (java-static "ok" accept (dex-invoke-interface source "~CharSequence;"
                                                                "charAt" "(I)C" (dex-add-int start k)))))
                (dex-invoke-virtual filtered "~SpannableStringBuilder;" "delete"
                  "(II)~SpannableStringBuilder;" k (dex-add-int k 1)))))
          (java-return filtered)))))
  (:method "onKeyDown" "(~View;~Editable;I~KeyEvent;)Z" (view content key-code event) (:public)
    (let ((a (dex-invoke-static "~Selection;" "getSelectionStart" "(~CharSequence;)I" content)))
      (let ((b (dex-invoke-static "~Selection;" "getSelectionEnd" "(~CharSequence;)I" content)))
        (let ((start (dex-invoke-static "~Math;" "max" "(II)I" 0
                       (dex-invoke-static "~Math;" "min" "(II)I" a b))))
          (let ((end (dex-invoke-static "~Math;" "max" "(II)I" 0
                       (dex-invoke-static "~Math;" "max" "(II)I" a b))))
            (let ((c (if (dex-if-nez event) (java-self "lookup" this event content) 0)))
              (when (and
                      (dex-if-nez c)
                      (dex-if-nez (java-static "ok" (java-self "getAcceptedChars" this) (dex-int-to-char c))))
                (progn
                  (dex-invoke-interface content "~Editable;" "replace" "(II~CharSequence;)~Editable;" start
                    end (dex-invoke-static "~String;" "valueOf" "(C)~String;" (dex-int-to-char c)))
                  (dex-invoke-static "~MetaKeyKeyListener;" "adjustMetaAfterKeypress" "(~Spannable;)V" content)
                  (java-return 1)))
              (java-return (dex-invoke-super this "~BaseKeyListener;" "onKeyDown"
                             "(~View;~Editable;I~KeyEvent;)Z" view content key-code event)))))))))
(java-class "~PasswordTransformationMethod;"
  (:super "~Object;" :interfaces ("~TransformationMethod;" "~TextWatcher;") :access (:public) :source t)
  (:field "DOT" "C" (:private :static :final) 8226)
  (:field "instance" "~PasswordTransformationMethod;" (:private :static))
  (:super-init "()V" ())
  (:method "getInstance" "()~PasswordTransformationMethod;" () (:public :static)
    (when (dex-if-eqz (dex-sget-object :self "instance" :self))
      (dex-sput-object :self "instance" :self (java-new :self "()V")))
    (java-return (dex-sget-object :self "instance" :self)))
  (:method "getTransformation" "(~CharSequence;~View;)~CharSequence;" (source view) (:public)
    (java-return (java-new "~PasswordTransformationMethod$Dots;" "(~CharSequence;)V" source)))
  (:method "onFocusChanged" "(~View;~CharSequence;ZI~Rect;)V"
      (view source-text focused direction previously-focused-rect) (:public))
  (:method "beforeTextChanged" "(~CharSequence;III)V" (s start count after) (:public))
  (:method "onTextChanged" "(~CharSequence;III)V" (s start before count) (:public))
  (:method "afterTextChanged" "(~Editable;)V" (s) (:public)))
(java-class "~PasswordTransformationMethod$Dots;"
  (:super "~Object;" :interfaces ("~CharSequence;" "~GetChars;") :access (:private :static :final) :source t
    :outer "~PasswordTransformationMethod;")
  (:field "source" "~CharSequence;" (:private :final))
  (:method "<init>" "(~CharSequence;)V" (source) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "source" source))
  (:delegate-i "length" "()I" () "source")
  (:method "charAt" "(I)C" (i) (:public)
    (dex-invoke-interface (java-field "source") "~CharSequence;" "charAt" "(I)C" i)
    (java-return (dex-sget-char "~PasswordTransformationMethod;" "DOT" "C")))
  (:method "subSequence" "(II)~CharSequence;" (start end) (:public)
    (java-return (dex-invoke-virtual
                   (dex-invoke-static "~String;" "valueOf" "(C)~String;"
                     (dex-sget-char "~PasswordTransformationMethod;" "DOT" "C")) "~String;" "repeat"
                   "(I)~String;" (dex-invoke-static "~Math;" "max" "(II)I" 0 (dex-sub-int end start)))))
  (:method "toString" "()~String;" () (:public)
    (java-return (dex-invoke-interface (java-self "subSequence" this 0 (java-self "length" this))
                   "~CharSequence;" "toString" "()~String;")))
  (:method "getChars" "(II[CI)V" (start end dest off) (:public)
    (dex-invoke-static "~Arrays;" "fill" "([CIIC)V" dest off (dex-sub-int (dex-add-int off end) start)
      (dex-sget-char "~PasswordTransformationMethod;" "DOT" "C"))))
(java-class "~ReplacementTransformationMethod;"
  (:super "~Object;" :interfaces ("~TransformationMethod;") :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "getOriginal" "()[C" () (:protected :abstract))
  (:method "getReplacement" "()[C" () (:protected :abstract))
  (:method "getTransformation" "(~CharSequence;~View;)~CharSequence;" (source v) (:public)
    (let ((original (java-self "getOriginal" this)))
      (let ((replacement (java-self "getReplacement" this)))
        (let ((chars (dex-invoke-virtual
                       (dex-invoke-interface source "~CharSequence;" "toString" "()~String;") "~String;"
                       "toCharArray" "()[C")))
          (let ((changed 0))
            (let* ((i 0))
              (java-loop ((dex-if-lt i (dex-array-length chars)) (setq i (dex-add-int i 1)))
                (let* ((k 0))
                  (java-loop ((dex-if-lt k (dex-array-length original)) (setq k (dex-add-int k 1)))
                    (when (dex-if-eq (dex-aget-char chars i) (dex-aget-char original k))
                      (progn
                        (let* ((%array-5 chars) (%index-6 i))
                          (dex-aput-char %array-5 %index-6 (dex-aget-char replacement k)))
                        (setq changed 1)
                        (return-from break)))))))
            (when (not (dex-if-nez changed)) (java-return source))
            (when (not (dex-if-nez (dex-instance-of source "~Spanned;")))
              (java-return (java-new "~String;" "([C)V" chars)))
            (let ((out (java-new "~SpannableStringBuilder;" "(~CharSequence;)V" source)))
              (let* ((i-2 0))
                (java-loop ((dex-if-lt i-2 (dex-array-length chars)) (setq i-2 (dex-add-int i-2 1)))
                  (when (dex-if-ne (dex-aget-char chars i-2)
                          (dex-invoke-interface source "~CharSequence;" "charAt" "(I)C" i-2))
                    (dex-invoke-virtual out "~SpannableStringBuilder;" "replace"
                      "(II~CharSequence;)~SpannableStringBuilder;" i-2 (dex-add-int i-2 1)
                      (dex-invoke-static "~String;" "valueOf" "(C)~String;" (dex-aget-char chars i-2))))))
              (java-return out)))))))
  (:method "onFocusChanged" "(~View;~CharSequence;ZI~Rect;)V"
      (view source-text focused direction previously-focused-rect) (:public)))
(java-class "~SingleLineTransformationMethod;"
  (:super "~ReplacementTransformationMethod;" :access (:public) :source t)
  (:fields "[C" (:private :static :final) "ORIGINAL" "REPLACEMENT")
  (:field "instance" "~SingleLineTransformationMethod;" (:private :static))
  (:super-init "()V" ())
  (:method "getInstance" "()~SingleLineTransformationMethod;" () (:public :static)
    (when (dex-if-eqz (dex-sget-object :self "instance" :self))
      (dex-sput-object :self "instance" :self (java-new :self "()V")))
    (java-return (dex-sget-object :self "instance" :self)))
  (:method "getOriginal" "()[C" () (:protected) (java-return (java-sget "ORIGINAL")))
  (:method "getReplacement" "()[C" () (:protected) (java-return (java-sget "REPLACEMENT")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "ORIGINAL" (java-array "[C" 10 13))
    (java-sput "REPLACEMENT" (java-array "[C" 32 65279))))
(java-class "~TransformationMethod;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "getTransformation" "(~CharSequence;~View;)~CharSequence;" (source view) (:public :abstract))
  (:method "onFocusChanged" "(~View;~CharSequence;ZI~Rect;)V"
      (view source-text focused direction previously-focused-rect) (:public :abstract)))
(java-class "Landroid/text/style/AbsoluteSizeSpan;"
  (:super "~MetricAffectingSpan;" :access (:public) :source t)
  (:field "size" "I" (:private :final))
  (:field "dip" "Z" (:private :final))
  (:method "<init>" "(I)V" (size) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(IZ)V" size 0))
  (:method "<init>" "(IZ)V" (size dip) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "size" size)
    (java-set-field "dip" dip))
  (:get "getSize" "size")
  (:get "getDip" "dip")
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public) (java-self "updateMeasureState" this ds))
  (:method "updateMeasureState" "(~TextPaint;)V" (ds) (:public)
    (dex-invoke-virtual ds "~TextPaint;" "setTextSize" "(F)V"
      (if (dex-if-nez (java-field "dip"))
        (dex-mul-float (dex-int-to-float (java-field "size")) (dex-iget ds "~TextPaint;" "density" "F"))
        (dex-int-to-float (java-field "size"))))))
(java-class "Landroid/text/style/BackgroundColorSpan;"
  (:super "~CharacterStyle;" :interfaces ("~UpdateAppearance;") :access (:public) :source t)
  (:field "color" "I" (:private :final))
  (:method "<init>" "(I)V" (color) (:public :constructor)
    (dex-invoke-direct this "~CharacterStyle;" "<init>" "()V")
    (java-set-field "color" color))
  (:get "getBackgroundColor" "color")
  (:method "updateDrawState" "(~TextPaint;)V" (tp) (:public)
    (dex-iput tp "~TextPaint;" "bgColor" "I" (java-field "color"))))
(java-class "~CharacterStyle;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "updateDrawState" "(~TextPaint;)V" (tp) (:public :abstract))
  (:method "wrap" "(~CharacterStyle;)~CharacterStyle;" (cs) (:public :static) (java-return cs))
  (:method "getUnderlying" "()~CharacterStyle;" () (:public) (java-return this)))
(java-class "~ClickableSpan;"
  (:super "~CharacterStyle;" :interfaces ("~UpdateAppearance;") :access (:public :abstract) :source t)
  (:field "nextId" "I" (:private :static))
  (:field "id" "I" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~CharacterStyle;" "<init>" "()V")
    (java-set-field "id" (let* ((%old-1 (java-sget "nextId")) (%new-2 (dex-add-int %old-1 1)))
                           (java-sput "nextId" %new-2)
                           %old-1)))
  (:method "onClick" "(~View;)V" (widget) (:public :abstract))
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public)
    (dex-invoke-virtual ds "~TextPaint;" "setColor" "(I)V" (dex-iget ds "~TextPaint;" "linkColor" "I"))
    (dex-invoke-virtual ds "~TextPaint;" "setUnderlineText" "(Z)V" 1))
  (:get "getId" "id"))
(java-class "~DynamicDrawableSpan;"
  (:super "~ReplacementSpan;" :access (:public :abstract) :source t)
  (:consts ("ALIGN_BOTTOM" 0) ("ALIGN_BASELINE" 1) ("ALIGN_CENTER" 2))
  (:field "mVerticalAlignment" "I" (:protected :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~ReplacementSpan;" "<init>" "()V")
    (java-set-field "mVerticalAlignment" (java-sget "ALIGN_BOTTOM")))
  (:method "<init>" "(I)V" (vertical-alignment) (:protected :constructor)
    (dex-invoke-direct this "~ReplacementSpan;" "<init>" "()V")
    (java-set-field "mVerticalAlignment" vertical-alignment))
  (:get "getVerticalAlignment" "mVerticalAlignment")
  (:method "getDrawable" "()~Drawable;" () (:public :abstract))
  (:method "getSize" "(~Paint;~CharSequence;II~Paint$FontMetricsInt;)I" (paint text start end fm) (:public)
    (let ((rect (dex-invoke-virtual (java-self "getDrawable" this) "~Drawable;" "getBounds" "()~Rect;")))
      (when (dex-if-nez fm)
        (progn
          (dex-iput fm "~Paint$FontMetricsInt;" "ascent" "I"
            (dex-neg-int (dex-iget rect "~Rect;" "bottom" "I")))
          (dex-iput fm "~Paint$FontMetricsInt;" "descent" "I" 0)
          (dex-iput fm "~Paint$FontMetricsInt;" "top" "I" (dex-iget fm "~Paint$FontMetricsInt;" "ascent" "I"))
          (dex-iput fm "~Paint$FontMetricsInt;" "bottom" "I" 0)))
      (java-return (dex-iget rect "~Rect;" "right" "I"))))
  (:method "draw" "(~Canvas;~CharSequence;IIFIII~Paint;)V" (canvas text start end x top y bottom paint)
      (:public)
    (let ((b (java-self "getDrawable" this)))
      (let ((h (dex-invoke-virtual (dex-invoke-virtual b "~Drawable;" "getBounds" "()~Rect;") "~Rect;"
                 "height" "()I")))
        (let ((trans-y (dex-sub-int bottom (dex-iget
                                             (dex-invoke-virtual b "~Drawable;" "getBounds" "()~Rect;")
                                             "~Rect;" "bottom" "I"))))
          (if (dex-if-eq (java-field "mVerticalAlignment") (java-sget "ALIGN_BASELINE"))
            (setq trans-y (dex-sub-int trans-y (dex-iget
                                                 (dex-invoke-virtual paint "~Paint;" "getFontMetricsInt"
                                                   "()~Paint$FontMetricsInt;") "~Paint$FontMetricsInt;"
                                                 "descent" "I")))
            (when (dex-if-eq (java-field "mVerticalAlignment") (java-sget "ALIGN_CENTER"))
              (setq trans-y (dex-sub-int (dex-add-int top (dex-div-int (dex-sub-int bottom top) 2))
                              (dex-div-int h 2)))))
          (let ((save (dex-invoke-virtual canvas "~Canvas;" "save" "()I")))
            (dex-invoke-virtual canvas "~Canvas;" "translate" "(FF)V" x (dex-int-to-float trans-y))
            (dex-invoke-virtual b "~Drawable;" "draw" "(~Canvas;)V" canvas)
            (dex-invoke-virtual canvas "~Canvas;" "restoreToCount" "(I)V" save)))))))
(java-class "~ForegroundColorSpan;"
  (:super "~CharacterStyle;" :interfaces ("~UpdateAppearance;") :access (:public) :source t)
  (:field "color" "I" (:private :final))
  (:method "<init>" "(I)V" (color) (:public :constructor)
    (dex-invoke-direct this "~CharacterStyle;" "<init>" "()V")
    (java-set-field "color" color))
  (:get "getForegroundColor" "color")
  (:method "updateDrawState" "(~TextPaint;)V" (tp) (:public)
    (dex-invoke-virtual tp "~TextPaint;" "setColor" "(I)V" (java-field "color"))))
(java-class "~ImageSpan;"
  (:super "~DynamicDrawableSpan;" :access (:public) :source t)
  (:field "drawable" "~Drawable;" (:private :final))
  (:field "source" "~String;" (:private :final))
  (:method "<init>" "(~Drawable;)V" (drawable) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Drawable;I)V" drawable
      (dex-sget "~DynamicDrawableSpan;" "ALIGN_BOTTOM" "I")))
  (:method "<init>" "(~Drawable;I)V" (drawable vertical-alignment) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Drawable;~String;I)V" drawable 0 vertical-alignment))
  (:method "<init>" "(~Drawable;~String;)V" (drawable source) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Drawable;~String;I)V" drawable source
      (dex-sget "~DynamicDrawableSpan;" "ALIGN_BOTTOM" "I")))
  (:method "<init>" "(~Drawable;~String;I)V" (drawable source vertical-alignment) (:public :constructor)
    (dex-invoke-direct this "~DynamicDrawableSpan;" "<init>" "(I)V" vertical-alignment)
    (java-set-field "drawable" drawable)
    (java-set-field "source" source))
  (:method "<init>" "(~Context;~Bitmap;)V" (context bitmap) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~Bitmap;I)V" context bitmap
      (dex-sget "~DynamicDrawableSpan;" "ALIGN_BOTTOM" "I")))
  (:method "<init>" "(~Context;~Bitmap;I)V" (context bitmap vertical-alignment) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Drawable;I)V" (java-static "bitmapDrawable" context bitmap)
      vertical-alignment))
  (:method "bitmapDrawable" "(~Context;~Bitmap;)~Drawable;" (context bitmap) (:private :static)
    (let ((d (java-new "~BitmapDrawable;" "(~Resources;~Bitmap;)V"
               (if (dex-if-nez context)
                 (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
                 0) bitmap)))
      (dex-invoke-virtual d "~BitmapDrawable;" "setBounds" "(IIII)V" 0 0
        (dex-invoke-static "~Math;" "max" "(II)I" 0
          (dex-invoke-virtual d "~BitmapDrawable;" "getIntrinsicWidth" "()I"))
        (dex-invoke-static "~Math;" "max" "(II)I" 0
          (dex-invoke-virtual d "~BitmapDrawable;" "getIntrinsicHeight" "()I")))
      (java-return d)))
  (:get "getDrawable" "drawable")
  (:get "getSource" "source"))
(java-class "~LeadingMarginSpan;"
  (:super "~Object;" :interfaces ("~ParagraphStyle;") :access (:public :abstract :interface) :source t)
  (:method "getLeadingMargin" "(Z)I" (first) (:public :abstract))
  (:method "drawLeadingMargin" "(~Canvas;~Paint;IIIII~CharSequence;IIZ~Layout;)V"
      (c p x dir top baseline bottom text start end first layout) (:public :abstract)))
(java-class "Landroid/text/style/LeadingMarginSpan$LeadingMarginSpan2;"
  (:super "~Object;" :interfaces ("~LeadingMarginSpan;" "~WrapTogetherSpan;")
    :access (:public :static :abstract :interface) :source t :outer "~LeadingMarginSpan;")
  (:method "getLeadingMarginLineCount" "()I" () (:public :abstract)))
(java-class "Landroid/text/style/LeadingMarginSpan$Standard;"
  (:super "~Object;" :interfaces ("~LeadingMarginSpan;") :access (:public :static) :source t
    :outer "~LeadingMarginSpan;")
  (:fields "I" (:private :final) "first" "rest")
  (:method "<init>" "(II)V" (first rest) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "first" first)
    (java-set-field "rest" rest))
  (:method "<init>" "(I)V" (every) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(II)V" every every))
  (:method "getLeadingMargin" "(Z)I" (first) (:public)
    (java-return (if (dex-if-nez first) (java-field "first") (java-field "rest"))))
  (:method "drawLeadingMargin" "(~Canvas;~Paint;IIIII~CharSequence;IIZ~Layout;)V"
      (c p x dir top baseline bottom text start end first layout) (:public)))
(java-class "~LineHeightSpan;"
  (:super "~Object;" :interfaces ("~ParagraphStyle;" "~WrapTogetherSpan;")
    :access (:public :abstract :interface) :source t)
  (:method "chooseHeight" "(~CharSequence;IIII~Paint$FontMetricsInt;)V"
      (text start end spanstartv line-height fm) (:public :abstract)))
(java-class "~LineHeightSpan$WithDensity;"
  (:super "~Object;" :interfaces ("~LineHeightSpan;") :access (:public :static :abstract :interface) :source t
    :outer "~LineHeightSpan;")
  (:method "chooseHeight" "(~CharSequence;IIII~Paint$FontMetricsInt;~TextPaint;)V"
      (text start end spanstartv line-height fm paint) (:public :abstract)))
(java-class "Landroid/text/style/LineHeightSpan$Standard;"
  (:super "~Object;" :interfaces ("~LineHeightSpan;") :access (:public :static) :source t
    :outer "~LineHeightSpan;")
  (:field "height" "I" (:private :final))
  (:method "<init>" "(I)V" (height) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "height" height))
  (:get "getHeight" "height")
  (:method "chooseHeight" "(~CharSequence;IIII~Paint$FontMetricsInt;)V"
      (text start end spanstartv line-height fm) (:public)
    (let ((original (dex-sub-int (dex-iget fm "~Paint$FontMetricsInt;" "descent" "I")
                      (dex-iget fm "~Paint$FontMetricsInt;" "ascent" "I"))))
      (when (dex-if-lez original) (java-return))
      (let ((ratio (dex-div-float (dex-int-to-float (java-field "height")) (dex-int-to-float original))))
        (dex-iput fm "~Paint$FontMetricsInt;" "descent" "I"
          (dex-invoke-static "~Math;" "round" "(F)I"
            (dex-mul-float (dex-int-to-float (dex-iget fm "~Paint$FontMetricsInt;" "descent" "I")) ratio)))
        (dex-iput fm "~Paint$FontMetricsInt;" "ascent" "I"
          (dex-sub-int (dex-iget fm "~Paint$FontMetricsInt;" "descent" "I") (java-field "height")))))))
(java-class "~LocaleSpan;"
  (:super "~MetricAffectingSpan;" :access (:public) :source t)
  (:field "locales" "~LocaleList;" (:private :final))
  (:method "<init>" "(~Locale;)V" (locale) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "locales"
      (if (dex-if-eqz locale)
        (dex-invoke-static "~LocaleList;" "getEmptyLocaleList" "()~LocaleList;")
        (java-new "~LocaleList;" "([~Locale;)V" (java-array "[~Locale;" locale)))))
  (:method "<init>" "(~LocaleList;)V" (locales) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "locales" locales))
  (:method "getLocale" "()~Locale;" () (:public)
    (java-return (dex-invoke-virtual (java-field "locales") "~LocaleList;" "get" "(I)~Locale;" 0)))
  (:get "getLocales" "locales")
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public)
    (dex-invoke-virtual ds "~TextPaint;" "setTextLocales" "(~LocaleList;)V" (java-field "locales")))
  (:method "updateMeasureState" "(~TextPaint;)V" (paint) (:public)
    (dex-invoke-virtual paint "~TextPaint;" "setTextLocales" "(~LocaleList;)V" (java-field "locales"))))
(java-class "~MetricAffectingSpan;"
  (:super "~CharacterStyle;" :interfaces ("~UpdateLayout;") :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "updateMeasureState" "(~TextPaint;)V" (text-paint) (:public :abstract))
  (:method "getUnderlying" "()~MetricAffectingSpan;" () (:public) (java-return this))
  (:bridge "getUnderlying" "()~CharacterStyle;" "()~MetricAffectingSpan;"))
(java-class "~ParagraphStyle;" (:super "~Object;" :access (:public :abstract :interface) :source t))
(java-class "~RelativeSizeSpan;"
  (:super "~MetricAffectingSpan;" :access (:public) :source t)
  (:field "proportion" "F" (:private :final))
  (:method "<init>" "(F)V" (proportion) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "proportion" proportion))
  (:get "getSizeChange" "proportion")
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public) (java-self "updateMeasureState" this ds))
  (:method "updateMeasureState" "(~TextPaint;)V" (ds) (:public)
    (dex-invoke-virtual ds "~TextPaint;" "setTextSize" "(F)V"
      (dex-mul-float (dex-invoke-virtual ds "~TextPaint;" "getTextSize" "()F") (java-field "proportion")))))
(java-class "~ReplacementSpan;"
  (:super "~MetricAffectingSpan;" :access (:public :abstract) :source t)
  (:field "contentDescription" "~CharSequence;" (:private))
  (:super-init "()V" ())
  (:method "getSize" "(~Paint;~CharSequence;II~Paint$FontMetricsInt;)I" (paint text start end fm)
      (:public :abstract))
  (:method "draw" "(~Canvas;~CharSequence;IIFIII~Paint;)V" (canvas text start end x top y bottom paint)
      (:public :abstract))
  (:get "getContentDescription" "contentDescription")
  (:set "setContentDescription" "contentDescription" d)
  (:method "updateMeasureState" "(~TextPaint;)V" (p) (:public))
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public)))
(java-class "~ScaleXSpan;"
  (:super "~MetricAffectingSpan;" :access (:public) :source t)
  (:field "proportion" "F" (:private :final))
  (:method "<init>" "(F)V" (proportion) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "proportion" proportion))
  (:get "getScaleX" "proportion")
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public) (java-self "updateMeasureState" this ds))
  (:method "updateMeasureState" "(~TextPaint;)V" (ds) (:public)
    (dex-invoke-virtual ds "~TextPaint;" "setTextScaleX" "(F)V"
      (dex-mul-float (dex-invoke-virtual ds "~TextPaint;" "getTextScaleX" "()F") (java-field "proportion")))))
(java-class "~StrikethroughSpan;"
  (:super "~CharacterStyle;" :interfaces ("~UpdateAppearance;") :access (:public) :source t)
  (:super-init "()V" ())
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public)
    (dex-invoke-virtual ds "~TextPaint;" "setStrikeThruText" "(Z)V" 1)))
(java-class "~StyleSpan;"
  (:super "~MetricAffectingSpan;" :access (:public) :source t)
  (:field "style" "I" (:private :final))
  (:method "<init>" "(I)V" (style) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "style" style))
  (:get "getStyle" "style")
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public) (java-self "apply" this ds))
  (:method "updateMeasureState" "(~TextPaint;)V" (paint) (:public) (java-self "apply" this paint))
  (:method "apply" "(~TextPaint;)V" (p) (:private)
    (let ((old (dex-invoke-virtual p "~TextPaint;" "getTypeface" "()~Typeface;")))
      (let ((want (dex-or-int (if (dex-if-nez old) (dex-invoke-virtual old "~Typeface;" "getStyle" "()I") 0)
                    (java-field "style"))))
        (dex-invoke-virtual p "~TextPaint;" "setTypeface" "(~Typeface;)~Typeface;"
          (dex-invoke-static "~Typeface;" "create" "(~Typeface;I)~Typeface;" old want))))))
(java-class "~SubscriptSpan;"
  (:super "~MetricAffectingSpan;" :interfaces ("~ParcelableSpan;") :access (:public) :source t)
  (:super-init "()V" ())
  (:method "<init>" "(~Parcel;)V" (src) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V"))
  (:method "getSpanTypeId" "()I" () (:public) (java-return 15))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public))
  (:method "updateDrawState" "(~TextPaint;)V" (text-paint) (:public)
    (dex-iput text-paint "~TextPaint;" "baselineShift" "I"
      (dex-sub-int (dex-iget text-paint "~TextPaint;" "baselineShift" "I")
        (dex-float-to-int (dex-div-float (dex-invoke-virtual text-paint "~TextPaint;" "ascent" "()F")
                            (dex-int-to-float 2))))))
  (:method "updateMeasureState" "(~TextPaint;)V" (text-paint) (:public)
    (dex-iput text-paint "~TextPaint;" "baselineShift" "I"
      (dex-sub-int (dex-iget text-paint "~TextPaint;" "baselineShift" "I")
        (dex-float-to-int (dex-div-float (dex-invoke-virtual text-paint "~TextPaint;" "ascent" "()F")
                            (dex-int-to-float 2)))))))
(java-class "~SuperscriptSpan;"
  (:super "~MetricAffectingSpan;" :interfaces ("~ParcelableSpan;") :access (:public) :source t)
  (:super-init "()V" ())
  (:method "<init>" "(~Parcel;)V" (src) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V"))
  (:method "getSpanTypeId" "()I" () (:public) (java-return 14))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public))
  (:method "updateDrawState" "(~TextPaint;)V" (text-paint) (:public)
    (dex-iput text-paint "~TextPaint;" "baselineShift" "I"
      (dex-add-int (dex-iget text-paint "~TextPaint;" "baselineShift" "I")
        (dex-float-to-int (dex-div-float (dex-invoke-virtual text-paint "~TextPaint;" "ascent" "()F")
                            (dex-int-to-float 2))))))
  (:method "updateMeasureState" "(~TextPaint;)V" (text-paint) (:public)
    (dex-iput text-paint "~TextPaint;" "baselineShift" "I"
      (dex-add-int (dex-iget text-paint "~TextPaint;" "baselineShift" "I")
        (dex-float-to-int (dex-div-float (dex-invoke-virtual text-paint "~TextPaint;" "ascent" "()F")
                            (dex-int-to-float 2)))))))
(java-class "Landroid/text/style/TextAppearanceSpan;"
  (:super "~MetricAffectingSpan;" :interfaces ("~ParcelableSpan;") :access (:public) :source t)
  (:field "family" "~String;" (:private :final))
  (:fields "I" (:private :final) "style" "size")
  (:fields "~ColorStateList;" (:private :final) "color" "linkColor")
  (:method "<init>" "(~String;II~ColorStateList;~ColorStateList;)V" (family style size color link-color)
      (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "family" family)
    (java-set-field "style" style)
    (java-set-field "size" size)
    (java-set-field "color" color)
    (java-set-field "linkColor" link-color))
  (:get "getFamily" "family")
  (:get "getTextColor" "color")
  (:get "getLinkTextColor" "linkColor")
  (:get "getTextSize" "size")
  (:get "getTextStyle" "style")
  (:method "getSpanTypeId" "()I" () (:public) (java-return 17))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeString" "(~String;)V" (java-field "family"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "style"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "size")))
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public)
    (java-self "updateMeasureState" this ds)
    (when (dex-if-nez (java-field "color"))
      (dex-invoke-virtual ds "~TextPaint;" "setColor" "(I)V"
        (dex-invoke-virtual (java-field "color") "~ColorStateList;" "getColorForState" "([II)I"
          (dex-iget-object ds "~TextPaint;" "drawableState" "[I") 0)))
    (when (dex-if-nez (java-field "linkColor"))
      (dex-iput ds "~TextPaint;" "linkColor" "I"
        (dex-invoke-virtual (java-field "linkColor") "~ColorStateList;" "getColorForState" "([II)I"
          (dex-iget-object ds "~TextPaint;" "drawableState" "[I") 0))))
  (:method "updateMeasureState" "(~TextPaint;)V" (ds) (:public)
    (when (or (dex-if-nez (java-field "family")) (dex-if-nez (java-field "style")))
      (let ((tf (dex-invoke-virtual ds "~TextPaint;" "getTypeface" "()~Typeface;")))
        (let ((old (if (dex-if-nez tf) (dex-invoke-virtual tf "~Typeface;" "getStyle" "()I") 0)))
          (dex-invoke-virtual ds "~TextPaint;" "setTypeface" "(~Typeface;)~Typeface;"
            (if (dex-if-nez (java-field "family"))
              (dex-invoke-static "~Typeface;" "create" "(~String;I)~Typeface;" (java-field "family")
                (dex-or-int (java-field "style") old))
              (dex-invoke-static "~Typeface;" "create" "(~Typeface;I)~Typeface;" tf
                (dex-or-int (java-field "style") old)))))))
    (when (dex-if-gtz (java-field "size"))
      (dex-invoke-virtual ds "~TextPaint;" "setTextSize" "(F)V" (dex-int-to-float (java-field "size"))))))
(java-class "~TtsSpan;"
  (:super "~Object;" :access (:public) :source t)
  (:field "TYPE_VERBATIM" "~String;" (:public :static :final) (dex-const-string "android.type.verbatim"))
  (:field "type" "~String;" (:private :final))
  (:field "args" "~PersistableBundle;" (:private :final))
  (:method "<init>" "(~String;~PersistableBundle;)V" (type args) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "type" type)
    (java-set-field "args" args))
  (:get "getType" "type")
  (:get "getArgs" "args"))
(java-class "~TtsSpan$Builder;"
  (:super "~Object;" :access (:public :static) :source t :outer "~TtsSpan;")
  (:field "type" "~String;" (:private :final))
  (:field "args" "~PersistableBundle;" (:final))
  (:method "<init>" "(~String;)V" (type) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "args" (java-new "~PersistableBundle;" "()V"))
    (java-set-field "type" type))
  (:method "setStringArgument" "(~String;~String;)~TtsSpan$Builder;" (arg value) (:public)
    (dex-invoke-virtual (java-field "args") "~PersistableBundle;" "putString" "(~String;~String;)V" arg value)
    (java-return this))
  (:method "build" "()~TtsSpan;" () (:public)
    (java-return (java-new "~TtsSpan;" "(~String;~PersistableBundle;)V" (java-field "type")
                   (java-field "args")))))
(java-class "Landroid/text/style/TtsSpan$VerbatimBuilder;"
  (:super "~TtsSpan$Builder;" :access (:public :static) :source t :outer "~TtsSpan;")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~TtsSpan$Builder;" "<init>" "(~String;)V"
      (dex-sget-object "~TtsSpan;" "TYPE_VERBATIM" "~String;")))
  (:method "<init>" "(~String;)V" (verbatim) (:public :constructor)
    (dex-invoke-direct this "~TtsSpan$Builder;" "<init>" "(~String;)V"
      (dex-sget-object "~TtsSpan;" "TYPE_VERBATIM" "~String;"))
    (dex-check-cast
      :self (dex-invoke-virtual this :self "setStringArgument" "(~String;~String;)~TtsSpan$Builder;"
              (dex-const-string "android.arg.verbatim") verbatim))))
(java-class "~TypefaceSpan;"
  (:super "~MetricAffectingSpan;" :access (:public) :source t)
  (:field "family" "~String;" (:private :final))
  (:field "typeface" "~Typeface;" (:private :final))
  (:method "<init>" "(~String;)V" (family) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "family" family)
    (java-set-field "typeface" 0))
  (:method "<init>" "(~Typeface;)V" (typeface) (:public :constructor)
    (dex-invoke-direct this "~MetricAffectingSpan;" "<init>" "()V")
    (java-set-field "family" 0)
    (java-set-field "typeface" typeface))
  (:get "getFamily" "family")
  (:get "getTypeface" "typeface")
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public) (java-self "apply" this ds))
  (:method "updateMeasureState" "(~TextPaint;)V" (paint) (:public) (java-self "apply" this paint))
  (:method "apply" "(~TextPaint;)V" (p) (:private)
    (let ((old (dex-invoke-virtual p "~TextPaint;" "getTypeface" "()~Typeface;")))
      (let ((style (if (dex-if-nez old) (dex-invoke-virtual old "~Typeface;" "getStyle" "()I") 0)))
        (dex-invoke-virtual p "~TextPaint;" "setTypeface" "(~Typeface;)~Typeface;"
          (if (dex-if-nez (java-field "typeface"))
            (dex-invoke-static "~Typeface;" "create" "(~Typeface;I)~Typeface;" (java-field "typeface") style)
            (dex-invoke-static "~Typeface;" "create" "(~String;I)~Typeface;" (java-field "family") style)))))))
(java-class "~URLSpan;"
  (:super "~ClickableSpan;" :access (:public) :source t)
  (:field "url" "~String;" (:private :final))
  (:method "<init>" "(~String;)V" (url) (:public :constructor)
    (dex-invoke-direct this "~ClickableSpan;" "<init>" "()V")
    (java-set-field "url" url))
  (:get "getURL" "url")
  (:method "onClick" "(~View;)V" (widget) (:public)
    (let ((intent (java-new "~Intent;" "(~String;~Uri;)V"
                    (dex-sget-object "~Intent;" "ACTION_VIEW" "~String;")
                    (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" (java-field "url")))))
      (dex-invoke-virtual (dex-invoke-virtual widget "~View;" "getContext" "()~Context;") "~Context;"
        "startActivity" "(~Intent;)V" intent))))
(java-class "~UnderlineSpan;"
  (:super "~CharacterStyle;" :interfaces ("~UpdateAppearance;") :access (:public) :source t)
  (:super-init "()V" ())
  (:method "updateDrawState" "(~TextPaint;)V" (ds) (:public)
    (dex-invoke-virtual ds "~TextPaint;" "setUnderlineText" "(Z)V" 1)))
(java-class "~UpdateAppearance;" (:super "~Object;" :access (:public :abstract :interface) :source t))
(java-class "~UpdateLayout;"
  (:super "~Object;" :interfaces ("~UpdateAppearance;") :access (:public :abstract :interface) :source t))
(java-class "~WrapTogetherSpan;"
  (:super "~Object;" :interfaces ("~ParagraphStyle;") :access (:public :abstract :interface) :source t))
(java-class "~Linkify;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("WEB_URLS" 1) ("EMAIL_ADDRESSES" 2) ("PHONE_NUMBERS" 4) ("MAP_ADDRESSES" 8) ("ALL" 15))
  (:fields "~Pattern;" (:private :static :final) "WEB" "EMAIL" "PHONE")
  (:fields "~Linkify$MatchFilter;" (:public :static :final) "sUrlMatchFilter" "sPhoneNumberMatchFilter")
  (:field "sPhoneNumberTransformFilter" "~Linkify$TransformFilter;" (:public :static :final))
  (:super-init "()V" ())
  (:method "addLinks" "(~Spannable;I)Z" (text mask) (:public :static :final)
    (when (dex-if-eqz mask) (java-return 0))
    (java-for-each (old "[~URLSpan;" (dex-check-cast "[~URLSpan;"
                                       (dex-invoke-interface text "~Spannable;" "getSpans"
                                         "(II~Class;)[~Object;" 0
                                         (dex-invoke-interface text "~Spannable;" "length" "()I")
                                         (dex-const-class "~URLSpan;"))))
      (dex-invoke-interface text "~Spannable;" "removeSpan" "(~Object;)V" old))
    (let ((found 0))
      (when (dex-if-nez (dex-and-int mask (java-sget "WEB_URLS")))
        (setq found (dex-or-int found (dex-invoke-static :self "addLinks"
                                        "(~Spannable;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)Z"
                                        text (java-sget "WEB") (dex-const-string "http://")
                                        (java-array "[~String;" (dex-const-string "https://")
                                          (dex-const-string "rtsp://") (dex-const-string "ftp://"))
                                        (java-sget "sUrlMatchFilter") 0))))
      (when (dex-if-nez (dex-and-int mask (java-sget "EMAIL_ADDRESSES")))
        (setq found (dex-or-int found (dex-invoke-static :self "addLinks"
                                        "(~Spannable;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)Z"
                                        text (java-sget "EMAIL") (dex-const-string "mailto:") 0 0 0))))
      (when (dex-if-nez (dex-and-int mask (java-sget "PHONE_NUMBERS")))
        (setq found (dex-or-int found (dex-invoke-static :self "addLinks"
                                        "(~Spannable;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)Z"
                                        text (java-sget "PHONE") (dex-const-string "tel:") 0
                                        (java-sget "sPhoneNumberMatchFilter")
                                        (java-sget "sPhoneNumberTransformFilter")))))
      (java-return found)))
  (:method "addLinks" "(~TextView;I)Z" (text mask) (:public :static :final)
    :form
    (let ((s 0))
      (block method
        (when (dex-if-eqz mask) (java-return 0))
        (let ((t% (dex-invoke-virtual text "~TextView;" "getText" "()~CharSequence;")))
          (when (java-instance s "~Spannable;" t%)
            (progn
              (when (not (dex-if-nez (dex-invoke-static :self "addLinks" "(~Spannable;I)Z" s mask)))
                (java-return 0))
              (java-static "addLinkMovementMethod" text)
              (java-return 1)))
          (let ((s-2 (dex-invoke-static "~SpannableString;" "valueOf" "(~CharSequence;)~SpannableString;" t%)))
            (when (not (dex-if-nez (dex-invoke-static :self "addLinks" "(~Spannable;I)Z" s-2 mask)))
              (java-return 0))
            (java-static "addLinkMovementMethod" text)
            (dex-invoke-virtual text "~TextView;" "setText" "(~CharSequence;)V" s-2)
            (java-return 1))))))
  (:method "addLinkMovementMethod" "(~TextView;)V" (t%) (:private :static)
    (let ((m (dex-invoke-virtual t% "~TextView;" "getMovementMethod" "()~MovementMethod;")))
      (when (not (dex-if-nez (dex-instance-of m "~LinkMovementMethod;")))
        (dex-invoke-virtual t% "~TextView;" "setMovementMethod" "(~MovementMethod;)V"
          (dex-invoke-static "~LinkMovementMethod;" "getInstance" "()~MovementMethod;")))))
  (:method "addLinks" "(~TextView;~Pattern;~String;)V" (text pattern scheme) (:public :static :final)
    (dex-invoke-static :self "addLinks"
      "(~TextView;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)V" text pattern
      scheme 0 0 0))
  (:method "addLinks" "(~TextView;~Pattern;~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)V"
      (text pattern scheme match-filter transform-filter) (:public :static :final)
    (dex-invoke-static :self "addLinks"
      "(~TextView;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)V" text pattern
      scheme 0 match-filter transform-filter))
  (:method "addLinks" "(~TextView;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)V"
      (text pattern default-scheme schemes match-filter transform-filter) (:public :static :final)
    (let ((s (dex-invoke-static "~SpannableString;" "valueOf" "(~CharSequence;)~SpannableString;"
               (dex-invoke-virtual text "~TextView;" "getText" "()~CharSequence;"))))
      (when (dex-if-nez (dex-invoke-static :self "addLinks"
                          "(~Spannable;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)Z"
                          s pattern default-scheme schemes match-filter transform-filter))
        (progn
          (dex-invoke-virtual text "~TextView;" "setText" "(~CharSequence;)V" s)
          (java-static "addLinkMovementMethod" text)))))
  (:method "addLinks" "(~Spannable;~Pattern;~String;)Z" (text pattern scheme) (:public :static :final)
    (java-return (dex-invoke-static :self "addLinks"
                   "(~Spannable;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)Z"
                   text pattern scheme 0 0 0)))
  (:method "addLinks" "(~Spannable;~Pattern;~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)Z"
      (spannable pattern scheme match-filter transform-filter) (:public :static :final)
    (java-return (dex-invoke-static :self "addLinks"
                   "(~Spannable;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)Z"
                   spannable pattern scheme 0 match-filter transform-filter)))
  (:method "addLinks" "(~Spannable;~Pattern;~String;[~String;~Linkify$MatchFilter;~Linkify$TransformFilter;)Z"
      (spannable pattern default-scheme schemes match-filter transform-filter) (:public :static :final)
    (when (or (dex-if-eqz spannable) (dex-if-eqz pattern))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "spannable and pattern must not be null"))))
    (let ((first (if (dex-if-eqz default-scheme)
                   (dex-const-string "")
                   (dex-invoke-virtual default-scheme "~String;" "toLowerCase" "(~Locale;)~String;"
                     (dex-sget-object "~Locale;" "ROOT" "~Locale;")))))
      (let ((all (dex-new-array "[~String;"
                   (dex-add-int (if (dex-if-nez schemes) (dex-array-length schemes) 0) 1))))
        (let* ((%array-1 all) (%index-2 0)) (dex-aput-object %array-1 %index-2 first))
        (let* ((i 1))
          (java-loop ((dex-if-lt i (dex-array-length all)) (setq i (dex-add-int i 1)))
            (let* ((%array-5 all) (%index-6 i))
              (dex-aput-object %array-5 %index-6
                (if (dex-if-eqz (dex-aget-object schemes (dex-sub-int i 1)))
                  (dex-const-string "")
                  (dex-invoke-virtual (dex-aget-object schemes (dex-sub-int i 1)) "~String;" "toLowerCase"
                    "(~Locale;)~String;" (dex-sget-object "~Locale;" "ROOT" "~Locale;")))))))
        (let ((found 0))
          (let ((m (dex-invoke-virtual pattern "~Pattern;" "matcher" "(~CharSequence;)~Matcher;" spannable)))
            (java-loop ((dex-if-nez (dex-invoke-virtual m "~Matcher;" "find" "()Z")))
              (let ((start (dex-invoke-virtual m "~Matcher;" "start" "()I")))
                (let ((end (dex-invoke-virtual m "~Matcher;" "end" "()I")))
                  (when (and
                          (dex-if-nez match-filter)
                          (not (dex-if-nez (dex-invoke-interface match-filter "~Linkify$MatchFilter;"
                                             "acceptMatch" "(~CharSequence;II)Z" spannable start end))))
                    (return-from continue))
                  (dex-invoke-interface spannable "~Spannable;" "setSpan" "(~Object;III)V"
                    (java-new "~URLSpan;" "(~String;)V"
                      (java-static "makeUrl" (dex-invoke-virtual m "~Matcher;" "group" "(I)~String;" 0) all m
                        transform-filter)) start end (dex-sget "~Spanned;" "SPAN_EXCLUSIVE_EXCLUSIVE" "I"))
                  (setq found 1))))
            (java-return found))))))
  (:method "makeUrl" "(~String;[~String;~Matcher;~Linkify$TransformFilter;)~String;" (url schemes m filter)
      (:private :static)
    (when (dex-if-nez filter)
      (setq url (dex-invoke-interface filter "~Linkify$TransformFilter;" "transformUrl"
                  "(~Matcher;~String;)~String;" m url)))
    (java-for-each (scheme "[~String;" schemes)
      (when (and
              (not (dex-if-nez (dex-invoke-virtual scheme "~String;" "isEmpty" "()Z")))
              (dex-if-nez (dex-invoke-virtual url "~String;" "regionMatches" "(ZI~String;II)Z" 1 0 scheme 0
                            (dex-invoke-virtual scheme "~String;" "length" "()I"))))
        (java-return (if (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z" scheme))
                       url
                       (java-string ("~String;" scheme)
                         ("~String;" (dex-invoke-virtual url "~String;" "substring" "(I)~String;"
                                       (dex-invoke-virtual scheme "~String;" "length" "()I"))))))))
    (java-return (java-string ("~String;" (dex-aget-object schemes 0)) ("~String;" url))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "WEB" (dex-invoke-static "~Pattern;" "compile" "(~String;I)~Pattern;"
                       (dex-const-string
                         "((?:(?:https?|rtsp|ftp)://)?(?:[\\w-]+(?::[^@\\s]*)?@)?(?:(?:[A-Za-z0-9\\u00a0-\\uffff](?:[A-Za-z0-9\\u00a0-\\uffff-]{0,62}[A-Za-z0-9\\u00a0-\\uffff])?\\.)+[A-Za-z\\u00a0-\\uffff]{2,63}|(?:\\d{1,3}\\.){3}\\d{1,3})(?::\\d{1,5})?(?:[/?#][^\\s]*)?)")
                       (dex-sget "~Pattern;" "CASE_INSENSITIVE" "I")))
    (java-sput "EMAIL" (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
                         (dex-const-string
                           "[A-Za-z0-9+._%-]{1,256}@[A-Za-z0-9][A-Za-z0-9-]{0,64}(?:\\.[A-Za-z0-9][A-Za-z0-9-]{0,25})+")))
    (java-sput "PHONE" (dex-invoke-static "~Pattern;" "compile" "(~String;)~Pattern;"
                         (dex-const-string
                           "(?:\\+[0-9]+[\\- .]*)?(?:\\([0-9]+\\)[\\- .]*)?[0-9][0-9\\- .]{3,}[0-9]")))
    (java-sput "sUrlMatchFilter"
      (dex-invoke-custom "~Linkify$MatchFilter;" "acceptMatch" "(~CharSequence;II)Z"
        (:invoke-static :self "lambda$static$0" "(~CharSequence;II)Z")))
    (java-sput "sPhoneNumberMatchFilter"
      (dex-invoke-custom "~Linkify$MatchFilter;" "acceptMatch" "(~CharSequence;II)Z"
        (:invoke-static :self "lambda$static$1" "(~CharSequence;II)Z")))
    (java-sput "sPhoneNumberTransformFilter"
      (dex-invoke-custom "~Linkify$TransformFilter;" "transformUrl" "(~Matcher;~String;)~String;"
        (:invoke-static :self "lambda$static$2" "(~Matcher;~String;)~String;"))))
  (:method "lambda$static$0" "(~CharSequence;II)Z" (s start end) (:private :static :synthetic)
    (java-return (b2i (or
                        (dex-if-eqz start)
                        (dex-if-ne
                          (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" (dex-sub-int start 1)) 64)))))
  (:method "lambda$static$1" "(~CharSequence;II)Z" (s start end) (:private :static :synthetic)
    (let ((digits 0))
      (let* ((i start))
        (java-loop ((dex-if-lt i end) (setq i (dex-add-int i 1)))
          (when (and
                  (dex-if-nez (dex-invoke-static "~Character;" "isDigit" "(C)Z"
                                (dex-invoke-interface s "~CharSequence;" "charAt" "(I)C" i)))
                  (dex-if-ge (setq digits (dex-add-int digits 1)) 5))
            (java-return 1))))
      (java-return 0)))
  (:method "lambda$static$2" "(~Matcher;~String;)~String;" (match url) (:private :static :synthetic)
    (java-return (dex-invoke-virtual url "~String;" "replaceAll" "(~String;~String;)~String;"
                   (dex-const-string "[^0-9+]") (dex-const-string "")))))
(java-class "~Linkify$MatchFilter;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Linkify;")
  (:method "acceptMatch" "(~CharSequence;II)Z" (s start end) (:public :abstract)))
(java-class "~Linkify$TransformFilter;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Linkify;")
  (:method "transformUrl" "(~Matcher;~String;)~String;" (match url) (:public :abstract)))
