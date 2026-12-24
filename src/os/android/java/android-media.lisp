;;;; android-media.lisp - Java classes of android-media, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/app/" "PendingIntent")
  ("android/content/" "ComponentName" "Context" "Intent")
  ("android/content/res/" "AssetFileDescriptor")
  ("android/graphics/" "Bitmap" "Rect")
  ("android/media/" "AudioAttributes" "AudioAttributes$1" "AudioAttributes$Builder" "AudioDeviceCallback"
    "AudioDeviceInfo" "AudioFocusRequest" "AudioFocusRequest$Builder" "AudioFormat" "AudioFormat$1"
    "AudioFormat$Builder" "AudioManager" "AudioManager$OnAudioFocusChangeListener" "AudioTrack" "Image"
    "Image$Plane" "MediaCodec" "MediaCodec$BufferInfo" "MediaCodec$CryptoInfo" "MediaCodec$CryptoInfo$Pattern"
    "MediaCrypto" "MediaDescription" "MediaDescription$1" "MediaDescription$Builder" "MediaDrm" "MediaFormat"
    "MediaMetadata" "MediaMetadata$1" "MediaMetadata$Builder" "MediaMetadataEditor" "MediaPlayer"
    "MediaPlayer$OnBufferingUpdateListener" "MediaPlayer$OnCompletionListener" "MediaPlayer$OnErrorListener"
    "MediaPlayer$OnPreparedListener" "MediaPlayer$OnSeekCompleteListener"
    "MediaPlayer$OnVideoSizeChangedListener" "MediaPlayer$Source" "Rating" "Rating$1" "RemoteControlClient"
    "RemoteControlClient$MetadataEditor" "SoundPool" "SoundPool$Builder" "SoundPool$OnLoadCompleteListener"
    "SoundPool$Source" "VolumeProvider")
  ("android/media/browse/" "MediaBrowser" "MediaBrowser$ConnectionCallback" "MediaBrowser$ItemCallback"
    "MediaBrowser$MediaItem" "MediaBrowser$MediaItem$1" "MediaBrowser$SubscriptionCallback")
  ("android/media/session/" "MediaController" "MediaController$Callback" "MediaController$PlaybackInfo"
    "MediaController$PlaybackInfo$1" "MediaController$TransportControls" "MediaSession"
    "MediaSession$Callback" "MediaSession$QueueItem" "MediaSession$QueueItem$1" "MediaSession$Token"
    "MediaSession$Token$1" "MediaSessionManager" "MediaSessionManager$RemoteUserInfo" "PlaybackState"
    "PlaybackState$1" "PlaybackState$Builder" "PlaybackState$CustomAction" "PlaybackState$CustomAction$1"
    "PlaybackState$CustomAction$Builder")
  ("android/net/" "Uri")
  ("android/os/" "Bundle" "CancellationSignal" "Handler" "Looper" "Parcel" "Parcelable" "Parcelable$Creator"
    "Process" "ResultReceiver" "SystemClock")
  ("android/provider/" "Settings$System")
  ("android/util/" "Log" "Size")
  ("android/view/" "KeyEvent" "Surface")
  ("java/io/" "File" "FileDescriptor" "FileInputStream" "IOException" "InputStream")
  ("java/lang/" "AutoCloseable" "CharSequence" "ClassLoader" "Double" "Float" "IllegalArgumentException"
    "IllegalStateException" "Integer" "Long" "Math" "NullPointerException" "Object" "Runnable" "String"
    "StringBuilder" "System" "Thread")
  ("java/nio/" "ByteBuffer" "ByteOrder")
  ("java/util/" "ArrayList" "Collection" "HashMap" "HashSet" "Iterator" "List" "Map" "Objects" "Set" "UUID")
  ("java/util/concurrent/" "ExecutorService" "Executors" "ThreadFactory")
  ("java/util/concurrent/atomic/" "AtomicInteger")
  ("java/util/function/" "Consumer" "Predicate" "ToIntFunction")
  ("java/util/stream/" "IntStream" "Stream")
  ("snx/android/media/" "Audio"))
(java-class "~AudioAttributes;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:consts ("USAGE_UNKNOWN" 0) ("USAGE_MEDIA" 1) ("USAGE_VOICE_COMMUNICATION" 2)
    ("USAGE_VOICE_COMMUNICATION_SIGNALLING" 3) ("USAGE_ALARM" 4) ("USAGE_NOTIFICATION" 5)
    ("USAGE_NOTIFICATION_RINGTONE" 6) ("USAGE_NOTIFICATION_COMMUNICATION_REQUEST" 7)
    ("USAGE_NOTIFICATION_COMMUNICATION_INSTANT" 8) ("USAGE_NOTIFICATION_COMMUNICATION_DELAYED" 9)
    ("USAGE_NOTIFICATION_EVENT" 10) ("USAGE_ASSISTANCE_ACCESSIBILITY" 11)
    ("USAGE_ASSISTANCE_NAVIGATION_GUIDANCE" 12) ("USAGE_ASSISTANCE_SONIFICATION" 13) ("USAGE_GAME" 14)
    ("USAGE_ASSISTANT" 16) ("CONTENT_TYPE_UNKNOWN" 0) ("CONTENT_TYPE_SPEECH" 1) ("CONTENT_TYPE_MUSIC" 2)
    ("CONTENT_TYPE_MOVIE" 3) ("CONTENT_TYPE_SONIFICATION" 4) ("FLAG_AUDIBILITY_ENFORCED" 1)
    ("FLAG_HW_AV_SYNC" 16) ("FLAG_LOW_LATENCY" 256) ("ALLOW_CAPTURE_BY_ALL" 1) ("ALLOW_CAPTURE_BY_SYSTEM" 2)
    ("ALLOW_CAPTURE_BY_NONE" 3))
  (:fields "I" (:private :final) "usage" "contentType" "flags" "legacyStream")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(IIII)V" (usage content-type flags legacy-stream) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "usage" usage)
    (java-set-field "contentType" content-type)
    (java-set-field "flags" flags)
    (java-set-field "legacyStream" legacy-stream))
  (:get "getUsage" "usage")
  (:get "getContentType" "contentType")
  (:get "getFlags" "flags")
  (:method "getVolumeControlStream" "()I" () (:public)
    (when (dex-if-ne (java-field "legacyStream") (dex-sget "~AudioManager;" "USE_DEFAULT_STREAM_TYPE" "I"))
      (java-return (java-field "legacyStream")))
    (java-return (block switch-1
                   (let ((%switch-2 (java-field "usage")))
                     (tagbody
                       (dex-sparse-switch %switch-2 ((2) case-3) ((3) case-4) ((4) case-5) ((6) case-6)
                         ((5 7 8 9 10) case-7) ((11) case-8) ((13) case-9) (:default case-10))
                       case-3
                       (return-from switch-1 (dex-sget "~AudioManager;" "STREAM_VOICE_CALL" "I"))
                       case-4
                       (return-from switch-1 (dex-sget "~AudioManager;" "STREAM_DTMF" "I"))
                       case-5
                       (return-from switch-1 (dex-sget "~AudioManager;" "STREAM_ALARM" "I"))
                       case-6
                       (return-from switch-1 (dex-sget "~AudioManager;" "STREAM_RING" "I"))
                       case-7
                       (return-from switch-1 (dex-sget "~AudioManager;" "STREAM_NOTIFICATION" "I"))
                       case-8
                       (return-from switch-1 (dex-sget "~AudioManager;" "STREAM_ACCESSIBILITY" "I"))
                       case-9
                       (return-from switch-1 (dex-sget "~AudioManager;" "STREAM_SYSTEM" "I"))
                       case-10
                       (return-from switch-1 (dex-sget "~AudioManager;" "STREAM_MUSIC" "I")))))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((a 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (java-instance a :self o)
                                (dex-if-eq (dex-iget a :self "usage" "I") (java-field "usage")))
                              (dex-if-eq (dex-iget a :self "contentType" "I") (java-field "contentType")))
                            (dex-if-eq (dex-iget a :self "flags" "I") (java-field "flags"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~Objects;" "hash" "([~Object;)I"
                   (java-array "[~Object;"
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "usage"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "contentType"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "flags"))))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "AudioAttributes: usage=" ("I" (java-field "usage")) " content="
                   ("I" (java-field "contentType")) " flags=0x"
                   ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;" (java-field "flags"))))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest f) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "usage"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "contentType"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "flags"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "legacyStream")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~AudioAttributes$1;" "()V"))))
(java-class "~AudioAttributes$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~AudioAttributes;" (in) (:public)
    (java-return (java-new "~AudioAttributes;" "(IIII)V" (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I"))))
  (:method "newArray" "(I)[~AudioAttributes;" (size) (:public)
    (java-return (dex-new-array "[~AudioAttributes;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~AudioAttributes;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~AudioAttributes;"))
(java-class "~AudioAttributes$Builder;"
  (:super "~Object;" :access (:public :static) :source t :outer "~AudioAttributes;")
  (:fields "I" (:private) "usage" "contentType" "flags" "legacyStream")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_UNKNOWN" "I"))
    (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_UNKNOWN" "I"))
    (java-set-field "legacyStream" (dex-sget "~AudioManager;" "USE_DEFAULT_STREAM_TYPE" "I")))
  (:method "<init>" "(~AudioAttributes;)V" (aa) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_UNKNOWN" "I"))
    (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_UNKNOWN" "I"))
    (java-set-field "legacyStream" (dex-sget "~AudioManager;" "USE_DEFAULT_STREAM_TYPE" "I"))
    (java-set-field "usage" (dex-iget aa "~AudioAttributes;" "usage" "I"))
    (java-set-field "contentType" (dex-iget aa "~AudioAttributes;" "contentType" "I"))
    (java-set-field "flags" (dex-iget aa "~AudioAttributes;" "flags" "I"))
    (java-set-field "legacyStream" (dex-iget aa "~AudioAttributes;" "legacyStream" "I")))
  (:method "build" "()~AudioAttributes;" () (:public)
    (java-return (java-new "~AudioAttributes;" "(IIII)V" (java-field "usage") (java-field "contentType")
                   (java-field "flags") (java-field "legacyStream"))))
  (:method "setUsage" "(I)~AudioAttributes$Builder;" (usage) (:public)
    (java-set-field "usage" usage)
    (java-return this))
  (:method "setContentType" "(I)~AudioAttributes$Builder;" (content-type) (:public)
    (java-set-field "contentType" content-type)
    (java-return this))
  (:method "setFlags" "(I)~AudioAttributes$Builder;" (flags) (:public)
    (java-set-field "flags" (dex-or-int (java-field "flags") (dex-and-int flags 1023)))
    (java-return this))
  (:method "setAllowedCapturePolicy" "(I)~AudioAttributes$Builder;" (capture-policy) (:public)
    (java-return this))
  (:method "setHapticChannelsMuted" "(Z)~AudioAttributes$Builder;" (muted) (:public) (java-return this))
  (:method "setLegacyStreamType" "(I)~AudioAttributes$Builder;" (stream-type) (:public)
    (java-set-field "legacyStream" stream-type)
    (block break-1
      (let ((%switch-2 stream-type))
        (tagbody
          (dex-sparse-switch %switch-2 ((0) case-3) ((1) case-4) ((2) case-5) ((3) case-6) ((4) case-7)
            ((5) case-8) ((8) case-9) ((10) case-10) (:default case-11))
          case-3
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_SPEECH" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_VOICE_COMMUNICATION" "I"))
          (return-from break-1)
          case-4
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_SONIFICATION" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_ASSISTANCE_SONIFICATION" "I"))
          (return-from break-1)
          case-5
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_SONIFICATION" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_NOTIFICATION_RINGTONE" "I"))
          (return-from break-1)
          case-6
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_MUSIC" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_MEDIA" "I"))
          (return-from break-1)
          case-7
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_SONIFICATION" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_ALARM" "I"))
          (return-from break-1)
          case-8
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_SONIFICATION" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_NOTIFICATION" "I"))
          (return-from break-1)
          case-9
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_SONIFICATION" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_VOICE_COMMUNICATION_SIGNALLING" "I"))
          (return-from break-1)
          case-10
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_SPEECH" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_ASSISTANCE_ACCESSIBILITY" "I"))
          (return-from break-1)
          case-11
          (java-set-field "contentType" (dex-sget "~AudioAttributes;" "CONTENT_TYPE_UNKNOWN" "I"))
          (java-set-field "usage" (dex-sget "~AudioAttributes;" "USAGE_UNKNOWN" "I"))
          (return-from break-1))))
    (java-return this)))
(java-class "~AudioDeviceCallback;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "onAudioDevicesAdded" "([~AudioDeviceInfo;)V" (added-devices) (:public))
  (:method "onAudioDevicesRemoved" "([~AudioDeviceInfo;)V" (removed-devices) (:public)))
(java-class "~AudioDeviceInfo;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("TYPE_UNKNOWN" 0) ("TYPE_BUILTIN_EARPIECE" 1) ("TYPE_BUILTIN_SPEAKER" 2) ("TYPE_WIRED_HEADSET" 3)
    ("TYPE_WIRED_HEADPHONES" 4) ("TYPE_LINE_ANALOG" 5) ("TYPE_LINE_DIGITAL" 6) ("TYPE_BLUETOOTH_SCO" 7)
    ("TYPE_BLUETOOTH_A2DP" 8) ("TYPE_HDMI" 9) ("TYPE_HDMI_ARC" 10) ("TYPE_USB_DEVICE" 11)
    ("TYPE_USB_ACCESSORY" 12) ("TYPE_DOCK" 13) ("TYPE_FM" 14) ("TYPE_BUILTIN_MIC" 15) ("TYPE_FM_TUNER" 16)
    ("TYPE_TV_TUNER" 17) ("TYPE_TELEPHONY" 18) ("TYPE_AUX_LINE" 19) ("TYPE_IP" 20) ("TYPE_BUS" 21)
    ("TYPE_USB_HEADSET" 22) ("TYPE_HEARING_AID" 23) ("TYPE_BUILTIN_SPEAKER_SAFE" 24) ("TYPE_REMOTE_SUBMIX" 25)
    ("TYPE_BLE_HEADSET" 26) ("TYPE_BLE_SPEAKER" 27) ("TYPE_HDMI_EARC" 29) ("TYPE_BLE_BROADCAST" 30))
  (:fields "I" (:private :final) "id" "type")
  (:field "sink" "Z" (:private :final))
  (:method "<init>" "(IIZ)V" (id type sink) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "id" id)
    (java-set-field "type" type)
    (java-set-field "sink" sink))
  (:get "getId" "id")
  (:get "getType" "type")
  (:get "isSink" "sink")
  (:method "isSource" "()Z" () (:public) (java-return (b2i (not (dex-if-nez (java-field "sink"))))))
  (:method "getProductName" "()~CharSequence;" () (:public) (java-return (dex-const-string "ScarletNX")))
  (:method "getAddress" "()~String;" () (:public) (java-return (dex-const-string "")))
  (:method "getSampleRates" "()[I" () (:public)
    (java-return (java-array "[I" (dex-sget "~AudioTrack;" "NATIVE_RATE" "I"))))
  (:method "getChannelCounts" "()[I" () (:public) (java-return (java-array "[I" 1 2)))
  (:method "getEncodings" "()[I" () (:public) (java-return (java-array "[I" 2 4))))
(java-class "~AudioFocusRequest;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "focusGain" "I" (:private :final))
  (:field "attributes" "~AudioAttributes;" (:private :final))
  (:field "listener" "~AudioManager$OnAudioFocusChangeListener;" (:private :final))
  (:field "handler" "~Handler;" (:private :final))
  (:fields "Z" (:private :final) "delayed" "pauses" "locks")
  (:method "<init>" "(~AudioFocusRequest$Builder;)V" (b) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "focusGain" (dex-iget b "~AudioFocusRequest$Builder;" "focusGain" "I"))
    (java-set-field "attributes"
      (dex-iget-object b "~AudioFocusRequest$Builder;" "attributes" "~AudioAttributes;"))
    (java-set-field "listener"
      (dex-iget-object b "~AudioFocusRequest$Builder;" "listener" "~AudioManager$OnAudioFocusChangeListener;"))
    (java-set-field "handler" (dex-iget-object b "~AudioFocusRequest$Builder;" "handler" "~Handler;"))
    (java-set-field "delayed" (dex-iget-boolean b "~AudioFocusRequest$Builder;" "delayed" "Z"))
    (java-set-field "pauses" (dex-iget-boolean b "~AudioFocusRequest$Builder;" "pauses" "Z"))
    (java-set-field "locks" (dex-iget-boolean b "~AudioFocusRequest$Builder;" "locks" "Z")))
  (:get "getFocusGain" "focusGain")
  (:get "getAudioAttributes" "attributes")
  (:get "acceptsDelayedFocusGain" "delayed")
  (:get "willPauseWhenDucked" "pauses")
  (:get "locksFocus" "locks"))
(java-class "~AudioFocusRequest$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~AudioFocusRequest;")
  (:field "focusGain" "I" (:private))
  (:field "attributes" "~AudioAttributes;" (:private))
  (:field "listener" "~AudioManager$OnAudioFocusChangeListener;" (:private))
  (:field "handler" "~Handler;" (:private))
  (:fields "Z" (:private) "delayed" "pauses" "locks")
  (:method "<init>" "(I)V" (focus-gain) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "attributes"
      (dex-invoke-virtual (java-new "~AudioAttributes$Builder;" "()V") "~AudioAttributes$Builder;" "build"
        "()~AudioAttributes;"))
    (java-self "setFocusGain" this focus-gain))
  (:method "<init>" "(~AudioFocusRequest;)V" (request) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "attributes"
      (dex-invoke-virtual (java-new "~AudioAttributes$Builder;" "()V") "~AudioAttributes$Builder;" "build"
        "()~AudioAttributes;"))
    (java-set-field "focusGain" (dex-iget request "~AudioFocusRequest;" "focusGain" "I"))
    (java-set-field "attributes"
      (dex-iget-object request "~AudioFocusRequest;" "attributes" "~AudioAttributes;"))
    (java-set-field "listener"
      (dex-iget-object request "~AudioFocusRequest;" "listener" "~AudioManager$OnAudioFocusChangeListener;"))
    (java-set-field "handler" (dex-iget-object request "~AudioFocusRequest;" "handler" "~Handler;"))
    (java-set-field "delayed" (dex-iget-boolean request "~AudioFocusRequest;" "delayed" "Z"))
    (java-set-field "pauses" (dex-iget-boolean request "~AudioFocusRequest;" "pauses" "Z"))
    (java-set-field "locks" (dex-iget-boolean request "~AudioFocusRequest;" "locks" "Z")))
  (:method "setFocusGain" "(I)~AudioFocusRequest$Builder;" (focus-gain) (:public)
    (when (or
            (dex-if-lt focus-gain (dex-sget "~AudioManager;" "AUDIOFOCUS_GAIN" "I"))
            (dex-if-gt focus-gain (dex-sget "~AudioManager;" "AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE" "I")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Illegal audio focus gain type " ("I" focus-gain)))))
    (java-set-field "focusGain" focus-gain)
    (java-return this))
  (:method "setOnAudioFocusChangeListener"
      "(~AudioManager$OnAudioFocusChangeListener;)~AudioFocusRequest$Builder;" (listener) (:public)
    (when (dex-if-eqz listener)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                   (dex-const-string "Illegal null focus listener"))))
    (java-set-field "listener" listener)
    (java-set-field "handler" 0)
    (java-return this))
  (:method "setOnAudioFocusChangeListener"
      "(~AudioManager$OnAudioFocusChangeListener;~Handler;)~AudioFocusRequest$Builder;" (listener handler)
      (:public)
    (when (or (dex-if-eqz listener) (dex-if-eqz handler))
      (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                   (dex-const-string "Illegal null focus listener or handler"))))
    (java-set-field "listener" listener)
    (java-set-field "handler" handler)
    (java-return this))
  (:method "setAudioAttributes" "(~AudioAttributes;)~AudioFocusRequest$Builder;" (attributes) (:public)
    (when (dex-if-eqz attributes)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                   (dex-const-string "Illegal null AudioAttributes"))))
    (java-set-field "attributes" attributes)
    (java-return this))
  (:method "setWillPauseWhenDucked" "(Z)~AudioFocusRequest$Builder;" (pause-on-duck) (:public)
    (java-set-field "pauses" pause-on-duck)
    (java-return this))
  (:method "setAcceptsDelayedFocusGain" "(Z)~AudioFocusRequest$Builder;" (accepts-delayed-focus-gain)
      (:public)
    (java-set-field "delayed" accepts-delayed-focus-gain)
    (java-return this))
  (:method "setForceDucking" "(Z)~AudioFocusRequest$Builder;" (force-ducking) (:public) (java-return this))
  (:method "build" "()~AudioFocusRequest;" () (:public)
    (when (and
            (or (dex-if-nez (java-field "delayed")) (dex-if-nez (java-field "pauses")))
            (dex-if-eqz (java-field "listener")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Can't use delayed focus or pause on duck without a listener"))))
    (java-return (java-new "~AudioFocusRequest;" "(~AudioFocusRequest$Builder;)V" this))))
(java-class "~AudioFormat;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:consts ("ENCODING_INVALID" 0) ("ENCODING_DEFAULT" 1) ("ENCODING_PCM_16BIT" 2) ("ENCODING_PCM_8BIT" 3)
    ("ENCODING_PCM_FLOAT" 4) ("ENCODING_AC3" 5) ("ENCODING_E_AC3" 6) ("ENCODING_DTS" 7) ("ENCODING_DTS_HD" 8)
    ("ENCODING_MP3" 9) ("ENCODING_AAC_LC" 10) ("ENCODING_AAC_HE_V1" 11) ("ENCODING_AAC_HE_V2" 12)
    ("ENCODING_IEC61937" 13) ("ENCODING_DOLBY_TRUEHD" 14) ("ENCODING_AAC_ELD" 15) ("ENCODING_AAC_XHE" 16)
    ("ENCODING_AC4" 17) ("ENCODING_E_AC3_JOC" 18) ("ENCODING_DOLBY_MAT" 19) ("ENCODING_OPUS" 20)
    ("ENCODING_PCM_24BIT_PACKED" 21) ("ENCODING_PCM_32BIT" 22) ("SAMPLE_RATE_UNSPECIFIED" 0)
    ("CHANNEL_INVALID" 0) ("CHANNEL_OUT_DEFAULT" 1) ("CHANNEL_OUT_FRONT_LEFT" 4) ("CHANNEL_OUT_FRONT_RIGHT" 8)
    ("CHANNEL_OUT_FRONT_CENTER" 16) ("CHANNEL_OUT_LOW_FREQUENCY" 32) ("CHANNEL_OUT_BACK_LEFT" 64)
    ("CHANNEL_OUT_BACK_RIGHT" 128) ("CHANNEL_OUT_MONO" 4) ("CHANNEL_OUT_STEREO" 12) ("CHANNEL_OUT_QUAD" 204)
    ("CHANNEL_OUT_5POINT1" 252) ("CHANNEL_IN_DEFAULT" 1) ("CHANNEL_IN_LEFT" 4) ("CHANNEL_IN_RIGHT" 8)
    ("CHANNEL_IN_FRONT" 16) ("CHANNEL_IN_BACK" 32) ("CHANNEL_IN_MONO" 16) ("CHANNEL_IN_STEREO" 12))
  (:fields "I" (:private :final) "encoding" "sampleRate" "channelMask" "channelIndexMask")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(IIII)V" (encoding sample-rate channel-mask channel-index-mask) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "encoding" encoding)
    (java-set-field "sampleRate" sample-rate)
    (java-set-field "channelMask" channel-mask)
    (java-set-field "channelIndexMask" channel-index-mask))
  (:get "getEncoding" "encoding")
  (:get "getSampleRate" "sampleRate")
  (:get "getChannelMask" "channelMask")
  (:get "getChannelIndexMask" "channelIndexMask")
  (:method "getChannelCount" "()I" () (:public)
    (let ((n (dex-invoke-static "~Integer;" "bitCount" "(I)I" (java-field "channelIndexMask"))))
      (java-return (if (dex-if-nez n)
                     n
                     (dex-invoke-static "~Integer;" "bitCount" "(I)I" (java-field "channelMask"))))))
  (:method "getFrameSizeInBytes" "()I" () (:public)
    (let ((sample (block switch-1
                    (let ((%switch-2 (java-field "encoding")))
                      (tagbody
                        (dex-sparse-switch %switch-2 ((3) case-3) ((2 1) case-4) ((21) case-5) ((4 22) case-6)
                          (:default case-7))
                        case-3
                        (return-from switch-1 1)
                        case-4
                        (return-from switch-1 2)
                        case-5
                        (return-from switch-1 3)
                        case-6
                        (return-from switch-1 4)
                        case-7
                        (return-from switch-1 0))))))
      (java-return (if (dex-if-nez sample)
                     (dex-mul-int sample (dex-invoke-static "~Math;" "max" "(II)I" 1
                                           (java-self "getChannelCount" this)))
                     1))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((f 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (and
                                  (java-instance f :self o)
                                  (dex-if-eq (dex-iget f :self "encoding" "I") (java-field "encoding")))
                                (dex-if-eq (dex-iget f :self "sampleRate" "I") (java-field "sampleRate")))
                              (dex-if-eq (dex-iget f :self "channelMask" "I") (java-field "channelMask")))
                            (dex-if-eq (dex-iget f :self "channelIndexMask" "I")
                              (java-field "channelIndexMask"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~Objects;" "hash" "([~Object;)I"
                   (java-array "[~Object;"
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "encoding"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "sampleRate"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "channelMask"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "channelIndexMask"))))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "AudioFormat: props=0, enc=" ("I" (java-field "encoding")) ", chan=0x"
                   ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;"
                                 (java-field "channelMask"))) ", chan_index=0x"
                   ("~String;" (dex-invoke-static "~Integer;" "toHexString" "(I)~String;"
                                 (java-field "channelIndexMask"))) ", rate=" ("I" (java-field "sampleRate")))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "encoding"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "sampleRate"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "channelMask"))
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "channelIndexMask")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~AudioFormat$1;" "()V"))))
(java-class "~AudioFormat$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~AudioFormat;" (in) (:public)
    (java-return (java-new "~AudioFormat;" "(IIII)V" (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readInt" "()I"))))
  (:method "newArray" "(I)[~AudioFormat;" (size) (:public)
    (java-return (dex-new-array "[~AudioFormat;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~AudioFormat;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~AudioFormat;"))
(java-class "~AudioFormat$Builder;"
  (:super "~Object;" :access (:public :static) :source t :outer "~AudioFormat;")
  (:fields "I" (:private) "encoding" "sampleRate" "channelMask" "channelIndexMask")
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "encoding" (dex-sget "~AudioFormat;" "ENCODING_INVALID" "I"))
    (java-set-field "sampleRate" (dex-sget "~AudioFormat;" "SAMPLE_RATE_UNSPECIFIED" "I"))
    (java-set-field "channelMask" (dex-sget "~AudioFormat;" "CHANNEL_INVALID" "I")))
  (:method "<init>" "(~AudioFormat;)V" (af) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "encoding" (dex-sget "~AudioFormat;" "ENCODING_INVALID" "I"))
    (java-set-field "sampleRate" (dex-sget "~AudioFormat;" "SAMPLE_RATE_UNSPECIFIED" "I"))
    (java-set-field "channelMask" (dex-sget "~AudioFormat;" "CHANNEL_INVALID" "I"))
    (java-set-field "encoding" (dex-iget af "~AudioFormat;" "encoding" "I"))
    (java-set-field "sampleRate" (dex-iget af "~AudioFormat;" "sampleRate" "I"))
    (java-set-field "channelMask" (dex-iget af "~AudioFormat;" "channelMask" "I"))
    (java-set-field "channelIndexMask" (dex-iget af "~AudioFormat;" "channelIndexMask" "I")))
  (:method "setEncoding" "(I)~AudioFormat$Builder;" (encoding) (:public)
    (when (dex-if-eq encoding (dex-sget "~AudioFormat;" "ENCODING_DEFAULT" "I"))
      (setq encoding (dex-sget "~AudioFormat;" "ENCODING_PCM_16BIT" "I")))
    (when (or
            (dex-if-lt encoding (dex-sget "~AudioFormat;" "ENCODING_PCM_16BIT" "I"))
            (dex-if-gt encoding (dex-sget "~AudioFormat;" "ENCODING_PCM_32BIT" "I")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Invalid encoding " ("I" encoding)))))
    (java-set-field "encoding" encoding)
    (java-return this))
  (:method "setSampleRate" "(I)~AudioFormat$Builder;" (sample-rate) (:public)
    (when (and
            (or (dex-if-lt sample-rate 4000) (dex-if-gt sample-rate 192000))
            (dex-if-ne sample-rate (dex-sget "~AudioFormat;" "SAMPLE_RATE_UNSPECIFIED" "I")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Invalid sample rate " ("I" sample-rate)))))
    (java-set-field "sampleRate" sample-rate)
    (java-return this))
  (:method "setChannelMask" "(I)~AudioFormat$Builder;" (channel-mask) (:public)
    (when (dex-if-eq channel-mask (dex-sget "~AudioFormat;" "CHANNEL_INVALID" "I"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Invalid zero channel mask"))))
    (java-set-field "channelMask" channel-mask)
    (java-return this))
  (:method "setChannelIndexMask" "(I)~AudioFormat$Builder;" (channel-index-mask) (:public)
    (when (dex-if-eqz channel-index-mask)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Invalid zero channel index mask"))))
    (java-set-field "channelIndexMask" channel-index-mask)
    (java-return this))
  (:method "build" "()~AudioFormat;" () (:public)
    (java-return (java-new "~AudioFormat;" "(IIII)V" (java-field "encoding") (java-field "sampleRate")
                   (java-field "channelMask") (java-field "channelIndexMask")))))
(java-class "~AudioManager;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("STREAM_VOICE_CALL" 0) ("STREAM_SYSTEM" 1) ("STREAM_RING" 2) ("STREAM_MUSIC" 3) ("STREAM_ALARM" 4)
    ("STREAM_NOTIFICATION" 5) ("STREAM_DTMF" 8) ("STREAM_ACCESSIBILITY" 10)
    ("USE_DEFAULT_STREAM_TYPE" -2147483648) ("ADJUST_RAISE" 1) ("ADJUST_LOWER" -1) ("ADJUST_SAME" 0)
    ("ADJUST_MUTE" -100) ("ADJUST_UNMUTE" 100) ("ADJUST_TOGGLE_MUTE" 101) ("FLAG_SHOW_UI" 1)
    ("FLAG_ALLOW_RINGER_MODES" 2) ("FLAG_PLAY_SOUND" 4) ("FLAG_REMOVE_SOUND_AND_VIBRATE" 8)
    ("FLAG_VIBRATE" 16) ("RINGER_MODE_SILENT" 0) ("RINGER_MODE_VIBRATE" 1) ("RINGER_MODE_NORMAL" 2)
    ("MODE_INVALID" -2) ("MODE_CURRENT" -1) ("MODE_NORMAL" 0) ("MODE_RINGTONE" 1) ("MODE_IN_CALL" 2)
    ("MODE_IN_COMMUNICATION" 3) ("MODE_CALL_SCREENING" 4) ("AUDIOFOCUS_NONE" 0) ("AUDIOFOCUS_GAIN" 1)
    ("AUDIOFOCUS_GAIN_TRANSIENT" 2) ("AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK" 3)
    ("AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE" 4) ("AUDIOFOCUS_LOSS" -1) ("AUDIOFOCUS_LOSS_TRANSIENT" -2)
    ("AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK" -3) ("AUDIOFOCUS_REQUEST_FAILED" 0) ("AUDIOFOCUS_REQUEST_GRANTED" 1)
    ("AUDIOFOCUS_REQUEST_DELAYED" 2) ("GET_DEVICES_INPUTS" 1) ("GET_DEVICES_OUTPUTS" 2) ("GET_DEVICES_ALL" 3)
    ("FX_KEY_CLICK" 0) ("FX_FOCUS_NAVIGATION_UP" 1) ("FX_FOCUS_NAVIGATION_DOWN" 2)
    ("FX_FOCUS_NAVIGATION_LEFT" 3) ("FX_FOCUS_NAVIGATION_RIGHT" 4) ("FX_KEYPRESS_STANDARD" 5)
    ("FX_KEYPRESS_SPACEBAR" 6) ("FX_KEYPRESS_DELETE" 7) ("FX_KEYPRESS_RETURN" 8) ("FX_KEYPRESS_INVALID" 9)
    ("ERROR" -1) ("ERROR_DEAD_OBJECT" -6) ("AUDIO_SESSION_ID_GENERATE" 0))
  (:field "ACTION_AUDIO_BECOMING_NOISY" "~String;" (:public :static :final)
    (dex-const-string "android.media.AUDIO_BECOMING_NOISY"))
  (:field "ACTION_HEADSET_PLUG" "~String;" (:public :static :final)
    (dex-const-string "android.intent.action.HEADSET_PLUG"))
  (:field "ACTION_SCO_AUDIO_STATE_UPDATED" "~String;" (:public :static :final)
    (dex-const-string "android.media.ACTION_SCO_AUDIO_STATE_UPDATED"))
  (:field "RINGER_MODE_CHANGED_ACTION" "~String;" (:public :static :final)
    (dex-const-string "android.media.RINGER_MODE_CHANGED"))
  (:field "EXTRA_SCO_AUDIO_STATE" "~String;" (:public :static :final)
    (dex-const-string "android.media.extra.SCO_AUDIO_STATE"))
  (:field "PROPERTY_OUTPUT_SAMPLE_RATE" "~String;" (:public :static :final)
    (dex-const-string "android.media.property.OUTPUT_SAMPLE_RATE"))
  (:field "PROPERTY_OUTPUT_FRAMES_PER_BUFFER" "~String;" (:public :static :final)
    (dex-const-string "android.media.property.OUTPUT_FRAMES_PER_BUFFER"))
  (:field "PROPERTY_SUPPORT_MIC_NEAR_ULTRASOUND" "~String;" (:public :static :final)
    (dex-const-string "android.media.property.SUPPORT_MIC_NEAR_ULTRASOUND"))
  (:field "PROPERTY_SUPPORT_SPEAKER_NEAR_ULTRASOUND" "~String;" (:public :static :final)
    (dex-const-string "android.media.property.SUPPORT_SPEAKER_NEAR_ULTRASOUND"))
  (:fields "[I" (:private :static :final) "MAX" "volume")
  (:field "muted" "[Z" (:private :static :final))
  (:field "mode" "I" (:private :static))
  (:fields "Z" (:private :static) "micMute" "speakerphone")
  (:field "SPEAKER" "~AudioDeviceInfo;" (:private :static :final))
  (:super-init "()V" ())
  (:method "stream" "(I)I" (stream-type) (:private :static)
    (when (or (dex-if-ltz stream-type) (dex-if-ge stream-type (dex-array-length (java-sget "MAX"))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Bad stream type " ("I" stream-type)))))
    (java-return stream-type))
  (:method "getStreamMaxVolume" "(I)I" (stream-type) (:public)
    (java-return (dex-aget (java-sget "MAX") (java-static "stream" stream-type))))
  (:method "getStreamMinVolume" "(I)I" (stream-type) (:public)
    (java-static "stream" stream-type)
    (java-return (if (dex-if-eq stream-type (java-sget "STREAM_VOICE_CALL")) 1 0)))
  (:method "getStreamVolume" "(I)I" (stream-type) (:public)
    (let ((%monitor-1 (java-sget "volume")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (java-return (if (dex-if-nez (dex-aget-boolean (java-sget "muted") (java-static "stream" stream-type)))
                       0
                       (dex-aget (java-sget "volume") stream-type)))
        (dex-monitor-exit %monitor-1))))
  (:method "isStreamMute" "(I)Z" (stream-type) (:public)
    (let ((%monitor-1 (java-sget "volume")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (java-return (dex-aget-boolean (java-sget "muted") (java-static "stream" stream-type)))
        (dex-monitor-exit %monitor-1))))
  (:method "setStreamVolume" "(III)V" (stream-type index flags) (:public)
    (let ((%monitor-1 (java-sget "volume")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (let* ((%array-2 (java-sget "volume")) (%index-3 (java-static "stream" stream-type)))
          (dex-aput %array-2 %index-3
            (dex-invoke-static "~Math;" "max" "(II)I" 0
              (dex-invoke-static "~Math;" "min" "(II)I" index (dex-aget (java-sget "MAX") stream-type)))))
        (dex-monitor-exit %monitor-1))))
  (:method "adjustStreamVolume" "(III)V" (stream-type direction flags) (:public)
    (let ((%monitor-1 (java-sget "volume")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (let ((s (java-static "stream" stream-type)))
          (block break-2
            (let ((%switch-3 direction))
              (tagbody
                (dex-sparse-switch %switch-3 ((1 -1) case-4) ((-100) case-9) ((100) case-12) ((101) case-15)
                  ((0) case-18) (:default case-19))
                case-4
                (let* ((%array-5 (java-sget "muted")) (%index-6 s)) (dex-aput-boolean %array-5 %index-6 0))
                (let* ((%array-7 (java-sget "volume")) (%index-8 s))
                  (dex-aput %array-7 %index-8
                    (dex-invoke-static "~Math;" "max" "(II)I" 0
                      (dex-invoke-static "~Math;" "min" "(II)I"
                        (dex-add-int (dex-aget (java-sget "volume") s) direction)
                        (dex-aget (java-sget "MAX") s)))))
                (return-from break-2)
                case-9
                (let* ((%array-10 (java-sget "muted")) (%index-11 s))
                  (dex-aput-boolean %array-10 %index-11 1))
                (return-from break-2)
                case-12
                (let* ((%array-13 (java-sget "muted")) (%index-14 s))
                  (dex-aput-boolean %array-13 %index-14 0))
                (return-from break-2)
                case-15
                (let* ((%array-16 (java-sget "muted")) (%index-17 s))
                  (dex-aput-boolean %array-16 %index-17
                    (b2i (not (dex-if-nez (dex-aget-boolean (java-sget "muted") s))))))
                (return-from break-2)
                case-18
                (return-from break-2)
                case-19
                (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                             (java-string "Bad direction " ("I" direction))))
                (return-from break-2)))))
        (dex-monitor-exit %monitor-1))))
  (:method "adjustVolume" "(II)V" (direction flags) (:public)
    (java-self "adjustStreamVolume" this (java-sget "STREAM_MUSIC") direction flags))
  (:method "adjustSuggestedStreamVolume" "(III)V" (direction suggested-stream-type flags) (:public)
    (java-self "adjustStreamVolume" this
      (if (dex-if-eq suggested-stream-type (java-sget "USE_DEFAULT_STREAM_TYPE"))
        (java-sget "STREAM_MUSIC")
        suggested-stream-type) direction flags))
  (:method "getRingerMode" "()I" () (:public) (java-return (java-sget "RINGER_MODE_NORMAL")))
  (:method "setRingerMode" "(I)V" (ringer-mode) (:public))
  (:method "getMode" "()I" () (:public) (java-return (java-sget "mode")))
  (:method "setMode" "(I)V" (mode) (:public) (java-sput "mode" mode))
  (:method "isMusicActive" "()Z" () (:public) (java-return 0))
  (:method "isVolumeFixed" "()Z" () (:public) (java-return 0))
  (:method "getDevices" "(I)[~AudioDeviceInfo;" (flags) (:public)
    (java-return (if (dex-if-nez (dex-and-int flags (java-sget "GET_DEVICES_OUTPUTS")))
                   (java-array "[~AudioDeviceInfo;" (java-sget "SPEAKER"))
                   (dex-new-array "[~AudioDeviceInfo;" 0))))
  (:method "registerAudioDeviceCallback" "(~AudioDeviceCallback;~Handler;)V" (callback handler) (:public)
    (when (dex-if-eqz callback)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Illegal null AudioDeviceCallback argument"))))
    (let ((h (if (dex-if-nez handler)
               handler
               (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))))
      (let ((devices (java-self "getDevices" this (java-sget "GET_DEVICES_ALL"))))
        (dex-invoke-virtual h "~Handler;" "post" "(~Runnable;)Z"
          (dex-invoke-custom "~Runnable;" "run" "()V"
            (:invoke-static :self "lambda$registerAudioDeviceCallback$0"
              "(~AudioDeviceCallback;[~AudioDeviceInfo;)V") callback devices)))))
  (:method "unregisterAudioDeviceCallback" "(~AudioDeviceCallback;)V" (callback) (:public))
  (:method "getParameters" "(~String;)~String;" (keys) (:public) (java-return (dex-const-string "")))
  (:method "setParameters" "(~String;)V" (key-value-pairs) (:public))
  (:method "getProperty" "(~String;)~String;" (key) (:public)
    (java-return (block switch-1
                   (let ((%switch-2 key))
                     (tagbody
                       (dex-string-switch %switch-2 (("android.media.property.OUTPUT_SAMPLE_RATE") case-3)
                         (("android.media.property.OUTPUT_FRAMES_PER_BUFFER") case-4)
                         (("android.media.property.SUPPORT_MIC_NEAR_ULTRASOUND"
                            "android.media.property.SUPPORT_SPEAKER_NEAR_ULTRASOUND")
                          case-5) (:default case-6))
                       case-3
                       (return-from switch-1 (dex-invoke-static "~Integer;" "toString" "(I)~String;"
                                               (dex-sget "~AudioTrack;" "NATIVE_RATE" "I")))
                       case-4
                       (return-from switch-1 (dex-const-string "256"))
                       case-5
                       (return-from switch-1 (dex-const-string "false"))
                       case-6
                       (return-from switch-1 0))))))
  (:method "generateAudioSessionId" "()I" () (:public)
    (java-return (dex-invoke-static "~AudioTrack;" "newSessionId" "()I")))
  (:method "isMicrophoneMute" "()Z" () (:public) (java-return (java-sget "micMute")))
  (:method "setMicrophoneMute" "(Z)V" (on) (:public) (java-sput "micMute" on))
  (:method "isSpeakerphoneOn" "()Z" () (:public) (java-return (java-sget "speakerphone")))
  (:method "setSpeakerphoneOn" "(Z)V" (on) (:public) (java-sput "speakerphone" on))
  (:method "isWiredHeadsetOn" "()Z" () (:public) (java-return 0))
  (:method "setWiredHeadsetOn" "(Z)V" (on) (:public))
  (:method "isBluetoothA2dpOn" "()Z" () (:public) (java-return 0))
  (:method "isBluetoothScoOn" "()Z" () (:public) (java-return 0))
  (:method "isBluetoothScoAvailableOffCall" "()Z" () (:public) (java-return 0))
  (:method "setBluetoothScoOn" "(Z)V" (on) (:public))
  (:method "startBluetoothSco" "()V" () (:public))
  (:method "stopBluetoothSco" "()V" () (:public))
  (:method "playSoundEffect" "(I)V" (effect-type) (:public))
  (:method "playSoundEffect" "(IF)V" (effect-type volume) (:public))
  (:method "loadSoundEffects" "()V" () (:public))
  (:method "unloadSoundEffects" "()V" () (:public))
  (:method "requestAudioFocus" "(~AudioManager$OnAudioFocusChangeListener;II)I" (l stream-type duration-hint)
      (:public)
    (java-return (java-sget "AUDIOFOCUS_REQUEST_GRANTED")))
  (:method "abandonAudioFocus" "(~AudioManager$OnAudioFocusChangeListener;)I" (l) (:public)
    (java-return (java-sget "AUDIOFOCUS_REQUEST_GRANTED")))
  (:method "requestAudioFocus" "(~AudioFocusRequest;)I" (focus-request) (:public)
    (when (dex-if-eqz focus-request)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                   (dex-const-string "Illegal null AudioFocusRequest"))))
    (java-return (java-sget "AUDIOFOCUS_REQUEST_GRANTED")))
  (:method "abandonAudioFocusRequest" "(~AudioFocusRequest;)I" (focus-request) (:public)
    (when (dex-if-eqz focus-request)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Illegal null AudioFocusRequest"))))
    (java-return (java-sget "AUDIOFOCUS_REQUEST_GRANTED")))
  (:method "setCommunicationDevice" "(~AudioDeviceInfo;)Z" (device) (:public)
    (when (dex-if-eqz device)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                   (dex-const-string "Illegal null AudioDeviceInfo"))))
    (java-return 0))
  (:method "getCommunicationDevice" "()~AudioDeviceInfo;" () (:public) (java-return 0))
  (:method "clearCommunicationDevice" "()V" () (:public))
  (:method "registerMediaButtonEventReceiver" "(~ComponentName;)V" (event-receiver) (:public))
  (:method "registerMediaButtonEventReceiver" "(~PendingIntent;)V" (event-receiver) (:public))
  (:method "unregisterMediaButtonEventReceiver" "(~ComponentName;)V" (event-receiver) (:public))
  (:method "unregisterMediaButtonEventReceiver" "(~PendingIntent;)V" (event-receiver) (:public))
  (:method "registerRemoteControlClient" "(~RemoteControlClient;)V" (rc-client) (:public))
  (:method "unregisterRemoteControlClient" "(~RemoteControlClient;)V" (rc-client) (:public))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "MAX" (java-array "[I" 5 7 7 15 7 7 15 7 15 15 15))
    (java-sput "volume" (dex-check-cast "[I" (dex-invoke-virtual (java-sget "MAX") "[I" "clone" "()~Object;")))
    (java-sput "muted" (dex-new-array "[Z" (dex-array-length (java-sget "MAX"))))
    (java-sput "mode" (java-sget "MODE_NORMAL"))
    (java-sput "SPEAKER" (java-new "~AudioDeviceInfo;" "(IIZ)V" 1
                           (dex-sget "~AudioDeviceInfo;" "TYPE_BUILTIN_SPEAKER" "I") 1)))
  (:method "lambda$registerAudioDeviceCallback$0" "(~AudioDeviceCallback;[~AudioDeviceInfo;)V"
      (callback devices) (:private :static :synthetic)
    (dex-invoke-virtual callback "~AudioDeviceCallback;" "onAudioDevicesAdded" "([~AudioDeviceInfo;)V" devices)))
(java-class "~AudioManager$OnAudioFocusChangeListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~AudioManager;")
  (:method "onAudioFocusChange" "(I)V" (focus-change) (:public :abstract)))
(java-class "Landroid/media/AudioRecord;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("STATE_UNINITIALIZED" 0) ("STATE_INITIALIZED" 1) ("RECORDSTATE_STOPPED" 1)
    ("RECORDSTATE_RECORDING" 3) ("SUCCESS" 0) ("ERROR" -1) ("ERROR_BAD_VALUE" -2)
    ("ERROR_INVALID_OPERATION" -3) ("ERROR_DEAD_OBJECT" -6) ("READ_BLOCKING" 0) ("READ_NON_BLOCKING" 1))
  (:fields "I" (:private :final) "sampleRate" "channelConfig" "audioFormat" "audioSource")
  (:method "<init>" "(IIIII)V"
      (audio-source sample-rate-in-hz channel-config audio-format buffer-size-in-bytes) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (or (dex-if-lt sample-rate-in-hz 4000) (dex-if-gt sample-rate-in-hz 192000))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string ("I" sample-rate-in-hz) "Hz is not a supported sample rate."))))
    (when (dex-if-lez buffer-size-in-bytes)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Invalid audio buffer size " ("I" buffer-size-in-bytes)))))
    (java-set-field "audioSource" audio-source)
    (java-set-field "sampleRate" sample-rate-in-hz)
    (java-set-field "channelConfig" channel-config)
    (java-set-field "audioFormat" audio-format))
  (:method "getMinBufferSize" "(III)I" (sample-rate-in-hz channel-config audio-format) (:public :static)
    (java-return (java-sget "ERROR")))
  (:method "getState" "()I" () (:public) (java-return (java-sget "STATE_UNINITIALIZED")))
  (:method "getRecordingState" "()I" () (:public) (java-return (java-sget "RECORDSTATE_STOPPED")))
  (:get "getSampleRate" "sampleRate")
  (:get "getAudioSource" "audioSource")
  (:get "getAudioFormat" "audioFormat")
  (:get "getChannelConfiguration" "channelConfig")
  (:method "getAudioSessionId" "()I" () (:public) (java-return 0))
  (:method "startRecording" "()V" () (:public)
    (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                 (dex-const-string "startRecording() called on an uninitialized AudioRecord."))))
  (:method "stop" "()V" () (:public)
    (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                 (dex-const-string "stop() called on an uninitialized AudioRecord."))))
  (:method "release" "()V" () (:public))
  (:method "read" "([BII)I" (audio-data offset-in-bytes size-in-bytes) (:public)
    (java-return (java-sget "ERROR_INVALID_OPERATION")))
  (:method "read" "([SII)I" (audio-data offset-in-shorts size-in-shorts) (:public)
    (java-return (java-sget "ERROR_INVALID_OPERATION")))
  (:method "read" "(~ByteBuffer;I)I" (audio-buffer size-in-bytes) (:public)
    (java-return (java-sget "ERROR_INVALID_OPERATION")))
  (:method "read" "([BIII)I" (audio-data offset-in-bytes size-in-bytes read-mode) (:public)
    (java-return (java-sget "ERROR_INVALID_OPERATION")))
  (:method "read" "([SIII)I" (audio-data offset-in-shorts size-in-shorts read-mode) (:public)
    (java-return (java-sget "ERROR_INVALID_OPERATION")))
  (:method "read" "([FIII)I" (audio-data offset-in-floats size-in-floats read-mode) (:public)
    (java-return (java-sget "ERROR_INVALID_OPERATION")))
  (:method "read" "(~ByteBuffer;II)I" (audio-buffer size-in-bytes read-mode) (:public)
    (java-return (java-sget "ERROR_INVALID_OPERATION")))
  (:method "getFormat" "()~AudioFormat;" () (:public)
    (let ((b (dex-invoke-virtual
               (dex-invoke-virtual (java-new "~AudioFormat$Builder;" "()V") "~AudioFormat$Builder;"
                 "setEncoding" "(I)~AudioFormat$Builder;" (java-field "audioFormat")) "~AudioFormat$Builder;"
               "setSampleRate" "(I)~AudioFormat$Builder;" (java-field "sampleRate"))))
      (when (dex-if-nez (java-field "channelConfig"))
        (dex-invoke-virtual b "~AudioFormat$Builder;" "setChannelMask" "(I)~AudioFormat$Builder;"
          (java-field "channelConfig")))
      (java-return (dex-invoke-virtual b "~AudioFormat$Builder;" "build" "()~AudioFormat;"))))
  (:method "setPreferredDevice" "(~AudioDeviceInfo;)Z" (device-info) (:public)
    (java-return (b2i (dex-if-eqz device-info))))
  (:method "getPreferredDevice" "()~AudioDeviceInfo;" () (:public) (java-return 0))
  (:method "setPreferredMicrophoneDirection" "(I)Z" (direction) (:public) (java-return 0))
  (:method "setPreferredMicrophoneFieldDimension" "(F)Z" (zoom) (:public)
    (when (or
            (dex-if-ltz (dex-cmpg-float zoom (dex-int-to-float -1)))
            (dex-if-gtz (dex-cmpl-float zoom (dex-int-to-float 1))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Argument must fall between -1 & 1 (inclusive)"))))
    (java-return 0)))
(java-class "~AudioTrack;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("MODE_STATIC" 0) ("MODE_STREAM" 1) ("STATE_UNINITIALIZED" 0) ("STATE_INITIALIZED" 1)
    ("STATE_NO_STATIC_DATA" 2) ("PLAYSTATE_STOPPED" 1) ("PLAYSTATE_PAUSED" 2) ("PLAYSTATE_PLAYING" 3)
    ("SUCCESS" 0) ("ERROR" -1) ("ERROR_BAD_VALUE" -2) ("ERROR_INVALID_OPERATION" -3) ("ERROR_DEAD_OBJECT" -6)
    ("WRITE_BLOCKING" 0) ("WRITE_NON_BLOCKING" 1))
  (:field "NATIVE_RATE" "I" (:static :final) 48000)
  (:field "sessions" "~AtomicInteger;" (:private :static :final))
  (:fields "I" (:private :final) "streamType" "sampleRate" "channelConfig" "audioFormat" "mode" "frameSize"
    "bufferFrames" "sessionId")
  (:fields "I" (:private) "state" "playState")
  (:fields "J" (:private) "written" "headBase" "playStart")
  (:field "volume" "F" (:private))
  (:method "newSessionId" "()I" () (:static)
    (java-return (dex-invoke-virtual (java-sget "sessions") "~AtomicInteger;" "getAndIncrement" "()I")))
  (:method "channels" "(I)I" (config) (:private :static)
    (when (dex-if-eq config 2) (java-return 1))
    (when (dex-if-eq config 3) (java-return 2))
    (let ((n (dex-invoke-static "~Integer;" "bitCount" "(I)I" config))) (java-return (if (dex-if-gtz n) n 0))))
  (:method "bytesPerSample" "(I)I" (format) (:private :static)
    (java-return (block switch-1
                   (let ((%switch-2 format))
                     (tagbody
                       (dex-sparse-switch %switch-2 ((1 2) case-3) ((3) case-4) ((4) case-5) (:default case-6))
                       case-3
                       (return-from switch-1 2)
                       case-4
                       (return-from switch-1 1)
                       case-5
                       (return-from switch-1 4)
                       case-6
                       (return-from switch-1 0))))))
  (:method "<init>" "(IIIIII)V"
      (stream-type sample-rate-in-hz channel-config audio-format buffer-size-in-bytes mode)
      (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(IIIIIII)V" stream-type sample-rate-in-hz channel-config
      audio-format buffer-size-in-bytes mode 0))
  (:method "<init>" "(IIIIIII)V"
      (stream-type sample-rate-in-hz channel-config audio-format buffer-size-in-bytes mode session-id)
      (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "playState" (java-sget "PLAYSTATE_STOPPED"))
    (java-set-field "volume" (dex-const-float #x3F800000))
    (when (or (dex-if-lt sample-rate-in-hz 4000) (dex-if-gt sample-rate-in-hz 192000))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string ("I" sample-rate-in-hz) "Hz is not a supported sample rate."))))
    (let ((ch (java-static "channels" channel-config)))
      (let ((bps (java-static "bytesPerSample" audio-format)))
        (when (dex-if-eqz ch)
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                       (dex-const-string "Unsupported channel mask"))))
        (when (dex-if-eqz bps)
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                       (dex-const-string "Unsupported audio encoding."))))
        (when (and (dex-if-ne mode (java-sget "MODE_STATIC")) (dex-if-ne mode (java-sget "MODE_STREAM")))
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "Invalid mode."))))
        (when (or
                (dex-if-lez buffer-size-in-bytes)
                (dex-if-nez (dex-rem-int buffer-size-in-bytes (dex-mul-int ch bps))))
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                       (dex-const-string "Invalid audio buffer size."))))
        (java-set-field "streamType" stream-type)
        (java-set-field "sampleRate" sample-rate-in-hz)
        (java-set-field "channelConfig" channel-config)
        (java-set-field "audioFormat" audio-format)
        (java-set-field "mode" mode)
        (java-set-field "frameSize" (dex-mul-int ch bps))
        (java-set-field "bufferFrames" (dex-div-int buffer-size-in-bytes (java-field "frameSize")))
        (java-set-field "sessionId" (if (dex-if-nez session-id) session-id (java-static "newSessionId")))
        (java-set-field "state" (if (dex-if-eq mode (java-sget "MODE_STATIC"))
                                  (java-sget "STATE_NO_STATIC_DATA")
                                  (java-sget "STATE_INITIALIZED"))))))
  (:method "getMinBufferSize" "(III)I" (sample-rate-in-hz channel-config audio-format) (:public :static)
    (let ((ch (java-static "channels" channel-config)))
      (let ((bps (java-static "bytesPerSample" audio-format)))
        (when (or
                (or (or (dex-if-eqz ch) (dex-if-eqz bps)) (dex-if-lt sample-rate-in-hz 4000))
                (dex-if-gt sample-rate-in-hz 192000))
          (java-return (java-sget "ERROR_BAD_VALUE")))
        (java-return (dex-mul-int (dex-mul-int (dex-div-int sample-rate-in-hz 50) ch) bps)))))
  (:method "getMinVolume" "()F" () (:public :static) (java-return (dex-const-float #x0)))
  (:method "getMaxVolume" "()F" () (:public :static) (java-return (dex-const-float #x3F800000)))
  (:method "getNativeOutputSampleRate" "(I)I" (stream-type) (:public :static)
    (java-return (java-sget "NATIVE_RATE")))
  (:get "getState" "state")
  (:get "getStreamType" "streamType")
  (:get "getSampleRate" "sampleRate")
  (:get "getPlaybackRate" "sampleRate")
  (:get "getAudioFormat" "audioFormat")
  (:get "getChannelConfiguration" "channelConfig")
  (:method "getChannelCount" "()I" () (:public)
    (java-return (dex-div-int (java-field "frameSize")
                   (java-static "bytesPerSample" (java-field "audioFormat")))))
  (:get "getAudioSessionId" "sessionId")
  (:get "getBufferSizeInFrames" "bufferFrames")
  (:get "getBufferCapacityInFrames" "bufferFrames")
  (:get "getPlayState" "playState" (:public :synchronized))
  (:method "head" "()J" () (:private)
    (when (dex-if-ne (java-field "playState") (java-sget "PLAYSTATE_PLAYING"))
      (java-return (java-field "headBase")))
    (let ((played (dex-div-long
                    (dex-mul-long
                      (dex-sub-long (dex-invoke-static "~SystemClock;" "elapsedRealtimeNanos" "()J")
                        (java-field "playStart")) (dex-int-to-long (java-field "sampleRate"))) 1000000000)))
      (java-return (dex-invoke-static "~Math;" "min" "(JJ)J" (java-field "written")
                     (dex-add-long (java-field "headBase") played)))))
  (:method "getPlaybackHeadPosition" "()I" () (:public :synchronized)
    (java-return (dex-long-to-int (java-self "head" this))))
  (:method "check" "()V" () (:private)
    (when (dex-if-eq (java-field "state") (java-sget "STATE_UNINITIALIZED"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "play() called on uninitialized AudioTrack.")))))
  (:method "play" "()V" () (:public :synchronized)
    (java-self "check" this)
    (when (dex-if-eq (java-field "playState") (java-sget "PLAYSTATE_PLAYING")) (java-return))
    (java-set-field "playState" (java-sget "PLAYSTATE_PLAYING"))
    (java-set-field "playStart" (dex-invoke-static "~SystemClock;" "elapsedRealtimeNanos" "()J"))
    (dex-invoke-virtual this :self "notifyAll" "()V"))
  (:method "pause" "()V" () (:public :synchronized)
    (java-self "check" this)
    (java-set-field "headBase" (java-self "head" this))
    (java-set-field "playState" (java-sget "PLAYSTATE_PAUSED")))
  (:method "stop" "()V" () (:public :synchronized)
    (java-self "check" this)
    (java-set-field "headBase"
      (if (dex-if-eq (java-field "mode") (java-sget "MODE_STREAM"))
        (java-self "head" this)
        (dex-int-to-long 0)))
    (when (dex-if-eq (java-field "mode") (java-sget "MODE_STREAM"))
      (java-set-field "written" (java-field "headBase")))
    (java-set-field "playState" (java-sget "PLAYSTATE_STOPPED"))
    (dex-invoke-virtual this :self "notifyAll" "()V"))
  (:method "flush" "()V" () (:public :synchronized)
    (when (and
            (dex-if-eq (java-field "mode") (java-sget "MODE_STREAM"))
            (dex-if-ne (java-field "playState") (java-sget "PLAYSTATE_PLAYING")))
      (java-set-field "written" (java-field "headBase"))))
  (:method "release" "()V" () (:public)
    (let ((%monitor-1 this))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (progn
          (when (and
                  (dex-if-ne (java-field "state") (java-sget "STATE_UNINITIALIZED"))
                  (dex-if-ne (java-field "playState") (java-sget "PLAYSTATE_STOPPED")))
            (java-self "stop" this))
          (java-set-field "state" (java-sget "STATE_UNINITIALIZED"))
          (dex-invoke-virtual this :self "notifyAll" "()V"))
        (dex-monitor-exit %monitor-1))))
  (:method "setVolume" "(F)I" (gain) (:public)
    (java-set-field "volume" (dex-invoke-static "~Math;" "max" "(FF)F" (dex-const-float #x0)
                               (dex-invoke-static "~Math;" "min" "(FF)F" gain (dex-const-float #x3F800000))))
    (java-return (java-sget "SUCCESS")))
  (:method "setStereoVolume" "(FF)I" (left-gain right-gain) (:public)
    (java-return (java-self "setVolume" this (dex-invoke-static "~Math;" "max" "(FF)F" left-gain right-gain))))
  (:method "take" "(IZ)I" (size-in-bytes blocking) (:private)
    (when (dex-if-eq (java-field "state") (java-sget "STATE_UNINITIALIZED"))
      (java-return (java-sget "ERROR_INVALID_OPERATION")))
    (when (dex-if-ltz size-in-bytes) (java-return (java-sget "ERROR_BAD_VALUE")))
    (let ((frames (dex-int-to-long (dex-div-int size-in-bytes (java-field "frameSize")))))
      (let ((%monitor-1 this))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (progn
            (when (dex-if-eq (java-field "mode") (java-sget "MODE_STATIC"))
              (progn
                (java-set-field "written" (dex-add-long (java-field "written") frames))
                (java-set-field "state" (java-sget "STATE_INITIALIZED"))
                (java-return (dex-long-to-int (dex-mul-long frames (dex-int-to-long (java-field "frameSize")))))))
            (let ((done (dex-int-to-long 0)))
              (java-loop ((and
                            (dex-if-ltz (dex-cmp-long done frames))
                            (dex-if-ne (java-field "state") (java-sget "STATE_UNINITIALIZED"))))
                (let ((room (dex-sub-long (dex-int-to-long (java-field "bufferFrames"))
                              (dex-sub-long (java-field "written") (java-self "head" this)))))
                  (when (dex-if-gtz (dex-cmp-long room (dex-int-to-long 0)))
                    (let ((n (dex-invoke-static "~Math;" "min" "(JJ)J" room (dex-sub-long frames done))))
                      (java-set-field "written" (dex-add-long (java-field "written") n))
                      (setq done (dex-add-long done n))
                      (return-from continue)))
                  (when (or
                          (not (dex-if-nez blocking))
                          (dex-if-ne (java-field "playState") (java-sget "PLAYSTATE_PLAYING")))
                    (return-from break))
                  (let ((wait-ms (dex-invoke-static "~Math;" "max" "(JJ)J" (dex-int-to-long 1)
                                   (dex-div-long
                                     (dex-mul-long
                                       (dex-sub-long
                                         (dex-sub-long (java-field "written") (java-self "head" this))
                                         (dex-int-to-long (dex-div-int (java-field "bufferFrames") 2)))
                                       (dex-int-to-long 1000)) (dex-int-to-long (java-field "sampleRate"))))))
                    (dex-try
                      (dex-invoke-virtual this :self "wait" "(J)V" wait-ms)
                      (:catch ("Ljava/lang/InterruptedException;") e (return-from break))))))
              (java-return (dex-long-to-int (dex-mul-long done (dex-int-to-long (java-field "frameSize")))))))
          (dex-monitor-exit %monitor-1)))))
  (:method "write" "([BII)I" (audio-data offset-in-bytes size-in-bytes) (:public)
    (when (or
            (or (or (dex-if-eqz audio-data) (dex-if-ltz offset-in-bytes)) (dex-if-ltz size-in-bytes))
            (dex-if-gt (dex-add-int offset-in-bytes size-in-bytes) (dex-array-length audio-data)))
      (java-return (java-sget "ERROR_BAD_VALUE")))
    (java-return (java-self "take" this size-in-bytes 1)))
  (:method "write" "([BIII)I" (audio-data offset-in-bytes size-in-bytes write-mode) (:public)
    (when (or
            (or (or (dex-if-eqz audio-data) (dex-if-ltz offset-in-bytes)) (dex-if-ltz size-in-bytes))
            (dex-if-gt (dex-add-int offset-in-bytes size-in-bytes) (dex-array-length audio-data)))
      (java-return (java-sget "ERROR_BAD_VALUE")))
    (java-return (java-self "take" this size-in-bytes
                   (b2i (dex-if-eq write-mode (java-sget "WRITE_BLOCKING"))))))
  (:method "write" "([SII)I" (audio-data offset-in-shorts size-in-shorts) (:public)
    (when (or
            (or (or (dex-if-eqz audio-data) (dex-if-ltz offset-in-shorts)) (dex-if-ltz size-in-shorts))
            (dex-if-gt (dex-add-int offset-in-shorts size-in-shorts) (dex-array-length audio-data)))
      (java-return (java-sget "ERROR_BAD_VALUE")))
    (let ((r (java-self "take" this (dex-mul-int size-in-shorts 2) 1)))
      (java-return (if (dex-if-gtz r) (dex-div-int r 2) r))))
  (:method "write" "([FIII)I" (audio-data offset-in-floats size-in-floats write-mode) (:public)
    (when (or
            (or (or (dex-if-eqz audio-data) (dex-if-ltz offset-in-floats)) (dex-if-ltz size-in-floats))
            (dex-if-gt (dex-add-int offset-in-floats size-in-floats) (dex-array-length audio-data)))
      (java-return (java-sget "ERROR_BAD_VALUE")))
    (let ((r (java-self "take" this (dex-mul-int size-in-floats 4)
               (b2i (dex-if-eq write-mode (java-sget "WRITE_BLOCKING"))))))
      (java-return (if (dex-if-gtz r) (dex-div-int r 4) r))))
  (:method "write" "(~ByteBuffer;II)I" (audio-data size-in-bytes write-mode) (:public)
    (when (or
            (or (dex-if-eqz audio-data) (dex-if-ltz size-in-bytes))
            (dex-if-gt size-in-bytes (dex-invoke-virtual audio-data "~ByteBuffer;" "remaining" "()I")))
      (java-return (java-sget "ERROR_BAD_VALUE")))
    (let ((r (java-self "take" this size-in-bytes (b2i (dex-if-eq write-mode (java-sget "WRITE_BLOCKING"))))))
      (when (dex-if-gtz r)
        (dex-invoke-virtual audio-data "~ByteBuffer;" "position" "(I)~ByteBuffer;"
          (dex-add-int (dex-invoke-virtual audio-data "~ByteBuffer;" "position" "()I") r)))
      (java-return r)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "sessions" (java-new "~AtomicInteger;" "(I)V" 1))))
(java-class "Landroid/media/ExifInterface;"
  (:super "~Object;" :access (:public) :source t)
  (:field "TAG_ORIENTATION" "~String;" (:public :static :final) (dex-const-string "Orientation"))
  (:field "TAG_IMAGE_WIDTH" "~String;" (:public :static :final) (dex-const-string "ImageWidth"))
  (:field "TAG_IMAGE_LENGTH" "~String;" (:public :static :final) (dex-const-string "ImageLength"))
  (:field "TAG_MAKE" "~String;" (:public :static :final) (dex-const-string "Make"))
  (:field "TAG_MODEL" "~String;" (:public :static :final) (dex-const-string "Model"))
  (:field "TAG_DATETIME" "~String;" (:public :static :final) (dex-const-string "DateTime"))
  (:field "TAG_DATETIME_ORIGINAL" "~String;" (:public :static :final) (dex-const-string "DateTimeOriginal"))
  (:field "TAG_PIXEL_X_DIMENSION" "~String;" (:public :static :final) (dex-const-string "PixelXDimension"))
  (:field "TAG_PIXEL_Y_DIMENSION" "~String;" (:public :static :final) (dex-const-string "PixelYDimension"))
  (:field "TAG_SOFTWARE" "~String;" (:public :static :final) (dex-const-string "Software"))
  (:field "TAG_FLASH" "~String;" (:public :static :final) (dex-const-string "Flash"))
  (:field "TAG_WHITE_BALANCE" "~String;" (:public :static :final) (dex-const-string "WhiteBalance"))
  (:consts ("ORIENTATION_UNDEFINED" 0) ("ORIENTATION_NORMAL" 1) ("ORIENTATION_FLIP_HORIZONTAL" 2)
    ("ORIENTATION_ROTATE_180" 3) ("ORIENTATION_FLIP_VERTICAL" 4) ("ORIENTATION_TRANSPOSE" 5)
    ("ORIENTATION_ROTATE_90" 6) ("ORIENTATION_TRANSVERSE" 7) ("ORIENTATION_ROTATE_270" 8))
  (:field "NAMES" "~HashMap;" (:private :static :final))
  (:field "attributes" "~HashMap;" (:private :final))
  (:method "<init>" "(~String;)V" (filename) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "attributes" (java-new "~HashMap;" "()V"))
    (when (dex-if-eqz filename)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "filename cannot be null"))))
    (dex-try-with ((in (java-new "~FileInputStream;" "(~String;)V" filename))) (java-self "load" this in)))
  (:method "<init>" "(~File;)V" (file) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "attributes" (java-new "~HashMap;" "()V"))
    (when (dex-if-eqz file)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "file cannot be null"))))
    (dex-try-with ((in (java-new "~FileInputStream;" "(~File;)V" file))) (java-self "load" this in)))
  (:method "<init>" "(~FileDescriptor;)V" (file-descriptor) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "attributes" (java-new "~HashMap;" "()V"))
    (java-self "load" this (java-new "~FileInputStream;" "(~FileDescriptor;)V" file-descriptor)))
  (:method "<init>" "(~InputStream;)V" (input-stream) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "attributes" (java-new "~HashMap;" "()V"))
    (when (dex-if-eqz input-stream)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                   (dex-const-string "inputStream cannot be null"))))
    (java-self "load" this input-stream))
  (:method "getAttribute" "(~String;)~String;" (tag) (:public)
    (java-return (dex-check-cast "~String;"
                   (dex-invoke-virtual (java-field "attributes") "~HashMap;" "get" "(~Object;)~Object;" tag))))
  (:method "hasAttribute" "(~String;)Z" (tag) (:public)
    (java-return (dex-invoke-virtual (java-field "attributes") "~HashMap;" "containsKey" "(~Object;)Z" tag)))
  (:method "getAttributeInt" "(~String;I)I" (tag default-value) (:public)
    (let ((v (dex-check-cast "~String;"
               (dex-invoke-virtual (java-field "attributes") "~HashMap;" "get" "(~Object;)~Object;" tag))))
      (when (dex-if-eqz v) (java-return default-value))
      (dex-try
        (java-return (dex-invoke-static "~Integer;" "parseInt" "(~String;)I" v))
        (:catch ("Ljava/lang/NumberFormatException;") e (java-return default-value)))))
  (:method "getAttributeDouble" "(~String;D)D" (tag default-value) (:public)
    (let ((v (dex-check-cast "~String;"
               (dex-invoke-virtual (java-field "attributes") "~HashMap;" "get" "(~Object;)~Object;" tag))))
      (when (dex-if-eqz v) (java-return default-value))
      (dex-try
        (java-return (dex-invoke-static "~Double;" "parseDouble" "(~String;)D" v))
        (:catch ("Ljava/lang/NumberFormatException;") e (java-return default-value)))))
  (:method "load" "(~InputStream;)V" (in) (:private)
    (let ((head (dex-invoke-virtual in "~InputStream;" "readNBytes" "(I)[B" 2)))
      (when (or
              (or
                (dex-if-lt (dex-array-length head) 2)
                (dex-if-ne (dex-and-int (dex-aget-byte head 0) 255) 255))
              (dex-if-ne (dex-and-int (dex-aget-byte head 1) 255) 216))
        (java-return))
      (java-loop (t)
        (let ((marker (dex-invoke-virtual in "~InputStream;" "read" "()I")))
          (when (dex-if-ne marker 255) (java-return))
          (let ((type (dex-invoke-virtual in "~InputStream;" "read" "()I")))
            (when (or (or (dex-if-eq type 217) (dex-if-eq type 218)) (dex-if-ltz type)) (java-return))
            (let ((len-bytes (dex-invoke-virtual in "~InputStream;" "readNBytes" "(I)[B" 2)))
              (when (dex-if-lt (dex-array-length len-bytes) 2) (java-return))
              (let ((len (dex-sub-int
                           (dex-or-int (dex-shl-int (dex-and-int (dex-aget-byte len-bytes 0) 255) 8)
                             (dex-and-int (dex-aget-byte len-bytes 1) 255)) 2)))
                (when (dex-if-ltz len) (java-return))
                (let ((segment (dex-invoke-virtual in "~InputStream;" "readNBytes" "(I)[B" len)))
                  (when (dex-if-lt (dex-array-length segment) len) (java-return))
                  (when (and
                          (and
                            (and
                              (and
                                (and (dex-if-eq type 225) (dex-if-gt len 14))
                                (dex-if-eq (dex-aget-byte segment 0) 69))
                              (dex-if-eq (dex-aget-byte segment 1) 120))
                            (dex-if-eq (dex-aget-byte segment 2) 105))
                          (dex-if-eq (dex-aget-byte segment 3) 102))
                    (progn
                      (java-self "parseTiff" this
                        (dex-invoke-virtual
                          (dex-invoke-static "~ByteBuffer;" "wrap" "([BII)~ByteBuffer;" segment 6
                            (dex-sub-int len 6)) "~ByteBuffer;" "slice" "()~ByteBuffer;"))
                      (java-return)))))))))))
  (:method "parseTiff" "(~ByteBuffer;)V" (b) (:private)
    (when (dex-if-lt (dex-invoke-virtual b "~ByteBuffer;" "remaining" "()I") 8) (java-return))
    (dex-invoke-virtual b "~ByteBuffer;" "order" "(~ByteOrder;)~ByteBuffer;"
      (if (dex-if-eq (dex-invoke-virtual b "~ByteBuffer;" "get" "(I)B" 0) 73)
        (dex-sget-object "~ByteOrder;" "LITTLE_ENDIAN" "~ByteOrder;")
        (dex-sget-object "~ByteOrder;" "BIG_ENDIAN" "~ByteOrder;")))
    (let ((exif-ifd (java-self "parseIfd" this b (dex-invoke-virtual b "~ByteBuffer;" "getInt" "(I)I" 4))))
      (when (dex-if-gtz exif-ifd) (java-self "parseIfd" this b exif-ifd))))
  (:method "parseIfd" "(~ByteBuffer;I)I" (b offset) (:private)
    (when (or
            (dex-if-ltz offset)
            (dex-if-gt (dex-add-int offset 2) (dex-invoke-virtual b "~ByteBuffer;" "limit" "()I")))
      (java-return 0))
    (let ((count (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "getShort" "(I)S" offset) 65535)))
      (let ((exif 0))
        (let* ((i 0))
          (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
            (let ((e (dex-add-int (dex-add-int offset 2) (dex-mul-int 12 i))))
              (when (dex-if-gt (dex-add-int e 12) (dex-invoke-virtual b "~ByteBuffer;" "limit" "()I"))
                (return-from break))
              (let ((tag (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "getShort" "(I)S" e) 65535)))
                (let ((format (dex-and-int
                                (dex-invoke-virtual b "~ByteBuffer;" "getShort" "(I)S" (dex-add-int e 2))
                                65535)))
                  (let ((n (dex-invoke-virtual b "~ByteBuffer;" "getInt" "(I)I" (dex-add-int e 4))))
                    (when (dex-if-eq tag 34665)
                      (progn
                        (setq exif (dex-invoke-virtual b "~ByteBuffer;" "getInt" "(I)I" (dex-add-int e 8)))
                        (return-from continue)))
                    (let ((name (dex-check-cast "~String;"
                                  (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "get"
                                    "(~Object;)~Object;" (dex-invoke-static "~Integer;" "valueOf"
                                                           "(I)~Integer;" tag)))))
                      (when (or (dex-if-eqz name) (dex-if-lez n)) (return-from continue))
                      (block break-3
                        (let ((%switch-4 format))
                          (tagbody
                            (dex-sparse-switch %switch-4 ((3) case-5) ((4) case-6) ((2) case-7)
                              (:default case-11))
                            case-5
                            (dex-check-cast "~String;"
                              (dex-invoke-virtual (java-field "attributes") "~HashMap;" "put"
                                "(~Object;~Object;)~Object;" name
                                (dex-invoke-static "~Integer;" "toString" "(I)~String;"
                                  (dex-and-int
                                    (dex-invoke-virtual b "~ByteBuffer;" "getShort" "(I)S" (dex-add-int e 8))
                                    65535))))
                            (return-from break-3)
                            case-6
                            (dex-check-cast "~String;"
                              (dex-invoke-virtual (java-field "attributes") "~HashMap;" "put"
                                "(~Object;~Object;)~Object;" name
                                (dex-invoke-static "~Long;" "toString" "(J)~String;"
                                  (dex-and-long
                                    (dex-int-to-long (dex-invoke-virtual b "~ByteBuffer;" "getInt" "(I)I"
                                                       (dex-add-int e 8))) 4294967295))))
                            (return-from break-3)
                            case-7
                            (let ((at (if (dex-if-le n 4)
                                        (dex-add-int e 8)
                                        (dex-invoke-virtual b "~ByteBuffer;" "getInt" "(I)I" (dex-add-int e 8)))))
                              (when (or
                                      (dex-if-ltz at)
                                      (dex-if-gt (dex-add-int at n)
                                        (dex-invoke-virtual b "~ByteBuffer;" "limit" "()I")))
                                (return-from break-3))
                              (let ((s (java-new "~StringBuilder;" "()V")))
                                (let* ((k 0))
                                  (java-loop ((and
                                                (dex-if-lt k n)
                                                (dex-if-nez (dex-invoke-virtual b "~ByteBuffer;" "get" "(I)B"
                                                              (dex-add-int at k))))
                                              (setq k (dex-add-int k 1)))
                                    (dex-invoke-virtual s "~StringBuilder;" "append" "(C)~StringBuilder;"
                                      (dex-int-to-char (dex-and-int
                                                         (dex-invoke-virtual b "~ByteBuffer;" "get" "(I)B"
                                                           (dex-add-int at k)) 255)))))
                                (dex-check-cast "~String;"
                                  (dex-invoke-virtual (java-field "attributes") "~HashMap;" "put"
                                    "(~Object;~Object;)~Object;" name
                                    (dex-invoke-virtual s "~StringBuilder;" "toString" "()~String;")))))
                            (return-from break-3)
                            case-11
                            (return-from break-3)))))))))))
        (java-return exif))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "NAMES" (java-new "~HashMap;" "()V"))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 256) (java-sget "TAG_IMAGE_WIDTH")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 257) (java-sget "TAG_IMAGE_LENGTH")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 271) (java-sget "TAG_MAKE")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 272) (java-sget "TAG_MODEL")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 274) (java-sget "TAG_ORIENTATION")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 305) (java-sget "TAG_SOFTWARE")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 306) (java-sget "TAG_DATETIME")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 36867) (java-sget "TAG_DATETIME_ORIGINAL")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 37385) (java-sget "TAG_FLASH")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 40962) (java-sget "TAG_PIXEL_X_DIMENSION")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 40963) (java-sget "TAG_PIXEL_Y_DIMENSION")))
    (dex-check-cast "~String;"
      (dex-invoke-virtual (java-sget "NAMES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 41987) (java-sget "TAG_WHITE_BALANCE")))))
(java-class "~Image;"
  (:super "~Object;" :interfaces ("~AutoCloseable;") :access (:public :abstract) :source t)
  (:super-init "()V" () (:protected :constructor))
  (:method "getFormat" "()I" () (:public :abstract))
  (:method "getWidth" "()I" () (:public :abstract))
  (:method "getHeight" "()I" () (:public :abstract))
  (:method "getTimestamp" "()J" () (:public :abstract))
  (:method "setTimestamp" "(J)V" (timestamp) (:public))
  (:method "getCropRect" "()~Rect;" () (:public)
    (java-return (java-new "~Rect;" "(IIII)V" 0 0 (java-self "getWidth" this) (java-self "getHeight" this))))
  (:method "setCropRect" "(~Rect;)V" (crop-rect) (:public))
  (:method "getPlanes" "()[~Image$Plane;" () (:public :abstract))
  (:method "close" "()V" () (:public :abstract)))
(java-class "~Image$Plane;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~Image;")
  (:super-init "()V" () (:protected :constructor))
  (:method "getRowStride" "()I" () (:public :abstract))
  (:method "getPixelStride" "()I" () (:public :abstract))
  (:method "getBuffer" "()~ByteBuffer;" () (:public :abstract)))
(java-class "~MediaCodec;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("BUFFER_FLAG_KEY_FRAME" 1) ("BUFFER_FLAG_CODEC_CONFIG" 2) ("BUFFER_FLAG_END_OF_STREAM" 4)
    ("BUFFER_FLAG_PARTIAL_FRAME" 8) ("CONFIGURE_FLAG_ENCODE" 1) ("INFO_TRY_AGAIN_LATER" -1)
    ("INFO_OUTPUT_FORMAT_CHANGED" -2) ("INFO_OUTPUT_BUFFERS_CHANGED" -3) ("CRYPTO_MODE_UNENCRYPTED" 0)
    ("CRYPTO_MODE_AES_CTR" 1) ("CRYPTO_MODE_AES_CBC" 2))
  (:super-init "()V" () (:private :constructor))
  (:method "createDecoderByType" "(~String;)~MediaCodec;" (type) (:public :static)
    (when (dex-if-eqz type)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "type"))))
    (dex-throw (java-new "~IOException;" "(~String;)V" (java-string "snx: no decoder for " ("~String;" type)))))
  (:method "createEncoderByType" "(~String;)~MediaCodec;" (type) (:public :static)
    (when (dex-if-eqz type)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "type"))))
    (dex-throw (java-new "~IOException;" "(~String;)V" (java-string "snx: no encoder for " ("~String;" type)))))
  (:method "createByCodecName" "(~String;)~MediaCodec;" (name) (:public :static)
    (when (dex-if-eqz name)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "name"))))
    (dex-throw (java-new "~IOException;" "(~String;)V" (java-string "snx: no codec " ("~String;" name)))))
  (:method "configure" "(~MediaFormat;~Surface;~MediaCrypto;I)V" (format surface crypto flags) (:public))
  (:method "start" "()V" () (:public))
  (:method "stop" "()V" () (:public))
  (:method "flush" "()V" () (:public))
  (:method "release" "()V" () (:public))
  (:method "reset" "()V" () (:public))
  (:method "dequeueInputBuffer" "(J)I" (timeout-us) (:public)
    (java-return (java-sget "INFO_TRY_AGAIN_LATER")))
  (:method "dequeueOutputBuffer" "(~MediaCodec$BufferInfo;J)I" (info timeout-us) (:public)
    (java-return (java-sget "INFO_TRY_AGAIN_LATER")))
  (:method "queueInputBuffer" "(IIIJI)V" (index offset size presentation-time-us flags) (:public))
  (:method "releaseOutputBuffer" "(IZ)V" (index render) (:public))
  (:method "getInputBuffer" "(I)~ByteBuffer;" (index) (:public) (java-return 0))
  (:method "getOutputBuffer" "(I)~ByteBuffer;" (index) (:public) (java-return 0))
  (:method "getInputBuffers" "()[~ByteBuffer;" () (:public) (java-return (dex-new-array "[~ByteBuffer;" 0)))
  (:method "getOutputBuffers" "()[~ByteBuffer;" () (:public) (java-return (dex-new-array "[~ByteBuffer;" 0)))
  (:method "getOutputFormat" "()~MediaFormat;" () (:public) (java-return (java-new "~MediaFormat;" "()V"))))
(java-class "~MediaCodec$BufferInfo;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~MediaCodec;")
  (:fields "I" (:public) "offset" "size" "flags")
  (:field "presentationTimeUs" "J" (:public))
  (:super-init "()V" ())
  (:method "set" "(IIJI)V" (new-offset new-size new-time-us new-flags) (:public)
    (java-set-field "offset" new-offset)
    (java-set-field "size" new-size)
    (java-set-field "presentationTimeUs" new-time-us)
    (java-set-field "flags" new-flags)))
(java-class "~MediaCodec$CryptoInfo;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~MediaCodec;")
  (:fields "I" (:public) "numSubSamples" "mode")
  (:fields "[I" (:public) "numBytesOfClearData" "numBytesOfEncryptedData")
  (:fields "[B" (:public) "key" "iv")
  (:field "pattern" "~MediaCodec$CryptoInfo$Pattern;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "pattern" (java-new "~MediaCodec$CryptoInfo$Pattern;" "(II)V" 0 0)))
  (:method "set" "(I[I[I[B[BI)V"
      (new-num-sub-samples new-num-bytes-of-clear-data new-num-bytes-of-encrypted-data new-key new-iv new-mode)
      (:public)
    (java-set-field "numSubSamples" new-num-sub-samples)
    (java-set-field "numBytesOfClearData" new-num-bytes-of-clear-data)
    (java-set-field "numBytesOfEncryptedData" new-num-bytes-of-encrypted-data)
    (java-set-field "key" new-key)
    (java-set-field "iv" new-iv)
    (java-set-field "mode" new-mode)
    (java-set-field "pattern" (java-new "~MediaCodec$CryptoInfo$Pattern;" "(II)V" 0 0)))
  (:method "setPattern" "(~MediaCodec$CryptoInfo$Pattern;)V" (new-pattern) (:public)
    (java-set-field "pattern"
      (if (dex-if-nez new-pattern) new-pattern (java-new "~MediaCodec$CryptoInfo$Pattern;" "(II)V" 0 0))))
  (:method "getPattern" "()~MediaCodec$CryptoInfo$Pattern;" () (:public)
    (java-return (java-new "~MediaCodec$CryptoInfo$Pattern;" "(II)V"
                   (dex-invoke-virtual (java-field "pattern") "~MediaCodec$CryptoInfo$Pattern;"
                     "getEncryptBlocks" "()I")
                   (dex-invoke-virtual (java-field "pattern") "~MediaCodec$CryptoInfo$Pattern;"
                     "getSkipBlocks" "()I")))))
(java-class "~MediaCodec$CryptoInfo$Pattern;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~MediaCodec$CryptoInfo;")
  (:fields "I" (:private) "encrypt" "skip")
  (:method "<init>" "(II)V" (blocks-to-encrypt blocks-to-skip) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-self "set" this blocks-to-encrypt blocks-to-skip))
  (:method "set" "(II)V" (blocks-to-encrypt blocks-to-skip) (:public)
    (java-set-field "encrypt" blocks-to-encrypt)
    (java-set-field "skip" blocks-to-skip))
  (:get "getSkipBlocks" "skip")
  (:get "getEncryptBlocks" "encrypt"))
(java-class "~MediaCrypto;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor))
  (:method "isCryptoSchemeSupported" "(~UUID;)Z" (uuid) (:public :static) (java-return 0))
  (:method "requiresSecureDecoderComponent" "(~String;)Z" (mime) (:public) (java-return 0))
  (:method "setMediaDrmSession" "([B)V" (session-id) (:public))
  (:method "release" "()V" () (:public)))
(java-class "~MediaDescription;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public) :source t)
  (:field "BT_FOLDER_TYPE_MIXED" "J" (:public :static :final) 0)
  (:field "BT_FOLDER_TYPE_TITLES" "J" (:public :static :final) 1)
  (:field "BT_FOLDER_TYPE_ALBUMS" "J" (:public :static :final) 2)
  (:field "BT_FOLDER_TYPE_ARTISTS" "J" (:public :static :final) 3)
  (:field "BT_FOLDER_TYPE_GENRES" "J" (:public :static :final) 4)
  (:field "BT_FOLDER_TYPE_PLAYLISTS" "J" (:public :static :final) 5)
  (:field "BT_FOLDER_TYPE_YEARS" "J" (:public :static :final) 6)
  (:field "EXTRA_BT_FOLDER_TYPE" "~String;" (:public :static :final)
    (dex-const-string "android.media.extra.BT_FOLDER_TYPE"))
  (:field "mediaId" "~String;" (:private :final))
  (:fields "~CharSequence;" (:private :final) "title" "subtitle" "description")
  (:field "icon" "~Bitmap;" (:private :final))
  (:fields "~Uri;" (:private :final) "iconUri" "mediaUri")
  (:field "extras" "~Bundle;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~String;~CharSequence;~CharSequence;~CharSequence;~Bitmap;~Uri;~Bundle;~Uri;)V"
      (media-id title subtitle description icon icon-uri extras media-uri) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mediaId" media-id)
    (java-set-field "title" title)
    (java-set-field "subtitle" subtitle)
    (java-set-field "description" description)
    (java-set-field "icon" icon)
    (java-set-field "iconUri" icon-uri)
    (java-set-field "extras" extras)
    (java-set-field "mediaUri" media-uri))
  (:get "getMediaId" "mediaId")
  (:get "getTitle" "title")
  (:get "getSubtitle" "subtitle")
  (:get "getDescription" "description")
  (:get "getIconBitmap" "icon")
  (:get "getIconUri" "iconUri")
  (:get "getExtras" "extras")
  (:get "getMediaUri" "mediaUri")
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string ("~CharSequence;" (java-field "title")) ", "
                   ("~CharSequence;" (java-field "subtitle")) ", "
                   ("~CharSequence;" (java-field "description")))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeString" "(~String;)V" (java-field "mediaId"))
    (dex-invoke-virtual dest "~Parcel;" "writeCharSequence" "(~CharSequence;)V" (java-field "title"))
    (dex-invoke-virtual dest "~Parcel;" "writeCharSequence" "(~CharSequence;)V" (java-field "subtitle"))
    (dex-invoke-virtual dest "~Parcel;" "writeCharSequence" "(~CharSequence;)V" (java-field "description"))
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" (java-field "icon"))
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" (java-field "iconUri"))
    (dex-invoke-virtual dest "~Parcel;" "writeBundle" "(~Bundle;)V" (java-field "extras"))
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" (java-field "mediaUri")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~MediaDescription$1;" "()V"))))
(java-class "~MediaDescription$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~MediaDescription;" (in) (:public)
    (java-return (java-new "~MediaDescription;"
                   "(~String;~CharSequence;~CharSequence;~CharSequence;~Bitmap;~Uri;~Bundle;~Uri;)V"
                   (dex-invoke-virtual in "~Parcel;" "readString" "()~String;")
                   (dex-invoke-virtual in "~Parcel;" "readCharSequence" "()~CharSequence;")
                   (dex-invoke-virtual in "~Parcel;" "readCharSequence" "()~CharSequence;")
                   (dex-invoke-virtual in "~Parcel;" "readCharSequence" "()~CharSequence;")
                   (dex-check-cast "~Bitmap;"
                     (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))
                   (dex-check-cast "~Uri;" (dex-invoke-virtual in "~Parcel;" "readValue"
                                             "(~ClassLoader;)~Object;" 0))
                   (dex-invoke-virtual in "~Parcel;" "readBundle" "()~Bundle;")
                   (dex-check-cast "~Uri;" (dex-invoke-virtual in "~Parcel;" "readValue"
                                             "(~ClassLoader;)~Object;" 0)))))
  (:method "newArray" "(I)[~MediaDescription;" (size) (:public)
    (java-return (dex-new-array "[~MediaDescription;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~MediaDescription;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~MediaDescription;"))
(java-class "~MediaDescription$Builder;"
  (:super "~Object;" :access (:public :static) :source t :outer "~MediaDescription;")
  (:field "mediaId" "~String;" (:private))
  (:fields "~CharSequence;" (:private) "title" "subtitle" "description")
  (:field "icon" "~Bitmap;" (:private))
  (:fields "~Uri;" (:private) "iconUri" "mediaUri")
  (:field "extras" "~Bundle;" (:private))
  (:super-init "()V" ())
  (:method "setMediaId" "(~String;)~MediaDescription$Builder;" (media-id) (:public)
    (java-set-field "mediaId" media-id)
    (java-return this))
  (:method "setTitle" "(~CharSequence;)~MediaDescription$Builder;" (title) (:public)
    (java-set-field "title" title)
    (java-return this))
  (:method "setSubtitle" "(~CharSequence;)~MediaDescription$Builder;" (subtitle) (:public)
    (java-set-field "subtitle" subtitle)
    (java-return this))
  (:method "setDescription" "(~CharSequence;)~MediaDescription$Builder;" (description) (:public)
    (java-set-field "description" description)
    (java-return this))
  (:method "setIconBitmap" "(~Bitmap;)~MediaDescription$Builder;" (icon) (:public)
    (java-set-field "icon" icon)
    (java-return this))
  (:method "setIconUri" "(~Uri;)~MediaDescription$Builder;" (icon-uri) (:public)
    (java-set-field "iconUri" icon-uri)
    (java-return this))
  (:method "setExtras" "(~Bundle;)~MediaDescription$Builder;" (extras) (:public)
    (java-set-field "extras" extras)
    (java-return this))
  (:method "setMediaUri" "(~Uri;)~MediaDescription$Builder;" (media-uri) (:public)
    (java-set-field "mediaUri" media-uri)
    (java-return this))
  (:method "build" "()~MediaDescription;" () (:public)
    (java-return (java-new "~MediaDescription;"
                   "(~String;~CharSequence;~CharSequence;~CharSequence;~Bitmap;~Uri;~Bundle;~Uri;)V"
                   (java-field "mediaId") (java-field "title") (java-field "subtitle")
                   (java-field "description") (java-field "icon") (java-field "iconUri") (java-field "extras")
                   (java-field "mediaUri")))))
(java-class "~MediaDrm;"
  (:super "~Object;" :interfaces ("~AutoCloseable;") :access (:public :final) :source t)
  (:method "isCryptoSchemeSupported" "(~UUID;)Z" (uuid) (:public :static) (java-return 0))
  (:method "<init>" "(~UUID;)V" (uuid) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (dex-throw (java-new "Landroid/media/MediaDrm$UnsupportedSchemeException;" "(~String;)V"
                 (dex-const-string "snx: no DRM"))))
  (:method "close" "()V" () (:public))
  (:method "release" "()V" () (:public)))
(java-class "Landroid/media/MediaDrm$UnsupportedSchemeException;"
  (:super "Ljava/lang/Exception;" :access (:public :static :final) :source t :outer "~MediaDrm;")
  (:super-init "(~String;)V" (detail-message)))
(java-class "Landroid/media/MediaExtractor;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("SEEK_TO_PREVIOUS_SYNC" 0) ("SEEK_TO_NEXT_SYNC" 1) ("SEEK_TO_CLOSEST_SYNC" 2)
    ("SAMPLE_FLAG_SYNC" 1) ("SAMPLE_FLAG_ENCRYPTED" 2) ("SAMPLE_FLAG_PARTIAL_FRAME" 4))
  (:super-init "()V" ())
  (:method "setDataSource" "(~String;)V" (path) (:public)
    (when (and
            (dex-if-nez (dex-invoke-virtual path "~String;" "contains" "(~CharSequence;)Z"
                          (dex-const-string "://")))
            (not (dex-if-nez (dex-invoke-virtual path "~String;" "startsWith" "(~String;)Z"
                               (dex-const-string "file://")))))
      (java-return))
    (let ((f (java-new "~File;" "(~String;)V"
               (if (dex-if-nez (dex-invoke-virtual path "~String;" "startsWith" "(~String;)Z"
                                 (dex-const-string "file://")))
                 (dex-invoke-virtual path "~String;" "substring" "(I)~String;" 7)
                 path))))
      (when (not (dex-if-nez (dex-invoke-virtual f "~File;" "canRead" "()Z")))
        (dex-throw (java-new "~IOException;" "(~String;)V"
                     (dex-const-string "Failed to instantiate extractor."))))))
  (:method "setDataSource" "(~String;~Map;)V" (path headers) (:public)
    (dex-invoke-virtual this :self "setDataSource" "(~String;)V" path))
  (:method "setDataSource" "(~Context;~Uri;~Map;)V" (context uri headers) (:public))
  (:method "setDataSource" "(~FileDescriptor;)V" (fd) (:public))
  (:method "setDataSource" "(~FileDescriptor;JJ)V" (fd offset length) (:public))
  (:method "setDataSource" "(~AssetFileDescriptor;)V" (afd) (:public))
  (:method "getTrackCount" "()I" () (:public) (java-return 0))
  (:method "getTrackFormat" "(I)~MediaFormat;" (index) (:public)
    (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                 (java-string "track " ("I" index) " does not exist"))))
  (:method "selectTrack" "(I)V" (index) (:public)
    (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                 (java-string "track " ("I" index) " does not exist"))))
  (:method "unselectTrack" "(I)V" (index) (:public)
    (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                 (java-string "track " ("I" index) " does not exist"))))
  (:method "seekTo" "(JI)V" (time-us mode) (:public))
  (:method "advance" "()Z" () (:public) (java-return 0))
  (:method "readSampleData" "(~ByteBuffer;I)I" (byte-buf offset) (:public) (java-return -1))
  (:method "getSampleTrackIndex" "()I" () (:public) (java-return -1))
  (:method "getSampleTime" "()J" () (:public) (java-return (dex-int-to-long -1)))
  (:method "getSampleSize" "()J" () (:public) (java-return (dex-int-to-long -1)))
  (:method "getSampleFlags" "()I" () (:public) (java-return -1))
  (:method "getCachedDuration" "()J" () (:public) (java-return (dex-int-to-long -1)))
  (:method "hasCacheReachedEndOfStream" "()Z" () (:public) (java-return 1))
  (:method "release" "()V" () (:public)))
(java-class "~MediaFormat;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "KEY_MIME" "~String;" (:public :static :final) (dex-const-string "mime"))
  (:field "KEY_LANGUAGE" "~String;" (:public :static :final) (dex-const-string "language"))
  (:field "KEY_SAMPLE_RATE" "~String;" (:public :static :final) (dex-const-string "sample-rate"))
  (:field "KEY_CHANNEL_COUNT" "~String;" (:public :static :final) (dex-const-string "channel-count"))
  (:field "KEY_WIDTH" "~String;" (:public :static :final) (dex-const-string "width"))
  (:field "KEY_HEIGHT" "~String;" (:public :static :final) (dex-const-string "height"))
  (:field "KEY_MAX_WIDTH" "~String;" (:public :static :final) (dex-const-string "max-width"))
  (:field "KEY_MAX_HEIGHT" "~String;" (:public :static :final) (dex-const-string "max-height"))
  (:field "KEY_MAX_INPUT_SIZE" "~String;" (:public :static :final) (dex-const-string "max-input-size"))
  (:field "KEY_BIT_RATE" "~String;" (:public :static :final) (dex-const-string "bitrate"))
  (:field "KEY_COLOR_FORMAT" "~String;" (:public :static :final) (dex-const-string "color-format"))
  (:field "KEY_FRAME_RATE" "~String;" (:public :static :final) (dex-const-string "frame-rate"))
  (:field "KEY_I_FRAME_INTERVAL" "~String;" (:public :static :final) (dex-const-string "i-frame-interval"))
  (:field "KEY_DURATION" "~String;" (:public :static :final) (dex-const-string "durationUs"))
  (:field "KEY_IS_ADTS" "~String;" (:public :static :final) (dex-const-string "is-adts"))
  (:field "KEY_AAC_PROFILE" "~String;" (:public :static :final) (dex-const-string "aac-profile"))
  (:field "KEY_PROFILE" "~String;" (:public :static :final) (dex-const-string "profile"))
  (:field "KEY_LEVEL" "~String;" (:public :static :final) (dex-const-string "level"))
  (:field "KEY_ROTATION" "~String;" (:public :static :final) (dex-const-string "rotation-degrees"))
  (:field "KEY_PCM_ENCODING" "~String;" (:public :static :final) (dex-const-string "pcm-encoding"))
  (:field "KEY_CHANNEL_MASK" "~String;" (:public :static :final) (dex-const-string "channel-mask"))
  (:field "KEY_TRACK_ID" "~String;" (:public :static :final) (dex-const-string "track-id"))
  (:field "MIMETYPE_VIDEO_AVC" "~String;" (:public :static :final) (dex-const-string "video/avc"))
  (:field "MIMETYPE_VIDEO_HEVC" "~String;" (:public :static :final) (dex-const-string "video/hevc"))
  (:field "MIMETYPE_VIDEO_VP8" "~String;" (:public :static :final) (dex-const-string "video/x-vnd.on2.vp8"))
  (:field "MIMETYPE_VIDEO_VP9" "~String;" (:public :static :final) (dex-const-string "video/x-vnd.on2.vp9"))
  (:field "MIMETYPE_VIDEO_AV1" "~String;" (:public :static :final) (dex-const-string "video/av01"))
  (:field "MIMETYPE_AUDIO_AAC" "~String;" (:public :static :final) (dex-const-string "audio/mp4a-latm"))
  (:field "MIMETYPE_AUDIO_MPEG" "~String;" (:public :static :final) (dex-const-string "audio/mpeg"))
  (:field "MIMETYPE_AUDIO_OPUS" "~String;" (:public :static :final) (dex-const-string "audio/opus"))
  (:field "MIMETYPE_AUDIO_VORBIS" "~String;" (:public :static :final) (dex-const-string "audio/vorbis"))
  (:field "MIMETYPE_AUDIO_RAW" "~String;" (:public :static :final) (dex-const-string "audio/raw"))
  (:field "map" "~HashMap;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "map" (java-new "~HashMap;" "()V")))
  (:method "<init>" "(~MediaFormat;)V" (other) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "map" (java-new "~HashMap;" "()V"))
    (dex-invoke-virtual (java-field "map") "~HashMap;" "putAll" "(~Map;)V"
      (dex-iget-object other :self "map" "~HashMap;")))
  (:method "createAudioFormat" "(~String;II)~MediaFormat;" (mime sample-rate channel-count) (:public :static)
    (let ((f (java-new :self "()V")))
      (java-self "setString" f (java-sget "KEY_MIME") mime)
      (java-self "setInteger" f (java-sget "KEY_SAMPLE_RATE") sample-rate)
      (java-self "setInteger" f (java-sget "KEY_CHANNEL_COUNT") channel-count)
      (java-return f)))
  (:method "createVideoFormat" "(~String;II)~MediaFormat;" (mime width height) (:public :static)
    (let ((f (java-new :self "()V")))
      (java-self "setString" f (java-sget "KEY_MIME") mime)
      (java-self "setInteger" f (java-sget "KEY_WIDTH") width)
      (java-self "setInteger" f (java-sget "KEY_HEIGHT") height)
      (java-return f)))
  (:method "containsKey" "(~String;)Z" (name) (:public)
    (java-return (dex-invoke-virtual (java-field "map") "~HashMap;" "containsKey" "(~Object;)Z" name)))
  (:method "getKeys" "()~Set;" () (:public)
    (java-return (dex-invoke-virtual (java-field "map") "~HashMap;" "keySet" "()~Set;")))
  (:method "removeKey" "(~String;)V" (name) (:public)
    (dex-invoke-virtual (java-field "map") "~HashMap;" "remove" "(~Object;)~Object;" name))
  (:method "getInteger" "(~String;)I" (name) (:public)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Integer;"
                     (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" name))
                   "~Integer;" "intValue" "()I")))
  (:method "getInteger" "(~String;I)I" (name default-value) (:public)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" name)))
      (java-return (if (dex-if-nez v)
                     (dex-invoke-virtual (dex-check-cast "~Integer;" v) "~Integer;" "intValue" "()I")
                     default-value))))
  (:method "getLong" "(~String;)J" (name) (:public)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Long;" (dex-invoke-virtual (java-field "map") "~HashMap;" "get"
                                              "(~Object;)~Object;" name)) "~Long;" "longValue" "()J")))
  (:method "getLong" "(~String;J)J" (name default-value) (:public)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" name)))
      (java-return (if (dex-if-nez v)
                     (dex-invoke-virtual (dex-check-cast "~Long;" v) "~Long;" "longValue" "()J")
                     default-value))))
  (:method "getFloat" "(~String;)F" (name) (:public)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Float;"
                     (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" name))
                   "~Float;" "floatValue" "()F")))
  (:method "getFloat" "(~String;F)F" (name default-value) (:public)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" name)))
      (java-return (if (dex-if-nez v)
                     (dex-invoke-virtual (dex-check-cast "~Float;" v) "~Float;" "floatValue" "()F")
                     default-value))))
  (:method "getString" "(~String;)~String;" (name) (:public)
    (java-return (dex-check-cast "~String;"
                   (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" name))))
  (:method "getString" "(~String;~String;)~String;" (name default-value) (:public)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" name)))
      (java-return (if (dex-if-nez v) (dex-check-cast "~String;" v) default-value))))
  (:method "getByteBuffer" "(~String;)~ByteBuffer;" (name) (:public)
    (java-return (dex-check-cast "~ByteBuffer;"
                   (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" name))))
  (:method "setInteger" "(~String;I)V" (name value) (:public)
    (dex-invoke-virtual (java-field "map") "~HashMap;" "put" "(~Object;~Object;)~Object;" name
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" value)))
  (:method "setLong" "(~String;J)V" (name value) (:public)
    (dex-invoke-virtual (java-field "map") "~HashMap;" "put" "(~Object;~Object;)~Object;" name
      (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" value)))
  (:method "setFloat" "(~String;F)V" (name value) (:public)
    (dex-invoke-virtual (java-field "map") "~HashMap;" "put" "(~Object;~Object;)~Object;" name
      (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" value)))
  (:method "setString" "(~String;~String;)V" (name value) (:public)
    (dex-invoke-virtual (java-field "map") "~HashMap;" "put" "(~Object;~Object;)~Object;" name value))
  (:method "setByteBuffer" "(~String;~ByteBuffer;)V" (name bytes) (:public)
    (dex-invoke-virtual (java-field "map") "~HashMap;" "put" "(~Object;~Object;)~Object;" name bytes))
  (:delegate "toString" "()~String;" () "map"))
(java-class "~MediaMetadata;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:field "METADATA_KEY_TITLE" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.TITLE"))
  (:field "METADATA_KEY_ARTIST" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.ARTIST"))
  (:field "METADATA_KEY_DURATION" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.DURATION"))
  (:field "METADATA_KEY_ALBUM" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.ALBUM"))
  (:field "METADATA_KEY_AUTHOR" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.AUTHOR"))
  (:field "METADATA_KEY_WRITER" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.WRITER"))
  (:field "METADATA_KEY_COMPOSER" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.COMPOSER"))
  (:field "METADATA_KEY_COMPILATION" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.COMPILATION"))
  (:field "METADATA_KEY_DATE" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.DATE"))
  (:field "METADATA_KEY_YEAR" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.YEAR"))
  (:field "METADATA_KEY_GENRE" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.GENRE"))
  (:field "METADATA_KEY_TRACK_NUMBER" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.TRACK_NUMBER"))
  (:field "METADATA_KEY_NUM_TRACKS" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.NUM_TRACKS"))
  (:field "METADATA_KEY_DISC_NUMBER" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.DISC_NUMBER"))
  (:field "METADATA_KEY_ALBUM_ARTIST" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.ALBUM_ARTIST"))
  (:field "METADATA_KEY_ART" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.ART"))
  (:field "METADATA_KEY_ART_URI" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.ART_URI"))
  (:field "METADATA_KEY_ALBUM_ART" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.ALBUM_ART"))
  (:field "METADATA_KEY_ALBUM_ART_URI" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.ALBUM_ART_URI"))
  (:field "METADATA_KEY_USER_RATING" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.USER_RATING"))
  (:field "METADATA_KEY_RATING" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.RATING"))
  (:field "METADATA_KEY_DISPLAY_TITLE" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.DISPLAY_TITLE"))
  (:field "METADATA_KEY_DISPLAY_SUBTITLE" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.DISPLAY_SUBTITLE"))
  (:field "METADATA_KEY_DISPLAY_DESCRIPTION" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.DISPLAY_DESCRIPTION"))
  (:field "METADATA_KEY_DISPLAY_ICON" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.DISPLAY_ICON"))
  (:field "METADATA_KEY_DISPLAY_ICON_URI" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.DISPLAY_ICON_URI"))
  (:field "METADATA_KEY_MEDIA_ID" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.MEDIA_ID"))
  (:field "METADATA_KEY_MEDIA_URI" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.MEDIA_URI"))
  (:field "METADATA_KEY_BT_FOLDER_TYPE" "~String;" (:public :static :final)
    (dex-const-string "android.media.metadata.BT_FOLDER_TYPE"))
  (:field "bundle" "~Bundle;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~Bundle;)V" (bundle) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bundle" (java-new "~Bundle;" "(~Bundle;)V" bundle)))
  (:delegate "containsKey" "(~String;)Z" (key) "bundle")
  (:method "getText" "(~String;)~CharSequence;" (key) (:public)
    (java-return (dex-invoke-virtual (java-field "bundle") "~Bundle;" "getCharSequence"
                   "(~String;)~CharSequence;" key)))
  (:method "getString" "(~String;)~String;" (key) (:public)
    (let ((t% (java-self "getText" this key)))
      (java-return (if (dex-if-nez t%) (dex-invoke-interface t% "~CharSequence;" "toString" "()~String;") 0))))
  (:method "getLong" "(~String;)J" (key) (:public)
    (java-return (dex-invoke-virtual (java-field "bundle") "~Bundle;" "getLong" "(~String;J)J" key
                   (dex-int-to-long 0))))
  (:method "getRating" "(~String;)~Rating;" (key) (:public)
    (java-return (dex-check-cast "~Rating;"
                   (dex-invoke-virtual (java-field "bundle") "~Bundle;" "getParcelable"
                     "(~String;)~Parcelable;" key))))
  (:method "getBitmap" "(~String;)~Bitmap;" (key) (:public)
    (java-return (dex-check-cast "~Bitmap;"
                   (dex-invoke-virtual (java-field "bundle") "~Bundle;" "getParcelable"
                     "(~String;)~Parcelable;" key))))
  (:delegate "size" "()I" () "bundle")
  (:delegate "keySet" "()~Set;" () "bundle")
  (:method "getDescription" "()~MediaDescription;" () (:public)
    (let ((b (dex-invoke-virtual (java-new "~MediaDescription$Builder;" "()V") "~MediaDescription$Builder;"
               "setMediaId" "(~String;)~MediaDescription$Builder;"
               (java-self "getString" this (java-sget "METADATA_KEY_MEDIA_ID")))))
      (let ((title (java-self "getText" this (java-sget "METADATA_KEY_DISPLAY_TITLE"))))
        (if (dex-if-nez title)
          (dex-invoke-virtual
            (dex-invoke-virtual
              (dex-invoke-virtual b "~MediaDescription$Builder;" "setTitle"
                "(~CharSequence;)~MediaDescription$Builder;" title) "~MediaDescription$Builder;" "setSubtitle"
              "(~CharSequence;)~MediaDescription$Builder;"
              (java-self "getText" this (java-sget "METADATA_KEY_DISPLAY_SUBTITLE")))
            "~MediaDescription$Builder;" "setDescription" "(~CharSequence;)~MediaDescription$Builder;"
            (java-self "getText" this (java-sget "METADATA_KEY_DISPLAY_DESCRIPTION")))
          (dex-invoke-virtual
            (dex-invoke-virtual
              (dex-invoke-virtual b "~MediaDescription$Builder;" "setTitle"
                "(~CharSequence;)~MediaDescription$Builder;"
                (java-self "getText" this (java-sget "METADATA_KEY_TITLE"))) "~MediaDescription$Builder;"
              "setSubtitle" "(~CharSequence;)~MediaDescription$Builder;"
              (java-self "getText" this (java-sget "METADATA_KEY_ARTIST"))) "~MediaDescription$Builder;"
            "setDescription" "(~CharSequence;)~MediaDescription$Builder;"
            (java-self "getText" this (java-sget "METADATA_KEY_ALBUM"))))
        (let ((icon (java-self "getBitmap" this (java-sget "METADATA_KEY_DISPLAY_ICON"))))
          (when (dex-if-eqz icon) (setq icon (java-self "getBitmap" this (java-sget "METADATA_KEY_ART"))))
          (when (dex-if-eqz icon)
            (setq icon (java-self "getBitmap" this (java-sget "METADATA_KEY_ALBUM_ART"))))
          (let ((icon-uri (java-self "getString" this (java-sget "METADATA_KEY_DISPLAY_ICON_URI"))))
            (when (dex-if-eqz icon-uri)
              (setq icon-uri (java-self "getString" this (java-sget "METADATA_KEY_ART_URI"))))
            (when (dex-if-eqz icon-uri)
              (setq icon-uri (java-self "getString" this (java-sget "METADATA_KEY_ALBUM_ART_URI"))))
            (let ((media-uri (java-self "getString" this (java-sget "METADATA_KEY_MEDIA_URI"))))
              (java-return (dex-invoke-virtual
                             (dex-invoke-virtual
                               (dex-invoke-virtual
                                 (dex-invoke-virtual b "~MediaDescription$Builder;" "setIconBitmap"
                                   "(~Bitmap;)~MediaDescription$Builder;" icon) "~MediaDescription$Builder;"
                                 "setIconUri" "(~Uri;)~MediaDescription$Builder;"
                                 (if (dex-if-nez icon-uri)
                                   (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" icon-uri)
                                   0)) "~MediaDescription$Builder;" "setMediaUri"
                               "(~Uri;)~MediaDescription$Builder;"
                               (if (dex-if-nez media-uri)
                                 (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" media-uri)
                                 0)) "~MediaDescription$Builder;" "build" "()~MediaDescription;"))))))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((m 0))
      (block method
        (when (or (not (java-instance m :self o)) (dex-if-ne (java-self "size" m) (java-self "size" this)))
          (java-return 0))
        (java-for-each (k "~Set;" (java-self "keySet" this) :as "~String;")
          (when (not (dex-if-nez (dex-invoke-static "~Objects;" "equals" "(~Object;~Object;)Z"
                                   (dex-invoke-virtual (java-field "bundle") "~Bundle;" "get"
                                     "(~String;)~Object;" k)
                                   (dex-invoke-virtual (dex-iget-object m :self "bundle" "~Bundle;")
                                     "~Bundle;" "get" "(~String;)~Object;" k))))
            (java-return 0)))
        (java-return 1))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-interface (java-self "keySet" this) "~Set;" "hashCode" "()I")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeBundle" "(~Bundle;)V" (java-field "bundle")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~MediaMetadata$1;" "()V"))))
(java-class "~MediaMetadata$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~MediaMetadata;" (in) (:public)
    (java-return (java-new "~MediaMetadata;" "(~Bundle;)V"
                   (dex-invoke-virtual in "~Parcel;" "readBundle" "()~Bundle;"))))
  (:method "newArray" "(I)[~MediaMetadata;" (size) (:public)
    (java-return (dex-new-array "[~MediaMetadata;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~MediaMetadata;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~MediaMetadata;"))
(java-class "~MediaMetadata$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~MediaMetadata;")
  (:field "bundle" "~Bundle;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bundle" (java-new "~Bundle;" "()V")))
  (:method "<init>" "(~MediaMetadata;)V" (source) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bundle" (java-new "~Bundle;" "(~Bundle;)V"
                               (dex-iget-object source "~MediaMetadata;" "bundle" "~Bundle;"))))
  (:method "putText" "(~String;~CharSequence;)~MediaMetadata$Builder;" (key value) (:public)
    (dex-invoke-virtual (java-field "bundle") "~Bundle;" "putCharSequence" "(~String;~CharSequence;)V" key
      value)
    (java-return this))
  (:method "putString" "(~String;~String;)~MediaMetadata$Builder;" (key value) (:public)
    (dex-invoke-virtual (java-field "bundle") "~Bundle;" "putCharSequence" "(~String;~CharSequence;)V" key
      value)
    (java-return this))
  (:method "putLong" "(~String;J)~MediaMetadata$Builder;" (key value) (:public)
    (dex-invoke-virtual (java-field "bundle") "~Bundle;" "putLong" "(~String;J)V" key value)
    (java-return this))
  (:method "putRating" "(~String;~Rating;)~MediaMetadata$Builder;" (key value) (:public)
    (dex-invoke-virtual (java-field "bundle") "~Bundle;" "putParcelable" "(~String;~Parcelable;)V" key value)
    (java-return this))
  (:method "putBitmap" "(~String;~Bitmap;)~MediaMetadata$Builder;" (key value) (:public)
    (dex-invoke-virtual (java-field "bundle") "~Bundle;" "putParcelable" "(~String;~Parcelable;)V" key value)
    (java-return this))
  (:method "build" "()~MediaMetadata;" () (:public)
    (java-return (java-new "~MediaMetadata;" "(~Bundle;)V" (java-field "bundle")))))
(java-class "~MediaMetadataEditor;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:consts ("BITMAP_KEY_ARTWORK" 100) ("RATING_KEY_BY_OTHERS" 101) ("RATING_KEY_BY_USER" 268435457))
  (:field "mApplied" "Z" (:protected))
  (:field "values" "~HashMap;" (:protected :final))
  (:field "editable" "~HashSet;" (:private :final))
  (:method "<init>" "()V" () (:protected :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "values" (java-new "~HashMap;" "()V"))
    (java-set-field "editable" (java-new "~HashSet;" "()V")))
  (:method "check" "()V" () (:private)
    (when (dex-if-nez (java-field "mApplied"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (dex-const-string "Can't edit a previously applied MediaMetadataEditor")))))
  (:method "clear" "()V" () (:public :synchronized)
    (java-self "check" this)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "clear" "()V"))
  (:method "addEditableKey" "(I)V" (key) (:public :synchronized)
    (java-self "check" this)
    (dex-invoke-virtual (java-field "editable") "~HashSet;" "add" "(~Object;)Z"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key)))
  (:method "removeEditableKeys" "()V" () (:public :synchronized)
    (java-self "check" this)
    (dex-invoke-virtual (java-field "editable") "~HashSet;" "clear" "()V"))
  (:method "getEditableKeys" "()[I" () (:public :synchronized)
    (java-return (if (dex-if-nez (dex-invoke-virtual (java-field "editable") "~HashSet;" "isEmpty" "()Z"))
                   0
                   (dex-invoke-interface
                     (dex-invoke-interface
                       (dex-invoke-virtual (java-field "editable") "~HashSet;" "stream" "()~Stream;")
                       "~Stream;" "mapToInt" "(~ToIntFunction;)~IntStream;"
                       (dex-invoke-custom "~ToIntFunction;" "applyAsInt" "(~Object;)I"
                         (:invoke-virtual "~Integer;" "intValue" "()I"))) "~IntStream;" "toArray" "()[I"))))
  (:method "putString" "(I~String;)~MediaMetadataEditor;" (key value) (:public :synchronized)
    (java-self "check" this)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key) value)
    (java-return this))
  (:method "putLong" "(IJ)~MediaMetadataEditor;" (key value) (:public :synchronized)
    (java-self "check" this)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key)
      (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" value))
    (java-return this))
  (:method "putBitmap" "(I~Bitmap;)~MediaMetadataEditor;" (key bitmap) (:public :synchronized)
    (java-self "check" this)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key) bitmap)
    (java-return this))
  (:method "putObject" "(I~Object;)~MediaMetadataEditor;" (key value) (:public :synchronized)
    (java-self "check" this)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key) value)
    (java-return this))
  (:method "getLong" "(IJ)J" (key default-value) (:public :synchronized)
    :form
    (let ((l 0))
      (block method
        (let ((v (dex-invoke-virtual (java-field "values") "~HashMap;" "get" "(~Object;)~Object;"
                   (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key))))
          (java-return (if (java-instance l "~Long;" v)
                         (dex-invoke-virtual l "~Long;" "longValue" "()J")
                         default-value))))))
  (:method "getString" "(I~String;)~String;" (key default-value) (:public :synchronized)
    :form
    (let ((s 0))
      (block method
        (let ((v (dex-invoke-virtual (java-field "values") "~HashMap;" "get" "(~Object;)~Object;"
                   (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key))))
          (java-return (if (java-instance s "~String;" v) s default-value))))))
  (:method "getBitmap" "(I~Bitmap;)~Bitmap;" (key default-value) (:public :synchronized)
    :form
    (let ((b 0))
      (block method
        (let ((v (dex-invoke-virtual (java-field "values") "~HashMap;" "get" "(~Object;)~Object;"
                   (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key))))
          (java-return (if (java-instance b "~Bitmap;" v) b default-value))))))
  (:method "getObject" "(I~Object;)~Object;" (key default-value) (:public :synchronized)
    (java-return (dex-invoke-virtual (java-field "values") "~HashMap;" "getOrDefault"
                   "(~Object;~Object;)~Object;" (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" key)
                   default-value)))
  (:method "apply" "()V" () (:public :abstract)))
(java-class "Landroid/media/MediaMetadataRetriever;"
  (:super "~Object;" :interfaces ("~AutoCloseable;") :access (:public) :source t)
  (:consts ("METADATA_KEY_DURATION" 9) ("METADATA_KEY_MIMETYPE" 12) ("METADATA_KEY_VIDEO_WIDTH" 18)
    ("METADATA_KEY_VIDEO_HEIGHT" 19) ("OPTION_PREVIOUS_SYNC" 0) ("OPTION_NEXT_SYNC" 1)
    ("OPTION_CLOSEST_SYNC" 2) ("OPTION_CLOSEST" 3))
  (:super-init "()V" ())
  (:method "setDataSource" "(~String;)V" (path) (:public))
  (:method "setDataSource" "(~Context;~Uri;)V" (context uri) (:public))
  (:method "setDataSource" "(~FileDescriptor;)V" (fd) (:public))
  (:method "extractMetadata" "(I)~String;" (key-code) (:public) (java-return 0))
  (:method "getFrameAtTime" "(J)~Bitmap;" (time-us) (:public) (java-return 0))
  (:method "getFrameAtTime" "(JI)~Bitmap;" (time-us option) (:public) (java-return 0))
  (:method "getFrameAtTime" "()~Bitmap;" () (:public) (java-return 0))
  (:method "getScaledFrameAtTime" "(JIII)~Bitmap;" (time-us option dst-width dst-height) (:public)
    (java-return 0))
  (:method "close" "()V" () (:public))
  (:method "release" "()V" () (:public)))
(java-class "~MediaPlayer;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("MEDIA_ERROR_UNKNOWN" 1) ("MEDIA_ERROR_SERVER_DIED" 100) ("MEDIA_ERROR_IO" -1004)
    ("MEDIA_ERROR_MALFORMED" -1007) ("MEDIA_ERROR_UNSUPPORTED" -1010) ("MEDIA_ERROR_TIMED_OUT" -110)
    ("MEDIA_INFO_UNKNOWN" 1) ("MEDIA_INFO_VIDEO_RENDERING_START" 3) ("MEDIA_INFO_BUFFERING_START" 701)
    ("MEDIA_INFO_BUFFERING_END" 702) ("SEEK_PREVIOUS_SYNC" 0) ("SEEK_NEXT_SYNC" 1) ("SEEK_CLOSEST_SYNC" 2)
    ("SEEK_CLOSEST" 3))
  (:field "IDLE" "I" (:private :static :final) 0)
  (:field "INITIALIZED" "I" (:private :static :final) 1)
  (:field "PREPARING" "I" (:private :static :final) 2)
  (:field "PREPARED" "I" (:private :static :final) 3)
  (:field "STARTED" "I" (:private :static :final) 4)
  (:field "PAUSED" "I" (:private :static :final) 5)
  (:field "COMPLETED" "I" (:private :static :final) 6)
  (:field "STOPPED" "I" (:private :static :final) 7)
  (:field "END" "I" (:private :static :final) 8)
  (:field "handler" "~Handler;" (:private :final))
  (:fields "I" (:private) "state" "sessionId")
  (:field "looping" "Z" (:private))
  (:fields "F" (:private) "left" "right")
  (:field "source" "~MediaPlayer$Source;" (:private))
  (:field "voice" "I" (:private))
  (:field "duration" "J" (:private))
  (:field "onPrepared" "~MediaPlayer$OnPreparedListener;" (:private))
  (:field "onCompletion" "~MediaPlayer$OnCompletionListener;" (:private))
  (:field "onBuffering" "~MediaPlayer$OnBufferingUpdateListener;" (:private))
  (:field "onSeek" "~MediaPlayer$OnSeekCompleteListener;" (:private))
  (:field "onVideoSize" "~MediaPlayer$OnVideoSizeChangedListener;" (:private))
  (:field "onError" "~MediaPlayer$OnErrorListener;" (:private))
  (:field "onInfo" "Landroid/media/MediaPlayer$OnInfoListener;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "state" (java-sget "IDLE"))
    (java-set-field "sessionId" (dex-invoke-static "~AudioTrack;" "newSessionId" "()I"))
    (java-set-field "left" (dex-int-to-float 1))
    (java-set-field "right" (dex-int-to-float 1))
    (let ((looper (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")))
      (java-set-field "handler"
        (java-new "~Handler;" "(~Looper;)V"
          (if (dex-if-nez looper) looper (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))))
  (:method "create" "(~Context;~Uri;)~MediaPlayer;" (context uri) (:public :static)
    (let ((mp (java-new :self "()V")))
      (dex-try
        (progn
          (dex-invoke-virtual mp :self "setDataSource" "(~Context;~Uri;)V" context uri)
          (java-self "prepare" mp)
          (java-return mp))
        (:catch ("~IOException;") e (java-return 0)))))
  (:method "create" "(~Context;I)~MediaPlayer;" (context resid) (:public :static)
    (let ((mp (java-new :self "()V")))
      (java-self "source" mp (dex-invoke-custom "~MediaPlayer$Source;" "read" "()[B"
                               (:invoke-static :self "lambda$create$0" "(~Context;I)[B") context resid))
      (dex-try (progn (java-self "prepare" mp) (java-return mp)) (:catch ("~IOException;") e (java-return 0)))))
  (:method "source" "(~MediaPlayer$Source;)V" (s) (:private)
    (when (dex-if-ne (java-field "state") (java-sget "IDLE"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "setDataSource called in state " ("I" (java-field "state"))))))
    (java-set-field "source" s)
    (java-set-field "state" (java-sget "INITIALIZED")))
  (:method "setDataSource" "(~Context;~Uri;)V" (context uri) (:public)
    (let ((scheme (dex-invoke-virtual uri "~Uri;" "getScheme" "()~String;")))
      (if (dex-if-nez (dex-invoke-virtual (dex-const-string "file") "~String;" "equals" "(~Object;)Z" scheme))
        (dex-invoke-virtual this :self "setDataSource" "(~String;)V"
          (dex-invoke-virtual uri "~Uri;" "getPath" "()~String;"))
        (if (or
              (or
                (dex-if-eqz scheme)
                (dex-if-nez (dex-invoke-virtual scheme "~String;" "equals" "(~Object;)Z"
                              (dex-const-string "android.resource"))))
              (dex-if-nez (dex-invoke-virtual scheme "~String;" "equals" "(~Object;)Z"
                            (dex-const-string "content"))))
          (java-self "source" this (dex-invoke-custom "~MediaPlayer$Source;" "read" "()[B"
                                     (:invoke-static :self "lambda$setDataSource$1" "(~Context;~Uri;)[B")
                                     context uri))
          (java-self "source" this (dex-invoke-custom "~MediaPlayer$Source;" "read" "()[B"
                                     (:invoke-static :self "lambda$setDataSource$2" "()[B")))))))
  (:method "setDataSource" "(~String;)V" (path) (:public)
    (let ((scheme (dex-invoke-virtual (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" path) "~Uri;"
                    "getScheme" "()~String;")))
      (let ((drive (b2i (and
                          (and
                            (and
                              (and
                                (dex-if-gt (dex-invoke-virtual path "~String;" "length" "()I") 2)
                                (dex-if-ge
                                  (dex-or-int (dex-invoke-virtual path "~String;" "charAt" "(I)C" 0) 32) 97))
                              (dex-if-le
                                (dex-or-int (dex-invoke-virtual path "~String;" "charAt" "(I)C" 0) 32) 122))
                            (dex-if-eq (dex-invoke-virtual path "~String;" "charAt" "(I)C" 1) 58))
                          (or
                            (dex-if-eq (dex-invoke-virtual path "~String;" "charAt" "(I)C" 2) 92)
                            (dex-if-eq (dex-invoke-virtual path "~String;" "charAt" "(I)C" 2) 47))))))
        (if (or
              (or (dex-if-eqz scheme) (dex-if-nez drive))
              (dex-if-nez (dex-invoke-virtual scheme "~String;" "equals" "(~Object;)Z"
                            (dex-const-string "file"))))
          (let ((file (if (or (dex-if-eqz scheme) (dex-if-nez drive))
                        path
                        (dex-invoke-virtual (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" path) "~Uri;"
                          "getPath" "()~String;"))))
            (dex-try-with ((in (java-new "~FileInputStream;" "(~String;)V" file)))
              (java-self "source" this (dex-invoke-custom "~MediaPlayer$Source;" "read" "()[B"
                                         (:invoke-static :self "lambda$setDataSource$3" "(~String;)[B") file))))
          (java-self "source" this (dex-invoke-custom "~MediaPlayer$Source;" "read" "()[B"
                                     (:invoke-static :self "lambda$setDataSource$4" "()[B")))))))
  (:method "setDataSource" "(~FileDescriptor;)V" (fd) (:public)
    (dex-invoke-virtual this :self "setDataSource" "(~FileDescriptor;JJ)V" fd (dex-int-to-long 0)
      (dex-int-to-long -1)))
  (:method "setDataSource" "(~FileDescriptor;JJ)V" (fd offset length) (:public)
    (let ((data (dex-invoke-static "~Audio;" "read" "(~FileDescriptor;JJ)[B" fd offset length)))
      (java-self "source" this (dex-invoke-custom "~MediaPlayer$Source;" "read" "()[B"
                                 (:invoke-static :self "lambda$setDataSource$5" "([B)[B") data))))
  (:method "setDataSource" "(~AssetFileDescriptor;)V" (afd) (:public)
    (dex-invoke-virtual this :self "setDataSource" "(~FileDescriptor;JJ)V"
      (dex-invoke-virtual afd "~AssetFileDescriptor;" "getFileDescriptor" "()~FileDescriptor;")
      (dex-invoke-virtual afd "~AssetFileDescriptor;" "getStartOffset" "()J")
      (dex-invoke-virtual afd "~AssetFileDescriptor;" "getLength" "()J")))
  (:method "open" "()Z" () (:private)
    (java-self "close" this)
    (let ((data 0))
      (dex-try
        (setq data (if (dex-if-nez (java-field "source"))
                     (dex-invoke-interface (java-field "source") "~MediaPlayer$Source;" "read" "()[B")
                     (dex-new-array "[B" 0)))
        (:catch ("~IOException;") e
          (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "MediaPlayer")
            (java-string "cannot read the source: " ("~Object;" e)))
          (java-return 0)))
      (let ((length (java-array "[J" (dex-int-to-long -1))))
        (java-set-field "voice" (if (dex-if-gtz (dex-array-length data))
                                  (dex-invoke-static "~Audio;" "nativeOpen" "([B[J)I" data length)
                                  0))
        (java-set-field "duration"
          (if (dex-if-nez (java-field "voice")) (dex-aget-wide length 0) (dex-int-to-long 0)))
        (when (dex-if-nez (java-field "voice"))
          (progn
            (dex-invoke-static "~Audio;" "set" "(IIDD)V" (java-field "voice")
              (dex-sget "~Audio;" "VOLUME" "I") (dex-float-to-double (java-field "left"))
              (dex-float-to-double (java-field "right")))
            (dex-invoke-static "~Audio;" "set" "(IIDD)V" (java-field "voice") (dex-sget "~Audio;" "LOOPS" "I")
              (dex-int-to-double (if (dex-if-nez (java-field "looping")) -1 0)) (dex-int-to-double 0))
            (let ((v (java-field "voice")))
              (dex-invoke-static "~Audio;" "watch" "(I~Runnable;)V" v
                (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$open$6" "(I)V") this
                  v)))))
        (java-set-field "state" (java-sget "PREPARED"))
        (when (dex-if-nez (java-field "onVideoSize"))
          (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
            (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$open$8" "()V") this)))
        (java-return 1))))
  (:method "close" "()V" () (:private)
    (when (dex-if-eqz (java-field "voice")) (java-return))
    (dex-invoke-static "~Audio;" "unwatch" "(I)V" (java-field "voice"))
    (dex-invoke-static "~Audio;" "set" "(II)V" (java-field "voice") (dex-sget "~Audio;" "STOP" "I"))
    (java-set-field "voice" 0))
  (:method "prepare" "()V" () (:public)
    (when (and
            (dex-if-ne (java-field "state") (java-sget "INITIALIZED"))
            (dex-if-ne (java-field "state") (java-sget "STOPPED")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "prepare called in state " ("I" (java-field "state"))))))
    (when (not (dex-if-nez (java-self "open" this)))
      (dex-throw (java-new "~IOException;" "(~String;)V" (dex-const-string "Prepare failed.: status=0x1")))))
  (:method "prepareAsync" "()V" () (:public)
    (when (and
            (dex-if-ne (java-field "state") (java-sget "INITIALIZED"))
            (dex-if-ne (java-field "state") (java-sget "STOPPED")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "prepareAsync called in state " ("I" (java-field "state"))))))
    (java-set-field "state" (java-sget "PREPARING"))
    (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$prepareAsync$9" "()V") this)))
  (:method "completed" "(I)V" (v) (:private)
    (when (or
            (or (dex-if-ne v (java-field "voice")) (dex-if-ne (java-field "state") (java-sget "STARTED")))
            (dex-if-nez (java-field "looping")))
      (java-return))
    (java-set-field "state" (java-sget "COMPLETED"))
    (when (dex-if-nez (java-field "onCompletion"))
      (dex-invoke-interface (java-field "onCompletion") "~MediaPlayer$OnCompletionListener;" "onCompletion"
        "(~MediaPlayer;)V" this)))
  (:method "start" "()V" () (:public)
    (when (and
            (and
              (and
                (dex-if-ne (java-field "state") (java-sget "PREPARED"))
                (dex-if-ne (java-field "state") (java-sget "STARTED")))
              (dex-if-ne (java-field "state") (java-sget "PAUSED")))
            (dex-if-ne (java-field "state") (java-sget "COMPLETED")))
      (progn (java-self "error" this (java-sget "MEDIA_ERROR_UNKNOWN") -38) (java-return)))
    (when (dex-if-eq (java-field "state") (java-sget "COMPLETED"))
      (dex-invoke-static "~Audio;" "set" "(IIDD)V" (java-field "voice") (dex-sget "~Audio;" "SEEK" "I")
        (dex-int-to-double 0) (dex-int-to-double 0)))
    (java-set-field "state" (java-sget "STARTED"))
    (if (dex-if-nez (java-field "voice"))
      (dex-invoke-static "~Audio;" "set" "(II)V" (java-field "voice") (dex-sget "~Audio;" "RESUME" "I"))
      (when (not (dex-if-nez (java-field "looping")))
        (let ((v (java-field "voice")))
          (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
            (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$start$10" "(I)V") this v))))))
  (:method "error" "(II)V" (what extra) (:private)
    (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$error$11" "(II)V") this what
        extra)))
  (:method "pause" "()V" () (:public)
    (when (dex-if-ne (java-field "state") (java-sget "STARTED")) (java-return))
    (java-set-field "state" (java-sget "PAUSED"))
    (dex-invoke-static "~Audio;" "set" "(II)V" (java-field "voice") (dex-sget "~Audio;" "PAUSE" "I")))
  (:method "stop" "()V" () (:public)
    (when (or
            (dex-if-lt (java-field "state") (java-sget "PREPARED"))
            (dex-if-gt (java-field "state") (java-sget "STOPPED")))
      (java-return))
    (java-set-field "state" (java-sget "STOPPED"))
    (dex-invoke-static "~Audio;" "set" "(II)V" (java-field "voice") (dex-sget "~Audio;" "PAUSE" "I"))
    (dex-invoke-static "~Audio;" "set" "(IIDD)V" (java-field "voice") (dex-sget "~Audio;" "SEEK" "I")
      (dex-int-to-double 0) (dex-int-to-double 0)))
  (:method "reset" "()V" () (:public)
    (java-self "close" this)
    (java-set-field "source" 0)
    (java-set-field "state" (java-sget "IDLE")))
  (:method "release" "()V" () (:public)
    (java-self "close" this)
    (java-set-field "source" 0)
    (java-set-field "state" (java-sget "END")))
  (:method "seekTo" "(I)V" (msec) (:public)
    (dex-invoke-virtual this :self "seekTo" "(JI)V" (dex-int-to-long msec) (java-sget "SEEK_PREVIOUS_SYNC")))
  (:method "seekTo" "(JI)V" (msec mode) (:public)
    (when (or
            (or
              (dex-if-lt (java-field "state") (java-sget "PREPARED"))
              (dex-if-eq (java-field "state") (java-sget "STOPPED")))
            (dex-if-eq (java-field "state") (java-sget "END")))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "seekTo called in state " ("I" (java-field "state"))))))
    (dex-invoke-static "~Audio;" "set" "(IIDD)V" (java-field "voice") (dex-sget "~Audio;" "SEEK" "I")
      (dex-long-to-double (dex-invoke-static "~Math;" "max" "(JJ)J" (dex-int-to-long 0) msec))
      (dex-int-to-double 0))
    (when (dex-if-eq (java-field "state") (java-sget "COMPLETED"))
      (java-set-field "state" (java-sget "PAUSED")))
    (when (dex-if-nez (java-field "onSeek"))
      (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$seekTo$12" "()V") this))))
  (:method "isPlaying" "()Z" () (:public)
    (java-return (b2i (dex-if-eq (java-field "state") (java-sget "STARTED")))))
  (:method "getCurrentPosition" "()I" () (:public)
    (when (or
            (or (dex-if-eqz (java-field "voice")) (dex-if-lt (java-field "state") (java-sget "PREPARED")))
            (dex-if-eq (java-field "state") (java-sget "END")))
      (java-return 0))
    (let ((ms (dex-invoke-static "~Audio;" "nativePosition" "(I[Z)J" (java-field "voice") 0)))
      (java-return (if (dex-if-ltz (dex-cmp-long ms (dex-int-to-long 0)))
                     0
                     (if (and
                           (dex-if-gtz (dex-cmp-long (java-field "duration") (dex-int-to-long 0)))
                           (dex-if-gtz (dex-cmp-long ms (java-field "duration"))))
                       (dex-long-to-int (java-field "duration"))
                       (dex-long-to-int ms))))))
  (:method "getDuration" "()I" () (:public)
    (java-return (if (and
                       (dex-if-ge (java-field "state") (java-sget "PREPARED"))
                       (dex-if-le (java-field "state") (java-sget "COMPLETED")))
                   (dex-long-to-int (java-field "duration"))
                   -1)))
  (:method "getVideoWidth" "()I" () (:public) (java-return 0))
  (:method "getVideoHeight" "()I" () (:public) (java-return 0))
  (:get "getAudioSessionId" "sessionId")
  (:method "setAudioSessionId" "(I)V" (session-id) (:public)
    (when (dex-if-ne (java-field "state") (java-sget "IDLE"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "setAudioSessionId called in state " ("I" (java-field "state"))))))
    (java-set-field "sessionId" session-id))
  (:get "isLooping" "looping")
  (:method "setLooping" "(Z)V" (looping) (:public)
    (java-set-field "looping" looping)
    (dex-invoke-static "~Audio;" "set" "(IIDD)V" (java-field "voice") (dex-sget "~Audio;" "LOOPS" "I")
      (dex-int-to-double (if (dex-if-nez looping) -1 0)) (dex-int-to-double 0)))
  (:method "setVolume" "(FF)V" (left-volume right-volume) (:public)
    (java-set-field "left" (dex-invoke-static "~Audio;" "volume" "(F)F" left-volume))
    (java-set-field "right" (dex-invoke-static "~Audio;" "volume" "(F)F" right-volume))
    (dex-invoke-static "~Audio;" "set" "(IIDD)V" (java-field "voice") (dex-sget "~Audio;" "VOLUME" "I")
      (dex-float-to-double (java-field "left")) (dex-float-to-double (java-field "right"))))
  (:method "setAudioStreamType" "(I)V" (streamtype) (:public))
  (:method "setAudioAttributes" "(~AudioAttributes;)V" (attributes) (:public)
    (when (dex-if-eqz attributes)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Cannot set AudioAttributes to null")))))
  (:method "setDisplay" "(Landroid/view/SurfaceHolder;)V" (sh) (:public))
  (:method "setSurface" "(~Surface;)V" (surface) (:public))
  (:method "setScreenOnWhilePlaying" "(Z)V" (screen-on) (:public))
  (:method "setWakeMode" "(~Context;I)V" (context mode) (:public))
  (:set "setOnPreparedListener" "onPrepared" listener)
  (:set "setOnCompletionListener" "onCompletion" listener)
  (:set "setOnBufferingUpdateListener" "onBuffering" listener)
  (:set "setOnSeekCompleteListener" "onSeek" listener)
  (:set "setOnVideoSizeChangedListener" "onVideoSize" listener)
  (:set "setOnErrorListener" "onError" listener)
  (:set "setOnInfoListener" "onInfo" listener)
  (:method "lambda$create$0" "(~Context;I)[B" (context resid) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Audio;" "read" "(~Context;I)[B" context resid)))
  (:method "lambda$setDataSource$1" "(~Context;~Uri;)[B" (context uri) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Audio;" "read" "(~Context;~Uri;)[B" context uri)))
  (:method "lambda$setDataSource$2" "()[B" () (:private :static :synthetic)
    (java-return (dex-new-array "[B" 0)))
  (:method "lambda$setDataSource$3" "(~String;)[B" (file) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Audio;" "read" "(~String;)[B" file)))
  (:method "lambda$setDataSource$4" "()[B" () (:private :static :synthetic)
    (java-return (dex-new-array "[B" 0)))
  (:method "lambda$setDataSource$5" "([B)[B" (data) (:private :static :synthetic) (java-return data))
  (:method "lambda$static$7" "(I)V" (v) (:private :synthetic) (java-self "completed" this v))
  (:method "lambda$open$6" "(I)V" (v) (:private :synthetic)
    (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$static$7" "(I)V") this v)))
  (:method "lambda$open$8" "()V" () (:private :synthetic)
    (dex-invoke-interface (java-field "onVideoSize") "~MediaPlayer$OnVideoSizeChangedListener;"
      "onVideoSizeChanged" "(~MediaPlayer;II)V" this 0 0))
  (:method "lambda$prepareAsync$9" "()V" () (:private :synthetic)
    (when (dex-if-ne (java-field "state") (java-sget "PREPARING")) (java-return))
    (when (not (dex-if-nez (java-self "open" this)))
      (progn
        (java-set-field "state" (java-sget "IDLE"))
        (java-self "error" this (java-sget "MEDIA_ERROR_UNKNOWN") (java-sget "MEDIA_ERROR_IO"))
        (java-return)))
    (when (dex-if-nez (java-field "onBuffering"))
      (dex-invoke-interface (java-field "onBuffering") "~MediaPlayer$OnBufferingUpdateListener;"
        "onBufferingUpdate" "(~MediaPlayer;I)V" this 100))
    (when (dex-if-nez (java-field "onPrepared"))
      (dex-invoke-interface (java-field "onPrepared") "~MediaPlayer$OnPreparedListener;" "onPrepared"
        "(~MediaPlayer;)V" this)))
  (:method "lambda$start$10" "(I)V" (v) (:private :synthetic) (java-self "completed" this v))
  (:method "lambda$error$11" "(II)V" (what extra) (:private :synthetic)
    (let ((handled (b2i (and
                          (dex-if-nez (java-field "onError"))
                          (dex-if-nez (dex-invoke-interface (java-field "onError")
                                        "~MediaPlayer$OnErrorListener;" "onError" "(~MediaPlayer;II)Z" this
                                        what extra))))))
      (when (and (not (dex-if-nez handled)) (dex-if-nez (java-field "onCompletion")))
        (dex-invoke-interface (java-field "onCompletion") "~MediaPlayer$OnCompletionListener;" "onCompletion"
          "(~MediaPlayer;)V" this))))
  (:method "lambda$seekTo$12" "()V" () (:private :synthetic)
    (dex-invoke-interface (java-field "onSeek") "~MediaPlayer$OnSeekCompleteListener;" "onSeekComplete"
      "(~MediaPlayer;)V" this)))
(java-class "~MediaPlayer$OnPreparedListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~MediaPlayer;")
  (:method "onPrepared" "(~MediaPlayer;)V" (mp) (:public :abstract)))
(java-class "~MediaPlayer$OnCompletionListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~MediaPlayer;")
  (:method "onCompletion" "(~MediaPlayer;)V" (mp) (:public :abstract)))
(java-class "~MediaPlayer$OnBufferingUpdateListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~MediaPlayer;")
  (:method "onBufferingUpdate" "(~MediaPlayer;I)V" (mp percent) (:public :abstract)))
(java-class "~MediaPlayer$OnSeekCompleteListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~MediaPlayer;")
  (:method "onSeekComplete" "(~MediaPlayer;)V" (mp) (:public :abstract)))
(java-class "~MediaPlayer$OnVideoSizeChangedListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~MediaPlayer;")
  (:method "onVideoSizeChanged" "(~MediaPlayer;II)V" (mp width height) (:public :abstract)))
(java-class "~MediaPlayer$OnErrorListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~MediaPlayer;")
  (:method "onError" "(~MediaPlayer;II)Z" (mp what extra) (:public :abstract)))
(java-class "Landroid/media/MediaPlayer$OnInfoListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~MediaPlayer;")
  (:method "onInfo" "(~MediaPlayer;II)Z" (mp what extra) (:public :abstract)))
(java-class "~MediaPlayer$Source;"
  (:super "~Object;" :access (:private :static :abstract :interface) :source t :outer "~MediaPlayer;")
  (:method "read" "()[B" () (:public :abstract)))
(java-class "Landroid/media/MediaRouter;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("ROUTE_TYPE_LIVE_AUDIO" 1) ("ROUTE_TYPE_LIVE_VIDEO" 2) ("ROUTE_TYPE_USER" 8388608)
    ("CALLBACK_FLAG_PERFORM_ACTIVE_SCAN" 1) ("CALLBACK_FLAG_UNFILTERED_EVENTS" 2))
  (:super-init "()V" ()))
(java-class "~Rating;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:consts ("RATING_NONE" 0) ("RATING_HEART" 1) ("RATING_THUMB_UP_DOWN" 2) ("RATING_3_STARS" 3)
    ("RATING_4_STARS" 4) ("RATING_5_STARS" 5) ("RATING_PERCENTAGE" 6))
  (:field "RATING_NOT_RATED" "F" (:private :static :final) (dex-const-float #xBF800000))
  (:field "style" "I" (:private :final))
  (:field "value" "F" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(IF)V" (style value) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "style" style)
    (java-set-field "value" value))
  (:method "newUnratedRating" "(I)~Rating;" (rating-style) (:public :static)
    (java-return (if (and
                       (dex-if-ge rating-style (java-sget "RATING_HEART"))
                       (dex-if-le rating-style (java-sget "RATING_PERCENTAGE")))
                   (java-new :self "(IF)V" rating-style (java-sget "RATING_NOT_RATED"))
                   0)))
  (:method "newHeartRating" "(Z)~Rating;" (has-heart) (:public :static)
    (java-return (java-new :self "(IF)V" (java-sget "RATING_HEART")
                   (if (dex-if-nez has-heart) (dex-const-float #x3F800000) (dex-const-float #x0)))))
  (:method "newThumbRating" "(Z)~Rating;" (thumb-is-up) (:public :static)
    (java-return (java-new :self "(IF)V" (java-sget "RATING_THUMB_UP_DOWN")
                   (if (dex-if-nez thumb-is-up) (dex-const-float #x3F800000) (dex-const-float #x0)))))
  (:method "newStarRating" "(IF)~Rating;" (star-rating-style star-rating) (:public :static)
    (let ((max (block switch-1
                 (let ((%switch-2 star-rating-style))
                   (tagbody
                     (dex-sparse-switch %switch-2 ((3) case-3) ((4) case-4) ((5) case-5) (:default case-6))
                     case-3
                     (return-from switch-1 (dex-const-float #x40400000))
                     case-4
                     (return-from switch-1 (dex-const-float #x40800000))
                     case-5
                     (return-from switch-1 (dex-const-float #x40A00000))
                     case-6
                     (return-from switch-1 (dex-neg-float (dex-const-float #x3F800000))))))))
      (when (or
              (or
                (dex-if-ltz (dex-cmpg-float max (dex-int-to-float 0)))
                (dex-if-ltz (dex-cmpg-float star-rating (dex-int-to-float 0))))
              (dex-if-gtz (dex-cmpl-float star-rating max)))
        (java-return 0))
      (java-return (java-new :self "(IF)V" star-rating-style star-rating))))
  (:method "newPercentageRating" "(F)~Rating;" (percent) (:public :static)
    (java-return (if (or
                       (dex-if-ltz (dex-cmpg-float percent (dex-const-float #x0)))
                       (dex-if-gtz (dex-cmpl-float percent (dex-const-float #x42C80000))))
                   0
                   (java-new :self "(IF)V" (java-sget "RATING_PERCENTAGE") percent))))
  (:method "isRated" "()Z" () (:public)
    (java-return (b2i (dex-if-gez (dex-cmpl-float (java-field "value") (dex-const-float #x0))))))
  (:get "getRatingStyle" "style")
  (:method "hasHeart" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-eq (java-field "style") (java-sget "RATING_HEART"))
                        (dex-if-eqz (dex-cmpl-float (java-field "value") (dex-const-float #x3F800000)))))))
  (:method "isThumbUp" "()Z" () (:public)
    (java-return (b2i (and
                        (dex-if-eq (java-field "style") (java-sget "RATING_THUMB_UP_DOWN"))
                        (dex-if-eqz (dex-cmpl-float (java-field "value") (dex-const-float #x3F800000)))))))
  (:method "getStarRating" "()F" () (:public)
    (java-return (if (and
                       (or
                         (or
                           (dex-if-eq (java-field "style") (java-sget "RATING_3_STARS"))
                           (dex-if-eq (java-field "style") (java-sget "RATING_4_STARS")))
                         (dex-if-eq (java-field "style") (java-sget "RATING_5_STARS")))
                       (dex-if-nez (java-self "isRated" this)))
                   (java-field "value")
                   (dex-neg-float (dex-const-float #x3F800000)))))
  (:method "getPercentRating" "()F" () (:public)
    (java-return (if (and
                       (dex-if-eq (java-field "style") (java-sget "RATING_PERCENTAGE"))
                       (dex-if-nez (java-self "isRated" this)))
                   (java-field "value")
                   (dex-neg-float (dex-const-float #x3F800000)))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Rating:style=" ("I" (java-field "style")) " rating="
                   ("~String;" (if (dex-if-ltz (dex-cmpg-float (java-field "value") (dex-const-float #x0)))
                                 (dex-const-string "unrated")
                                 (dex-invoke-static "~String;" "valueOf" "(F)~String;" (java-field "value")))))))
  (:get "describeContents" "style")
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "style"))
    (dex-invoke-virtual dest "~Parcel;" "writeFloat" "(F)V" (java-field "value")))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "CREATOR" (java-new "~Rating$1;" "()V"))))
(java-class "~Rating$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~Rating;" (in) (:public)
    (java-return (java-new "~Rating;" "(IF)V" (dex-invoke-virtual in "~Parcel;" "readInt" "()I")
                   (dex-invoke-virtual in "~Parcel;" "readFloat" "()F"))))
  (:method "newArray" "(I)[~Rating;" (size) (:public) (java-return (dex-new-array "[~Rating;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~Rating;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~Rating;"))
(java-class "~RemoteControlClient;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("PLAYSTATE_STOPPED" 1) ("PLAYSTATE_PAUSED" 2) ("PLAYSTATE_PLAYING" 3)
    ("PLAYSTATE_FAST_FORWARDING" 4) ("PLAYSTATE_REWINDING" 5) ("PLAYSTATE_SKIPPING_FORWARDS" 6)
    ("PLAYSTATE_SKIPPING_BACKWARDS" 7) ("PLAYSTATE_BUFFERING" 8) ("PLAYSTATE_ERROR" 9)
    ("FLAG_KEY_MEDIA_PREVIOUS" 1) ("FLAG_KEY_MEDIA_REWIND" 2) ("FLAG_KEY_MEDIA_PLAY" 4)
    ("FLAG_KEY_MEDIA_PLAY_PAUSE" 8) ("FLAG_KEY_MEDIA_PAUSE" 16) ("FLAG_KEY_MEDIA_STOP" 32)
    ("FLAG_KEY_MEDIA_FAST_FORWARD" 64) ("FLAG_KEY_MEDIA_NEXT" 128) ("FLAG_KEY_MEDIA_POSITION_UPDATE" 256)
    ("FLAG_KEY_MEDIA_RATING" 512))
  (:field "mediaButtonIntent" "~PendingIntent;" (:private :final))
  (:fields "I" (:private) "playbackState" "transportControlFlags")
  (:field "playbackPosition" "J" (:private))
  (:field "playbackSpeed" "F" (:private))
  (:field "metadataListener" "Landroid/media/RemoteControlClient$OnMetadataUpdateListener;" (:private))
  (:field "positionListener" "Landroid/media/RemoteControlClient$OnPlaybackPositionUpdateListener;" (:private))
  (:method "<init>" "(~PendingIntent;)V" (media-button-intent) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "playbackState" (java-sget "PLAYSTATE_STOPPED"))
    (java-set-field "playbackSpeed" (dex-const-float #x3F800000))
    (java-set-field "mediaButtonIntent" media-button-intent))
  (:method "<init>" "(~PendingIntent;~Looper;)V" (media-button-intent looper) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~PendingIntent;)V" media-button-intent))
  (:get "getMediaButtonIntent" "mediaButtonIntent")
  (:method "editMetadata" "(Z)~RemoteControlClient$MetadataEditor;" (start-empty) (:public)
    (java-return (java-new "~RemoteControlClient$MetadataEditor;" "(~RemoteControlClient;)V" this)))
  (:method "setPlaybackState" "(I)V" (state) (:public)
    (dex-invoke-virtual this :self "setPlaybackState" "(IJF)V" state (dex-int-to-long -1)
      (dex-const-float #x3F800000)))
  (:method "setPlaybackState" "(IJF)V" (state time-in-ms playback-speed) (:public)
    (java-set-field "playbackState" state)
    (java-set-field "playbackPosition" time-in-ms)
    (java-set-field "playbackSpeed" playback-speed))
  (:set "setTransportControlFlags" "transportControlFlags" transport-control-flags)
  (:set "setMetadataUpdateListener" "metadataListener" l)
  (:set "setPlaybackPositionUpdateListener" "positionListener" l)
  (:method "setOnGetPlaybackPositionListener"
      "(Landroid/media/RemoteControlClient$OnGetPlaybackPositionListener;)V" (l) (:public)))
(java-class "Landroid/media/RemoteControlClient$OnMetadataUpdateListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~RemoteControlClient;")
  (:method "onMetadataUpdate" "(I~Object;)V" (key new-value) (:public :abstract)))
(java-class "Landroid/media/RemoteControlClient$OnPlaybackPositionUpdateListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~RemoteControlClient;")
  (:method "onPlaybackPositionUpdate" "(J)V" (new-position-ms) (:public :abstract)))
(java-class "Landroid/media/RemoteControlClient$OnGetPlaybackPositionListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~RemoteControlClient;")
  (:method "onGetPlaybackPosition" "()J" () (:public :abstract)))
(java-class "~RemoteControlClient$MetadataEditor;"
  (:super "~MediaMetadataEditor;" :access (:public) :source t :outer "~RemoteControlClient;")
  (:field "this$0" "~RemoteControlClient;" (:final :synthetic))
  (:const "BITMAP_KEY_ARTWORK" 100)
  (:method "<init>" "(~RemoteControlClient;)V" (%outer) (:private :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~MediaMetadataEditor;" "<init>" "()V"))
  (:method "putString" "(I~String;)~RemoteControlClient$MetadataEditor;" (key value) (:public :synchronized)
    (dex-invoke-super this "~MediaMetadataEditor;" "putString" "(I~String;)~MediaMetadataEditor;" key value)
    (java-return this))
  (:method "putLong" "(IJ)~RemoteControlClient$MetadataEditor;" (key value) (:public :synchronized)
    (dex-invoke-super this "~MediaMetadataEditor;" "putLong" "(IJ)~MediaMetadataEditor;" key value)
    (java-return this))
  (:method "putBitmap" "(I~Bitmap;)~RemoteControlClient$MetadataEditor;" (key bitmap) (:public :synchronized)
    (dex-invoke-super this "~MediaMetadataEditor;" "putBitmap" "(I~Bitmap;)~MediaMetadataEditor;" key bitmap)
    (java-return this))
  (:method "putObject" "(I~Object;)~RemoteControlClient$MetadataEditor;" (key object) (:public :synchronized)
    (dex-invoke-super this "~MediaMetadataEditor;" "putObject" "(I~Object;)~MediaMetadataEditor;" key object)
    (java-return this))
  (:method "clear" "()V" () (:public :synchronized)
    (dex-invoke-super this "~MediaMetadataEditor;" "clear" "()V"))
  (:method "apply" "()V" () (:public :synchronized)
    (dex-iput-boolean this "~MediaMetadataEditor;" "mApplied" "Z" 1))
  (:bridge "putString" "(I~String;)~MediaMetadataEditor;" "(I~String;)~RemoteControlClient$MetadataEditor;")
  (:bridge "putLong" "(IJ)~MediaMetadataEditor;" "(IJ)~RemoteControlClient$MetadataEditor;")
  (:bridge "putBitmap" "(I~Bitmap;)~MediaMetadataEditor;" "(I~Bitmap;)~RemoteControlClient$MetadataEditor;")
  (:bridge "putObject" "(I~Object;)~MediaMetadataEditor;" "(I~Object;)~RemoteControlClient$MetadataEditor;"))
(java-class "Landroid/media/RingtoneManager;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("TYPE_RINGTONE" 1) ("TYPE_NOTIFICATION" 2) ("TYPE_ALARM" 4) ("TYPE_ALL" 7))
  (:field "ACTION_RINGTONE_PICKER" "~String;" (:public :static :final)
    (dex-const-string "android.intent.action.RINGTONE_PICKER"))
  (:field "EXTRA_RINGTONE_TYPE" "~String;" (:public :static :final)
    (dex-const-string "android.intent.extra.ringtone.TYPE"))
  (:field "EXTRA_RINGTONE_PICKED_URI" "~String;" (:public :static :final)
    (dex-const-string "android.intent.extra.ringtone.PICKED_URI"))
  (:super-init "()V" ())
  (:method "getDefaultUri" "(I)~Uri;" (type) (:public :static)
    (java-return (block switch-1
                   (let ((%switch-2 (dex-and-int type (java-sget "TYPE_ALL"))))
                     (tagbody
                       (dex-sparse-switch %switch-2 ((1) case-3) ((2) case-4) ((4) case-5) (:default case-6))
                       case-3
                       (return-from switch-1 (dex-sget-object "~Settings$System;" "DEFAULT_RINGTONE_URI"
                                               "~Uri;"))
                       case-4
                       (return-from switch-1 (dex-sget-object "~Settings$System;" "DEFAULT_NOTIFICATION_URI"
                                               "~Uri;"))
                       case-5
                       (return-from switch-1 (dex-sget-object "~Settings$System;" "DEFAULT_ALARM_ALERT_URI"
                                               "~Uri;"))
                       case-6
                       (return-from switch-1 0))))))
  (:method "getDefaultType" "(~Uri;)I" (default-ringtone-uri) (:public :static)
    (when (dex-if-nez (dex-invoke-virtual (dex-sget-object "~Settings$System;" "DEFAULT_RINGTONE_URI" "~Uri;")
                        "~Uri;" "equals" "(~Object;)Z" default-ringtone-uri))
      (java-return (java-sget "TYPE_RINGTONE")))
    (when (dex-if-nez (dex-invoke-virtual
                        (dex-sget-object "~Settings$System;" "DEFAULT_NOTIFICATION_URI" "~Uri;") "~Uri;"
                        "equals" "(~Object;)Z" default-ringtone-uri))
      (java-return (java-sget "TYPE_NOTIFICATION")))
    (when (dex-if-nez (dex-invoke-virtual
                        (dex-sget-object "~Settings$System;" "DEFAULT_ALARM_ALERT_URI" "~Uri;") "~Uri;"
                        "equals" "(~Object;)Z" default-ringtone-uri))
      (java-return (java-sget "TYPE_ALARM")))
    (java-return -1))
  (:method "isDefault" "(~Uri;)Z" (ringtone-uri) (:public :static)
    (java-return (b2i (dex-if-ne (java-static "getDefaultType" ringtone-uri) -1)))))
(java-class "~SoundPool;"
  (:super "~Object;" :access (:public) :source t)
  (:field "handler" "~Handler;" (:private :final))
  (:field "maxStreams" "I" (:private :final))
  (:field "loader" "~ExecutorService;" (:private :final))
  (:field "sounds" "~HashMap;" (:private :final))
  (:fields "~ArrayList;" (:private :final) "streams" "autoPaused")
  (:field "listener" "~SoundPool$OnLoadCompleteListener;" (:private))
  (:field "nextSample" "I" (:private))
  (:field "released" "Z" (:private))
  (:method "<init>" "(III)V" (max-streams stream-type src-quality) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(I~AudioAttributes;)V" max-streams
      (dex-invoke-virtual (java-new "~AudioAttributes$Builder;" "()V") "~AudioAttributes$Builder;" "build"
        "()~AudioAttributes;")))
  (:method "<init>" "(I~AudioAttributes;)V" (max-streams attributes) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "loader" (dex-invoke-static "~Executors;" "newSingleThreadExecutor"
                               "(~ThreadFactory;)~ExecutorService;"
                               (dex-invoke-custom "~ThreadFactory;" "newThread" "(~Runnable;)~Thread;"
                                 (:invoke-static :self "lambda$new$0" "(~Runnable;)~Thread;"))))
    (java-set-field "sounds" (java-new "~HashMap;" "()V"))
    (java-set-field "streams" (java-new "~ArrayList;" "()V"))
    (java-set-field "autoPaused" (java-new "~ArrayList;" "()V"))
    (java-set-field "nextSample" 1)
    (java-set-field "maxStreams" max-streams)
    (let ((looper (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")))
      (java-set-field "handler"
        (java-new "~Handler;" "(~Looper;)V"
          (if (dex-if-nez looper) looper (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))))
  (:set "setOnLoadCompleteListener" "listener" listener)
  (:method "load" "(~SoundPool$Source;)I" (source) (:private :synchronized)
    (when (dex-if-nez (java-field "released")) (java-return 0))
    (let ((id (let* ((%old-1 (java-field "nextSample")) (%new-2 (dex-add-int %old-1 1)))
                (java-set-field "nextSample" %new-2)
                %old-1)))
      (dex-invoke-interface (java-field "loader") "~ExecutorService;" "execute" "(~Runnable;)V"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-direct :self "lambda$load$1" "(~SoundPool$Source;I)V") this source id))
      (java-return id)))
  (:method "load" "(~String;I)I" (path priority) (:public)
    (java-return (dex-invoke-direct this :self "load" "(~SoundPool$Source;)I"
                   (dex-invoke-custom "~SoundPool$Source;" "read" "()[B"
                     (:invoke-static :self "lambda$load$3" "(~String;)[B") path))))
  (:method "load" "(~Context;II)I" (context res-id priority) (:public)
    (java-return (dex-invoke-direct this :self "load" "(~SoundPool$Source;)I"
                   (dex-invoke-custom "~SoundPool$Source;" "read" "()[B"
                     (:invoke-static :self "lambda$load$4" "(~Context;I)[B") context res-id))))
  (:method "load" "(~AssetFileDescriptor;I)I" (afd priority) (:public)
    (when (dex-if-eqz afd) (java-return 0))
    (let ((fd (dex-invoke-virtual afd "~AssetFileDescriptor;" "getFileDescriptor" "()~FileDescriptor;")))
      (let ((offset (dex-invoke-virtual afd "~AssetFileDescriptor;" "getStartOffset" "()J")))
        (let ((length (dex-invoke-virtual afd "~AssetFileDescriptor;" "getLength" "()J")))
          (let ((data 0))
            (dex-try
              (setq data (dex-invoke-static "~Audio;" "read" "(~FileDescriptor;JJ)[B" fd offset length))
              (:catch ("~IOException;") e (setq data (dex-new-array "[B" 0))))
            (let ((bytes data))
              (java-return (dex-invoke-direct this :self "load" "(~SoundPool$Source;)I"
                             (dex-invoke-custom "~SoundPool$Source;" "read" "()[B"
                               (:invoke-static :self "lambda$load$5" "([B)[B") bytes)))))))))
  (:method "load" "(~FileDescriptor;JJI)I" (fd offset length priority) (:public)
    (let ((data 0))
      (dex-try
        (setq data (dex-invoke-static "~Audio;" "read" "(~FileDescriptor;JJ)[B" fd offset length))
        (:catch ("~IOException;") e (setq data (dex-new-array "[B" 0))))
      (let ((bytes data))
        (java-return (dex-invoke-direct this :self "load" "(~SoundPool$Source;)I"
                       (dex-invoke-custom "~SoundPool$Source;" "read" "()[B"
                         (:invoke-static :self "lambda$load$6" "([B)[B") bytes))))))
  (:method "unload" "(I)Z" (sound-id) (:public :synchronized)
    (let ((sound (dex-check-cast "~Long;" (dex-invoke-virtual (java-field "sounds") "~HashMap;" "remove"
                                            "(~Object;)~Object;" (dex-invoke-static "~Integer;" "valueOf"
                                                                   "(I)~Integer;" sound-id)))))
      (when (dex-if-eqz sound) (java-return 0))
      (dex-invoke-static "~Audio;" "nativeUnload" "(J)V" (dex-invoke-virtual sound "~Long;" "longValue" "()J"))
      (java-return 1)))
  (:method "play" "(IFFIIF)I" (sound-id left-volume right-volume priority loop rate) (:public :synchronized)
    (let ((sound (if (dex-if-nez (java-field "released"))
                   0
                   (dex-check-cast "~Long;" (dex-invoke-virtual (java-field "sounds") "~HashMap;" "get"
                                              "(~Object;)~Object;" (dex-invoke-static "~Integer;" "valueOf"
                                                                     "(I)~Integer;" sound-id))))))
      (when (dex-if-eqz sound) (java-return 0))
      (dex-invoke-virtual (java-field "streams") "~ArrayList;" "removeIf" "(~Predicate;)Z"
        (dex-invoke-custom "~Predicate;" "test" "(~Object;)Z"
          (:invoke-static :self "lambda$play$7" "(~Integer;)Z")))
      (java-loop ((dex-if-ge (dex-invoke-virtual (java-field "streams") "~ArrayList;" "size" "()I")
                    (java-field "maxStreams")))
        (dex-invoke-static "~Audio;" "set" "(II)V"
          (dex-invoke-virtual
            (dex-check-cast "~Integer;"
              (dex-invoke-virtual (java-field "streams") "~ArrayList;" "remove" "(I)~Object;" 0)) "~Integer;"
            "intValue" "()I") (dex-sget "~Audio;" "STOP" "I")))
      (let ((r (if (dex-if-ltz (dex-cmpg-float rate (dex-const-float #x3F000000)))
                 (dex-const-float #x3F000000)
                 (if (dex-if-gtz (dex-cmpl-float rate (dex-const-float #x40000000)))
                   (dex-const-float #x40000000)
                   rate))))
        (let ((stream (dex-invoke-static "~Audio;" "nativePlay" "(JFFIF)I"
                        (dex-invoke-virtual sound "~Long;" "longValue" "()J")
                        (dex-invoke-static "~Audio;" "volume" "(F)F" left-volume)
                        (dex-invoke-static "~Audio;" "volume" "(F)F" right-volume) loop r)))
          (when (dex-if-nez stream)
            (dex-invoke-virtual (java-field "streams") "~ArrayList;" "add" "(~Object;)Z"
              (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" stream)))
          (java-return stream)))))
  (:method "pause" "(I)V" (stream-id) (:public)
    (dex-invoke-static "~Audio;" "set" "(II)V" stream-id (dex-sget "~Audio;" "PAUSE" "I")))
  (:method "resume" "(I)V" (stream-id) (:public)
    (dex-invoke-static "~Audio;" "set" "(II)V" stream-id (dex-sget "~Audio;" "RESUME" "I")))
  (:method "autoPause" "()V" () (:public :synchronized)
    (let ((%iterator-3 (dex-invoke-virtual (java-field "streams") "~ArrayList;" "iterator" "()~Iterator;"))
          (s 0))
      (block break-1
        (loop
          (unless (dex-if-nez (dex-invoke-interface %iterator-3 "~Iterator;" "hasNext" "()Z"))
            (return-from break-1))
          (setq s (dex-invoke-virtual
                    (dex-check-cast "~Integer;"
                      (dex-invoke-interface %iterator-3 "~Iterator;" "next" "()~Object;")) "~Integer;"
                    "intValue" "()I"))
          (block continue-2
            (when (dex-if-gez (dex-cmp-long (dex-invoke-static "~Audio;" "nativePosition" "(I[Z)J" s 0)
                                (dex-int-to-long 0)))
              (progn
                (dex-invoke-static "~Audio;" "set" "(II)V" s (dex-sget "~Audio;" "PAUSE" "I"))
                (dex-invoke-virtual (java-field "autoPaused") "~ArrayList;" "add" "(~Object;)Z"
                  (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" s)))))))))
  (:method "autoResume" "()V" () (:public :synchronized)
    (let ((%iterator-3 (dex-invoke-virtual (java-field "autoPaused") "~ArrayList;" "iterator" "()~Iterator;"))
          (s 0))
      (block break-1
        (loop
          (unless (dex-if-nez (dex-invoke-interface %iterator-3 "~Iterator;" "hasNext" "()Z"))
            (return-from break-1))
          (setq s (dex-invoke-virtual
                    (dex-check-cast "~Integer;"
                      (dex-invoke-interface %iterator-3 "~Iterator;" "next" "()~Object;")) "~Integer;"
                    "intValue" "()I"))
          (block continue-2 (dex-invoke-static "~Audio;" "set" "(II)V" s (dex-sget "~Audio;" "RESUME" "I"))))))
    (dex-invoke-virtual (java-field "autoPaused") "~ArrayList;" "clear" "()V"))
  (:method "stop" "(I)V" (stream-id) (:public :synchronized)
    (dex-invoke-static "~Audio;" "set" "(II)V" stream-id (dex-sget "~Audio;" "STOP" "I"))
    (dex-invoke-virtual (java-field "streams") "~ArrayList;" "remove" "(~Object;)Z"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" stream-id)))
  (:method "setVolume" "(IFF)V" (stream-id left-volume right-volume) (:public)
    (dex-invoke-static "~Audio;" "set" "(IIDD)V" stream-id (dex-sget "~Audio;" "VOLUME" "I")
      (dex-float-to-double (dex-invoke-static "~Audio;" "volume" "(F)F" left-volume))
      (dex-float-to-double (dex-invoke-static "~Audio;" "volume" "(F)F" right-volume))))
  (:method "setPriority" "(II)V" (stream-id priority) (:public))
  (:method "setLoop" "(II)V" (stream-id loop) (:public)
    (dex-invoke-static "~Audio;" "set" "(IIDD)V" stream-id (dex-sget "~Audio;" "LOOPS" "I")
      (dex-int-to-double loop) (dex-int-to-double 0)))
  (:method "setRate" "(IF)V" (stream-id rate) (:public)
    (dex-invoke-static "~Audio;" "set" "(IIDD)V" stream-id (dex-sget "~Audio;" "RATE" "I")
      (dex-float-to-double (if (dex-if-ltz (dex-cmpg-float rate (dex-const-float #x3F000000)))
                             (dex-const-float #x3F000000)
                             (if (dex-if-gtz (dex-cmpl-float rate (dex-const-float #x40000000)))
                               (dex-const-float #x40000000)
                               rate))) (dex-int-to-double 0)))
  (:method "release" "()V" () (:public :synchronized)
    (java-set-field "released" 1)
    (let ((%iterator-3 (dex-invoke-virtual (java-field "streams") "~ArrayList;" "iterator" "()~Iterator;"))
          (s 0))
      (block break-1
        (loop
          (unless (dex-if-nez (dex-invoke-interface %iterator-3 "~Iterator;" "hasNext" "()Z"))
            (return-from break-1))
          (setq s (dex-invoke-virtual
                    (dex-check-cast "~Integer;"
                      (dex-invoke-interface %iterator-3 "~Iterator;" "next" "()~Object;")) "~Integer;"
                    "intValue" "()I"))
          (block continue-2 (dex-invoke-static "~Audio;" "set" "(II)V" s (dex-sget "~Audio;" "STOP" "I"))))))
    (dex-invoke-virtual (java-field "streams") "~ArrayList;" "clear" "()V")
    (let ((%iterator-6 (dex-invoke-interface
                         (dex-invoke-virtual (java-field "sounds") "~HashMap;" "values" "()~Collection;")
                         "~Collection;" "iterator" "()~Iterator;"))
          (sound 0))
      (block break-4
        (loop
          (unless (dex-if-nez (dex-invoke-interface %iterator-6 "~Iterator;" "hasNext" "()Z"))
            (return-from break-4))
          (setq sound (dex-invoke-virtual
                        (dex-check-cast "~Long;" (dex-invoke-interface %iterator-6 "~Iterator;" "next"
                                                   "()~Object;")) "~Long;" "longValue" "()J"))
          (block continue-5 (dex-invoke-static "~Audio;" "nativeUnload" "(J)V" sound)))))
    (dex-invoke-virtual (java-field "sounds") "~HashMap;" "clear" "()V")
    (dex-invoke-interface (java-field "loader") "~ExecutorService;" "shutdown" "()V"))
  (:method "lambda$new$0" "(~Runnable;)~Thread;" (r) (:private :static :synthetic)
    (let ((t% (java-new "~Thread;" "(~Runnable;~String;)V" r (dex-const-string "SoundPool"))))
      (dex-invoke-virtual t% "~Thread;" "setDaemon" "(Z)V" 1)
      (java-return t%)))
  (:method "lambda$static$2" "(II)V" (id status) (:private :synthetic)
    (let ((l (java-field "listener")))
      (when (and (dex-if-nez l) (not (dex-if-nez (java-field "released"))))
        (dex-invoke-interface l "~SoundPool$OnLoadCompleteListener;" "onLoadComplete" "(~SoundPool;II)V" this
          id status))))
  (:method "lambda$load$1" "(~SoundPool$Source;I)V" (source id) (:private :synthetic)
    (let ((sound (dex-int-to-long 0)))
      (dex-try
        (setq sound (dex-invoke-static "~Audio;" "nativeLoad" "([B)J"
                      (dex-invoke-interface source "~SoundPool$Source;" "read" "()[B")))
        (:catch ("~IOException;" "Ljava/lang/RuntimeException;") e
          (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "SoundPool")
            (java-string "cannot load sound " ("I" id) ": " ("~Object;" e)))))
      (let ((status (if (dex-if-nez (dex-cmp-long sound (dex-int-to-long 0))) 0 1)))
        (let ((%monitor-1 this))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (if (or
                  (dex-if-nez (java-field "released"))
                  (dex-if-eqz (dex-cmp-long sound (dex-int-to-long 0))))
              (when (dex-if-nez (dex-cmp-long sound (dex-int-to-long 0)))
                (dex-invoke-static "~Audio;" "nativeUnload" "(J)V" sound))
              (dex-check-cast "~Long;" (dex-invoke-virtual (java-field "sounds") "~HashMap;" "put"
                                         "(~Object;~Object;)~Object;"
                                         (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" id)
                                         (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" sound))))
            (dex-monitor-exit %monitor-1)))
        (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
          (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$static$2" "(II)V") this id
            status)))))
  (:method "lambda$load$3" "(~String;)[B" (path) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Audio;" "read" "(~String;)[B" path)))
  (:method "lambda$load$4" "(~Context;I)[B" (context res-id) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Audio;" "read" "(~Context;I)[B" context res-id)))
  (:method "lambda$load$5" "([B)[B" (bytes) (:private :static :synthetic) (java-return bytes))
  (:method "lambda$load$6" "([B)[B" (bytes) (:private :static :synthetic) (java-return bytes))
  (:method "lambda$play$7" "(~Integer;)Z" (s) (:private :static :synthetic)
    (java-return (b2i (dex-if-ltz (dex-cmp-long
                                    (dex-invoke-static "~Audio;" "nativePosition" "(I[Z)J"
                                      (dex-invoke-virtual s "~Integer;" "intValue" "()I") 0)
                                    (dex-int-to-long 0)))))))
(java-class "~SoundPool$OnLoadCompleteListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~SoundPool;")
  (:method "onLoadComplete" "(~SoundPool;II)V" (sound-pool sample-id status) (:public :abstract)))
(java-class "~SoundPool$Builder;"
  (:super "~Object;" :access (:public :static) :source t :outer "~SoundPool;")
  (:field "maxStreams" "I" (:private))
  (:field "attributes" "~AudioAttributes;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "maxStreams" 1))
  (:method "setMaxStreams" "(I)~SoundPool$Builder;" (max-streams) (:public)
    (when (dex-if-lez max-streams)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Strictly positive value required for the maximum number of streams"))))
    (java-set-field "maxStreams" max-streams)
    (java-return this))
  (:method "setAudioAttributes" "(~AudioAttributes;)~SoundPool$Builder;" (attributes) (:public)
    (when (dex-if-eqz attributes)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Invalid null AudioAttributes"))))
    (java-set-field "attributes" attributes)
    (java-return this))
  (:method "setAudioSessionId" "(I)~SoundPool$Builder;" (session-id) (:public) (java-return this))
  (:method "setContext" "(~Context;)~SoundPool$Builder;" (context) (:public) (java-return this))
  (:method "build" "()~SoundPool;" () (:public)
    (java-return (java-new "~SoundPool;" "(I~AudioAttributes;)V" (java-field "maxStreams")
                   (if (dex-if-nez (java-field "attributes"))
                     (java-field "attributes")
                     (dex-invoke-virtual (java-new "~AudioAttributes$Builder;" "()V")
                       "~AudioAttributes$Builder;" "build" "()~AudioAttributes;"))))))
(java-class "~SoundPool$Source;"
  (:super "~Object;" :access (:private :static :abstract :interface) :source t :outer "~SoundPool;")
  (:method "read" "()[B" () (:public :abstract)))
(java-class "Landroid/media/ThumbnailUtils;"
  (:super "~Object;" :access (:public) :source t)
  (:const "OPTIONS_RECYCLE_INPUT" 2)
  (:super-init "()V" ())
  (:method "createVideoThumbnail" "(~String;I)~Bitmap;" (file-path kind) (:public :static) (java-return 0))
  (:method "createVideoThumbnail" "(~File;~Size;~CancellationSignal;)~Bitmap;" (file size signal)
      (:public :static)
    (when (dex-if-nez signal) (dex-invoke-virtual signal "~CancellationSignal;" "throwIfCanceled" "()V"))
    (dex-throw (java-new "~IOException;" "(~String;)V"
                 (java-string "snx: no video decoder for " ("~Object;" file))))))
(java-class "~VolumeProvider;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:consts ("VOLUME_CONTROL_FIXED" 0) ("VOLUME_CONTROL_RELATIVE" 1) ("VOLUME_CONTROL_ABSOLUTE" 2))
  (:fields "I" (:private :final) "control" "maxVolume")
  (:field "controlId" "~String;" (:private :final))
  (:field "currentVolume" "I" (:private))
  (:method "<init>" "(III)V" (volume-control max-volume current-volume) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(III~String;)V" volume-control max-volume current-volume 0))
  (:method "<init>" "(III~String;)V" (volume-control max-volume current-volume volume-control-id)
      (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "control" volume-control)
    (java-set-field "maxVolume" max-volume)
    (java-set-field "currentVolume" current-volume)
    (java-set-field "controlId" volume-control-id))
  (:get "getVolumeControl" "control" (:public :final))
  (:get "getMaxVolume" "maxVolume" (:public :final))
  (:get "getCurrentVolume" "currentVolume" (:public :final))
  (:get "getVolumeControlId" "controlId" (:public :final))
  (:set "setCurrentVolume" "currentVolume" current-volume (:public :final))
  (:method "onSetVolumeTo" "(I)V" (volume) (:public))
  (:method "onAdjustVolume" "(I)V" (direction) (:public)))
(java-class "~MediaBrowser;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "EXTRA_PAGE" "~String;" (:public :static :final)
    (dex-const-string "android.media.browse.extra.PAGE"))
  (:field "EXTRA_PAGE_SIZE" "~String;" (:public :static :final)
    (dex-const-string "android.media.browse.extra.PAGE_SIZE"))
  (:field "DISCONNECTED" "I" (:private :static :final) 0)
  (:field "CONNECTING" "I" (:private :static :final) 1)
  (:field "serviceComponent" "~ComponentName;" (:private :final))
  (:field "callback" "~MediaBrowser$ConnectionCallback;" (:private :final))
  (:field "handler" "~Handler;" (:private :final))
  (:field "state" "I" (:private))
  (:method "<init>" "(~Context;~ComponentName;~MediaBrowser$ConnectionCallback;~Bundle;)V"
      (context service-component callback root-hints) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "state" (java-sget "DISCONNECTED"))
    (when (dex-if-eqz context)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "context must not be null"))))
    (when (dex-if-eqz service-component)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "service component must not be null"))))
    (when (dex-if-eqz callback)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "connection callback must not be null"))))
    (java-set-field "serviceComponent" service-component)
    (java-set-field "callback" callback)
    (let ((looper (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")))
      (java-set-field "handler"
        (java-new "~Handler;" "(~Looper;)V"
          (if (dex-if-nez looper) looper (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))))
  (:method "connect" "()V" () (:public)
    (when (dex-if-ne (java-field "state") (java-sget "DISCONNECTED"))
      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                   (java-string "connect() called while neither disconnecting nor disconnected (state="
                     ("I" (java-field "state")) ")"))))
    (java-set-field "state" (java-sget "CONNECTING"))
    (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$connect$0" "()V") this)))
  (:method "disconnect" "()V" () (:public) (java-set-field "state" (java-sget "DISCONNECTED")))
  (:method "isConnected" "()Z" () (:public) (java-return 0))
  (:method "getServiceComponent" "()~ComponentName;" () (:public)
    (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                 (java-string "getServiceComponent() called while not connected (state="
                   ("I" (java-field "state")) ")"))))
  (:method "getRoot" "()~String;" () (:public)
    (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                 (java-string "getRoot() called while not connected(state=" ("I" (java-field "state")) ")"))))
  (:method "getExtras" "()~Bundle;" () (:public)
    (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                 (java-string "getExtras() called while not connected (state=" ("I" (java-field "state")) ")"))))
  (:method "getSessionToken" "()~MediaSession$Token;" () (:public)
    (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                 (java-string "getSessionToken() called while not connected(state=" ("I" (java-field "state"))
                   ")"))))
  (:method "subscribe" "(~String;~MediaBrowser$SubscriptionCallback;)V" (parent-id callback) (:public)
    (dex-invoke-virtual this :self "subscribe" "(~String;~Bundle;~MediaBrowser$SubscriptionCallback;)V"
      parent-id 0 callback))
  (:method "subscribe" "(~String;~Bundle;~MediaBrowser$SubscriptionCallback;)V" (parent-id options callback)
      (:public)
    (when (or (dex-if-eqz parent-id) (dex-if-nez (dex-invoke-virtual parent-id "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "parentId cannot be empty."))))
    (when (dex-if-eqz callback)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "callback cannot be null")))))
  (:method "unsubscribe" "(~String;)V" (parent-id) (:public)
    (when (or (dex-if-eqz parent-id) (dex-if-nez (dex-invoke-virtual parent-id "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "parentId cannot be empty.")))))
  (:method "unsubscribe" "(~String;~MediaBrowser$SubscriptionCallback;)V" (parent-id callback) (:public)
    (when (or (dex-if-eqz parent-id) (dex-if-nez (dex-invoke-virtual parent-id "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "parentId cannot be empty."))))
    (when (dex-if-eqz callback)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "callback cannot be null")))))
  (:method "getItem" "(~String;~MediaBrowser$ItemCallback;)V" (media-id cb) (:public)
    (when (or (dex-if-eqz media-id) (dex-if-nez (dex-invoke-virtual media-id "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "mediaId cannot be empty."))))
    (when (dex-if-eqz cb)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "cb cannot be null."))))
    (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V"
        (:invoke-static :self "lambda$getItem$1" "(~MediaBrowser$ItemCallback;~String;)V") cb media-id)))
  (:method "lambda$connect$0" "()V" () (:private :synthetic)
    (when (dex-if-ne (java-field "state") (java-sget "CONNECTING")) (java-return))
    (java-set-field "state" (java-sget "DISCONNECTED"))
    (dex-invoke-virtual (java-field "callback") "~MediaBrowser$ConnectionCallback;" "onConnectionFailed" "()V"))
  (:method "lambda$getItem$1" "(~MediaBrowser$ItemCallback;~String;)V" (cb media-id)
      (:private :static :synthetic)
    (dex-invoke-virtual cb "~MediaBrowser$ItemCallback;" "onError" "(~String;)V" media-id)))
(java-class "~MediaBrowser$MediaItem;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :static) :source t :outer "~MediaBrowser;")
  (:consts ("FLAG_BROWSABLE" 1) ("FLAG_PLAYABLE" 2))
  (:field "flags" "I" (:private :final))
  (:field "description" "~MediaDescription;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~MediaDescription;I)V" (description flags) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-eqz description)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "description cannot be null"))))
    (when (or
            (dex-if-eqz (dex-invoke-virtual description "~MediaDescription;" "getMediaId" "()~String;"))
            (dex-if-nez (dex-invoke-virtual
                          (dex-invoke-virtual description "~MediaDescription;" "getMediaId" "()~String;")
                          "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "description must have a non-empty media id"))))
    (java-set-field "flags" flags)
    (java-set-field "description" description))
  (:get "getFlags" "flags")
  (:method "isBrowsable" "()Z" () (:public)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "FLAG_BROWSABLE"))))))
  (:method "isPlayable" "()Z" () (:public)
    (java-return (b2i (dex-if-nez (dex-and-int (java-field "flags") (java-sget "FLAG_PLAYABLE"))))))
  (:get "getDescription" "description")
  (:delegate "getMediaId" "()~String;" () "description")
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "MediaItem{mFlags=" ("I" (java-field "flags")) ", mDescription="
                   ("~Object;" (java-field "description")) "}")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-virtual out "~Parcel;" "writeInt" "(I)V" (java-field "flags"))
    (dex-invoke-virtual (java-field "description") "~MediaDescription;" "writeToParcel" "(~Parcel;I)V" out
      flags))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~MediaBrowser$MediaItem$1;" "()V"))))
(java-class "~MediaBrowser$MediaItem$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~MediaBrowser$MediaItem;" (in) (:public)
    (let ((f (dex-invoke-virtual in "~Parcel;" "readInt" "()I")))
      (java-return (java-new "~MediaBrowser$MediaItem;" "(~MediaDescription;I)V"
                     (dex-check-cast "~MediaDescription;"
                       (dex-invoke-interface
                         (dex-sget-object "~MediaDescription;" "CREATOR" "~Parcelable$Creator;")
                         "~Parcelable$Creator;" "createFromParcel" "(~Parcel;)~Object;" in)) f))))
  (:method "newArray" "(I)[~MediaBrowser$MediaItem;" (size) (:public)
    (java-return (dex-new-array "[~MediaBrowser$MediaItem;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~MediaBrowser$MediaItem;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~MediaBrowser$MediaItem;"))
(java-class "~MediaBrowser$ConnectionCallback;"
  (:super "~Object;" :access (:public :static) :source t :outer "~MediaBrowser;")
  (:super-init "()V" ())
  (:method "onConnected" "()V" () (:public))
  (:method "onConnectionSuspended" "()V" () (:public))
  (:method "onConnectionFailed" "()V" () (:public)))
(java-class "~MediaBrowser$SubscriptionCallback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~MediaBrowser;")
  (:super-init "()V" ())
  (:method "onChildrenLoaded" "(~String;~List;)V" (parent-id children) (:public))
  (:method "onChildrenLoaded" "(~String;~List;~Bundle;)V" (parent-id children options) (:public))
  (:method "onError" "(~String;)V" (parent-id) (:public))
  (:method "onError" "(~String;~Bundle;)V" (parent-id options) (:public)))
(java-class "~MediaBrowser$ItemCallback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~MediaBrowser;")
  (:super-init "()V" ())
  (:method "onItemLoaded" "(~MediaBrowser$MediaItem;)V" (item) (:public))
  (:method "onError" "(~String;)V" (media-id) (:public)))
(java-class "Landroid/media/projection/MediaProjectionManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" ())
  (:method "createScreenCaptureIntent" "()~Intent;" () (:public)
    (java-return (dex-invoke-virtual (java-new "~Intent;" "()V") "~Intent;" "setClassName"
                   "(~String;~String;)~Intent;" (dex-const-string "com.android.systemui")
                   (dex-const-string
                     "com.android.systemui.mediaprojection.permission.MediaProjectionPermissionActivity")))))
(java-class "~MediaController;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "session" "~MediaSession;" (:private :final))
  (:field "transportControls" "~MediaController$TransportControls;" (:private :final))
  (:method "<init>" "(~Context;~MediaSession$Token;)V" (context token) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "transportControls"
      (java-new "~MediaController$TransportControls;" "(~MediaController;)V" this))
    (when (dex-if-eqz context)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "context shouldn't be null"))))
    (when (dex-if-eqz token)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "token shouldn't be null"))))
    (java-set-field "session" (dex-iget-object token "~MediaSession$Token;" "session" "~MediaSession;")))
  (:get "getTransportControls" "transportControls")
  (:method "isMediaKey" "(I)Z" (key-code) (:private :static)
    (java-return (block switch-1
                   (let ((%switch-2 key-code))
                     (tagbody
                       (dex-sparse-switch %switch-2 ((79 85 86 87 88 89 90 126 127 130) case-3)
                         (:default case-4))
                       case-3
                       (return-from switch-1 1)
                       case-4
                       (return-from switch-1 0))))))
  (:method "dispatchMediaButtonEvent" "(~KeyEvent;)Z" (key-event) (:public)
    (when (dex-if-eqz key-event)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "KeyEvent may not be null"))))
    (when (not (dex-if-nez (java-static "isMediaKey"
                             (dex-invoke-virtual key-event "~KeyEvent;" "getKeyCode" "()I"))))
      (java-return 0))
    (let ((intent (dex-invoke-virtual
                    (java-new "~Intent;" "(~String;)V"
                      (dex-sget-object "~MediaSession;" "ACTION_MEDIA_BUTTON" "~String;")) "~Intent;"
                    "putExtra" "(~String;~Parcelable;)~Intent;"
                    (dex-sget-object "~MediaSession;" "EXTRA_KEY_EVENT" "~String;") key-event)))
      (dex-invoke-virtual (java-field "session") "~MediaSession;" "dispatch" "(~Consumer;)V"
        (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
          (:invoke-static :self "lambda$dispatchMediaButtonEvent$0" "(~Intent;~MediaSession$Callback;)V")
          intent))
      (java-return 1)))
  (:method "getPlaybackState" "()~PlaybackState;" () (:public)
    (java-return (dex-iget-object (java-field "session") "~MediaSession;" "state" "~PlaybackState;")))
  (:method "getMetadata" "()~MediaMetadata;" () (:public)
    (java-return (dex-iget-object (java-field "session") "~MediaSession;" "metadata" "~MediaMetadata;")))
  (:method "getQueue" "()~List;" () (:public)
    (java-return (dex-iget-object (java-field "session") "~MediaSession;" "queue" "~List;")))
  (:method "getQueueTitle" "()~CharSequence;" () (:public)
    (java-return (dex-iget-object (java-field "session") "~MediaSession;" "queueTitle" "~CharSequence;")))
  (:method "getExtras" "()~Bundle;" () (:public)
    (java-return (dex-iget-object (java-field "session") "~MediaSession;" "extras" "~Bundle;")))
  (:method "getRatingType" "()I" () (:public)
    (java-return (dex-iget (java-field "session") "~MediaSession;" "ratingType" "I")))
  (:method "getFlags" "()J" () (:public)
    (java-return (dex-iget-wide (java-field "session") "~MediaSession;" "flags" "J")))
  (:method "getPlaybackInfo" "()~MediaController$PlaybackInfo;" () (:public)
    (java-return (java-static "playbackInfo" (java-field "session"))))
  (:method "getSessionActivity" "()~PendingIntent;" () (:public)
    (java-return (dex-iget-object (java-field "session") "~MediaSession;" "sessionActivity" "~PendingIntent;")))
  (:method "getSessionToken" "()~MediaSession$Token;" () (:public)
    (java-return (dex-iget-object (java-field "session") "~MediaSession;" "token" "~MediaSession$Token;")))
  (:method "getPackageName" "()~String;" () (:public)
    (java-return (dex-invoke-virtual (java-field "session") "~MediaSession;" "packageName" "()~String;")))
  (:method "getTag" "()~String;" () (:public)
    (java-return (dex-iget-object (java-field "session") "~MediaSession;" "tag" "~String;")))
  (:method "getSessionInfo" "()~Bundle;" () (:public) (java-return (java-new "~Bundle;" "()V")))
  (:method "playbackInfo" "(~MediaSession;)~MediaController$PlaybackInfo;" (s) (:static)
    (let ((vp (dex-iget-object s "~MediaSession;" "volumeProvider" "~VolumeProvider;")))
      (when (dex-if-nez vp)
        (java-return (java-new "~MediaController$PlaybackInfo;" "(IIII~AudioAttributes;)V"
                       (dex-sget "~MediaController$PlaybackInfo;" "PLAYBACK_TYPE_REMOTE" "I")
                       (dex-invoke-virtual vp "~VolumeProvider;" "getVolumeControl" "()I")
                       (dex-invoke-virtual vp "~VolumeProvider;" "getMaxVolume" "()I")
                       (dex-invoke-virtual vp "~VolumeProvider;" "getCurrentVolume" "()I")
                       (dex-invoke-virtual
                         (dex-invoke-virtual (java-new "~AudioAttributes$Builder;" "()V")
                           "~AudioAttributes$Builder;" "setUsage" "(I)~AudioAttributes$Builder;"
                           (dex-sget "~AudioAttributes;" "USAGE_MEDIA" "I")) "~AudioAttributes$Builder;"
                         "build" "()~AudioAttributes;"))))
      (let ((am (java-new "~AudioManager;" "()V")))
        (let ((stream (dex-invoke-virtual
                        (dex-iget-object s "~MediaSession;" "localAttributes" "~AudioAttributes;")
                        "~AudioAttributes;" "getVolumeControlStream" "()I")))
          (java-return (java-new "~MediaController$PlaybackInfo;" "(IIII~AudioAttributes;)V"
                         (dex-sget "~MediaController$PlaybackInfo;" "PLAYBACK_TYPE_LOCAL" "I")
                         (dex-sget "~VolumeProvider;" "VOLUME_CONTROL_ABSOLUTE" "I")
                         (dex-invoke-virtual am "~AudioManager;" "getStreamMaxVolume" "(I)I" stream)
                         (dex-invoke-virtual am "~AudioManager;" "getStreamVolume" "(I)I" stream)
                         (dex-iget-object s "~MediaSession;" "localAttributes" "~AudioAttributes;")))))))
  (:method "setVolumeTo" "(II)V" (value flags) (:public)
    (let ((vp (dex-iget-object (java-field "session") "~MediaSession;" "volumeProvider" "~VolumeProvider;")))
      (if (dex-if-nez vp)
        (when (dex-if-eq (dex-invoke-virtual vp "~VolumeProvider;" "getVolumeControl" "()I")
                (dex-sget "~VolumeProvider;" "VOLUME_CONTROL_ABSOLUTE" "I"))
          (dex-invoke-virtual vp "~VolumeProvider;" "onSetVolumeTo" "(I)V" value))
        (dex-invoke-virtual (java-new "~AudioManager;" "()V") "~AudioManager;" "setStreamVolume" "(III)V"
          (dex-invoke-virtual
            (dex-iget-object (java-field "session") "~MediaSession;" "localAttributes" "~AudioAttributes;")
            "~AudioAttributes;" "getVolumeControlStream" "()I") value flags))))
  (:method "adjustVolume" "(II)V" (direction flags) (:public)
    (let ((vp (dex-iget-object (java-field "session") "~MediaSession;" "volumeProvider" "~VolumeProvider;")))
      (if (dex-if-nez vp)
        (when (dex-if-ne (dex-invoke-virtual vp "~VolumeProvider;" "getVolumeControl" "()I")
                (dex-sget "~VolumeProvider;" "VOLUME_CONTROL_FIXED" "I"))
          (dex-invoke-virtual vp "~VolumeProvider;" "onAdjustVolume" "(I)V" direction))
        (dex-invoke-virtual (java-new "~AudioManager;" "()V") "~AudioManager;" "adjustStreamVolume" "(III)V"
          (dex-invoke-virtual
            (dex-iget-object (java-field "session") "~MediaSession;" "localAttributes" "~AudioAttributes;")
            "~AudioAttributes;" "getVolumeControlStream" "()I") direction flags))))
  (:method "registerCallback" "(~MediaController$Callback;)V" (callback) (:public)
    (dex-invoke-virtual this :self "registerCallback" "(~MediaController$Callback;~Handler;)V" callback 0))
  (:method "registerCallback" "(~MediaController$Callback;~Handler;)V" (callback handler) (:public)
    (when (dex-if-eqz callback)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "callback must not be null"))))
    (let ((looper (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")))
      (let ((h (if (dex-if-nez handler)
                 handler
                 (java-new "~Handler;" "(~Looper;)V"
                   (if (dex-if-nez looper) looper (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))))
        (let ((%monitor-1 (dex-iget-object (java-field "session") "~MediaSession;" "controllerCallbacks"
                            "~ArrayList;")))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (progn
              (java-for-each (e "~ArrayList;"
                               (dex-iget-object (java-field "session") "~MediaSession;" "controllerCallbacks"
                                 "~ArrayList;") :as "[~Object;" :by dex-invoke-virtual)
                (when (dex-if-eq (dex-aget-object e 0) callback) (java-return)))
              (dex-invoke-virtual
                (dex-iget-object (java-field "session") "~MediaSession;" "controllerCallbacks" "~ArrayList;")
                "~ArrayList;" "add" "(~Object;)Z" (java-array "[~Object;" callback h)))
            (dex-monitor-exit %monitor-1))))))
  (:method "unregisterCallback" "(~MediaController$Callback;)V" (callback) (:public)
    (when (dex-if-eqz callback)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "callback must not be null"))))
    (let ((%monitor-1 (dex-iget-object (java-field "session") "~MediaSession;" "controllerCallbacks"
                        "~ArrayList;")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-virtual
          (dex-iget-object (java-field "session") "~MediaSession;" "controllerCallbacks" "~ArrayList;")
          "~ArrayList;" "removeIf" "(~Predicate;)Z"
          (dex-invoke-custom "~Predicate;" "test" "(~Object;)Z"
            (:invoke-static :self "lambda$unregisterCallback$1" "(~MediaController$Callback;[~Object;)Z")
            callback))
        (dex-monitor-exit %monitor-1))))
  (:method "sendCommand" "(~String;~Bundle;~ResultReceiver;)V" (command args cb) (:public)
    (when (or (dex-if-eqz command) (dex-if-nez (dex-invoke-virtual command "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "command cannot be null or empty"))))
    (dex-invoke-virtual (java-field "session") "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$sendCommand$2"
          "(~String;~Bundle;~ResultReceiver;~MediaSession$Callback;)V") command args cb)))
  (:method "lambda$dispatchMediaButtonEvent$0" "(~Intent;~MediaSession$Callback;)V" (intent cb)
      (:private :static :synthetic)
    (dex-invoke-virtual cb "~MediaSession$Callback;" "onMediaButtonEvent" "(~Intent;)Z" intent))
  (:method "lambda$unregisterCallback$1" "(~MediaController$Callback;[~Object;)Z" (callback e)
      (:private :static :synthetic)
    (java-return (b2i (dex-if-eq (dex-aget-object e 0) callback))))
  (:method "lambda$sendCommand$2" "(~String;~Bundle;~ResultReceiver;~MediaSession$Callback;)V"
      (command args cb c) (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onCommand" "(~String;~Bundle;~ResultReceiver;)V" command
      args cb)))
(java-class "~MediaController$Callback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~MediaController;")
  (:super-init "()V" ())
  (:method "onSessionDestroyed" "()V" () (:public))
  (:method "onSessionEvent" "(~String;~Bundle;)V" (event extras) (:public))
  (:method "onPlaybackStateChanged" "(~PlaybackState;)V" (state) (:public))
  (:method "onMetadataChanged" "(~MediaMetadata;)V" (metadata) (:public))
  (:method "onQueueChanged" "(~List;)V" (queue) (:public))
  (:method "onQueueTitleChanged" "(~CharSequence;)V" (title) (:public))
  (:method "onExtrasChanged" "(~Bundle;)V" (extras) (:public))
  (:method "onAudioInfoChanged" "(~MediaController$PlaybackInfo;)V" (info) (:public)))
(java-class "~MediaController$TransportControls;"
  (:super "~Object;" :access (:public :final) :source t :outer "~MediaController;")
  (:field "this$0" "~MediaController;" (:final :synthetic))
  (:method "<init>" "(~MediaController;)V" (%outer) (:private :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "prepare" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaSession$Callback;" "onPrepare" "()V"))))
  (:method "prepareFromMediaId" "(~String;~Bundle;)V" (media-id extras) (:public)
    (when (or (dex-if-eqz media-id) (dex-if-nez (dex-invoke-virtual media-id "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "You must specify a non-empty String for prepareFromMediaId."))))
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$prepareFromMediaId$0" "(~String;~Bundle;~MediaSession$Callback;)V")
        media-id extras)))
  (:method "prepareFromSearch" "(~String;~Bundle;)V" (query extras) (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$prepareFromSearch$1" "(~String;~Bundle;~MediaSession$Callback;)V") query
        extras)))
  (:method "prepareFromUri" "(~Uri;~Bundle;)V" (uri extras) (:public)
    (when (or
            (dex-if-eqz uri)
            (dex-if-nez (dex-invoke-virtual (dex-sget-object "~Uri;" "EMPTY" "~Uri;") "~Uri;" "equals"
                          "(~Object;)Z" uri)))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "You must specify a non-empty Uri for prepareFromUri."))))
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$prepareFromUri$2" "(~Uri;~Bundle;~MediaSession$Callback;)V") uri extras)))
  (:method "play" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaSession$Callback;" "onPlay" "()V"))))
  (:method "playFromMediaId" "(~String;~Bundle;)V" (media-id extras) (:public)
    (when (or (dex-if-eqz media-id) (dex-if-nez (dex-invoke-virtual media-id "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "You must specify a non-empty String for playFromMediaId."))))
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$playFromMediaId$3" "(~String;~Bundle;~MediaSession$Callback;)V")
        media-id extras)))
  (:method "playFromSearch" "(~String;~Bundle;)V" (query extras) (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$playFromSearch$4" "(~String;~Bundle;~MediaSession$Callback;)V") query
        extras)))
  (:method "playFromUri" "(~Uri;~Bundle;)V" (uri extras) (:public)
    (when (or
            (dex-if-eqz uri)
            (dex-if-nez (dex-invoke-virtual (dex-sget-object "~Uri;" "EMPTY" "~Uri;") "~Uri;" "equals"
                          "(~Object;)Z" uri)))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "You must specify a non-empty Uri for playFromUri."))))
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$playFromUri$5" "(~Uri;~Bundle;~MediaSession$Callback;)V") uri extras)))
  (:method "skipToQueueItem" "(J)V" (id) (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$skipToQueueItem$6" "(J~MediaSession$Callback;)V") id)))
  (:method "pause" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaSession$Callback;" "onPause" "()V"))))
  (:method "stop" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaSession$Callback;" "onStop" "()V"))))
  (:method "seekTo" "(J)V" (pos) (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$seekTo$7" "(J~MediaSession$Callback;)V") pos)))
  (:method "fastForward" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaSession$Callback;" "onFastForward" "()V"))))
  (:method "skipToNext" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaSession$Callback;" "onSkipToNext" "()V"))))
  (:method "rewind" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaSession$Callback;" "onRewind" "()V"))))
  (:method "skipToPrevious" "()V" () (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaSession$Callback;" "onSkipToPrevious" "()V"))))
  (:method "setRating" "(~Rating;)V" (rating) (:public)
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setRating$8" "(~Rating;~MediaSession$Callback;)V") rating)))
  (:method "setPlaybackSpeed" "(F)V" (speed) (:public)
    (when (dex-if-eqz (dex-cmpl-float speed (dex-const-float #x0)))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "speed must not be zero"))))
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setPlaybackSpeed$9" "(F~MediaSession$Callback;)V") speed)))
  (:method "sendCustomAction" "(~PlaybackState$CustomAction;~Bundle;)V" (custom-action args) (:public)
    (when (dex-if-eqz custom-action)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "CustomAction cannot be null."))))
    (dex-invoke-virtual this :self "sendCustomAction" "(~String;~Bundle;)V"
      (dex-invoke-virtual custom-action "~PlaybackState$CustomAction;" "getAction" "()~String;") args))
  (:method "sendCustomAction" "(~String;~Bundle;)V" (action args) (:public)
    (when (or (dex-if-eqz action) (dex-if-nez (dex-invoke-virtual action "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "CustomAction cannot be null."))))
    (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~MediaController;" "session" "~MediaSession;")
      "~MediaSession;" "dispatch" "(~Consumer;)V"
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$sendCustomAction$10" "(~String;~Bundle;~MediaSession$Callback;)V")
        action args)))
  (:method "lambda$prepareFromMediaId$0" "(~String;~Bundle;~MediaSession$Callback;)V" (media-id extras c)
      (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onPrepareFromMediaId" "(~String;~Bundle;)V" media-id
      extras))
  (:method "lambda$prepareFromSearch$1" "(~String;~Bundle;~MediaSession$Callback;)V" (query extras c)
      (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onPrepareFromSearch" "(~String;~Bundle;)V"
      (if (dex-if-nez query) query (dex-const-string "")) extras))
  (:method "lambda$prepareFromUri$2" "(~Uri;~Bundle;~MediaSession$Callback;)V" (uri extras c)
      (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onPrepareFromUri" "(~Uri;~Bundle;)V" uri extras))
  (:method "lambda$playFromMediaId$3" "(~String;~Bundle;~MediaSession$Callback;)V" (media-id extras c)
      (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onPlayFromMediaId" "(~String;~Bundle;)V" media-id extras))
  (:method "lambda$playFromSearch$4" "(~String;~Bundle;~MediaSession$Callback;)V" (query extras c)
      (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onPlayFromSearch" "(~String;~Bundle;)V"
      (if (dex-if-nez query) query (dex-const-string "")) extras))
  (:method "lambda$playFromUri$5" "(~Uri;~Bundle;~MediaSession$Callback;)V" (uri extras c)
      (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onPlayFromUri" "(~Uri;~Bundle;)V" uri extras))
  (:method "lambda$skipToQueueItem$6" "(J~MediaSession$Callback;)V" (id c) (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onSkipToQueueItem" "(J)V" id))
  (:method "lambda$seekTo$7" "(J~MediaSession$Callback;)V" (pos c) (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onSeekTo" "(J)V" pos))
  (:method "lambda$setRating$8" "(~Rating;~MediaSession$Callback;)V" (rating c) (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onSetRating" "(~Rating;)V" rating))
  (:method "lambda$setPlaybackSpeed$9" "(F~MediaSession$Callback;)V" (speed c) (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onSetPlaybackSpeed" "(F)V" speed))
  (:method "lambda$sendCustomAction$10" "(~String;~Bundle;~MediaSession$Callback;)V" (action args c)
      (:private :static :synthetic)
    (dex-invoke-virtual c "~MediaSession$Callback;" "onCustomAction" "(~String;~Bundle;)V" action args)))
(java-class "~MediaController$PlaybackInfo;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :static :final) :source t
    :outer "~MediaController;")
  (:consts ("PLAYBACK_TYPE_LOCAL" 1) ("PLAYBACK_TYPE_REMOTE" 2))
  (:fields "I" (:private :final) "type" "control" "max" "current")
  (:field "attributes" "~AudioAttributes;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(IIII~AudioAttributes;)V" (type control max current attributes) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "type" type)
    (java-set-field "control" control)
    (java-set-field "max" max)
    (java-set-field "current" current)
    (java-set-field "attributes" attributes))
  (:get "getPlaybackType" "type")
  (:get "getAudioAttributes" "attributes")
  (:get "getVolumeControl" "control")
  (:get "getMaxVolume" "max")
  (:get "getCurrentVolume" "current")
  (:method "getVolumeControlId" "()~String;" () (:public) (java-return 0))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~MediaController$PlaybackInfo$1;" "()V"))))
(java-class "~MediaController$PlaybackInfo$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~MediaController$PlaybackInfo;" (in) (:public)
    (java-return (dex-check-cast "~MediaController$PlaybackInfo;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~MediaController$PlaybackInfo;" (size) (:public)
    (java-return (dex-new-array "[~MediaController$PlaybackInfo;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~MediaController$PlaybackInfo;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~MediaController$PlaybackInfo;"))
(java-class "~MediaSession;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("FLAG_HANDLES_MEDIA_BUTTONS" 1) ("FLAG_HANDLES_TRANSPORT_CONTROLS" 2))
  (:field "ACTION_MEDIA_BUTTON" "~String;" (:static :final)
    (dex-const-string "android.intent.action.MEDIA_BUTTON"))
  (:field "EXTRA_KEY_EVENT" "~String;" (:static :final) (dex-const-string "android.intent.extra.KEY_EVENT"))
  (:field "context" "~Context;" (:private :final))
  (:field "tag" "~String;" (:final))
  (:field "token" "~MediaSession$Token;" (:final))
  (:field "callback" "~MediaSession$Callback;" (:private))
  (:field "callbackHandler" "~Handler;" (:private))
  (:fields "Z" (:private) "active" "released")
  (:field "controllerCallbacks" "~ArrayList;" (:final))
  (:field "metadata" "~MediaMetadata;")
  (:field "state" "~PlaybackState;")
  (:field "queue" "~List;")
  (:field "queueTitle" "~CharSequence;")
  (:field "extras" "~Bundle;")
  (:field "flags" "J")
  (:field "ratingType" "I")
  (:field "sessionActivity" "~PendingIntent;")
  (:field "localAttributes" "~AudioAttributes;")
  (:field "volumeProvider" "~VolumeProvider;")
  (:method "<init>" "(~Context;~String;)V" (context tag) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "token" (java-new "~MediaSession$Token;" "(~MediaSession;)V" this))
    (java-set-field "controllerCallbacks" (java-new "~ArrayList;" "()V"))
    (java-set-field "localAttributes"
      (dex-invoke-virtual
        (dex-invoke-virtual (java-new "~AudioAttributes$Builder;" "()V") "~AudioAttributes$Builder;"
          "setLegacyStreamType" "(I)~AudioAttributes$Builder;" (dex-sget "~AudioManager;" "STREAM_MUSIC" "I"))
        "~AudioAttributes$Builder;" "build" "()~AudioAttributes;"))
    (when (dex-if-eqz context)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "context cannot be null."))))
    (when (or (dex-if-eqz tag) (dex-if-nez (dex-invoke-virtual tag "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "tag cannot be null or empty"))))
    (java-set-field "context" context)
    (java-set-field "tag" tag))
  (:method "<init>" "(~Context;~String;~Bundle;)V" (context tag session-info) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~String;)V" context tag))
  (:method "packageName" "()~String;" () ()
    (java-return (dex-invoke-virtual (java-field "context") "~Context;" "getPackageName" "()~String;")))
  (:method "setCallback" "(~MediaSession$Callback;)V" (callback) (:public)
    (dex-invoke-virtual this :self "setCallback" "(~MediaSession$Callback;~Handler;)V" callback 0))
  (:method "setCallback" "(~MediaSession$Callback;~Handler;)V" (callback handler) (:public)
    (when (dex-if-nez (java-field "callback"))
      (let* ((%object-1 (java-field "callback")))
        (dex-iput-object %object-1 "~MediaSession$Callback;" "session" :self 0)))
    (java-set-field "callback" callback)
    (when (dex-if-nez callback) (dex-iput-object callback "~MediaSession$Callback;" "session" :self this))
    (let ((looper (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")))
      (java-set-field "callbackHandler"
        (if (dex-if-nez handler)
          handler
          (java-new "~Handler;" "(~Looper;)V"
            (if (dex-if-nez looper) looper (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))))))
  (:method "dispatch" "(~Consumer;)V" (call) ()
    (let ((cb (java-field "callback")))
      (when (or (dex-if-eqz cb) (dex-if-nez (java-field "released"))) (java-return))
      (dex-invoke-virtual (java-field "callbackHandler") "~Handler;" "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-direct :self "lambda$dispatch$0" "(~MediaSession$Callback;~Consumer;)V") this cb call))))
  (:method "notifyControllers" "(~Consumer;)V" (call) ()
    (let ((snapshot 0))
      (let ((%monitor-1 (java-field "controllerCallbacks")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (setq snapshot (java-new "~ArrayList;" "(~Collection;)V" (java-field "controllerCallbacks")))
          (dex-monitor-exit %monitor-1)))
      (java-for-each (e "~List;" snapshot :as "[~Object;")
        (let ((cb (dex-check-cast "~MediaController$Callback;" (dex-aget-object e 0))))
          (dex-invoke-virtual (dex-check-cast "~Handler;" (dex-aget-object e 1)) "~Handler;" "post"
            "(~Runnable;)Z" (dex-invoke-custom "~Runnable;" "run" "()V"
                              (:invoke-static :self "lambda$notifyControllers$1"
                                "(~Consumer;~MediaController$Callback;)V") call cb))))))
  (:set "setSessionActivity" "sessionActivity" pi%)
  (:method "setMediaButtonReceiver" "(~PendingIntent;)V" (mbr) (:public))
  (:method "setMediaButtonBroadcastReceiver" "(~ComponentName;)V" (broadcast-receiver) (:public))
  (:method "setFlags" "(I)V" (flags) (:public) (java-set-field "flags" (dex-int-to-long flags)))
  (:method "setPlaybackToLocal" "(~AudioAttributes;)V" (attributes) (:public)
    (when (dex-if-eqz attributes)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Attributes cannot be null for local playback."))))
    (java-set-field "localAttributes" attributes)
    (java-set-field "volumeProvider" 0)
    (java-self "notifyControllers" this
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-direct :self "lambda$setPlaybackToLocal$2" "(~MediaController$Callback;)V") this)))
  (:method "setPlaybackToRemote" "(~VolumeProvider;)V" (volume-provider) (:public)
    (when (dex-if-eqz volume-provider)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "volumeProvider may not be null!"))))
    (java-set-field "volumeProvider" volume-provider)
    (java-self "notifyControllers" this
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-direct :self "lambda$setPlaybackToRemote$3" "(~MediaController$Callback;)V") this)))
  (:set "setActive" "active" active)
  (:get "isActive" "active")
  (:method "sendSessionEvent" "(~String;~Bundle;)V" (event extras) (:public)
    (when (or (dex-if-eqz event) (dex-if-nez (dex-invoke-virtual event "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "event cannot be null or empty"))))
    (java-self "notifyControllers" this
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$sendSessionEvent$4" "(~String;~Bundle;~MediaController$Callback;)V")
        event extras)))
  (:method "release" "()V" () (:public)
    (java-set-field "released" 1)
    (java-set-field "active" 0)
    (java-self "notifyControllers" this
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-virtual "~MediaController$Callback;" "onSessionDestroyed" "()V")))
    (let ((%monitor-1 (java-field "controllerCallbacks")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-virtual (java-field "controllerCallbacks") "~ArrayList;" "clear" "()V")
        (dex-monitor-exit %monitor-1))))
  (:get "getSessionToken" "token")
  (:method "getController" "()~MediaController;" () (:public)
    (java-return (java-new "~MediaController;" "(~Context;~MediaSession$Token;)V" (java-field "context")
                   (java-field "token"))))
  (:method "setPlaybackState" "(~PlaybackState;)V" (state) (:public)
    (java-set-field "state" state)
    (java-self "notifyControllers" this
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setPlaybackState$5" "(~PlaybackState;~MediaController$Callback;)V")
        state)))
  (:method "setMetadata" "(~MediaMetadata;)V" (metadata) (:public)
    (java-set-field "metadata" metadata)
    (java-self "notifyControllers" this
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setMetadata$6" "(~MediaMetadata;~MediaController$Callback;)V") metadata)))
  (:method "setQueue" "(~List;)V" (queue) (:public)
    (java-set-field "queue" (if (dex-if-nez queue) (java-new "~ArrayList;" "(~Collection;)V" queue) 0))
    (let ((q (java-field "queue")))
      (java-self "notifyControllers" this
        (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
          (:invoke-static :self "lambda$setQueue$7" "(~List;~MediaController$Callback;)V") q))))
  (:method "setQueueTitle" "(~CharSequence;)V" (title) (:public)
    (java-set-field "queueTitle" title)
    (java-self "notifyControllers" this
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setQueueTitle$8" "(~CharSequence;~MediaController$Callback;)V") title)))
  (:set "setRatingType" "ratingType" type)
  (:method "setExtras" "(~Bundle;)V" (extras) (:public)
    (java-set-field "extras" extras)
    (java-self "notifyControllers" this
      (dex-invoke-custom "~Consumer;" "accept" "(~Object;)V"
        (:invoke-static :self "lambda$setExtras$9" "(~Bundle;~MediaController$Callback;)V") extras)))
  (:method "getCurrentControllerInfo" "()~MediaSessionManager$RemoteUserInfo;" () (:public :final)
    (java-return (java-new "~MediaSessionManager$RemoteUserInfo;" "(~String;II)V"
                   (java-self "packageName" this) (dex-invoke-static "~Process;" "myPid" "()I")
                   (dex-invoke-static "~Process;" "myUid" "()I"))))
  (:method "lambda$dispatch$0" "(~MediaSession$Callback;~Consumer;)V" (cb call) (:private :synthetic)
    (when (dex-if-eq (java-field "callback") cb)
      (dex-invoke-interface call "~Consumer;" "accept" "(~Object;)V" cb)))
  (:method "lambda$notifyControllers$1" "(~Consumer;~MediaController$Callback;)V" (call cb)
      (:private :static :synthetic)
    (dex-invoke-interface call "~Consumer;" "accept" "(~Object;)V" cb))
  (:method "lambda$setPlaybackToLocal$2" "(~MediaController$Callback;)V" (cb) (:private :synthetic)
    (dex-invoke-virtual cb "~MediaController$Callback;" "onAudioInfoChanged"
      "(~MediaController$PlaybackInfo;)V"
      (dex-invoke-static "~MediaController;" "playbackInfo" "(~MediaSession;)~MediaController$PlaybackInfo;"
        this)))
  (:method "lambda$setPlaybackToRemote$3" "(~MediaController$Callback;)V" (cb) (:private :synthetic)
    (dex-invoke-virtual cb "~MediaController$Callback;" "onAudioInfoChanged"
      "(~MediaController$PlaybackInfo;)V"
      (dex-invoke-static "~MediaController;" "playbackInfo" "(~MediaSession;)~MediaController$PlaybackInfo;"
        this)))
  (:method "lambda$sendSessionEvent$4" "(~String;~Bundle;~MediaController$Callback;)V" (event extras cb)
      (:private :static :synthetic)
    (dex-invoke-virtual cb "~MediaController$Callback;" "onSessionEvent" "(~String;~Bundle;)V" event extras))
  (:method "lambda$setPlaybackState$5" "(~PlaybackState;~MediaController$Callback;)V" (state cb)
      (:private :static :synthetic)
    (dex-invoke-virtual cb "~MediaController$Callback;" "onPlaybackStateChanged" "(~PlaybackState;)V" state))
  (:method "lambda$setMetadata$6" "(~MediaMetadata;~MediaController$Callback;)V" (metadata cb)
      (:private :static :synthetic)
    (dex-invoke-virtual cb "~MediaController$Callback;" "onMetadataChanged" "(~MediaMetadata;)V" metadata))
  (:method "lambda$setQueue$7" "(~List;~MediaController$Callback;)V" (q cb) (:private :static :synthetic)
    (dex-invoke-virtual cb "~MediaController$Callback;" "onQueueChanged" "(~List;)V" q))
  (:method "lambda$setQueueTitle$8" "(~CharSequence;~MediaController$Callback;)V" (title cb)
      (:private :static :synthetic)
    (dex-invoke-virtual cb "~MediaController$Callback;" "onQueueTitleChanged" "(~CharSequence;)V" title))
  (:method "lambda$setExtras$9" "(~Bundle;~MediaController$Callback;)V" (extras cb)
      (:private :static :synthetic)
    (dex-invoke-virtual cb "~MediaController$Callback;" "onExtrasChanged" "(~Bundle;)V" extras)))
(java-class "~MediaSession$Token;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :static :final) :source t
    :outer "~MediaSession;")
  (:field "session" "~MediaSession;" (:final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~MediaSession;)V" (session) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "session" session))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((t% 0))
      (block method
        (java-return (b2i (and
                            (java-instance t% :self o)
                            (dex-if-eq (dex-iget-object t% :self "session" "~MediaSession;")
                              (java-field "session"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~System;" "identityHashCode" "(~Object;)I" (java-field "session"))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~MediaSession$Token$1;" "()V"))))
(java-class "~MediaSession$Token$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~MediaSession$Token;" (in) (:public)
    (java-return (dex-check-cast "~MediaSession$Token;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~MediaSession$Token;" (size) (:public)
    (java-return (dex-new-array "[~MediaSession$Token;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~MediaSession$Token;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~MediaSession$Token;"))
(java-class "~MediaSession$Callback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~MediaSession;")
  (:field "session" "~MediaSession;")
  (:super-init "()V" ())
  (:method "onCommand" "(~String;~Bundle;~ResultReceiver;)V" (command args cb) (:public))
  (:method "onMediaButtonEvent" "(~Intent;)Z" (media-button-intent) (:public)
    (when (or
            (dex-if-eqz (java-field "session"))
            (not (dex-if-nez (dex-invoke-virtual
                               (dex-sget-object "~MediaSession;" "ACTION_MEDIA_BUTTON" "~String;") "~String;"
                               "equals" "(~Object;)Z" (dex-invoke-virtual media-button-intent "~Intent;"
                                                        "getAction" "()~String;")))))
      (java-return 0))
    (let ((ke (dex-check-cast "~KeyEvent;"
                (dex-invoke-virtual media-button-intent "~Intent;" "getParcelableExtra"
                  "(~String;)~Parcelable;" (dex-sget-object "~MediaSession;" "EXTRA_KEY_EVENT" "~String;")))))
      (when (or
              (dex-if-eqz ke)
              (dex-if-ne (dex-invoke-virtual ke "~KeyEvent;" "getAction" "()I")
                (dex-sget "~KeyEvent;" "ACTION_DOWN" "I")))
        (java-return 0))
      (let ((state (dex-iget-object (java-field "session") "~MediaSession;" "state" "~PlaybackState;")))
        (let ((actions (if (dex-if-nez state)
                         (dex-invoke-virtual state "~PlaybackState;" "getActions" "()J")
                         (dex-int-to-long 0))))
          (block break-1
            (let ((%switch-2 (dex-invoke-virtual ke "~KeyEvent;" "getKeyCode" "()I")))
              (tagbody
                (dex-sparse-switch %switch-2 ((126) case-3) ((127) case-4) ((87) case-5) ((88) case-6)
                  ((86) case-7) ((90) case-8) ((89) case-9) ((85 79) case-10) (:default case-11))
                case-3
                (when (dex-if-nez (dex-cmp-long
                                    (dex-and-long actions (dex-sget-wide "~PlaybackState;" "ACTION_PLAY" "J"))
                                    (dex-int-to-long 0)))
                  (java-self "onPlay" this))
                (return-from break-1)
                case-4
                (when (dex-if-nez (dex-cmp-long
                                    (dex-and-long actions (dex-sget-wide "~PlaybackState;" "ACTION_PAUSE" "J"))
                                    (dex-int-to-long 0)))
                  (java-self "onPause" this))
                (return-from break-1)
                case-5
                (when (dex-if-nez (dex-cmp-long
                                    (dex-and-long actions (dex-sget-wide "~PlaybackState;"
                                                            "ACTION_SKIP_TO_NEXT" "J")) (dex-int-to-long 0)))
                  (java-self "onSkipToNext" this))
                (return-from break-1)
                case-6
                (when (dex-if-nez (dex-cmp-long
                                    (dex-and-long actions (dex-sget-wide "~PlaybackState;"
                                                            "ACTION_SKIP_TO_PREVIOUS" "J"))
                                    (dex-int-to-long 0)))
                  (java-self "onSkipToPrevious" this))
                (return-from break-1)
                case-7
                (when (dex-if-nez (dex-cmp-long
                                    (dex-and-long actions (dex-sget-wide "~PlaybackState;" "ACTION_STOP" "J"))
                                    (dex-int-to-long 0)))
                  (java-self "onStop" this))
                (return-from break-1)
                case-8
                (when (dex-if-nez (dex-cmp-long
                                    (dex-and-long actions (dex-sget-wide "~PlaybackState;"
                                                            "ACTION_FAST_FORWARD" "J")) (dex-int-to-long 0)))
                  (java-self "onFastForward" this))
                (return-from break-1)
                case-9
                (when (dex-if-nez (dex-cmp-long
                                    (dex-and-long actions (dex-sget-wide "~PlaybackState;" "ACTION_REWIND" "J"))
                                    (dex-int-to-long 0)))
                  (java-self "onRewind" this))
                (return-from break-1)
                case-10
                (let ((playing (b2i (and
                                      (dex-if-nez state)
                                      (dex-if-eq (dex-invoke-virtual state "~PlaybackState;" "getState" "()I")
                                        (dex-sget "~PlaybackState;" "STATE_PLAYING" "I"))))))
                  (let ((can-play (b2i (dex-if-nez (dex-cmp-long
                                                     (dex-and-long actions (dex-or-long
                                                                             (dex-sget-wide "~PlaybackState;"
                                                                               "ACTION_PLAY_PAUSE" "J")
                                                                             (dex-sget-wide "~PlaybackState;"
                                                                               "ACTION_PLAY" "J")))
                                                     (dex-int-to-long 0))))))
                    (let ((can-pause (b2i (dex-if-nez (dex-cmp-long
                                                        (dex-and-long actions (dex-or-long
                                                                                (dex-sget-wide
                                                                                  "~PlaybackState;"
                                                                                  "ACTION_PLAY_PAUSE" "J")
                                                                                (dex-sget-wide
                                                                                  "~PlaybackState;"
                                                                                  "ACTION_PAUSE" "J")))
                                                        (dex-int-to-long 0))))))
                      (if (and (dex-if-nez playing) (dex-if-nez can-pause))
                        (java-self "onPause" this)
                        (when (and (not (dex-if-nez playing)) (dex-if-nez can-play))
                          (java-self "onPlay" this))))))
                (return-from break-1)
                case-11
                (java-return 0)
                (return-from break-1))))
          (java-return 1)))))
  (:method "onPrepare" "()V" () (:public))
  (:method "onPrepareFromMediaId" "(~String;~Bundle;)V" (media-id extras) (:public))
  (:method "onPrepareFromSearch" "(~String;~Bundle;)V" (query extras) (:public))
  (:method "onPrepareFromUri" "(~Uri;~Bundle;)V" (uri extras) (:public))
  (:method "onPlay" "()V" () (:public))
  (:method "onPlayFromSearch" "(~String;~Bundle;)V" (query extras) (:public))
  (:method "onPlayFromMediaId" "(~String;~Bundle;)V" (media-id extras) (:public))
  (:method "onPlayFromUri" "(~Uri;~Bundle;)V" (uri extras) (:public))
  (:method "onSkipToQueueItem" "(J)V" (id) (:public))
  (:method "onPause" "()V" () (:public))
  (:method "onSkipToNext" "()V" () (:public))
  (:method "onSkipToPrevious" "()V" () (:public))
  (:method "onFastForward" "()V" () (:public))
  (:method "onRewind" "()V" () (:public))
  (:method "onStop" "()V" () (:public))
  (:method "onSeekTo" "(J)V" (pos) (:public))
  (:method "onSetRating" "(~Rating;)V" (rating) (:public))
  (:method "onSetPlaybackSpeed" "(F)V" (speed) (:public))
  (:method "onCustomAction" "(~String;~Bundle;)V" (action extras) (:public)))
(java-class "~MediaSession$QueueItem;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :static :final) :source t
    :outer "~MediaSession;")
  (:const "UNKNOWN_ID" -1)
  (:field "description" "~MediaDescription;" (:private :final))
  (:field "id" "J" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~MediaDescription;J)V" (description id) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-eqz description)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Description cannot be null."))))
    (when (dex-if-eqz (dex-cmp-long id (dex-int-to-long (java-sget "UNKNOWN_ID"))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Id cannot be QueueItem.UNKNOWN_ID"))))
    (java-set-field "description" description)
    (java-set-field "id" id))
  (:get "getDescription" "description")
  (:get "getQueueId" "id")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((q 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance q :self o)
                              (dex-if-eqz (dex-cmp-long (dex-iget-wide q :self "id" "J") (java-field "id"))))
                            (dex-if-nez (dex-invoke-static "~Objects;" "equals" "(~Object;~Object;)Z"
                                          (dex-iget-object q :self "description" "~MediaDescription;")
                                          (java-field "description")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~Long;" "hashCode" "(J)I" (java-field "id"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "MediaSession.QueueItem {Description=" ("~Object;" (java-field "description"))
                   ", Id=" ("J" (java-field "id")) " }")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual (java-field "description") "~MediaDescription;" "writeToParcel" "(~Parcel;I)V" dest
      flags)
    (dex-invoke-virtual dest "~Parcel;" "writeLong" "(J)V" (java-field "id")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~MediaSession$QueueItem$1;" "()V"))))
(java-class "~MediaSession$QueueItem$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~MediaSession$QueueItem;" (in) (:public)
    (java-return (java-new "~MediaSession$QueueItem;" "(~MediaDescription;J)V"
                   (dex-check-cast "~MediaDescription;"
                     (dex-invoke-interface
                       (dex-sget-object "~MediaDescription;" "CREATOR" "~Parcelable$Creator;")
                       "~Parcelable$Creator;" "createFromParcel" "(~Parcel;)~Object;" in))
                   (dex-invoke-virtual in "~Parcel;" "readLong" "()J"))))
  (:method "newArray" "(I)[~MediaSession$QueueItem;" (size) (:public)
    (java-return (dex-new-array "[~MediaSession$QueueItem;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~MediaSession$QueueItem;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~MediaSession$QueueItem;"))
(java-class "~MediaSessionManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" ())
  (:method "isTrustedForMediaControl" "(~MediaSessionManager$RemoteUserInfo;)Z" (user-info) (:public)
    (when (dex-if-eqz user-info)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "userInfo may not be null"))))
    (java-return (b2i (dex-if-eq
                        (dex-invoke-virtual user-info "~MediaSessionManager$RemoteUserInfo;" "getUid" "()I")
                        (dex-invoke-static "~Process;" "myUid" "()I"))))))
(java-class "~MediaSessionManager$RemoteUserInfo;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~MediaSessionManager;")
  (:field "packageName" "~String;" (:private :final))
  (:fields "I" (:private :final) "pid" "uid")
  (:method "<init>" "(~String;II)V" (package-name pid uid) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-eqz package-name)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "packageName shouldn't be null"))))
    (when (dex-if-nez (dex-invoke-virtual package-name "~String;" "isEmpty" "()Z"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "packageName shouldn't be empty"))))
    (java-set-field "packageName" package-name)
    (java-set-field "pid" pid)
    (java-set-field "uid" uid))
  (:get "getPackageName" "packageName")
  (:get "getPid" "pid")
  (:get "getUid" "uid")
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((r 0))
      (block method
        (java-return (b2i (and
                            (and
                              (and
                                (java-instance r :self o)
                                (dex-if-nez (dex-invoke-virtual (java-field "packageName") "~String;" "equals"
                                              "(~Object;)Z" (dex-iget-object r :self "packageName" "~String;"))))
                              (dex-if-eq (java-field "pid") (dex-iget r :self "pid" "I")))
                            (dex-if-eq (java-field "uid") (dex-iget r :self "uid" "I"))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-static "~Objects;" "hash" "([~Object;)I"
                   (java-array "[~Object;" (java-field "packageName")
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "pid"))
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (java-field "uid")))))))
(java-class "~PlaybackState;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:field "ACTION_STOP" "J" (:public :static :final) 1)
  (:field "ACTION_PAUSE" "J" (:public :static :final) 2)
  (:field "ACTION_PLAY" "J" (:public :static :final) 4)
  (:field "ACTION_REWIND" "J" (:public :static :final) 8)
  (:field "ACTION_SKIP_TO_PREVIOUS" "J" (:public :static :final) 16)
  (:field "ACTION_SKIP_TO_NEXT" "J" (:public :static :final) 32)
  (:field "ACTION_FAST_FORWARD" "J" (:public :static :final) 64)
  (:field "ACTION_SET_RATING" "J" (:public :static :final) 128)
  (:field "ACTION_SEEK_TO" "J" (:public :static :final) 256)
  (:field "ACTION_PLAY_PAUSE" "J" (:public :static :final) 512)
  (:field "ACTION_PLAY_FROM_MEDIA_ID" "J" (:public :static :final) 1024)
  (:field "ACTION_PLAY_FROM_SEARCH" "J" (:public :static :final) 2048)
  (:field "ACTION_SKIP_TO_QUEUE_ITEM" "J" (:public :static :final) 4096)
  (:field "ACTION_PLAY_FROM_URI" "J" (:public :static :final) 8192)
  (:field "ACTION_PREPARE" "J" (:public :static :final) 16384)
  (:field "ACTION_PREPARE_FROM_MEDIA_ID" "J" (:public :static :final) 32768)
  (:field "ACTION_PREPARE_FROM_SEARCH" "J" (:public :static :final) 65536)
  (:field "ACTION_PREPARE_FROM_URI" "J" (:public :static :final) 131072)
  (:field "ACTION_SET_PLAYBACK_SPEED" "J" (:public :static :final) 4194304)
  (:consts ("STATE_NONE" 0) ("STATE_STOPPED" 1) ("STATE_PAUSED" 2) ("STATE_PLAYING" 3)
    ("STATE_FAST_FORWARDING" 4) ("STATE_REWINDING" 5) ("STATE_BUFFERING" 6) ("STATE_ERROR" 7)
    ("STATE_CONNECTING" 8) ("STATE_SKIPPING_TO_PREVIOUS" 9) ("STATE_SKIPPING_TO_NEXT" 10)
    ("STATE_SKIPPING_TO_QUEUE_ITEM" 11))
  (:field "PLAYBACK_POSITION_UNKNOWN" "J" (:public :static :final) -1)
  (:field "state" "I" (:private :final))
  (:fields "J" (:private :final) "position" "bufferedPosition" "actions" "updateTime" "activeItemId")
  (:field "speed" "F" (:private :final))
  (:field "customActions" "~ArrayList;" (:private :final))
  (:field "errorMessage" "~CharSequence;" (:private :final))
  (:field "extras" "~Bundle;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(IJJFJJ~List;J~CharSequence;~Bundle;)V"
      (state position update-time speed buffered-position actions custom-actions active-item-id error extras)
      (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "state" state)
    (java-set-field "position" position)
    (java-set-field "updateTime" update-time)
    (java-set-field "speed" speed)
    (java-set-field "bufferedPosition" buffered-position)
    (java-set-field "actions" actions)
    (java-set-field "customActions" (java-new "~ArrayList;" "(~Collection;)V" custom-actions))
    (java-set-field "activeItemId" active-item-id)
    (java-set-field "errorMessage" error)
    (java-set-field "extras" extras))
  (:get "getState" "state")
  (:get "getPosition" "position")
  (:get "getBufferedPosition" "bufferedPosition")
  (:get "getPlaybackSpeed" "speed")
  (:get "getActions" "actions")
  (:method "getCustomActions" "()~List;" () (:public) (java-return (java-field "customActions")))
  (:get "getErrorMessage" "errorMessage")
  (:get "getLastPositionUpdateTime" "updateTime")
  (:get "getActiveQueueItemId" "activeItemId")
  (:get "getExtras" "extras")
  (:method "isActive" "()Z" () (:public)
    (java-return (block switch-1
                   (let ((%switch-2 (java-field "state")))
                     (tagbody
                       (dex-sparse-switch %switch-2 ((4 5 9 10 11 6 8 3) case-3) (:default case-4))
                       case-3
                       (return-from switch-1 1)
                       case-4
                       (return-from switch-1 0))))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "PlaybackState {state=" ("I" (java-field "state")) ", position="
                   ("J" (java-field "position")) ", speed=" ("F" (java-field "speed")) "}")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~PlaybackState$1;" "()V"))))
(java-class "~PlaybackState$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~PlaybackState;" (in) (:public)
    (java-return (dex-check-cast "~PlaybackState;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~PlaybackState;" (size) (:public)
    (java-return (dex-new-array "[~PlaybackState;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~PlaybackState;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~PlaybackState;"))
(java-class "~PlaybackState$CustomAction;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :static :final) :source t
    :outer "~PlaybackState;")
  (:field "action" "~String;" (:private :final))
  (:field "name" "~CharSequence;" (:private :final))
  (:field "icon" "I" (:private :final))
  (:field "extras" "~Bundle;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~String;~CharSequence;I~Bundle;)V" (action name icon extras) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "action" action)
    (java-set-field "name" name)
    (java-set-field "icon" icon)
    (java-set-field "extras" extras))
  (:get "getAction" "action")
  (:get "getName" "name")
  (:get "getIcon" "icon")
  (:get "getExtras" "extras")
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~PlaybackState$CustomAction$1;" "()V"))))
(java-class "~PlaybackState$CustomAction$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~PlaybackState$CustomAction;" (in) (:public)
    (java-return (dex-check-cast "~PlaybackState$CustomAction;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~PlaybackState$CustomAction;" (size) (:public)
    (java-return (dex-new-array "[~PlaybackState$CustomAction;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~PlaybackState$CustomAction;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~PlaybackState$CustomAction;"))
(java-class "~PlaybackState$CustomAction$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PlaybackState$CustomAction;")
  (:field "action" "~String;" (:private :final))
  (:field "name" "~CharSequence;" (:private :final))
  (:field "icon" "I" (:private :final))
  (:field "extras" "~Bundle;" (:private))
  (:method "<init>" "(~String;~CharSequence;I)V" (action name icon) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (or (dex-if-eqz action) (dex-if-nez (dex-invoke-virtual action "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "You must specify an action to build a CustomAction."))))
    (when (or (dex-if-eqz name) (dex-if-eqz (dex-invoke-interface name "~CharSequence;" "length" "()I")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "You must specify a name to build a CustomAction."))))
    (when (dex-if-eqz icon)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "You must specify an icon resource id to build a CustomAction."))))
    (java-set-field "action" action)
    (java-set-field "name" name)
    (java-set-field "icon" icon))
  (:method "setExtras" "(~Bundle;)~PlaybackState$CustomAction$Builder;" (extras) (:public)
    (java-set-field "extras" extras)
    (java-return this))
  (:method "build" "()~PlaybackState$CustomAction;" () (:public)
    (java-return (java-new "~PlaybackState$CustomAction;" "(~String;~CharSequence;I~Bundle;)V"
                   (java-field "action") (java-field "name") (java-field "icon") (java-field "extras")))))
(java-class "~PlaybackState$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~PlaybackState;")
  (:field "customActions" "~ArrayList;" (:private :final))
  (:field "state" "I" (:private))
  (:fields "J" (:private) "position" "bufferedPosition" "actions" "updateTime" "activeItemId")
  (:field "speed" "F" (:private))
  (:field "errorMessage" "~CharSequence;" (:private))
  (:field "extras" "~Bundle;" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "customActions" (java-new "~ArrayList;" "()V"))
    (java-set-field "activeItemId" (dex-int-to-long (dex-sget "~MediaSession$QueueItem;" "UNKNOWN_ID" "I"))))
  (:method "<init>" "(~PlaybackState;)V" (from) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "customActions" (java-new "~ArrayList;" "()V"))
    (java-set-field "activeItemId" (dex-int-to-long (dex-sget "~MediaSession$QueueItem;" "UNKNOWN_ID" "I")))
    (java-set-field "state" (dex-iget from "~PlaybackState;" "state" "I"))
    (java-set-field "position" (dex-iget-wide from "~PlaybackState;" "position" "J"))
    (java-set-field "bufferedPosition" (dex-iget-wide from "~PlaybackState;" "bufferedPosition" "J"))
    (java-set-field "speed" (dex-iget from "~PlaybackState;" "speed" "F"))
    (java-set-field "actions" (dex-iget-wide from "~PlaybackState;" "actions" "J"))
    (dex-invoke-virtual (java-field "customActions") "~ArrayList;" "addAll" "(~Collection;)Z"
      (dex-iget-object from "~PlaybackState;" "customActions" "~ArrayList;"))
    (java-set-field "errorMessage" (dex-iget-object from "~PlaybackState;" "errorMessage" "~CharSequence;"))
    (java-set-field "updateTime" (dex-iget-wide from "~PlaybackState;" "updateTime" "J"))
    (java-set-field "activeItemId" (dex-iget-wide from "~PlaybackState;" "activeItemId" "J"))
    (java-set-field "extras" (dex-iget-object from "~PlaybackState;" "extras" "~Bundle;")))
  (:method "setState" "(IJFJ)~PlaybackState$Builder;" (state position playback-speed update-time) (:public)
    (java-set-field "state" state)
    (java-set-field "position" position)
    (java-set-field "speed" playback-speed)
    (java-set-field "updateTime" update-time)
    (java-return this))
  (:method "setState" "(IJF)~PlaybackState$Builder;" (state position playback-speed) (:public)
    (java-return (dex-invoke-virtual this :self "setState" "(IJFJ)~PlaybackState$Builder;" state position
                   playback-speed (dex-invoke-static "~SystemClock;" "elapsedRealtime" "()J"))))
  (:method "setActions" "(J)~PlaybackState$Builder;" (actions) (:public)
    (java-set-field "actions" actions)
    (java-return this))
  (:method "addCustomAction" "(~String;~String;I)~PlaybackState$Builder;" (action name icon) (:public)
    (java-return (dex-invoke-virtual this :self "addCustomAction"
                   "(~PlaybackState$CustomAction;)~PlaybackState$Builder;"
                   (java-new "~PlaybackState$CustomAction;" "(~String;~CharSequence;I~Bundle;)V" action name
                     icon 0))))
  (:method "addCustomAction" "(~PlaybackState$CustomAction;)~PlaybackState$Builder;" (custom-action) (:public)
    (when (dex-if-eqz custom-action)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "You may not add a null CustomAction to PlaybackState."))))
    (dex-invoke-virtual (java-field "customActions") "~ArrayList;" "add" "(~Object;)Z" custom-action)
    (java-return this))
  (:method "setBufferedPosition" "(J)~PlaybackState$Builder;" (buffered-position) (:public)
    (java-set-field "bufferedPosition" buffered-position)
    (java-return this))
  (:method "setActiveQueueItemId" "(J)~PlaybackState$Builder;" (id) (:public)
    (java-set-field "activeItemId" id)
    (java-return this))
  (:method "setErrorMessage" "(~CharSequence;)~PlaybackState$Builder;" (error) (:public)
    (java-set-field "errorMessage" error)
    (java-return this))
  (:method "setExtras" "(~Bundle;)~PlaybackState$Builder;" (extras) (:public)
    (java-set-field "extras" extras)
    (java-return this))
  (:method "build" "()~PlaybackState;" () (:public)
    (java-return (java-new "~PlaybackState;" "(IJJFJJ~List;J~CharSequence;~Bundle;)V" (java-field "state")
                   (java-field "position") (java-field "updateTime") (java-field "speed")
                   (java-field "bufferedPosition") (java-field "actions") (java-field "customActions")
                   (java-field "activeItemId") (java-field "errorMessage") (java-field "extras")))))
(java-class "Landroid/media/tv/TvInputManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("INPUT_STATE_CONNECTED" 0) ("INPUT_STATE_CONNECTED_STANDBY" 1) ("INPUT_STATE_DISCONNECTED" 2))
  (:field "ACTION_SETUP_INPUTS" "~String;" (:public :static :final)
    (dex-const-string "android.media.tv.action.SETUP_INPUTS"))
  (:super-init "()V" ())
  (:method "getInputState" "(~String;)I" (input-id) (:public)
    (java-return (java-sget "INPUT_STATE_DISCONNECTED")))
  (:method "isParentalControlsEnabled" "()Z" () (:public) (java-return 0)))
