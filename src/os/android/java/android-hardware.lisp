;;;; android-hardware.lisp - Java classes of android-hardware, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/hardware/" "Camera" "Camera$AutoFocusCallback" "Camera$CameraInfo" "Camera$Parameters"
    "Camera$PreviewCallback" "ConsumerIrManager" "HardwareBuffer" "HardwareBuffer$1" "Sensor" "SensorEvent"
    "SensorEventListener" "SensorManager")
  ("android/hardware/biometrics/" "BiometricManager" "BiometricManager$Authenticators")
  ("android/hardware/camera2/" "CameraManager")
  ("android/hardware/display/" "DisplayManager" "DisplayManager$DisplayListener" "VirtualDisplay"
    "VirtualDisplay$Callback")
  ("android/hardware/fingerprint/" "FingerprintManager" "FingerprintManager$AuthenticationCallback"
    "FingerprintManager$AuthenticationResult" "FingerprintManager$CryptoObject")
  ("android/hardware/input/" "InputManager" "InputManager$InputDeviceListener")
  ("android/hardware/usb/" "UsbManager")
  ("android/os/" "Handler" "Looper" "Parcel" "Parcelable" "Parcelable$Creator")
  ("android/view/" "Display" "Surface")
  ("java/lang/" "CharSequence" "IllegalArgumentException" "Integer" "Math" "Object" "Runnable"
    "RuntimeException" "String" "StringBuilder")
  ("java/security/" "Signature")
  ("java/util/" "ArrayList" "LinkedHashMap" "List" "Map$Entry" "Set")
  ("java/util/function/" "Predicate")
  ("javax/crypto/" "Cipher" "Mac"))
(java-class "~Camera;"
  (:super "~Object;" :access (:public) :source t)
  (:field "ACTION_NEW_PICTURE" "~String;" (:public :static :final)
    (dex-const-string "android.hardware.action.NEW_PICTURE"))
  (:field "ACTION_NEW_VIDEO" "~String;" (:public :static :final)
    (dex-const-string "android.hardware.action.NEW_VIDEO"))
  (:consts ("CAMERA_ERROR_UNKNOWN" 1) ("CAMERA_ERROR_EVICTED" 2) ("CAMERA_ERROR_SERVER_DIED" 100))
  (:super-init "()V" () (:private :constructor))
  (:method "getNumberOfCameras" "()I" () (:public :static) (java-return 0))
  (:method "getCameraInfo" "(I~Camera$CameraInfo;)V" (camera-id camera-info) (:public :static)
    (dex-throw (java-new "~RuntimeException;" "(~String;)V" (java-string "Unknown camera ID " ("I" camera-id)))))
  (:method "open" "(I)~Camera;" (camera-id) (:public :static)
    (dex-throw (java-new "~RuntimeException;" "(~String;)V"
                 (dex-const-string "Fail to connect to camera service"))))
  (:method "open" "()~Camera;" () (:public :static) (java-return 0))
  (:method "release" "()V" () (:public :final))
  (:method "setPreviewDisplay" "(Landroid/view/SurfaceHolder;)V" (holder) (:public :final))
  (:method "startPreview" "()V" () (:public :final))
  (:method "stopPreview" "()V" () (:public :final))
  (:method "setOneShotPreviewCallback" "(~Camera$PreviewCallback;)V" (cb) (:public :final))
  (:method "setPreviewCallback" "(~Camera$PreviewCallback;)V" (cb) (:public :final))
  (:method "autoFocus" "(~Camera$AutoFocusCallback;)V" (cb) (:public :final))
  (:method "cancelAutoFocus" "()V" () (:public :final))
  (:method "setDisplayOrientation" "(I)V" (degrees) (:public :final))
  (:method "setParameters" "(~Camera$Parameters;)V" (params) (:public))
  (:method "getParameters" "()~Camera$Parameters;" () (:public)
    (java-return (java-new "~Camera$Parameters;" "(~Camera;)V" this))))
(java-class "~Camera$AutoFocusCallback;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Camera;")
  (:method "onAutoFocus" "(Z~Camera;)V" (success camera) (:public :abstract)))
(java-class "~Camera$PreviewCallback;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~Camera;")
  (:method "onPreviewFrame" "([B~Camera;)V" (data camera) (:public :abstract)))
(java-class "~Camera$CameraInfo;"
  (:super "~Object;" :access (:public :static) :source t :outer "~Camera;")
  (:consts ("CAMERA_FACING_BACK" 0) ("CAMERA_FACING_FRONT" 1))
  (:fields "I" (:public) "facing" "orientation")
  (:field "canDisableShutterSound" "Z" (:public))
  (:super-init "()V" ()))
(java-class "~Camera$Parameters;"
  (:super "~Object;" :access (:public) :source t :outer "~Camera;")
  (:field "this$0" "~Camera;" (:final :synthetic))
  (:field "FLASH_MODE_OFF" "~String;" (:public :static :final) (dex-const-string "off"))
  (:field "FLASH_MODE_AUTO" "~String;" (:public :static :final) (dex-const-string "auto"))
  (:field "FLASH_MODE_ON" "~String;" (:public :static :final) (dex-const-string "on"))
  (:field "FLASH_MODE_RED_EYE" "~String;" (:public :static :final) (dex-const-string "red-eye"))
  (:field "FLASH_MODE_TORCH" "~String;" (:public :static :final) (dex-const-string "torch"))
  (:field "FOCUS_MODE_AUTO" "~String;" (:public :static :final) (dex-const-string "auto"))
  (:field "FOCUS_MODE_INFINITY" "~String;" (:public :static :final) (dex-const-string "infinity"))
  (:field "FOCUS_MODE_MACRO" "~String;" (:public :static :final) (dex-const-string "macro"))
  (:field "FOCUS_MODE_FIXED" "~String;" (:public :static :final) (dex-const-string "fixed"))
  (:field "FOCUS_MODE_EDOF" "~String;" (:public :static :final) (dex-const-string "edof"))
  (:field "FOCUS_MODE_CONTINUOUS_VIDEO" "~String;" (:public :static :final)
    (dex-const-string "continuous-video"))
  (:field "FOCUS_MODE_CONTINUOUS_PICTURE" "~String;" (:public :static :final)
    (dex-const-string "continuous-picture"))
  (:field "map" "~LinkedHashMap;" (:private :final))
  (:method "<init>" "(~Camera;)V" (%outer) (:private :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "map" (java-new "~LinkedHashMap;" "()V")))
  (:method "flatten" "()~String;" () (:public)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (java-for-each (e "~Set;" (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "entrySet" "()~Set;")
                       :as "~Map$Entry;")
        (when (dex-if-gtz (dex-invoke-virtual b "~StringBuilder;" "length" "()I"))
          (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 59))
        (dex-invoke-virtual
          (dex-invoke-virtual
            (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
              (dex-check-cast "~String;" (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;")))
            "~StringBuilder;" "append" "(C)~StringBuilder;" 61) "~StringBuilder;" "append"
          "(~String;)~StringBuilder;"
          (dex-check-cast "~String;" (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;"))))
      (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;"))))
  (:method "unflatten" "(~String;)V" (flattened) (:public)
    (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "clear" "()V")
    (java-for-each (kv "[~String;" (dex-invoke-virtual flattened "~String;" "split" "(~String;)[~String;"
                                     (dex-const-string ";")))
      (let ((i (dex-invoke-virtual kv "~String;" "indexOf" "(I)I" 61)))
        (when (dex-if-gtz i)
          (dex-check-cast "~String;"
            (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "put" "(~Object;~Object;)~Object;"
              (dex-invoke-virtual kv "~String;" "substring" "(II)~String;" 0 i)
              (dex-invoke-virtual kv "~String;" "substring" "(I)~String;" (dex-add-int i 1))))))))
  (:method "remove" "(~String;)V" (key) (:public)
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "remove" "(~Object;)~Object;" key)))
  (:method "set" "(~String;~String;)V" (key value) (:public)
    (when (or
            (or
              (dex-if-ne (dex-invoke-virtual key "~String;" "indexOf" "(I)I" 61) -1)
              (dex-if-ne (dex-invoke-virtual key "~String;" "indexOf" "(I)I" 59) -1))
            (dex-if-ne (dex-invoke-virtual key "~String;" "indexOf" "(I)I" 0) -1))
      (java-return))
    (when (or
            (or
              (dex-if-ne (dex-invoke-virtual value "~String;" "indexOf" "(I)I" 61) -1)
              (dex-if-ne (dex-invoke-virtual value "~String;" "indexOf" "(I)I" 59) -1))
            (dex-if-ne (dex-invoke-virtual value "~String;" "indexOf" "(I)I" 0) -1))
      (java-return))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "put" "(~Object;~Object;)~Object;" key value)))
  (:method "set" "(~String;I)V" (key value) (:public)
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "put" "(~Object;~Object;)~Object;" key
        (dex-invoke-static "~Integer;" "toString" "(I)~String;" value))))
  (:method "get" "(~String;)~String;" (key) (:public)
    (java-return (dex-check-cast "~String;"
                   (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "get" "(~Object;)~Object;" key))))
  (:method "getInt" "(~String;)I" (key) (:public)
    (java-return (dex-invoke-static "~Integer;" "parseInt" "(~String;)I"
                   (dex-check-cast "~String;"
                     (dex-invoke-virtual (java-field "map") "~LinkedHashMap;" "get" "(~Object;)~Object;" key)))))
  (:method "setPreviewSize" "(II)V" (width height) (:public)
    (dex-invoke-virtual this :self "set" "(~String;~String;)V" (dex-const-string "preview-size")
      (java-string ("I" width) "x" ("I" height))))
  (:method "getFlashMode" "()~String;" () (:public)
    (java-return (java-self "get" this (dex-const-string "flash-mode"))))
  (:method "setFlashMode" "(~String;)V" (value) (:public)
    (if (dex-if-nez value)
      (dex-invoke-virtual this :self "set" "(~String;~String;)V" (dex-const-string "flash-mode") value)
      (java-self "remove" this (dex-const-string "flash-mode"))))
  (:method "getFocusMode" "()~String;" () (:public)
    (java-return (java-self "get" this (dex-const-string "focus-mode"))))
  (:method "setFocusMode" "(~String;)V" (value) (:public)
    (if (dex-if-nez value)
      (dex-invoke-virtual this :self "set" "(~String;~String;)V" (dex-const-string "focus-mode") value)
      (java-self "remove" this (dex-const-string "focus-mode"))))
  (:method "getSupportedFlashModes" "()~List;" () (:public) (java-return 0))
  (:method "getSupportedFocusModes" "()~List;" () (:public) (java-return (java-new "~ArrayList;" "()V"))))
(java-class "~ConsumerIrManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" ())
  (:method "hasIrEmitter" "()Z" () (:public) (java-return 0))
  (:method "transmit" "(I[I)V" (carrier-frequency pattern) (:public))
  (:method "getCarrierFrequencies" "()[Landroid/hardware/ConsumerIrManager$CarrierFrequencyRange;" ()
      (:public)
    (java-return 0)))
(java-class "Landroid/hardware/ConsumerIrManager$CarrierFrequencyRange;"
  (:super "~Object;" :access (:public :final) :source t :outer "~ConsumerIrManager;")
  (:field "this$0" "~ConsumerIrManager;" (:final :synthetic))
  (:fields "I" (:private :final) "min" "max")
  (:method "<init>" "(~ConsumerIrManager;II)V" (%outer min max) (:public :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "min" min)
    (java-set-field "max" max))
  (:get "getMinFrequency" "min")
  (:get "getMaxFrequency" "max"))
(java-class "~HardwareBuffer;"
  (:super "~Object;" :interfaces ("~Parcelable;" "Ljava/lang/AutoCloseable;") :access (:public :final)
    :source t)
  (:consts ("RGBA_8888" 1) ("RGBX_8888" 2) ("RGB_888" 3) ("RGB_565" 4) ("RGBA_FP16" 22) ("RGBA_1010102" 43)
    ("BLOB" 33) ("YCBCR_420_888" 35) ("D_16" 48) ("D_24" 49) ("DS_24UI8" 50) ("D_FP32" 51) ("DS_FP32UI8" 52)
    ("S_UI8" 53) ("R_8" 56))
  (:field "USAGE_CPU_READ_RARELY" "J" (:public :static :final) 2)
  (:field "USAGE_CPU_READ_OFTEN" "J" (:public :static :final) 3)
  (:field "USAGE_CPU_WRITE_RARELY" "J" (:public :static :final) 32)
  (:field "USAGE_CPU_WRITE_OFTEN" "J" (:public :static :final) 48)
  (:field "USAGE_GPU_SAMPLED_IMAGE" "J" (:public :static :final) 256)
  (:field "USAGE_GPU_COLOR_OUTPUT" "J" (:public :static :final) 512)
  (:field "USAGE_PROTECTED_CONTENT" "J" (:public :static :final) 16384)
  (:field "USAGE_VIDEO_ENCODE" "J" (:public :static :final) 65536)
  (:field "USAGE_GPU_DATA_BUFFER" "J" (:public :static :final) 16777216)
  (:fields "I" (:private :final) "width" "height" "format" "layers")
  (:field "usage" "J" (:private :final))
  (:field "closed" "Z" (:private))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(IIIIJ)V" (width height format layers usage) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "width" width)
    (java-set-field "height" height)
    (java-set-field "format" format)
    (java-set-field "layers" layers)
    (java-set-field "usage" usage))
  (:method "check" "()V" () (:private)
    (when (dex-if-nez (java-field "closed"))
      (dex-throw (java-new "Ljava/lang/IllegalStateException;" "(~String;)V"
                   (dex-const-string
                     "This HardwareBuffer has been closed and its dimensions cannot be obtained.")))))
  (:method "getWidth" "()I" () (:public) (java-self "check" this) (java-return (java-field "width")))
  (:method "getHeight" "()I" () (:public) (java-self "check" this) (java-return (java-field "height")))
  (:method "getFormat" "()I" () (:public) (java-self "check" this) (java-return (java-field "format")))
  (:method "getLayers" "()I" () (:public) (java-self "check" this) (java-return (java-field "layers")))
  (:method "getUsage" "()J" () (:public) (java-self "check" this) (java-return (java-field "usage")))
  (:get "isClosed" "closed")
  (:method "close" "()V" () (:public) (java-set-field "closed" 1))
  (:method "describeContents" "()I" () (:public)
    (java-return (dex-sget "~Parcelable;" "CONTENTS_FILE_DESCRIPTOR" "I")))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~HardwareBuffer$1;" "()V"))))
(java-class "~HardwareBuffer$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~HardwareBuffer;" (in) (:public)
    (java-return (dex-check-cast "~HardwareBuffer;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(Ljava/lang/ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~HardwareBuffer;" (size) (:public)
    (java-return (dex-new-array "[~HardwareBuffer;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~HardwareBuffer;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~HardwareBuffer;"))
(java-class "~Sensor;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("TYPE_ACCELEROMETER" 1) ("TYPE_MAGNETIC_FIELD" 2) ("TYPE_ORIENTATION" 3) ("TYPE_GYROSCOPE" 4)
    ("TYPE_LIGHT" 5) ("TYPE_PRESSURE" 6) ("TYPE_PROXIMITY" 8) ("TYPE_GRAVITY" 9)
    ("TYPE_LINEAR_ACCELERATION" 10) ("TYPE_ROTATION_VECTOR" 11) ("TYPE_RELATIVE_HUMIDITY" 12)
    ("TYPE_AMBIENT_TEMPERATURE" 13) ("TYPE_MAGNETIC_FIELD_UNCALIBRATED" 14) ("TYPE_GAME_ROTATION_VECTOR" 15)
    ("TYPE_GYROSCOPE_UNCALIBRATED" 16) ("TYPE_SIGNIFICANT_MOTION" 17) ("TYPE_STEP_DETECTOR" 18)
    ("TYPE_STEP_COUNTER" 19) ("TYPE_GEOMAGNETIC_ROTATION_VECTOR" 20) ("TYPE_ALL" -1))
  (:field "type" "I" (:private :final))
  (:fields "~String;" (:private :final) "name" "vendor")
  (:method "<init>" "(I~String;~String;)V" (type name vendor) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "type" type)
    (java-set-field "name" name)
    (java-set-field "vendor" vendor))
  (:get "getType" "type")
  (:get "getName" "name")
  (:get "getVendor" "vendor")
  (:method "getVersion" "()I" () (:public) (java-return 1))
  (:method "getMaximumRange" "()F" () (:public) (java-return (dex-int-to-float 0)))
  (:method "getResolution" "()F" () (:public) (java-return (dex-int-to-float 0)))
  (:method "getPower" "()F" () (:public) (java-return (dex-int-to-float 0)))
  (:method "getMinDelay" "()I" () (:public) (java-return 0)))
(java-class "~SensorEvent;"
  (:super "~Object;" :access (:public) :source t)
  (:field "values" "[F" (:public :final))
  (:field "sensor" "~Sensor;" (:public))
  (:field "accuracy" "I" (:public))
  (:field "timestamp" "J" (:public))
  (:method "<init>" "(I)V" (value-size) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "values" (dex-new-array "[F" value-size))))
(java-class "~SensorEventListener;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "onSensorChanged" "(~SensorEvent;)V" (event) (:public :abstract))
  (:method "onAccuracyChanged" "(~Sensor;I)V" (sensor accuracy) (:public :abstract)))
(java-class "~SensorManager;"
  (:super "~Object;" :access (:public) :source t)
  (:field "GRAVITY_EARTH" "F" (:public :static :final) (dex-const-float #x411CE80A))
  (:field "STANDARD_GRAVITY" "F" (:public :static :final) (dex-const-float #x411CE80A))
  (:consts ("SENSOR_DELAY_FASTEST" 0) ("SENSOR_DELAY_GAME" 1) ("SENSOR_DELAY_UI" 2) ("SENSOR_DELAY_NORMAL" 3)
    ("SENSOR_STATUS_NO_CONTACT" -1) ("SENSOR_STATUS_UNRELIABLE" 0) ("SENSOR_STATUS_ACCURACY_LOW" 1)
    ("SENSOR_STATUS_ACCURACY_MEDIUM" 2) ("SENSOR_STATUS_ACCURACY_HIGH" 3) ("AXIS_X" 1) ("AXIS_Y" 2)
    ("AXIS_Z" 3) ("AXIS_MINUS_X" 129) ("AXIS_MINUS_Y" 130) ("AXIS_MINUS_Z" 131))
  (:super-init "()V" ())
  (:method "getSensorList" "(I)~List;" (type) (:public) (java-return (java-new "~ArrayList;" "()V")))
  (:method "getDefaultSensor" "(I)~Sensor;" (type) (:public) (java-return 0))
  (:method "getDefaultSensor" "(IZ)~Sensor;" (type wake-up) (:public) (java-return 0))
  (:method "registerListener" "(~SensorEventListener;~Sensor;I)Z" (listener sensor sampling-period-us)
      (:public)
    (java-return 0))
  (:method "registerListener" "(~SensorEventListener;~Sensor;II)Z"
      (listener sensor sampling-period-us max-report-latency-us) (:public)
    (java-return 0))
  (:method "registerListener" "(~SensorEventListener;~Sensor;I~Handler;)Z"
      (listener sensor sampling-period-us handler) (:public)
    (java-return 0))
  (:method "registerListener" "(~SensorEventListener;~Sensor;II~Handler;)Z"
      (listener sensor sampling-period-us max-report-latency-us handler) (:public)
    (java-return 0))
  (:method "unregisterListener" "(~SensorEventListener;)V" (listener) (:public))
  (:method "unregisterListener" "(~SensorEventListener;~Sensor;)V" (listener sensor) (:public))
  (:method "getRotationMatrix" "([F[F[F[F)Z" (r i gravity geomagnetic) (:public :static)
    (let ((ax (dex-aget gravity 0)))
      (let ((ay (dex-aget gravity 1)))
        (let ((az (dex-aget gravity 2)))
          (let ((normsq-a (dex-add-float (dex-add-float (dex-mul-float ax ax) (dex-mul-float ay ay))
                            (dex-mul-float az az))))
            (let ((free-fall (dex-div-float
                               (dex-mul-float (java-sget "GRAVITY_EARTH") (java-sget "GRAVITY_EARTH"))
                               (dex-const-float #x42C80000))))
              (when (dex-if-ltz (dex-cmpg-float normsq-a free-fall)) (java-return 0))
              (let ((ex (dex-aget geomagnetic 0)))
                (let ((ey (dex-aget geomagnetic 1)))
                  (let ((ez (dex-aget geomagnetic 2)))
                    (let ((hx (dex-sub-float (dex-mul-float ey az) (dex-mul-float ez ay))))
                      (let ((hy (dex-sub-float (dex-mul-float ez ax) (dex-mul-float ex az))))
                        (let ((hz (dex-sub-float (dex-mul-float ex ay) (dex-mul-float ey ax))))
                          (let ((norm-h (dex-double-to-float (dex-invoke-static "~Math;" "sqrt" "(D)D"
                                                               (dex-float-to-double (dex-add-float
                                                                                      (dex-add-float
                                                                                        (dex-mul-float hx hx) (dex-mul-float
                                                                                                                hy
                                                                                                                hy))
                                                                                      (dex-mul-float hz hz)))))))
                            (when (dex-if-ltz (dex-cmpg-float norm-h (dex-const-float #x3DCCCCCD)))
                              (java-return 0))
                            (let ((inv-h (dex-div-float (dex-const-float #x3F800000) norm-h)))
                              (setq hx (dex-mul-float hx inv-h))
                              (setq hy (dex-mul-float hy inv-h))
                              (setq hz (dex-mul-float hz inv-h))
                              (let ((inv-a (dex-div-float (dex-const-float #x3F800000)
                                             (dex-double-to-float (dex-invoke-static "~Math;" "sqrt" "(D)D"
                                                                    (dex-float-to-double normsq-a))))))
                                (setq ax (dex-mul-float ax inv-a))
                                (setq ay (dex-mul-float ay inv-a))
                                (setq az (dex-mul-float az inv-a))
                                (let ((mx (dex-sub-float (dex-mul-float ay hz) (dex-mul-float az hy))))
                                  (let ((my (dex-sub-float (dex-mul-float az hx) (dex-mul-float ax hz))))
                                    (let ((mz (dex-sub-float (dex-mul-float ax hy) (dex-mul-float ay hx))))
                                      (if (and (dex-if-nez r) (dex-if-eq (dex-array-length r) 9))
                                        (progn
                                          (let* ((%array-1 r) (%index-2 0)) (dex-aput %array-1 %index-2 hx))
                                          (let* ((%array-3 r) (%index-4 1)) (dex-aput %array-3 %index-4 hy))
                                          (let* ((%array-5 r) (%index-6 2)) (dex-aput %array-5 %index-6 hz))
                                          (let* ((%array-7 r) (%index-8 3)) (dex-aput %array-7 %index-8 mx))
                                          (let* ((%array-9 r) (%index-10 4)) (dex-aput %array-9 %index-10 my))
                                          (let* ((%array-11 r) (%index-12 5))
                                            (dex-aput %array-11 %index-12 mz))
                                          (let* ((%array-13 r) (%index-14 6))
                                            (dex-aput %array-13 %index-14 ax))
                                          (let* ((%array-15 r) (%index-16 7))
                                            (dex-aput %array-15 %index-16 ay))
                                          (let* ((%array-17 r) (%index-18 8))
                                            (dex-aput %array-17 %index-18 az)))
                                        (when (and (dex-if-nez r) (dex-if-eq (dex-array-length r) 16))
                                          (progn
                                            (let* ((%array-19 r) (%index-20 0))
                                              (dex-aput %array-19 %index-20 hx))
                                            (let* ((%array-21 r) (%index-22 1))
                                              (dex-aput %array-21 %index-22 hy))
                                            (let* ((%array-23 r) (%index-24 2))
                                              (dex-aput %array-23 %index-24 hz))
                                            (let* ((%array-25 r) (%index-26 3))
                                              (dex-aput %array-25 %index-26 (dex-int-to-float 0)))
                                            (let* ((%array-27 r) (%index-28 4))
                                              (dex-aput %array-27 %index-28 mx))
                                            (let* ((%array-29 r) (%index-30 5))
                                              (dex-aput %array-29 %index-30 my))
                                            (let* ((%array-31 r) (%index-32 6))
                                              (dex-aput %array-31 %index-32 mz))
                                            (let* ((%array-33 r) (%index-34 7))
                                              (dex-aput %array-33 %index-34 (dex-int-to-float 0)))
                                            (let* ((%array-35 r) (%index-36 8))
                                              (dex-aput %array-35 %index-36 ax))
                                            (let* ((%array-37 r) (%index-38 9))
                                              (dex-aput %array-37 %index-38 ay))
                                            (let* ((%array-39 r) (%index-40 10))
                                              (dex-aput %array-39 %index-40 az))
                                            (let* ((%array-41 r) (%index-42 11))
                                              (dex-aput %array-41 %index-42 (dex-int-to-float 0)))
                                            (let* ((%array-43 r) (%index-44 12))
                                              (dex-aput %array-43 %index-44 (dex-int-to-float 0)))
                                            (let* ((%array-45 r) (%index-46 13))
                                              (dex-aput %array-45 %index-46 (dex-int-to-float 0)))
                                            (let* ((%array-47 r) (%index-48 14))
                                              (dex-aput %array-47 %index-48 (dex-int-to-float 0)))
                                            (let* ((%array-49 r) (%index-50 15))
                                              (dex-aput %array-49 %index-50 (dex-int-to-float 1))))))
                                      (when (dex-if-nez i)
                                        (let ((inv-e (dex-div-float (dex-const-float #x3F800000)
                                                       (dex-double-to-float (dex-invoke-static "~Math;" "sqrt"
                                                                              "(D)D" (dex-float-to-double (dex-add-float
                                                                                                            (dex-add-float
                                                                                                              (dex-mul-float
                                                                                                                ex
                                                                                                                ex) (dex-mul-float
                                                                                                                      ey
                                                                                                                      ey)) (dex-mul-float
                                                                                                                             ez
                                                                                                                             ez))))))))
                                          (let ((c (dex-mul-float
                                                     (dex-add-float
                                                       (dex-add-float (dex-mul-float ex mx)
                                                         (dex-mul-float ey my)) (dex-mul-float ez mz)) inv-e)))
                                            (let ((s (dex-mul-float
                                                       (dex-add-float
                                                         (dex-add-float (dex-mul-float ex ax)
                                                           (dex-mul-float ey ay)) (dex-mul-float ez az)) inv-e)))
                                              (if (dex-if-eq (dex-array-length i) 9)
                                                (progn
                                                  (let* ((%array-51 i) (%index-52 0))
                                                    (dex-aput %array-51 %index-52 (dex-int-to-float 1)))
                                                  (let* ((%array-53 i) (%index-54 1))
                                                    (dex-aput %array-53 %index-54 (dex-int-to-float 0)))
                                                  (let* ((%array-55 i) (%index-56 2))
                                                    (dex-aput %array-55 %index-56 (dex-int-to-float 0)))
                                                  (let* ((%array-57 i) (%index-58 3))
                                                    (dex-aput %array-57 %index-58 (dex-int-to-float 0)))
                                                  (let* ((%array-59 i) (%index-60 4))
                                                    (dex-aput %array-59 %index-60 c))
                                                  (let* ((%array-61 i) (%index-62 5))
                                                    (dex-aput %array-61 %index-62 s))
                                                  (let* ((%array-63 i) (%index-64 6))
                                                    (dex-aput %array-63 %index-64 (dex-int-to-float 0)))
                                                  (let* ((%array-65 i) (%index-66 7))
                                                    (dex-aput %array-65 %index-66 (dex-neg-float s)))
                                                  (let* ((%array-67 i) (%index-68 8))
                                                    (dex-aput %array-67 %index-68 c)))
                                                (when (dex-if-eq (dex-array-length i) 16)
                                                  (progn
                                                    (let* ((%array-69 i) (%index-70 0))
                                                      (dex-aput %array-69 %index-70 (dex-int-to-float 1)))
                                                    (let* ((%array-71 i) (%index-72 1))
                                                      (dex-aput %array-71 %index-72 (dex-int-to-float 0)))
                                                    (let* ((%array-73 i) (%index-74 2))
                                                      (dex-aput %array-73 %index-74 (dex-int-to-float 0)))
                                                    (let* ((%array-75 i) (%index-76 3))
                                                      (dex-aput %array-75 %index-76 (dex-int-to-float 0)))
                                                    (let* ((%array-77 i) (%index-78 4))
                                                      (dex-aput %array-77 %index-78 (dex-int-to-float 0)))
                                                    (let* ((%array-79 i) (%index-80 5))
                                                      (dex-aput %array-79 %index-80 c))
                                                    (let* ((%array-81 i) (%index-82 6))
                                                      (dex-aput %array-81 %index-82 s))
                                                    (let* ((%array-83 i) (%index-84 7))
                                                      (dex-aput %array-83 %index-84 (dex-int-to-float 0)))
                                                    (let* ((%array-85 i) (%index-86 8))
                                                      (dex-aput %array-85 %index-86 (dex-int-to-float 0)))
                                                    (let* ((%array-87 i) (%index-88 9))
                                                      (dex-aput %array-87 %index-88 (dex-neg-float s)))
                                                    (let* ((%array-89 i) (%index-90 10))
                                                      (dex-aput %array-89 %index-90 c))
                                                    (let* ((%array-91 i) (%index-92 11))
                                                      (dex-aput %array-91 %index-92 (dex-int-to-float 0)))
                                                    (let* ((%array-93 i) (%index-94 12))
                                                      (dex-aput %array-93 %index-94 (dex-int-to-float 0)))
                                                    (let* ((%array-95 i) (%index-96 13))
                                                      (dex-aput %array-95 %index-96 (dex-int-to-float 0)))
                                                    (let* ((%array-97 i) (%index-98 14))
                                                      (dex-aput %array-97 %index-98 (dex-int-to-float 0)))
                                                    (let* ((%array-99 i) (%index-100 15))
                                                      (dex-aput %array-99 %index-100 (dex-int-to-float 1))))))))))
                                      (java-return 1)))))))))))))))))))
  (:method "getOrientation" "([F[F)[F" (r values) (:public :static)
    (if (dex-if-eq (dex-array-length r) 9)
      (progn
        (let* ((%array-1 values) (%index-2 0))
          (dex-aput %array-1 %index-2
            (dex-double-to-float (dex-invoke-static "~Math;" "atan2" "(DD)D"
                                   (dex-float-to-double (dex-aget r 1)) (dex-float-to-double (dex-aget r 4))))))
        (let* ((%array-3 values) (%index-4 1))
          (dex-aput %array-3 %index-4
            (dex-double-to-float (dex-invoke-static "~Math;" "asin" "(D)D"
                                   (dex-float-to-double (dex-invoke-static "~Math;" "max" "(FF)F"
                                                          (dex-int-to-float -1) (dex-invoke-static "~Math;"
                                                                                  "min" "(FF)F"
                                                                                  (dex-int-to-float 1) (dex-neg-float (dex-aget
                                                                                                                        r
                                                                                                                        7)))))))))
        (let* ((%array-5 values) (%index-6 2))
          (dex-aput %array-5 %index-6
            (dex-double-to-float (dex-invoke-static "~Math;" "atan2" "(DD)D"
                                   (dex-float-to-double (dex-neg-float (dex-aget r 6)))
                                   (dex-float-to-double (dex-aget r 8)))))))
      (progn
        (let* ((%array-7 values) (%index-8 0))
          (dex-aput %array-7 %index-8
            (dex-double-to-float (dex-invoke-static "~Math;" "atan2" "(DD)D"
                                   (dex-float-to-double (dex-aget r 1)) (dex-float-to-double (dex-aget r 5))))))
        (let* ((%array-9 values) (%index-10 1))
          (dex-aput %array-9 %index-10
            (dex-double-to-float (dex-invoke-static "~Math;" "asin" "(D)D"
                                   (dex-float-to-double (dex-invoke-static "~Math;" "max" "(FF)F"
                                                          (dex-int-to-float -1) (dex-invoke-static "~Math;"
                                                                                  "min" "(FF)F"
                                                                                  (dex-int-to-float 1) (dex-neg-float (dex-aget
                                                                                                                        r
                                                                                                                        9)))))))))
        (let* ((%array-11 values) (%index-12 2))
          (dex-aput %array-11 %index-12
            (dex-double-to-float (dex-invoke-static "~Math;" "atan2" "(DD)D"
                                   (dex-float-to-double (dex-neg-float (dex-aget r 8)))
                                   (dex-float-to-double (dex-aget r 10))))))))
    (java-return values))
  (:method "getRotationMatrixFromVector" "([F[F)V" (r rotation-vector) (:public :static)
    (let ((q1 (dex-aget rotation-vector 0)))
      (let ((q2 (dex-aget rotation-vector 1)))
        (let ((q3 (dex-aget rotation-vector 2)))
          (let ((q0 0))
            (if (dex-if-ge (dex-array-length rotation-vector) 4)
              (setq q0 (dex-aget rotation-vector 3))
              (progn
                (setq q0 (dex-sub-float
                           (dex-sub-float (dex-sub-float (dex-int-to-float 1) (dex-mul-float q1 q1))
                             (dex-mul-float q2 q2)) (dex-mul-float q3 q3)))
                (setq q0 (if (dex-if-gtz (dex-cmpl-float q0 (dex-int-to-float 0)))
                           (dex-double-to-float (dex-invoke-static "~Math;" "sqrt" "(D)D"
                                                  (dex-float-to-double q0)))
                           (dex-int-to-float 0)))))
            (let ((sq1 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q1) q1)))
              (let ((sq2 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q2) q2)))
                (let ((sq3 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q3) q3)))
                  (let ((q1q2 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q1) q2)))
                    (let ((q3q0 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q3) q0)))
                      (let ((q1q3 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q1) q3)))
                        (let ((q2q0 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q2) q0)))
                          (let ((q2q3 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q2) q3)))
                            (let ((q1q0 (dex-mul-float (dex-mul-float (dex-int-to-float 2) q1) q0)))
                              (if (dex-if-eq (dex-array-length r) 9)
                                (progn
                                  (let* ((%array-1 r) (%index-2 0))
                                    (dex-aput %array-1 %index-2
                                      (dex-sub-float (dex-sub-float (dex-int-to-float 1) sq2) sq3)))
                                  (let* ((%array-3 r) (%index-4 1))
                                    (dex-aput %array-3 %index-4 (dex-sub-float q1q2 q3q0)))
                                  (let* ((%array-5 r) (%index-6 2))
                                    (dex-aput %array-5 %index-6 (dex-add-float q1q3 q2q0)))
                                  (let* ((%array-7 r) (%index-8 3))
                                    (dex-aput %array-7 %index-8 (dex-add-float q1q2 q3q0)))
                                  (let* ((%array-9 r) (%index-10 4))
                                    (dex-aput %array-9 %index-10
                                      (dex-sub-float (dex-sub-float (dex-int-to-float 1) sq1) sq3)))
                                  (let* ((%array-11 r) (%index-12 5))
                                    (dex-aput %array-11 %index-12 (dex-sub-float q2q3 q1q0)))
                                  (let* ((%array-13 r) (%index-14 6))
                                    (dex-aput %array-13 %index-14 (dex-sub-float q1q3 q2q0)))
                                  (let* ((%array-15 r) (%index-16 7))
                                    (dex-aput %array-15 %index-16 (dex-add-float q2q3 q1q0)))
                                  (let* ((%array-17 r) (%index-18 8))
                                    (dex-aput %array-17 %index-18
                                      (dex-sub-float (dex-sub-float (dex-int-to-float 1) sq1) sq2))))
                                (when (dex-if-eq (dex-array-length r) 16)
                                  (progn
                                    (let* ((%array-19 r) (%index-20 0))
                                      (dex-aput %array-19 %index-20
                                        (dex-sub-float (dex-sub-float (dex-int-to-float 1) sq2) sq3)))
                                    (let* ((%array-21 r) (%index-22 1))
                                      (dex-aput %array-21 %index-22 (dex-sub-float q1q2 q3q0)))
                                    (let* ((%array-23 r) (%index-24 2))
                                      (dex-aput %array-23 %index-24 (dex-add-float q1q3 q2q0)))
                                    (let* ((%array-25 r) (%index-26 3))
                                      (dex-aput %array-25 %index-26 (dex-int-to-float 0)))
                                    (let* ((%array-27 r) (%index-28 4))
                                      (dex-aput %array-27 %index-28 (dex-add-float q1q2 q3q0)))
                                    (let* ((%array-29 r) (%index-30 5))
                                      (dex-aput %array-29 %index-30
                                        (dex-sub-float (dex-sub-float (dex-int-to-float 1) sq1) sq3)))
                                    (let* ((%array-31 r) (%index-32 6))
                                      (dex-aput %array-31 %index-32 (dex-sub-float q2q3 q1q0)))
                                    (let* ((%array-33 r) (%index-34 7))
                                      (dex-aput %array-33 %index-34 (dex-int-to-float 0)))
                                    (let* ((%array-35 r) (%index-36 8))
                                      (dex-aput %array-35 %index-36 (dex-sub-float q1q3 q2q0)))
                                    (let* ((%array-37 r) (%index-38 9))
                                      (dex-aput %array-37 %index-38 (dex-add-float q2q3 q1q0)))
                                    (let* ((%array-39 r) (%index-40 10))
                                      (dex-aput %array-39 %index-40
                                        (dex-sub-float (dex-sub-float (dex-int-to-float 1) sq1) sq2)))
                                    (let* ((%array-41 r) (%index-42 11))
                                      (dex-aput %array-41 %index-42 (dex-int-to-float 0)))
                                    (let* ((%array-43 r) (%index-44 12))
                                      (dex-aput %array-43 %index-44 (dex-int-to-float 0)))
                                    (let* ((%array-45 r) (%index-46 13))
                                      (dex-aput %array-45 %index-46 (dex-int-to-float 0)))
                                    (let* ((%array-47 r) (%index-48 14))
                                      (dex-aput %array-47 %index-48 (dex-int-to-float 0)))
                                    (let* ((%array-49 r) (%index-50 15))
                                      (dex-aput %array-49 %index-50 (dex-int-to-float 1)))))))))))))))))))))
(java-class "~BiometricManager;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("BIOMETRIC_SUCCESS" 0) ("BIOMETRIC_ERROR_HW_UNAVAILABLE" 1) ("BIOMETRIC_ERROR_NONE_ENROLLED" 11)
    ("BIOMETRIC_ERROR_NO_HARDWARE" 12) ("BIOMETRIC_ERROR_SECURITY_UPDATE_REQUIRED" 15))
  (:super-init "()V" ())
  (:method "canAuthenticate" "()I" () (:public) (java-return (java-sget "BIOMETRIC_ERROR_NO_HARDWARE")))
  (:method "canAuthenticate" "(I)I" (authenticators) (:public)
    (java-return (if (dex-if-nez (dex-and-int authenticators
                                   (dex-not-int (dex-sget "~BiometricManager$Authenticators;"
                                                  "DEVICE_CREDENTIAL" "I"))))
                   (java-sget "BIOMETRIC_ERROR_NO_HARDWARE")
                   (java-sget "BIOMETRIC_ERROR_NONE_ENROLLED")))))
(java-class "~BiometricManager$Authenticators;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~BiometricManager;")
  (:consts ("BIOMETRIC_STRONG" 15) ("BIOMETRIC_WEAK" 255) ("DEVICE_CREDENTIAL" 32768)))
(java-class "~CameraManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" ())
  (:method "getCameraIdList" "()[~String;" () (:public) (java-return (dex-new-array "[~String;" 0)))
  (:method "setTorchMode" "(~String;Z)V" (camera-id enabled) (:public)
    (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                 (java-string "Camera " ("~String;" camera-id) " is not available")))))
(java-class "~DisplayManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "DISPLAY_CATEGORY_PRESENTATION" "~String;" (:public :static :final)
    (dex-const-string "android.hardware.display.category.PRESENTATION"))
  (:consts ("VIRTUAL_DISPLAY_FLAG_PUBLIC" 1) ("VIRTUAL_DISPLAY_FLAG_PRESENTATION" 2)
    ("VIRTUAL_DISPLAY_FLAG_SECURE" 4) ("VIRTUAL_DISPLAY_FLAG_OWN_CONTENT_ONLY" 8)
    ("VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR" 16))
  (:fields "~ArrayList;" (:private :static :final) "virtuals" "listeners")
  (:field "nextId" "I" (:private :static))
  (:super-init "()V" ())
  (:method "getDisplay" "(I)~Display;" (display-id) (:public)
    (when (dex-if-eq display-id (dex-sget "~Display;" "DEFAULT_DISPLAY" "I"))
      (java-return (dex-sget-object "~Display;" "DEFAULT" "~Display;")))
    (let ((%monitor-1 (java-sget "virtuals")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (java-for-each (d "~ArrayList;" (java-sget "virtuals") :as "~Display;" :by dex-invoke-virtual)
          (when (dex-if-eq (dex-invoke-virtual d "~Display;" "getDisplayId" "()I") display-id)
            (java-return d)))
        (dex-monitor-exit %monitor-1)))
    (java-return 0))
  (:method "getDisplays" "()[~Display;" () (:public)
    (let ((all (java-new "~ArrayList;" "()V")))
      (dex-invoke-virtual all "~ArrayList;" "add" "(~Object;)Z"
        (dex-sget-object "~Display;" "DEFAULT" "~Display;"))
      (let ((%monitor-1 (java-sget "virtuals")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (dex-invoke-virtual all "~ArrayList;" "addAll" "(Ljava/util/Collection;)Z" (java-sget "virtuals"))
          (dex-monitor-exit %monitor-1)))
      (java-return (dex-check-cast "[~Display;"
                     (dex-invoke-virtual all "~ArrayList;" "toArray" "([~Object;)[~Object;"
                       (dex-new-array "[~Display;" 0))))))
  (:method "getDisplays" "(~String;)[~Display;" (category) (:public)
    (when (dex-if-eqz category) (java-return (dex-invoke-virtual this :self "getDisplays" "()[~Display;")))
    (when (not (dex-if-nez (dex-invoke-virtual (java-sget "DISPLAY_CATEGORY_PRESENTATION") "~String;" "equals"
                             "(~Object;)Z" category)))
      (java-return (dex-new-array "[~Display;" 0)))
    (let ((out (java-new "~ArrayList;" "()V")))
      (let ((%monitor-1 (java-sget "virtuals")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (java-for-each (d "~ArrayList;" (java-sget "virtuals") :as "~Display;" :by dex-invoke-virtual)
            (when (dex-if-nez (dex-and-int (dex-invoke-virtual d "~Display;" "getFlags" "()I")
                                (dex-sget "~Display;" "FLAG_PRESENTATION" "I")))
              (dex-invoke-virtual out "~ArrayList;" "add" "(~Object;)Z" d)))
          (dex-monitor-exit %monitor-1)))
      (java-return (dex-check-cast "[~Display;"
                     (dex-invoke-virtual out "~ArrayList;" "toArray" "([~Object;)[~Object;"
                       (dex-new-array "[~Display;" 0))))))
  (:method "registerDisplayListener" "(~DisplayManager$DisplayListener;~Handler;)V" (listener handler)
      (:public)
    (when (dex-if-eqz listener)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "listener must not be null"))))
    (let ((%monitor-1 (java-sget "listeners")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (progn
          (java-for-each (l "~ArrayList;" (java-sget "listeners") :as "[~Object;" :by dex-invoke-virtual)
            (when (dex-if-eq (dex-aget-object l 0) listener) (java-return)))
          (dex-invoke-virtual (java-sget "listeners") "~ArrayList;" "add" "(~Object;)Z"
            (java-array "[~Object;" listener handler)))
        (dex-monitor-exit %monitor-1))))
  (:method "unregisterDisplayListener" "(~DisplayManager$DisplayListener;)V" (listener) (:public)
    (let ((%monitor-1 (java-sget "listeners")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-virtual (java-sget "listeners") "~ArrayList;" "removeIf" "(~Predicate;)Z"
          (dex-invoke-custom "~Predicate;" "test" "(~Object;)Z"
            (:invoke-static :self "lambda$unregisterDisplayListener$0"
              "(~DisplayManager$DisplayListener;[~Object;)Z") listener))
        (dex-monitor-exit %monitor-1))))
  (:method "createVirtualDisplay" "(~String;III~Surface;I)~VirtualDisplay;"
      (name width height density-dpi surface flags) (:public)
    (java-return (dex-invoke-virtual this :self "createVirtualDisplay"
                   "(~String;III~Surface;I~VirtualDisplay$Callback;~Handler;)~VirtualDisplay;" name width
                   height density-dpi surface flags 0 0)))
  (:method "createVirtualDisplay" "(~String;III~Surface;I~VirtualDisplay$Callback;~Handler;)~VirtualDisplay;"
      (name width height density-dpi surface flags callback handler) (:public)
    (when (or (or (or (dex-if-eqz name) (dex-if-lez width)) (dex-if-lez height)) (dex-if-lez density-dpi))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "invalid virtual display"))))
    (let ((display-flags (if (dex-if-nez (dex-and-int flags (java-sget "VIRTUAL_DISPLAY_FLAG_PRESENTATION")))
                           (dex-sget "~Display;" "FLAG_PRESENTATION" "I")
                           0)))
      (when (and
              (dex-if-eqz (dex-and-int flags (java-sget "VIRTUAL_DISPLAY_FLAG_PUBLIC")))
              (dex-if-eqz (dex-and-int flags (java-sget "VIRTUAL_DISPLAY_FLAG_PRESENTATION"))))
        (setq display-flags (dex-or-int display-flags (dex-sget "~Display;" "FLAG_PRIVATE" "I"))))
      (when (dex-if-nez (dex-and-int flags (java-sget "VIRTUAL_DISPLAY_FLAG_SECURE")))
        (setq display-flags (dex-or-int display-flags (dex-sget "~Display;" "FLAG_SECURE" "I"))))
      (let ((d 0))
        (let ((%monitor-1 (java-sget "virtuals")))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (progn
              (setq d (dex-invoke-static "~Display;" "virtual" "(I~String;IIII)~Display;"
                        (let* ((%old-2 (java-sget "nextId")) (%new-3 (dex-add-int %old-2 1)))
                          (java-sput "nextId" %new-3)
                          %old-2) name display-flags width height density-dpi))
              (dex-invoke-virtual (java-sget "virtuals") "~ArrayList;" "add" "(~Object;)Z" d))
            (dex-monitor-exit %monitor-1)))
        (java-static "notify" (dex-invoke-virtual d "~Display;" "getDisplayId" "()I") 0)
        (java-return (java-new "~VirtualDisplay;" "(~DisplayManager;~Display;~Surface;)V" this d surface)))))
  (:method "release" "(~Display;)V" (d) ()
    (let ((removed 0))
      (let ((%monitor-1 (java-sget "virtuals")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (setq removed (dex-invoke-virtual (java-sget "virtuals") "~ArrayList;" "remove" "(~Object;)Z" d))
          (dex-monitor-exit %monitor-1)))
      (dex-invoke-virtual d "~Display;" "invalidate" "()V")
      (when (dex-if-nez removed)
        (java-static "notify" (dex-invoke-virtual d "~Display;" "getDisplayId" "()I") 1))))
  (:method "notify" "(II)V" (id what) (:private :static)
    :form
    (let ((x 0))
      (block method
        (let ((all 0))
          (let ((%monitor-1 (java-sget "listeners")))
            (dex-monitor-enter %monitor-1)
            (unwind-protect
              (setq all (dex-check-cast "[[~Object;"
                          (dex-invoke-virtual (java-sget "listeners") "~ArrayList;" "toArray"
                            "([~Object;)[~Object;" (dex-new-array "[[~Object;" 0))))
              (dex-monitor-exit %monitor-1)))
          (java-for-each (l "[[~Object;" all)
            (let ((listener (dex-check-cast "~DisplayManager$DisplayListener;" (dex-aget-object l 0))))
              (let ((h (if (java-instance x "~Handler;" (dex-aget-object l 1))
                         x
                         (java-new "~Handler;" "(~Looper;)V"
                           (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))))
                (dex-invoke-virtual h "~Handler;" "post" "(~Runnable;)Z"
                  (dex-invoke-custom "~Runnable;" "run" "()V"
                    (:invoke-static :self "lambda$notify$1" "(I~DisplayManager$DisplayListener;I)V") what
                    listener id)))))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "virtuals" (java-new "~ArrayList;" "()V"))
    (java-sput "listeners" (java-new "~ArrayList;" "()V"))
    (java-sput "nextId" 2))
  (:method "lambda$unregisterDisplayListener$0" "(~DisplayManager$DisplayListener;[~Object;)Z" (listener l)
      (:private :static :synthetic)
    (java-return (b2i (dex-if-eq (dex-aget-object l 0) listener))))
  (:method "lambda$notify$1" "(I~DisplayManager$DisplayListener;I)V" (what listener id)
      (:private :static :synthetic)
    (if (dex-if-eqz what)
      (dex-invoke-interface listener "~DisplayManager$DisplayListener;" "onDisplayAdded" "(I)V" id)
      (if (dex-if-eq what 1)
        (dex-invoke-interface listener "~DisplayManager$DisplayListener;" "onDisplayRemoved" "(I)V" id)
        (dex-invoke-interface listener "~DisplayManager$DisplayListener;" "onDisplayChanged" "(I)V" id)))))
(java-class "~DisplayManager$DisplayListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~DisplayManager;")
  (:method "onDisplayAdded" "(I)V" (display-id) (:public :abstract))
  (:method "onDisplayRemoved" "(I)V" (display-id) (:public :abstract))
  (:method "onDisplayChanged" "(I)V" (display-id) (:public :abstract)))
(java-class "~VirtualDisplay;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "manager" "~DisplayManager;" (:private :final))
  (:field "display" "~Display;" (:private :final))
  (:field "surface" "~Surface;" (:private))
  (:method "<init>" "(~DisplayManager;~Display;~Surface;)V" (manager display surface) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "manager" manager)
    (java-set-field "display" display)
    (java-set-field "surface" surface))
  (:get "getDisplay" "display")
  (:get "getSurface" "surface")
  (:set "setSurface" "surface" surface)
  (:method "resize" "(III)V" (width height density-dpi) (:public))
  (:method "release" "()V" () (:public)
    (dex-invoke-virtual (java-field "manager") "~DisplayManager;" "release" "(~Display;)V"
      (java-field "display")))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "VirtualDisplay{display=" ("~Object;" (java-field "display")) "}"))))
(java-class "~VirtualDisplay$Callback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~VirtualDisplay;")
  (:super-init "()V" ())
  (:method "onPaused" "()V" () (:public))
  (:method "onResumed" "()V" () (:public))
  (:method "onStopped" "()V" () (:public)))
(java-class "~FingerprintManager;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("FINGERPRINT_ERROR_HW_UNAVAILABLE" 1) ("FINGERPRINT_ERROR_UNABLE_TO_PROCESS" 2)
    ("FINGERPRINT_ERROR_TIMEOUT" 3) ("FINGERPRINT_ERROR_NO_SPACE" 4) ("FINGERPRINT_ERROR_CANCELED" 5)
    ("FINGERPRINT_ERROR_LOCKOUT" 7) ("FINGERPRINT_ERROR_VENDOR" 8) ("FINGERPRINT_ERROR_LOCKOUT_PERMANENT" 9)
    ("FINGERPRINT_ERROR_USER_CANCELED" 10) ("FINGERPRINT_ERROR_NO_FINGERPRINTS" 11)
    ("FINGERPRINT_ERROR_HW_NOT_PRESENT" 12) ("FINGERPRINT_ACQUIRED_GOOD" 0) ("FINGERPRINT_ACQUIRED_PARTIAL" 1)
    ("FINGERPRINT_ACQUIRED_INSUFFICIENT" 2) ("FINGERPRINT_ACQUIRED_IMAGER_DIRTY" 3)
    ("FINGERPRINT_ACQUIRED_TOO_SLOW" 4) ("FINGERPRINT_ACQUIRED_TOO_FAST" 5))
  (:super-init "()V" ())
  (:method "isHardwareDetected" "()Z" () (:public) (java-return 0))
  (:method "hasEnrolledFingerprints" "()Z" () (:public) (java-return 0))
  (:method "authenticate"
      "(~FingerprintManager$CryptoObject;Landroid/os/CancellationSignal;I~FingerprintManager$AuthenticationCallback;~Handler;)V"
      (crypto cancel flags callback handler) (:public)
    (when (dex-if-eqz callback)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Must supply an authentication callback"))))
    (let ((h (if (dex-if-nez handler)
               handler
               (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))))
      (dex-invoke-virtual h "~Handler;" "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-static :self "lambda$authenticate$0" "(~FingerprintManager$AuthenticationCallback;)V")
          callback))))
  (:method "lambda$authenticate$0" "(~FingerprintManager$AuthenticationCallback;)V" (callback)
      (:private :static :synthetic)
    (dex-invoke-virtual callback "~FingerprintManager$AuthenticationCallback;" "onAuthenticationError"
      "(I~CharSequence;)V" (java-sget "FINGERPRINT_ERROR_HW_UNAVAILABLE")
      (dex-const-string "Fingerprint hardware not available."))))
(java-class "~FingerprintManager$CryptoObject;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~FingerprintManager;")
  (:field "crypto" "~Object;" (:private :final))
  (:method "<init>" "(~Signature;)V" (signature) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "crypto" signature))
  (:method "<init>" "(~Cipher;)V" (cipher) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "crypto" cipher))
  (:method "<init>" "(~Mac;)V" (mac) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "crypto" mac))
  (:method "getSignature" "()~Signature;" () (:public)
    :form
    (let ((s 0)) (block method (java-return (if (java-instance s "~Signature;" (java-field "crypto")) s 0)))))
  (:method "getCipher" "()~Cipher;" () (:public)
    :form
    (let ((c 0)) (block method (java-return (if (java-instance c "~Cipher;" (java-field "crypto")) c 0)))))
  (:method "getMac" "()~Mac;" () (:public)
    :form
    (let ((m 0)) (block method (java-return (if (java-instance m "~Mac;" (java-field "crypto")) m 0))))))
(java-class "~FingerprintManager$AuthenticationResult;"
  (:super "~Object;" :access (:public :static) :source t :outer "~FingerprintManager;")
  (:field "crypto" "~FingerprintManager$CryptoObject;" (:private :final))
  (:method "<init>" "(~FingerprintManager$CryptoObject;)V" (crypto) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "crypto" crypto))
  (:get "getCryptoObject" "crypto"))
(java-class "~FingerprintManager$AuthenticationCallback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~FingerprintManager;")
  (:super-init "()V" ())
  (:method "onAuthenticationError" "(I~CharSequence;)V" (error-code err-string) (:public))
  (:method "onAuthenticationHelp" "(I~CharSequence;)V" (help-code help-string) (:public))
  (:method "onAuthenticationSucceeded" "(~FingerprintManager$AuthenticationResult;)V" (result) (:public))
  (:method "onAuthenticationFailed" "()V" () (:public)))
(java-class "~InputManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "ACTION_QUERY_KEYBOARD_LAYOUTS" "~String;" (:public :static :final)
    (dex-const-string "android.hardware.input.action.QUERY_KEYBOARD_LAYOUTS"))
  (:super-init "()V" ())
  (:method "verifyInputEvent" "(Landroid/view/InputEvent;)Landroid/view/VerifiedInputEvent;" (event) (:public)
    (java-return 0))
  (:method "getInputDeviceIds" "()[I" () (:public) (java-return (dex-new-array "[I" 0)))
  (:method "getInputDevice" "(I)Landroid/view/InputDevice;" (id) (:public) (java-return 0))
  (:method "registerInputDeviceListener" "(~InputManager$InputDeviceListener;~Handler;)V" (listener handler)
      (:public))
  (:method "unregisterInputDeviceListener" "(~InputManager$InputDeviceListener;)V" (listener) (:public)))
(java-class "~InputManager$InputDeviceListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~InputManager;")
  (:method "onInputDeviceAdded" "(I)V" (device-id) (:public :abstract))
  (:method "onInputDeviceRemoved" "(I)V" (device-id) (:public :abstract))
  (:method "onInputDeviceChanged" "(I)V" (device-id) (:public :abstract)))
(java-class "~UsbManager;"
  (:super "~Object;" :access (:public) :source t)
  (:field "ACTION_USB_DEVICE_ATTACHED" "~String;" (:public :static :final)
    (dex-const-string "android.hardware.usb.action.USB_DEVICE_ATTACHED"))
  (:field "ACTION_USB_DEVICE_DETACHED" "~String;" (:public :static :final)
    (dex-const-string "android.hardware.usb.action.USB_DEVICE_DETACHED"))
  (:field "ACTION_USB_ACCESSORY_ATTACHED" "~String;" (:public :static :final)
    (dex-const-string "android.hardware.usb.action.USB_ACCESSORY_ATTACHED"))
  (:field "ACTION_USB_ACCESSORY_DETACHED" "~String;" (:public :static :final)
    (dex-const-string "android.hardware.usb.action.USB_ACCESSORY_DETACHED"))
  (:field "EXTRA_DEVICE" "~String;" (:public :static :final) (dex-const-string "device"))
  (:field "EXTRA_ACCESSORY" "~String;" (:public :static :final) (dex-const-string "accessory"))
  (:field "EXTRA_PERMISSION_GRANTED" "~String;" (:public :static :final) (dex-const-string "permission"))
  (:super-init "()V" ()))
