;;;; android-icu.lisp - Java classes of android-icu, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/icu/text/" "DecimalFormatSymbols" "NumberFormat" "PluralRules")
  ("android/icu/util/" "ULocale")
  ("java/io/" "Serializable")
  ("java/lang/" "CharSequence" "Double" "Long" "Math" "Number" "Object" "String")
  ("java/math/" "RoundingMode")
  ("java/text/" "DecimalFormat")
  ("java/util/" "Locale" "Locale$Builder" "Map" "Map$Entry" "Set"))
(java-class "Landroid/icu/text/DecimalFormat;"
  (:super "~NumberFormat;" :access (:public) :source t)
  (:field "format" "Ljava/text/NumberFormat;" (:private :final))
  (:method "<init>" "(Ljava/text/NumberFormat;)V" (format) (:constructor)
    (dex-invoke-direct this "~NumberFormat;" "<init>" "()V")
    (java-set-field "format" format))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~NumberFormat;" "<init>" "()V")
    (java-set-field "format" (java-new "~DecimalFormat;" "()V")))
  (:method "<init>" "(~String;)V" (pattern) (:public :constructor)
    (dex-invoke-direct this "~NumberFormat;" "<init>" "()V")
    (java-set-field "format" (java-new "~DecimalFormat;" "(~String;)V" pattern)))
  (:method "<init>" "(~String;~DecimalFormatSymbols;)V" (pattern symbols) (:public :constructor)
    (dex-invoke-direct this "~NumberFormat;" "<init>" "()V")
    (java-set-field "format" (java-new "~DecimalFormat;" "(~String;Ljava/text/DecimalFormatSymbols;)V" pattern
                               (dex-iget-object symbols "~DecimalFormatSymbols;" "symbols"
                                 "Ljava/text/DecimalFormatSymbols;"))))
  (:delegate "format" "(D)~String;" (number) "format")
  (:delegate "format" "(J)~String;" (number) "format")
  (:method "format" "(Ljava/math/BigDecimal;)~String;" (number) (:public)
    (java-return (dex-invoke-virtual (java-field "format") "Ljava/text/NumberFormat;" "format"
                   "(~Object;)~String;" number)))
  (:method "getGroupingSize" "()I" () (:public)
    :form
    (let ((d 0))
      (block method
        (java-return (if (java-instance d "~DecimalFormat;" (java-field "format"))
                       (dex-invoke-virtual d "~DecimalFormat;" "getGroupingSize" "()I")
                       3)))))
  (:method "setGroupingSize" "(I)V" (new-value) (:public)
    :form
    (let ((d 0))
      (block method
        (when (java-instance d "~DecimalFormat;" (java-field "format"))
          (dex-invoke-virtual d "~DecimalFormat;" "setGroupingSize" "(I)V" new-value)))))
  (:delegate "parse" "(~String;)~Number;" (text) "format")
  (:delegate "setMaximumFractionDigits" "(I)V" (new-value) "format")
  (:delegate "setMinimumFractionDigits" "(I)V" (new-value) "format")
  (:delegate "setGroupingUsed" "(Z)V" (new-value) "format")
  (:method "setMaximumSignificantDigits" "(I)V" (max) (:public))
  (:method "setMinimumSignificantDigits" "(I)V" (min) (:public))
  (:method "setSignificantDigitsUsed" "(Z)V" (use-significant-digits) (:public))
  (:method "setRoundingMode" "(I)V" (rounding-mode) (:public)
    :form
    (let ((d 0))
      (block method
        (when (java-instance d "~DecimalFormat;" (java-field "format"))
          (dex-invoke-virtual d "~DecimalFormat;" "setRoundingMode" "(~RoundingMode;)V"
            (dex-invoke-static "~RoundingMode;" "valueOf" "(I)~RoundingMode;" rounding-mode))))))
  (:method "setDecimalFormatSymbols" "(~DecimalFormatSymbols;)V" (new-symbols) (:public)
    :form
    (let ((d 0))
      (block method
        (when (java-instance d "~DecimalFormat;" (java-field "format"))
          (dex-invoke-virtual d "~DecimalFormat;" "setDecimalFormatSymbols"
            "(Ljava/text/DecimalFormatSymbols;)V"
            (dex-iget-object new-symbols "~DecimalFormatSymbols;" "symbols" "Ljava/text/DecimalFormatSymbols;"))))))
  (:method "getDecimalFormatSymbols" "()~DecimalFormatSymbols;" () (:public)
    (java-return (java-new "~DecimalFormatSymbols;" "()V")))
  (:method "applyPattern" "(~String;)V" (pattern) (:public)
    :form
    (let ((d 0))
      (block method
        (when (java-instance d "~DecimalFormat;" (java-field "format"))
          (dex-invoke-virtual d "~DecimalFormat;" "applyPattern" "(~String;)V" pattern)))))
  (:method "toPattern" "()~String;" () (:public)
    :form
    (let ((d 0))
      (block method
        (java-return (if (java-instance d "~DecimalFormat;" (java-field "format"))
                       (dex-invoke-virtual d "~DecimalFormat;" "toPattern" "()~String;")
                       (dex-const-string "")))))))
(java-class "~DecimalFormatSymbols;"
  (:super "~Object;" :access (:public) :source t)
  (:field "symbols" "Ljava/text/DecimalFormatSymbols;" (:final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "symbols" (java-new "Ljava/text/DecimalFormatSymbols;" "()V")))
  (:method "<init>" "(~Locale;)V" (locale) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "symbols" (java-new "Ljava/text/DecimalFormatSymbols;" "(~Locale;)V" locale)))
  (:method "getInstance" "(~Locale;)~DecimalFormatSymbols;" (locale) (:public :static)
    (java-return (java-new :self "(~Locale;)V" locale)))
  (:delegate "getDecimalSeparator" "()C" () "symbols")
  (:delegate "getGroupingSeparator" "()C" () "symbols")
  (:delegate "getMinusSign" "()C" () "symbols")
  (:delegate "getZeroDigit" "()C" () "symbols")
  (:method "getDigitStrings" "()[~String;" () (:public)
    (let ((digits (dex-new-array "[~String;" 10)))
      (let* ((i 0))
        (java-loop ((dex-if-lt i 10)
                    (let* ((%old-5 i) (%new-6 (dex-add-int %old-5 1))) (setq i %new-6) %old-5))
          (let* ((%array-3 digits) (%index-4 i))
            (dex-aput-object %array-3 %index-4
              (dex-invoke-static "~String;" "valueOf" "(C)~String;"
                (dex-int-to-char (dex-add-int
                                   (dex-invoke-virtual (java-field "symbols")
                                     "Ljava/text/DecimalFormatSymbols;" "getZeroDigit" "()C") i)))))))
      (java-return digits)))
  (:delegate "getExponentSeparator" "()~String;" () "symbols")
  (:delegate "setDecimalSeparator" "(C)V" (c) "symbols")
  (:delegate "setGroupingSeparator" "(C)V" (c) "symbols")
  (:delegate "setZeroDigit" "(C)V" (c) "symbols"))
(java-class "~NumberFormat;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "getInstance" "(~Locale;)~NumberFormat;" (locale) (:public :static)
    (java-return (java-new "Landroid/icu/text/DecimalFormat;" "(Ljava/text/NumberFormat;)V"
                   (dex-invoke-static "Ljava/text/NumberFormat;" "getInstance"
                     "(~Locale;)Ljava/text/NumberFormat;" locale))))
  (:method "getInstance" "()~NumberFormat;" () (:public :static)
    (java-return (dex-invoke-static :self "getInstance" "(~Locale;)~NumberFormat;"
                   (dex-invoke-static "~Locale;" "getDefault" "()~Locale;"))))
  (:method "format" "(D)~String;" (number) (:public :abstract))
  (:method "format" "(J)~String;" (number) (:public :abstract))
  (:method "parse" "(~String;)~Number;" (text) (:public :abstract))
  (:method "setMaximumFractionDigits" "(I)V" (new-value) (:public :abstract))
  (:method "setMinimumFractionDigits" "(I)V" (new-value) (:public :abstract))
  (:method "setGroupingUsed" "(Z)V" (new-value) (:public :abstract)))
(java-class "~PluralRules;"
  (:super "~Object;" :interfaces ("~Serializable;") :access (:public) :source t)
  (:field "serialVersionUID" "J" (:private :static :final) 1)
  (:field "KEYWORD_ZERO" "~String;" (:public :static :final) (dex-const-string "zero"))
  (:field "KEYWORD_ONE" "~String;" (:public :static :final) (dex-const-string "one"))
  (:field "KEYWORD_TWO" "~String;" (:public :static :final) (dex-const-string "two"))
  (:field "KEYWORD_FEW" "~String;" (:public :static :final) (dex-const-string "few"))
  (:field "KEYWORD_MANY" "~String;" (:public :static :final) (dex-const-string "many"))
  (:field "KEYWORD_OTHER" "~String;" (:public :static :final) (dex-const-string "other"))
  (:field "DEFAULT" "~PluralRules;" (:public :static :final))
  (:field "RULES" "[[~String;" (:private :static :final))
  (:field "description" "~String;" (:private :final))
  (:field "keywords" "[~String;" (:private :final))
  (:field "conditions" "[[[~String;" (:private :final))
  (:method "<init>" "(~String;)V" (description) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "description" description)
    (let ((rules (if (dex-if-nez (dex-invoke-virtual description "~String;" "isEmpty" "()Z"))
                   (dex-new-array "[~String;" 0)
                   (dex-invoke-virtual description "~String;" "split" "(~String;)[~String;"
                     (dex-const-string ";")))))
      (java-set-field "keywords" (dex-new-array "[~String;" (dex-array-length rules)))
      (java-set-field "conditions" (dex-new-array "[[[~String;" (dex-array-length rules)))
      (let* ((k 0))
        (java-loop ((dex-if-lt k (dex-array-length rules)) (setq k (dex-add-int k 1)))
          (let ((colon (dex-invoke-virtual (dex-aget-object rules k) "~String;" "indexOf" "(I)I" 58)))
            (let* ((%array-3 (java-field "keywords")) (%index-4 k))
              (dex-aput-object %array-3 %index-4
                (dex-invoke-virtual
                  (dex-invoke-virtual (dex-aget-object rules k) "~String;" "substring" "(II)~String;" 0 colon)
                  "~String;" "trim" "()~String;")))
            (let ((or
                    (dex-invoke-virtual
                      (dex-invoke-virtual (dex-aget-object rules k) "~String;" "substring" "(I)~String;"
                        (dex-add-int colon 1)) "~String;" "split" "(~String;)[~String;"
                      (dex-const-string " or "))))
              (let* ((%array-5 (java-field "conditions")) (%index-6 k))
                (dex-aput-object %array-5 %index-6 (dex-new-array "[[~String;" (dex-array-length or))))
              (let* ((o 0))
                (java-loop ((dex-if-lt o (dex-array-length or)) (setq o (dex-add-int o 1)))
                  (let* ((%array-9 (dex-aget-object (java-field "conditions") k)) (%index-10 o))
                    (dex-aput-object %array-9 %index-10
                      (dex-invoke-virtual
                        (dex-invoke-virtual (dex-aget-object or o) "~String;" "trim" "()~String;") "~String;"
                        "split" "(~String;)[~String;" (dex-const-string " and "))))))))))))
  (:method "forLocale" "(~Locale;)~PluralRules;" (locale) (:public :static)
    (let ((language (dex-invoke-virtual locale "~Locale;" "getLanguage" "()~String;")))
      (let ((region (java-string ("~String;" language) "_"
                      ("~String;" (dex-invoke-virtual locale "~Locale;" "getCountry" "()~String;")))))
        (let ((found 0))
          (java-for-each (r "[[~String;" (java-sget "RULES"))
            (java-for-each (l "[~String;" (dex-invoke-virtual (dex-aget-object r 1) "~String;" "split"
                                            "(~String;)[~String;" (dex-const-string " ")))
              (when (dex-if-nez (dex-invoke-virtual l "~String;" "equals" "(~Object;)Z" region))
                (java-return (java-new :self "(~String;)V" (dex-aget-object r 0))))
              (when (dex-if-nez (dex-invoke-virtual l "~String;" "equals" "(~Object;)Z" language))
                (setq found (dex-aget-object r 0)))))
          (java-return (if (dex-if-nez found)
                         (java-new :self "(~String;)V" found)
                         (dex-sget-object :self "DEFAULT" :self)))))))
  (:method "forLocale" "(~ULocale;)~PluralRules;" (locale) (:public :static)
    (java-return (dex-invoke-static :self "forLocale" "(~Locale;)~PluralRules;"
                   (dex-invoke-virtual locale "~ULocale;" "toLocale" "()~Locale;"))))
  (:method "select" "(D)~String;" (number) (:public)
    (let ((operands (java-static "operands" number)))
      (let* ((k 0))
        (java-loop ((dex-if-lt k (dex-array-length (java-field "keywords"))) (setq k (dex-add-int k 1)))
          (java-for-each (and "[[~String;" (dex-aget-object (java-field "conditions") k))
            (let ((all 1))
              (java-for-each (relation "[~String;" and)
                (setq all (b2i (and (dex-if-nez all) (dex-if-nez (java-static "holds" relation operands))))))
              (when (dex-if-nez all) (java-return (dex-aget-object (java-field "keywords") k)))))))
      (java-return (java-sget "KEYWORD_OTHER"))))
  (:method "getKeywords" "()~Set;" () (:public)
    (let ((all (java-new "Ljava/util/LinkedHashSet;" "()V")))
      (dex-invoke-static "Ljava/util/Collections;" "addAll" "(Ljava/util/Collection;[~Object;)Z" all
        (java-field "keywords"))
      (dex-invoke-interface all "~Set;" "add" "(~Object;)Z" (java-sget "KEYWORD_OTHER"))
      (java-return all)))
  (:get "toString" "description")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((p 0))
      (block method
        (java-return (b2i (and
                            (java-instance p :self o)
                            (dex-if-nez (dex-invoke-virtual (dex-iget-object p :self "description" "~String;")
                                          "~String;" "equals" "(~Object;)Z" (java-field "description")))))))))
  (:delegate "hashCode" "()I" () "description")
  (:method "operands" "(D)[D" (number) (:private :static)
    (let ((n (dex-invoke-static "~Math;" "abs" "(D)D" number)))
      (let ((i (dex-invoke-static "~Math;" "floor" "(D)D" n)))
        (let ((v 0))
          (when (and
                  (and
                    (dex-if-nez (dex-cmpl-double n i))
                    (not (dex-if-nez (dex-invoke-static "~Double;" "isInfinite" "(D)Z" n))))
                  (not (dex-if-nez (dex-invoke-static "~Double;" "isNaN" "(D)Z" n))))
            (if (dex-if-ltz (dex-cmpg-double n (dex-const-double #x41CDCD6500000000)))
              (let ((digits (dex-rem-long (dex-double-to-long (dex-mul-double n (dex-int-to-double 1000000)))
                              (dex-int-to-long 1000000))))
                (let* ((mask 10) (count 6))
                  (java-loop ((and (dex-if-gtz count) (dex-if-eqz v))
                              (setq mask (dex-mul-int mask 10))
                              (setq count (dex-sub-int count 1)))
                    (when (dex-if-nez (dex-cmp-long (dex-rem-long digits (dex-int-to-long mask))
                                        (dex-int-to-long 0)))
                      (setq v count)))))
              (let ((sci (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                           (dex-sget-object "~Locale;" "ENGLISH" "~Locale;") (dex-const-string "%1.15e")
                           (java-array "[~Object;" (dex-invoke-static "~Double;" "valueOf" "(D)~Double;" n)))))
                (let ((e (dex-invoke-virtual sci "~String;" "lastIndexOf" "(I)I" 101)))
                  (setq v (dex-invoke-static "~Math;" "max" "(II)I" 0
                            (dex-sub-int (dex-sub-int e 2)
                              (dex-invoke-static "Ljava/lang/Integer;" "parseInt" "(~String;)I"
                                (dex-invoke-virtual
                                  (dex-invoke-virtual sci "~String;" "substring" "(I)~String;"
                                    (dex-add-int e 1)) "~String;" "replace"
                                  "(~CharSequence;~CharSequence;)~String;" (dex-const-string "+")
                                  (dex-const-string ""))))))
                  (let* ((k (dex-sub-int e 1)))
                    (java-loop ((and
                                  (dex-if-gtz v)
                                  (dex-if-eq (dex-invoke-virtual sci "~String;" "charAt" "(I)C" k) 48))
                                (setq k (dex-sub-int k 1)))
                      (setq v (dex-sub-int v 1))))))))
          (let ((scale (dex-double-to-long (dex-invoke-static "~Math;" "pow" "(DD)D" (dex-int-to-double 10)
                                             (dex-int-to-double v)))))
            (let ((f (if (dex-if-eqz v)
                       (dex-int-to-long 0)
                       (dex-rem-long
                         (dex-invoke-static "~Math;" "round" "(D)J"
                           (dex-mul-double n (dex-long-to-double scale))) scale))))
              (let ((t% f))
                (let ((w v))
                  (java-loop ((and
                                (dex-if-nez (dex-cmp-long t% (dex-int-to-long 0)))
                                (dex-if-eqz (dex-cmp-long (dex-rem-long t% (dex-int-to-long 10))
                                              (dex-int-to-long 0)))))
                    (setq t% (dex-div-long t% (dex-int-to-long 10)))
                    (setq w (dex-sub-int w 1)))
                  (when (dex-if-eqz (dex-cmp-long f (dex-int-to-long 0))) (setq w 0))
                  (java-return (java-array "[D" n i (dex-int-to-double v) (dex-int-to-double w)
                                 (dex-long-to-double f) (dex-long-to-double t%)))))))))))
  (:method "holds" "(~String;[D)Z" (relation operands) (:private :static)
    (let ((not (dex-invoke-virtual relation "~String;" "contains" "(~CharSequence;)Z" (dex-const-string "!="))))
      (let ((at (dex-invoke-virtual relation "~String;" "indexOf" "(~String;)I"
                  (if (dex-if-nez not) (dex-const-string "!=") (dex-const-string "=")))))
        (let ((left (dex-invoke-virtual
                      (dex-invoke-virtual relation "~String;" "substring" "(II)~String;" 0 at) "~String;"
                      "trim" "()~String;")))
          (let ((value (block switch-1
                         (let ((%switch-2 (dex-invoke-virtual left "~String;" "charAt" "(I)C" 0)))
                           (tagbody
                             (dex-sparse-switch %switch-2 ((110) case-3) ((105) case-4) ((118) case-5)
                               ((119) case-6) ((102) case-7) ((116) case-8) ((101 99) case-9)
                               (:default case-10))
                             case-3
                             (return-from switch-1 (dex-aget-wide operands 0))
                             case-4
                             (return-from switch-1 (dex-aget-wide operands 1))
                             case-5
                             (return-from switch-1 (dex-aget-wide operands 2))
                             case-6
                             (return-from switch-1 (dex-aget-wide operands 3))
                             case-7
                             (return-from switch-1 (dex-aget-wide operands 4))
                             case-8
                             (return-from switch-1 (dex-aget-wide operands 5))
                             case-9
                             (return-from switch-1 (dex-int-to-double 0))
                             case-10
                             (dex-throw (java-new "Ljava/lang/IllegalArgumentException;" "(~String;)V"
                                          (java-string "snx: plural rule operand " ("~String;" left) " in "
                                            ("~String;" relation)))))))))
            (let ((modulo (dex-invoke-virtual left "~String;" "indexOf" "(I)I" 37)))
              (when (dex-if-gtz modulo)
                (setq value (dex-rem-double value (dex-long-to-double (dex-invoke-static "~Long;" "parseLong"
                                                                        "(~String;)J" (dex-invoke-virtual
                                                                                        (dex-invoke-virtual
                                                                                          left "~String;"
                                                                                          "substring"
                                                                                          "(I)~String;" (dex-add-int
                                                                                                          modulo
                                                                                                          1))
                                                                                        "~String;" "trim"
                                                                                        "()~String;"))))))
              (let ((in 0))
                (java-for-each (item "[~String;" (dex-invoke-virtual
                                                   (dex-invoke-virtual relation "~String;" "substring"
                                                     "(I)~String;" (dex-add-int at (if (dex-if-nez not) 2 1)))
                                                   "~String;" "split" "(~String;)[~String;"
                                                   (dex-const-string ",")))
                  (let ((dots (dex-invoke-virtual item "~String;" "indexOf" "(~String;)I"
                                (dex-const-string ".."))))
                    (if (dex-if-ltz dots)
                      (setq in (dex-or-int in (b2i (dex-if-eqz (dex-cmpl-double value (dex-long-to-double (dex-invoke-static
                                                                                                            "~Long;"
                                                                                                            "parseLong"
                                                                                                            "(~String;)J" (dex-invoke-virtual
                                                                                                                            item
                                                                                                                            "~String;"
                                                                                                                            "trim"
                                                                                                                            "()~String;"))))))))
                      (setq in (dex-or-int in (b2i (and
                                                     (and
                                                       (dex-if-eqz (dex-cmpl-double value (dex-invoke-static
                                                                                            "~Math;" "floor"
                                                                                            "(D)D" value)))
                                                       (dex-if-gez (dex-cmpl-double value (dex-long-to-double (dex-invoke-static
                                                                                                                "~Long;"
                                                                                                                "parseLong"
                                                                                                                "(~String;)J" (dex-invoke-virtual
                                                                                                                                (dex-invoke-virtual
                                                                                                                                  item
                                                                                                                                  "~String;"
                                                                                                                                  "substring"
                                                                                                                                  "(II)~String;"
                                                                                                                                  0
                                                                                                                                  dots)
                                                                                                                                "~String;"
                                                                                                                                "trim"
                                                                                                                                "()~String;"))))))
                                                     (dex-if-lez (dex-cmpg-double value (dex-long-to-double (dex-invoke-static
                                                                                                              "~Long;"
                                                                                                              "parseLong"
                                                                                                              "(~String;)J" (dex-invoke-virtual
                                                                                                                              (dex-invoke-virtual
                                                                                                                                item
                                                                                                                                "~String;"
                                                                                                                                "substring"
                                                                                                                                "(I)~String;" (dex-add-int
                                                                                                                                                dots
                                                                                                                                                2))
                                                                                                                              "~String;"
                                                                                                                              "trim"
                                                                                                                              "()~String;"))))))))))))
                (java-return (b2i (dex-if-ne in not))))))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "DEFAULT" :self (java-new :self "(~String;)V" (dex-const-string "")))
    (java-sput "RULES" (java-array "[[~String;"
                         (java-array "[~String;" (dex-const-string "one: i = 0 or n = 1")
                           (dex-const-string "am as bn doi fa gu hi kn pcm zu"))
                         (java-array "[~String;" (dex-const-string "one: i = 0 or n = 1;few: n = 2..10")
                           (dex-const-string "shi"))
                         (java-array "[~String;" (dex-const-string "one: i = 0,1")
                           (dex-const-string "ff hy kab"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: i = 0,1;many: e = 0 and i != 0 and i % 1000000 = 0 and v = 0 or e != 0..5")
                           (dex-const-string "fr"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: i = 0..1;many: e = 0 and i != 0 and i % 1000000 = 0 and v = 0 or e != 0..5")
                           (dex-const-string "pt"))
                         (java-array "[~String;" (dex-const-string "one: i = 1 and v = 0")
                           (dex-const-string "ast de en et fi fy gl ia lij nl sc sv sw ur yi"))
                         (java-array "[~String;"
                           (dex-const-string "one: i = 1 and v = 0 or i = 0 and v != 0;two: i = 2 and v = 0")
                           (dex-const-string "he"))
                         (java-array "[~String;"
                           (dex-const-string "one: i = 1 and v = 0;few: i = 2..4 and v = 0;many: v != 0")
                           (dex-const-string "cs sk"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: i = 1 and v = 0;few: v != 0 or n = 0 or n != 1 and n % 100 = 1..19")
                           (dex-const-string "ro"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: i = 1 and v = 0;few: v = 0 and i % 10 = 2..4 and i % 100 != 12..14;many: v = 0 and i != 1 and i % 10 = 0..1 or v = 0 and i % 10 = 5..9 or v = 0 and i % 100 = 12..14")
                           (dex-const-string "pl"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: i = 1 and v = 0;many: e = 0 and i != 0 and i % 1000000 = 0 and v = 0 or e != 0..5")
                           (dex-const-string "ca it pt_PT vec"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: n % 10 = 1 and n % 100 != 11,71,91;two: n % 10 = 2 and n % 100 != 12,72,92;few: n % 10 = 3..4,9 and n % 100 != 10..19,70..79,90..99;many: n != 0 and n % 1000000 = 0")
                           (dex-const-string "br"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: n % 10 = 1 and n % 100 != 11..19;few: n % 10 = 2..9 and n % 100 != 11..19;many: f != 0")
                           (dex-const-string "lt"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: n % 10 = 1 and n % 100 != 11;few: n % 10 = 2..4 and n % 100 != 12..14;many: n % 10 = 0 or n % 10 = 5..9 or n % 100 = 11..14")
                           (dex-const-string "be"))
                         (java-array "[~String;" (dex-const-string "one: n = 0,1 or i = 0 and f = 1")
                           (dex-const-string "si"))
                         (java-array "[~String;" (dex-const-string "one: n = 0..1")
                           (dex-const-string "ak bho csw ln mg nso pa ti"))
                         (java-array "[~String;" (dex-const-string "one: n = 0..1 or n = 11..99")
                           (dex-const-string "tzm"))
                         (java-array "[~String;" (dex-const-string "one: n = 1")
                           (dex-const-string
                             "af asa az bem bez bg brx ce cgg chr ckb ee el eo eu fo fur gsw ha haw hu jgo jmc ka kk kkj kl ks ksb ku ky lb lg mas mgo ml mn mr nb nd ne nn nnh no nyn om or os ps rm rof rwk saq sd seh sn so sq st syr ta te teo tk tn tr ug uz vun wae xh xog"))
                         (java-array "[~String;" (dex-const-string "one: n = 1 or t != 0 and i = 0,1")
                           (dex-const-string "da"))
                         (java-array "[~String;"
                           (dex-const-string "one: n = 1,11;two: n = 2,12;few: n = 3..10,13..19")
                           (dex-const-string "gd"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: n = 1;two: n = 2;few: n = 0 or n % 100 = 3..10;many: n % 100 = 11..19")
                           (dex-const-string "mt"))
                         (java-array "[~String;"
                           (dex-const-string "one: n = 1;two: n = 2;few: n = 3..6;many: n = 7..10")
                           (dex-const-string "ga"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: n = 1;many: e = 0 and i != 0 and i % 1000000 = 0 and v = 0 or e != 0..5")
                           (dex-const-string "es"))
                         (java-array "[~String;" (dex-const-string "one: n = 1;two: n = 2")
                           (dex-const-string "naq sat se smn sms"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: t = 0 and i % 10 = 1 and i % 100 != 11 or t % 10 = 1 and t % 100 != 11")
                           (dex-const-string "is"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: v = 0 and i % 10 = 1 and i % 100 != 11 or f % 10 = 1 and f % 100 != 11")
                           (dex-const-string "mk"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: v = 0 and i % 10 = 1 and i % 100 != 11 or f % 10 = 1 and f % 100 != 11;few: v = 0 and i % 10 = 2..4 and i % 100 != 12..14 or f % 10 = 2..4 and f % 100 != 12..14")
                           (dex-const-string "bs hr sr"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: v = 0 and i % 10 = 1 and i % 100 != 11;few: v = 0 and i % 10 = 2..4 and i % 100 != 12..14;many: v = 0 and i % 10 = 0 or v = 0 and i % 10 = 5..9 or v = 0 and i % 100 = 11..14")
                           (dex-const-string "ru uk"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: v = 0 and i % 10 = 1;two: v = 0 and i % 10 = 2;few: v = 0 and i % 100 = 0,20,40,60,80;many: v != 0")
                           (dex-const-string "gv"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: v = 0 and i % 100 = 1 or f % 100 = 1;two: v = 0 and i % 100 = 2 or f % 100 = 2;few: v = 0 and i % 100 = 3..4 or f % 100 = 3..4")
                           (dex-const-string "dsb hsb"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: v = 0 and i % 100 = 1;two: v = 0 and i % 100 = 2;few: v = 0 and i % 100 = 3..4 or v != 0")
                           (dex-const-string "sl"))
                         (java-array "[~String;"
                           (dex-const-string
                             "one: v = 0 and i = 1,2,3 or v = 0 and i % 10 != 4,6,9 or v != 0 and f % 10 != 4,6,9")
                           (dex-const-string "ceb fil"))
                         (java-array "[~String;"
                           (dex-const-string
                             "zero: n % 10 = 0 or n % 100 = 11..19 or v = 2 and f % 100 = 11..19;one: n % 10 = 1 and n % 100 != 11 or v = 2 and f % 10 = 1 and f % 100 != 11 or v != 2 and f % 10 = 1")
                           (dex-const-string "lv"))
                         (java-array "[~String;" (dex-const-string "zero: n = 0;one: i = 0,1 and n != 0")
                           (dex-const-string "lag"))
                         (java-array "[~String;" (dex-const-string "zero: n = 0;one: n = 1")
                           (dex-const-string "blo ksh"))
                         (java-array "[~String;"
                           (dex-const-string
                             "zero: n = 0;one: n = 1;two: n % 100 = 2,22,42,62,82 or n % 1000 = 0 and n % 100000 = 1000..20000,40000,60000,80000 or n != 0 and n % 1000000 = 100000;few: n % 100 = 3,23,43,63,83;many: n != 1 and n % 100 = 1,21,41,61,81")
                           (dex-const-string "kw"))
                         (java-array "[~String;"
                           (dex-const-string
                             "zero: n = 0;one: n = 1;two: n = 2;few: n % 100 = 3..10;many: n % 100 = 11..99")
                           (dex-const-string "ar"))
                         (java-array "[~String;"
                           (dex-const-string "zero: n = 0;one: n = 1;two: n = 2;few: n = 3;many: n = 6")
                           (dex-const-string "cy"))))))
(java-class "~ULocale;"
  (:super "~Object;" :interfaces ("~Serializable;" "Ljava/lang/Comparable;") :access (:public :final)
    :source t)
  (:field "serialVersionUID" "J" (:private :static :final) 1)
  (:field "LIKELY" "~Map;" (:private :static :final))
  (:fields "~ULocale;" (:public :static :final) "ROOT" "ENGLISH" "US" "JAPANESE" "CHINESE")
  (:field "locale" "~Locale;" (:private :final))
  (:method "<init>" "(~Locale;)V" (locale) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "locale" locale))
  (:method "<init>" "(~String;)V" (locale-id) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Locale;)V"
      (dex-invoke-static "~Locale;" "forLanguageTag" "(~String;)~Locale;"
        (dex-invoke-virtual locale-id "~String;" "replace" "(CC)~String;" 95 45))))
  (:method "forLocale" "(~Locale;)~ULocale;" (loc) (:public :static)
    (java-return (if (dex-if-eqz loc) 0 (java-new :self "(~Locale;)V" loc))))
  (:method "forLanguageTag" "(~String;)~ULocale;" (language-tag) (:public :static)
    (java-return (java-new :self "(~Locale;)V"
                   (dex-invoke-static "~Locale;" "forLanguageTag" "(~String;)~Locale;" language-tag))))
  (:method "getDefault" "()~ULocale;" () (:public :static)
    (java-return (java-new :self "(~Locale;)V" (dex-invoke-static "~Locale;" "getDefault" "()~Locale;"))))
  (:get "toLocale" "locale")
  (:delegate "getLanguage" "()~String;" () "locale")
  (:delegate "getScript" "()~String;" () "locale")
  (:delegate "getCountry" "()~String;" () "locale")
  (:delegate "getVariant" "()~String;" () "locale")
  (:delegate "toLanguageTag" "()~String;" () "locale")
  (:method "addLikelySubtags" "(~ULocale;)~ULocale;" (loc) (:public :static)
    (let ((lang (java-self "getLanguage" loc)))
      (let ((script (java-self "getScript" loc)))
        (let ((region (java-self "getCountry" loc)))
          (let ((likely (dex-check-cast "[~String;"
                          (dex-invoke-interface (java-sget "LIKELY") "~Map;" "get" "(~Object;)~Object;"
                            (if (dex-if-nez (dex-invoke-virtual lang "~String;" "isEmpty" "()Z"))
                              (dex-const-string "en")
                              lang)))))
            (when (dex-if-eqz likely) (java-return loc))
            (when (and
                    (and
                      (dex-if-nez (dex-invoke-virtual lang "~String;" "equals" "(~Object;)Z"
                                    (dex-const-string "zh")))
                      (dex-if-nez (dex-invoke-virtual script "~String;" "isEmpty" "()Z")))
                    (or
                      (or
                        (dex-if-nez (dex-invoke-virtual region "~String;" "equals" "(~Object;)Z"
                                      (dex-const-string "TW")))
                        (dex-if-nez (dex-invoke-virtual region "~String;" "equals" "(~Object;)Z"
                                      (dex-const-string "HK"))))
                      (dex-if-nez (dex-invoke-virtual region "~String;" "equals" "(~Object;)Z"
                                    (dex-const-string "MO")))))
              (setq script (dex-const-string "Hant")))
            (let ((b (dex-invoke-virtual (java-new "~Locale$Builder;" "()V") "~Locale$Builder;" "setLocale"
                       "(~Locale;)~Locale$Builder;" (dex-iget-object loc :self "locale" "~Locale;"))))
              (when (dex-if-nez (dex-invoke-virtual lang "~String;" "isEmpty" "()Z"))
                (dex-invoke-virtual b "~Locale$Builder;" "setLanguage" "(~String;)~Locale$Builder;"
                  (dex-const-string "en")))
              (when (dex-if-nez (dex-invoke-virtual script "~String;" "isEmpty" "()Z"))
                (dex-invoke-virtual b "~Locale$Builder;" "setScript" "(~String;)~Locale$Builder;"
                  (dex-aget-object likely 0)))
              (when (dex-if-nez (dex-invoke-virtual region "~String;" "isEmpty" "()Z"))
                (dex-invoke-virtual b "~Locale$Builder;" "setRegion" "(~String;)~Locale$Builder;"
                  (if (and
                        (dex-if-nez (dex-invoke-virtual lang "~String;" "equals" "(~Object;)Z"
                                      (dex-const-string "zh")))
                        (dex-if-nez (dex-invoke-virtual (dex-const-string "Hant") "~String;" "equals"
                                      "(~Object;)Z" script)))
                    (dex-const-string "TW")
                    (dex-aget-object likely 1))))
              (java-return (java-new :self "(~Locale;)V"
                             (dex-invoke-virtual b "~Locale$Builder;" "build" "()~Locale;")))))))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((u 0))
      (block method
        (java-return (b2i (and
                            (java-instance u :self o)
                            (dex-if-nez (dex-invoke-virtual (java-field "locale") "~Locale;" "equals"
                                          "(~Object;)Z" (dex-iget-object u :self "locale" "~Locale;")))))))))
  (:delegate "hashCode" "()I" () "locale")
  (:delegate "toString" "()~String;" () "locale")
  (:method "compareTo" "(~ULocale;)I" (other) (:public)
    (java-return (dex-invoke-virtual (java-self "toString" this) "~String;" "compareTo" "(~String;)I"
                   (java-self "toString" other))))
  (:bridge "compareTo" "(~Object;)I" "(~ULocale;)I")
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "LIKELY" (dex-invoke-static "~Map;" "ofEntries" "([~Map$Entry;)~Map;"
                          (java-array "[~Map$Entry;"
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "ar")
                              (java-array "[~String;" (dex-const-string "Arab") (dex-const-string "EG")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "bn")
                              (java-array "[~String;" (dex-const-string "Beng") (dex-const-string "BD")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "de")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "DE")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "el")
                              (java-array "[~String;" (dex-const-string "Grek") (dex-const-string "GR")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "en")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "US")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "es")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "ES")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "fa")
                              (java-array "[~String;" (dex-const-string "Arab") (dex-const-string "IR")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "fr")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "FR")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "he")
                              (java-array "[~String;" (dex-const-string "Hebr") (dex-const-string "IL")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "hi")
                              (java-array "[~String;" (dex-const-string "Deva") (dex-const-string "IN")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "id")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "ID")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "it")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "IT")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "ja")
                              (java-array "[~String;" (dex-const-string "Jpan") (dex-const-string "JP")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "ko")
                              (java-array "[~String;" (dex-const-string "Kore") (dex-const-string "KR")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "nl")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "NL")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "pl")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "PL")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "pt")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "BR")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "ru")
                              (java-array "[~String;" (dex-const-string "Cyrl") (dex-const-string "RU")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "sv")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "SE")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "th")
                              (java-array "[~String;" (dex-const-string "Thai") (dex-const-string "TH")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "tr")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "TR")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "uk")
                              (java-array "[~String;" (dex-const-string "Cyrl") (dex-const-string "UA")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "vi")
                              (java-array "[~String;" (dex-const-string "Latn") (dex-const-string "VN")))
                            (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                              (dex-const-string "zh")
                              (java-array "[~String;" (dex-const-string "Hans") (dex-const-string "CN"))))))
    (dex-sput-object :self "ROOT"
      :self (java-new :self "(~Locale;)V" (dex-sget-object "~Locale;" "ROOT" "~Locale;")))
    (dex-sput-object :self "ENGLISH"
      :self (java-new :self "(~Locale;)V" (dex-sget-object "~Locale;" "ENGLISH" "~Locale;")))
    (dex-sput-object :self "US"
      :self (java-new :self "(~Locale;)V" (dex-sget-object "~Locale;" "US" "~Locale;")))
    (dex-sput-object :self "JAPANESE"
      :self (java-new :self "(~Locale;)V" (dex-sget-object "~Locale;" "JAPANESE" "~Locale;")))
    (dex-sput-object :self "CHINESE"
      :self (java-new :self "(~Locale;)V" (dex-sget-object "~Locale;" "CHINESE" "~Locale;")))))
