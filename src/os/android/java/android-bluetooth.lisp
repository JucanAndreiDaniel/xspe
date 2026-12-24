;;;; android-bluetooth.lisp - Java classes of android-bluetooth, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/bluetooth/" "BluetoothAdapter" "BluetoothDevice" "BluetoothDevice$1" "BluetoothProfile"
    "BluetoothProfile$ServiceListener")
  ("android/content/" "Context")
  ("android/os/" "Parcel" "Parcelable$Creator")
  ("java/lang/" "Object" "String")
  ("java/util/" "List"))
(java-class "~BluetoothAdapter;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("STATE_OFF" 10) ("STATE_TURNING_ON" 11) ("STATE_ON" 12) ("STATE_TURNING_OFF" 13))
  (:field "ACTION_STATE_CHANGED" "~String;" (:public :static :final)
    (dex-const-string "android.bluetooth.adapter.action.STATE_CHANGED"))
  (:field "EXTRA_STATE" "~String;" (:public :static :final)
    (dex-const-string "android.bluetooth.adapter.extra.STATE"))
  (:super-init "()V" () (:private :constructor))
  (:method "getDefaultAdapter" "()~BluetoothAdapter;" () (:public :static) (java-return 0))
  (:method "isEnabled" "()Z" () (:public) (java-return 0))
  (:method "getState" "()I" () (:public) (java-return (java-sget "STATE_OFF")))
  (:method "getProfileProxy" "(~Context;~BluetoothProfile$ServiceListener;I)Z" (context listener profile)
      (:public)
    (java-return 0))
  (:method "closeProfileProxy" "(I~BluetoothProfile;)V" (profile proxy) (:public)))
(java-class "~BluetoothDevice;"
  (:super "~Object;" :interfaces ("Landroid/os/Parcelable;") :access (:public :final) :source t)
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "getName" "()~String;" () (:public) (java-return 0))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~BluetoothDevice$1;" "()V"))))
(java-class "~BluetoothDevice$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~BluetoothDevice;" (in) (:public)
    (java-return (dex-check-cast "~BluetoothDevice;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(Ljava/lang/ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~BluetoothDevice;" (size) (:public)
    (java-return (dex-new-array "[~BluetoothDevice;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~BluetoothDevice;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~BluetoothDevice;"))
(java-class "Landroid/bluetooth/BluetoothManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor))
  (:method "getAdapter" "()~BluetoothAdapter;" () (:public) (java-return 0)))
(java-class "~BluetoothProfile;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:consts ("HEADSET" 1) ("A2DP" 2) ("HEALTH" 3) ("HID_DEVICE" 19) ("HEARING_AID" 21) ("LE_AUDIO" 22)
    ("STATE_DISCONNECTED" 0) ("STATE_CONNECTING" 1) ("STATE_CONNECTED" 2) ("STATE_DISCONNECTING" 3))
  (:field "EXTRA_STATE" "~String;" (:public :static :final)
    (dex-const-string "android.bluetooth.profile.extra.STATE"))
  (:field "EXTRA_PREVIOUS_STATE" "~String;" (:public :static :final)
    (dex-const-string "android.bluetooth.profile.extra.PREVIOUS_STATE"))
  (:method "getConnectedDevices" "()~List;" () (:public :abstract))
  (:method "getDevicesMatchingConnectionStates" "([I)~List;" (states) (:public :abstract))
  (:method "getConnectionState" "(~BluetoothDevice;)I" (device) (:public :abstract)))
(java-class "~BluetoothProfile$ServiceListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~BluetoothProfile;")
  (:method "onServiceConnected" "(I~BluetoothProfile;)V" (profile proxy) (:public :abstract))
  (:method "onServiceDisconnected" "(I)V" (profile) (:public :abstract)))
