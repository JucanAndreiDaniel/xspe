;;;; android-accessibilityservice.lisp - Java classes of android-accessibilityservice, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/accessibilityservice/" "AccessibilityServiceInfo" "AccessibilityServiceInfo$1")
  ("android/content/pm/" "PackageManager")
  ("android/os/" "Parcel" "Parcelable$Creator")
  ("java/lang/" "Object" "String"))
(java-class "~AccessibilityServiceInfo;"
  (:super "~Object;" :interfaces ("Landroid/os/Parcelable;") :access (:public) :source t)
  (:consts ("CAPABILITY_CAN_RETRIEVE_WINDOW_CONTENT" 1) ("CAPABILITY_CAN_REQUEST_TOUCH_EXPLORATION" 2)
    ("CAPABILITY_CAN_REQUEST_FILTER_KEY_EVENTS" 8) ("CAPABILITY_CAN_CONTROL_MAGNIFICATION" 16)
    ("CAPABILITY_CAN_PERFORM_GESTURES" 32) ("CAPABILITY_CAN_REQUEST_FINGERPRINT_GESTURES" 64)
    ("CAPABILITY_CAN_TAKE_SCREENSHOT" 128) ("FEEDBACK_SPOKEN" 1) ("FEEDBACK_HAPTIC" 2) ("FEEDBACK_AUDIBLE" 4)
    ("FEEDBACK_VISUAL" 8) ("FEEDBACK_GENERIC" 16) ("FEEDBACK_BRAILLE" 32) ("FEEDBACK_ALL_MASK" -1))
  (:fields "I" (:public) "eventTypes" "feedbackType" "flags")
  (:field "notificationTimeout" "J" (:public))
  (:field "packageNames" "[~String;" (:public))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:super-init "()V" ())
  (:method "getCapabilities" "()I" () (:public) (java-return 0))
  (:method "loadDescription" "(~PackageManager;)~String;" (package-manager) (:public) (java-return 0))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~AccessibilityServiceInfo$1;" "()V"))))
(java-class "~AccessibilityServiceInfo$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~AccessibilityServiceInfo;" (in) (:public)
    (java-return (dex-check-cast "~AccessibilityServiceInfo;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(Ljava/lang/ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~AccessibilityServiceInfo;" (size) (:public)
    (java-return (dex-new-array "[~AccessibilityServiceInfo;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~AccessibilityServiceInfo;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~AccessibilityServiceInfo;"))
