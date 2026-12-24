;;;; java_short.lisp - the short forms of src/os/android/defjava.lisp mean the long forms of the same class: each
;;;; JAVA-CLASS below, with every macro in it expanded, against the DEFJAVA forms tools/dexpar wrote before it had them
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; JAVA-DIFFERENCE and JAVA-EXPANDED are tools/dexpar/diff.lisp, which loads before this file.

(in-package :os.android)

(defparameter *java-short-count* 0)
(defparameter *java-short-fail* 0)

(defun java-check (short long)
  (setq *java-short-count* (+ *java-short-count* 1))
  (let ((d (java-difference long (java-expanded short))))
    (when d
      (setq *java-short-fail* (+ *java-short-fail* 1))
      (format t "FAIL ~A: ~S~%" (cadr short) d))))

(defun java-check-differ (what a b)
  "The comparison sees that A and B are not the same."
  (unless (java-difference a b)
    (setq *java-short-fail* (+ *java-short-fail* 1))
    (format t "FAIL ~A: no difference found~%" what)))

;;; Classes of src/os/android/java, short as the tool writes them now and long as it wrote them before, with the cast of
;;; a for-each's element (it had none).

(java-check
  '(java-class "Ljava/io/FilterOutputStream;"
     (:foreign 1)
     (:field "out" "Ljava/io/OutputStream;")
     (:todo "<init>" "(Ljava/io/OutputStream;)V" (a0) ()))
  '((defjava-class "Ljava/io/FilterOutputStream;" :foreign 1)
   (defjava-field "Ljava/io/FilterOutputStream;" "out" "Ljava/io/OutputStream;" :type :jobject)
   (defjava-todo "Ljava/io/FilterOutputStream;" "<init>" "(Ljava/io/OutputStream;)V" :ret :void :args
     ((a0 :jobject)))))

(java-check
  '(java-class "Landroid/graphics/ImageDecoder$3;"
     (:super "Landroid/graphics/ImageDecoder$Source;" :source "android/graphics/ImageDecoder.java")
     (:field "val$file" "Ljava/io/File;" (:final :synthetic))
     (:method "<init>" "(Ljava/io/File;)V" (file) (:constructor)
       (java-set-field "val$file" "Ljava/io/File;" file)
       (dex-invoke-direct this "Landroid/graphics/ImageDecoder$Source;" "<init>" "()V"))
     (:method "open" "()Ljava/io/InputStream;" () ()
       (java-return (java-new "Ljava/io/FileInputStream;" "(Ljava/io/File;)V"
                      (java-field "val$file" "Ljava/io/File;")))))
  '((defjava-class "Landroid/graphics/ImageDecoder$3;" :super "Landroid/graphics/ImageDecoder$Source;" :source
     "android/graphics/ImageDecoder.java")
   (defjava-field "Landroid/graphics/ImageDecoder$3;" "val$file" "Ljava/io/File;" :type :jobject :access
     (:final :synthetic))
   (defjava "Landroid/graphics/ImageDecoder$3;" "<init>" "(Ljava/io/File;)V" :ret :void :args
     ((file :jobject))
     :access (:constructor)
     (block method
       (dex-iput-object this "Landroid/graphics/ImageDecoder$3;" "val$file" "Ljava/io/File;" file)
       (dex-invoke-direct this "Landroid/graphics/ImageDecoder$Source;" "<init>" "()V")))
   (defjava "Landroid/graphics/ImageDecoder$3;" "open" "()Ljava/io/InputStream;" :ret :jobject :args
     ()
     (block method
       (return-from method
         (let
           ((%new-1 (dex-new-instance "Ljava/io/FileInputStream;")))
           (dex-invoke-direct %new-1 "Ljava/io/FileInputStream;" "<init>" "(Ljava/io/File;)V"
             (dex-iget-object this "Landroid/graphics/ImageDecoder$3;" "val$file" "Ljava/io/File;"))
           %new-1))))))

(java-check
  '(java-class "Landroid/location/LocationListener;"
     (:super "Ljava/lang/Object;" :access (:public :abstract :interface)
       :source "android/location/LocationListener.java")
     (:method "onLocationChanged" "(Landroid/location/Location;)V" (location) (:public :abstract))
     (:method "onLocationChanged" "(Ljava/util/List;)V" (locations) (:public)
       (java-for-each (l "Ljava/util/List;" locations :as "Landroid/location/Location;")
         (dex-invoke-interface this :self "onLocationChanged" "(Landroid/location/Location;)V" l)))
     (:method "onFlushComplete" "(I)V" (request-code) (:public))
     (:method "onStatusChanged" "(Ljava/lang/String;ILandroid/os/Bundle;)V" (provider status extras) (:public))
     (:method "onProviderEnabled" "(Ljava/lang/String;)V" (provider) (:public))
     (:method "onProviderDisabled" "(Ljava/lang/String;)V" (provider) (:public)))
  '((defjava-class "Landroid/location/LocationListener;" :super "Ljava/lang/Object;" :access
     (:public :abstract :interface)
     :source "android/location/LocationListener.java")
   (defjava "Landroid/location/LocationListener;" "onLocationChanged" "(Landroid/location/Location;)V" :ret :void
     :args ((location :jobject))
     :access (:public :abstract))
   (defjava "Landroid/location/LocationListener;" "onLocationChanged" "(Ljava/util/List;)V" :ret :void :args
     ((locations :jobject))
     :access (:public)
     (block method
       (let
         ((%iterator-3 (dex-invoke-interface locations "Ljava/util/List;" "iterator" "()Ljava/util/Iterator;"))
           (l 0))
         (block break-1
           (loop
             (unless
               (dex-if-nez (dex-invoke-interface %iterator-3 "Ljava/util/Iterator;" "hasNext" "()Z"))
               (return-from break-1))
             (setq l (dex-check-cast "Landroid/location/Location;"
                       (dex-invoke-interface %iterator-3 "Ljava/util/Iterator;" "next" "()Ljava/lang/Object;")))
             (block continue-2
               (dex-invoke-interface this "Landroid/location/LocationListener;" "onLocationChanged"
                 "(Landroid/location/Location;)V"
                 l)))))))
   (defjava "Landroid/location/LocationListener;" "onFlushComplete" "(I)V" :ret :void :args
     ((request-code :jint))
     :access (:public)
     (block method))
   (defjava "Landroid/location/LocationListener;" "onStatusChanged" "(Ljava/lang/String;ILandroid/os/Bundle;)V"
     :ret :void
     :args ((provider :jstring) (status :jint) (extras :jobject))
     :access (:public)
     (block method))
   (defjava "Landroid/location/LocationListener;" "onProviderEnabled" "(Ljava/lang/String;)V" :ret :void :args
     ((provider :jstring))
     :access (:public)
     (block method))
   (defjava "Landroid/location/LocationListener;" "onProviderDisabled" "(Ljava/lang/String;)V" :ret :void :args
     ((provider :jstring))
     :access (:public)
     (block method))))

(java-check
  '(java-class "Landroid/os/ext/SdkExtensions;"
     (:super "Ljava/lang/Object;" :access (:public) :source "android/os/ext/SdkExtensions.java")
     (:field "AD_SERVICES" "I" (:public :static :final) 1000000)
     (:method "<init>" "()V" () (:private :constructor)
       (dex-invoke-direct this "Ljava/lang/Object;" "<init>" "()V"))
     (:method "getExtensionVersion" "(I)I" (extension) (:public :static)
       (when (dex-if-lt extension 30)
         (dex-throw (java-new "Ljava/lang/IllegalArgumentException;" "(Ljava/lang/String;)V"
                      (java-string "not a valid extension: " ("I" extension)))))
       (java-return 0))
     (:method "getAllExtensionVersions" "()Ljava/util/Map;" () (:public :static)
       (java-return (dex-invoke-static "Ljava/util/Collections;" "emptyMap" "()Ljava/util/Map;"))))
  '((defjava-class "Landroid/os/ext/SdkExtensions;" :super "Ljava/lang/Object;" :access
     (:public)
     :source "android/os/ext/SdkExtensions.java")
   (defjava-field "Landroid/os/ext/SdkExtensions;" "AD_SERVICES" "I" :type :jint :access
     (:public :static :final)
     :value 1000000)
   (defjava "Landroid/os/ext/SdkExtensions;" "<init>" "()V" :ret :void :args
     ()
     :access (:private :constructor)
     (block method (dex-invoke-direct this "Ljava/lang/Object;" "<init>" "()V")))
   (defjava "Landroid/os/ext/SdkExtensions;" "getExtensionVersion" "(I)I" :ret :jint :args
     ((extension :jint))
     :access (:public :static)
     (block method
       (when
         (dex-if-lt extension 30)
         (dex-throw
           (let
             ((%new-2 (dex-new-instance "Ljava/lang/IllegalArgumentException;")))
             (dex-invoke-direct %new-2 "Ljava/lang/IllegalArgumentException;" "<init>" "(Ljava/lang/String;)V"
               (let
                 ((%builder-1 (dex-new-instance "Ljava/lang/StringBuilder;")))
                 (dex-invoke-direct %builder-1 "Ljava/lang/StringBuilder;" "<init>" "()V")
                 (dex-invoke-virtual %builder-1 "Ljava/lang/StringBuilder;" "append"
                   "(Ljava/lang/String;)Ljava/lang/StringBuilder;"
                   (dex-const-string "not a valid extension: "))
                 (dex-invoke-virtual %builder-1 "Ljava/lang/StringBuilder;" "append"
                   "(I)Ljava/lang/StringBuilder;"
                   extension)
                 (dex-invoke-virtual %builder-1 "Ljava/lang/StringBuilder;" "toString" "()Ljava/lang/String;")))
             %new-2)))
       (return-from method 0)))
   (defjava "Landroid/os/ext/SdkExtensions;" "getAllExtensionVersions" "()Ljava/util/Map;" :ret :jobject :args
     ()
     :access (:public :static)
     (block method
       (return-from method (dex-invoke-static "Ljava/util/Collections;" "emptyMap" "()Ljava/util/Map;"))))))

(java-check
  '(java-class "Landroid/opengl/EGLConfig;"
     (:super "Landroid/opengl/EGLObjectHandle;" :access (:public) :source "android/opengl/EGLConfig.java")
     (:method "<init>" "(J)V" (handle) (:constructor)
       (dex-invoke-direct this "Landroid/opengl/EGLObjectHandle;" "<init>" "(J)V" handle))
     (:method "equals" "(Ljava/lang/Object;)Z" (o) (:public)
       :form
       (let ((e 0))
         (block method
           (java-return (b2i (and
                               (let ((%object-1 o))
                                 (and
                                   (dex-if-nez (dex-instance-of %object-1 :self))
                                   (progn (setq e (dex-check-cast :self %object-1)) t)))
                               (dex-if-eqz (dex-cmp-long (dex-invoke-virtual e :self "getNativeHandle" "()J")
                                             (dex-invoke-virtual this :self "getNativeHandle" "()J"))))))))))
  '((defjava-class "Landroid/opengl/EGLConfig;" :super "Landroid/opengl/EGLObjectHandle;" :access
     (:public)
     :source "android/opengl/EGLConfig.java")
   (defjava "Landroid/opengl/EGLConfig;" "<init>" "(J)V" :ret :void :args
     ((handle :jlong))
     :access (:constructor)
     (block method (dex-invoke-direct this "Landroid/opengl/EGLObjectHandle;" "<init>" "(J)V" handle)))
   (defjava "Landroid/opengl/EGLConfig;" "equals" "(Ljava/lang/Object;)Z" :ret :jboolean :args
     ((o :jobject))
     :access (:public)
     (let
       ((e 0))
       (block method
         (return-from method
           (b2i
             (and
               (let
                 ((%object-1 o))
                 (and
                   (dex-if-nez (dex-instance-of %object-1 "Landroid/opengl/EGLConfig;"))
                   (progn (setq e (dex-check-cast "Landroid/opengl/EGLConfig;" %object-1)) t)))
               (dex-if-eqz
                 (dex-cmp-long
                   (dex-invoke-virtual e "Landroid/opengl/EGLConfig;" "getNativeHandle" "()J")
                   (dex-invoke-virtual this "Landroid/opengl/EGLConfig;" "getNativeHandle" "()J")))))))))))

(java-check
  '(java-class "Lsnx/android/opengl/Egl10$Config;"
     (:super "Ljavax/microedition/khronos/egl/EGLConfig;" :access (:private :static :final)
       :source "snx/android/opengl/Egl10.java" :outer "Lsnx/android/opengl/Egl10;")
     (:field "h" "J" (:final))
     (:method "<init>" "(J)V" (h) (:constructor)
       (dex-invoke-direct this "Ljavax/microedition/khronos/egl/EGLConfig;" "<init>" "()V")
       (java-set-field "h" "J" h)))
  '((defjava-class "Lsnx/android/opengl/Egl10$Config;" :super "Ljavax/microedition/khronos/egl/EGLConfig;" :access
     (:private :static :final)
     :source "snx/android/opengl/Egl10.java"
     :outer "Lsnx/android/opengl/Egl10;")
   (defjava-field "Lsnx/android/opengl/Egl10$Config;" "h" "J" :type :jlong :access (:final))
   (defjava "Lsnx/android/opengl/Egl10$Config;" "<init>" "(J)V" :ret :void :args
     ((h :jlong))
     :access (:constructor)
     (block method
       (dex-invoke-direct this "Ljavax/microedition/khronos/egl/EGLConfig;" "<init>" "()V")
       (dex-iput-wide this "Lsnx/android/opengl/Egl10$Config;" "h" "J" h)))))

(java-check
  '(java-class "Landroid/text/TextDirectionHeuristics$Heuristic;"
     (:super "Ljava/lang/Record;" :interfaces ("Landroid/text/TextDirectionHeuristic;")
       :access (:private :static :final) :source "android/text/TextDirectionHeuristics.java"
       :outer "Landroid/text/TextDirectionHeuristics;")
     (:field "kind" "I" (:private :final))
     (:field "fallback" "Z" (:private :final))
     (:method "<init>" "(IZ)V" (kind fallback) (:private :constructor)
       (dex-invoke-direct this "Ljava/lang/Record;" "<init>" "()V"))
     (:method "isRtl" "([CII)Z" (array start count) (:public)
       (java-return (dex-invoke-virtual this :self "isRtl" "(Ljava/lang/CharSequence;II)Z"
                      (java-new "Ljava/lang/String;" "([CII)V" array start count) 0 count)))
     (:method "isRtl" "(Ljava/lang/CharSequence;II)Z" (cs start count) (:public)
       (block break-1
         (let ((%switch-2 (java-field "kind" "I")))
           (tagbody
             (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((2) case-5) (:default case-9))
             case-3
             (java-return 0)
             case-4
             (java-return 1)
             case-5
             (let* ((i start))
               (java-loop ((dex-if-lt i (dex-add-int start count)) (setq i (dex-add-int i 1)))
                 (when (dex-if-nez (dex-invoke-static "Landroid/text/TextDirectionHeuristics;" "rtl" "(C)Z"
                                     (dex-invoke-interface cs "Ljava/lang/CharSequence;" "charAt" "(I)C" i)))
                   (java-return 1))))
             (java-return (java-field "fallback" "Z"))
             case-9
             (let* ((i-2 start))
               (java-loop ((dex-if-lt i-2 (dex-add-int start count)) (setq i-2 (dex-add-int i-2 1)))
                 (let ((c (dex-invoke-interface cs "Ljava/lang/CharSequence;" "charAt" "(I)C" i-2)))
                   (when (dex-if-nez (dex-invoke-static "Landroid/text/TextDirectionHeuristics;" "rtl" "(C)Z" c))
                     (java-return 1))
                   (when (dex-if-nez (dex-invoke-static "Landroid/text/TextDirectionHeuristics;" "ltr" "(C)Z" c))
                     (java-return 0)))))
             (java-return (java-field "fallback" "Z")))))))
  '((defjava-class "Landroid/text/TextDirectionHeuristics$Heuristic;" :super "Ljava/lang/Record;" :interfaces
     ("Landroid/text/TextDirectionHeuristic;")
     :access (:private :static :final)
     :source "android/text/TextDirectionHeuristics.java"
     :outer "Landroid/text/TextDirectionHeuristics;")
   (defjava-field "Landroid/text/TextDirectionHeuristics$Heuristic;" "kind" "I" :type :jint :access
     (:private :final))
   (defjava-field "Landroid/text/TextDirectionHeuristics$Heuristic;" "fallback" "Z" :type :jboolean :access
     (:private :final))
   (defjava "Landroid/text/TextDirectionHeuristics$Heuristic;" "<init>" "(IZ)V" :ret :void :args
     ((kind :jint) (fallback :jboolean))
     :access (:private :constructor)
     (block method (dex-invoke-direct this "Ljava/lang/Record;" "<init>" "()V")))
   (defjava "Landroid/text/TextDirectionHeuristics$Heuristic;" "isRtl" "([CII)Z" :ret :jboolean :args
     ((array :jarray) (start :jint) (count :jint))
     :access (:public)
     (block method
       (return-from method
         (dex-invoke-virtual this "Landroid/text/TextDirectionHeuristics$Heuristic;" "isRtl"
           "(Ljava/lang/CharSequence;II)Z"
           (let
             ((%new-1 (dex-new-instance "Ljava/lang/String;")))
             (dex-invoke-direct %new-1 "Ljava/lang/String;" "<init>" "([CII)V" array start count)
             %new-1)
           0
           count))))
   (defjava "Landroid/text/TextDirectionHeuristics$Heuristic;" "isRtl" "(Ljava/lang/CharSequence;II)Z" :ret
     :jboolean :args
     ((cs :jobject) (start :jint) (count :jint))
     :access (:public)
     (block method
       (block break-1
         (let
           ((%switch-2 (dex-iget this "Landroid/text/TextDirectionHeuristics$Heuristic;" "kind" "I")))
           (tagbody
             (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((2) case-5) (:default case-9))
             case-3
             (return-from method 0)
             case-4
             (return-from method 1)
             case-5
             (let*
               ((i start))
               (block break-6
                 (loop
                   (unless (dex-if-lt i (dex-add-int start count)) (return-from break-6))
                   (block continue-7
                     (when
                       (dex-if-nez
                         (dex-invoke-static "Landroid/text/TextDirectionHeuristics;" "rtl" "(C)Z"
                           (dex-invoke-interface cs "Ljava/lang/CharSequence;" "charAt" "(I)C" i)))
                       (return-from method 1)))
                   (setq i (dex-add-int i 1)))))
             (return-from method
               (dex-iget-boolean this "Landroid/text/TextDirectionHeuristics$Heuristic;" "fallback" "Z"))
             case-9
             (let*
               ((i-2 start))
               (block break-10
                 (loop
                   (unless (dex-if-lt i-2 (dex-add-int start count)) (return-from break-10))
                   (block continue-11
                     (let
                       ((c (dex-invoke-interface cs "Ljava/lang/CharSequence;" "charAt" "(I)C" i-2)))
                       (when
                         (dex-if-nez (dex-invoke-static "Landroid/text/TextDirectionHeuristics;" "rtl" "(C)Z" c))
                         (return-from method 1))
                       (when
                         (dex-if-nez (dex-invoke-static "Landroid/text/TextDirectionHeuristics;" "ltr" "(C)Z" c))
                         (return-from method 0))))
                   (setq i-2 (dex-add-int i-2 1)))))
             (return-from method
               (dex-iget-boolean this "Landroid/text/TextDirectionHeuristics$Heuristic;" "fallback" "Z")))))))))

(java-check
  '(java-class "Landroid/util/StateSet;"
     (:super "Ljava/lang/Object;" :access (:public) :source "android/util/StateSet.java")
     (:field "WILD_CARD" "[I" (:public :static :final))
     (:field "NOTHING" "[I" (:public :static :final))
     (:method "<init>" "()V" () (:public :constructor)
       (dex-invoke-direct this "Ljava/lang/Object;" "<init>" "()V"))
     (:method "isWildCard" "([I)Z" (state-set-or-spec) (:public :static)
       (java-return (b2i (or
                           (dex-if-eqz (dex-array-length state-set-or-spec))
                           (dex-if-eqz (dex-aget state-set-or-spec 0))))))
     (:method "stateSetMatches" "([I[I)Z" (spec state-set) (:public :static)
       (when (dex-if-eqz state-set)
         (java-return (b2i (or
                             (dex-if-eqz spec)
                             (dex-if-nez (dex-invoke-static :self "isWildCard" "([I)Z" spec))))))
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
       (java-return (dex-invoke-static "Ljava/util/Arrays;" "copyOf" "([II)[I" states new-size)))
     (:method "dump" "([I)Ljava/lang/String;" (states) (:public :static)
       (java-return (dex-invoke-static "Ljava/util/Arrays;" "toString" "([I)Ljava/lang/String;" states)))
     (:method "<clinit>" "()V" () (:static :constructor)
       (dex-sput-object :self "WILD_CARD" "[I" (dex-new-array "[I" 0))
       (dex-sput-object :self "NOTHING" "[I" (java-array "[I" 0))))
  '((defjava-class "Landroid/util/StateSet;" :super "Ljava/lang/Object;" :access
     (:public)
     :source "android/util/StateSet.java")
   (defjava-field "Landroid/util/StateSet;" "WILD_CARD" "[I" :type :jarray :access (:public :static :final))
   (defjava-field "Landroid/util/StateSet;" "NOTHING" "[I" :type :jarray :access (:public :static :final))
   (defjava "Landroid/util/StateSet;" "<init>" "()V" :ret :void :args
     ()
     :access (:public :constructor)
     (block method (dex-invoke-direct this "Ljava/lang/Object;" "<init>" "()V")))
   (defjava "Landroid/util/StateSet;" "isWildCard" "([I)Z" :ret :jboolean :args
     ((state-set-or-spec :jarray))
     :access (:public :static)
     (block method
       (return-from method
         (b2i (or (dex-if-eqz (dex-array-length state-set-or-spec)) (dex-if-eqz (dex-aget state-set-or-spec 0)))))))
   (defjava "Landroid/util/StateSet;" "stateSetMatches" "([I[I)Z" :ret :jboolean :args
     ((spec :jarray) (state-set :jarray))
     :access (:public :static)
     (block method
       (when
         (dex-if-eqz state-set)
         (return-from method
           (b2i
             (or
               (dex-if-eqz spec)
               (dex-if-nez (dex-invoke-static "Landroid/util/StateSet;" "isWildCard" "([I)Z" spec))))))
       (let
         ((%array-7 spec) (%i-8 0) (s 0))
         (block break-1
           (loop
             (unless (dex-if-lt %i-8 (dex-array-length %array-7)) (return-from break-1))
             (setq s (dex-aget %array-7 %i-8))
             (block continue-2
               (progn
                 (when (dex-if-eqz s) (return-from method 1))
                 (let
                   ((must-match (b2i (dex-if-gtz s))))
                   (let
                     ((found 0))
                     (let
                       ((want (if (dex-if-nez must-match) s (dex-neg-int s))))
                       (let
                         ((%array-5 state-set) (%i-6 0) (t% 0))
                         (block break-3
                           (loop
                             (unless (dex-if-lt %i-6 (dex-array-length %array-5)) (return-from break-3))
                             (setq t% (dex-aget %array-5 %i-6))
                             (block continue-4
                               (progn
                                 (when (dex-if-eqz t%) (return-from break-3))
                                 (when (dex-if-eq t% want) (progn (setq found 1) (return-from break-3)))))
                             (setq %i-6 (dex-add-int %i-6 1)))))
                       (when (dex-if-ne found must-match) (return-from method 0)))))))
             (setq %i-8 (dex-add-int %i-8 1)))))
       (return-from method 1)))
   (defjava "Landroid/util/StateSet;" "stateSetMatches" "([II)Z" :ret :jboolean :args
     ((spec :jarray) (state :jint))
     :access (:public :static)
     (block method
       (let
         ((%array-3 spec) (%i-4 0) (s 0))
         (block break-1
           (loop
             (unless (dex-if-lt %i-4 (dex-array-length %array-3)) (return-from break-1))
             (setq s (dex-aget %array-3 %i-4))
             (block continue-2
               (progn
                 (when (dex-if-eqz s) (return-from method 1))
                 (when
                   (dex-if-nez
                     (if (dex-if-gtz s) (b2i (dex-if-ne state s)) (b2i (dex-if-eq state (dex-neg-int s)))))
                   (return-from method 0))))
             (setq %i-4 (dex-add-int %i-4 1)))))
       (return-from method 1)))
   (defjava "Landroid/util/StateSet;" "trimStateSet" "([II)[I" :ret :jarray :args
     ((states :jarray) (new-size :jint))
     :access (:public :static)
     (block method
       (when (dex-if-eq (dex-array-length states) new-size) (return-from method states))
       (return-from method (dex-invoke-static "Ljava/util/Arrays;" "copyOf" "([II)[I" states new-size))))
   (defjava "Landroid/util/StateSet;" "dump" "([I)Ljava/lang/String;" :ret :jstring :args
     ((states :jarray))
     :access (:public :static)
     (block method
       (return-from method (dex-invoke-static "Ljava/util/Arrays;" "toString" "([I)Ljava/lang/String;" states))))
   (defjava "Landroid/util/StateSet;" "<clinit>" "()V" :ret :void :args
     ()
     :access (:static :constructor)
     (block method
       (dex-sput-object "Landroid/util/StateSet;" "WILD_CARD" "[I" (dex-new-array "[I" 0))
       (dex-sput-object "Landroid/util/StateSet;" "NOTHING" "[I"
         (let ((%array-1 (dex-new-array "[I" 1))) (dex-aput %array-1 0 0) %array-1))))))

(java-check
  '(java-class "Landroid/net/http/SslCertificate$DName;"
     (:super "Ljava/lang/Object;" :access (:public) :source "android/net/http/SslCertificate.java"
       :outer "Landroid/net/http/SslCertificate;")
     (:field "this$0" "Landroid/net/http/SslCertificate;" (:final :synthetic))
     (:field "dn" "Ljava/lang/String;" (:private :final))
     (:field "cn" "Ljava/lang/String;" (:private :final))
     (:field "o" "Ljava/lang/String;" (:private :final))
     (:field "u" "Ljava/lang/String;" (:private :final))
     (:method "<init>" "(Landroid/net/http/SslCertificate;Ljava/lang/String;)V" (%outer d-name)
         (:public :constructor)
       (java-set-field "this$0" "Landroid/net/http/SslCertificate;" %outer)
       (dex-invoke-direct this "Ljava/lang/Object;" "<init>" "()V")
       (java-set-field "dn" "Ljava/lang/String;" (if (dex-if-nez d-name) d-name (dex-const-string "")))
       (let ((c (dex-const-string "")))
         (let ((org (dex-const-string "")))
           (let ((unit (dex-const-string "")))
             (java-for-each (part "[Ljava/lang/String;"
                              (dex-invoke-virtual (java-field "dn" "Ljava/lang/String;") "Ljava/lang/String;"
                                "split" "(Ljava/lang/String;)[Ljava/lang/String;" (dex-const-string ",")))
               (let ((kv (dex-invoke-virtual
                           (dex-invoke-virtual part "Ljava/lang/String;" "trim" "()Ljava/lang/String;")
                           "Ljava/lang/String;" "split" "(Ljava/lang/String;I)[Ljava/lang/String;"
                           (dex-const-string "=") 2)))
                 (when (dex-if-ne (dex-array-length kv) 2) (return-from continue))
                 (block break-3
                   (let ((%switch-4 (dex-invoke-virtual
                                      (dex-invoke-virtual (dex-aget-object kv 0) "Ljava/lang/String;" "trim"
                                        "()Ljava/lang/String;") "Ljava/lang/String;" "toUpperCase"
                                      "()Ljava/lang/String;")))
                     (tagbody
                       (dex-string-switch %switch-4 (("CN") case-5) (("O") case-6) (("OU") case-7)
                         (:default case-8))
                       case-5
                       (setq c (dex-invoke-virtual (dex-aget-object kv 1) "Ljava/lang/String;" "trim"
                                 "()Ljava/lang/String;"))
                       (return-from break-3)
                       case-6
                       (setq org (dex-invoke-virtual (dex-aget-object kv 1) "Ljava/lang/String;" "trim"
                                   "()Ljava/lang/String;"))
                       (return-from break-3)
                       case-7
                       (setq unit (dex-invoke-virtual (dex-aget-object kv 1) "Ljava/lang/String;" "trim"
                                    "()Ljava/lang/String;"))
                       (return-from break-3)
                       case-8
                       (return-from break-3))))))
             (java-set-field "cn" "Ljava/lang/String;" c)
             (java-set-field "o" "Ljava/lang/String;" org)
             (java-set-field "u" "Ljava/lang/String;" unit)))))
     (:method "getDName" "()Ljava/lang/String;" () (:public)
       (java-return (java-field "dn" "Ljava/lang/String;")))
     (:method "getCName" "()Ljava/lang/String;" () (:public)
       (java-return (java-field "cn" "Ljava/lang/String;")))
     (:method "getOName" "()Ljava/lang/String;" () (:public) (java-return (java-field "o" "Ljava/lang/String;")))
     (:method "getUName" "()Ljava/lang/String;" () (:public) (java-return (java-field "u" "Ljava/lang/String;"))))
  '((defjava-class "Landroid/net/http/SslCertificate$DName;" :super "Ljava/lang/Object;" :access
     (:public)
     :source "android/net/http/SslCertificate.java"
     :outer "Landroid/net/http/SslCertificate;")
   (defjava-field "Landroid/net/http/SslCertificate$DName;" "this$0" "Landroid/net/http/SslCertificate;" :type
     :jobject :access
     (:final :synthetic))
   (defjava-field "Landroid/net/http/SslCertificate$DName;" "dn" "Ljava/lang/String;" :type :jstring :access
     (:private :final))
   (defjava-field "Landroid/net/http/SslCertificate$DName;" "cn" "Ljava/lang/String;" :type :jstring :access
     (:private :final))
   (defjava-field "Landroid/net/http/SslCertificate$DName;" "o" "Ljava/lang/String;" :type :jstring :access
     (:private :final))
   (defjava-field "Landroid/net/http/SslCertificate$DName;" "u" "Ljava/lang/String;" :type :jstring :access
     (:private :final))
   (defjava "Landroid/net/http/SslCertificate$DName;" "<init>"
     "(Landroid/net/http/SslCertificate;Ljava/lang/String;)V"
     :ret :void
     :args ((%outer :jobject) (d-name :jstring))
     :access (:public :constructor)
     (block method
       (dex-iput-object this "Landroid/net/http/SslCertificate$DName;" "this$0"
         "Landroid/net/http/SslCertificate;"
         %outer)
       (dex-invoke-direct this "Ljava/lang/Object;" "<init>" "()V")
       (dex-iput-object this "Landroid/net/http/SslCertificate$DName;" "dn" "Ljava/lang/String;"
         (if (dex-if-nez d-name) d-name (dex-const-string "")))
       (let
         ((c (dex-const-string "")))
         (let
           ((org (dex-const-string "")))
           (let
             ((unit (dex-const-string "")))
             (let
               ((%array-9 (dex-invoke-virtual (dex-iget-object this "Landroid/net/http/SslCertificate$DName;" "dn" "Ljava/lang/String;") "Ljava/lang/String;" "split" "(Ljava/lang/String;)[Ljava/lang/String;" (dex-const-string ",")))
                 (%i-10 0)
                 (part 0))
               (block break-1
                 (loop
                   (unless (dex-if-lt %i-10 (dex-array-length %array-9)) (return-from break-1))
                   (setq part (dex-aget-object %array-9 %i-10))
                   (block continue-2
                     (let
                       ((kv (dex-invoke-virtual (dex-invoke-virtual part "Ljava/lang/String;" "trim" "()Ljava/lang/String;") "Ljava/lang/String;" "split" "(Ljava/lang/String;I)[Ljava/lang/String;" (dex-const-string "=") 2)))
                       (when (dex-if-ne (dex-array-length kv) 2) (return-from continue-2))
                       (block break-3
                         (let
                           ((%switch-4 (dex-invoke-virtual (dex-invoke-virtual (dex-aget-object kv 0) "Ljava/lang/String;" "trim" "()Ljava/lang/String;") "Ljava/lang/String;" "toUpperCase" "()Ljava/lang/String;")))
                           (tagbody
                             (dex-string-switch %switch-4
                               (("CN") case-5)
                               (("O") case-6)
                               (("OU") case-7)
                               (:default case-8))
                             case-5
                             (setq c
                               (dex-invoke-virtual
                                 (dex-aget-object kv 1)
                                 "Ljava/lang/String;"
                                 "trim"
                                 "()Ljava/lang/String;"))
                             (return-from break-3)
                             case-6
                             (setq org
                               (dex-invoke-virtual
                                 (dex-aget-object kv 1)
                                 "Ljava/lang/String;"
                                 "trim"
                                 "()Ljava/lang/String;"))
                             (return-from break-3)
                             case-7
                             (setq unit
                               (dex-invoke-virtual
                                 (dex-aget-object kv 1)
                                 "Ljava/lang/String;"
                                 "trim"
                                 "()Ljava/lang/String;"))
                             (return-from break-3)
                             case-8
                             (return-from break-3))))))
                   (setq %i-10 (dex-add-int %i-10 1)))))
             (dex-iput-object this "Landroid/net/http/SslCertificate$DName;" "cn" "Ljava/lang/String;" c)
             (dex-iput-object this "Landroid/net/http/SslCertificate$DName;" "o" "Ljava/lang/String;" org)
             (dex-iput-object this "Landroid/net/http/SslCertificate$DName;" "u" "Ljava/lang/String;" unit))))))
   (defjava "Landroid/net/http/SslCertificate$DName;" "getDName" "()Ljava/lang/String;" :ret :jstring :args
     ()
     :access (:public)
     (block method
       (return-from method
         (dex-iget-object this "Landroid/net/http/SslCertificate$DName;" "dn" "Ljava/lang/String;"))))
   (defjava "Landroid/net/http/SslCertificate$DName;" "getCName" "()Ljava/lang/String;" :ret :jstring :args
     ()
     :access (:public)
     (block method
       (return-from method
         (dex-iget-object this "Landroid/net/http/SslCertificate$DName;" "cn" "Ljava/lang/String;"))))
   (defjava "Landroid/net/http/SslCertificate$DName;" "getOName" "()Ljava/lang/String;" :ret :jstring :args
     ()
     :access (:public)
     (block method
       (return-from method
         (dex-iget-object this "Landroid/net/http/SslCertificate$DName;" "o" "Ljava/lang/String;"))))
   (defjava "Landroid/net/http/SslCertificate$DName;" "getUName" "()Ljava/lang/String;" :ret :jstring :args
     ()
     :access (:public)
     (block method
       (return-from method
         (dex-iget-object this "Landroid/net/http/SslCertificate$DName;" "u" "Ljava/lang/String;"))))))

;;; What those have not: an iterator called on a class, a field of the class's own type, arrays of small and wide
;;; elements, a jump out of an inner loop, a pattern variable.
(java-check
  '(java-class "Lp/C;"
     (:super "Ljava/lang/Object;")
     (:field "next" "Lp/C;")
     (:method "f" "(Ljava/util/ArrayList;)Lp/C;" (l) (:static)
       (java-for-each (c "Ljava/util/ArrayList;" l :by dex-invoke-virtual) (f (java-array "[B" 1 2)) (f (java-array "[J")))
       (block break-1
         (loop (block continue-2 (java-loop (t) (return-from break-1)))))
       (java-return (java-field "next" :self)))
     (:method "g" "(Ljava/lang/Object;)Z" (o) ()
       :form (let ((c 0)) (block method (java-return (b2i (java-instance c :self o)))))))
  '((defjava-class "Lp/C;" :super "Ljava/lang/Object;")
    (defjava-field "Lp/C;" "next" "Lp/C;" :type :jobject)
    (defjava "Lp/C;" "f" "(Ljava/util/ArrayList;)Lp/C;" :ret :jobject :args ((l :jobject)) :access (:static)
      (block method
        (let ((%iterator-5 (dex-invoke-virtual l "Ljava/util/ArrayList;" "iterator" "()Ljava/util/Iterator;")) (c 0))
          (block break-1
            (loop
              (unless (dex-if-nez (dex-invoke-interface %iterator-5 "Ljava/util/Iterator;" "hasNext" "()Z"))
                (return-from break-1))
              (setq c (dex-invoke-interface %iterator-5 "Ljava/util/Iterator;" "next" "()Ljava/lang/Object;"))
              (block continue-2
                (progn
                  (f (let ((%array-3 (dex-new-array "[B" 2)))
                       (dex-aput-byte %array-3 0 1) (dex-aput-byte %array-3 1 2) %array-3))
                  (f (let ((%array-4 (dex-new-array "[J" 0))) %array-4)))))))
        (block break-6
          (loop
            (block continue-7
              (block break-8
                (loop (unless t (return-from break-8)) (block continue-9 (return-from break-6)))))))
        (return-from method (dex-iget-object this "Lp/C;" "next" "Lp/C;"))))
    (defjava "Lp/C;" "g" "(Ljava/lang/Object;)Z" :ret :jboolean :args ((o :jobject))
      (let ((c 0))
        (block method
          (return-from method
            (b2i (let ((%object-1 o))
                   (and (dex-if-nez (dex-instance-of %object-1 "Lp/C;"))
                        (progn (setq c (dex-check-cast "Lp/C;" %object-1)) t))))))))))

;;; The comparison itself: only the number of a made name may differ, and only where both name the same binding.
;;; a bridge calls the class's own method of the same name and another descriptor

(java-check
  '(java-class "Lp/Key;"
     (:super "Ljava/lang/Object;" :interfaces ("Ljava/lang/Comparable;"))
     (:method "compareTo" "(Lp/Key;)I" (o) (:public) (java-return 0))
     (:bridge "compareTo" "(Ljava/lang/Object;)I" "(Lp/Key;)I")
     (:bridge "put" "(J[Ljava/lang/Object;)V" "(J[Lp/Key;)V" (:protected :bridge :synthetic))
     (:bridge-i "get" "()Ljava/lang/Object;" "()Lp/Key;")
     (:method "again" "()I" () () (java-return (java-self "compareTo" this this))))
  '((defjava-class "Lp/Key;" :super "Ljava/lang/Object;" :interfaces ("Ljava/lang/Comparable;"))
    (defjava "Lp/Key;" "compareTo" "(Lp/Key;)I" :ret :jint :args ((o :jobject)) :access (:public)
      (block method (return-from method 0)))
    (defjava "Lp/Key;" "compareTo" "(Ljava/lang/Object;)I" :ret :jint :args ((a0 :jobject))
      :access (:public :bridge :synthetic)
      (block method
        (return-from method
          (dex-invoke-virtual this "Lp/Key;" "compareTo" "(Lp/Key;)I" (dex-check-cast "Lp/Key;" a0)))))
    (defjava "Lp/Key;" "put" "(J[Ljava/lang/Object;)V" :ret :void :args ((a0 :jlong) (a1 :jarray))
      :access (:protected :bridge :synthetic)
      (block method
        (dex-invoke-virtual this "Lp/Key;" "put" "(J[Lp/Key;)V" a0 (dex-check-cast "[Lp/Key;" a1))))
    (defjava "Lp/Key;" "get" "()Ljava/lang/Object;" :ret :jobject :args () :access (:public :bridge :synthetic)
      (block method (return-from method (dex-invoke-interface this "Lp/Key;" "get" "()Lp/Key;"))))
    (defjava "Lp/Key;" "again" "()I" :ret :jint :args ()
      (block method (return-from method (dex-invoke-virtual this "Lp/Key;" "compareTo" "(Lp/Key;)I" this))))))

(java-check-differ "a variable" '(f x) '(f y))
(java-check-differ "an instruction" '(dex-iget-object this "La;" "f" "La;") '(dex-iget this "La;" "f" "La;"))
(java-check-differ "a form more" '(progn (f) (g)) '(progn (f)))
(java-check-differ "a value of an outer binding"
  '(let ((%new-1 (f))) (let ((%new-2 (g))) (h %new-1))) '(let ((%new (f))) (let ((%new (g))) (h %new))))
(java-check-differ "a jump to the outer loop"
  '(block break-1 (loop (block break-2 (loop (return-from break-1)))))
  '(block break (loop (block break (loop (return-from break))))))
(java-check-differ "a tag" '(tagbody (s x ((1) case-1) (:default case-2)) case-1 (f) case-2 (g))
  '(tagbody (s x ((1) case-4) (:default case-3)) case-3 (f) case-4 (g)))

(format t "android_java_short: ~D classes, ~D failures~%" *java-short-count* *java-short-fail*)
