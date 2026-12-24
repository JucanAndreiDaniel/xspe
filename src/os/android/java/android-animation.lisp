;;;; android-animation.lisp - Java classes of android-animation, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/animation/" "Animator" "Animator$AnimatorListener" "Animator$AnimatorPauseListener"
    "AnimatorListenerAdapter" "AnimatorSet" "AnimatorSet$1" "AnimatorSet$2" "AnimatorSet$Builder"
    "ArgbEvaluator" "FloatEvaluator" "IntEvaluator" "Keyframe" "Keyframe$Simple" "ObjectAnimator"
    "PropertyValuesHolder" "RectEvaluator" "StateListAnimator" "TimeInterpolator" "TypeConverter"
    "TypeEvaluator" "ValueAnimator" "ValueAnimator$AnimatorUpdateListener"
    "ValueAnimator$DurationScaleChangeListener")
  ("android/content/" "Context")
  ("android/content/res/" "Resources" "Resources$NotFoundException" "XmlResourceParser")
  ("android/graphics/" "Path" "PathMeasure" "PointF" "Rect")
  ("android/os/" "Handler" "Looper")
  ("android/util/" "DisplayMetrics" "Property")
  ("android/view/" "Choreographer" "Choreographer$FrameCallback")
  ("android/view/animation/" "AnimationUtils" "Interpolator")
  ("java/lang/" "AssertionError" "Class" "Cloneable" "Double" "Exception" "Float" "Integer" "Long" "Math"
    "Number" "Object" "Runnable" "RuntimeException" "String" "StringBuilder" "Throwable")
  ("java/lang/reflect/" "Method")
  ("java/util/" "ArrayList" "Collection" "List" "Map" "Set")
  ("java/util/function/" "IntFunction" "ToIntFunction")
  ("java/util/stream/" "IntStream" "Stream")
  ("org/xmlpull/v1/" "XmlPullParser")
  ("snx/android/" "Device"))
(java-class "~Animator;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public :abstract) :source t)
  (:field "DURATION_INFINITE" "J" (:public :static :final) -1)
  (:field "listeners" "~ArrayList;")
  (:super-init "()V" ())
  (:method "start" "()V" () (:public))
  (:method "cancel" "()V" () (:public))
  (:method "end" "()V" () (:public))
  (:method "pause" "()V" () (:public))
  (:method "resume" "()V" () (:public))
  (:method "isPaused" "()Z" () (:public) (java-return 0))
  (:method "getStartDelay" "()J" () (:public :abstract))
  (:method "setStartDelay" "(J)V" (start-delay) (:public :abstract))
  (:method "setDuration" "(J)~Animator;" (duration) (:public :abstract))
  (:method "getDuration" "()J" () (:public :abstract))
  (:method "getTotalDuration" "()J" () (:public)
    (java-return (dex-add-long (java-self "getStartDelay" this) (java-self "getDuration" this))))
  (:method "setInterpolator" "(~TimeInterpolator;)V" (value) (:public :abstract))
  (:method "getInterpolator" "()~TimeInterpolator;" () (:public) (java-return 0))
  (:method "isRunning" "()Z" () (:public :abstract))
  (:method "isStarted" "()Z" () (:public) (java-return (java-self "isRunning" this)))
  (:method "addListener" "(~Animator$AnimatorListener;)V" (listener) (:public)
    (when (dex-if-eqz (java-field "listeners")) (java-set-field "listeners" (java-new "~ArrayList;" "()V")))
    (dex-invoke-virtual (java-field "listeners") "~ArrayList;" "add" "(~Object;)Z" listener))
  (:method "removeListener" "(~Animator$AnimatorListener;)V" (listener) (:public)
    (when (dex-if-nez (java-field "listeners"))
      (dex-invoke-virtual (java-field "listeners") "~ArrayList;" "remove" "(~Object;)Z" listener)))
  (:get "getListeners" "listeners")
  (:method "addPauseListener" "(~Animator$AnimatorPauseListener;)V" (listener) (:public))
  (:method "removePauseListener" "(~Animator$AnimatorPauseListener;)V" (listener) (:public))
  (:method "removeAllListeners" "()V" () (:public) (java-set-field "listeners" 0))
  (:method "setTarget" "(~Object;)V" (target) (:public))
  (:method "setupStartValues" "()V" () (:public))
  (:method "setupEndValues" "()V" () (:public))
  (:method "clone" "()~Animator;" () (:public)
    (dex-try
      (java-return (dex-check-cast :self (dex-invoke-super this "~Object;" "clone" "()~Object;")))
      (:catch ("Ljava/lang/CloneNotSupportedException;") e
        (dex-throw (java-new "~AssertionError;" "(~Object;)V" e)))))
  (:bridge "clone" "()~Object;" "()~Animator;"))
(java-class "~Animator$AnimatorListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Animator;")
  (:method "onAnimationStart" "(~Animator;Z)V" (animation is-reverse) (:public)
    (dex-invoke-interface this :self "onAnimationStart" "(~Animator;)V" animation))
  (:method "onAnimationEnd" "(~Animator;Z)V" (animation is-reverse) (:public)
    (dex-invoke-interface this :self "onAnimationEnd" "(~Animator;)V" animation))
  (:method "onAnimationStart" "(~Animator;)V" (animation) (:public :abstract))
  (:method "onAnimationEnd" "(~Animator;)V" (animation) (:public :abstract))
  (:method "onAnimationCancel" "(~Animator;)V" (animation) (:public :abstract))
  (:method "onAnimationRepeat" "(~Animator;)V" (animation) (:public :abstract)))
(java-class "~Animator$AnimatorPauseListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Animator;")
  (:method "onAnimationPause" "(~Animator;)V" (animation) (:public :abstract))
  (:method "onAnimationResume" "(~Animator;)V" (animation) (:public :abstract)))
(java-class "Landroid/animation/AnimatorInflater;"
  (:super "~Object;" :access (:public) :source t)
  (:field "ANDROID" "~String;" (:private :static :final)
    (dex-const-string "http://schemas.android.com/apk/res/android"))
  (:super-init "()V" ())
  (:method "loadAnimator" "(~Context;I)~Animator;" (context id) (:public :static)
    :form
    (let ((n 0))
      (block method
        (dex-try-with ((p (dex-invoke-virtual
                            (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
                            "~Resources;" "getAnimation" "(I)~XmlResourceParser;" id)))
          (let ((e 0))
            (java-loop ((and
                          (dex-if-ne (setq e (dex-invoke-interface p "~XmlResourceParser;" "next" "()I"))
                            (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                          (dex-if-ne e (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I")))))
            (when (dex-if-ne e (dex-sget "~XmlPullParser;" "START_TAG" "I"))
              (dex-throw (java-new "~Resources$NotFoundException;" "(~String;)V"
                           (java-string "Animator resource ID #0x"
                             ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" id))))))
            (java-return (java-static "read" context p)))
          (:catch ("~Exception;") ex
            (when (java-instance n "~Resources$NotFoundException;" ex) (dex-throw n))
            (let ((n-2 (java-new "~Resources$NotFoundException;" "(~String;)V"
                         (java-string "Can't load animation resource ID #0x"
                           ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" id))))))
              (dex-invoke-virtual n-2 "~Resources$NotFoundException;" "initCause" "(~Throwable;)~Throwable;"
                ex)
              (dex-throw n-2)))))))
  (:method "loadStateListAnimator" "(~Context;I)~StateListAnimator;" (context id) (:public :static)
    :form
    (let ((n 0))
      (block method
        (dex-try-with ((p (dex-invoke-virtual
                            (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
                            "~Resources;" "getAnimation" "(I)~XmlResourceParser;" id)))
          (let ((list (java-new "~StateListAnimator;" "()V")))
            (let ((e 0))
              (java-loop ((dex-if-ne (setq e (dex-invoke-interface p "~XmlResourceParser;" "next" "()I"))
                            (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I")))
                (when (or
                        (dex-if-ne e (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                        (not (dex-if-nez (dex-invoke-virtual
                                           (dex-invoke-interface p "~XmlResourceParser;" "getName"
                                             "()~String;") "~String;" "equals" "(~Object;)Z"
                                           (dex-const-string "item")))))
                  (return-from continue))
                (let ((states (java-new "~ArrayList;" "()V")))
                  (let* ((i 0))
                    (java-loop ((dex-if-lt i (dex-invoke-interface p "~XmlResourceParser;" "getAttributeCount"
                                               "()I"))
                                (setq i (dex-add-int i 1)))
                      (let ((name (dex-invoke-interface p "~XmlResourceParser;" "getAttributeNameResource"
                                    "(I)I" i)))
                        (when (or
                                (dex-if-eqz name)
                                (not (dex-if-nez (dex-invoke-virtual
                                                   (dex-invoke-static "~String;" "valueOf"
                                                     "(~Object;)~String;" (dex-invoke-interface p
                                                                            "~XmlResourceParser;"
                                                                            "getAttributeName" "(I)~String;" i))
                                                   "~String;" "startsWith" "(~String;)Z"
                                                   (dex-const-string "state_")))))
                          (return-from continue))
                        (dex-invoke-virtual states "~ArrayList;" "add" "(~Object;)Z"
                          (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                            (if (dex-if-nez (dex-invoke-interface p "~XmlResourceParser;"
                                              "getAttributeBooleanValue" "(IZ)Z" i 0))
                              name
                              (dex-neg-int name)))))))
                  (let ((depth (dex-invoke-interface p "~XmlResourceParser;" "getDepth" "()I")))
                    (let ((animator 0))
                      (java-loop ((and
                                    (dex-if-ne
                                      (setq e (dex-invoke-interface p "~XmlResourceParser;" "next" "()I"))
                                      (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I"))
                                    (or
                                      (dex-if-ne e (dex-sget "~XmlPullParser;" "END_TAG" "I"))
                                      (dex-if-gt
                                        (dex-invoke-interface p "~XmlResourceParser;" "getDepth" "()I") depth))))
                        (when (and
                                (dex-if-eq e (dex-sget "~XmlPullParser;" "START_TAG" "I"))
                                (dex-if-eqz animator))
                          (setq animator (java-static "read" context p))))
                      (when (dex-if-nez animator)
                        (dex-invoke-virtual list "~StateListAnimator;" "addState" "([I~Animator;)V"
                          (dex-invoke-interface
                            (dex-invoke-interface
                              (dex-invoke-virtual states "~ArrayList;" "stream" "()~Stream;") "~Stream;"
                              "mapToInt" "(~ToIntFunction;)~IntStream;"
                              (dex-invoke-custom "~ToIntFunction;" "applyAsInt" "(~Object;)I"
                                (:invoke-virtual "~Integer;" "intValue" "()I"))) "~IntStream;" "toArray"
                            "()[I") animator))))))
              (java-return list)))
          (:catch ("~Exception;") ex
            (when (java-instance n "~Resources$NotFoundException;" ex) (dex-throw n))
            (let ((n-2 (java-new "~Resources$NotFoundException;" "(~String;)V"
                         (java-string "Can't load state list animator resource ID #0x"
                           ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" id))))))
              (dex-invoke-virtual n-2 "~Resources$NotFoundException;" "initCause" "(~Throwable;)~Throwable;"
                ex)
              (dex-throw n-2)))))))
  (:method "read" "(~Context;~XmlResourceParser;)~Animator;" (context p) (:private :static)
    :form
    (let ((s-2 0) (o 0))
      (block method
        (let ((tag (dex-invoke-interface p "~XmlResourceParser;" "getName" "()~String;")))
          (let ((depth (dex-invoke-interface p "~XmlResourceParser;" "getDepth" "()I")))
            (let ((children (java-new "~ArrayList;" "()V")))
              (let ((holders (java-new "~ArrayList;" "()V")))
                (let ((result 0))
                  (if (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z"
                                    (dex-const-string "set")))
                    (let ((s (java-new "~AnimatorSet;" "()V"))) (setq result s))
                    (let ((v (if (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z"
                                               (dex-const-string "objectAnimator")))
                               (java-new "~ObjectAnimator;" "()V")
                               (java-new "~ValueAnimator;" "()V"))))
                      (dex-invoke-virtual v "~ValueAnimator;" "setDuration" "(J)~ValueAnimator;"
                        (dex-int-to-long (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                                           "(~String;~String;I)I" (java-sget "ANDROID")
                                           (dex-const-string "duration") 300)))
                      (dex-invoke-virtual v "~ValueAnimator;" "setStartDelay" "(J)V"
                        (dex-int-to-long (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                                           "(~String;~String;I)I" (java-sget "ANDROID")
                                           (dex-const-string "startOffset") 0)))
                      (dex-invoke-virtual v "~ValueAnimator;" "setRepeatCount" "(I)V"
                        (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                          "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "repeatCount") 0))
                      (dex-invoke-virtual v "~ValueAnimator;" "setRepeatMode" "(I)V"
                        (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                          "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "repeatMode")
                          (dex-sget "~ValueAnimator;" "RESTART" "I")))
                      (let ((interpolator (dex-invoke-interface p "~XmlResourceParser;"
                                            "getAttributeResourceValue" "(~String;~String;I)I"
                                            (java-sget "ANDROID") (dex-const-string "interpolator") 0)))
                        (when (dex-if-nez interpolator)
                          (dex-invoke-virtual v "~ValueAnimator;" "setInterpolator" "(~TimeInterpolator;)V"
                            (dex-invoke-static "~AnimationUtils;" "loadInterpolator"
                              "(~Context;I)~Interpolator;" context interpolator)))
                        (let ((h (java-static "holder" p (dex-invoke-interface p "~XmlResourceParser;"
                                                           "getAttributeValue" "(~String;~String;)~String;"
                                                           (java-sget "ANDROID") (dex-const-string
                                                                                   "propertyName")))))
                          (when (dex-if-nez h)
                            (dex-invoke-virtual holders "~ArrayList;" "add" "(~Object;)Z" h))
                          (setq result v)))))
                  (let ((e 0))
                    (java-loop ((and
                                  (dex-if-ne
                                    (setq e (dex-invoke-interface p "~XmlResourceParser;" "next" "()I"))
                                    (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I"))
                                  (or
                                    (dex-if-ne e (dex-sget "~XmlPullParser;" "END_TAG" "I"))
                                    (dex-if-gt (dex-invoke-interface p "~XmlResourceParser;" "getDepth" "()I")
                                      depth))))
                      (when (dex-if-ne e (dex-sget "~XmlPullParser;" "START_TAG" "I")) (return-from continue))
                      (if (dex-if-nez (dex-invoke-virtual
                                        (dex-invoke-interface p "~XmlResourceParser;" "getName" "()~String;")
                                        "~String;" "equals" "(~Object;)Z"
                                        (dex-const-string "propertyValuesHolder")))
                        (let ((h-2 (java-static "holder" p (dex-invoke-interface p "~XmlResourceParser;"
                                                             "getAttributeValue" "(~String;~String;)~String;"
                                                             (java-sget "ANDROID") (dex-const-string
                                                                                     "propertyName")))))
                          (when (dex-if-nez h-2)
                            (dex-invoke-virtual holders "~ArrayList;" "add" "(~Object;)Z" h-2)))
                        (when (dex-if-nez (dex-instance-of result "~AnimatorSet;"))
                          (dex-invoke-virtual children "~ArrayList;" "add" "(~Object;)Z"
                            (java-static "read" context p)))))
                    (if (java-instance s-2 "~AnimatorSet;" result)
                      (let ((items (dex-check-cast "[~Animator;"
                                     (dex-invoke-virtual children "~ArrayList;" "toArray"
                                       "([~Object;)[~Object;" (dex-new-array "[~Animator;" 0)))))
                        (if (dex-if-eq
                              (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                                "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "ordering") 0)
                              1)
                          (dex-invoke-virtual s-2 "~AnimatorSet;" "playSequentially" "([~Animator;)V" items)
                          (dex-invoke-virtual s-2 "~AnimatorSet;" "playTogether" "([~Animator;)V" items)))
                      (when (not (dex-if-nez (dex-invoke-virtual holders "~ArrayList;" "isEmpty" "()Z")))
                        (progn
                          (dex-invoke-virtual (dex-check-cast "~ValueAnimator;" result) "~ValueAnimator;"
                            "setValues" "([~PropertyValuesHolder;)V"
                            (dex-check-cast "[~PropertyValuesHolder;"
                              (dex-invoke-virtual holders "~ArrayList;" "toArray" "([~Object;)[~Object;"
                                (dex-new-array "[~PropertyValuesHolder;" 0))))
                          (when (and
                                  (java-instance o "~ObjectAnimator;" result)
                                  (dex-if-eqz (dex-invoke-virtual o "~ObjectAnimator;" "getPropertyName"
                                                "()~String;")))
                            (dex-invoke-virtual o "~ObjectAnimator;" "setPropertyName" "(~String;)V"
                              (dex-invoke-virtual
                                (dex-check-cast "~PropertyValuesHolder;"
                                  (dex-invoke-virtual holders "~ArrayList;" "get" "(I)~Object;" 0))
                                "~PropertyValuesHolder;" "getPropertyName" "()~String;"))))))
                    (java-return result))))))))))
  (:method "holder" "(~XmlResourceParser;~String;)~PropertyValuesHolder;" (p name) (:private :static)
    (let ((type (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue" "(~String;~String;I)I"
                  (java-sget "ANDROID") (dex-const-string "valueType") 0)))
      (let ((from (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                    "(~String;~String;)~String;" (java-sget "ANDROID") (dex-const-string "valueFrom"))))
        (let ((to (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                    "(~String;~String;)~String;" (java-sget "ANDROID") (dex-const-string "valueTo"))))
          (when (and (dex-if-eqz to) (dex-if-eqz from)) (java-return 0))
          (let ((color (b2i (or
                              (or
                                (dex-if-eq type 3)
                                (and
                                  (dex-if-nez to)
                                  (dex-if-nez (dex-invoke-virtual to "~String;" "startsWith" "(~String;)Z"
                                                (dex-const-string "#")))))
                              (and
                                (dex-if-nez from)
                                (dex-if-nez (dex-invoke-virtual from "~String;" "startsWith" "(~String;)Z"
                                              (dex-const-string "#"))))))))
            (setq name (if (dex-if-nez name) name (dex-const-string "")))
            (when (or (dex-if-nez color) (dex-if-eq type 1))
              (let ((v (if (and (dex-if-nez from) (dex-if-nez to))
                         (java-array "[I" (dex-double-to-int (java-static "number" from color))
                           (dex-double-to-int (java-static "number" to color)))
                         (java-array "[I" (dex-double-to-int (java-static "number"
                                                               (if (dex-if-nez to) to from) color))))))
                (let ((h (dex-invoke-static "~PropertyValuesHolder;" "ofInt"
                           "(~String;[I)~PropertyValuesHolder;" name v)))
                  (when (dex-if-nez color)
                    (dex-invoke-virtual h "~PropertyValuesHolder;" "setEvaluator" "(~TypeEvaluator;)V"
                      (dex-invoke-static "~ArgbEvaluator;" "getInstance" "()~ArgbEvaluator;")))
                  (java-return h))))
            (let ((v-2 (if (and (dex-if-nez from) (dex-if-nez to))
                         (java-array "[F" (dex-double-to-float (java-static "number" from 0))
                           (dex-double-to-float (java-static "number" to 0)))
                         (java-array "[F" (dex-double-to-float (java-static "number"
                                                                 (if (dex-if-nez to) to from) 0))))))
              (java-return (dex-invoke-static "~PropertyValuesHolder;" "ofFloat"
                             "(~String;[F)~PropertyValuesHolder;" name v-2))))))))
  (:method "number" "(~String;Z)D" (s color) (:private :static)
    (dex-try
      (progn
        (when (dex-if-nez (dex-invoke-virtual s "~String;" "startsWith" "(~String;)Z" (dex-const-string "#")))
          (let ((v (dex-invoke-static "~Long;" "parseLong" "(~String;I)J"
                     (dex-invoke-virtual s "~String;" "substring" "(I)~String;" 1) 16)))
            (java-return (dex-int-to-double (dex-long-to-int (if (dex-if-le
                                                                   (dex-invoke-virtual s "~String;" "length"
                                                                     "()I") 7)
                                                               (dex-or-long v 4278190080)
                                                               v))))))
        (let ((end 0))
          (java-loop ((and
                        (dex-if-lt end (dex-invoke-virtual s "~String;" "length" "()I"))
                        (dex-if-gez (dex-invoke-virtual (dex-const-string "+-.0123456789eE") "~String;"
                                      "indexOf" "(I)I" (dex-invoke-virtual s "~String;" "charAt" "(I)C" end)))))
            (setq end (dex-add-int end 1)))
          (let ((v-2 (dex-invoke-static "~Double;" "parseDouble" "(~String;)D"
                       (dex-invoke-virtual s "~String;" "substring" "(II)~String;" 0 end))))
            (let ((unit (dex-invoke-virtual s "~String;" "substring" "(I)~String;" end)))
              (when (or
                      (or
                        (dex-if-nez (dex-invoke-virtual unit "~String;" "equals" "(~Object;)Z"
                                      (dex-const-string "dip")))
                        (dex-if-nez (dex-invoke-virtual unit "~String;" "equals" "(~Object;)Z"
                                      (dex-const-string "dp"))))
                      (dex-if-nez (dex-invoke-virtual unit "~String;" "equals" "(~Object;)Z"
                                    (dex-const-string "sp"))))
                (setq v-2 (dex-mul-double v-2 (dex-float-to-double (dex-iget
                                                                     (dex-invoke-static "~Device;" "metrics"
                                                                       "()~DisplayMetrics;")
                                                                     "~DisplayMetrics;" "density" "F")))))
              (java-return v-2)))))
      (:catch ("~RuntimeException;") e (java-return (dex-int-to-double 0))))))
(java-class "~AnimatorListenerAdapter;"
  (:super "~Object;" :interfaces ("~Animator$AnimatorListener;" "~Animator$AnimatorPauseListener;")
    :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "onAnimationCancel" "(~Animator;)V" (animation) (:public))
  (:method "onAnimationEnd" "(~Animator;)V" (animation) (:public))
  (:method "onAnimationRepeat" "(~Animator;)V" (animation) (:public))
  (:method "onAnimationStart" "(~Animator;)V" (animation) (:public))
  (:method "onAnimationPause" "(~Animator;)V" (animation) (:public))
  (:method "onAnimationResume" "(~Animator;)V" (animation) (:public)))
(java-class "~AnimatorSet;"
  (:super "~Animator;" :access (:public :final) :source t)
  (:fields "~ArrayList;" (:private) "nodes" "after" "done")
  (:fields "J" (:private) "duration" "startDelay")
  (:field "interpolator" "~TimeInterpolator;" (:private))
  (:field "started" "Z" (:private))
  (:field "childListener" "~AnimatorListenerAdapter;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Animator;" "<init>" "()V")
    (java-set-field "nodes" (java-new "~ArrayList;" "()V"))
    (java-set-field "after" (java-new "~ArrayList;" "()V"))
    (java-set-field "done" (java-new "~ArrayList;" "()V"))
    (java-set-field "duration" (dex-int-to-long -1))
    (java-set-field "childListener" (java-new "~AnimatorSet$1;" "(~AnimatorSet;)V" this)))
  (:method "add" "(~Animator;~Animator;)V" (a dependency) (:private)
    (let ((i (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "indexOf" "(~Object;)I" a)))
      (if (dex-if-ltz i)
        (progn
          (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "add" "(~Object;)Z" a)
          (dex-invoke-virtual (java-field "after") "~ArrayList;" "add" "(~Object;)Z" dependency))
        (when (dex-if-nez dependency)
          (dex-check-cast "~Animator;"
            (dex-invoke-virtual (java-field "after") "~ArrayList;" "set" "(I~Object;)~Object;" i dependency))))))
  (:method "play" "(~Animator;)~AnimatorSet$Builder;" (anim) (:public)
    (java-return (if (dex-if-nez anim)
                   (java-new "~AnimatorSet$Builder;" "(~AnimatorSet;~Animator;)V" this anim)
                   0)))
  (:method "playTogether" "([~Animator;)V" (items) (:public :varargs)
    (java-for-each (a "[~Animator;" items) (java-self "add" this a 0)))
  (:method "playTogether" "(~Collection;)V" (items) (:public)
    (java-for-each (a "~Collection;" items :as "~Animator;") (java-self "add" this a 0)))
  (:method "playSequentially" "([~Animator;)V" (items) (:public :varargs)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-array-length items)) (setq i (dex-add-int i 1)))
        (java-self "add" this (dex-aget-object items i)
          (if (dex-if-gtz i) (dex-aget-object items (dex-sub-int i 1)) 0)))))
  (:method "playSequentially" "(~List;)V" (items) (:public)
    (dex-invoke-virtual this :self "playSequentially" "([~Animator;)V"
      (dex-check-cast "[~Animator;"
        (dex-invoke-interface items "~List;" "toArray" "([~Object;)[~Object;" (dex-new-array "[~Animator;" 0)))))
  (:method "getChildAnimations" "()~ArrayList;" () (:public)
    (java-return (java-new "~ArrayList;" "(~Collection;)V" (java-field "nodes"))))
  (:method "setDuration" "(J)~AnimatorSet;" (duration) (:public)
    (when (dex-if-ltz (dex-cmp-long duration (dex-int-to-long 0)))
      (dex-throw (java-new "Ljava/lang/IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "duration must be a value of zero or greater"))))
    (java-set-field "duration" duration)
    (java-return this))
  (:get "getDuration" "duration")
  (:get "getStartDelay" "startDelay")
  (:set "setStartDelay" "startDelay" start-delay)
  (:set "setInterpolator" "interpolator" interpolator)
  (:get "getInterpolator" "interpolator")
  (:method "setTarget" "(~Object;)V" (target) (:public)
    (java-for-each (a "~ArrayList;" (java-field "nodes") :as "~Animator;" :by dex-invoke-virtual)
      (dex-invoke-virtual a "~Animator;" "setTarget" "(~Object;)V" target)))
  (:get "isStarted" "started")
  (:method "isRunning" "()Z" () (:public)
    (java-for-each (a "~ArrayList;" (java-field "nodes") :as "~Animator;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-invoke-virtual a "~Animator;" "isRunning" "()Z")) (java-return 1)))
    (java-return 0))
  (:method "start" "()V" () (:public)
    (when (dex-if-nez (java-field "started")) (java-return))
    (java-set-field "started" 1)
    (dex-invoke-virtual (java-field "done") "~ArrayList;" "clear" "()V")
    (java-for-each (a "~ArrayList;" (java-field "nodes") :as "~Animator;" :by dex-invoke-virtual)
      (when (dex-if-gez (dex-cmp-long (java-field "duration") (dex-int-to-long 0)))
        (dex-invoke-virtual a "~Animator;" "setDuration" "(J)~Animator;" (java-field "duration")))
      (when (dex-if-nez (java-field "interpolator"))
        (dex-invoke-virtual a "~Animator;" "setInterpolator" "(~TimeInterpolator;)V"
          (java-field "interpolator")))
      (dex-invoke-virtual a "~Animator;" "removeListener" "(~Animator$AnimatorListener;)V"
        (java-field "childListener"))
      (dex-invoke-virtual a "~Animator;" "addListener" "(~Animator$AnimatorListener;)V"
        (java-field "childListener")))
    (when (dex-if-nez (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
      (java-for-each (l "~ArrayList;"
                       (java-new "~ArrayList;" "(~Collection;)V"
                         (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
                       :as "~Animator$AnimatorListener;" :by dex-invoke-virtual)
        (dex-invoke-interface l "~Animator$AnimatorListener;" "onAnimationStart" "(~Animator;)V" this)))
    (if (dex-if-gtz (dex-cmp-long (java-field "startDelay") (dex-int-to-long 0)))
      (dex-invoke-virtual
        (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))
        "~Handler;" "postDelayed" "(~Runnable;J)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-virtual :self "startRoots" "()V") this)
        (java-field "startDelay"))
      (java-self "startRoots" this)))
  (:method "startRoots" "()V" () (:private)
    (when (not (dex-if-nez (java-field "started"))) (java-return))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "size" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (dex-if-eqz (dex-check-cast "~Animator;"
                            (dex-invoke-virtual (java-field "after") "~ArrayList;" "get" "(I)~Object;" i)))
          (dex-invoke-virtual
            (dex-check-cast "~Animator;"
              (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "get" "(I)~Object;" i)) "~Animator;"
            "start" "()V"))))
    (when (dex-if-nez (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "isEmpty" "()Z"))
      (java-self "finish" this)))
  (:method "childEnded" "(~Animator;)V" (a) (:private)
    (when (not (dex-if-nez (java-field "started"))) (java-return))
    (when (not (dex-if-nez (dex-invoke-virtual (java-field "done") "~ArrayList;" "contains" "(~Object;)Z" a)))
      (dex-invoke-virtual (java-field "done") "~ArrayList;" "add" "(~Object;)Z" a))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "size" "()I"))
                  (setq i (dex-add-int i 1)))
        (when (and
                (dex-if-eq
                  (dex-check-cast "~Animator;"
                    (dex-invoke-virtual (java-field "after") "~ArrayList;" "get" "(I)~Object;" i)) a)
                (not (dex-if-nez (dex-invoke-virtual (java-field "done") "~ArrayList;" "contains"
                                   "(~Object;)Z" (dex-check-cast "~Animator;"
                                                   (dex-invoke-virtual (java-field "nodes") "~ArrayList;"
                                                     "get" "(I)~Object;" i))))))
          (dex-invoke-virtual
            (dex-check-cast "~Animator;"
              (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "get" "(I)~Object;" i)) "~Animator;"
            "start" "()V"))))
    (when (dex-if-eq (dex-invoke-virtual (java-field "done") "~ArrayList;" "size" "()I")
            (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "size" "()I"))
      (java-self "finish" this)))
  (:method "finish" "()V" () (:private)
    (java-set-field "started" 0)
    (java-for-each (a "~ArrayList;" (java-field "nodes") :as "~Animator;" :by dex-invoke-virtual)
      (dex-invoke-virtual a "~Animator;" "removeListener" "(~Animator$AnimatorListener;)V"
        (java-field "childListener")))
    (when (dex-if-nez (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
      (java-for-each (l "~ArrayList;"
                       (java-new "~ArrayList;" "(~Collection;)V"
                         (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
                       :as "~Animator$AnimatorListener;" :by dex-invoke-virtual)
        (dex-invoke-interface l "~Animator$AnimatorListener;" "onAnimationEnd" "(~Animator;)V" this))))
  (:method "cancel" "()V" () (:public)
    (when (not (dex-if-nez (java-field "started"))) (java-return))
    (java-set-field "started" 0)
    (java-for-each (a "~ArrayList;" (java-field "nodes") :as "~Animator;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-invoke-virtual a "~Animator;" "isRunning" "()Z"))
        (dex-invoke-virtual a "~Animator;" "cancel" "()V")))
    (java-for-each (a-2 "~ArrayList;" (java-field "nodes") :as "~Animator;" :by dex-invoke-virtual)
      (dex-invoke-virtual a-2 "~Animator;" "removeListener" "(~Animator$AnimatorListener;)V"
        (java-field "childListener")))
    (when (dex-if-nez (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
      (java-for-each (l "~ArrayList;"
                       (java-new "~ArrayList;" "(~Collection;)V"
                         (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
                       :as "~Animator$AnimatorListener;" :by dex-invoke-virtual)
        (dex-invoke-interface l "~Animator$AnimatorListener;" "onAnimationCancel" "(~Animator;)V" this)
        (dex-invoke-interface l "~Animator$AnimatorListener;" "onAnimationEnd" "(~Animator;)V" this))))
  (:method "end" "()V" () (:public)
    (when (not (dex-if-nez (java-field "started"))) (java-self "start" this))
    (java-for-each (a "~ArrayList;" (java-new "~ArrayList;" "(~Collection;)V" (java-field "nodes"))
                     :as "~Animator;" :by dex-invoke-virtual)
      (when (not (dex-if-nez (java-field "started"))) (return-from break))
      (when (dex-if-nez (dex-invoke-virtual (java-field "done") "~ArrayList;" "contains" "(~Object;)Z" a))
        (return-from continue))
      (when (not (dex-if-nez (dex-invoke-virtual a "~Animator;" "isRunning" "()Z")))
        (dex-invoke-virtual a "~Animator;" "start" "()V"))
      (dex-invoke-virtual a "~Animator;" "end" "()V")
      (when (not (dex-if-nez (dex-invoke-virtual (java-field "done") "~ArrayList;" "contains" "(~Object;)Z" a)))
        (java-self "childEnded" this a))))
  (:method "clone" "()~AnimatorSet;" () (:public)
    (let ((s (dex-check-cast :self (dex-invoke-super this "~Animator;" "clone" "()~Animator;"))))
      (dex-iput-object s :self "nodes" "~ArrayList;" (java-new "~ArrayList;" "()V"))
      (dex-iput-object s :self "after" "~ArrayList;" (java-new "~ArrayList;" "()V"))
      (dex-iput-object s :self "done" "~ArrayList;" (java-new "~ArrayList;" "()V"))
      (dex-iput-boolean s :self "started" "Z" 0)
      (when (dex-if-nez (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
        (dex-iput-object s "~Animator;" "listeners" "~ArrayList;"
          (java-new "~ArrayList;" "(~Collection;)V"
            (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))))
      (dex-iput-object s :self "childListener" "~AnimatorListenerAdapter;"
        (java-new "~AnimatorSet$2;" "(~AnimatorSet;~AnimatorSet;)V" this s))
      (java-for-each (a "~ArrayList;" (java-field "nodes") :as "~Animator;" :by dex-invoke-virtual)
        (let ((c (dex-invoke-virtual a "~Animator;" "clone" "()~Animator;")))
          (dex-invoke-virtual c "~Animator;" "removeListener" "(~Animator$AnimatorListener;)V"
            (java-field "childListener"))
          (dex-invoke-virtual (dex-iget-object s :self "nodes" "~ArrayList;") "~ArrayList;" "add"
            "(~Object;)Z" c)))
      (java-for-each (d "~ArrayList;" (java-field "after") :as "~Animator;" :by dex-invoke-virtual)
        (dex-invoke-virtual (dex-iget-object s :self "after" "~ArrayList;") "~ArrayList;" "add" "(~Object;)Z"
          (if (dex-if-nez d)
            (dex-check-cast "~Animator;"
              (dex-invoke-virtual (dex-iget-object s :self "nodes" "~ArrayList;") "~ArrayList;" "get"
                "(I)~Object;" (dex-invoke-virtual (java-field "nodes") "~ArrayList;" "indexOf" "(~Object;)I" d)))
            0)))
      (java-return s)))
  (:bridge "setDuration" "(J)~Animator;" "(J)~AnimatorSet;")
  (:bridge "clone" "()~Animator;" "()~AnimatorSet;")
  (:bridge "clone" "()~Object;" "()~AnimatorSet;"))
(java-class "~AnimatorSet$1;"
  (:super "~AnimatorListenerAdapter;" :source t)
  (:field "this$0" "~AnimatorSet;" (:final :synthetic))
  (:method "<init>" "(~AnimatorSet;)V" (%outer) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~AnimatorListenerAdapter;" "<init>" "()V"))
  (:method "onAnimationEnd" "(~Animator;)V" (animation) (:public)
    (dex-invoke-direct (java-field "this$0") "~AnimatorSet;" "childEnded" "(~Animator;)V" animation)))
(java-class "~AnimatorSet$Builder;"
  (:super "~Object;" :access (:public) :source t :outer "~AnimatorSet;")
  (:field "this$0" "~AnimatorSet;" (:final :synthetic))
  (:field "anchor" "~Animator;" (:private :final))
  (:method "<init>" "(~AnimatorSet;~Animator;)V" (%outer anchor) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "anchor" anchor)
    (dex-invoke-direct (java-field "this$0") "~AnimatorSet;" "add" "(~Animator;~Animator;)V" anchor 0))
  (:method "with" "(~Animator;)~AnimatorSet$Builder;" (anim) (:public)
    (dex-invoke-direct (java-field "this$0") "~AnimatorSet;" "add" "(~Animator;~Animator;)V" anim
      (dex-check-cast "~Animator;"
        (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~AnimatorSet;" "after" "~ArrayList;")
          "~ArrayList;" "get" "(I)~Object;"
          (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~AnimatorSet;" "nodes" "~ArrayList;")
            "~ArrayList;" "indexOf" "(~Object;)I" (java-field "anchor")))))
    (java-return this))
  (:method "before" "(~Animator;)~AnimatorSet$Builder;" (anim) (:public)
    (dex-invoke-direct (java-field "this$0") "~AnimatorSet;" "add" "(~Animator;~Animator;)V" anim
      (java-field "anchor"))
    (java-return this))
  (:method "after" "(~Animator;)~AnimatorSet$Builder;" (anim) (:public)
    (dex-invoke-direct (java-field "this$0") "~AnimatorSet;" "add" "(~Animator;~Animator;)V" anim 0)
    (dex-check-cast "~Animator;"
      (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~AnimatorSet;" "after" "~ArrayList;")
        "~ArrayList;" "set" "(I~Object;)~Object;"
        (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~AnimatorSet;" "nodes" "~ArrayList;")
          "~ArrayList;" "indexOf" "(~Object;)I" (java-field "anchor")) anim))
    (java-return this))
  (:method "after" "(J)~AnimatorSet$Builder;" (delay) (:public)
    (let ((wait (dex-invoke-static "~ValueAnimator;" "ofFloat" "([F)~ValueAnimator;"
                  (java-array "[F" (dex-int-to-float 0) (dex-int-to-float 1)))))
      (dex-invoke-virtual wait "~ValueAnimator;" "setDuration" "(J)~ValueAnimator;" delay)
      (java-return (dex-invoke-virtual this :self "after" "(~Animator;)~AnimatorSet$Builder;" wait)))))
(java-class "~AnimatorSet$2;"
  (:super "~AnimatorListenerAdapter;" :source t)
  (:fields "~AnimatorSet;" (:final :synthetic) "this$0" "val$s")
  (:method "<init>" "(~AnimatorSet;~AnimatorSet;)V" (%outer s) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$s" s)
    (dex-invoke-direct this "~AnimatorListenerAdapter;" "<init>" "()V"))
  (:method "onAnimationEnd" "(~Animator;)V" (animation) (:public)
    (dex-invoke-direct (java-field "val$s") "~AnimatorSet;" "childEnded" "(~Animator;)V" animation)))
(java-class "~ArgbEvaluator;"
  (:super "~Object;" :interfaces ("~TypeEvaluator;") :access (:public) :source t)
  (:field "INSTANCE" "~ArgbEvaluator;" (:private :static :final))
  (:super-init "()V" ())
  (:method "getInstance" "()~ArgbEvaluator;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "evaluate" "(F~Object;~Object;)~Object;" (fraction start-value end-value) (:public)
    (let ((a (dex-invoke-virtual (dex-check-cast "~Integer;" start-value) "~Integer;" "intValue" "()I")))
      (let ((b (dex-invoke-virtual (dex-check-cast "~Integer;" end-value) "~Integer;" "intValue" "()I")))
        (let ((r 0))
          (let* ((shift 0))
            (java-loop ((dex-if-lt shift 32) (setq shift (dex-add-int shift 8)))
              (let ((x (dex-div-float (dex-int-to-float (dex-and-int (dex-ushr-int a shift) 255))
                         (dex-const-float #x437F0000))))
                (let ((y (dex-div-float (dex-int-to-float (dex-and-int (dex-ushr-int b shift) 255))
                           (dex-const-float #x437F0000))))
                  (let ((v 0))
                    (if (dex-if-eq shift 24)
                      (setq v (dex-add-float x (dex-mul-float fraction (dex-sub-float y x))))
                      (setq v (dex-double-to-float (dex-invoke-static "~Math;" "pow" "(DD)D"
                                                     (dex-add-double
                                                       (dex-invoke-static "~Math;" "pow" "(DD)D"
                                                         (dex-float-to-double x)
                                                         (dex-const-double #x400199999999999A))
                                                       (dex-mul-double (dex-float-to-double fraction)
                                                         (dex-sub-double
                                                           (dex-invoke-static "~Math;" "pow" "(DD)D"
                                                             (dex-float-to-double y)
                                                             (dex-const-double #x400199999999999A))
                                                           (dex-invoke-static "~Math;" "pow" "(DD)D"
                                                             (dex-float-to-double x)
                                                             (dex-const-double #x400199999999999A)))))
                                                     (dex-div-double (dex-int-to-double 1)
                                                       (dex-const-double #x400199999999999A))))))
                    (setq r (dex-or-int r (dex-shl-int
                                            (dex-invoke-static "~Math;" "round" "(F)I"
                                              (dex-mul-float
                                                (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
                                                  (dex-invoke-static "~Math;" "min" "(FF)F"
                                                    (dex-int-to-float 1) v)) (dex-int-to-float 255))) shift))))))))
          (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" r))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))))
(java-class "~FloatEvaluator;"
  (:super "~Object;" :interfaces ("~TypeEvaluator;") :access (:public) :source t)
  (:super-init "()V" ())
  (:method "evaluate" "(F~Number;~Number;)~Float;" (fraction start-value end-value) (:public)
    (let ((start (dex-invoke-virtual start-value "~Number;" "floatValue" "()F")))
      (java-return (dex-invoke-static "~Float;" "valueOf" "(F)~Float;"
                     (dex-add-float start (dex-mul-float fraction (dex-sub-float
                                                                    (dex-invoke-virtual end-value "~Number;"
                                                                      "floatValue" "()F") start)))))))
  (:bridge "evaluate" "(F~Object;~Object;)~Object;" "(F~Number;~Number;)~Float;"))
(java-class "~IntEvaluator;"
  (:super "~Object;" :interfaces ("~TypeEvaluator;") :access (:public) :source t)
  (:super-init "()V" ())
  (:method "evaluate" "(F~Integer;~Integer;)~Integer;" (fraction start-value end-value) (:public)
    (let ((start (dex-invoke-virtual start-value "~Integer;" "intValue" "()I")))
      (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                     (dex-float-to-int (dex-add-float (dex-int-to-float start)
                                         (dex-mul-float fraction (dex-int-to-float (dex-sub-int
                                                                                     (dex-invoke-virtual
                                                                                       end-value "~Integer;"
                                                                                       "intValue" "()I") start)))))))))
  (:bridge "evaluate" "(F~Object;~Object;)~Object;" "(F~Integer;~Integer;)~Integer;"))
(java-class "~Keyframe;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public :abstract) :source t)
  (:field "fraction" "F")
  (:field "type" "~Class;")
  (:field "hasValue" "Z")
  (:field "interpolator" "~TimeInterpolator;" (:private))
  (:super-init "()V" ())
  (:method "ofFloat" "(FF)~Keyframe;" (fraction value) (:public :static)
    (java-return (java-new "~Keyframe$Simple;" "(F~Class;~Object;)V" fraction (dex-const-class "F")
                   (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" value))))
  (:method "ofFloat" "(F)~Keyframe;" (fraction) (:public :static)
    (java-return (java-new "~Keyframe$Simple;" "(F~Class;~Object;)V" fraction (dex-const-class "F") 0)))
  (:method "ofInt" "(FI)~Keyframe;" (fraction value) (:public :static)
    (java-return (java-new "~Keyframe$Simple;" "(F~Class;~Object;)V" fraction (dex-const-class "I")
                   (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" value))))
  (:method "ofInt" "(F)~Keyframe;" (fraction) (:public :static)
    (java-return (java-new "~Keyframe$Simple;" "(F~Class;~Object;)V" fraction (dex-const-class "I") 0)))
  (:method "ofObject" "(F~Object;)~Keyframe;" (fraction value) (:public :static)
    (java-return (java-new "~Keyframe$Simple;" "(F~Class;~Object;)V" fraction (dex-const-class "~Object;")
                   value)))
  (:method "ofObject" "(F)~Keyframe;" (fraction) (:public :static)
    (java-return (java-new "~Keyframe$Simple;" "(F~Class;~Object;)V" fraction (dex-const-class "~Object;") 0)))
  (:get "hasValue" "hasValue")
  (:method "getValue" "()~Object;" () (:public :abstract))
  (:method "setValue" "(~Object;)V" (value) (:public :abstract))
  (:get "getFraction" "fraction")
  (:set "setFraction" "fraction" fraction)
  (:get "getInterpolator" "interpolator")
  (:set "setInterpolator" "interpolator" interpolator)
  (:get "getType" "type")
  (:method "clone" "()~Keyframe;" () (:public :abstract))
  (:bridge "clone" "()~Object;" "()~Keyframe;"))
(java-class "~Keyframe$Simple;"
  (:super "~Keyframe;" :access (:private :static :final) :source t :outer "~Keyframe;")
  (:field "value" "~Object;" (:private))
  (:method "<init>" "(F~Class;~Object;)V" (fraction type value) (:constructor)
    (dex-invoke-direct this "~Keyframe;" "<init>" "()V")
    (dex-iput this "~Keyframe;" "fraction" "F" fraction)
    (dex-iput-object this "~Keyframe;" "type" "~Class;" type)
    (java-self "setValue" this value)
    (dex-iput-boolean this "~Keyframe;" "hasValue" "Z" (b2i (dex-if-nez value))))
  (:method "getValue" "()~Object;" () (:public)
    (when (dex-if-nez (java-field "value")) (java-return (java-field "value")))
    (java-return (if (dex-if-eq (dex-iget-object this "~Keyframe;" "type" "~Class;") (dex-const-class "F"))
                   (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" (dex-const-float #x0))
                   (if (dex-if-eq (dex-iget-object this "~Keyframe;" "type" "~Class;") (dex-const-class "I"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 0)
                     0))))
  (:method "setValue" "(~Object;)V" (value) (:public)
    :form
    (let ((n 0) (n-2 0))
      (block method
        (if (and
              (java-instance n "~Number;" value)
              (dex-if-eq (dex-iget-object this "~Keyframe;" "type" "~Class;") (dex-const-class "F")))
          (setq value (dex-invoke-static "~Float;" "valueOf" "(F)~Float;"
                        (dex-invoke-virtual n "~Number;" "floatValue" "()F")))
          (when (and
                  (java-instance n-2 "~Number;" value)
                  (dex-if-eq (dex-iget-object this "~Keyframe;" "type" "~Class;") (dex-const-class "I")))
            (setq value (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                          (dex-invoke-virtual n-2 "~Number;" "intValue" "()I")))))
        (java-set-field "value" value)
        (dex-iput-boolean this "~Keyframe;" "hasValue" "Z" (b2i (dex-if-nez value))))))
  (:method "clone" "()~Keyframe;" () (:public)
    (let ((k (java-new :self "(F~Class;~Object;)V" (dex-iget this "~Keyframe;" "fraction" "F")
               (dex-iget-object this "~Keyframe;" "type" "~Class;") (java-field "value"))))
      (dex-invoke-virtual k :self "setInterpolator" "(~TimeInterpolator;)V"
        (dex-invoke-virtual this :self "getInterpolator" "()~TimeInterpolator;"))
      (java-return k)))
  (:bridge "clone" "()~Object;" "()~Keyframe;"))
(java-class "Landroid/animation/LayoutTransition;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("CHANGE_APPEARING" 0) ("CHANGE_DISAPPEARING" 1) ("APPEARING" 2) ("DISAPPEARING" 3) ("CHANGING" 4))
  (:super-init "()V" ())
  (:method "enableTransitionType" "(I)V" (transition-type) (:public))
  (:method "disableTransitionType" "(I)V" (transition-type) (:public))
  (:method "setDuration" "(J)V" (duration) (:public))
  (:method "setAnimateParentHierarchy" "(Z)V" (animate-parent-hierarchy) (:public))
  (:method "isChangingLayout" "()Z" () (:public) (java-return 0)))
(java-class "~ObjectAnimator;"
  (:super "~ValueAnimator;" :access (:public :final) :source t)
  (:field "autoCancelled" "~Set;" (:private :static :final))
  (:field "target" "~Object;" (:private))
  (:field "propertyName" "~String;" (:private))
  (:field "autoCancel" "Z" (:private))
  (:super-init "()V" ())
  (:method "<init>" "(~Object;~String;)V" (target property-name) (:private :constructor)
    (dex-invoke-direct this "~ValueAnimator;" "<init>" "()V")
    (java-set-field "target" target)
    (java-set-field "propertyName" property-name))
  (:method "ofFloat" "(~Object;~String;[F)~ObjectAnimator;" (target property-name values)
      (:public :static :varargs)
    (let ((a (java-new :self "(~Object;~String;)V" target property-name)))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofFloat" "(~String;[F)~PropertyValuesHolder;"
            property-name values)))
      (java-return a)))
  (:method "ofFloat" "(~Object;~Property;[F)~ObjectAnimator;" (target property values)
      (:public :static :varargs)
    (let ((a (java-new :self "(~Object;~String;)V" target
               (dex-invoke-virtual property "~Property;" "getName" "()~String;"))))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofFloat" "(~Property;[F)~PropertyValuesHolder;"
            property values)))
      (java-return a)))
  (:method "ofInt" "(~Object;~String;[I)~ObjectAnimator;" (target property-name values)
      (:public :static :varargs)
    (let ((a (java-new :self "(~Object;~String;)V" target property-name)))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofInt" "(~String;[I)~PropertyValuesHolder;"
            property-name values)))
      (java-return a)))
  (:method "ofInt" "(~Object;~Property;[I)~ObjectAnimator;" (target property values)
      (:public :static :varargs)
    (let ((a (java-new :self "(~Object;~String;)V" target
               (dex-invoke-virtual property "~Property;" "getName" "()~String;"))))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofInt" "(~Property;[I)~PropertyValuesHolder;" property
            values)))
      (java-return a)))
  (:method "ofArgb" "(~Object;~String;[I)~ObjectAnimator;" (target property-name values)
      (:public :static :varargs)
    (let ((a (dex-invoke-static :self "ofInt" "(~Object;~String;[I)~ObjectAnimator;" target property-name
               values)))
      (dex-invoke-virtual a :self "setEvaluator" "(~TypeEvaluator;)V"
        (dex-invoke-static "~ArgbEvaluator;" "getInstance" "()~ArgbEvaluator;"))
      (java-return a)))
  (:method "ofObject" "(~Object;~String;~TypeEvaluator;[~Object;)~ObjectAnimator;"
      (target property-name evaluator values) (:public :static :varargs)
    (let ((a (java-new :self "(~Object;~String;)V" target property-name)))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofObject"
            "(~String;~TypeEvaluator;[~Object;)~PropertyValuesHolder;" property-name evaluator values)))
      (java-return a)))
  (:method "ofObject" "(~Object;~Property;~TypeEvaluator;[~Object;)~ObjectAnimator;"
      (target property evaluator values) (:public :static :varargs)
    (let ((a (java-new :self "(~Object;~String;)V" target
               (dex-invoke-virtual property "~Property;" "getName" "()~String;"))))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofObject"
            "(~Property;~TypeEvaluator;[~Object;)~PropertyValuesHolder;" property evaluator values)))
      (java-return a)))
  (:method "ofObject" "(~Object;~Property;~TypeConverter;~TypeEvaluator;[~Object;)~ObjectAnimator;"
      (target property converter evaluator values) (:public :static :varargs)
    (let ((a (java-new :self "(~Object;~String;)V" target
               (dex-invoke-virtual property "~Property;" "getName" "()~String;"))))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofObject"
            "(~Property;~TypeConverter;~TypeEvaluator;[~Object;)~PropertyValuesHolder;" property converter
            evaluator values)))
      (java-return a)))
  (:method "ofObject" "(~Object;~String;~TypeConverter;~Path;)~ObjectAnimator;"
      (target property-name converter path) (:public :static)
    (let ((a (java-new :self "(~Object;~String;)V" target property-name)))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofObject"
            "(~String;~TypeConverter;~Path;)~PropertyValuesHolder;" property-name converter path)))
      (java-return a)))
  (:method "ofObject" "(~Object;~Property;~TypeConverter;~Path;)~ObjectAnimator;"
      (target property converter path) (:public :static)
    (let ((a (java-new :self "(~Object;~String;)V" target
               (dex-invoke-virtual property "~Property;" "getName" "()~String;"))))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofObject"
            "(~Property;~TypeConverter;~Path;)~PropertyValuesHolder;" property converter path)))
      (java-return a)))
  (:method "ofFloat" "(~Object;~String;~String;~Path;)~ObjectAnimator;"
      (target x-property-name y-property-name path) (:public :static)
    (let ((a (java-new :self "(~Object;~String;)V" target 0)))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofPathAxis"
            "(~String;~Property;~Path;I)~PropertyValuesHolder;" x-property-name 0 path 0)
          (dex-invoke-static "~PropertyValuesHolder;" "ofPathAxis"
            "(~String;~Property;~Path;I)~PropertyValuesHolder;" y-property-name 0 path 1)))
      (java-return a)))
  (:method "ofFloat" "(~Object;~Property;~Property;~Path;)~ObjectAnimator;"
      (target x-property y-property path) (:public :static)
    (let ((a (java-new :self "(~Object;~String;)V" target 0)))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V"
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofPathAxis"
            "(~String;~Property;~Path;I)~PropertyValuesHolder;" 0 x-property path 0)
          (dex-invoke-static "~PropertyValuesHolder;" "ofPathAxis"
            "(~String;~Property;~Path;I)~PropertyValuesHolder;" 0 y-property path 1)))
      (java-return a)))
  (:method "ofPropertyValuesHolder" "(~Object;[~PropertyValuesHolder;)~ObjectAnimator;" (target values)
      (:public :static :varargs)
    (let ((a (java-new :self "(~Object;~String;)V" target 0)))
      (dex-invoke-virtual a :self "setValues" "([~PropertyValuesHolder;)V" values)
      (java-return a)))
  (:method "setPropertyName" "(~String;)V" (property-name) (:public)
    (when (and
            (dex-if-nez (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;"))
            (dex-if-gtz (dex-array-length (dex-iget-object this "~ValueAnimator;" "values"
                                            "[~PropertyValuesHolder;"))))
      (dex-invoke-virtual
        (dex-aget-object (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;") 0)
        "~PropertyValuesHolder;" "setPropertyName" "(~String;)V" property-name))
    (java-set-field "propertyName" property-name))
  (:method "setProperty" "(~Property;)V" (property) (:public)
    (when (and
            (dex-if-nez (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;"))
            (dex-if-gtz (dex-array-length (dex-iget-object this "~ValueAnimator;" "values"
                                            "[~PropertyValuesHolder;"))))
      (dex-invoke-virtual
        (dex-aget-object (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;") 0)
        "~PropertyValuesHolder;" "setProperty" "(~Property;)V" property))
    (java-set-field "propertyName" (dex-invoke-virtual property "~Property;" "getName" "()~String;")))
  (:method "getPropertyName" "()~String;" () (:public)
    (when (or
            (or
              (dex-if-nez (java-field "propertyName"))
              (dex-if-eqz (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;")))
            (dex-if-eqz (dex-array-length (dex-iget-object this "~ValueAnimator;" "values"
                                            "[~PropertyValuesHolder;"))))
      (java-return (java-field "propertyName")))
    (let ((b (java-new "~StringBuilder;" "()V")))
      (java-for-each (h "[~PropertyValuesHolder;"
                       (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;"))
        (dex-invoke-virtual
          (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
            (if (dex-if-eqz (dex-invoke-virtual b "~StringBuilder;" "length" "()I"))
              (dex-const-string "")
              (dex-const-string ","))) "~StringBuilder;" "append" "(~String;)~StringBuilder;"
          (dex-invoke-virtual h "~PropertyValuesHolder;" "getPropertyName" "()~String;")))
      (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;"))))
  (:method "setFloatValues" "([F)V" (v) (:public :varargs)
    (dex-invoke-super this "~ValueAnimator;" "setFloatValues" "([F)V" v)
    (when (dex-if-nez (java-field "propertyName"))
      (dex-invoke-virtual
        (dex-aget-object (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;") 0)
        "~PropertyValuesHolder;" "setPropertyName" "(~String;)V" (java-field "propertyName"))))
  (:method "setIntValues" "([I)V" (v) (:public :varargs)
    (dex-invoke-super this "~ValueAnimator;" "setIntValues" "([I)V" v)
    (when (dex-if-nez (java-field "propertyName"))
      (dex-invoke-virtual
        (dex-aget-object (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;") 0)
        "~PropertyValuesHolder;" "setPropertyName" "(~String;)V" (java-field "propertyName"))))
  (:method "setObjectValues" "([~Object;)V" (v) (:public :varargs)
    (dex-invoke-super this "~ValueAnimator;" "setObjectValues" "([~Object;)V" v)
    (when (dex-if-nez (java-field "propertyName"))
      (dex-invoke-virtual
        (dex-aget-object (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;") 0)
        "~PropertyValuesHolder;" "setPropertyName" "(~String;)V" (java-field "propertyName"))))
  (:get "getTarget" "target")
  (:method "setTarget" "(~Object;)V" (target) (:public)
    (when (dex-if-ne (java-field "target") target)
      (progn
        (when (dex-if-nez (dex-invoke-virtual this :self "isStarted" "()Z"))
          (dex-invoke-virtual this :self "cancel" "()V"))
        (java-set-field "target" target))))
  (:set "setAutoCancel" "autoCancel" cancel)
  (:method "setDuration" "(J)~ObjectAnimator;" (duration) (:public)
    (dex-invoke-super this "~ValueAnimator;" "setDuration" "(J)~ValueAnimator;" duration)
    (java-return this))
  (:method "setupStartValues" "()V" () (:public)
    (when (dex-if-nez (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;"))
      (java-for-each (h "[~PropertyValuesHolder;"
                       (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;"))
        (dex-invoke-virtual h "~PropertyValuesHolder;" "setupStart" "(~Object;)V" (java-field "target")))))
  (:method "start" "()V" () (:public)
    (when (dex-if-nez (java-field "autoCancel"))
      (progn
        (java-for-each (a "[~ObjectAnimator;" (dex-check-cast "[~ObjectAnimator;"
                                                (dex-invoke-interface (java-sget "autoCancelled") "~Set;"
                                                  "toArray" "([~Object;)[~Object;"
                                                  (dex-new-array "[~ObjectAnimator;" 0))))
          (when (and
                  (and
                    (and (dex-if-ne a this) (dex-if-nez (dex-invoke-virtual a :self "isRunning" "()Z")))
                    (dex-if-eq (dex-iget-object a :self "target" "~Object;") (java-field "target")))
                  (dex-if-nez (dex-invoke-static "Ljava/util/Objects;" "equals" "(~Object;~Object;)Z"
                                (java-self "getPropertyName" a) (java-self "getPropertyName" this))))
            (dex-invoke-virtual a :self "cancel" "()V")))
        (dex-invoke-interface (java-sget "autoCancelled") "~Set;" "add" "(~Object;)Z" this)))
    (java-self "setupStartValues" this)
    (dex-invoke-super this "~ValueAnimator;" "start" "()V"))
  (:method "animateValue" "(F)V" (fraction) ()
    (when (or
            (dex-if-eqz (java-field "target"))
            (dex-if-eqz (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;")))
      (java-return))
    (let ((t% (dex-invoke-interface (dex-invoke-virtual this :self "getInterpolator" "()~TimeInterpolator;")
                "~TimeInterpolator;" "getInterpolation" "(F)F" fraction)))
      (java-for-each (h "[~PropertyValuesHolder;"
                       (dex-iget-object this "~ValueAnimator;" "values" "[~PropertyValuesHolder;"))
        (dex-invoke-virtual h "~PropertyValuesHolder;" "apply" "(~Object;~Object;)V" (java-field "target")
          (dex-invoke-virtual h "~PropertyValuesHolder;" "value" "(F)~Object;" t%)))))
  (:method "clone" "()~ObjectAnimator;" () (:public)
    (java-return (dex-check-cast :self (dex-invoke-super this "~ValueAnimator;" "clone" "()~ValueAnimator;"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "ObjectAnimator{" ("~String;" (java-self "getPropertyName" this)) "}")))
  (:bridge "setDuration" "(J)~ValueAnimator;" "(J)~ObjectAnimator;")
  (:bridge "clone" "()~ValueAnimator;" "()~ObjectAnimator;")
  (:bridge "setDuration" "(J)~Animator;" "(J)~ObjectAnimator;")
  (:bridge "clone" "()~Animator;" "()~ObjectAnimator;")
  (:bridge "clone" "()~Object;" "()~ObjectAnimator;")
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "autoCancelled"
      (dex-invoke-static "Ljava/util/Collections;" "newSetFromMap" "(~Map;)~Set;"
        (java-new "Ljava/util/WeakHashMap;" "()V")))))
(java-class "Landroid/animation/PointFEvaluator;"
  (:super "~Object;" :interfaces ("~TypeEvaluator;") :access (:public) :source t)
  (:field "reuse" "~PointF;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "reuse" 0))
  (:method "<init>" "(~PointF;)V" (reuse) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "reuse" reuse))
  (:method "evaluate" "(F~PointF;~PointF;)~PointF;" (fraction start-value end-value) (:public)
    (let ((x (dex-add-float (dex-iget start-value "~PointF;" "x" "F")
               (dex-mul-float fraction (dex-sub-float (dex-iget end-value "~PointF;" "x" "F")
                                         (dex-iget start-value "~PointF;" "x" "F"))))))
      (let ((y (dex-add-float (dex-iget start-value "~PointF;" "y" "F")
                 (dex-mul-float fraction (dex-sub-float (dex-iget end-value "~PointF;" "y" "F")
                                           (dex-iget start-value "~PointF;" "y" "F"))))))
        (when (dex-if-eqz (java-field "reuse")) (java-return (java-new "~PointF;" "(FF)V" x y)))
        (dex-invoke-virtual (java-field "reuse") "~PointF;" "set" "(FF)V" x y)
        (java-return (java-field "reuse")))))
  (:bridge "evaluate" "(F~Object;~Object;)~Object;" "(F~PointF;~PointF;)~PointF;"))
(java-class "~PropertyValuesHolder;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public) :source t)
  (:field "propertyName" "~String;" (:private))
  (:field "property" "~Property;" (:private))
  (:field "keyframes" "[~Keyframe;" (:private))
  (:field "evaluator" "~TypeEvaluator;" (:private))
  (:fields "~Method;" (:private) "setter" "getter")
  (:field "setterClass" "~Class;" (:private))
  (:field "converter" "~TypeConverter;" (:private))
  (:fields "[F" (:private) "pathX" "pathY" "pathDistance")
  (:field "axis" "I" (:private))
  (:method "<init>" "(~String;)V" (property-name) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keyframes" (dex-new-array "[~Keyframe;" 0))
    (java-set-field "axis" -1)
    (java-set-field "propertyName" property-name))
  (:method "<init>" "(~Property;)V" (property) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "keyframes" (dex-new-array "[~Keyframe;" 0))
    (java-set-field "axis" -1)
    (java-set-field "property" property)
    (when (dex-if-nez property)
      (java-set-field "propertyName" (dex-invoke-virtual property "~Property;" "getName" "()~String;"))))
  (:method "ofFloat" "(~String;[F)~PropertyValuesHolder;" (property-name values) (:public :static :varargs)
    (let ((h (java-new :self "(~String;)V" property-name)))
      (java-self "setFloatValues" h values)
      (java-return h)))
  (:method "ofFloat" "(~Property;[F)~PropertyValuesHolder;" (property values) (:public :static :varargs)
    (let ((h (java-new :self "(~Property;)V" property)))
      (java-self "setFloatValues" h values)
      (java-return h)))
  (:method "ofInt" "(~String;[I)~PropertyValuesHolder;" (property-name values) (:public :static :varargs)
    (let ((h (java-new :self "(~String;)V" property-name)))
      (java-self "setIntValues" h values)
      (java-return h)))
  (:method "ofInt" "(~Property;[I)~PropertyValuesHolder;" (property values) (:public :static :varargs)
    (let ((h (java-new :self "(~Property;)V" property))) (java-self "setIntValues" h values) (java-return h)))
  (:method "ofObject" "(~String;~TypeEvaluator;[~Object;)~PropertyValuesHolder;"
      (property-name evaluator values) (:public :static :varargs)
    (let ((h (java-new :self "(~String;)V" property-name)))
      (java-self "setObjectValues" h values)
      (java-self "setEvaluator" h evaluator)
      (java-return h)))
  (:method "ofObject" "(~Property;~TypeEvaluator;[~Object;)~PropertyValuesHolder;" (property evaluator values)
      (:public :static :varargs)
    (let ((h (java-new :self "(~Property;)V" property)))
      (java-self "setObjectValues" h values)
      (java-self "setEvaluator" h evaluator)
      (java-return h)))
  (:method "ofObject" "(~Property;~TypeConverter;~TypeEvaluator;[~Object;)~PropertyValuesHolder;"
      (property converter evaluator values) (:public :static :varargs)
    (let ((h (dex-invoke-static :self "ofObject" "(~Property;~TypeEvaluator;[~Object;)~PropertyValuesHolder;"
               property evaluator values)))
      (java-self "setConverter" h converter)
      (java-return h)))
  (:method "ofObject" "(~String;~TypeConverter;~Path;)~PropertyValuesHolder;" (property-name converter path)
      (:public :static)
    (let ((h (java-new :self "(~String;)V" property-name)))
      (java-self "setPath" h path -1)
      (java-self "setConverter" h converter)
      (java-return h)))
  (:method "ofObject" "(~Property;~TypeConverter;~Path;)~PropertyValuesHolder;" (property converter path)
      (:public :static)
    (let ((h (java-new :self "(~Property;)V" property)))
      (java-self "setPath" h path -1)
      (java-self "setConverter" h converter)
      (java-return h)))
  (:method "ofPathAxis" "(~String;~Property;~Path;I)~PropertyValuesHolder;" (property-name property path axis)
      (:static)
    (let ((h (if (dex-if-nez property)
               (java-new :self "(~Property;)V" property)
               (java-new :self "(~String;)V" property-name))))
      (java-self "setPath" h path axis)
      (java-return h)))
  (:method "ofKeyframe" "(~String;[~Keyframe;)~PropertyValuesHolder;" (property-name values)
      (:public :static :varargs)
    (let ((h (java-new :self "(~String;)V" property-name)))
      (java-self "setKeyframes" h values)
      (java-return h)))
  (:method "setFloatValues" "([F)V" (values) (:public :varargs)
    (java-self "frames" this (dex-array-length values)
      (dex-invoke-custom "~IntFunction;" "apply" "(I)~Object;"
        (:invoke-static :self "lambda$setFloatValues$0" "([FI)~Keyframe;") values)
      (dex-invoke-static "~Keyframe;" "ofFloat" "(F)~Keyframe;" (dex-int-to-float 0))))
  (:method "setIntValues" "([I)V" (values) (:public :varargs)
    (java-self "frames" this (dex-array-length values)
      (dex-invoke-custom "~IntFunction;" "apply" "(I)~Object;"
        (:invoke-static :self "lambda$setIntValues$1" "([II)~Keyframe;") values)
      (dex-invoke-static "~Keyframe;" "ofInt" "(F)~Keyframe;" (dex-int-to-float 0))))
  (:method "setObjectValues" "([~Object;)V" (values) (:public :varargs)
    (java-self "frames" this (dex-array-length values)
      (dex-invoke-custom "~IntFunction;" "apply" "(I)~Object;"
        (:invoke-static :self "lambda$setObjectValues$2" "([~Object;I)~Keyframe;") values)
      (dex-invoke-static "~Keyframe;" "ofObject" "(F)~Keyframe;" (dex-int-to-float 0))))
  (:method "setKeyframes" "([~Keyframe;)V" (values) (:public :varargs)
    (java-set-field "keyframes" (dex-new-array "[~Keyframe;" (dex-array-length values)))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-array-length values)) (setq i (dex-add-int i 1)))
        (let* ((%array-3 (java-field "keyframes")) (%index-4 i))
          (dex-aput-object %array-3 %index-4
            (dex-invoke-virtual (dex-aget-object values i) "~Keyframe;" "clone" "()~Keyframe;"))))))
  (:method "frames" "(I~IntFunction;~Keyframe;)V" (n make start) (:private)
    (java-set-field "keyframes" (dex-new-array "[~Keyframe;" (if (dex-if-eq n 1) 2 n)))
    (let* ((i 0))
      (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
        (let ((k (dex-check-cast "~Keyframe;"
                   (dex-invoke-interface make "~IntFunction;" "apply" "(I)~Object;" i))))
          (dex-invoke-virtual k "~Keyframe;" "setFraction" "(F)V"
            (if (dex-if-eq n 1)
              (dex-int-to-float 1)
              (dex-div-float (dex-int-to-float i) (dex-int-to-float (dex-sub-int n 1)))))
          (let* ((%array-3 (java-field "keyframes"))
                 (%index-4 (dex-add-int (dex-sub-int (dex-array-length (java-field "keyframes")) n) i)))
            (dex-aput-object %array-3 %index-4 k)))))
    (when (dex-if-eq n 1)
      (let* ((%array-6 (java-field "keyframes")) (%index-7 0)) (dex-aput-object %array-6 %index-7 start))))
  (:set "setEvaluator" "evaluator" evaluator)
  (:set "setConverter" "converter" converter)
  (:method "setPath" "(~Path;I)V" (path axis) (:private)
    (java-set-field "axis" axis)
    (let ((points (java-new "~ArrayList;" "()V")))
      (let ((measure (java-new "~PathMeasure;" "(~Path;Z)V" path 0)))
        (let ((total (dex-int-to-float 0)))
          (let ((pos (dex-new-array "[F" 2)))
            (block break-1
              (loop
                (block continue-2
                  (let ((length (dex-invoke-virtual measure "~PathMeasure;" "getLength" "()F")))
                    (let ((steps (if (dex-if-gtz (dex-cmpl-float length (dex-int-to-float 0)))
                                   (dex-invoke-static "~Math;" "max" "(II)I" 1
                                     (dex-invoke-static "~Math;" "min" "(II)I" 256
                                       (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                                            (dex-float-to-double (dex-div-float length (dex-int-to-float
                                                                                                         4)))))))
                                   0)))
                      (let* ((i 0))
                        (java-loop ((dex-if-le i steps) (setq i (dex-add-int i 1)))
                          (let ((d (dex-div-float (dex-mul-float length (dex-int-to-float i))
                                     (dex-int-to-float steps))))
                            (when (not (dex-if-nez (dex-invoke-virtual measure "~PathMeasure;" "getPosTan"
                                                     "(F[F[F)Z" d pos 0)))
                              (return-from break))
                            (dex-invoke-virtual points "~ArrayList;" "add" "(~Object;)Z"
                              (java-array "[F" (dex-aget pos 0) (dex-aget pos 1) (dex-add-float total d))))))
                      (setq total (dex-add-float total length)))))
                (unless (dex-if-nez (dex-invoke-virtual measure "~PathMeasure;" "nextContour" "()Z"))
                  (return-from break-1))))
            (let ((n (dex-invoke-virtual points "~ArrayList;" "size" "()I")))
              (java-set-field "pathX" (dex-new-array "[F" n))
              (java-set-field "pathY" (dex-new-array "[F" n))
              (java-set-field "pathDistance" (dex-new-array "[F" n))
              (let* ((i-2 0))
                (java-loop ((dex-if-lt i-2 n) (setq i-2 (dex-add-int i-2 1)))
                  (let* ((%array-8 (java-field "pathX")) (%index-9 i-2))
                    (dex-aput %array-8 %index-9
                      (dex-aget
                        (dex-check-cast "[F" (dex-invoke-virtual points "~ArrayList;" "get" "(I)~Object;" i-2))
                        0)))
                  (let* ((%array-10 (java-field "pathY")) (%index-11 i-2))
                    (dex-aput %array-10 %index-11
                      (dex-aget
                        (dex-check-cast "[F" (dex-invoke-virtual points "~ArrayList;" "get" "(I)~Object;" i-2))
                        1)))
                  (let* ((%array-12 (java-field "pathDistance")) (%index-13 i-2))
                    (dex-aput %array-12 %index-13
                      (dex-aget
                        (dex-check-cast "[F" (dex-invoke-virtual points "~ArrayList;" "get" "(I)~Object;" i-2))
                        2)))))
              (java-set-field "keyframes" (dex-new-array "[~Keyframe;" 0))))))))
  (:method "pathPoint" "(F)~PointF;" (t%) (:private)
    (let ((n (dex-array-length (java-field "pathDistance"))))
      (when (dex-if-eqz n) (java-return (java-new "~PointF;" "()V")))
      (let ((d (dex-mul-float
                 (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
                   (dex-invoke-static "~Math;" "min" "(FF)F" (dex-int-to-float 1) t%))
                 (dex-aget (java-field "pathDistance") (dex-sub-int n 1)))))
        (let ((i 1))
          (java-loop ((and
                        (dex-if-lt i (dex-sub-int n 1))
                        (dex-if-ltz (dex-cmpg-float (dex-aget (java-field "pathDistance") i) d))))
            (setq i (dex-add-int i 1)))
          (when (dex-if-eq n 1)
            (java-return (java-new "~PointF;" "(FF)V" (dex-aget (java-field "pathX") 0)
                           (dex-aget (java-field "pathY") 0))))
          (let ((span (dex-sub-float (dex-aget (java-field "pathDistance") i)
                        (dex-aget (java-field "pathDistance") (dex-sub-int i 1)))))
            (let ((f (if (dex-if-gtz (dex-cmpl-float span (dex-int-to-float 0)))
                       (dex-div-float
                         (dex-sub-float d (dex-aget (java-field "pathDistance") (dex-sub-int i 1))) span)
                       (dex-int-to-float 1))))
              (java-return (java-new "~PointF;" "(FF)V"
                             (dex-add-float (dex-aget (java-field "pathX") (dex-sub-int i 1))
                               (dex-mul-float f (dex-sub-float (dex-aget (java-field "pathX") i)
                                                  (dex-aget (java-field "pathX") (dex-sub-int i 1)))))
                             (dex-add-float (dex-aget (java-field "pathY") (dex-sub-int i 1))
                               (dex-mul-float f (dex-sub-float (dex-aget (java-field "pathY") i)
                                                  (dex-aget (java-field "pathY") (dex-sub-int i 1)))))))))))))
  (:method "setPropertyName" "(~String;)V" (property-name) (:public)
    (java-set-field "propertyName" property-name)
    (java-set-field "setter" (let ((%value-1 0)) (java-set-field "getter" %value-1) %value-1)))
  (:get "getPropertyName" "propertyName")
  (:set "setProperty" "property" property)
  (:method "value" "(F)~Object;" (t%) ()
    :form
    (let ((p-2 0) (q 0) (p-3 0) (q-2 0))
      (block method
        (when (dex-if-nez (java-field "pathDistance"))
          (let ((p (java-self "pathPoint" this t%)))
            (java-return (if (dex-if-eqz (java-field "axis"))
                           (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" (dex-iget p "~PointF;" "x" "F"))
                           (if (dex-if-eq (java-field "axis") 1)
                             (dex-invoke-static "~Float;" "valueOf" "(F)~Float;"
                               (dex-iget p "~PointF;" "y" "F"))
                             p)))))
        (let ((k (java-field "keyframes")))
          (when (dex-if-eqz (dex-array-length k)) (java-return 0))
          (when (dex-if-eq (dex-array-length k) 1)
            (java-return (dex-invoke-virtual (dex-aget-object k 0) "~Keyframe;" "getValue" "()~Object;")))
          (let ((i 1))
            (java-loop ((and
                          (dex-if-lt i (dex-sub-int (dex-array-length k) 1))
                          (dex-if-gtz (dex-cmpl-float t% (dex-invoke-virtual (dex-aget-object k i)
                                                           "~Keyframe;" "getFraction" "()F")))))
              (setq i (dex-add-int i 1)))
            (let ((a (dex-aget-object k (dex-sub-int i 1))))
              (let ((b (dex-aget-object k i)))
                (let ((span (dex-sub-float (dex-invoke-virtual b "~Keyframe;" "getFraction" "()F")
                              (dex-invoke-virtual a "~Keyframe;" "getFraction" "()F"))))
                  (let ((f (if (dex-if-eqz (dex-cmpl-float span (dex-int-to-float 0)))
                             (dex-int-to-float 1)
                             (dex-div-float
                               (dex-sub-float t% (dex-invoke-virtual a "~Keyframe;" "getFraction" "()F")) span))))
                    (when (dex-if-nez (dex-invoke-virtual b "~Keyframe;" "getInterpolator"
                                        "()~TimeInterpolator;"))
                      (setq f (dex-invoke-interface
                                (dex-invoke-virtual b "~Keyframe;" "getInterpolator" "()~TimeInterpolator;")
                                "~TimeInterpolator;" "getInterpolation" "(F)F" f)))
                    (let ((x (dex-invoke-virtual a "~Keyframe;" "getValue" "()~Object;")))
                      (let ((y (dex-invoke-virtual b "~Keyframe;" "getValue" "()~Object;")))
                        (when (dex-if-nez (java-field "evaluator"))
                          (java-return (dex-invoke-interface (java-field "evaluator") "~TypeEvaluator;"
                                         "evaluate" "(F~Object;~Object;)~Object;" f x y)))
                        (when (and (java-instance p-2 "~Integer;" x) (java-instance q "~Integer;" y))
                          (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                                         (dex-float-to-int (dex-add-float
                                                             (dex-int-to-float (dex-invoke-virtual p-2
                                                                                 "~Integer;" "intValue" "()I"))
                                                             (dex-mul-float f (dex-int-to-float (dex-sub-int
                                                                                                  (dex-invoke-virtual
                                                                                                    q
                                                                                                    "~Integer;"
                                                                                                    "intValue"
                                                                                                    "()I") (dex-invoke-virtual
                                                                                                             p-2
                                                                                                             "~Integer;"
                                                                                                             "intValue"
                                                                                                             "()I")))))))))
                        (when (and (java-instance p-3 "~Number;" x) (java-instance q-2 "~Number;" y))
                          (java-return (dex-invoke-static "~Float;" "valueOf" "(F)~Float;"
                                         (dex-add-float (dex-invoke-virtual p-3 "~Number;" "floatValue" "()F")
                                           (dex-mul-float f (dex-sub-float
                                                              (dex-invoke-virtual q-2 "~Number;" "floatValue"
                                                                "()F") (dex-invoke-virtual p-3 "~Number;"
                                                                         "floatValue" "()F")))))))
                        (java-return (if (dex-if-ltz (dex-cmpg-float f (dex-int-to-float 1))) x y)))))))))))))
  (:method "setupStart" "(~Object;)V" (target) ()
    (when (dex-if-eqz target) (java-return))
    (java-for-each (k "[~Keyframe;" (java-field "keyframes"))
      (when (dex-if-nez (dex-invoke-virtual k "~Keyframe;" "hasValue" "()Z")) (return-from continue))
      (let ((v 0))
        (dex-try
          (if (dex-if-nez (java-field "property"))
            (setq v (dex-invoke-virtual (java-field "property") "~Property;" "get" "(~Object;)~Object;" target))
            (progn
              (when (dex-if-eqz (java-field "getter"))
                (java-set-field "getter" (dex-invoke-virtual
                                           (dex-invoke-virtual target "~Object;" "getClass" "()~Class;")
                                           "~Class;" "getMethod" "(~String;[~Class;)~Method;"
                                           (java-string "get" ("~String;" (java-static "capital" (java-field
                                                                                                   "propertyName"))))
                                           (java-array "[~Class;"))))
              (setq v (dex-invoke-virtual (java-field "getter") "~Method;" "invoke"
                        "(~Object;[~Object;)~Object;" target (java-array "[~Object;")))))
          (:catch ("Ljava/lang/ReflectiveOperationException;" "~RuntimeException;") e))
        (when (dex-if-nez v) (dex-invoke-virtual k "~Keyframe;" "setValue" "(~Object;)V" v)))))
  (:method "apply" "(~Object;~Object;)V" (target value) ()
    :form
    (let ((n 0) (n-2 0))
      (block method
        (when (or (dex-if-eqz target) (dex-if-eqz value)) (java-return))
        (when (dex-if-nez (java-field "converter"))
          (setq value (dex-invoke-virtual (java-field "converter") "~TypeConverter;" "convert"
                        "(~Object;)~Object;" value)))
        (when (dex-if-nez (java-field "property"))
          (progn
            (dex-invoke-virtual (java-field "property") "~Property;" "set" "(~Object;~Object;)V" target value)
            (java-return)))
        (dex-try
          (progn
            (when (or
                    (dex-if-eqz (java-field "setter"))
                    (dex-if-ne (java-field "setterClass")
                      (dex-invoke-virtual target "~Object;" "getClass" "()~Class;")))
              (progn
                (java-set-field "setter" 0)
                (java-set-field "setterClass" (dex-invoke-virtual target "~Object;" "getClass" "()~Class;"))
                (let ((name (java-string "set" ("~String;" (java-static "capital" (java-field "propertyName"))))))
                  (java-for-each (m "[~Method;" (dex-invoke-virtual (java-field "setterClass") "~Class;"
                                                  "getMethods" "()[~Method;"))
                    (when (or
                            (not (dex-if-nez (dex-invoke-virtual
                                               (dex-invoke-virtual m "~Method;" "getName" "()~String;")
                                               "~String;" "equals" "(~Object;)Z" name)))
                            (dex-if-ne (dex-invoke-virtual m "~Method;" "getParameterCount" "()I") 1))
                      (return-from continue))
                    (let ((p (dex-aget-object
                               (dex-invoke-virtual m "~Method;" "getParameterTypes" "()[~Class;") 0)))
                      (when (or
                              (or
                                (dex-if-eqz (java-field "setter"))
                                (and
                                  (dex-if-nez (dex-instance-of value "~Float;"))
                                  (dex-if-eq p (dex-const-class "F"))))
                              (and
                                (dex-if-nez (dex-instance-of value "~Integer;"))
                                (dex-if-eq p (dex-const-class "I"))))
                        (java-set-field "setter" m))))
                  (when (dex-if-eqz (java-field "setter")) (java-return)))))
            (let ((p-2 (dex-aget-object
                         (dex-invoke-virtual (java-field "setter") "~Method;" "getParameterTypes" "()[~Class;")
                         0)))
              (if (and (dex-if-eq p-2 (dex-const-class "F")) (java-instance n "~Number;" value))
                (setq value (dex-invoke-static "~Float;" "valueOf" "(F)~Float;"
                              (dex-invoke-virtual n "~Number;" "floatValue" "()F")))
                (when (and (dex-if-eq p-2 (dex-const-class "I")) (java-instance n-2 "~Number;" value))
                  (setq value (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                                (dex-invoke-virtual n-2 "~Number;" "intValue" "()I")))))
              (dex-invoke-virtual (java-field "setter") "~Method;" "invoke" "(~Object;[~Object;)~Object;"
                target (java-array "[~Object;" value))))
          (:catch ("Ljava/lang/ReflectiveOperationException;" "~RuntimeException;") e)))))
  (:method "capital" "(~String;)~String;" (s) (:private :static)
    (java-return (if (or (dex-if-eqz s) (dex-if-nez (dex-invoke-virtual s "~String;" "isEmpty" "()Z")))
                   (dex-const-string "")
                   (java-string
                     ("C" (dex-invoke-static "Ljava/lang/Character;" "toUpperCase" "(C)C"
                            (dex-invoke-virtual s "~String;" "charAt" "(I)C" 0)))
                     ("~String;" (dex-invoke-virtual s "~String;" "substring" "(I)~String;" 1))))))
  (:method "clone" "()~PropertyValuesHolder;" () (:public)
    (dex-try
      (let ((h (dex-check-cast :self (dex-invoke-super this "~Object;" "clone" "()~Object;"))))
        (java-self "setKeyframes" h (java-field "keyframes"))
        (java-return h))
      (:catch ("Ljava/lang/CloneNotSupportedException;") e
        (dex-throw (java-new "~AssertionError;" "(~Object;)V" e)))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string ("~String;" (java-field "propertyName")) ": "
                   ("I" (dex-array-length (java-field "keyframes"))) " keyframes")))
  (:bridge "clone" "()~Object;" "()~PropertyValuesHolder;")
  (:method "lambda$setFloatValues$0" "([FI)~Keyframe;" (values i) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Keyframe;" "ofFloat" "(FF)~Keyframe;" (dex-int-to-float 0)
                   (dex-aget values i))))
  (:method "lambda$setIntValues$1" "([II)~Keyframe;" (values i) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Keyframe;" "ofInt" "(FI)~Keyframe;" (dex-int-to-float 0)
                   (dex-aget values i))))
  (:method "lambda$setObjectValues$2" "([~Object;I)~Keyframe;" (values i) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Keyframe;" "ofObject" "(F~Object;)~Keyframe;" (dex-int-to-float 0)
                   (dex-aget-object values i)))))
(java-class "~RectEvaluator;"
  (:super "~Object;" :interfaces ("~TypeEvaluator;") :access (:public) :source t)
  (:field "reuse" "~Rect;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "reuse" 0))
  (:method "<init>" "(~Rect;)V" (reuse) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "reuse" reuse))
  (:method "evaluate" "(F~Rect;~Rect;)~Rect;" (fraction start-value end-value) (:public)
    (let ((l (dex-add-int (dex-iget start-value "~Rect;" "left" "I")
               (dex-float-to-int (dex-mul-float
                                   (dex-int-to-float (dex-sub-int (dex-iget end-value "~Rect;" "left" "I")
                                                       (dex-iget start-value "~Rect;" "left" "I"))) fraction)))))
      (let ((t% (dex-add-int (dex-iget start-value "~Rect;" "top" "I")
                  (dex-float-to-int (dex-mul-float
                                      (dex-int-to-float (dex-sub-int (dex-iget end-value "~Rect;" "top" "I")
                                                          (dex-iget start-value "~Rect;" "top" "I"))) fraction)))))
        (let ((r (dex-add-int (dex-iget start-value "~Rect;" "right" "I")
                   (dex-float-to-int (dex-mul-float
                                       (dex-int-to-float (dex-sub-int
                                                           (dex-iget end-value "~Rect;" "right" "I")
                                                           (dex-iget start-value "~Rect;" "right" "I")))
                                       fraction)))))
          (let ((b (dex-add-int (dex-iget start-value "~Rect;" "bottom" "I")
                     (dex-float-to-int (dex-mul-float
                                         (dex-int-to-float (dex-sub-int
                                                             (dex-iget end-value "~Rect;" "bottom" "I")
                                                             (dex-iget start-value "~Rect;" "bottom" "I")))
                                         fraction)))))
            (when (dex-if-eqz (java-field "reuse")) (java-return (java-new "~Rect;" "(IIII)V" l t% r b)))
            (dex-invoke-virtual (java-field "reuse") "~Rect;" "set" "(IIII)V" l t% r b)
            (java-return (java-field "reuse")))))))
  (:bridge "evaluate" "(F~Object;~Object;)~Object;" "(F~Rect;~Rect;)~Rect;"))
(java-class "~StateListAnimator;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public) :source t)
  (:fields "~ArrayList;" (:private) "specs" "animators")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "specs" (java-new "~ArrayList;" "()V"))
    (java-set-field "animators" (java-new "~ArrayList;" "()V")))
  (:method "addState" "([I~Animator;)V" (specs animator) (:public)
    (dex-invoke-virtual (java-field "specs") "~ArrayList;" "add" "(~Object;)Z" specs)
    (dex-invoke-virtual (java-field "animators") "~ArrayList;" "add" "(~Object;)Z" animator))
  (:method "jumpToCurrentState" "()V" () (:public)
    (java-for-each (a "~ArrayList;" (java-field "animators") :as "~Animator;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-invoke-virtual a "~Animator;" "isRunning" "()Z"))
        (dex-invoke-virtual a "~Animator;" "end" "()V"))))
  (:method "clone" "()~StateListAnimator;" () (:public)
    (let ((s (java-new :self "()V")))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "animators") "~ArrayList;" "size" "()I"))
                    (setq i (dex-add-int i 1)))
          (java-self "addState" s
            (dex-check-cast "[I" (dex-invoke-virtual (java-field "specs") "~ArrayList;" "get" "(I)~Object;" i))
            (dex-invoke-virtual
              (dex-check-cast "~Animator;"
                (dex-invoke-virtual (java-field "animators") "~ArrayList;" "get" "(I)~Object;" i))
              "~Animator;" "clone" "()~Animator;"))))
      (java-return s)))
  (:bridge "clone" "()~Object;" "()~StateListAnimator;"))
(java-class "~TimeInterpolator;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "getInterpolation" "(F)F" (input) (:public :abstract)))
(java-class "~TypeConverter;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:fields "~Class;" (:private :final) "fromClass" "toClass")
  (:method "<init>" "(~Class;~Class;)V" (from-class to-class) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "fromClass" from-class)
    (java-set-field "toClass" to-class))
  (:method "convert" "(~Object;)~Object;" (value) (:public :abstract))
  (:get "getTargetType" "toClass" ())
  (:get "getSourceType" "fromClass" ()))
(java-class "~TypeEvaluator;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "evaluate" "(F~Object;~Object;)~Object;" (fraction start-value end-value) (:public :abstract)))
(java-class "~ValueAnimator;"
  (:super "~Animator;" :access (:public) :source t)
  (:consts ("RESTART" 1) ("REVERSE" 2) ("INFINITE" -1))
  (:field "durationScale" "F" (:private :static))
  (:fields "J" (:private) "duration" "startDelay" "startTime")
  (:field "values" "[~PropertyValuesHolder;")
  (:field "interpolator" "~TimeInterpolator;" (:private))
  (:field "fraction" "F" (:private))
  (:field "running" "Z" (:private))
  (:fields "I" (:private) "repeatCount" "repeatMode")
  (:field "updateListeners" "~ArrayList;" (:private))
  (:field "frame" "~Choreographer$FrameCallback;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Animator;" "<init>" "()V")
    (java-set-field "duration" (dex-int-to-long 300))
    (java-set-field "startTime" (dex-int-to-long -1))
    (java-set-field "interpolator"
      (dex-invoke-custom "~TimeInterpolator;" "getInterpolation" "(F)F"
        (:invoke-static :self "lambda$new$0" "(F)F")))
    (java-set-field "repeatMode" (java-sget "RESTART"))
    (java-set-field "updateListeners" (java-new "~ArrayList;" "()V"))
    (java-set-field "frame" (dex-invoke-custom "~Choreographer$FrameCallback;" "doFrame" "(J)V"
                              (:invoke-virtual :self "doFrame" "(J)V") this)))
  (:method "ofFloat" "([F)~ValueAnimator;" (values) (:public :static :varargs)
    (let ((a (java-new :self "()V"))) (java-self "setFloatValues" a values) (java-return a)))
  (:method "ofInt" "([I)~ValueAnimator;" (values) (:public :static :varargs)
    (let ((a (java-new :self "()V"))) (java-self "setIntValues" a values) (java-return a)))
  (:method "getDurationScale" "()F" () (:public :static) (java-return (java-sget "durationScale")))
  (:method "areAnimatorsEnabled" "()Z" () (:public :static)
    (java-return (b2i (dex-if-nez (dex-cmpl-float (java-sget "durationScale") (dex-int-to-float 0))))))
  (:method "registerDurationScaleChangeListener" "(~ValueAnimator$DurationScaleChangeListener;)Z" (listener)
      (:public :static)
    (java-return 1))
  (:method "unregisterDurationScaleChangeListener" "(~ValueAnimator$DurationScaleChangeListener;)Z" (listener)
      (:public :static)
    (java-return 1))
  (:method "ofArgb" "([I)~ValueAnimator;" (values) (:public :static :varargs)
    (let ((a (java-static "ofInt" values)))
      (java-self "setEvaluator" a (dex-invoke-static "~ArgbEvaluator;" "getInstance" "()~ArgbEvaluator;"))
      (java-return a)))
  (:method "ofObject" "(~TypeEvaluator;[~Object;)~ValueAnimator;" (evaluator values)
      (:public :static :varargs)
    (let ((a (java-new :self "()V")))
      (java-self "setObjectValues" a values)
      (java-self "setEvaluator" a evaluator)
      (java-return a)))
  (:method "ofPropertyValuesHolder" "([~PropertyValuesHolder;)~ValueAnimator;" (values)
      (:public :static :varargs)
    (let ((a (java-new :self "()V"))) (java-self "setValues" a values) (java-return a)))
  (:method "setFloatValues" "([F)V" (v) (:public :varargs)
    (if (or (dex-if-eqz (java-field "values")) (dex-if-eqz (dex-array-length (java-field "values"))))
      (java-self "setValues" this
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofFloat" "(~String;[F)~PropertyValuesHolder;"
            (dex-const-string "") v)))
      (dex-invoke-virtual (dex-aget-object (java-field "values") 0) "~PropertyValuesHolder;" "setFloatValues"
        "([F)V" v)))
  (:method "setIntValues" "([I)V" (v) (:public :varargs)
    (if (or (dex-if-eqz (java-field "values")) (dex-if-eqz (dex-array-length (java-field "values"))))
      (java-self "setValues" this
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofInt" "(~String;[I)~PropertyValuesHolder;"
            (dex-const-string "") v)))
      (dex-invoke-virtual (dex-aget-object (java-field "values") 0) "~PropertyValuesHolder;" "setIntValues"
        "([I)V" v)))
  (:method "setObjectValues" "([~Object;)V" (v) (:public :varargs)
    (if (or (dex-if-eqz (java-field "values")) (dex-if-eqz (dex-array-length (java-field "values"))))
      (java-self "setValues" this
        (java-array "[~PropertyValuesHolder;"
          (dex-invoke-static "~PropertyValuesHolder;" "ofObject"
            "(~String;~TypeEvaluator;[~Object;)~PropertyValuesHolder;" (dex-const-string "") 0 v)))
      (dex-invoke-virtual (dex-aget-object (java-field "values") 0) "~PropertyValuesHolder;" "setObjectValues"
        "([~Object;)V" v)))
  (:set "setValues" "values" values (:public :varargs))
  (:get "getValues" "values")
  (:method "setEvaluator" "(~TypeEvaluator;)V" (value) (:public)
    (when (and
            (and (dex-if-nez value) (dex-if-nez (java-field "values")))
            (dex-if-gtz (dex-array-length (java-field "values"))))
      (dex-invoke-virtual (dex-aget-object (java-field "values") 0) "~PropertyValuesHolder;" "setEvaluator"
        "(~TypeEvaluator;)V" value)))
  (:method "setDuration" "(J)~ValueAnimator;" (duration) (:public)
    (java-set-field "duration" duration)
    (java-return this))
  (:get "getDuration" "duration")
  (:get "getStartDelay" "startDelay")
  (:set "setStartDelay" "startDelay" start-delay)
  (:method "setInterpolator" "(~TimeInterpolator;)V" (value) (:public)
    (java-set-field "interpolator"
      (if (dex-if-nez value)
        value
        (dex-invoke-custom "~TimeInterpolator;" "getInterpolation" "(F)F"
          (:invoke-static :self "lambda$setInterpolator$1" "(F)F")))))
  (:get "getInterpolator" "interpolator")
  (:set "setRepeatCount" "repeatCount" value)
  (:get "getRepeatCount" "repeatCount")
  (:set "setRepeatMode" "repeatMode" value)
  (:get "getRepeatMode" "repeatMode")
  (:get "isRunning" "running")
  (:method "addUpdateListener" "(~ValueAnimator$AnimatorUpdateListener;)V" (listener) (:public)
    (dex-invoke-virtual (java-field "updateListeners") "~ArrayList;" "add" "(~Object;)Z" listener))
  (:method "removeUpdateListener" "(~ValueAnimator$AnimatorUpdateListener;)V" (listener) (:public)
    (dex-invoke-virtual (java-field "updateListeners") "~ArrayList;" "remove" "(~Object;)Z" listener))
  (:method "removeAllUpdateListeners" "()V" () (:public)
    (dex-invoke-virtual (java-field "updateListeners") "~ArrayList;" "clear" "()V"))
  (:get "getAnimatedFraction" "fraction")
  (:method "getAnimatedValue" "()~Object;" () (:public)
    (let ((t% (dex-invoke-interface (java-field "interpolator") "~TimeInterpolator;" "getInterpolation" "(F)F"
                (java-field "fraction"))))
      (java-return (if (and
                         (dex-if-nez (java-field "values"))
                         (dex-if-gtz (dex-array-length (java-field "values"))))
                     (dex-invoke-virtual (dex-aget-object (java-field "values") 0) "~PropertyValuesHolder;"
                       "value" "(F)~Object;" t%)
                     (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" t%)))))
  (:method "getAnimatedValue" "(~String;)~Object;" (property-name) (:public)
    (let ((t% (dex-invoke-interface (java-field "interpolator") "~TimeInterpolator;" "getInterpolation" "(F)F"
                (java-field "fraction"))))
      (when (dex-if-nez (java-field "values"))
        (java-for-each (h "[~PropertyValuesHolder;" (java-field "values"))
          (when (dex-if-nez (dex-invoke-virtual
                              (dex-invoke-virtual h "~PropertyValuesHolder;" "getPropertyName" "()~String;")
                              "~String;" "equals" "(~Object;)Z" property-name))
            (java-return (dex-invoke-virtual h "~PropertyValuesHolder;" "value" "(F)~Object;" t%)))))
      (java-return 0)))
  (:method "animateValue" "(F)V" (fraction) ())
  (:method "getCurrentPlayTime" "()J" () (:public)
    (java-return (if (dex-if-ltz (dex-cmp-long (java-field "startTime") (dex-int-to-long 0)))
                   (dex-int-to-long 0)
                   (dex-sub-long (dex-invoke-static "Landroid/os/SystemClock;" "uptimeMillis" "()J")
                     (java-field "startTime")))))
  (:method "setCurrentPlayTime" "(J)V" (play-time) (:public)
    (java-set-field "fraction"
      (if (dex-if-eqz (dex-cmp-long (java-field "duration") (dex-int-to-long 0)))
        (dex-int-to-float 1)
        (dex-invoke-static "~Math;" "min" "(FF)F" (dex-int-to-float 1)
          (dex-div-float (dex-long-to-float play-time) (dex-long-to-float (java-field "duration")))))))
  (:set "setCurrentFraction" "fraction" fraction)
  (:method "start" "()V" () (:public)
    (java-set-field "running" 1)
    (java-set-field "startTime" (dex-int-to-long -1))
    (when (dex-if-nez (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
      (java-for-each (l "~ArrayList;"
                       (java-new "~ArrayList;" "(~Collection;)V"
                         (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
                       :as "~Animator$AnimatorListener;" :by dex-invoke-virtual)
        (dex-invoke-interface l "~Animator$AnimatorListener;" "onAnimationStart" "(~Animator;)V" this)))
    (dex-invoke-virtual (dex-invoke-static "~Choreographer;" "getInstance" "()~Choreographer;")
      "~Choreographer;" "postFrameCallback" "(~Choreographer$FrameCallback;)V" (java-field "frame")))
  (:method "doFrame" "(J)V" (frame-time-nanos) (:private)
    (when (not (dex-if-nez (java-field "running"))) (java-return))
    (let ((now (dex-div-long frame-time-nanos (dex-int-to-long 1000000))))
      (when (dex-if-ltz (dex-cmp-long (java-field "startTime") (dex-int-to-long 0)))
        (java-set-field "startTime" (dex-add-long now (java-field "startDelay"))))
      (let ((scaled (dex-float-to-long (dex-mul-float (dex-long-to-float (java-field "duration"))
                                         (java-sget "durationScale")))))
        (java-set-field "fraction"
          (if (dex-if-lez (dex-cmp-long scaled (dex-int-to-long 0)))
            (dex-int-to-float 1)
            (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
              (dex-invoke-static "~Math;" "min" "(FF)F" (dex-int-to-float 1)
                (dex-div-float (dex-long-to-float (dex-sub-long now (java-field "startTime")))
                  (dex-long-to-float scaled))))))
        (java-self "animateValue" this (java-field "fraction"))
        (java-for-each (l "~ArrayList;"
                         (java-new "~ArrayList;" "(~Collection;)V" (java-field "updateListeners"))
                         :as "~ValueAnimator$AnimatorUpdateListener;" :by dex-invoke-virtual)
          (dex-invoke-interface l "~ValueAnimator$AnimatorUpdateListener;" "onAnimationUpdate"
            "(~ValueAnimator;)V" this))
        (if (dex-if-gez (dex-cmpl-float (java-field "fraction") (dex-int-to-float 1)))
          (java-self "end" this)
          (dex-invoke-virtual (dex-invoke-static "~Choreographer;" "getInstance" "()~Choreographer;")
            "~Choreographer;" "postFrameCallback" "(~Choreographer$FrameCallback;)V" (java-field "frame"))))))
  (:method "cancel" "()V" () (:public)
    (when (not (dex-if-nez (java-field "running"))) (java-return))
    (java-set-field "running" 0)
    (when (dex-if-nez (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
      (java-for-each (l "~ArrayList;"
                       (java-new "~ArrayList;" "(~Collection;)V"
                         (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
                       :as "~Animator$AnimatorListener;" :by dex-invoke-virtual)
        (dex-invoke-interface l "~Animator$AnimatorListener;" "onAnimationCancel" "(~Animator;)V" this)
        (dex-invoke-interface l "~Animator$AnimatorListener;" "onAnimationEnd" "(~Animator;)V" this))))
  (:method "end" "()V" () (:public)
    (when (not (dex-if-nez (java-field "running"))) (java-return))
    (java-set-field "running" 0)
    (java-set-field "fraction" (dex-int-to-float 1))
    (java-self "animateValue" this (java-field "fraction"))
    (java-for-each (l "~ArrayList;" (java-new "~ArrayList;" "(~Collection;)V" (java-field "updateListeners"))
                     :as "~ValueAnimator$AnimatorUpdateListener;" :by dex-invoke-virtual)
      (dex-invoke-interface l "~ValueAnimator$AnimatorUpdateListener;" "onAnimationUpdate"
        "(~ValueAnimator;)V" this))
    (when (dex-if-nez (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
      (java-for-each (l-2 "~ArrayList;"
                       (java-new "~ArrayList;" "(~Collection;)V"
                         (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
                       :as "~Animator$AnimatorListener;" :by dex-invoke-virtual)
        (dex-invoke-interface l-2 "~Animator$AnimatorListener;" "onAnimationEnd" "(~Animator;)V" this))))
  (:method "reverse" "()V" () (:public) (java-self "start" this))
  (:method "clone" "()~ValueAnimator;" () (:public)
    (let ((a (dex-check-cast :self (dex-invoke-super this "~Animator;" "clone" "()~Animator;"))))
      (dex-iput-object a :self "updateListeners" "~ArrayList;"
        (java-new "~ArrayList;" "(~Collection;)V" (java-field "updateListeners")))
      (when (dex-if-nez (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))
        (dex-iput-object a "~Animator;" "listeners" "~ArrayList;"
          (java-new "~ArrayList;" "(~Collection;)V"
            (dex-iget-object this "~Animator;" "listeners" "~ArrayList;"))))
      (dex-iput-object a :self "frame" "~Choreographer$FrameCallback;"
        (dex-invoke-custom "~Choreographer$FrameCallback;" "doFrame" "(J)V"
          (:invoke-virtual :self "doFrame" "(J)V") a))
      (dex-iput-boolean a :self "running" "Z" 0)
      (dex-iput-wide a :self "startTime" "J" (dex-int-to-long -1))
      (when (dex-if-nez (java-field "values"))
        (progn
          (dex-iput-object a :self "values" "[~PropertyValuesHolder;"
            (dex-new-array "[~PropertyValuesHolder;" (dex-array-length (java-field "values"))))
          (let* ((i 0))
            (java-loop ((dex-if-lt i (dex-array-length (java-field "values"))) (setq i (dex-add-int i 1)))
              (let* ((%array-3 (dex-iget-object a :self "values" "[~PropertyValuesHolder;")) (%index-4 i))
                (dex-aput-object %array-3 %index-4
                  (dex-invoke-virtual (dex-aget-object (java-field "values") i) "~PropertyValuesHolder;"
                    "clone" "()~PropertyValuesHolder;")))))))
      (java-return a)))
  (:bridge "setDuration" "(J)~Animator;" "(J)~ValueAnimator;")
  (:bridge "clone" "()~Animator;" "()~ValueAnimator;")
  (:bridge "clone" "()~Object;" "()~ValueAnimator;")
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "durationScale" (dex-int-to-float 1)))
  (:method "lambda$new$0" "(F)F" (t%) (:private :static :synthetic)
    (java-return (dex-add-float
                   (dex-double-to-float (dex-div-double
                                          (dex-invoke-static "~Math;" "cos" "(D)D"
                                            (dex-mul-double
                                              (dex-float-to-double (dex-add-float t% (dex-int-to-float 1)))
                                              (dex-sget-wide "~Math;" "PI" "D"))) (dex-int-to-double 2)))
                   (dex-const-float #x3F000000))))
  (:method "lambda$setInterpolator$1" "(F)F" (t%) (:private :static :synthetic) (java-return t%)))
(java-class "~ValueAnimator$AnimatorUpdateListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~ValueAnimator;")
  (:method "onAnimationUpdate" "(~ValueAnimator;)V" (animation) (:public :abstract)))
(java-class "~ValueAnimator$DurationScaleChangeListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~ValueAnimator;")
  (:method "onChanged" "(F)V" (scale) (:public :abstract)))
