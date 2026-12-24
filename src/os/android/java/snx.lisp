;;;; snx.lisp - Java classes of snx, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/app/" "Activity" "ActivityManager" "AlarmManager" "AppComponentFactory" "AppOpsManager"
    "Application" "DownloadManager" "KeyguardManager" "LocaleManager" "NotificationManager" "SearchManager"
    "Service" "UiModeManager" "WallpaperManager")
  ("android/app/admin/" "DevicePolicyManager")
  ("android/app/job/" "JobScheduler")
  ("android/app/role/" "RoleManager")
  ("android/app/usage/" "UsageStatsManager")
  ("android/content/" "BroadcastReceiver" "ClipboardManager" "ComponentName" "ContentProvider"
    "ContentResolver" "Context" "ContextWrapper" "Intent" "IntentFilter" "IntentSender" "RestrictionsManager"
    "ServiceConnection" "SharedPreferences" "SharedPreferences$Editor"
    "SharedPreferences$OnSharedPreferenceChangeListener")
  ("android/content/pm/" "ActivityInfo" "ApplicationInfo" "ComponentInfo" "LauncherApps" "PackageInfo"
    "PackageItemInfo" "PackageManager" "PackageManager$NameNotFoundException" "PermissionInfo" "ProviderInfo"
    "ResolveInfo" "ServiceInfo" "ShortcutManager" "Signature" "SigningInfo")
  ("android/content/res/" "AssetManager" "Configuration" "Resources" "Resources$NotFoundException"
    "Resources$Theme" "XmlBlock" "XmlBlock$Parser" "XmlResourceParser")
  ("android/credentials/" "CredentialManager")
  ("android/database/" "Cursor" "DatabaseErrorHandler" "MatrixCursor" "MatrixCursor$RowBuilder")
  ("android/database/sqlite/" "SQLiteDatabase" "SQLiteDatabase$CursorFactory")
  ("android/graphics/" "Bitmap" "Matrix" "Outline" "Path$FillType" "Rect" "RenderNode")
  ("android/graphics/drawable/" "ColorDrawable" "Drawable")
  ("android/hardware/" "ConsumerIrManager" "SensorManager")
  ("android/hardware/biometrics/" "BiometricManager")
  ("android/hardware/camera2/" "CameraManager")
  ("android/hardware/display/" "DisplayManager")
  ("android/hardware/fingerprint/" "FingerprintManager")
  ("android/hardware/input/" "InputManager")
  ("android/hardware/usb/" "UsbManager")
  ("android/location/" "LocationManager")
  ("android/media/" "AudioManager")
  ("android/media/projection/" "MediaProjectionManager")
  ("android/media/session/" "MediaSessionManager")
  ("android/media/tv/" "TvInputManager")
  ("android/net/" "ConnectivityManager" "Uri")
  ("android/net/nsd/" "NsdManager")
  ("android/net/wifi/" "WifiManager")
  ("android/os/" "BatteryManager" "Bundle" "DropBoxManager" "Handler" "IBinder" "Looper" "MessageQueue"
    "ParcelFileDescriptor" "PowerManager" "Process" "SystemClock" "UserManager" "Vibrator" "VibratorManager")
  ("android/os/storage/" "StorageManager")
  ("android/print/" "PrintManager")
  ("android/provider/" "DocumentsContract" "DocumentsContract$Document")
  ("android/telephony/" "TelephonyManager")
  ("android/util/" "DisplayMetrics" "Log" "TypedValue")
  ("android/view/" "Display" "InputDevice" "InputEvent" "KeyEvent" "LayoutInflater" "MotionEvent" "Surface"
    "SurfaceHolder" "SurfaceView" "View" "ViewGroup$LayoutParams" "ViewRootImpl" "WindowManager"
    "WindowManager$LayoutParams")
  ("android/view/accessibility/" "AccessibilityManager" "CaptioningManager")
  ("android/view/autofill/" "AutofillManager")
  ("android/view/contentcapture/" "ContentCaptureManager")
  ("android/view/inputmethod/" "InputMethodManager")
  ("android/view/textclassifier/" "TextClassificationManager")
  ("android/view/textservice/" "TextServicesManager")
  ("android/webkit/" "MimeTypeMap")
  ("dalvik/system/" "PathClassLoader")
  ("java/io/" "ByteArrayOutputStream" "File" "FileDescriptor" "FileInputStream" "FileNotFoundException"
    "FileOutputStream" "IOException" "InputStream" "OutputStream" "PrintStream" "PrintWriter" "Writer")
  ("java/lang/" "Boolean" "CharSequence" "Class" "ClassLoader" "Double" "Float" "IllegalArgumentException"
    "IllegalStateException" "Integer" "InterruptedException" "Long" "Math" "NullPointerException" "Object"
    "Record" "ReflectiveOperationException" "Runnable" "Runtime" "RuntimeException" "String" "StringBuffer"
    "StringBuilder" "System" "Thread" "Thread$UncaughtExceptionHandler" "Throwable" "UnsatisfiedLinkError")
  ("java/lang/invoke/" "MethodHandle" "MethodHandles" "MethodHandles$Lookup" "MethodType")
  ("java/lang/ref/" "Cleaner")
  ("java/lang/reflect/" "Constructor" "Executable" "InvocationTargetException" "Method")
  ("java/net/" "InetAddress" "Proxy" "Proxy$Type" "ProxySelector" "SocketAddress" "URI" "URL"
    "UnknownHostException")
  ("java/net/spi/" "InetAddressResolver" "InetAddressResolver$LookupPolicy")
  ("java/nio/" "Buffer" "ByteBuffer" "ByteOrder" "CharBuffer" "DoubleBuffer" "FloatBuffer" "IntBuffer"
    "LongBuffer" "ShortBuffer")
  ("java/nio/channels/" "FileChannel")
  ("java/nio/charset/" "Charset" "StandardCharsets")
  ("java/nio/file/" "CopyOption" "Files" "Path")
  ("java/nio/file/attribute/" "FileAttribute")
  ("java/util/" "ArrayList" "Arrays" "BitSet" "Collection" "Collections" "Comparator" "Enumeration" "HashMap"
    "HashSet" "IdentityHashMap" "LinkedHashMap" "List" "Locale" "Map" "Map$Entry" "Set" "TreeMap"
    "WeakHashMap")
  ("java/util/concurrent/" "Executor" "ExecutorService" "Executors" "ThreadFactory")
  ("java/util/concurrent/atomic/" "AtomicBoolean")
  ("java/util/function/" "BiConsumer" "Function" "LongFunction" "Predicate")
  ("java/util/stream/" "Stream")
  ("java/util/zip/" "Deflater" "ZipEntry" "ZipFile")
  ("javax/microedition/khronos/egl/" "EGL10" "EGL11" "EGLConfig" "EGLContext" "EGLDisplay" "EGLSurface")
  ("javax/microedition/khronos/opengles/" "GL" "GL11")
  ("javax/xml/parsers/" "DocumentBuilder" "DocumentBuilderFactory")
  ("org/w3c/dom/" "Document" "Element" "Node")
  ("org/xmlpull/v1/" "XmlPullParser")
  ("snx/android/" "Apk" "Device" "Main" "Network" "Network$1")
  ("snx/android/app/" "Activities" "Activities$Record" "App" "Broadcasts" "Broadcasts$Registered"
    "ContentResolverImpl" "ContextImpl" "Package" "PackageManagerImpl" "Providers" "Services"
    "Services$Running" "SharedPreferencesImpl" "SharedPreferencesImpl$Commit" "SystemServices"
    "SystemServices$1" "SystemServices$Entry" "WindowManagerImpl")
  ("snx/android/db/" "SQLite")
  ("snx/android/hwui/" "DisplayList" "DisplayList$Writer" "Image" "Pdf" "Pdf$Font" "Pdf$Image" "Pdf$Objects"
    "Pdf$Page" "Pdf$Paint" "Pdf$Writer" "Text" "TrueType")
  ("snx/android/media/" "Audio")
  ("snx/android/nativebridge/" "NativeBridge")
  ("snx/android/net/" "OfflineResolver" "OfflineResolver$1")
  ("snx/android/opengl/" "Egl10" "Egl10$Config" "Egl10$Context" "Egl10$Display" "Egl10$Surface" "Gl" "Gles")
  ("snx/android/os/" "Fds")
  ("snx/android/provider/" "ExternalStorageProvider")
  ("snx/android/ui/" "Frame" "Host" "Window" "Window$Pump")
  ("snx/dalvik/" "AppClassLoader" "Digits"))
(java-class "~Apk;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor))
  (:stub "path" "()~String;" (:public :static :native))
  (:stub "splitPaths" "()[~String;" (:public :static :native))
  (:stub "splitNames" "()[~String;" (:public :static :native))
  (:stub "libraryDir" "()~String;" (:public :static :native))
  (:method "read" "(~String;)[B" (name) (:public :static :synchronized)
    (java-return (java-static "nativeRead" name)))
  (:method "list" "()[~String;" () (:public :static :synchronized) (java-return (java-static "nativeList")))
  (:method "readFrom" "(I~String;)[B" (apk name) (:public :static :synchronized)
    (java-return (java-static "nativeReadFrom" apk name)))
  (:method "stored" "(~String;)Z" (name) (:public :static :synchronized)
    (java-return (java-static "nativeStored" name)))
  (:todo "nativeRead" "(~String;)[B" (name) (:private :static :native))
  (:todo "nativeReadFrom" "(I~String;)[B" (apk name) (:private :static :native))
  (:todo "nativeStored" "(~String;)Z" (name) (:private :static :native))
  (:stub "nativeList" "()[~String;" (:private :static :native)))
(java-class "~Device;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "metrics" "~DisplayMetrics;" (:private :static :final))
  (:field "configuration" "~Configuration;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "set" "(IIIZ)V" (width height dpi night) (:public :static :synchronized)
    (let* ((%object-1 (java-sget "metrics"))) (dex-iput %object-1 "~DisplayMetrics;" "widthPixels" "I" width))
    (let* ((%object-2 (java-sget "metrics")))
      (dex-iput %object-2 "~DisplayMetrics;" "heightPixels" "I" height))
    (let* ((%object-3 (java-sget "metrics"))) (dex-iput %object-3 "~DisplayMetrics;" "densityDpi" "I" dpi))
    (let* ((%object-4 (java-sget "metrics")))
      (dex-iput %object-4 "~DisplayMetrics;" "density" "F"
        (dex-div-float (dex-int-to-float dpi) (dex-const-float #x43200000))))
    (let* ((%object-5 (java-sget "metrics")))
      (dex-iput %object-5 "~DisplayMetrics;" "scaledDensity" "F"
        (dex-iget (java-sget "metrics") "~DisplayMetrics;" "density" "F")))
    (let* ((%object-6 (java-sget "metrics")))
      (dex-iput %object-6 "~DisplayMetrics;" "xdpi" "F"
        (let* ((%object-7 (java-sget "metrics")))
          (let ((%value-8 (dex-int-to-float dpi)))
            (dex-iput %object-7 "~DisplayMetrics;" "ydpi" "F" %value-8)
            %value-8))))
    (dex-sput "~DisplayMetrics;" "DENSITY_DEVICE_STABLE" "I" dpi)
    (let ((c (java-sget "configuration")))
      (dex-invoke-virtual c "~Configuration;" "setToDefaults" "()V")
      (dex-iput c "~Configuration;" "fontScale" "F" (dex-int-to-float 1))
      (dex-invoke-virtual c "~Configuration;" "setLocale" "(~Locale;)V"
        (dex-invoke-static "~Locale;" "getDefault" "()~Locale;"))
      (dex-iput c "~Configuration;" "densityDpi" "I" dpi)
      (dex-iput c "~Configuration;" "screenWidthDp" "I"
        (dex-float-to-int (dex-div-float (dex-int-to-float width)
                            (dex-iget (java-sget "metrics") "~DisplayMetrics;" "density" "F"))))
      (dex-iput c "~Configuration;" "screenHeightDp" "I"
        (dex-float-to-int (dex-div-float (dex-int-to-float height)
                            (dex-iget (java-sget "metrics") "~DisplayMetrics;" "density" "F"))))
      (dex-iput c "~Configuration;" "smallestScreenWidthDp" "I"
        (dex-invoke-static "~Math;" "min" "(II)I" (dex-iget c "~Configuration;" "screenWidthDp" "I")
          (dex-iget c "~Configuration;" "screenHeightDp" "I")))
      (dex-iput c "~Configuration;" "orientation" "I"
        (if (dex-if-ge height width)
          (dex-sget "~Configuration;" "ORIENTATION_PORTRAIT" "I")
          (dex-sget "~Configuration;" "ORIENTATION_LANDSCAPE" "I")))
      (let ((size (if (dex-if-ge (dex-iget c "~Configuration;" "smallestScreenWidthDp" "I") 720)
                    (dex-sget "~Configuration;" "SCREENLAYOUT_SIZE_XLARGE" "I")
                    (if (dex-if-ge (dex-iget c "~Configuration;" "smallestScreenWidthDp" "I") 600)
                      (dex-sget "~Configuration;" "SCREENLAYOUT_SIZE_LARGE" "I")
                      (dex-sget "~Configuration;" "SCREENLAYOUT_SIZE_NORMAL" "I")))))
        (let ((tall (b2i (dex-if-gt
                           (dex-mul-int
                             (dex-invoke-static "~Math;" "max" "(II)I"
                               (dex-iget c "~Configuration;" "screenWidthDp" "I")
                               (dex-iget c "~Configuration;" "screenHeightDp" "I")) 3)
                           (dex-mul-int
                             (dex-invoke-static "~Math;" "min" "(II)I"
                               (dex-iget c "~Configuration;" "screenWidthDp" "I")
                               (dex-iget c "~Configuration;" "screenHeightDp" "I")) 5)))))
          (dex-iput c "~Configuration;" "screenLayout" "I"
            (dex-or-int
              (dex-or-int
                (dex-or-int size (if (dex-if-nez tall)
                                   (dex-sget "~Configuration;" "SCREENLAYOUT_LONG_YES" "I")
                                   (dex-sget "~Configuration;" "SCREENLAYOUT_LONG_NO" "I")))
                (dex-sget "~Configuration;" "SCREENLAYOUT_LAYOUTDIR_LTR" "I"))
              (dex-sget "~Configuration;" "SCREENLAYOUT_ROUND_NO" "I")))
          (dex-iput c "~Configuration;" "uiMode" "I"
            (dex-or-int (dex-sget "~Configuration;" "UI_MODE_TYPE_NORMAL" "I")
              (if (dex-if-nez night)
                (dex-sget "~Configuration;" "UI_MODE_NIGHT_YES" "I")
                (dex-sget "~Configuration;" "UI_MODE_NIGHT_NO" "I"))))
          (dex-iput c "~Configuration;" "touchscreen" "I"
            (dex-sget "~Configuration;" "TOUCHSCREEN_FINGER" "I"))
          (dex-iput c "~Configuration;" "keyboard" "I" (dex-sget "~Configuration;" "KEYBOARD_QWERTY" "I"))
          (dex-iput c "~Configuration;" "keyboardHidden" "I"
            (dex-sget "~Configuration;" "KEYBOARDHIDDEN_NO" "I"))
          (dex-iput c "~Configuration;" "hardKeyboardHidden" "I"
            (dex-sget "~Configuration;" "HARDKEYBOARDHIDDEN_NO" "I"))
          (dex-iput c "~Configuration;" "navigation" "I" (dex-sget "~Configuration;" "NAVIGATION_NONAV" "I"))
          (dex-iput c "~Configuration;" "navigationHidden" "I"
            (dex-sget "~Configuration;" "NAVIGATIONHIDDEN_YES" "I"))
          (dex-iput c "~Configuration;" "fontWeightAdjustment" "I" 0)
          (dex-iput c "~Configuration;" "seq" "I" 1)))))
  (:method "resize" "(II)V" (width height) (:public :static)
    (let ((changed 0))
      (let ((m 0))
        (let ((%monitor-1 (dex-const-class :self)))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (progn
              (when (or
                      (or (dex-if-lez width) (dex-if-lez height))
                      (and
                        (dex-if-eq width (dex-iget (java-sget "metrics") "~DisplayMetrics;" "widthPixels" "I"))
                        (dex-if-eq height (dex-iget (java-sget "metrics") "~DisplayMetrics;" "heightPixels"
                                            "I"))))
                (java-return))
              (java-static "set" width height
                (dex-iget (java-sget "metrics") "~DisplayMetrics;" "densityDpi" "I")
                (b2i (dex-if-eq
                       (dex-and-int (dex-iget (java-sget "configuration") "~Configuration;" "uiMode" "I")
                         (dex-sget "~Configuration;" "UI_MODE_NIGHT_MASK" "I"))
                       (dex-sget "~Configuration;" "UI_MODE_NIGHT_YES" "I"))))
              (setq changed (java-new "~Configuration;" "(~Configuration;)V" (java-sget "configuration")))
              (setq m (java-static "metrics")))
            (dex-monitor-exit %monitor-1)))
        (dex-invoke-static "~Resources;" "deviceChanged" "(~Configuration;~DisplayMetrics;)V" changed m)
        (dex-invoke-static "~Activities;" "configurationChanged" "(~Configuration;)V" changed))))
  (:method "rotate" "(I)V" (requested) (:public :static)
    (let ((landscape (b2i (or
                            (or (or (dex-if-eqz requested) (dex-if-eq requested 6)) (dex-if-eq requested 8))
                            (dex-if-eq requested 11)))))
      (let ((portrait (b2i (or
                             (or (or (dex-if-eq requested 1) (dex-if-eq requested 7)) (dex-if-eq requested 9))
                             (dex-if-eq requested 12)))))
        (let ((w 0))
          (let ((h 0))
            (let ((%monitor-1 (dex-const-class :self)))
              (dex-monitor-enter %monitor-1)
              (unwind-protect
                (progn
                  (setq w (dex-iget (java-sget "metrics") "~DisplayMetrics;" "widthPixels" "I"))
                  (setq h (dex-iget (java-sget "metrics") "~DisplayMetrics;" "heightPixels" "I")))
                (dex-monitor-exit %monitor-1)))
            (when (or
                    (and (dex-if-nez landscape) (dex-if-gt h w))
                    (and (dex-if-nez portrait) (dex-if-gt w h)))
              (dex-invoke-static "~Window;" "rotate" "(II)V" h w)))))))
  (:method "metrics" "()~DisplayMetrics;" () (:public :static :synchronized)
    (let ((m (java-new "~DisplayMetrics;" "()V")))
      (dex-invoke-virtual m "~DisplayMetrics;" "setTo" "(~DisplayMetrics;)V" (java-sget "metrics"))
      (java-return m)))
  (:method "configuration" "()~Configuration;" () (:public :static :synchronized)
    (java-return (java-new "~Configuration;" "(~Configuration;)V" (java-sget "configuration"))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "metrics" (java-new "~DisplayMetrics;" "()V"))
    (java-sput "configuration" (java-new "~Configuration;" "()V"))
    (let ((dpi (dex-invoke-virtual
                 (dex-invoke-static "~Integer;" "getInteger" "(~String;I)~Integer;"
                   (dex-const-string "snx.android.dpi") 240) "~Integer;" "intValue" "()I")))
      (let ((width (dex-invoke-virtual
                     (dex-invoke-static "~Integer;" "getInteger" "(~String;I)~Integer;"
                       (dex-const-string "snx.android.width") 600) "~Integer;" "intValue" "()I")))
        (let ((height (dex-invoke-virtual
                        (dex-invoke-static "~Integer;" "getInteger" "(~String;I)~Integer;"
                          (dex-const-string "snx.android.height") 1066) "~Integer;" "intValue" "()I")))
          (let ((night (dex-invoke-static "~Boolean;" "getBoolean" "(~String;)Z"
                         (dex-const-string "snx.android.night"))))
            (java-static "set" width height dpi night)))))))
(java-class "~Main;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "status" "I" (:private :static))
  (:field "ending" "Z" (:private :static :volatile))
  (:super-init "()V" () (:private :constructor))
  (:method "processName" "()~String;" () (:public :static)
    (java-return (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;" "name"
                   "()~String;")))
  (:method "dataRoot" "()~File;" () (:public :static)
    (let ((named (dex-invoke-static "~System;" "getProperty" "(~String;)~String;"
                   (dex-const-string "snx.android.data"))))
      (let ((root (if (dex-if-nez named)
                    (java-new "~File;" "(~String;)V" named)
                    (java-new "~File;" "(~String;~String;)V"
                      (dex-invoke-static "~System;" "getProperty" "(~String;)~String;"
                        (dex-const-string "user.home"))
                      (java-string ".local/share/scarletnx/android/data/"
                        ("~String;" (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;")
                                      "~Package;" "name" "()~String;")))))))
        (dex-invoke-virtual root "~File;" "mkdirs" "()Z")
        (java-return root))))
  (:method "className" "(~String;~String;)~String;" (pkg name) (:public :static)
    (when (dex-if-eqz name) (java-return 0))
    (when (dex-if-nez (dex-invoke-virtual name "~String;" "startsWith" "(~String;)Z" (dex-const-string ".")))
      (java-return (java-string ("~String;" pkg) ("~String;" name))))
    (java-return (if (dex-if-ltz (dex-invoke-virtual name "~String;" "indexOf" "(I)I" 46))
                   (java-string ("~String;" pkg) "." ("~String;" name))
                   name)))
  (:method "exit" "(I)V" (code) (:public :static)
    (java-sput "status" code)
    (java-sput "ending" 1)
    (dex-invoke-virtual
      (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))
      "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-static :self "lambda$exit$0" "()V"))))
  (:method "loop" "()V" () (:public :static)
    (let ((main (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")))
      (when (or
              (dex-if-eqz main)
              (dex-if-ne main (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "snx: Main.loop on "
                       ("~Object;" (dex-invoke-static "~Thread;" "currentThread" "()~Thread;"))
                       ", not the main thread"))))
      (java-loop ((and
                    (not (dex-if-nez (java-sget "ending")))
                    (dex-if-nez (dex-invoke-static "~Looper;" "loopOnce" "(~Looper;)Z" main)))))))
  (:method "status" "()I" () (:public :static) (java-return (java-sget "status")))
  (:method "main" "([~String;)V" (args) (:public :static)
    (let ((runtime (dex-invoke-custom "~Thread$UncaughtExceptionHandler;" "uncaughtException"
                     "(~Thread;~Throwable;)V" (:invoke-static :self "lambda$main$1" "(~Thread;~Throwable;)V"))))
      (dex-invoke-static "~Thread;" "setDefaultUncaughtExceptionHandler"
        "(~Thread$UncaughtExceptionHandler;)V" runtime)
      (dex-try
        (java-static "boot")
        (:catch ("~Throwable;") e
          (let ((handler (dex-invoke-static "~Thread;" "getDefaultUncaughtExceptionHandler"
                           "()~Thread$UncaughtExceptionHandler;")))
            (when (dex-if-ne handler runtime)
              (java-static "fatal" (dex-invoke-static "~Thread;" "currentThread" "()~Thread;") e))
            (dex-invoke-interface handler "~Thread$UncaughtExceptionHandler;" "uncaughtException"
              "(~Thread;~Throwable;)V" (dex-invoke-static "~Thread;" "currentThread" "()~Thread;") e))))
      (dex-invoke-static "~System;" "exit" "(I)V" (java-sget "status"))))
  (:method "fatal" "(~Thread;~Throwable;)V" (thread e) (:private :static)
    (dex-invoke-static "~Log;" "e" "(~String;~String;~Throwable;)I" (dex-const-string "AndroidRuntime")
      (java-string "FATAL EXCEPTION: "
        ("~String;" (dex-invoke-virtual thread "~Thread;" "getName" "()~String;"))) e))
  (:method "properties" "()V" () (:private :static)
    (dex-invoke-static "~System;" "setProperty" "(~String;~String;)~String;"
      (dex-const-string "java.runtime.name") (dex-const-string "Android Runtime"))
    (dex-invoke-static "~System;" "setProperty" "(~String;~String;)~String;" (dex-const-string "java.vm.name")
      (dex-const-string "Dalvik"))
    (dex-invoke-static "~System;" "setProperty" "(~String;~String;)~String;"
      (dex-const-string "java.vm.version") (dex-const-string "2.1.0"))
    (dex-invoke-static "~System;" "setProperty" "(~String;~String;)~String;" (dex-const-string "java.vendor")
      (dex-const-string "The Android Project"))
    (dex-invoke-static "~System;" "setProperty" "(~String;~String;)~String;"
      (dex-const-string "java.vm.vendor") (dex-const-string "The Android Project"))
    (dex-invoke-static "~System;" "setProperty" "(~String;~String;)~String;" (dex-const-string "os.name")
      (dex-const-string "Linux"))
    (let ((dir (dex-invoke-static "~Apk;" "libraryDir" "()~String;")))
      (dex-invoke-static "~System;" "setProperty" "(~String;~String;)~String;" (dex-const-string "os.arch")
        (if (and
              (dex-if-nez dir)
              (dex-if-nez (dex-invoke-virtual
                            (dex-invoke-virtual (java-new "~File;" "(~String;)V" dir) "~File;" "getName"
                              "()~String;") "~String;" "equals" "(~Object;)Z" (dex-const-string "arm"))))
          (dex-const-string "armv8l")
          (dex-const-string "aarch64")))))
  (:method "boot" "()V" () (:private :static)
    (java-static "properties")
    (dex-invoke-static "~Network;" "install" "()V")
    (dex-invoke-static "~Looper;" "prepareMainLooper" "()V")
    (let ((res (dex-invoke-static "~Resources;" "getSystem" "()~Resources;")))
      (let ((pkg (dex-invoke-static "~Package;" "get" "()~Package;")))
        (dex-invoke-virtual pkg "~Package;" "read" "(~Resources;)V" res)
        (let ((launcher (dex-invoke-virtual pkg "~Package;" "launcher" "()~String;")))
          (dex-invoke-static "~Log;" "i" "(~String;~String;)I" (dex-const-string "snx")
            (java-string "package " ("~String;" (dex-invoke-virtual pkg "~Package;" "name" "()~String;"))
              ", application "
              ("~String;" (dex-iget-object (dex-iget-object pkg "~Package;" "application" "~ApplicationInfo;")
                            "~ApplicationInfo;" "className" "~String;")) ", launcher " ("~String;" launcher)))
          (let ((loader (java-new "~AppClassLoader;" "(~ClassLoader;)V"
                          (dex-invoke-virtual (dex-const-class :self) "~Class;" "getClassLoader"
                            "()~ClassLoader;"))))
            (let ((factory (dex-sget-object "~AppComponentFactory;" "DEFAULT" "~AppComponentFactory;")))
              (when (dex-if-nez (dex-iget-object
                                  (dex-iget-object pkg "~Package;" "application" "~ApplicationInfo;")
                                  "~ApplicationInfo;" "appComponentFactory" "~String;"))
                (setq factory (dex-check-cast "~AppComponentFactory;"
                                (dex-invoke-virtual
                                  (dex-invoke-virtual
                                    (dex-invoke-static "~Class;" "forName" "(~String;Z~ClassLoader;)~Class;"
                                      (dex-iget-object
                                        (dex-iget-object pkg "~Package;" "application" "~ApplicationInfo;")
                                        "~ApplicationInfo;" "appComponentFactory" "~String;") 1 loader)
                                    "~Class;" "getDeclaredConstructor" "([~Class;)~Constructor;"
                                    (java-array "[~Class;")) "~Constructor;" "newInstance"
                                  "([~Object;)~Object;" (java-array "[~Object;")))))
              (setq loader (dex-invoke-virtual factory "~AppComponentFactory;" "instantiateClassLoader"
                             "(~ClassLoader;~ApplicationInfo;)~ClassLoader;" loader
                             (dex-iget-object pkg "~Package;" "application" "~ApplicationInfo;")))
              (dex-invoke-static "~App;" "set" "(~ClassLoader;~AppComponentFactory;~Resources;)V" loader
                factory res)
              (let ((app-class (if (dex-if-nez (dex-iget-object
                                                 (dex-iget-object pkg "~Package;" "application"
                                                   "~ApplicationInfo;") "~ApplicationInfo;" "className"
                                                 "~String;"))
                                 (dex-iget-object
                                   (dex-iget-object pkg "~Package;" "application" "~ApplicationInfo;")
                                   "~ApplicationInfo;" "className" "~String;")
                                 (dex-const-string "android.app.Application"))))
                (let ((application (dex-invoke-virtual factory "~AppComponentFactory;"
                                     "instantiateApplication" "(~ClassLoader;~String;)~Application;" loader
                                     app-class)))
                  (let ((base (java-new "~ContextImpl;" "(~Resources;Z)V" res 0)))
                    (dex-invoke-virtual base "~ContextImpl;" "setTheme" "(I)V"
                      (dex-iget (dex-iget-object pkg "~Package;" "application" "~ApplicationInfo;")
                        "~ApplicationInfo;" "theme" "I"))
                    (dex-invoke-virtual application "~Application;" "attachContext" "(~Context;)V" base)
                    (dex-invoke-virtual base "~ContextImpl;" "setOuter" "(~Context;)V" application)
                    (dex-invoke-static "~App;" "setApplication" "(~Application;)V" application)
                    (dex-invoke-static "~Providers;" "install" "()V")
                    (dex-invoke-virtual application "~Application;" "onCreate" "()V")
                    (when (dex-if-eqz launcher)
                      (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                                   (dex-const-string "the manifest has no launcher activity"))))
                    (dex-invoke-static "~Activities;" "launchMain" "(~String;)V" launcher)
                    (java-static "loop"))))))))))
  (:method "lambda$exit$0" "()V" () (:private :static :synthetic))
  (:method "lambda$main$1" "(~Thread;~Throwable;)V" (thread e) (:private :static :synthetic)
    (java-static "fatal" thread e)
    (dex-invoke-virtual (dex-invoke-static "~Runtime;" "getRuntime" "()~Runtime;") "~Runtime;" "halt" "(I)V" 1)))
(java-class "~Network;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "online" "Z" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "online" "()Z" () (:public :static) (java-return (java-sget "online")))
  (:method "install" "()V" () (:static)
    (when (dex-if-nez (java-sget "online")) (java-return))
    (dex-invoke-static "~ProxySelector;" "setDefault" "(~ProxySelector;)V" (java-new "~Network$1;" "()V")))
  (:method "local" "(~String;)Z" (host) (:public :static)
    (let ((h (if (and
                   (dex-if-nez (dex-invoke-virtual host "~String;" "startsWith" "(~String;)Z"
                                 (dex-const-string "[")))
                   (dex-if-nez (dex-invoke-virtual host "~String;" "endsWith" "(~String;)Z"
                                 (dex-const-string "]"))))
               (dex-invoke-virtual host "~String;" "substring" "(II)~String;" 1
                 (dex-sub-int (dex-invoke-virtual host "~String;" "length" "()I") 1))
               host)))
      (java-return (b2i (or
                          (or
                            (or
                              (dex-if-nez (dex-invoke-virtual h "~String;" "equalsIgnoreCase" "(~String;)Z"
                                            (dex-const-string "localhost")))
                              (dex-if-nez (dex-invoke-virtual h "~String;" "startsWith" "(~String;)Z"
                                            (dex-const-string "127."))))
                            (dex-if-nez (dex-invoke-virtual h "~String;" "equals" "(~Object;)Z"
                                          (dex-const-string "::1"))))
                          (dex-if-nez (dex-invoke-virtual h "~String;" "equals" "(~Object;)Z"
                                        (dex-const-string "0:0:0:0:0:0:0:1"))))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "online" (dex-invoke-virtual (dex-const-string "1") "~String;" "equals" "(~Object;)Z"
                          (dex-invoke-static "~System;" "getProperty" "(~String;~String;)~String;"
                            (dex-const-string "snx.android.network") (dex-const-string "0"))))))
(java-class "~Network$1;"
  (:super "~ProxySelector;" :source t)
  (:super-init "()V" () (:constructor))
  (:method "select" "(~URI;)~List;" (uri) (:public)
    (let ((host (dex-invoke-virtual uri "~URI;" "getHost" "()~String;")))
      (when (and (dex-if-nez host) (dex-if-nez (dex-invoke-static "~Network;" "local" "(~String;)Z" host)))
        (java-return (dex-invoke-static "~List;" "of" "(~Object;)~List;"
                       (dex-sget-object "~Proxy;" "NO_PROXY" "~Proxy;"))))
      (java-return (dex-invoke-static "~List;" "of" "(~Object;)~List;"
                     (java-new "~Proxy;" "(~Proxy$Type;~SocketAddress;)V"
                       (dex-sget-object "~Proxy$Type;" "SOCKS" "~Proxy$Type;")
                       (java-new "Ljava/net/InetSocketAddress;" "(~InetAddress;I)V"
                         (dex-invoke-static "~InetAddress;" "getLoopbackAddress" "()~InetAddress;") 9))))))
  (:method "connectFailed" "(~URI;~SocketAddress;~IOException;)V" (uri sa ioe) (:public)))
(java-class "~Activities;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "stack" "~ArrayList;" (:private :static :final))
  (:field "relaunchPending" "~Set;" (:private :static :final))
  (:field "main" "~Handler;" (:private :static :final))
  (:field "PICKERS" "~Set;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "top" "()~Activities$Record;" () (:private :static)
    (java-return (if (dex-if-nez (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "isEmpty" "()Z"))
                   0
                   (dex-check-cast "~Activities$Record;"
                     (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "get" "(I)~Object;"
                       (dex-sub-int (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "size" "()I") 1))))))
  (:method "record" "(~Activity;)~Activities$Record;" (a) (:private :static)
    (java-for-each (r "~ArrayList;" (java-sget "stack") :as "~Activities$Record;" :by dex-invoke-virtual)
      (when (dex-if-eq (dex-invoke-virtual r "~Activities$Record;" "activity" "()~Activity;") a)
        (java-return r)))
    (java-return 0))
  (:method "resolve" "(~Intent;)~ActivityInfo;" (intent) (:private :static)
    (let ((c (dex-invoke-virtual intent "~Intent;" "getComponent" "()~ComponentName;")))
      (when (dex-if-nez c)
        (java-return (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;"
                       "activity" "(~String;)~ActivityInfo;"
                       (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;"))))
      (let ((r (dex-invoke-virtual (dex-invoke-static "~PackageManagerImpl;" "get" "()~PackageManagerImpl;")
                 "~PackageManagerImpl;" "resolveActivity" "(~Intent;I)~ResolveInfo;" intent 0)))
        (java-return (if (dex-if-nez r) (dex-iget-object r "~ResolveInfo;" "activityInfo" "~ActivityInfo;") 0)))))
  (:method "pick" "(~Intent;)~Intent;" (request) (:private :static)
    (let ((path (dex-invoke-static "~System;" "getProperty" "(~String;)~String;"
                  (dex-const-string "snx.android.pick"))))
      (when (or
              (or (dex-if-eqz path) (dex-if-nez (dex-invoke-virtual path "~String;" "isEmpty" "()Z")))
              (dex-if-nez (dex-invoke-virtual (dex-sget-object "~Intent;" "ACTION_CREATE_DOCUMENT" "~String;")
                            "~String;" "equals" "(~Object;)Z"
                            (dex-invoke-virtual request "~Intent;" "getAction" "()~String;"))))
        (java-return 0))
      (let ((f (dex-invoke-virtual (java-new "~File;" "(~String;)V" path) "~File;" "getAbsoluteFile"
                 "()~File;")))
        (when (not (dex-if-nez (dex-invoke-virtual f "~File;" "exists" "()Z"))) (java-return 0))
        (let ((authority (dex-sget-object "~ExternalStorageProvider;" "AUTHORITY" "~String;")))
          (let ((uri 0))
            (let ((tree (dex-invoke-virtual
                          (dex-sget-object "~Intent;" "ACTION_OPEN_DOCUMENT_TREE" "~String;") "~String;"
                          "equals" "(~Object;)Z" (dex-invoke-virtual request "~Intent;" "getAction"
                                                   "()~String;"))))
              (when (and
                      (not (dex-if-nez tree))
                      (dex-if-nez (dex-invoke-virtual f "~File;" "isDirectory" "()Z")))
                (java-return 0))
              (let ((folder (dex-invoke-static "~ExternalStorageProvider;" "shared" "(~File;)~File;"
                              (if (dex-if-nez (dex-invoke-virtual f "~File;" "isDirectory" "()Z"))
                                f
                                (dex-invoke-virtual f "~File;" "getParentFile" "()~File;")))))
                (when (dex-if-eqz folder) (java-return 0))
                (if (dex-if-nez tree)
                  (setq uri (dex-invoke-static "~DocumentsContract;" "buildTreeDocumentUri"
                              "(~String;~String;)~Uri;" authority
                              (dex-invoke-static "~ExternalStorageProvider;" "documentId" "(~File;)~String;"
                                folder)))
                  (setq uri (dex-invoke-static "~DocumentsContract;" "buildDocumentUri"
                              "(~String;~String;)~Uri;" authority
                              (dex-invoke-static "~ExternalStorageProvider;" "documentId" "(~File;)~String;"
                                (java-new "~File;" "(~File;~String;)V" folder
                                  (dex-invoke-virtual f "~File;" "getName" "()~String;"))))))
                (java-return (dex-invoke-virtual
                               (dex-invoke-virtual (java-new "~Intent;" "()V") "~Intent;" "setData"
                                 "(~Uri;)~Intent;" uri) "~Intent;" "addFlags" "(I)~Intent;"
                               (dex-or-int
                                 (dex-or-int (dex-sget "~Intent;" "FLAG_GRANT_READ_URI_PERMISSION" "I")
                                   (dex-sget "~Intent;" "FLAG_GRANT_WRITE_URI_PERMISSION" "I"))
                                 (dex-sget "~Intent;" "FLAG_GRANT_PERSISTABLE_URI_PERMISSION" "I")))))))))))
  (:method "start" "(~Activity;~Intent;I~Bundle;)V" (caller intent request-code options) (:public :static)
    (let ((info (java-static "resolve" intent)))
      (when (and
              (dex-if-eqz info)
              (dex-if-nez (dex-invoke-interface (java-sget "PICKERS") "~Set;" "contains" "(~Object;)Z"
                            (dex-invoke-virtual intent "~Intent;" "getAction" "()~String;"))))
        (let ((result (java-static "pick" intent)))
          (when (and (dex-if-nez caller) (dex-if-gez request-code))
            (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
              (dex-invoke-custom "~Runnable;" "run" "()V"
                (:invoke-static :self "lambda$start$0" "(~Activity;I~Intent;)V") caller request-code result)))
          (java-return)))
      (when (and
              (and
                (dex-if-eqz info)
                (dex-if-nez (dex-invoke-virtual intent "~Intent;" "getAction" "()~String;")))
              (or
                (dex-if-nez (dex-invoke-virtual
                              (dex-invoke-virtual intent "~Intent;" "getAction" "()~String;") "~String;"
                              "startsWith" "(~String;)Z" (dex-const-string "android.settings.")))
                (dex-if-nez (dex-invoke-virtual
                              (dex-invoke-virtual intent "~Intent;" "getAction" "()~String;") "~String;"
                              "equals" "(~Object;)Z" (dex-sget-object "~RoleManager;" "ACTION_REQUEST_ROLE"
                                                       "~String;")))))
        (progn
          (when (and (dex-if-nez caller) (dex-if-gez request-code))
            (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
              (dex-invoke-custom "~Runnable;" "run" "()V"
                (:invoke-static :self "lambda$start$1" "(~Activity;I)V") caller request-code)))
          (java-return)))
      (when (dex-if-eqz info)
        (dex-throw (java-new "Landroid/content/ActivityNotFoundException;" "(~String;)V"
                     (java-string "No Activity found to handle " ("~Object;" intent)))))
      (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-static :self "lambda$start$2" "(~ActivityInfo;~Intent;~Activity;I)V") info intent caller
          request-code))))
  (:method "launchMain" "(~String;)V" (class-name) (:public :static)
    (let ((info (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;" "activity"
                  "(~String;)~ActivityInfo;" class-name)))
      (when (dex-if-eqz info)
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "the manifest has no activity " ("~String;" class-name)))))
      (let ((intent (dex-invoke-virtual
                      (dex-invoke-virtual
                        (dex-invoke-virtual
                          (java-new "~Intent;" "(~String;)V"
                            (dex-sget-object "~Intent;" "ACTION_MAIN" "~String;")) "~Intent;" "addCategory"
                          "(~String;)~Intent;" (dex-sget-object "~Intent;" "CATEGORY_LAUNCHER" "~String;"))
                        "~Intent;" "setClassName" "(~String;~String;)~Intent;"
                        (dex-iget-object info "~PackageItemInfo;" "packageName" "~String;")
                        (dex-iget-object info "~PackageItemInfo;" "name" "~String;")) "~Intent;" "addFlags"
                      "(I)~Intent;" (dex-sget "~Intent;" "FLAG_ACTIVITY_NEW_TASK" "I"))))
        (java-static "launch" info intent 0 -1 0 0 0))))
  (:method "launch" "(~ActivityInfo;~Intent;~Activity;I~Bundle;~Object;Z)V"
      (info intent caller request-code saved last-non-config relaunch) (:private :static)
    (let ((class-name (if (dex-if-nez (dex-iget-object info "~ActivityInfo;" "targetActivity" "~String;"))
                        (dex-iget-object info "~ActivityInfo;" "targetActivity" "~String;")
                        (dex-iget-object info "~PackageItemInfo;" "name" "~String;"))))
      (dex-invoke-static "~Device;" "rotate" "(I)V" (dex-iget info "~ActivityInfo;" "screenOrientation" "I"))
      (let ((activity 0))
        (dex-try
          (setq activity (dex-invoke-virtual (dex-invoke-static "~App;" "factory" "()~AppComponentFactory;")
                           "~AppComponentFactory;" "instantiateActivity"
                           "(~ClassLoader;~String;~Intent;)~Activity;"
                           (dex-invoke-static "~App;" "classLoader" "()~ClassLoader;") class-name intent))
          (:catch ("~ReflectiveOperationException;") e
            (dex-throw (java-new "~RuntimeException;" "(~String;~Throwable;)V"
                         (java-string "Unable to instantiate activity " ("~String;" class-name)) e))))
        (let ((previous (if (dex-if-nez relaunch) 0 (java-static "top"))))
          (when (and
                  (dex-if-nez previous)
                  (not (dex-if-nez (dex-invoke-virtual
                                     (dex-invoke-virtual previous "~Activities$Record;" "activity"
                                       "()~Activity;") "~Activity;" "isFinishing" "()Z"))))
            (dex-invoke-virtual (dex-invoke-virtual previous "~Activities$Record;" "activity" "()~Activity;")
              "~Activity;" "performPause" "()V"))
          (let ((base (dex-invoke-static "~App;" "context" "(I)~ContextImpl;"
                        (dex-invoke-virtual info "~ActivityInfo;" "getThemeResource" "()I"))))
            (dex-invoke-virtual activity "~Activity;" "attach"
              "(~Context;~Application;~Intent;~ActivityInfo;~WindowManager;~Object;)V" base
              (dex-invoke-static "~App;" "application" "()~Application;") intent info
              (java-new "~WindowManagerImpl;" "(~Context;)V" activity) last-non-config)
            (dex-invoke-virtual base "~ContextImpl;" "setOuter" "(~Context;)V" activity)
            (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "add" "(~Object;)Z"
              (java-new "~Activities$Record;" "(~Activity;~Activity;I)V" activity caller request-code))
            (dex-invoke-virtual activity "~Activity;" "performCreate" "(~Bundle;)V" saved)
            (dex-invoke-virtual activity "~Activity;" "performStart" "()V")
            (when (dex-if-nez saved)
              (dex-invoke-virtual activity "~Activity;" "performRestoreInstanceState" "(~Bundle;)V" saved))
            (dex-invoke-virtual activity "~Activity;" "performPostCreate" "(~Bundle;)V" saved)
            (dex-invoke-virtual activity "~Activity;" "performResume" "()V")
            (dex-invoke-virtual activity "~Activity;" "makeVisible" "()V")
            (when (and
                    (dex-if-nez previous)
                    (not (dex-if-nez (dex-invoke-virtual
                                       (dex-invoke-virtual previous "~Activities$Record;" "activity"
                                         "()~Activity;") "~Activity;" "isFinishing" "()Z"))))
              (progn
                (dex-invoke-virtual
                  (dex-invoke-virtual previous "~Activities$Record;" "activity" "()~Activity;") "~Activity;"
                  "performSaveInstanceState" "(~Bundle;)V" (java-new "~Bundle;" "()V"))
                (dex-invoke-virtual
                  (dex-invoke-virtual previous "~Activities$Record;" "activity" "()~Activity;") "~Activity;"
                  "performStop" "()V"))))))))
  (:method "finish" "(~Activity;)V" (activity) (:public :static)
    (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-static :self "lambda$finish$3" "(~Activity;)V")
        activity)))
  (:method "finishAll" "()V" () (:public :static)
    (let* ((i (dex-sub-int (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "size" "()I") 1)))
      (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
        (dex-invoke-virtual
          (dex-invoke-virtual
            (dex-check-cast "~Activities$Record;"
              (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "get" "(I)~Object;" i))
            "~Activities$Record;" "activity" "()~Activity;") "~Activity;" "finish" "()V"))))
  (:method "remove" "(~Activity;)V" (activity) (:private :static)
    (let ((r (java-static "record" activity)))
      (when (dex-if-eqz r) (java-return))
      (let ((was-top (b2i (dex-if-eq r (java-static "top")))))
        (when (dex-if-nez was-top) (dex-invoke-virtual activity "~Activity;" "performPause" "()V"))
        (dex-invoke-virtual activity "~Activity;" "performStop" "()V")
        (dex-invoke-virtual activity "~Activity;" "performDestroy" "()V")
        (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "remove" "(~Object;)Z" r)
        (let ((next (java-static "top")))
          (when (dex-if-eqz next) (progn (dex-invoke-static "~Main;" "exit" "(I)V" 0) (java-return)))
          (when (and
                  (dex-if-eq (dex-invoke-virtual r "~Activities$Record;" "caller" "()~Activity;")
                    (dex-invoke-virtual next "~Activities$Record;" "activity" "()~Activity;"))
                  (dex-if-gez (dex-invoke-virtual r "~Activities$Record;" "requestCode" "()I")))
            (dex-invoke-virtual (dex-invoke-virtual next "~Activities$Record;" "activity" "()~Activity;")
              "~Activity;" "performActivityResult" "(II~Intent;)V"
              (dex-invoke-virtual r "~Activities$Record;" "requestCode" "()I")
              (dex-invoke-virtual activity "~Activity;" "resultCode" "()I")
              (dex-invoke-virtual activity "~Activity;" "resultData" "()~Intent;")))
          (when (dex-if-nez was-top)
            (if (dex-if-nez (dex-invoke-interface (java-sget "relaunchPending") "~Set;" "remove" "(~Object;)Z"
                              (dex-invoke-virtual next "~Activities$Record;" "activity" "()~Activity;")))
              (java-static "recreate" (dex-invoke-virtual next "~Activities$Record;" "activity" "()~Activity;"))
              (progn
                (dex-invoke-virtual (dex-invoke-virtual next "~Activities$Record;" "activity" "()~Activity;")
                  "~Activity;" "performStart" "()V")
                (dex-invoke-virtual (dex-invoke-virtual next "~Activities$Record;" "activity" "()~Activity;")
                  "~Activity;" "performResume" "()V"))))))))
  (:method "configurationChanged" "(~Configuration;)V" (config) (:public :static)
    (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V"
        (:invoke-static :self "lambda$configurationChanged$4" "(~Configuration;)V") config)))
  (:method "recreate" "(~Activity;)V" (activity) (:public :static)
    (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-static :self "lambda$recreate$5" "(~Activity;)V")
        activity)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "stack" (java-new "~ArrayList;" "()V"))
    (java-sput "relaunchPending"
      (dex-invoke-static "~Collections;" "newSetFromMap" "(~Map;)~Set;" (java-new "~IdentityHashMap;" "()V")))
    (java-sput "main" (java-new "~Handler;" "(~Looper;)V"
                        (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))
    (java-sput "PICKERS" (dex-invoke-static "~Set;" "of" "(~Object;~Object;~Object;~Object;~Object;)~Set;"
                           (dex-sget-object "~Intent;" "ACTION_OPEN_DOCUMENT" "~String;")
                           (dex-sget-object "~Intent;" "ACTION_OPEN_DOCUMENT_TREE" "~String;")
                           (dex-sget-object "~Intent;" "ACTION_CREATE_DOCUMENT" "~String;")
                           (dex-sget-object "~Intent;" "ACTION_GET_CONTENT" "~String;")
                           (dex-sget-object "~Intent;" "ACTION_PICK" "~String;"))))
  (:method "lambda$start$0" "(~Activity;I~Intent;)V" (caller request-code result)
      (:private :static :synthetic)
    (dex-invoke-virtual caller "~Activity;" "performActivityResult" "(II~Intent;)V" request-code
      (if (dex-if-nez result)
        (dex-sget "~Activity;" "RESULT_OK" "I")
        (dex-sget "~Activity;" "RESULT_CANCELED" "I")) result))
  (:method "lambda$start$1" "(~Activity;I)V" (caller request-code) (:private :static :synthetic)
    (dex-invoke-virtual caller "~Activity;" "performActivityResult" "(II~Intent;)V" request-code
      (dex-sget "~Activity;" "RESULT_CANCELED" "I") 0))
  (:method "lambda$start$2" "(~ActivityInfo;~Intent;~Activity;I)V" (info intent caller request-code)
      (:private :static :synthetic)
    (java-static "launch" info intent caller request-code 0 0 0))
  (:method "lambda$finish$3" "(~Activity;)V" (activity) (:private :static :synthetic)
    (java-static "remove" activity))
  (:method "lambda$configurationChanged$4" "(~Configuration;)V" (config) (:private :static :synthetic)
    (let ((app (dex-invoke-static "~App;" "application" "()~Application;")))
      (when (dex-if-nez app)
        (dex-invoke-virtual app "~Application;" "onConfigurationChanged" "(~Configuration;)V"
          (java-new "~Configuration;" "(~Configuration;)V" config)))
      (java-for-each (r "~ArrayList;" (java-new "~ArrayList;" "(~Collection;)V" (java-sget "stack"))
                       :as "~Activities$Record;" :by dex-invoke-virtual)
        (let ((a (dex-invoke-virtual r "~Activities$Record;" "activity" "()~Activity;")))
          (when (dex-if-nez (dex-invoke-virtual a "~Activity;" "isFinishing" "()Z")) (return-from continue))
          (let ((old (dex-invoke-virtual a "~Activity;" "appliedConfiguration" "()~Configuration;")))
            (let ((diff (dex-invoke-virtual old "~Configuration;" "diff" "(~Configuration;)I" config)))
              (when (dex-if-eqz diff) (return-from continue))
              (if (dex-if-eqz (dex-and-int diff (dex-not-int (dex-iget
                                                               (dex-invoke-virtual a "~Activity;"
                                                                 "activityInfo" "()~ActivityInfo;")
                                                               "~ActivityInfo;" "configChanges" "I"))))
                (progn
                  (dex-invoke-virtual a "~Activity;" "applyConfiguration" "(~Configuration;)V" config)
                  (dex-invoke-virtual a "~Activity;" "onConfigurationChanged" "(~Configuration;)V"
                    (java-new "~Configuration;" "(~Configuration;)V" config))
                  (let ((decor (dex-invoke-virtual
                                 (dex-invoke-virtual a "~Activity;" "getWindow" "()Landroid/view/Window;")
                                 "Landroid/view/Window;" "peekDecorView" "()~View;")))
                    (when (dex-if-nez decor)
                      (dex-invoke-virtual decor "~View;" "dispatchConfigurationChanged" "(~Configuration;)V"
                        (java-new "~Configuration;" "(~Configuration;)V" config)))))
                (if (dex-if-eq r (java-static "top"))
                  (progn
                    (dex-invoke-virtual a "~Activity;" "applyConfiguration" "(~Configuration;)V" config)
                    (java-static "recreate" a))
                  (dex-invoke-interface (java-sget "relaunchPending") "~Set;" "add" "(~Object;)Z" a)))))))))
  (:method "lambda$recreate$5" "(~Activity;)V" (activity) (:private :static :synthetic)
    (let ((r (java-static "record" activity)))
      (when (dex-if-eqz r) (java-return))
      (dex-invoke-interface (java-sget "relaunchPending") "~Set;" "remove" "(~Object;)Z" activity)
      (dex-invoke-virtual activity "~Activity;" "setChangingConfigurations" "(Z)V" 1)
      (let ((state (java-new "~Bundle;" "()V")))
        (if (not (dex-if-nez (dex-invoke-virtual activity "~Activity;" "stoppedState" "()Z")))
          (progn
            (when (dex-if-nez (dex-invoke-virtual activity "~Activity;" "isResumed" "()Z"))
              (dex-invoke-virtual activity "~Activity;" "performPause" "()V"))
            (dex-invoke-virtual activity "~Activity;" "performSaveInstanceState" "(~Bundle;)V" state)
            (dex-invoke-virtual activity "~Activity;" "performStop" "()V"))
          (dex-invoke-virtual activity "~Activity;" "performSaveInstanceState" "(~Bundle;)V" state))
        (let ((retained (dex-invoke-virtual activity "~Activity;" "onRetainNonConfigurationInstance"
                          "()~Object;")))
          (dex-invoke-virtual activity "~Activity;" "performDestroy" "()V")
          (let ((index (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "indexOf" "(~Object;)I" r)))
            (dex-check-cast "~Activities$Record;"
              (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "remove" "(I)~Object;" index))
            (java-static "launch"
              (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;" "activity"
                "(~String;)~ActivityInfo;"
                (dex-invoke-virtual
                  (dex-invoke-virtual activity "~Activity;" "getComponentName" "()~ComponentName;")
                  "~ComponentName;" "getClassName" "()~String;"))
              (dex-invoke-virtual activity "~Activity;" "getIntent" "()~Intent;")
              (dex-invoke-virtual r "~Activities$Record;" "caller" "()~Activity;")
              (dex-invoke-virtual r "~Activities$Record;" "requestCode" "()I") state retained 1)
            (let ((made (dex-check-cast "~Activities$Record;"
                          (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "remove" "(I)~Object;"
                            (dex-sub-int (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "size" "()I") 1)))))
              (dex-invoke-virtual (java-sget "stack") "~ArrayList;" "add" "(I~Object;)V" index made))))))))
(java-class "~Activities$Record;"
  (:super "~Record;" :access (:private :static :final) :source t :outer "~Activities;")
  (:fields "~Activity;" (:private :final) "activity" "caller")
  (:field "requestCode" "I" (:private :final))
  (:method "<init>" "(~Activity;~Activity;I)V" (activity caller request-code) (:private :constructor)
    (dex-invoke-direct this "~Record;" "<init>" "()V")
    (java-set-field "activity" activity)
    (java-set-field "caller" caller)
    (java-set-field "requestCode" request-code))
  (:get "activity" "activity")
  (:get "caller" "caller")
  (:get "requestCode" "requestCode"))
(java-class "~App;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "loader" "~ClassLoader;" (:private :static))
  (:field "factory" "~AppComponentFactory;" (:private :static))
  (:field "resources" "~Resources;" (:private :static))
  (:field "application" "~Application;" (:private :static))
  (:super-init "()V" () (:private :constructor))
  (:method "set" "(~ClassLoader;~AppComponentFactory;~Resources;)V" (l f r) (:public :static)
    (java-sput "loader" l)
    (java-sput "factory" f)
    (java-sput "resources" r))
  (:method "setApplication" "(~Application;)V" (a) (:public :static) (java-sput "application" a))
  (:method "classLoader" "()~ClassLoader;" () (:public :static) (java-return (java-sget "loader")))
  (:method "factory" "()~AppComponentFactory;" () (:public :static) (java-return (java-sget "factory")))
  (:method "resources" "()~Resources;" () (:public :static) (java-return (java-sget "resources")))
  (:method "application" "()~Application;" () (:public :static) (java-return (java-sget "application")))
  (:method "context" "(I)~ContextImpl;" (theme) (:static)
    (let ((c (java-new "~ContextImpl;" "(~Resources;Z)V" (java-sget "resources") 0)))
      (when (dex-if-nez theme) (dex-invoke-virtual c "~ContextImpl;" "setTheme" "(I)V" theme))
      (java-return c)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "factory" (dex-sget-object "~AppComponentFactory;" "DEFAULT" "~AppComponentFactory;"))))
(java-class "~Broadcasts;"
  (:super "~Object;" :access (:final) :source t)
  (:field "registered" "~ArrayList;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "register" "(~Context;~BroadcastReceiver;~IntentFilter;~Handler;)~Intent;"
      (context receiver filter scheduler) (:static)
    (when (dex-if-eqz receiver) (java-return (java-static "sticky" filter)))
    (let ((h (if (dex-if-nez scheduler)
               scheduler
               (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))))
      (let ((%monitor-1 (java-sget "registered")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (dex-invoke-virtual (java-sget "registered") "~ArrayList;" "add" "(~Object;)Z"
            (java-new "~Broadcasts$Registered;" "(~Context;~BroadcastReceiver;~IntentFilter;~Handler;)V"
              context receiver filter h))
          (dex-monitor-exit %monitor-1)))
      (java-return (java-static "sticky" filter))))
  (:method "sticky" "(~IntentFilter;)~Intent;" (filter) (:static)
    (when (not (dex-if-nez (dex-invoke-virtual filter "~IntentFilter;" "hasAction" "(~String;)Z"
                             (dex-sget-object "~Intent;" "ACTION_BATTERY_CHANGED" "~String;"))))
      (java-return 0))
    (java-return (dex-invoke-virtual
                   (dex-invoke-virtual
                     (dex-invoke-virtual
                       (dex-invoke-virtual
                         (dex-invoke-virtual
                           (dex-invoke-virtual
                             (java-new "~Intent;" "(~String;)V"
                               (dex-sget-object "~Intent;" "ACTION_BATTERY_CHANGED" "~String;")) "~Intent;"
                             "putExtra" "(~String;I)~Intent;" (dex-const-string "level") 100) "~Intent;"
                           "putExtra" "(~String;I)~Intent;" (dex-const-string "scale") 100) "~Intent;"
                         "putExtra" "(~String;I)~Intent;" (dex-const-string "status") 5) "~Intent;" "putExtra"
                       "(~String;I)~Intent;" (dex-const-string "plugged") 1) "~Intent;" "putExtra"
                     "(~String;Z)~Intent;" (dex-const-string "present") 1) "~Intent;" "putExtra"
                   "(~String;I)~Intent;" (dex-const-string "health") 2)))
  (:method "unregister" "(~BroadcastReceiver;)V" (receiver) (:static)
    (let ((%monitor-1 (java-sget "registered")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (when (not (dex-if-nez (dex-invoke-virtual (java-sget "registered") "~ArrayList;" "removeIf"
                                 "(~Predicate;)Z" (dex-invoke-custom "~Predicate;" "test" "(~Object;)Z"
                                                    (:invoke-static :self "lambda$unregister$0"
                                                      "(~BroadcastReceiver;~Broadcasts$Registered;)Z")
                                                    receiver))))
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                       (java-string "Receiver not registered: " ("~Object;" receiver)))))
        (dex-monitor-exit %monitor-1))))
  (:method "matches" "(~IntentFilter;~Intent;)Z" (f intent) (:private :static)
    (when (not (dex-if-nez (dex-invoke-virtual f "~IntentFilter;" "matchAction" "(~String;)Z"
                             (dex-invoke-virtual intent "~Intent;" "getAction" "()~String;"))))
      (java-return 0))
    (when (dex-if-nez (dex-invoke-virtual intent "~Intent;" "getCategories" "()~Set;"))
      (java-for-each (c "~Set;" (dex-invoke-virtual intent "~Intent;" "getCategories" "()~Set;")
                       :as "~String;")
        (when (not (dex-if-nez (dex-invoke-virtual f "~IntentFilter;" "hasCategory" "(~String;)Z" c)))
          (java-return 0))))
    (java-return 1))
  (:method "send" "(~Intent;)V" (intent) (:static)
    (let ((targets (java-new "~ArrayList;" "()V")))
      (let ((%monitor-1 (java-sget "registered")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (java-for-each (r "~ArrayList;" (java-sget "registered") :as "~Broadcasts$Registered;"
                           :by dex-invoke-virtual)
            (when (and
                    (dex-if-eqz (dex-invoke-virtual intent "~Intent;" "getComponent" "()~ComponentName;"))
                    (dex-if-nez (java-static "matches"
                                  (dex-invoke-virtual r "~Broadcasts$Registered;" "filter" "()~IntentFilter;")
                                  intent)))
              (dex-invoke-virtual targets "~ArrayList;" "add" "(~Object;)Z" r)))
          (dex-monitor-exit %monitor-1)))
      (java-for-each (r-2 "~ArrayList;" targets :as "~Broadcasts$Registered;" :by dex-invoke-virtual)
        (dex-invoke-virtual (dex-invoke-virtual r-2 "~Broadcasts$Registered;" "handler" "()~Handler;")
          "~Handler;" "post" "(~Runnable;)Z"
          (dex-invoke-custom "~Runnable;" "run" "()V"
            (:invoke-static :self "lambda$send$1" "(~Broadcasts$Registered;~Intent;)V") r-2 intent)))
      (let ((main (java-new "~Handler;" "(~Looper;)V"
                    (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))
        (java-for-each (ri "~List;"
                         (dex-invoke-virtual
                           (dex-invoke-static "~PackageManagerImpl;" "get" "()~PackageManagerImpl;")
                           "~PackageManagerImpl;" "queryBroadcastReceivers" "(~Intent;I)~List;" intent 0)
                         :as "~ResolveInfo;")
          (let ((info (dex-iget-object ri "~ResolveInfo;" "activityInfo" "~ActivityInfo;")))
            (dex-invoke-virtual main "~Handler;" "post" "(~Runnable;)Z"
              (dex-invoke-custom "~Runnable;" "run" "()V"
                (:invoke-static :self "lambda$send$2" "(~ActivityInfo;~Intent;)V") info intent)))))))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "registered" (java-new "~ArrayList;" "()V")))
  (:method "lambda$unregister$0" "(~BroadcastReceiver;~Broadcasts$Registered;)Z" (receiver r)
      (:private :static :synthetic)
    (java-return (b2i (dex-if-eq
                        (dex-invoke-virtual r "~Broadcasts$Registered;" "receiver" "()~BroadcastReceiver;")
                        receiver))))
  (:method "lambda$send$1" "(~Broadcasts$Registered;~Intent;)V" (r intent) (:private :static :synthetic)
    (dex-invoke-virtual (dex-invoke-virtual r "~Broadcasts$Registered;" "receiver" "()~BroadcastReceiver;")
      "~BroadcastReceiver;" "onReceive" "(~Context;~Intent;)V"
      (dex-invoke-virtual r "~Broadcasts$Registered;" "context" "()~Context;") intent))
  (:method "lambda$send$2" "(~ActivityInfo;~Intent;)V" (info intent) (:private :static :synthetic)
    (let ((receiver 0))
      (dex-try
        (setq receiver (dex-invoke-virtual (dex-invoke-static "~App;" "factory" "()~AppComponentFactory;")
                         "~AppComponentFactory;" "instantiateReceiver"
                         "(~ClassLoader;~String;~Intent;)~BroadcastReceiver;"
                         (dex-invoke-static "~App;" "classLoader" "()~ClassLoader;")
                         (dex-iget-object info "~PackageItemInfo;" "name" "~String;") intent))
        (:catch ("~ReflectiveOperationException;") e
          (dex-throw (java-new "~RuntimeException;" "(~String;~Throwable;)V"
                       (java-string "Unable to instantiate receiver "
                         ("~String;" (dex-iget-object info "~PackageItemInfo;" "name" "~String;"))) e))))
      (dex-invoke-virtual receiver "~BroadcastReceiver;" "setPendingResult"
        "(Landroid/content/BroadcastReceiver$PendingResult;)V"
        (java-new "Landroid/content/BroadcastReceiver$PendingResult;" "()V"))
      (dex-invoke-virtual receiver "~BroadcastReceiver;" "onReceive" "(~Context;~Intent;)V"
        (dex-invoke-static "~App;" "application" "()~Application;") intent))))
(java-class "~Broadcasts$Registered;"
  (:super "~Record;" :access (:private :static :final) :source t :outer "~Broadcasts;")
  (:field "context" "~Context;" (:private :final))
  (:field "receiver" "~BroadcastReceiver;" (:private :final))
  (:field "filter" "~IntentFilter;" (:private :final))
  (:field "handler" "~Handler;" (:private :final))
  (:method "<init>" "(~Context;~BroadcastReceiver;~IntentFilter;~Handler;)V" (context receiver filter handler)
      (:private :constructor)
    (dex-invoke-direct this "~Record;" "<init>" "()V")
    (java-set-field "context" context)
    (java-set-field "receiver" receiver)
    (java-set-field "filter" filter)
    (java-set-field "handler" handler))
  (:get "context" "context")
  (:get "receiver" "receiver")
  (:get "filter" "filter")
  (:get "handler" "handler"))
(java-class "~ContentResolverImpl;"
  (:super "~ContentResolver;" :access (:final) :source t)
  (:field "instance" "~ContentResolverImpl;" (:private :static))
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~ContentResolver;" "<init>" "(~Context;)V"
      (dex-invoke-static "~App;" "application" "()~Application;")))
  (:method "get" "()~ContentResolverImpl;" () (:static :synchronized)
    (when (dex-if-eqz (dex-sget-object :self "instance" :self))
      (dex-sput-object :self "instance" :self (java-new :self "()V")))
    (java-return (dex-sget-object :self "instance" :self)))
  (:method "provider" "(~String;)~ContentProvider;" (authority) (:protected)
    (java-return (dex-invoke-static "~Providers;" "get" "(~String;)~ContentProvider;" authority))))
(java-class "~ContextImpl;"
  (:super "~Context;" :access (:public :final) :source t)
  (:field "preferences" "~HashMap;" (:private :static :final))
  (:field "resources" "~Resources;" (:private :final))
  (:field "deviceProtected" "Z" (:private :final))
  (:field "outer" "~Context;" (:private))
  (:field "themeResource" "I" (:private))
  (:field "theme" "~Resources$Theme;" (:private))
  (:field "services" "~HashMap;" (:private :final))
  (:field "display" "~Display;" (:private))
  (:method "<init>" "(~Resources;Z)V" (resources device-protected) (:public :constructor)
    (dex-invoke-direct this "~Context;" "<init>" "()V")
    (java-set-field "services" (java-new "~HashMap;" "()V"))
    (java-set-field "display" (dex-sget-object "~Display;" "DEFAULT" "~Display;"))
    (java-set-field "resources" resources)
    (java-set-field "deviceProtected" device-protected))
  (:set "setOuter" "outer" outer)
  (:method "outer" "()~Context;" () ()
    (java-return (if (dex-if-nez (java-field "outer")) (java-field "outer") this)))
  (:delegate "getAssets" "()~AssetManager;" () "resources")
  (:get "getResources" "resources")
  (:method "getPackageManager" "()~PackageManager;" () (:public)
    (java-return (dex-invoke-static "~PackageManagerImpl;" "get" "()~PackageManagerImpl;")))
  (:method "getContentResolver" "()~ContentResolver;" () (:public)
    (java-return (dex-invoke-static "~ContentResolverImpl;" "get" "()~ContentResolverImpl;")))
  (:method "getMainLooper" "()~Looper;" () (:public)
    (java-return (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))
  (:method "getApplicationContext" "()~Context;" () (:public)
    (java-return (dex-invoke-static "~App;" "application" "()~Application;")))
  (:method "setTheme" "(I)V" (resid) (:public)
    (when (and (dex-if-eq (java-field "themeResource") resid) (dex-if-nez (java-field "theme")))
      (java-return))
    (java-set-field "themeResource" resid)
    (java-set-field "theme" 0))
  (:method "getTheme" "()~Resources$Theme;" () (:public)
    (when (dex-if-eqz (java-field "theme"))
      (progn
        (java-set-field "theme" (dex-invoke-virtual (java-field "resources") "~Resources;" "newTheme"
                                  "()~Resources$Theme;"))
        (when (dex-if-nez (java-field "themeResource"))
          (dex-invoke-virtual (java-field "theme") "~Resources$Theme;" "applyStyle" "(IZ)V"
            (java-field "themeResource") 1))))
    (java-return (java-field "theme")))
  (:method "getClassLoader" "()~ClassLoader;" () (:public)
    (java-return (dex-invoke-static "~App;" "classLoader" "()~ClassLoader;")))
  (:method "getPackageName" "()~String;" () (:public)
    (java-return (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;" "name"
                   "()~String;")))
  (:method "getApplicationInfo" "()~ApplicationInfo;" () (:public)
    (java-return (dex-iget-object (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;"
                   "application" "~ApplicationInfo;")))
  (:method "getPackageResourcePath" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Apk;" "path" "()~String;")))
  (:method "getPackageCodePath" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Apk;" "path" "()~String;")))
  (:method "dir" "(~File;)~File;" (d) (:private :static)
    (dex-invoke-virtual d "~File;" "mkdirs" "()Z")
    (java-return d))
  (:method "checkName" "(~String;)V" (name) (:private :static)
    (when (or
            (dex-if-gez (dex-invoke-virtual name "~String;" "indexOf" "(I)I"
                          (dex-sget-char "~File;" "separatorChar" "C")))
            (dex-if-gez (dex-invoke-virtual name "~String;" "indexOf" "(I)I" 47)))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "File " ("~String;" name) " contains a path separator")))))
  (:method "getDataDir" "()~File;" () (:public)
    (java-return (java-static "dir" (if (dex-if-nez (java-field "deviceProtected"))
                                      (java-new "~File;" "(~File;~String;)V"
                                        (dex-invoke-static "~Main;" "dataRoot" "()~File;")
                                        (dex-const-string "de"))
                                      (dex-invoke-static "~Main;" "dataRoot" "()~File;")))))
  (:method "getFilesDir" "()~File;" () (:public)
    (java-return (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "getDataDir" this)
                                      (dex-const-string "files")))))
  (:method "getNoBackupFilesDir" "()~File;" () (:public)
    (java-return (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "getDataDir" this)
                                      (dex-const-string "no_backup")))))
  (:method "getCacheDir" "()~File;" () (:public)
    (java-return (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "getDataDir" this)
                                      (dex-const-string "cache")))))
  (:method "getCodeCacheDir" "()~File;" () (:public)
    (java-return (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "getDataDir" this)
                                      (dex-const-string "code_cache")))))
  (:method "external" "()~File;" () (:private)
    (java-return (java-new "~File;" "(~File;~String;)V" (dex-invoke-static "~Main;" "dataRoot" "()~File;")
                   (dex-const-string "external"))))
  (:method "getExternalFilesDir" "(~String;)~File;" (type) (:public)
    (java-return (java-static "dir" (if (dex-if-nez type)
                                      (java-new "~File;" "(~File;~String;)V"
                                        (java-new "~File;" "(~File;~String;)V" (java-self "external" this)
                                          (dex-const-string "files")) type)
                                      (java-new "~File;" "(~File;~String;)V" (java-self "external" this)
                                        (dex-const-string "files"))))))
  (:method "getExternalFilesDirs" "(~String;)[~File;" (type) (:public)
    (java-return (java-array "[~File;" (java-self "getExternalFilesDir" this type))))
  (:method "getObbDir" "()~File;" () (:public)
    (java-return (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "external" this)
                                      (dex-const-string "obb")))))
  (:method "getObbDirs" "()[~File;" () (:public)
    (java-return (java-array "[~File;" (java-self "getObbDir" this))))
  (:method "getExternalCacheDir" "()~File;" () (:public)
    (java-return (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "external" this)
                                      (dex-const-string "cache")))))
  (:method "getExternalCacheDirs" "()[~File;" () (:public)
    (java-return (java-array "[~File;" (java-self "getExternalCacheDir" this))))
  (:method "getExternalMediaDirs" "()[~File;" () (:public)
    (java-return (java-array "[~File;" (java-static "dir" (java-new "~File;" "(~File;~String;)V"
                                                            (java-self "external" this)
                                                            (dex-const-string "media"))))))
  (:method "getFileStreamPath" "(~String;)~File;" (name) (:public)
    (java-static "checkName" name)
    (java-return (java-new "~File;" "(~File;~String;)V" (java-self "getFilesDir" this) name)))
  (:method "openFileInput" "(~String;)~FileInputStream;" (name) (:public)
    (java-return (java-new "~FileInputStream;" "(~File;)V" (java-self "getFileStreamPath" this name))))
  (:method "openFileOutput" "(~String;I)~FileOutputStream;" (name mode) (:public)
    (java-return (java-new "~FileOutputStream;" "(~File;Z)V" (java-self "getFileStreamPath" this name)
                   (b2i (dex-if-nez (dex-and-int mode (dex-sget "~Context;" "MODE_APPEND" "I")))))))
  (:method "deleteFile" "(~String;)Z" (name) (:public)
    (java-return (dex-invoke-virtual (java-self "getFileStreamPath" this name) "~File;" "delete" "()Z")))
  (:method "fileList" "()[~String;" () (:public)
    (let ((l (dex-invoke-virtual (java-self "getFilesDir" this) "~File;" "list" "()[~String;")))
      (java-return (if (dex-if-nez l) l (dex-new-array "[~String;" 0)))))
  (:method "getDir" "(~String;I)~File;" (name mode) (:public)
    (java-static "checkName" name)
    (java-return (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "getDataDir" this)
                                      (java-string "app_" ("~String;" name))))))
  (:method "preferencesFile" "(~String;)~File;" (name) (:private)
    (java-static "checkName" name)
    (java-return (java-new "~File;" "(~File;~String;)V"
                   (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "getDataDir" this)
                                        (dex-const-string "shared_prefs")))
                   (java-string ("~String;" name) ".xml"))))
  (:method "getSharedPreferences" "(~String;I)~SharedPreferences;" (name mode) (:public)
    (let ((f (java-self "preferencesFile" this (if (dex-if-eqz name) (dex-const-string "null") name))))
      (let ((%monitor-1 (java-sget "preferences")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (java-return (dex-check-cast "~SharedPreferencesImpl;"
                         (dex-invoke-virtual (java-sget "preferences") "~HashMap;" "computeIfAbsent"
                           "(~Object;~Function;)~Object;"
                           (dex-invoke-virtual f "~File;" "getPath" "()~String;")
                           (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                             (:invoke-static :self "lambda$getSharedPreferences$0"
                               "(~File;~String;)~SharedPreferencesImpl;") f))))
          (dex-monitor-exit %monitor-1)))))
  (:method "moveSharedPreferencesFrom" "(~Context;~String;)Z" (source-context name) (:public)
    (let ((from (java-self "preferencesFile" (dex-check-cast :self (java-static "base" source-context)) name)))
      (let ((to (java-self "preferencesFile" this name)))
        (let ((%monitor-1 (java-sget "preferences")))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (progn
              (dex-check-cast "~SharedPreferencesImpl;"
                (dex-invoke-virtual (java-sget "preferences") "~HashMap;" "remove" "(~Object;)~Object;"
                  (dex-invoke-virtual from "~File;" "getPath" "()~String;")))
              (dex-check-cast "~SharedPreferencesImpl;"
                (dex-invoke-virtual (java-sget "preferences") "~HashMap;" "remove" "(~Object;)~Object;"
                  (dex-invoke-virtual to "~File;" "getPath" "()~String;"))))
            (dex-monitor-exit %monitor-1)))
        (java-return (b2i (or
                            (not (dex-if-nez (dex-invoke-virtual from "~File;" "exists" "()Z")))
                            (dex-if-nez (dex-invoke-virtual from "~File;" "renameTo" "(~File;)Z" to))))))))
  (:method "deleteSharedPreferences" "(~String;)Z" (name) (:public)
    (let ((f (java-self "preferencesFile" this name)))
      (let ((%monitor-1 (java-sget "preferences")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (dex-check-cast "~SharedPreferencesImpl;"
            (dex-invoke-virtual (java-sget "preferences") "~HashMap;" "remove" "(~Object;)~Object;"
              (dex-invoke-virtual f "~File;" "getPath" "()~String;")))
          (dex-monitor-exit %monitor-1)))
      (java-return (b2i (or
                          (not (dex-if-nez (dex-invoke-virtual f "~File;" "exists" "()Z")))
                          (dex-if-nez (dex-invoke-virtual f "~File;" "delete" "()Z")))))))
  (:method "base" "(~Context;)~Context;" (c) (:private :static)
    :form
    (let ((w 0))
      (block method
        (java-loop ((java-instance w "~ContextWrapper;" c))
          (setq c (dex-invoke-virtual w "~ContextWrapper;" "getBaseContext" "()~Context;")))
        (java-return c))))
  (:method "getDatabasePath" "(~String;)~File;" (name) (:public)
    (when (dex-if-eq (dex-invoke-virtual name "~String;" "charAt" "(I)C" 0)
            (dex-sget-char "~File;" "separatorChar" "C"))
      (java-return (java-new "~File;" "(~String;)V" name)))
    (java-static "checkName" name)
    (java-return (java-new "~File;" "(~File;~String;)V"
                   (java-static "dir" (java-new "~File;" "(~File;~String;)V" (java-self "getDataDir" this)
                                        (dex-const-string "databases"))) name)))
  (:method "openOrCreateDatabase" "(~String;I~SQLiteDatabase$CursorFactory;)~SQLiteDatabase;"
      (name mode factory) (:public)
    (java-return (dex-invoke-virtual this :self "openOrCreateDatabase"
                   "(~String;I~SQLiteDatabase$CursorFactory;~DatabaseErrorHandler;)~SQLiteDatabase;" name mode
                   factory 0)))
  (:method "openOrCreateDatabase"
      "(~String;I~SQLiteDatabase$CursorFactory;~DatabaseErrorHandler;)~SQLiteDatabase;"
      (name mode factory error-handler) (:public)
    (let ((flags (dex-sget "~SQLiteDatabase;" "CREATE_IF_NECESSARY" "I")))
      (when (dex-if-nez (dex-and-int mode (dex-sget "~Context;" "MODE_ENABLE_WRITE_AHEAD_LOGGING" "I")))
        (setq flags (dex-or-int flags (dex-sget "~SQLiteDatabase;" "ENABLE_WRITE_AHEAD_LOGGING" "I"))))
      (java-return (dex-invoke-static "~SQLiteDatabase;" "openDatabase"
                     "(~String;~SQLiteDatabase$CursorFactory;I~DatabaseErrorHandler;)~SQLiteDatabase;"
                     (dex-invoke-virtual (java-self "getDatabasePath" this name) "~File;" "getPath"
                       "()~String;") factory flags error-handler))))
  (:method "moveDatabaseFrom" "(~Context;~String;)Z" (source-context name) (:public)
    (let ((from (dex-invoke-virtual source-context "~Context;" "getDatabasePath" "(~String;)~File;" name)))
      (java-return (b2i (or
                          (not (dex-if-nez (dex-invoke-virtual from "~File;" "exists" "()Z")))
                          (dex-if-nez (dex-invoke-virtual from "~File;" "renameTo" "(~File;)Z"
                                        (java-self "getDatabasePath" this name))))))))
  (:method "deleteDatabase" "(~String;)Z" (name) (:public)
    (java-return (dex-invoke-static "~SQLiteDatabase;" "deleteDatabase" "(~File;)Z"
                   (java-self "getDatabasePath" this name))))
  (:method "databaseList" "()[~String;" () (:public)
    (let ((l (dex-invoke-virtual
               (java-new "~File;" "(~File;~String;)V" (java-self "getDataDir" this)
                 (dex-const-string "databases")) "~File;" "list" "()[~String;")))
      (java-return (if (dex-if-nez l) l (dex-new-array "[~String;" 0)))))
  (:method "startActivity" "(~Intent;)V" (intent) (:public)
    (dex-invoke-virtual this :self "startActivity" "(~Intent;~Bundle;)V" intent 0))
  (:method "startActivity" "(~Intent;~Bundle;)V" (intent options) (:public)
    (dex-invoke-static "~Activities;" "start" "(~Activity;~Intent;I~Bundle;)V" 0 intent -1 options))
  (:method "startActivities" "([~Intent;)V" (intents) (:public)
    (java-for-each (i "[~Intent;" intents) (dex-invoke-virtual this :self "startActivity" "(~Intent;)V" i)))
  (:method "startActivities" "([~Intent;~Bundle;)V" (intents options) (:public)
    (java-for-each (i "[~Intent;" intents)
      (dex-invoke-virtual this :self "startActivity" "(~Intent;~Bundle;)V" i options)))
  (:method "startIntentSender" "(~IntentSender;~Intent;III)V"
      (intent fill-in-intent flags-mask flags-values extra-flags) (:public)
    (dex-throw (java-new "Landroid/content/IntentSender$SendIntentException;" "(~String;)V"
                 (dex-const-string "snx: no intent senders"))))
  (:method "sendBroadcast" "(~Intent;)V" (intent) (:public)
    (dex-invoke-static "~Broadcasts;" "send" "(~Intent;)V" intent))
  (:method "sendBroadcast" "(~Intent;~String;)V" (intent receiver-permission) (:public)
    (dex-invoke-static "~Broadcasts;" "send" "(~Intent;)V" intent))
  (:method "sendOrderedBroadcast" "(~Intent;~String;)V" (intent receiver-permission) (:public)
    (dex-invoke-static "~Broadcasts;" "send" "(~Intent;)V" intent))
  (:method "registerReceiver" "(~BroadcastReceiver;~IntentFilter;)~Intent;" (receiver filter) (:public)
    (java-return (dex-invoke-virtual this :self "registerReceiver"
                   "(~BroadcastReceiver;~IntentFilter;~String;~Handler;I)~Intent;" receiver filter 0 0 0)))
  (:method "registerReceiver" "(~BroadcastReceiver;~IntentFilter;I)~Intent;" (receiver filter flags) (:public)
    (java-return (dex-invoke-virtual this :self "registerReceiver"
                   "(~BroadcastReceiver;~IntentFilter;~String;~Handler;I)~Intent;" receiver filter 0 0 flags)))
  (:method "registerReceiver" "(~BroadcastReceiver;~IntentFilter;~String;~Handler;)~Intent;"
      (receiver filter broadcast-permission scheduler) (:public)
    (java-return (dex-invoke-virtual this :self "registerReceiver"
                   "(~BroadcastReceiver;~IntentFilter;~String;~Handler;I)~Intent;" receiver filter
                   broadcast-permission scheduler 0)))
  (:method "registerReceiver" "(~BroadcastReceiver;~IntentFilter;~String;~Handler;I)~Intent;"
      (receiver filter broadcast-permission scheduler flags) (:public)
    (java-return (dex-invoke-static "~Broadcasts;" "register"
                   "(~Context;~BroadcastReceiver;~IntentFilter;~Handler;)~Intent;" (java-self "outer" this)
                   receiver filter scheduler)))
  (:method "unregisterReceiver" "(~BroadcastReceiver;)V" (receiver) (:public)
    (dex-invoke-static "~Broadcasts;" "unregister" "(~BroadcastReceiver;)V" receiver))
  (:method "startService" "(~Intent;)~ComponentName;" (service) (:public)
    (java-return (dex-invoke-static "~Services;" "start" "(~Intent;)~ComponentName;" service)))
  (:method "startForegroundService" "(~Intent;)~ComponentName;" (service) (:public)
    (java-return (dex-invoke-static "~Services;" "start" "(~Intent;)~ComponentName;" service)))
  (:method "stopService" "(~Intent;)Z" (service) (:public)
    (java-return (dex-invoke-static "~Services;" "stop" "(~Intent;)Z" service)))
  (:method "bindService" "(~Intent;~ServiceConnection;I)Z" (service conn flags) (:public)
    (java-return (dex-invoke-static "~Services;" "bind" "(~Intent;~ServiceConnection;I)Z" service conn flags)))
  (:method "unbindService" "(~ServiceConnection;)V" (conn) (:public)
    (dex-invoke-static "~Services;" "unbind" "(~ServiceConnection;)V" conn))
  (:method "getSystemService" "(~String;)~Object;" (name) (:public)
    (when (dex-if-eqz name) (java-return 0))
    (let ((%monitor-1 (java-field "services")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (let ((s (dex-invoke-virtual (java-field "services") "~HashMap;" "get" "(~Object;)~Object;" name)))
          (when (and
                  (dex-if-eqz s)
                  (dex-if-nez (setq s (dex-invoke-static "~SystemServices;" "make"
                                        "(~Context;~String;)~Object;" (java-self "outer" this) name))))
            (dex-invoke-virtual (java-field "services") "~HashMap;" "put" "(~Object;~Object;)~Object;" name s))
          (java-return s))
        (dex-monitor-exit %monitor-1))))
  (:method "getSystemServiceName" "(~Class;)~String;" (service-class) (:public)
    (java-return (dex-invoke-static "~SystemServices;" "name" "(~Class;)~String;" service-class)))
  (:method "checkPermission" "(~String;II)I" (permission pid uid) (:public)
    (java-return (java-self "checkSelfPermission" this permission)))
  (:method "checkCallingOrSelfPermission" "(~String;)I" (permission) (:public)
    (java-return (java-self "checkSelfPermission" this permission)))
  (:method "checkSelfPermission" "(~String;)I" (permission) (:public)
    (java-return (if (dex-if-nez (dex-invoke-virtual
                                   (dex-iget-object (dex-invoke-static "~Package;" "get" "()~Package;")
                                     "~Package;" "permissions" "~ArrayList;") "~ArrayList;" "contains"
                                   "(~Object;)Z" permission))
                   (dex-sget "~PackageManager;" "PERMISSION_GRANTED" "I")
                   (dex-sget "~PackageManager;" "PERMISSION_DENIED" "I"))))
  (:method "checkCallingPermission" "(~String;)I" (permission) (:public)
    (java-return (java-self "checkSelfPermission" this permission)))
  (:method "enforceCallingOrSelfPermission" "(~String;~String;)V" (permission message) (:public)
    (when (dex-if-ne (java-self "checkSelfPermission" this permission)
            (dex-sget "~PackageManager;" "PERMISSION_GRANTED" "I"))
      (dex-throw (java-new "Ljava/lang/SecurityException;" "(~String;)V" message))))
  (:method "checkUriPermission" "(~Uri;III)I" (uri pid uid mode-flags) (:public)
    (java-return (dex-sget "~PackageManager;" "PERMISSION_GRANTED" "I")))
  (:method "grantUriPermission" "(~String;~Uri;I)V" (to-package uri mode-flags) (:public))
  (:method "revokeUriPermission" "(~Uri;I)V" (uri mode-flags) (:public))
  (:method "createPackageContext" "(~String;I)~Context;" (package-name flags) (:public)
    (when (not (dex-if-nez (dex-invoke-virtual package-name "~String;" "equals" "(~Object;)Z"
                             (java-self "getPackageName" this))))
      (dex-throw (java-new "~PackageManager$NameNotFoundException;" "(~String;)V" package-name)))
    (java-return (java-new :self "(~Resources;Z)V" (java-field "resources") (java-field "deviceProtected"))))
  (:method "createConfigurationContext" "(~Configuration;)~Context;" (override-configuration) (:public)
    (let ((c (java-new "~Configuration;" "(~Configuration;)V"
               (dex-invoke-virtual (java-field "resources") "~Resources;" "getConfiguration"
                 "()~Configuration;"))))
      (dex-invoke-virtual c "~Configuration;" "updateFrom" "(~Configuration;)I" override-configuration)
      (let ((context (java-new :self "(~Resources;Z)V"
                       (java-new "~Resources;" "(~AssetManager;~DisplayMetrics;~Configuration;)V"
                         (dex-invoke-virtual (java-field "resources") "~Resources;" "getAssets"
                           "()~AssetManager;")
                         (dex-invoke-virtual (java-field "resources") "~Resources;" "getDisplayMetrics"
                           "()~DisplayMetrics;") c) (java-field "deviceProtected"))))
        (dex-iput context :self "themeResource" "I" (java-field "themeResource"))
        (java-return context))))
  (:method "createDisplayContext" "(~Display;)~Context;" (display) (:public)
    (when (dex-if-eqz display)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "display must not be null"))))
    (let ((m (java-new "~DisplayMetrics;" "()V")))
      (dex-invoke-virtual display "~Display;" "getMetrics" "(~DisplayMetrics;)V" m)
      (let ((context (java-new :self "(~Resources;Z)V"
                       (java-new "~Resources;" "(~AssetManager;~DisplayMetrics;~Configuration;)V"
                         (dex-invoke-virtual (java-field "resources") "~Resources;" "getAssets"
                           "()~AssetManager;") m
                         (dex-invoke-virtual (java-field "resources") "~Resources;" "getConfiguration"
                           "()~Configuration;")) (java-field "deviceProtected"))))
        (dex-iput context :self "themeResource" "I" (java-field "themeResource"))
        (dex-iput-object context :self "display" "~Display;" display)
        (java-return context))))
  (:get "getDisplay" "display")
  (:method "createDeviceProtectedStorageContext" "()~Context;" () (:public)
    (java-return (java-new :self "(~Resources;Z)V" (java-field "resources") 1)))
  (:get "isDeviceProtectedStorage" "deviceProtected")
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "preferences" (java-new "~HashMap;" "()V")))
  (:method "lambda$getSharedPreferences$0" "(~File;~String;)~SharedPreferencesImpl;" (f k)
      (:private :static :synthetic)
    (java-return (java-new "~SharedPreferencesImpl;" "(~File;)V" f))))
(java-class "~Package;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "ANDROID" "~String;" (:static :final)
    (dex-const-string "http://schemas.android.com/apk/res/android"))
  (:field "info" "~PackageInfo;" (:public :final))
  (:field "application" "~ApplicationInfo;" (:public :final))
  (:fields "~ArrayList;" (:public :final) "activities" "receivers" "services" "providers")
  (:fields "~HashMap;" (:public :final) "actions" "categories")
  (:field "permissions" "~ArrayList;" (:public :final))
  (:field "enabledStates" "~HashMap;" (:public :final))
  (:field "current" "~Package;" (:private :static))
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "info" (java-new "~PackageInfo;" "()V"))
    (java-set-field "application" (java-new "~ApplicationInfo;" "()V"))
    (java-set-field "activities" (java-new "~ArrayList;" "()V"))
    (java-set-field "receivers" (java-new "~ArrayList;" "()V"))
    (java-set-field "services" (java-new "~ArrayList;" "()V"))
    (java-set-field "providers" (java-new "~ArrayList;" "()V"))
    (java-set-field "actions" (java-new "~HashMap;" "()V"))
    (java-set-field "categories" (java-new "~HashMap;" "()V"))
    (java-set-field "permissions" (java-new "~ArrayList;" "()V"))
    (java-set-field "enabledStates" (java-new "~HashMap;" "()V")))
  (:method "get" "()~Package;" () (:public :static :synchronized)
    (when (dex-if-eqz (dex-sget-object :self "current" :self))
      (dex-sput-object :self "current" :self (java-new :self "()V")))
    (java-return (dex-sget-object :self "current" :self)))
  (:method "name" "()~String;" () (:public)
    (java-return (dex-iget-object (java-field "info") "~PackageInfo;" "packageName" "~String;")))
  (:method "read" "(~Resources;)V" (res) (:public)
    (let ((data (dex-invoke-static "~Apk;" "read" "(~String;)[B" (dex-const-string "AndroidManifest.xml"))))
      (when (dex-if-eqz data)
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (dex-const-string "the APK has no AndroidManifest.xml"))))
      (dex-try-with ((block (java-new "~XmlBlock;" "([B)V" data))
                     (p (dex-invoke-virtual block "~XmlBlock;" "newParser" "()~XmlResourceParser;")))
        (let ((component 0))
          (let ((filter-actions 0))
            (let ((filter-categories 0))
              (let* ((e (dex-invoke-interface p "~XmlResourceParser;" "next" "()I")))
                (java-loop ((dex-if-ne e (dex-sget "~XmlPullParser;" "END_DOCUMENT" "I"))
                            (setq e (dex-invoke-interface p "~XmlResourceParser;" "next" "()I")))
                  (when (dex-if-eq e (dex-sget "~XmlPullParser;" "END_TAG" "I"))
                    (let ((tag (dex-invoke-interface p "~XmlResourceParser;" "getName" "()~String;")))
                      (when (or
                              (or
                                (or
                                  (or
                                    (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z"
                                                  (dex-const-string "activity")))
                                    (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z"
                                                  (dex-const-string "activity-alias"))))
                                  (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z"
                                                (dex-const-string "service"))))
                                (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z"
                                              (dex-const-string "receiver"))))
                              (dex-if-nez (dex-invoke-virtual tag "~String;" "equals" "(~Object;)Z"
                                            (dex-const-string "provider"))))
                        (setq component 0))
                      (return-from continue)))
                  (when (dex-if-ne e (dex-sget "~XmlPullParser;" "START_TAG" "I")) (return-from continue))
                  (block break-3
                    (let ((%switch-4 (dex-invoke-interface p "~XmlResourceParser;" "getName" "()~String;")))
                      (tagbody
                        (dex-string-switch %switch-4 (("manifest") case-5) (("uses-sdk") case-12)
                          (("uses-permission") case-15) (("application") case-16)
                          (("activity" "activity-alias") case-26) (("receiver") case-27) (("service") case-28)
                          (("provider") case-29) (("intent-filter") case-30) (("action") case-31)
                          (("category") case-32) (("meta-data") case-33) (:default case-34))
                        case-5
                        (let* ((%object-6 (java-field "info")))
                          (dex-iput-object %object-6 "~PackageInfo;" "packageName" "~String;"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                              "(~String;~String;)~String;" 0 (dex-const-string "package"))))
                        (let* ((%object-7 (java-field "info")))
                          (dex-iput %object-7 "~PackageInfo;" "versionCode" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                              "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "versionCode") 0)))
                        (dex-invoke-virtual (java-field "info") "~PackageInfo;" "setLongVersionCode" "(J)V"
                          (dex-int-to-long (dex-iget (java-field "info") "~PackageInfo;" "versionCode" "I")))
                        (let* ((%object-8 (java-field "info")))
                          (dex-iput-object %object-8 "~PackageInfo;" "versionName" "~String;"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                              "(~String;~String;)~String;" (java-sget "ANDROID")
                              (dex-const-string "versionName"))))
                        (let* ((%object-9 (java-field "application")))
                          (dex-iput-object %object-9 "~PackageItemInfo;" "packageName" "~String;"
                            (dex-iget-object (java-field "info") "~PackageInfo;" "packageName" "~String;")))
                        (let* ((%object-10 (java-field "application")))
                          (dex-iput-object %object-10 "~ApplicationInfo;" "processName" "~String;"
                            (dex-iget-object (java-field "info") "~PackageInfo;" "packageName" "~String;")))
                        (let* ((%object-11 (java-field "application")))
                          (dex-iput %object-11 "~ApplicationInfo;" "compileSdkVersion" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                              "(~String;~String;I)I" (java-sget "ANDROID")
                              (dex-const-string "compileSdkVersion") 0)))
                        (return-from break-3)
                        case-12
                        (let* ((%object-13 (java-field "application")))
                          (dex-iput %object-13 "~ApplicationInfo;" "minSdkVersion" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                              "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "minSdkVersion")
                              1)))
                        (let* ((%object-14 (java-field "application")))
                          (dex-iput %object-14 "~ApplicationInfo;" "targetSdkVersion" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                              "(~String;~String;I)I" (java-sget "ANDROID")
                              (dex-const-string "targetSdkVersion")
                              (dex-iget (java-field "application") "~ApplicationInfo;" "minSdkVersion" "I"))))
                        (return-from break-3)
                        case-15
                        (dex-invoke-virtual (java-field "permissions") "~ArrayList;" "add" "(~Object;)Z"
                          (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                            "(~String;~String;)~String;" (java-sget "ANDROID") (dex-const-string "name")))
                        (return-from break-3)
                        case-16
                        (let* ((%object-17 (java-field "application")))
                          (dex-iput-object %object-17 "~ApplicationInfo;" "className" "~String;"
                            (java-self "className" this
                              (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                                "(~String;~String;)~String;" (java-sget "ANDROID") (dex-const-string "name")))))
                        (let* ((%object-18 (java-field "application")))
                          (dex-iput-object %object-18 "~PackageItemInfo;" "name" "~String;"
                            (dex-iget-object (java-field "application") "~ApplicationInfo;" "className"
                              "~String;")))
                        (let* ((%object-19 (java-field "application")))
                          (dex-iput %object-19 "~ApplicationInfo;" "theme" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeResourceValue"
                              "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "theme") 0)))
                        (let* ((%object-20 (java-field "application")))
                          (dex-iput %object-20 "~PackageItemInfo;" "icon" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeResourceValue"
                              "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "icon") 0)))
                        (java-self "label" this p (java-field "application") res)
                        (let* ((%object-21 (java-field "application")))
                          (dex-iput-object %object-21 "~ApplicationInfo;" "appComponentFactory" "~String;"
                            (java-self "className" this
                              (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                                "(~String;~String;)~String;" (java-sget "ANDROID")
                                (dex-const-string "appComponentFactory")))))
                        (when (dex-if-nez (dex-invoke-interface p "~XmlResourceParser;"
                                            "getAttributeBooleanValue" "(~String;~String;Z)Z"
                                            (java-sget "ANDROID") (dex-const-string "debuggable") 0))
                          (let* ((%object-22 (java-field "application")))
                            (dex-iput %object-22 "~ApplicationInfo;" "flags" "I"
                              (dex-or-int (dex-iget %object-22 "~ApplicationInfo;" "flags" "I")
                                (dex-sget "~ApplicationInfo;" "FLAG_DEBUGGABLE" "I")))))
                        (when (dex-if-nez (dex-invoke-interface p "~XmlResourceParser;"
                                            "getAttributeBooleanValue" "(~String;~String;Z)Z"
                                            (java-sget "ANDROID") (dex-const-string "allowBackup") 1))
                          (let* ((%object-23 (java-field "application")))
                            (dex-iput %object-23 "~ApplicationInfo;" "flags" "I"
                              (dex-or-int (dex-iget %object-23 "~ApplicationInfo;" "flags" "I")
                                (dex-sget "~ApplicationInfo;" "FLAG_ALLOW_BACKUP" "I")))))
                        (when (dex-if-nez (dex-invoke-interface p "~XmlResourceParser;"
                                            "getAttributeBooleanValue" "(~String;~String;Z)Z"
                                            (java-sget "ANDROID") (dex-const-string "largeHeap") 0))
                          (let* ((%object-24 (java-field "application")))
                            (dex-iput %object-24 "~ApplicationInfo;" "flags" "I"
                              (dex-or-int (dex-iget %object-24 "~ApplicationInfo;" "flags" "I")
                                (dex-sget "~ApplicationInfo;" "FLAG_LARGE_HEAP" "I")))))
                        (let* ((%object-25 (java-field "application")))
                          (dex-iput-boolean %object-25 "~ApplicationInfo;" "enabled" "Z"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeBooleanValue"
                              "(~String;~String;Z)Z" (java-sget "ANDROID") (dex-const-string "enabled") 1)))
                        (return-from break-3)
                        case-26
                        (let ((a (java-new "~ActivityInfo;" "()V")))
                          (java-self "component" this p a res)
                          (when (dex-if-nez (dex-invoke-virtual
                                              (dex-invoke-interface p "~XmlResourceParser;" "getName"
                                                "()~String;") "~String;" "equals" "(~Object;)Z"
                                              (dex-const-string "activity-alias")))
                            (dex-iput-object a "~ActivityInfo;" "targetActivity" "~String;"
                              (java-self "className" this
                                (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                                  "(~String;~String;)~String;" (java-sget "ANDROID")
                                  (dex-const-string "targetActivity")))))
                          (dex-iput a "~ActivityInfo;" "theme" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeResourceValue"
                              "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "theme") 0))
                          (dex-iput a "~ActivityInfo;" "launchMode" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                              "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "launchMode") 0))
                          (dex-iput a "~ActivityInfo;" "screenOrientation" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                              "(~String;~String;I)I" (java-sget "ANDROID")
                              (dex-const-string "screenOrientation") -1))
                          (let ((parent (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                                          "(~String;~String;)~String;" (java-sget "ANDROID")
                                          (dex-const-string "parentActivityName"))))
                            (when (dex-if-nez parent)
                              (dex-iput-object a "~ActivityInfo;" "parentActivityName" "~String;"
                                (java-self "className" this parent)))
                            (dex-iput a "~ActivityInfo;" "configChanges" "I"
                              (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                                "(~String;~String;I)I" (java-sget "ANDROID")
                                (dex-const-string "configChanges") 0))
                            (dex-iput a "~ActivityInfo;" "softInputMode" "I"
                              (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                                "(~String;~String;I)I" (java-sget "ANDROID")
                                (dex-const-string "windowSoftInputMode") 0))
                            (dex-invoke-virtual (java-field "activities") "~ArrayList;" "add" "(~Object;)Z" a)
                            (setq component a)))
                        (return-from break-3)
                        case-27
                        (let ((r (java-new "~ActivityInfo;" "()V")))
                          (java-self "component" this p r res)
                          (dex-invoke-virtual (java-field "receivers") "~ArrayList;" "add" "(~Object;)Z" r)
                          (setq component r))
                        (return-from break-3)
                        case-28
                        (let ((s (java-new "~ServiceInfo;" "()V")))
                          (java-self "component" this p s res)
                          (dex-iput-object s "~ServiceInfo;" "permission" "~String;"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                              "(~String;~String;)~String;" (java-sget "ANDROID")
                              (dex-const-string "permission")))
                          (dex-invoke-virtual (java-field "services") "~ArrayList;" "add" "(~Object;)Z" s)
                          (setq component s))
                        (return-from break-3)
                        case-29
                        (let ((pr (java-new "~ProviderInfo;" "()V")))
                          (java-self "component" this p pr res)
                          (dex-iput-object pr "~ProviderInfo;" "authority" "~String;"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                              "(~String;~String;)~String;" (java-sget "ANDROID")
                              (dex-const-string "authorities")))
                          (dex-iput-object pr "~ProviderInfo;" "readPermission" "~String;"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                              "(~String;~String;)~String;" (java-sget "ANDROID")
                              (dex-const-string "readPermission")))
                          (dex-iput-object pr "~ProviderInfo;" "writePermission" "~String;"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                              "(~String;~String;)~String;" (java-sget "ANDROID")
                              (dex-const-string "writePermission")))
                          (dex-iput-boolean pr "~ProviderInfo;" "grantUriPermissions" "Z"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeBooleanValue"
                              "(~String;~String;Z)Z" (java-sget "ANDROID")
                              (dex-const-string "grantUriPermissions") 0))
                          (dex-iput-boolean pr "~ProviderInfo;" "multiprocess" "Z"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeBooleanValue"
                              "(~String;~String;Z)Z" (java-sget "ANDROID") (dex-const-string "multiprocess") 0))
                          (dex-iput pr "~ProviderInfo;" "initOrder" "I"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeIntValue"
                              "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "initOrder") 0))
                          (dex-invoke-virtual (java-field "providers") "~ArrayList;" "add" "(~Object;)Z" pr)
                          (setq component pr))
                        (return-from break-3)
                        case-30
                        (setq filter-actions (if (dex-if-nez component)
                                               (dex-check-cast "~ArrayList;"
                                                 (dex-invoke-virtual (java-field "actions") "~HashMap;"
                                                   "computeIfAbsent" "(~Object;~Function;)~Object;"
                                                   (dex-iget-object component "~PackageItemInfo;" "name"
                                                     "~String;") (dex-invoke-custom "~Function;" "apply"
                                                                   "(~Object;)~Object;" (:invoke-static
                                                                                          :self
                                                                                          "lambda$read$0"
                                                                                          "(~String;)~ArrayList;"))))
                                               0))
                        (setq filter-categories (if (dex-if-nez component)
                                                  (dex-check-cast "~ArrayList;"
                                                    (dex-invoke-virtual (java-field "categories") "~HashMap;"
                                                      "computeIfAbsent" "(~Object;~Function;)~Object;"
                                                      (dex-iget-object component "~PackageItemInfo;" "name"
                                                        "~String;") (dex-invoke-custom "~Function;" "apply"
                                                                      "(~Object;)~Object;" (:invoke-static
                                                                                             :self
                                                                                             "lambda$read$1"
                                                                                             "(~String;)~ArrayList;"))))
                                                  0))
                        (return-from break-3)
                        case-31
                        (when (dex-if-nez filter-actions)
                          (dex-invoke-virtual filter-actions "~ArrayList;" "add" "(~Object;)Z"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                              "(~String;~String;)~String;" (java-sget "ANDROID") (dex-const-string "name"))))
                        (return-from break-3)
                        case-32
                        (when (dex-if-nez filter-categories)
                          (dex-invoke-virtual filter-categories "~ArrayList;" "add" "(~Object;)Z"
                            (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue"
                              "(~String;~String;)~String;" (java-sget "ANDROID") (dex-const-string "name"))))
                        (return-from break-3)
                        case-33
                        (java-self "metaData" this p
                          (if (dex-if-nez component) component (java-field "application")) res)
                        (return-from break-3)
                        case-34
                        (return-from break-3))))))))))
      (let* ((%object-35 (java-field "application")))
        (dex-iput-object %object-35 "~ApplicationInfo;" "sourceDir" "~String;"
          (let* ((%object-36 (java-field "application")))
            (let ((%value-37 (dex-invoke-static "~Apk;" "path" "()~String;")))
              (dex-iput-object %object-36 "~ApplicationInfo;" "publicSourceDir" "~String;" %value-37)
              %value-37))))
      (let ((root (dex-invoke-virtual (dex-invoke-static "~Main;" "dataRoot" "()~File;") "~File;" "getPath"
                    "()~String;")))
        (let* ((%object-38 (java-field "application")))
          (dex-iput-object %object-38 "~ApplicationInfo;" "dataDir" "~String;" root))
        (let* ((%object-39 (java-field "application")))
          (dex-iput-object %object-39 "~ApplicationInfo;" "deviceProtectedDataDir" "~String;"
            (java-string ("~String;" root) "/de")))
        (let* ((%object-40 (java-field "application")))
          (dex-iput-object %object-40 "~ApplicationInfo;" "nativeLibraryDir" "~String;"
            (dex-invoke-static "~Apk;" "libraryDir" "()~String;")))
        (let ((splits (dex-invoke-static "~Apk;" "splitPaths" "()[~String;")))
          (when (dex-if-gtz (dex-array-length splits))
            (progn
              (let* ((%object-41 (java-field "application")))
                (dex-iput-object %object-41 "~ApplicationInfo;" "splitSourceDirs" "[~String;"
                  (let* ((%object-42 (java-field "application")))
                    (let ((%value-43 splits))
                      (dex-iput-object %object-42 "~ApplicationInfo;" "splitPublicSourceDirs" "[~String;"
                        %value-43)
                      %value-43))))
              (let* ((%object-44 (java-field "application")))
                (dex-iput-object %object-44 "~ApplicationInfo;" "splitNames" "[~String;"
                  (dex-invoke-static "~Apk;" "splitNames" "()[~String;")))
              (let* ((%object-45 (java-field "info")))
                (dex-iput-object %object-45 "~PackageInfo;" "splitNames" "[~String;"
                  (dex-iget-object (java-field "application") "~ApplicationInfo;" "splitNames" "[~String;")))))
          (let* ((%object-46 (java-field "application")))
            (dex-iput %object-46 "~ApplicationInfo;" "uid" "I" (dex-invoke-static "~Process;" "myUid" "()I")))
          (let* ((%object-47 (java-field "info")))
            (dex-iput-object %object-47 "~PackageInfo;" "applicationInfo" "~ApplicationInfo;"
              (java-field "application")))
          (let* ((%object-48 (java-field "info")))
            (dex-iput-object %object-48 "~PackageInfo;" "activities" "[~ActivityInfo;"
              (dex-check-cast "[~ActivityInfo;"
                (dex-invoke-virtual (java-field "activities") "~ArrayList;" "toArray" "([~Object;)[~Object;"
                  (dex-new-array "[~ActivityInfo;" 0)))))
          (let* ((%object-49 (java-field "info")))
            (dex-iput-object %object-49 "~PackageInfo;" "receivers" "[~ActivityInfo;"
              (dex-check-cast "[~ActivityInfo;"
                (dex-invoke-virtual (java-field "receivers") "~ArrayList;" "toArray" "([~Object;)[~Object;"
                  (dex-new-array "[~ActivityInfo;" 0)))))
          (let* ((%object-50 (java-field "info")))
            (dex-iput-object %object-50 "~PackageInfo;" "services" "[~ServiceInfo;"
              (dex-check-cast "[~ServiceInfo;"
                (dex-invoke-virtual (java-field "services") "~ArrayList;" "toArray" "([~Object;)[~Object;"
                  (dex-new-array "[~ServiceInfo;" 0)))))
          (let* ((%object-51 (java-field "info")))
            (dex-iput-object %object-51 "~PackageInfo;" "providers" "[~ProviderInfo;"
              (dex-check-cast "[~ProviderInfo;"
                (dex-invoke-virtual (java-field "providers") "~ArrayList;" "toArray" "([~Object;)[~Object;"
                  (dex-new-array "[~ProviderInfo;" 0)))))
          (let* ((%object-52 (java-field "info")))
            (dex-iput-object %object-52 "~PackageInfo;" "requestedPermissions" "[~String;"
              (dex-check-cast "[~String;"
                (dex-invoke-virtual (java-field "permissions") "~ArrayList;" "toArray" "([~Object;)[~Object;"
                  (dex-new-array "[~String;" 0)))))
          (let* ((%object-53 (java-field "info")))
            (dex-iput-wide %object-53 "~PackageInfo;" "firstInstallTime" "J"
              (let* ((%object-54 (java-field "info")))
                (let ((%value-55 (dex-invoke-virtual
                                   (java-new "~File;" "(~String;)V"
                                     (dex-invoke-static "~Apk;" "path" "()~String;")) "~File;" "lastModified"
                                   "()J")))
                  (dex-iput-wide %object-54 "~PackageInfo;" "lastUpdateTime" "J" %value-55)
                  %value-55))))
          (let* ((%object-56 (java-field "info")))
            (dex-iput-object %object-56 "~PackageInfo;" "signatures" "[~Signature;"
              (java-array "[~Signature;" (java-new "~Signature;" "(~String;)V" (dex-const-string "5ca71e7a")))))
          (let* ((%object-57 (java-field "info")))
            (dex-iput-object %object-57 "~PackageInfo;" "signingInfo" "~SigningInfo;"
              (java-new "~SigningInfo;" "([~Signature;)V"
                (dex-iget-object (java-field "info") "~PackageInfo;" "signatures" "[~Signature;"))))))))
  (:method "className" "(~String;)~String;" (name) (:private)
    (java-return (dex-invoke-static "~Main;" "className" "(~String;~String;)~String;"
                   (dex-iget-object (java-field "info") "~PackageInfo;" "packageName" "~String;") name)))
  (:method "label" "(~XmlResourceParser;~PackageItemInfo;~Resources;)V" (p item res) (:private)
    (let ((label-res (dex-invoke-interface p "~XmlResourceParser;" "getAttributeResourceValue"
                       "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "label") 0)))
      (if (dex-if-nez label-res)
        (dex-iput item "~PackageItemInfo;" "labelRes" "I" label-res)
        (dex-iput-object item "~PackageItemInfo;" "nonLocalizedLabel" "~CharSequence;"
          (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue" "(~String;~String;)~String;"
            (java-sget "ANDROID") (dex-const-string "label"))))))
  (:method "component" "(~XmlResourceParser;~ComponentInfo;~Resources;)V" (p c res) (:private)
    (dex-iput-object c "~PackageItemInfo;" "packageName" "~String;"
      (dex-iget-object (java-field "info") "~PackageInfo;" "packageName" "~String;"))
    (dex-iput-object c "~PackageItemInfo;" "name" "~String;"
      (java-self "className" this
        (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue" "(~String;~String;)~String;"
          (java-sget "ANDROID") (dex-const-string "name"))))
    (dex-iput-object c "~ComponentInfo;" "applicationInfo" "~ApplicationInfo;" (java-field "application"))
    (dex-iput-object c "~ComponentInfo;" "processName" "~String;"
      (dex-iget-object (java-field "application") "~ApplicationInfo;" "processName" "~String;"))
    (dex-iput-boolean c "~ComponentInfo;" "exported" "Z"
      (dex-invoke-interface p "~XmlResourceParser;" "getAttributeBooleanValue" "(~String;~String;Z)Z"
        (java-sget "ANDROID") (dex-const-string "exported") 0))
    (dex-iput-boolean c "~ComponentInfo;" "enabled" "Z"
      (dex-invoke-interface p "~XmlResourceParser;" "getAttributeBooleanValue" "(~String;~String;Z)Z"
        (java-sget "ANDROID") (dex-const-string "enabled") 1))
    (dex-iput-boolean c "~ComponentInfo;" "directBootAware" "Z"
      (dex-invoke-interface p "~XmlResourceParser;" "getAttributeBooleanValue" "(~String;~String;Z)Z"
        (java-sget "ANDROID") (dex-const-string "directBootAware") 0))
    (dex-iput c "~PackageItemInfo;" "icon" "I"
      (dex-invoke-interface p "~XmlResourceParser;" "getAttributeResourceValue" "(~String;~String;I)I"
        (java-sget "ANDROID") (dex-const-string "icon") 0))
    (java-self "label" this p c res))
  (:method "metaData" "(~XmlResourceParser;~PackageItemInfo;~Resources;)V" (p item res) (:private)
    (let ((name (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue" "(~String;~String;)~String;"
                  (java-sget "ANDROID") (dex-const-string "name"))))
      (when (dex-if-eqz name) (java-return))
      (when (dex-if-eqz (dex-iget-object item "~PackageItemInfo;" "metaData" "~Bundle;"))
        (dex-iput-object item "~PackageItemInfo;" "metaData" "~Bundle;" (java-new "~Bundle;" "()V")))
      (let ((resource (dex-invoke-interface p "~XmlResourceParser;" "getAttributeResourceValue"
                        "(~String;~String;I)I" (java-sget "ANDROID") (dex-const-string "resource") 0)))
        (when (dex-if-nez resource)
          (progn
            (dex-invoke-virtual (dex-iget-object item "~PackageItemInfo;" "metaData" "~Bundle;") "~Bundle;"
              "putInt" "(~String;I)V" name resource)
            (java-return)))
        (let ((i -1))
          (let* ((k 0))
            (java-loop ((dex-if-lt k (dex-invoke-interface p "~XmlResourceParser;" "getAttributeCount" "()I"))
                        (setq k (dex-add-int k 1)))
              (when (dex-if-eq
                      (dex-invoke-interface p "~XmlResourceParser;" "getAttributeNameResource" "(I)I" k)
                      16842788)
                (setq i k))))
          (when (dex-if-ltz i) (java-return))
          (let ((bp (dex-check-cast "~XmlBlock$Parser;" p)))
            (let ((type (dex-invoke-virtual bp "~XmlBlock$Parser;" "getAttributeDataType" "(I)I" i)))
              (let ((data (dex-invoke-virtual bp "~XmlBlock$Parser;" "getAttributeData" "(I)I" i)))
                (when (and (dex-if-eq type (dex-sget "~TypedValue;" "TYPE_REFERENCE" "I")) (dex-if-nez data))
                  (let ((v (java-new "~TypedValue;" "()V")))
                    (dex-try
                      (progn
                        (dex-invoke-virtual res "~Resources;" "getValue" "(I~TypedValue;Z)V" data v 1)
                        (setq type (dex-iget v "~TypedValue;" "type" "I"))
                        (setq data (dex-iget v "~TypedValue;" "data" "I"))
                        (when (dex-if-eq type (dex-sget "~TypedValue;" "TYPE_STRING" "I"))
                          (progn
                            (dex-invoke-virtual
                              (dex-iget-object item "~PackageItemInfo;" "metaData" "~Bundle;") "~Bundle;"
                              "putString" "(~String;~String;)V" name
                              (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;"
                                (dex-iget-object v "~TypedValue;" "string" "~CharSequence;")))
                            (java-return))))
                      (:catch ("~Resources$NotFoundException;") e
                        (dex-invoke-virtual (dex-iget-object item "~PackageItemInfo;" "metaData" "~Bundle;")
                          "~Bundle;" "putInt" "(~String;I)V" name data)
                        (java-return)))))
                (if (dex-if-eq type (dex-sget "~TypedValue;" "TYPE_INT_BOOLEAN" "I"))
                  (dex-invoke-virtual (dex-iget-object item "~PackageItemInfo;" "metaData" "~Bundle;")
                    "~Bundle;" "putBoolean" "(~String;Z)V" name (b2i (dex-if-nez data)))
                  (if (dex-if-eq type (dex-sget "~TypedValue;" "TYPE_FLOAT" "I"))
                    (dex-invoke-virtual (dex-iget-object item "~PackageItemInfo;" "metaData" "~Bundle;")
                      "~Bundle;" "putFloat" "(~String;F)V" name
                      (dex-invoke-static "~Float;" "intBitsToFloat" "(I)F" data))
                    (if (and
                          (dex-if-ge type (dex-sget "~TypedValue;" "TYPE_FIRST_INT" "I"))
                          (dex-if-le type (dex-sget "~TypedValue;" "TYPE_LAST_INT" "I")))
                      (dex-invoke-virtual (dex-iget-object item "~PackageItemInfo;" "metaData" "~Bundle;")
                        "~Bundle;" "putInt" "(~String;I)V" name data)
                      (dex-invoke-virtual (dex-iget-object item "~PackageItemInfo;" "metaData" "~Bundle;")
                        "~Bundle;" "putString" "(~String;~String;)V" name
                        (dex-invoke-interface p "~XmlResourceParser;" "getAttributeValue" "(I)~String;" i))))))))))))
  (:method "activity" "(~String;)~ActivityInfo;" (class-name) (:public)
    (java-for-each (a "~ArrayList;" (java-field "activities") :as "~ActivityInfo;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-invoke-virtual (dex-iget-object a "~PackageItemInfo;" "name" "~String;")
                          "~String;" "equals" "(~Object;)Z" class-name))
        (java-return a)))
    (java-return 0))
  (:method "service" "(~String;)~ServiceInfo;" (class-name) (:public)
    (java-for-each (s "~ArrayList;" (java-field "services") :as "~ServiceInfo;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-invoke-virtual (dex-iget-object s "~PackageItemInfo;" "name" "~String;")
                          "~String;" "equals" "(~Object;)Z" class-name))
        (java-return s)))
    (java-return 0))
  (:method "receiver" "(~String;)~ActivityInfo;" (class-name) (:public)
    (java-for-each (r "~ArrayList;" (java-field "receivers") :as "~ActivityInfo;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-invoke-virtual (dex-iget-object r "~PackageItemInfo;" "name" "~String;")
                          "~String;" "equals" "(~Object;)Z" class-name))
        (java-return r)))
    (java-return 0))
  (:method "provider" "(~String;)~ProviderInfo;" (authority) (:public)
    (java-for-each (p "~ArrayList;" (java-field "providers") :as "~ProviderInfo;" :by dex-invoke-virtual)
      (when (dex-if-eqz (dex-iget-object p "~ProviderInfo;" "authority" "~String;")) (return-from continue))
      (java-for-each (a "[~String;" (dex-invoke-virtual
                                      (dex-iget-object p "~ProviderInfo;" "authority" "~String;") "~String;"
                                      "split" "(~String;)[~String;" (dex-const-string ";")))
        (when (dex-if-nez (dex-invoke-virtual a "~String;" "equals" "(~Object;)Z" authority)) (java-return p))))
    (java-return 0))
  (:method "providerByClass" "(~String;)~ProviderInfo;" (class-name) (:public)
    (java-for-each (p "~ArrayList;" (java-field "providers") :as "~ProviderInfo;" :by dex-invoke-virtual)
      (when (dex-if-nez (dex-invoke-virtual (dex-iget-object p "~PackageItemInfo;" "name" "~String;")
                          "~String;" "equals" "(~Object;)Z" class-name))
        (java-return p)))
    (java-return 0))
  (:method "launcher" "()~String;" () (:public)
    (java-for-each (a "~ArrayList;" (java-field "activities") :as "~ActivityInfo;" :by dex-invoke-virtual)
      (let ((act (dex-check-cast "~ArrayList;"
                   (dex-invoke-virtual (java-field "actions") "~HashMap;" "get" "(~Object;)~Object;"
                     (dex-iget-object a "~PackageItemInfo;" "name" "~String;")))))
        (let ((cat (dex-check-cast "~ArrayList;"
                     (dex-invoke-virtual (java-field "categories") "~HashMap;" "get" "(~Object;)~Object;"
                       (dex-iget-object a "~PackageItemInfo;" "name" "~String;")))))
          (when (and
                  (and
                    (and
                      (dex-if-nez act)
                      (dex-if-nez (dex-invoke-virtual act "~ArrayList;" "contains" "(~Object;)Z"
                                    (dex-const-string "android.intent.action.MAIN"))))
                    (dex-if-nez cat))
                  (dex-if-nez (dex-invoke-virtual cat "~ArrayList;" "contains" "(~Object;)Z"
                                (dex-const-string "android.intent.category.LAUNCHER"))))
            (java-return (if (dex-if-nez (dex-iget-object a "~ActivityInfo;" "targetActivity" "~String;"))
                           (dex-iget-object a "~ActivityInfo;" "targetActivity" "~String;")
                           (dex-iget-object a "~PackageItemInfo;" "name" "~String;")))))))
    (java-return 0))
  (:method "enabledState" "(~ComponentName;)I" (c) (:public :synchronized)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Integer;"
                     (dex-invoke-virtual (java-field "enabledStates") "~HashMap;" "getOrDefault"
                       "(~Object;~Object;)~Object;"
                       (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;")
                       (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 0))) "~Integer;" "intValue"
                   "()I")))
  (:method "setEnabledState" "(~ComponentName;I)V" (c state) (:public :synchronized)
    (dex-check-cast "~Integer;"
      (dex-invoke-virtual (java-field "enabledStates") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;")
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" state))))
  (:method "lambda$read$0" "(~String;)~ArrayList;" (k) (:private :static :synthetic)
    (java-return (java-new "~ArrayList;" "()V")))
  (:method "lambda$read$1" "(~String;)~ArrayList;" (k) (:private :static :synthetic)
    (java-return (java-new "~ArrayList;" "()V"))))
(java-class "~PackageManagerImpl;"
  (:super "~PackageManager;" :access (:public :final) :source t)
  (:field "instance" "~PackageManagerImpl;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "get" "()~PackageManagerImpl;" () (:public :static)
    (java-return (dex-sget-object :self "instance" :self)))
  (:method "pkg" "()~Package;" () (:private :static)
    (java-return (dex-invoke-static "~Package;" "get" "()~Package;")))
  (:method "check" "(~String;)V" (package-name) (:private :static)
    (when (not (dex-if-nez (dex-invoke-virtual
                             (dex-invoke-virtual (java-static "pkg") "~Package;" "name" "()~String;")
                             "~String;" "equals" "(~Object;)Z" package-name)))
      (dex-throw (java-new "~PackageManager$NameNotFoundException;" "(~String;)V" package-name))))
  (:method "check" "(~ComponentInfo;~ComponentName;)~ComponentInfo;" (info c) (:private :static)
    (when (dex-if-eqz info)
      (dex-throw (java-new "~PackageManager$NameNotFoundException;" "(~String;)V"
                   (dex-invoke-virtual c "~ComponentName;" "flattenToString" "()~String;"))))
    (java-return info))
  (:method "enabled" "(~ComponentInfo;)Z" (c) (:private)
    (let ((state (dex-invoke-virtual (java-static "pkg") "~Package;" "enabledState" "(~ComponentName;)I"
                   (java-new "~ComponentName;" "(~String;~String;)V"
                     (dex-iget-object c "~PackageItemInfo;" "packageName" "~String;")
                     (dex-iget-object c "~PackageItemInfo;" "name" "~String;")))))
      (java-return (if (dex-if-eq state (dex-sget "~PackageManager;" "COMPONENT_ENABLED_STATE_DEFAULT" "I"))
                     (dex-iget-boolean c "~ComponentInfo;" "enabled" "Z")
                     (b2i (dex-if-eq state (dex-sget "~PackageManager;" "COMPONENT_ENABLED_STATE_ENABLED" "I")))))))
  (:method "getPackageInfo" "(~String;I)~PackageInfo;" (package-name flags) (:public)
    (dex-invoke-static :self "check" "(~String;)V" package-name)
    (java-return (dex-iget-object (java-static "pkg") "~Package;" "info" "~PackageInfo;")))
  (:method "getApplicationInfo" "(~String;I)~ApplicationInfo;" (package-name flags) (:public)
    (dex-invoke-static :self "check" "(~String;)V" package-name)
    (java-return (dex-iget-object (java-static "pkg") "~Package;" "application" "~ApplicationInfo;")))
  (:method "getActivityInfo" "(~ComponentName;I)~ActivityInfo;" (c flags) (:public)
    (java-return (dex-check-cast "~ActivityInfo;"
                   (dex-invoke-static :self "check" "(~ComponentInfo;~ComponentName;)~ComponentInfo;"
                     (dex-invoke-virtual (java-static "pkg") "~Package;" "activity" "(~String;)~ActivityInfo;"
                       (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;")) c))))
  (:method "getReceiverInfo" "(~ComponentName;I)~ActivityInfo;" (c flags) (:public)
    (java-return (dex-check-cast "~ActivityInfo;"
                   (dex-invoke-static :self "check" "(~ComponentInfo;~ComponentName;)~ComponentInfo;"
                     (dex-invoke-virtual (java-static "pkg") "~Package;" "receiver" "(~String;)~ActivityInfo;"
                       (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;")) c))))
  (:method "getServiceInfo" "(~ComponentName;I)~ServiceInfo;" (c flags) (:public)
    (java-return (dex-check-cast "~ServiceInfo;"
                   (dex-invoke-static :self "check" "(~ComponentInfo;~ComponentName;)~ComponentInfo;"
                     (dex-invoke-virtual (java-static "pkg") "~Package;" "service" "(~String;)~ServiceInfo;"
                       (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;")) c))))
  (:method "getProviderInfo" "(~ComponentName;I)~ProviderInfo;" (c flags) (:public)
    (java-return (dex-check-cast "~ProviderInfo;"
                   (dex-invoke-static :self "check" "(~ComponentInfo;~ComponentName;)~ComponentInfo;"
                     (dex-invoke-virtual (java-static "pkg") "~Package;" "providerByClass"
                       "(~String;)~ProviderInfo;"
                       (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;")) c))))
  (:method "resolveContentProvider" "(~String;I)~ProviderInfo;" (authority flags) (:public)
    (java-return (dex-invoke-virtual (java-static "pkg") "~Package;" "provider" "(~String;)~ProviderInfo;"
                   authority)))
  (:method "getInstalledPackages" "(I)~List;" (flags) (:public)
    (java-return (dex-invoke-static "~Collections;" "singletonList" "(~Object;)~List;"
                   (dex-iget-object (java-static "pkg") "~Package;" "info" "~PackageInfo;"))))
  (:method "getInstalledApplications" "(I)~List;" (flags) (:public)
    (java-return (dex-invoke-static "~Collections;" "singletonList" "(~Object;)~List;"
                   (dex-iget-object (java-static "pkg") "~Package;" "application" "~ApplicationInfo;"))))
  (:method "matches" "(~ComponentInfo;~Intent;)Z" (c intent) (:private)
    (let ((explicit (dex-invoke-virtual intent "~Intent;" "getComponent" "()~ComponentName;")))
      (when (dex-if-nez explicit)
        (java-return (dex-invoke-virtual
                       (dex-invoke-virtual explicit "~ComponentName;" "getClassName" "()~String;") "~String;"
                       "equals" "(~Object;)Z" (dex-iget-object c "~PackageItemInfo;" "name" "~String;"))))
      (when (and
              (dex-if-nez (dex-invoke-virtual intent "~Intent;" "getPackage" "()~String;"))
              (not (dex-if-nez (dex-invoke-virtual
                                 (dex-invoke-virtual intent "~Intent;" "getPackage" "()~String;") "~String;"
                                 "equals" "(~Object;)Z" (dex-invoke-virtual (java-static "pkg") "~Package;"
                                                          "name" "()~String;")))))
        (java-return 0))
      (let ((actions (dex-check-cast "~ArrayList;"
                       (dex-invoke-virtual
                         (dex-iget-object (java-static "pkg") "~Package;" "actions" "~HashMap;") "~HashMap;"
                         "get" "(~Object;)~Object;" (dex-iget-object c "~PackageItemInfo;" "name" "~String;")))))
        (let ((categories (dex-check-cast "~ArrayList;"
                            (dex-invoke-virtual
                              (dex-iget-object (java-static "pkg") "~Package;" "categories" "~HashMap;")
                              "~HashMap;" "get" "(~Object;)~Object;"
                              (dex-iget-object c "~PackageItemInfo;" "name" "~String;")))))
          (when (or
                  (or
                    (dex-if-eqz actions)
                    (dex-if-eqz (dex-invoke-virtual intent "~Intent;" "getAction" "()~String;")))
                  (not (dex-if-nez (dex-invoke-interface actions "~List;" "contains" "(~Object;)Z"
                                     (dex-invoke-virtual intent "~Intent;" "getAction" "()~String;")))))
            (java-return 0))
          (when (dex-if-nez (dex-invoke-virtual intent "~Intent;" "getCategories" "()~Set;"))
            (java-for-each (category "~Set;" (dex-invoke-virtual intent "~Intent;" "getCategories" "()~Set;")
                             :as "~String;")
              (when (or
                      (dex-if-eqz categories)
                      (not (dex-if-nez (dex-invoke-interface categories "~List;" "contains" "(~Object;)Z"
                                         category))))
                (java-return 0))))
          (java-return 1)))))
  (:method "query" "(~List;~Intent;I~BiConsumer;)~List;" (components intent flags set) (:private)
    (let ((out (java-new "~ArrayList;" "()V")))
      (java-for-each (c "~List;" components :as "~ComponentInfo;")
        (when (or
                (not (dex-if-nez (java-self "matches" this c intent)))
                (and
                  (dex-if-eqz (dex-and-int flags (dex-sget "~PackageManager;" "MATCH_DISABLED_COMPONENTS" "I")))
                  (not (dex-if-nez (java-self "enabled" this c)))))
          (return-from continue))
        (let ((r (java-new "~ResolveInfo;" "()V")))
          (dex-invoke-interface set "~BiConsumer;" "accept" "(~Object;~Object;)V" r c)
          (dex-iput-object r "~ResolveInfo;" "resolvePackageName" "~String;"
            (dex-iget-object c "~PackageItemInfo;" "packageName" "~String;"))
          (dex-iput-boolean r "~ResolveInfo;" "isDefault" "Z" 1)
          (dex-invoke-virtual out "~ArrayList;" "add" "(~Object;)Z" r)))
      (java-return out)))
  (:method "queryIntentActivities" "(~Intent;I)~List;" (intent flags) (:public)
    (java-return (java-self "query" this
                   (dex-iget-object (java-static "pkg") "~Package;" "activities" "~ArrayList;") intent flags
                   (dex-invoke-custom "~BiConsumer;" "accept" "(~Object;~Object;)V"
                     (:invoke-static :self "lambda$queryIntentActivities$0" "(~ResolveInfo;~ActivityInfo;)V")))))
  (:method "queryIntentServices" "(~Intent;I)~List;" (intent flags) (:public)
    (java-return (java-self "query" this
                   (dex-iget-object (java-static "pkg") "~Package;" "services" "~ArrayList;") intent flags
                   (dex-invoke-custom "~BiConsumer;" "accept" "(~Object;~Object;)V"
                     (:invoke-static :self "lambda$queryIntentServices$1" "(~ResolveInfo;~ServiceInfo;)V")))))
  (:method "queryBroadcastReceivers" "(~Intent;I)~List;" (intent flags) (:public)
    (java-return (java-self "query" this
                   (dex-iget-object (java-static "pkg") "~Package;" "receivers" "~ArrayList;") intent flags
                   (dex-invoke-custom "~BiConsumer;" "accept" "(~Object;~Object;)V"
                     (:invoke-static :self "lambda$queryBroadcastReceivers$2" "(~ResolveInfo;~ActivityInfo;)V")))))
  (:method "queryIntentContentProviders" "(~Intent;I)~List;" (intent flags) (:public)
    (java-return (java-self "query" this
                   (dex-iget-object (java-static "pkg") "~Package;" "providers" "~ArrayList;") intent flags
                   (dex-invoke-custom "~BiConsumer;" "accept" "(~Object;~Object;)V"
                     (:invoke-static :self "lambda$queryIntentContentProviders$3"
                       "(~ResolveInfo;~ProviderInfo;)V")))))
  (:method "resolveActivity" "(~Intent;I)~ResolveInfo;" (intent flags) (:public)
    (let ((l (java-self "queryIntentActivities" this intent flags)))
      (java-return (if (dex-if-nez (dex-invoke-interface l "~List;" "isEmpty" "()Z"))
                     0
                     (dex-check-cast "~ResolveInfo;" (dex-invoke-interface l "~List;" "get" "(I)~Object;" 0))))))
  (:method "resolveService" "(~Intent;I)~ResolveInfo;" (intent flags) (:public)
    (let ((l (java-self "queryIntentServices" this intent flags)))
      (java-return (if (dex-if-nez (dex-invoke-interface l "~List;" "isEmpty" "()Z"))
                     0
                     (dex-check-cast "~ResolveInfo;" (dex-invoke-interface l "~List;" "get" "(I)~Object;" 0))))))
  (:method "getLaunchIntentForPackage" "(~String;)~Intent;" (package-name) (:public)
    (let ((launcher (dex-invoke-virtual (java-static "pkg") "~Package;" "launcher" "()~String;")))
      (when (or
              (dex-if-eqz launcher)
              (not (dex-if-nez (dex-invoke-virtual package-name "~String;" "equals" "(~Object;)Z"
                                 (dex-invoke-virtual (java-static "pkg") "~Package;" "name" "()~String;")))))
        (java-return 0))
      (java-return (dex-invoke-virtual
                     (dex-invoke-virtual
                       (dex-invoke-virtual
                         (java-new "~Intent;" "(~String;)V"
                           (dex-sget-object "~Intent;" "ACTION_MAIN" "~String;")) "~Intent;" "addCategory"
                         "(~String;)~Intent;" (dex-sget-object "~Intent;" "CATEGORY_LAUNCHER" "~String;"))
                       "~Intent;" "setClassName" "(~String;~String;)~Intent;" package-name launcher)
                     "~Intent;" "addFlags" "(I)~Intent;" (dex-sget "~Intent;" "FLAG_ACTIVITY_NEW_TASK" "I")))))
  (:method "checkPermission" "(~String;~String;)I" (perm-name package-name) (:public)
    (java-return (if (and
                       (dex-if-nez (dex-invoke-virtual
                                     (dex-invoke-virtual (java-static "pkg") "~Package;" "name" "()~String;")
                                     "~String;" "equals" "(~Object;)Z" package-name))
                       (dex-if-nez (dex-invoke-virtual
                                     (dex-iget-object (java-static "pkg") "~Package;" "permissions"
                                       "~ArrayList;") "~ArrayList;" "contains" "(~Object;)Z" perm-name)))
                   (dex-sget "~PackageManager;" "PERMISSION_GRANTED" "I")
                   (dex-sget "~PackageManager;" "PERMISSION_DENIED" "I"))))
  (:method "hasSystemFeature" "(~String;)Z" (feature-name) (:public)
    (java-return (block switch-1
                   (let ((%switch-2 feature-name))
                     (tagbody
                       (dex-string-switch %switch-2
                         (("android.hardware.touchscreen" "android.hardware.touchscreen.multitouch"
                            "android.hardware.screen.portrait" "android.hardware.screen.landscape"
                            "android.software.app_widgets" "android.hardware.faketouch"
                            "android.hardware.vulkan.level" "android.hardware.vulkan.version"
                            "android.hardware.wifi")
                          case-3) (:default case-4))
                       case-3
                       (return-from switch-1 1)
                       case-4
                       (return-from switch-1 0))))))
  (:method "setComponentEnabledSetting" "(~ComponentName;II)V" (component-name new-state flags)
      (:public :synchronized)
    (dex-invoke-virtual (java-static "pkg") "~Package;" "setEnabledState" "(~ComponentName;I)V" component-name
      new-state))
  (:method "getComponentEnabledSetting" "(~ComponentName;)I" (component-name) (:public :synchronized)
    (java-return (dex-invoke-virtual (java-static "pkg") "~Package;" "enabledState" "(~ComponentName;)I"
                   component-name)))
  (:method "setApplicationEnabledSetting" "(~String;II)V" (package-name new-state flags) (:public))
  (:method "getApplicationEnabledSetting" "(~String;)I" (package-name) (:public)
    (java-return (dex-sget "~PackageManager;" "COMPONENT_ENABLED_STATE_DEFAULT" "I")))
  (:method "getInstallerPackageName" "(~String;)~String;" (package-name) (:public) (java-return 0))
  (:method "getApplicationLabel" "(~ApplicationInfo;)~CharSequence;" (info) (:public)
    (java-return (dex-invoke-virtual info "~ApplicationInfo;" "loadLabel" "(~PackageManager;)~CharSequence;"
                   this)))
  (:method "getApplicationIcon" "(~ApplicationInfo;)~Drawable;" (info) (:public)
    (java-return (java-new "~ColorDrawable;" "(I)V" 0)))
  (:method "getApplicationIcon" "(~String;)~Drawable;" (package-name) (:public)
    (dex-invoke-static :self "check" "(~String;)V" package-name)
    (java-return (java-new "~ColorDrawable;" "(I)V" 0)))
  (:method "getText" "(~String;I~ApplicationInfo;)~CharSequence;" (package-name resid app-info) (:public)
    (dex-try
      (java-return (dex-invoke-virtual (dex-invoke-static "~App;" "resources" "()~Resources;") "~Resources;"
                     "getText" "(I)~CharSequence;" resid))
      (:catch ("~Resources$NotFoundException;") e (java-return 0))))
  (:method "getResourcesForApplication" "(~ApplicationInfo;)~Resources;" (app) (:public)
    (dex-invoke-static :self "check" "(~String;)V"
      (dex-iget-object app "~PackageItemInfo;" "packageName" "~String;"))
    (java-return (dex-invoke-static "~App;" "resources" "()~Resources;")))
  (:method "getResourcesForApplication" "(~String;)~Resources;" (package-name) (:public)
    (dex-invoke-static :self "check" "(~String;)V" package-name)
    (java-return (dex-invoke-static "~App;" "resources" "()~Resources;")))
  (:method "getPackagesForUid" "(I)[~String;" (uid) (:public)
    (java-return (if (dex-if-eq uid (dex-invoke-static "~Process;" "myUid" "()I"))
                   (java-array "[~String;" (dex-invoke-virtual (java-static "pkg") "~Package;" "name"
                                             "()~String;"))
                   0)))
  (:method "getNameForUid" "(I)~String;" (uid) (:public)
    (java-return (if (dex-if-eq uid (dex-invoke-static "~Process;" "myUid" "()I"))
                   (dex-invoke-virtual (java-static "pkg") "~Package;" "name" "()~String;")
                   0)))
  (:method "getPackageUid" "(~String;I)I" (package-name flags) (:public)
    (dex-invoke-static :self "check" "(~String;)V" package-name)
    (java-return (dex-invoke-static "~Process;" "myUid" "()I")))
  (:method "isSafeMode" "()Z" () (:public) (java-return 0))
  (:method "getPermissionInfo" "(~String;I)~PermissionInfo;" (perm-name flags) (:public)
    (let ((p (java-new "~PermissionInfo;" "()V")))
      (dex-iput-object p "~PackageItemInfo;" "name" "~String;" perm-name)
      (dex-iput-object p "~PackageItemInfo;" "packageName" "~String;" (dex-const-string "android"))
      (java-return p)))
  (:method "checkSignatures" "(~String;~String;)I" (package-name1 package-name2) (:public)
    (java-return (if (and
                       (dex-if-nez (dex-invoke-virtual package-name1 "~String;" "equals" "(~Object;)Z"
                                     package-name2))
                       (dex-if-nez (dex-invoke-virtual package-name1 "~String;" "equals" "(~Object;)Z"
                                     (dex-invoke-virtual (java-static "pkg") "~Package;" "name" "()~String;"))))
                   (dex-sget "~PackageManager;" "SIGNATURE_MATCH" "I")
                   (dex-sget "~PackageManager;" "SIGNATURE_UNKNOWN_PACKAGE" "I"))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "instance" :self (java-new :self "()V")))
  (:method "lambda$queryIntentActivities$0" "(~ResolveInfo;~ActivityInfo;)V" (r c)
      (:private :static :synthetic)
    (let ((%value-1 c)) (dex-iput-object r "~ResolveInfo;" "activityInfo" "~ActivityInfo;" %value-1) %value-1))
  (:method "lambda$queryIntentServices$1" "(~ResolveInfo;~ServiceInfo;)V" (r c) (:private :static :synthetic)
    (let ((%value-1 c)) (dex-iput-object r "~ResolveInfo;" "serviceInfo" "~ServiceInfo;" %value-1) %value-1))
  (:method "lambda$queryBroadcastReceivers$2" "(~ResolveInfo;~ActivityInfo;)V" (r c)
      (:private :static :synthetic)
    (let ((%value-1 c)) (dex-iput-object r "~ResolveInfo;" "activityInfo" "~ActivityInfo;" %value-1) %value-1))
  (:method "lambda$queryIntentContentProviders$3" "(~ResolveInfo;~ProviderInfo;)V" (r c)
      (:private :static :synthetic)
    (let ((%value-1 c)) (dex-iput-object r "~ResolveInfo;" "providerInfo" "~ProviderInfo;" %value-1) %value-1)))
(java-class "~Providers;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "byAuthority" "~HashMap;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "install" "()V" () (:public :static)
    (let ((providers (java-new "~ArrayList;" "(~Collection;)V"
                       (dex-iget-object (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;"
                         "providers" "~ArrayList;"))))
      (dex-invoke-virtual providers "~ArrayList;" "sort" "(~Comparator;)V"
        (dex-invoke-custom "~Comparator;" "compare" "(~Object;~Object;)I"
          (:invoke-static :self "lambda$install$0" "(~ProviderInfo;~ProviderInfo;)I")))
      (java-for-each (info "~ArrayList;" providers :as "~ProviderInfo;" :by dex-invoke-virtual)
        (when (and
                (not (dex-if-nez (dex-iget-boolean info "~ComponentInfo;" "enabled" "Z")))
                (dex-if-ne
                  (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;"
                    "enabledState" "(~ComponentName;)I"
                    (java-new "~ComponentName;" "(~String;~String;)V"
                      (dex-iget-object info "~PackageItemInfo;" "packageName" "~String;")
                      (dex-iget-object info "~PackageItemInfo;" "name" "~String;"))) 1))
          (return-from continue))
        (let ((p 0))
          (dex-try
            (setq p (dex-invoke-virtual (dex-invoke-static "~App;" "factory" "()~AppComponentFactory;")
                      "~AppComponentFactory;" "instantiateProvider" "(~ClassLoader;~String;)~ContentProvider;"
                      (dex-invoke-static "~App;" "classLoader" "()~ClassLoader;")
                      (dex-iget-object info "~PackageItemInfo;" "name" "~String;")))
            (:catch ("~ReflectiveOperationException;") e
              (dex-throw (java-new "~RuntimeException;" "(~String;~Throwable;)V"
                           (java-string "Unable to get provider "
                             ("~String;" (dex-iget-object info "~PackageItemInfo;" "name" "~String;"))) e))))
          (let ((%monitor-3 (java-sget "byAuthority")))
            (dex-monitor-enter %monitor-3)
            (unwind-protect
              (when (dex-if-nez (dex-iget-object info "~ProviderInfo;" "authority" "~String;"))
                (java-for-each (a "[~String;" (dex-invoke-virtual
                                                (dex-iget-object info "~ProviderInfo;" "authority" "~String;")
                                                "~String;" "split" "(~String;)[~String;"
                                                (dex-const-string ";")))
                  (dex-check-cast "~ContentProvider;"
                    (dex-invoke-virtual (java-sget "byAuthority") "~HashMap;" "put"
                      "(~Object;~Object;)~Object;" a p))))
              (dex-monitor-exit %monitor-3)))
          (dex-invoke-virtual p "~ContentProvider;" "attachInfo" "(~Context;~ProviderInfo;)V"
            (dex-invoke-static "~App;" "application" "()~Application;") info)))))
  (:method "system" "(~String;)~ContentProvider;" (authority) (:private :static)
    (when (not (dex-if-nez (dex-invoke-virtual
                             (dex-sget-object "~ExternalStorageProvider;" "AUTHORITY" "~String;") "~String;"
                             "equals" "(~Object;)Z" authority)))
      (java-return 0))
    (let ((info (java-new "~ProviderInfo;" "()V")))
      (dex-iput-object info "~ProviderInfo;" "authority" "~String;" authority)
      (dex-iput-object info "~PackageItemInfo;" "packageName" "~String;"
        (dex-const-string "com.android.externalstorage"))
      (dex-iput-object info "~PackageItemInfo;" "name" "~String;"
        (dex-invoke-virtual (dex-const-class "~ExternalStorageProvider;") "~Class;" "getName" "()~String;"))
      (dex-iput-boolean info "~ComponentInfo;" "exported" "Z" 1)
      (dex-iput-boolean info "~ProviderInfo;" "grantUriPermissions" "Z" 1)
      (let ((p (java-new "~ExternalStorageProvider;" "()V")))
        (dex-invoke-virtual p "~ContentProvider;" "attachInfo" "(~Context;~ProviderInfo;)V"
          (dex-invoke-static "~App;" "application" "()~Application;") info)
        (dex-check-cast "~ContentProvider;"
          (dex-invoke-virtual (java-sget "byAuthority") "~HashMap;" "put" "(~Object;~Object;)~Object;"
            authority p))
        (java-return p))))
  (:method "get" "(~String;)~ContentProvider;" (authority) (:static)
    (let ((%monitor-1 (java-sget "byAuthority")))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (let ((p (dex-check-cast "~ContentProvider;"
                   (dex-invoke-virtual (java-sget "byAuthority") "~HashMap;" "get" "(~Object;)~Object;"
                     authority))))
          (java-return (if (dex-if-nez p) p (java-static "system" authority))))
        (dex-monitor-exit %monitor-1))))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "byAuthority" (java-new "~HashMap;" "()V")))
  (:method "lambda$install$0" "(~ProviderInfo;~ProviderInfo;)I" (a b) (:private :static :synthetic)
    (java-return (dex-invoke-static "~Integer;" "compare" "(II)I"
                   (dex-iget b "~ProviderInfo;" "initOrder" "I") (dex-iget a "~ProviderInfo;" "initOrder" "I")))))
(java-class "~Services;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "running" "~HashMap;" (:private :static :final))
  (:field "connections" "~IdentityHashMap;" (:private :static :final))
  (:field "main" "~Handler;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "resolve" "(~Intent;)~ServiceInfo;" (intent) (:private :static)
    (let ((c (dex-invoke-virtual intent "~Intent;" "getComponent" "()~ComponentName;")))
      (when (dex-if-nez c)
        (java-return (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;"
                       "service" "(~String;)~ServiceInfo;"
                       (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;"))))
      (let ((r (dex-invoke-virtual (dex-invoke-static "~PackageManagerImpl;" "get" "()~PackageManagerImpl;")
                 "~PackageManagerImpl;" "resolveService" "(~Intent;I)~ResolveInfo;" intent 0)))
        (java-return (if (dex-if-nez r) (dex-iget-object r "~ResolveInfo;" "serviceInfo" "~ServiceInfo;") 0)))))
  (:method "create" "(~ServiceInfo;~Intent;)~Services$Running;" (info intent) (:private :static :synchronized)
    (let ((r (dex-check-cast "~Services$Running;"
               (dex-invoke-virtual (java-sget "running") "~HashMap;" "get" "(~Object;)~Object;"
                 (dex-iget-object info "~PackageItemInfo;" "name" "~String;")))))
      (when (dex-if-nez r) (java-return r))
      (let ((s 0))
        (dex-try
          (setq s (dex-invoke-virtual (dex-invoke-static "~App;" "factory" "()~AppComponentFactory;")
                    "~AppComponentFactory;" "instantiateService" "(~ClassLoader;~String;~Intent;)~Service;"
                    (dex-invoke-static "~App;" "classLoader" "()~ClassLoader;")
                    (dex-iget-object info "~PackageItemInfo;" "name" "~String;") intent))
          (:catch ("~ReflectiveOperationException;") e
            (dex-throw (java-new "~RuntimeException;" "(~String;~Throwable;)V"
                         (java-string "Unable to instantiate service "
                           ("~String;" (dex-iget-object info "~PackageItemInfo;" "name" "~String;"))) e))))
        (let ((base (dex-invoke-static "~App;" "context" "(I)~ContextImpl;" 0)))
          (dex-invoke-virtual s "~Service;" "attachService" "(~Context;~Application;)V" base
            (dex-invoke-static "~App;" "application" "()~Application;"))
          (dex-invoke-virtual base "~ContextImpl;" "setOuter" "(~Context;)V" s)
          (setq r (java-new "~Services$Running;" "(~Service;~ServiceInfo;)V" s info))
          (dex-check-cast "~Services$Running;"
            (dex-invoke-virtual (java-sget "running") "~HashMap;" "put" "(~Object;~Object;)~Object;"
              (dex-iget-object info "~PackageItemInfo;" "name" "~String;") r))
          (dex-invoke-virtual s "~Service;" "onCreate" "()V")
          (java-return r)))))
  (:method "get" "(~ComponentName;)~Service;" (c) (:public :static)
    (let ((info (dex-invoke-virtual (dex-invoke-static "~Package;" "get" "()~Package;") "~Package;" "service"
                  "(~String;)~ServiceInfo;"
                  (dex-invoke-virtual c "~ComponentName;" "getClassName" "()~String;"))))
      (java-return (if (dex-if-nez info)
                     (dex-iget-object
                       (java-static "create" info
                         (dex-invoke-virtual (java-new "~Intent;" "()V") "~Intent;" "setComponent"
                           "(~ComponentName;)~Intent;" c)) "~Services$Running;" "service" "~Service;")
                     0))))
  (:method "start" "(~Intent;)~ComponentName;" (intent) (:static)
    (let ((info (java-static "resolve" intent)))
      (when (dex-if-eqz info) (java-return 0))
      (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-static :self "lambda$start$0" "(~ServiceInfo;~Intent;)V") info intent))
      (java-return (java-new "~ComponentName;" "(~String;~String;)V"
                     (dex-iget-object info "~PackageItemInfo;" "packageName" "~String;")
                     (dex-iget-object info "~PackageItemInfo;" "name" "~String;")))))
  (:method "stop" "(~Intent;)Z" (intent) (:static)
    (let ((info (java-static "resolve" intent)))
      (let ((r 0))
        (let ((%monitor-1 (dex-const-class :self)))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (setq r (if (dex-if-nez info)
                      (dex-check-cast "~Services$Running;"
                        (dex-invoke-virtual (java-sget "running") "~HashMap;" "get" "(~Object;)~Object;"
                          (dex-iget-object info "~PackageItemInfo;" "name" "~String;")))
                      0))
            (dex-monitor-exit %monitor-1)))
        (when (dex-if-eqz r) (java-return 0))
        (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
          (dex-invoke-custom "~Runnable;" "run" "()V"
            (:invoke-static :self "lambda$stop$1" "(~Services$Running;)V") r))
        (java-return 1))))
  (:method "stop" "(~Service;)V" (service) (:public :static)
    (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-static :self "lambda$stop$2" "(~Service;)V")
        service)))
  (:method "stop" "(~Services$Running;)V" (r) (:private :static)
    (dex-iput-boolean r "~Services$Running;" "started" "Z" 0)
    (when (not (dex-if-nez (dex-invoke-virtual
                             (dex-iget-object r "~Services$Running;" "connections" "~ArrayList;")
                             "~ArrayList;" "isEmpty" "()Z")))
      (java-return))
    (let ((%monitor-1 (dex-const-class :self)))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-check-cast "~Services$Running;"
          (dex-invoke-virtual (java-sget "running") "~HashMap;" "remove" "(~Object;)~Object;"
            (dex-iget-object (dex-iget-object r "~Services$Running;" "info" "~ServiceInfo;")
              "~PackageItemInfo;" "name" "~String;")))
        (dex-monitor-exit %monitor-1)))
    (dex-invoke-virtual (dex-iget-object r "~Services$Running;" "service" "~Service;") "~Service;" "onDestroy"
      "()V"))
  (:method "bind" "(~Intent;~ServiceConnection;I)Z" (intent conn flags) (:static)
    (let ((info (java-static "resolve" intent)))
      (when (dex-if-eqz info) (java-return 0))
      (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-static :self "lambda$bind$3" "(~ServiceInfo;~Intent;~ServiceConnection;)V") info intent
          conn))
      (java-return 1)))
  (:method "unbind" "(~ServiceConnection;)V" (conn) (:static)
    (dex-invoke-virtual (java-sget "main") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V"
        (:invoke-static :self "lambda$unbind$4" "(~ServiceConnection;)V") conn)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "running" (java-new "~HashMap;" "()V"))
    (java-sput "connections" (java-new "~IdentityHashMap;" "()V"))
    (java-sput "main" (java-new "~Handler;" "(~Looper;)V"
                        (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))
  (:method "lambda$start$0" "(~ServiceInfo;~Intent;)V" (info intent) (:private :static :synthetic)
    (let ((r (java-static "create" info intent)))
      (dex-iput-boolean r "~Services$Running;" "started" "Z" 1)
      (dex-invoke-virtual (dex-iget-object r "~Services$Running;" "service" "~Service;") "~Service;"
        "onStartCommand" "(~Intent;II)I" intent 0
        (let* ((%old-1 (dex-iget r "~Services$Running;" "startId" "I")) (%new-2 (dex-add-int %old-1 1)))
          (dex-iput r "~Services$Running;" "startId" "I" %new-2)
          %new-2))))
  (:method "lambda$stop$1" "(~Services$Running;)V" (r) (:private :static :synthetic)
    (dex-invoke-static :self "stop" "(~Services$Running;)V" r))
  (:method "lambda$stop$2" "(~Service;)V" (service) (:private :static :synthetic)
    (let ((r 0))
      (let ((%monitor-1 (dex-const-class :self)))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (progn
            (setq r 0)
            (java-for-each (x "~Collection;"
                             (dex-invoke-virtual (java-sget "running") "~HashMap;" "values" "()~Collection;")
                             :as "~Services$Running;")
              (when (dex-if-eq (dex-iget-object x "~Services$Running;" "service" "~Service;") service)
                (setq r x))))
          (dex-monitor-exit %monitor-1)))
      (when (dex-if-nez r) (dex-invoke-static :self "stop" "(~Services$Running;)V" r))))
  (:method "lambda$bind$3" "(~ServiceInfo;~Intent;~ServiceConnection;)V" (info intent conn)
      (:private :static :synthetic)
    (let ((r (java-static "create" info intent)))
      (when (not (dex-if-nez (dex-iget-boolean r "~Services$Running;" "bound" "Z")))
        (progn
          (dex-iput-object r "~Services$Running;" "binder" "~IBinder;"
            (dex-invoke-virtual (dex-iget-object r "~Services$Running;" "service" "~Service;") "~Service;"
              "onBind" "(~Intent;)~IBinder;" intent))
          (dex-iput-boolean r "~Services$Running;" "bound" "Z" 1)))
      (dex-invoke-virtual (dex-iget-object r "~Services$Running;" "connections" "~ArrayList;") "~ArrayList;"
        "add" "(~Object;)Z" conn)
      (let ((%monitor-1 (dex-const-class :self)))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (dex-check-cast "~Services$Running;"
            (dex-invoke-virtual (java-sget "connections") "~IdentityHashMap;" "put"
              "(~Object;~Object;)~Object;" conn r))
          (dex-monitor-exit %monitor-1)))
      (if (dex-if-nez (dex-iget-object r "~Services$Running;" "binder" "~IBinder;"))
        (dex-invoke-interface conn "~ServiceConnection;" "onServiceConnected" "(~ComponentName;~IBinder;)V"
          (java-new "~ComponentName;" "(~String;~String;)V"
            (dex-iget-object info "~PackageItemInfo;" "packageName" "~String;")
            (dex-iget-object info "~PackageItemInfo;" "name" "~String;"))
          (dex-iget-object r "~Services$Running;" "binder" "~IBinder;"))
        (dex-invoke-interface conn "~ServiceConnection;" "onNullBinding" "(~ComponentName;)V"
          (java-new "~ComponentName;" "(~String;~String;)V"
            (dex-iget-object info "~PackageItemInfo;" "packageName" "~String;")
            (dex-iget-object info "~PackageItemInfo;" "name" "~String;"))))))
  (:method "lambda$unbind$4" "(~ServiceConnection;)V" (conn) (:private :static :synthetic)
    (let ((r 0))
      (let ((%monitor-1 (dex-const-class :self)))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (setq r (dex-check-cast "~Services$Running;"
                    (dex-invoke-virtual (java-sget "connections") "~IdentityHashMap;" "remove"
                      "(~Object;)~Object;" conn)))
          (dex-monitor-exit %monitor-1)))
      (when (dex-if-eqz r) (java-return))
      (dex-invoke-virtual (dex-iget-object r "~Services$Running;" "connections" "~ArrayList;") "~ArrayList;"
        "remove" "(~Object;)Z" conn)
      (when (dex-if-nez (dex-invoke-virtual
                          (dex-iget-object r "~Services$Running;" "connections" "~ArrayList;") "~ArrayList;"
                          "isEmpty" "()Z"))
        (progn
          (dex-invoke-virtual (dex-iget-object r "~Services$Running;" "service" "~Service;") "~Service;"
            "onUnbind" "(~Intent;)Z"
            (dex-invoke-virtual (java-new "~Intent;" "()V") "~Intent;" "setComponent"
              "(~ComponentName;)~Intent;"
              (java-new "~ComponentName;" "(~String;~String;)V"
                (dex-iget-object (dex-iget-object r "~Services$Running;" "info" "~ServiceInfo;")
                  "~PackageItemInfo;" "packageName" "~String;")
                (dex-iget-object (dex-iget-object r "~Services$Running;" "info" "~ServiceInfo;")
                  "~PackageItemInfo;" "name" "~String;"))))
          (dex-iput-boolean r "~Services$Running;" "bound" "Z" 0)
          (when (not (dex-if-nez (dex-iget-boolean r "~Services$Running;" "started" "Z")))
            (dex-invoke-static :self "stop" "(~Services$Running;)V" r)))))))
(java-class "~Services$Running;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~Services;")
  (:field "service" "~Service;" (:final))
  (:field "info" "~ServiceInfo;" (:final))
  (:field "started" "Z")
  (:field "startId" "I")
  (:field "binder" "~IBinder;")
  (:field "bound" "Z")
  (:field "connections" "~ArrayList;" (:final))
  (:method "<init>" "(~Service;~ServiceInfo;)V" (service info) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "connections" (java-new "~ArrayList;" "()V"))
    (java-set-field "service" service)
    (java-set-field "info" info)))
(java-class "~SharedPreferencesImpl;"
  (:super "~Object;" :interfaces ("~SharedPreferences;") :access (:final) :source t)
  (:field "writer" "~Executor;" (:private :static :final))
  (:field "NULL" "~Object;" (:private :static :final))
  (:field "file" "~File;" (:private :final))
  (:field "map" "~HashMap;" (:private :final))
  (:field "listeners" "~WeakHashMap;" (:private :final))
  (:fields "J" (:private) "generation" "written")
  (:method "<init>" "(~File;)V" (file) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "map" (java-new "~HashMap;" "()V"))
    (java-set-field "listeners" (java-new "~WeakHashMap;" "()V"))
    (java-set-field "file" file)
    (when (dex-if-nez (dex-invoke-virtual file "~File;" "exists" "()Z"))
      (dex-try
        (java-self "read" this)
        (:catch ("Ljava/lang/Exception;") e
          (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "SharedPreferences")
            (java-string "cannot read " ("~Object;" file) ": " ("~Object;" e)))))))
  (:method "read" "()V" () (:private)
    :form
    (let ((e 0) (se 0))
      (block method
        (let ((factory (dex-invoke-static "~DocumentBuilderFactory;" "newInstance"
                         "()~DocumentBuilderFactory;")))
          (dex-invoke-virtual factory "~DocumentBuilderFactory;" "setExpandEntityReferences" "(Z)V" 0)
          (let ((root (dex-invoke-interface
                        (dex-invoke-virtual
                          (dex-invoke-virtual factory "~DocumentBuilderFactory;" "newDocumentBuilder"
                            "()~DocumentBuilder;") "~DocumentBuilder;" "parse" "(~File;)~Document;"
                          (java-field "file")) "~Document;" "getDocumentElement" "()~Element;")))
            (let* ((n (dex-invoke-interface root "~Element;" "getFirstChild" "()~Node;")))
              (java-loop ((dex-if-nez n)
                          (setq n (dex-invoke-interface n "~Node;" "getNextSibling" "()~Node;")))
                (when (not (java-instance e "~Element;" n)) (return-from continue))
                (let ((name (dex-invoke-interface e "~Element;" "getAttribute" "(~String;)~String;"
                              (dex-const-string "name"))))
                  (let ((value (dex-invoke-interface e "~Element;" "getAttribute" "(~String;)~String;"
                                 (dex-const-string "value"))))
                    (block break-3
                      (let ((%switch-4 (dex-invoke-interface e "~Element;" "getTagName" "()~String;")))
                        (tagbody
                          (dex-string-switch %switch-4 (("string") case-5) (("int") case-6) (("long") case-7)
                            (("float") case-8) (("boolean") case-9) (("set") case-10) (:default case-13))
                          case-5
                          (dex-invoke-virtual (java-field "map") "~HashMap;" "put"
                            "(~Object;~Object;)~Object;" name
                            (dex-invoke-interface e "~Element;" "getTextContent" "()~String;"))
                          (return-from break-3)
                          case-6
                          (dex-invoke-virtual (java-field "map") "~HashMap;" "put"
                            "(~Object;~Object;)~Object;" name
                            (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                              (dex-invoke-static "~Integer;" "parseInt" "(~String;)I" value)))
                          (return-from break-3)
                          case-7
                          (dex-invoke-virtual (java-field "map") "~HashMap;" "put"
                            "(~Object;~Object;)~Object;" name
                            (dex-invoke-static "~Long;" "valueOf" "(J)~Long;"
                              (dex-invoke-static "~Long;" "parseLong" "(~String;)J" value)))
                          (return-from break-3)
                          case-8
                          (dex-invoke-virtual (java-field "map") "~HashMap;" "put"
                            "(~Object;~Object;)~Object;" name
                            (dex-invoke-static "~Float;" "valueOf" "(F)~Float;"
                              (dex-invoke-static "~Float;" "parseFloat" "(~String;)F" value)))
                          (return-from break-3)
                          case-9
                          (dex-invoke-virtual (java-field "map") "~HashMap;" "put"
                            "(~Object;~Object;)~Object;" name
                            (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;"
                              (dex-invoke-static "~Boolean;" "parseBoolean" "(~String;)Z" value)))
                          (return-from break-3)
                          case-10
                          (let ((set (java-new "~HashSet;" "()V")))
                            (let* ((s (dex-invoke-interface e "~Element;" "getFirstChild" "()~Node;")))
                              (java-loop ((dex-if-nez s)
                                          (setq s (dex-invoke-interface s "~Node;" "getNextSibling" "()~Node;")))
                                (when (and
                                        (java-instance se "~Element;" s)
                                        (dex-if-nez (dex-invoke-virtual
                                                      (dex-invoke-interface se "~Element;" "getTagName"
                                                        "()~String;") "~String;" "equals" "(~Object;)Z"
                                                      (dex-const-string "string"))))
                                  (dex-invoke-virtual set "~HashSet;" "add" "(~Object;)Z"
                                    (dex-invoke-interface se "~Element;" "getTextContent" "()~String;")))))
                            (dex-invoke-virtual (java-field "map") "~HashMap;" "put"
                              "(~Object;~Object;)~Object;" name set))
                          (return-from break-3)
                          case-13
                          (return-from break-3)))))))))))))
  (:method "escape" "(~Writer;~String;)V" (w s) (:private :static)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual s "~String;" "length" "()I")) (setq i (dex-add-int i 1)))
        (let ((c (dex-invoke-virtual s "~String;" "charAt" "(I)C" i)))
          (block break-3
            (let ((%switch-4 c))
              (tagbody
                (dex-sparse-switch %switch-4 ((38) case-5) ((60) case-6) ((62) case-7) ((34) case-8)
                  (:default case-9))
                case-5
                (dex-invoke-virtual w "~Writer;" "write" "(~String;)V" (dex-const-string "&amp;"))
                (return-from break-3)
                case-6
                (dex-invoke-virtual w "~Writer;" "write" "(~String;)V" (dex-const-string "&lt;"))
                (return-from break-3)
                case-7
                (dex-invoke-virtual w "~Writer;" "write" "(~String;)V" (dex-const-string "&gt;"))
                (return-from break-3)
                case-8
                (dex-invoke-virtual w "~Writer;" "write" "(~String;)V" (dex-const-string "&quot;"))
                (return-from break-3)
                case-9
                (if (and (and (dex-if-lt c 32) (dex-if-ne c 10)) (dex-if-ne c 9))
                  (dex-invoke-virtual w "~Writer;" "write" "(~String;)V" (java-string "&#" ("I" c) ";"))
                  (dex-invoke-virtual w "~Writer;" "write" "(I)V" c))
                (return-from break-3))))))))
  (:method "write" "(~Map;J)V" (values generation) (:private)
    :form
    (let ((s 0) (set 0))
      (block method
        (let ((%monitor-1 (java-field "file")))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (progn
              (when (dex-if-lez (dex-cmp-long generation (java-field "written"))) (java-return))
              (let ((tmp (java-new "~File;" "(~String;)V"
                           (java-string
                             ("~String;" (dex-invoke-virtual (java-field "file") "~File;" "getPath"
                                           "()~String;")) ".tmp"))))
                (dex-try-with ((w (java-new "Ljava/io/OutputStreamWriter;" "(~OutputStream;~Charset;)V"
                                    (java-new "~FileOutputStream;" "(~File;)V" tmp)
                                    (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;"))))
                  (progn
                    (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                      (dex-const-string (dex-utf16 60 63 120 109 108 32 118 101 114 115 105 111 110 61 39 49
                                          46 48 39 32 101 110 99 111 100 105 110 103 61 39 117 116 102 45 56
                                          39 32 115 116 97 110 100 97 108 111 110 101 61 39 121 101 115 39 32
                                          63 62 10 60 109 97 112 62 10)))
                    (java-for-each (e "~Set;" (dex-invoke-interface values "~Map;" "entrySet" "()~Set;")
                                     :as "~Map$Entry;")
                      (let ((v (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;")))
                        (let ((tag (if (dex-if-nez (dex-instance-of v "~String;"))
                                     (dex-const-string "string")
                                     (if (dex-if-nez (dex-instance-of v "~Integer;"))
                                       (dex-const-string "int")
                                       (if (dex-if-nez (dex-instance-of v "~Long;"))
                                         (dex-const-string "long")
                                         (if (dex-if-nez (dex-instance-of v "~Float;"))
                                           (dex-const-string "float")
                                           (if (dex-if-nez (dex-instance-of v "~Boolean;"))
                                             (dex-const-string "boolean")
                                             (dex-const-string "set"))))))))
                          (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                            (java-string "    <" ("~String;" tag) " name=\""))
                          (java-static "escape" w (dex-check-cast "~String;"
                                                    (dex-invoke-interface e "~Map$Entry;" "getKey"
                                                      "()~Object;")))
                          (if (java-instance s "~String;" v)
                            (progn
                              (dex-invoke-virtual w "~Writer;" "write" "(~String;)V" (dex-const-string "\">"))
                              (java-static "escape" w s)
                              (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                                (dex-const-string (dex-utf16 60 47 115 116 114 105 110 103 62 10))))
                            (if (java-instance set "~Set;" v)
                              (progn
                                (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                                  (dex-const-string (dex-utf16 34 62 10)))
                                (java-for-each (s-2 "~Set;" set)
                                  (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                                    (dex-const-string "        <string>"))
                                  (java-static "escape" w (dex-invoke-static "~String;" "valueOf"
                                                            "(~Object;)~String;" s-2))
                                  (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                                    (dex-const-string (dex-utf16 60 47 115 116 114 105 110 103 62 10))))
                                (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                                  (dex-const-string (dex-utf16 32 32 32 32 60 47 115 101 116 62 10))))
                              (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                                (java-string "\" value=\"" ("~Object;" v)
                                  ("~String;" (dex-const-string (dex-utf16 34 32 47 62 10))))))))))
                    (dex-invoke-virtual w "~Writer;" "write" "(~String;)V"
                      (dex-const-string (dex-utf16 60 47 109 97 112 62 10))))
                  (:catch ("~IOException;") e-2
                    (dex-invoke-static "~Log;" "w" "(~String;~String;)I"
                      (dex-const-string "SharedPreferences")
                      (java-string "cannot write " ("~Object;" (java-field "file")) ": " ("~Object;" e-2)))
                    (java-return)))
                (when (dex-if-nez (dex-invoke-virtual tmp "~File;" "renameTo" "(~File;)Z" (java-field "file")))
                  (java-set-field "written" generation))))
            (dex-monitor-exit %monitor-1))))))
  (:method "getAll" "()~Map;" () (:public :synchronized)
    (java-return (java-new "~HashMap;" "(~Map;)V" (java-field "map"))))
  (:method "getString" "(~String;~String;)~String;" (key def-value) (:public :synchronized)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" key)))
      (java-return (if (dex-if-nez v) (dex-check-cast "~String;" v) def-value))))
  (:method "getStringSet" "(~String;~Set;)~Set;" (key def-values) (:public :synchronized)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" key)))
      (java-return (if (dex-if-nez v) (dex-check-cast "~Set;" v) def-values))))
  (:method "getInt" "(~String;I)I" (key def-value) (:public :synchronized)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" key)))
      (java-return (if (dex-if-nez v)
                     (dex-invoke-virtual (dex-check-cast "~Integer;" v) "~Integer;" "intValue" "()I")
                     def-value))))
  (:method "getLong" "(~String;J)J" (key def-value) (:public :synchronized)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" key)))
      (java-return (if (dex-if-nez v)
                     (dex-invoke-virtual (dex-check-cast "~Long;" v) "~Long;" "longValue" "()J")
                     def-value))))
  (:method "getFloat" "(~String;F)F" (key def-value) (:public :synchronized)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" key)))
      (java-return (if (dex-if-nez v)
                     (dex-invoke-virtual (dex-check-cast "~Float;" v) "~Float;" "floatValue" "()F")
                     def-value))))
  (:method "getBoolean" "(~String;Z)Z" (key def-value) (:public :synchronized)
    (let ((v (dex-invoke-virtual (java-field "map") "~HashMap;" "get" "(~Object;)~Object;" key)))
      (java-return (if (dex-if-nez v)
                     (dex-invoke-virtual (dex-check-cast "~Boolean;" v) "~Boolean;" "booleanValue" "()Z")
                     def-value))))
  (:method "contains" "(~String;)Z" (key) (:public :synchronized)
    (java-return (dex-invoke-virtual (java-field "map") "~HashMap;" "containsKey" "(~Object;)Z" key)))
  (:method "edit" "()~SharedPreferences$Editor;" () (:public)
    (java-return (java-new "Lsnx/android/app/SharedPreferencesImpl$EditorImpl;" "(~SharedPreferencesImpl;)V"
                   this)))
  (:method "registerOnSharedPreferenceChangeListener"
      "(~SharedPreferences$OnSharedPreferenceChangeListener;)V" (listener) (:public :synchronized)
    (dex-invoke-virtual (java-field "listeners") "~WeakHashMap;" "put" "(~Object;~Object;)~Object;" listener
      (java-sget "NULL")))
  (:method "unregisterOnSharedPreferenceChangeListener"
      "(~SharedPreferences$OnSharedPreferenceChangeListener;)V" (listener) (:public :synchronized)
    (dex-invoke-virtual (java-field "listeners") "~WeakHashMap;" "remove" "(~Object;)~Object;" listener))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "writer" (dex-invoke-static "~Executors;" "newSingleThreadExecutor"
                          "(~ThreadFactory;)~ExecutorService;"
                          (dex-invoke-custom "~ThreadFactory;" "newThread" "(~Runnable;)~Thread;"
                            (:invoke-static :self "lambda$static$0" "(~Runnable;)~Thread;"))))
    (java-sput "NULL" (java-new "~Object;" "()V")))
  (:method "lambda$static$0" "(~Runnable;)~Thread;" (r) (:private :static :synthetic)
    (let ((t% (java-new "~Thread;" "(~Runnable;~String;)V" r (dex-const-string "SharedPreferences"))))
      (dex-invoke-virtual t% "~Thread;" "setDaemon" "(Z)V" 1)
      (java-return t%))))
(java-class "~SharedPreferencesImpl$Commit;"
  (:super "~Record;" :access (:private :static :final) :source t :outer "~SharedPreferencesImpl;")
  (:field "values" "~HashMap;" (:private :final))
  (:field "generation" "J" (:private :final))
  (:fields "~ArrayList;" (:private :final) "keys" "listeners")
  (:method "<init>" "(~HashMap;J~ArrayList;~ArrayList;)V" (values generation keys listeners)
      (:private :constructor)
    (dex-invoke-direct this "~Record;" "<init>" "()V")
    (java-set-field "values" values)
    (java-set-field "generation" generation)
    (java-set-field "keys" keys)
    (java-set-field "listeners" listeners))
  (:get "values" "values")
  (:get "generation" "generation")
  (:get "keys" "keys")
  (:get "listeners" "listeners"))
(java-class "Lsnx/android/app/SharedPreferencesImpl$EditorImpl;"
  (:super "~Object;" :interfaces ("~SharedPreferences$Editor;") :access (:private :final) :source t
    :outer "~SharedPreferencesImpl;")
  (:field "this$0" "~SharedPreferencesImpl;" (:final :synthetic))
  (:field "changes" "~HashMap;" (:private :final))
  (:field "clear" "Z" (:private))
  (:method "<init>" "(~SharedPreferencesImpl;)V" (%outer) (:private :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "changes" (java-new "~HashMap;" "()V")))
  (:method "putString" "(~String;~String;)~SharedPreferences$Editor;" (key value) (:public :synchronized)
    (dex-invoke-virtual (java-field "changes") "~HashMap;" "put" "(~Object;~Object;)~Object;" key
      (if (dex-if-nez value) value (dex-sget-object "~SharedPreferencesImpl;" "NULL" "~Object;")))
    (java-return this))
  (:method "putStringSet" "(~String;~Set;)~SharedPreferences$Editor;" (key values) (:public :synchronized)
    (dex-invoke-virtual (java-field "changes") "~HashMap;" "put" "(~Object;~Object;)~Object;" key
      (if (dex-if-nez values)
        (dex-invoke-static "~Collections;" "unmodifiableSet" "(~Set;)~Set;"
          (java-new "~HashSet;" "(~Collection;)V" values))
        (dex-sget-object "~SharedPreferencesImpl;" "NULL" "~Object;")))
    (java-return this))
  (:method "putInt" "(~String;I)~SharedPreferences$Editor;" (key value) (:public :synchronized)
    (dex-invoke-virtual (java-field "changes") "~HashMap;" "put" "(~Object;~Object;)~Object;" key
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" value))
    (java-return this))
  (:method "putLong" "(~String;J)~SharedPreferences$Editor;" (key value) (:public :synchronized)
    (dex-invoke-virtual (java-field "changes") "~HashMap;" "put" "(~Object;~Object;)~Object;" key
      (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" value))
    (java-return this))
  (:method "putFloat" "(~String;F)~SharedPreferences$Editor;" (key value) (:public :synchronized)
    (dex-invoke-virtual (java-field "changes") "~HashMap;" "put" "(~Object;~Object;)~Object;" key
      (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" value))
    (java-return this))
  (:method "putBoolean" "(~String;Z)~SharedPreferences$Editor;" (key value) (:public :synchronized)
    (dex-invoke-virtual (java-field "changes") "~HashMap;" "put" "(~Object;~Object;)~Object;" key
      (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" value))
    (java-return this))
  (:method "remove" "(~String;)~SharedPreferences$Editor;" (key) (:public :synchronized)
    (dex-invoke-virtual (java-field "changes") "~HashMap;" "put" "(~Object;~Object;)~Object;" key
      (dex-sget-object "~SharedPreferencesImpl;" "NULL" "~Object;"))
    (java-return this))
  (:method "clear" "()~SharedPreferences$Editor;" () (:public :synchronized)
    (java-set-field "clear" 1)
    (java-return this))
  (:method "commitToMemory" "()~SharedPreferencesImpl$Commit;" () (:private)
    (let ((keys (java-new "~ArrayList;" "()V")))
      (let ((notify 0))
        (let ((copy 0))
          (let ((g 0))
            (let ((%monitor-1 (java-field "this$0")))
              (dex-monitor-enter %monitor-1)
              (unwind-protect
                (progn
                  (let ((%monitor-2 this))
                    (dex-monitor-enter %monitor-2)
                    (unwind-protect
                      (progn
                        (when (and
                                (dex-if-nez (java-field "clear"))
                                (not (dex-if-nez (dex-invoke-virtual
                                                   (dex-iget-object (java-field "this$0")
                                                     "~SharedPreferencesImpl;" "map" "~HashMap;") "~HashMap;"
                                                   "isEmpty" "()Z"))))
                          (dex-invoke-virtual
                            (dex-iget-object (java-field "this$0") "~SharedPreferencesImpl;" "map" "~HashMap;")
                            "~HashMap;" "clear" "()V"))
                        (java-for-each (e "~Set;"
                                         (dex-invoke-virtual (java-field "changes") "~HashMap;" "entrySet"
                                           "()~Set;") :as "~Map$Entry;")
                          (let ((v (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;")))
                            (when (dex-if-nez (if (dex-if-eq v (dex-sget-object "~SharedPreferencesImpl;"
                                                                 "NULL" "~Object;"))
                                                (b2i (dex-if-nez (dex-invoke-virtual
                                                                   (dex-iget-object (java-field "this$0")
                                                                     "~SharedPreferencesImpl;" "map"
                                                                     "~HashMap;") "~HashMap;" "remove"
                                                                   "(~Object;)~Object;" (dex-check-cast
                                                                                          "~String;" (dex-invoke-interface
                                                                                                       e
                                                                                                       "~Map$Entry;"
                                                                                                       "getKey"
                                                                                                       "()~Object;")))))
                                                (b2i (not (dex-if-nez (dex-invoke-virtual v "~Object;"
                                                                        "equals" "(~Object;)Z" (dex-invoke-virtual
                                                                                                 (dex-iget-object
                                                                                                   (java-field
                                                                                                     "this$0")
                                                                                                   "~SharedPreferencesImpl;"
                                                                                                   "map"
                                                                                                   "~HashMap;")
                                                                                                 "~HashMap;"
                                                                                                 "put"
                                                                                                 "(~Object;~Object;)~Object;"
                                                                                                 (dex-check-cast
                                                                                                   "~String;" (dex-invoke-interface
                                                                                                                e
                                                                                                                "~Map$Entry;"
                                                                                                                "getKey"
                                                                                                                "()~Object;"))
                                                                                                 v)))))))
                              (dex-invoke-virtual keys "~ArrayList;" "add" "(~Object;)Z"
                                (dex-check-cast "~String;"
                                  (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;"))))))
                        (dex-invoke-virtual (java-field "changes") "~HashMap;" "clear" "()V")
                        (java-set-field "clear" 0))
                      (dex-monitor-exit %monitor-2)))
                  (setq copy (java-new "~HashMap;" "(~Map;)V"
                               (dex-iget-object (java-field "this$0") "~SharedPreferencesImpl;" "map"
                                 "~HashMap;")))
                  (setq g (let* ((%object-6 (java-field "this$0")))
                            (let* ((%old-7 (dex-iget-wide %object-6 "~SharedPreferencesImpl;" "generation" "J"))
                                   (%new-8 (dex-add-long %old-7 1)))
                              (dex-iput-wide %object-6 "~SharedPreferencesImpl;" "generation" "J" %new-8)
                              %new-8)))
                  (setq notify (java-new "~ArrayList;" "(~Collection;)V"
                                 (dex-invoke-virtual
                                   (dex-iget-object (java-field "this$0") "~SharedPreferencesImpl;"
                                     "listeners" "~WeakHashMap;") "~WeakHashMap;" "keySet" "()~Set;"))))
                (dex-monitor-exit %monitor-1)))
            (java-return (java-new "~SharedPreferencesImpl$Commit;" "(~HashMap;J~ArrayList;~ArrayList;)V" copy
                           g keys notify)))))))
  (:method "notifyListeners" "(~SharedPreferencesImpl$Commit;)V" (m) (:private)
    (let ((keys (dex-invoke-virtual m "~SharedPreferencesImpl$Commit;" "keys" "()~ArrayList;")))
      (let ((notify (dex-invoke-virtual m "~SharedPreferencesImpl$Commit;" "listeners" "()~ArrayList;")))
        (when (or
                (dex-if-nez (dex-invoke-virtual keys "~ArrayList;" "isEmpty" "()Z"))
                (dex-if-nez (dex-invoke-virtual notify "~ArrayList;" "isEmpty" "()Z")))
          (java-return))
        (let ((r (dex-invoke-custom "~Runnable;" "run" "()V"
                   (:invoke-static :self "lambda$notifyListeners$0" "(~ArrayList;~ArrayList;)V") keys notify)))
          (if (dex-if-eq (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")
                (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))
            (dex-invoke-interface r "~Runnable;" "run" "()V")
            (dex-invoke-virtual
              (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))
              "~Handler;" "post" "(~Runnable;)Z" r))))))
  (:method "commit" "()Z" () (:public)
    (let ((m (java-self "commitToMemory" this)))
      (dex-invoke-direct (java-field "this$0") "~SharedPreferencesImpl;" "write" "(~Map;J)V"
        (dex-invoke-virtual m "~SharedPreferencesImpl$Commit;" "values" "()~HashMap;")
        (dex-invoke-virtual m "~SharedPreferencesImpl$Commit;" "generation" "()J"))
      (java-self "notifyListeners" this m)
      (java-return 1)))
  (:method "apply" "()V" () (:public)
    (let ((m (java-self "commitToMemory" this)))
      (dex-invoke-interface (dex-sget-object "~SharedPreferencesImpl;" "writer" "~Executor;") "~Executor;"
        "execute" "(~Runnable;)V"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-direct :self "lambda$apply$1" "(~SharedPreferencesImpl$Commit;)V") this m))
      (java-self "notifyListeners" this m)))
  (:method "lambda$notifyListeners$0" "(~ArrayList;~ArrayList;)V" (keys notify) (:private :static :synthetic)
    (java-for-each (k "~ArrayList;" keys :as "~String;" :by dex-invoke-virtual)
      (java-for-each (l "~ArrayList;" notify :as "~SharedPreferences$OnSharedPreferenceChangeListener;"
                       :by dex-invoke-virtual)
        (dex-invoke-interface l "~SharedPreferences$OnSharedPreferenceChangeListener;"
          "onSharedPreferenceChanged" "(~SharedPreferences;~String;)V" (java-field "this$0") k))))
  (:method "lambda$apply$1" "(~SharedPreferencesImpl$Commit;)V" (m) (:private :synthetic)
    (dex-invoke-direct (java-field "this$0") "~SharedPreferencesImpl;" "write" "(~Map;J)V"
      (dex-invoke-virtual m "~SharedPreferencesImpl$Commit;" "values" "()~HashMap;")
      (dex-invoke-virtual m "~SharedPreferencesImpl$Commit;" "generation" "()J"))))
(java-class "~SystemServices;"
  (:super "~Object;" :access (:final) :source t)
  (:field "services" "~Map;" (:private :static :final))
  (:field "clipboardManager" "~ClipboardManager;" (:private :static))
  (:super-init "()V" () (:private :constructor))
  (:method "clipboard" "()~ClipboardManager;" () (:private :static :synchronized)
    (when (dex-if-eqz (java-sget "clipboardManager"))
      (java-sput "clipboardManager" (java-new "~ClipboardManager;" "()V")))
    (java-return (java-sget "clipboardManager")))
  (:method "make" "(~Context;~String;)~Object;" (context name) (:static)
    (let ((e (dex-check-cast "~SystemServices$Entry;"
               (dex-invoke-interface (java-sget "services") "~Map;" "get" "(~Object;)~Object;" name))))
      (java-return (if (dex-if-nez e)
                     (dex-invoke-interface
                       (dex-invoke-virtual e "~SystemServices$Entry;" "make" "()~Function;") "~Function;"
                       "apply" "(~Object;)~Object;" context)
                     0))))
  (:method "name" "(~Class;)~String;" (type) (:static)
    (java-for-each (e "~Set;" (dex-invoke-interface (java-sget "services") "~Map;" "entrySet" "()~Set;")
                     :as "~Map$Entry;")
      (when (dex-if-eq
              (dex-invoke-virtual
                (dex-check-cast "~SystemServices$Entry;"
                  (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;")) "~SystemServices$Entry;"
                "type" "()~Class;") type)
        (java-return (dex-check-cast "~String;" (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;")))))
    (java-return 0))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "services" (dex-invoke-static "~Map;" "ofEntries" "([~Map$Entry;)~Map;"
                            (java-array "[~Map$Entry;"
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "WINDOW_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~WindowManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:new-instance "~WindowManagerImpl;" "<init>" "(~Context;)V"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "LAYOUT_INFLATER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~LayoutInflater;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static "~LayoutInflater;" "create" "(~Context;)~LayoutInflater;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "ACTIVITY_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~ActivityManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$0" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "ALARM_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~AlarmManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$1" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "NOTIFICATION_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~NotificationManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$2" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "APP_OPS_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~AppOpsManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$3" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "KEYGUARD_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~KeyguardManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$4" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "UI_MODE_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~UiModeManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$5" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "CONNECTIVITY_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~ConnectivityManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$6" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "CLIPBOARD_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~ClipboardManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$7" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "INPUT_METHOD_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~InputMethodManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$8" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "ACCESSIBILITY_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~AccessibilityManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$9" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "AUTOFILL_MANAGER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~AutofillManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$10" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "CONTENT_CAPTURE_MANAGER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~ContentCaptureManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$11" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "POWER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~PowerManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$12" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "SHORTCUT_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~ShortcutManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$13" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "SENSOR_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~SensorManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$14" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "TELEPHONY_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~TelephonyManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$15" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "USER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~UserManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$16" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "JOB_SCHEDULER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~JobScheduler;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$17" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "AUDIO_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~AudioManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$18" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "LOCATION_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~LocationManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$19" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "BATTERY_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~BatteryManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$20" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "DISPLAY_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~DisplayManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$21" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "INPUT_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~InputManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$22" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "WIFI_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~WifiManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$23" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "NSD_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~NsdManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$24" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "MEDIA_SESSION_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~MediaSessionManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$25" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "STORAGE_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~StorageManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$26" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "BIOMETRIC_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~BiometricManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$27" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "FINGERPRINT_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~FingerprintManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$28" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "CAMERA_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~CameraManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$29" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "USB_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~UsbManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$30" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "CONSUMER_IR_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~ConsumerIrManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$31" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "MEDIA_PROJECTION_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~MediaProjectionManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$32" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "TV_INPUT_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~TvInputManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$33" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "RESTRICTIONS_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~RestrictionsManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$34" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "LAUNCHER_APPS_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~LauncherApps;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$35" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "DROPBOX_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~DropBoxManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$36" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "DOWNLOAD_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~DownloadManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$37" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "LOCALE_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~LocaleManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$38" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "SEARCH_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~SearchManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$39" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "DEVICE_POLICY_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~DevicePolicyManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$40" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "USAGE_STATS_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~UsageStatsManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$41" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "ROLE_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~RoleManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$42" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "CREDENTIAL_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~CredentialManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$43" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "PRINT_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~PrintManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$44" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "VIBRATOR_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~Vibrator;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$45" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "VIBRATOR_MANAGER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~VibratorManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static :self "lambda$static$46" "(~Context;)~Object;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "WALLPAPER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~WallpaperManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:invoke-static "~WallpaperManager;" "getInstance"
                                      "(~Context;)~WallpaperManager;"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "CAPTIONING_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~CaptioningManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:new-instance "~CaptioningManager;" "<init>" "(~Context;)V"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "TEXT_CLASSIFICATION_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~TextClassificationManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:new-instance "~TextClassificationManager;" "<init>" "(~Context;)V"))))
                              (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                                (dex-sget-object "~Context;" "TEXT_SERVICES_MANAGER_SERVICE" "~String;")
                                (java-new "~SystemServices$Entry;" "(~Class;~Function;)V"
                                  (dex-const-class "~TextServicesManager;")
                                  (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                    (:new-instance "~TextServicesManager;" "<init>" "(~Context;)V"))))))))
  (:method "lambda$static$0" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~ActivityManager;" "()V")))
  (:method "lambda$static$1" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~AlarmManager;" "()V")))
  (:method "lambda$static$2" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~NotificationManager;" "()V")))
  (:method "lambda$static$3" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~AppOpsManager;" "()V")))
  (:method "lambda$static$4" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~KeyguardManager;" "()V")))
  (:method "lambda$static$5" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~UiModeManager;" "()V")))
  (:method "lambda$static$6" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~ConnectivityManager;" "()V")))
  (:method "lambda$static$7" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-static "clipboard")))
  (:method "lambda$static$8" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~InputMethodManager;" "()V")))
  (:method "lambda$static$9" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~AccessibilityManager;" "()V")))
  (:method "lambda$static$10" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~AutofillManager;" "()V")))
  (:method "lambda$static$11" "(~Context;)~Object;" (c) (:private :static :synthetic) (java-return 0))
  (:method "lambda$static$12" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~PowerManager;" "()V")))
  (:method "lambda$static$13" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~ShortcutManager;" "()V")))
  (:method "lambda$static$14" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~SensorManager;" "()V")))
  (:method "lambda$static$15" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~TelephonyManager;" "()V")))
  (:method "lambda$static$16" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~UserManager;" "()V")))
  (:method "lambda$static$17" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "Landroid/app/job/JobScheduler$Local;" "(~Context;)V" c)))
  (:method "lambda$static$18" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~AudioManager;" "()V")))
  (:method "lambda$static$19" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~LocationManager;" "()V")))
  (:method "lambda$static$20" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~BatteryManager;" "()V")))
  (:method "lambda$static$21" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~DisplayManager;" "()V")))
  (:method "lambda$static$22" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~InputManager;" "()V")))
  (:method "lambda$static$23" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~WifiManager;" "()V")))
  (:method "lambda$static$24" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~NsdManager;" "()V")))
  (:method "lambda$static$25" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~MediaSessionManager;" "()V")))
  (:method "lambda$static$26" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~StorageManager;" "()V")))
  (:method "lambda$static$27" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~BiometricManager;" "()V")))
  (:method "lambda$static$28" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~FingerprintManager;" "()V")))
  (:method "lambda$static$29" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~CameraManager;" "()V")))
  (:method "lambda$static$30" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~UsbManager;" "()V")))
  (:method "lambda$static$31" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~ConsumerIrManager;" "()V")))
  (:method "lambda$static$32" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~MediaProjectionManager;" "()V")))
  (:method "lambda$static$33" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~TvInputManager;" "()V")))
  (:method "lambda$static$34" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~RestrictionsManager;" "()V")))
  (:method "lambda$static$35" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~LauncherApps;" "()V")))
  (:method "lambda$static$36" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~DropBoxManager;" "()V")))
  (:method "lambda$static$37" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~DownloadManager;" "()V")))
  (:method "lambda$static$38" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~LocaleManager;" "()V")))
  (:method "lambda$static$39" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~SearchManager;" "()V")))
  (:method "lambda$static$40" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~DevicePolicyManager;" "()V")))
  (:method "lambda$static$41" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~UsageStatsManager;" "()V")))
  (:method "lambda$static$42" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~RoleManager;" "()V")))
  (:method "lambda$static$43" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~CredentialManager;" "()V")))
  (:method "lambda$static$44" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~PrintManager;" "()V")))
  (:method "lambda$static$45" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (java-new "~SystemServices$1;" "()V")))
  (:method "lambda$static$46" "(~Context;)~Object;" (c) (:private :static :synthetic)
    (java-return (dex-invoke-static "~VibratorManager;" "none" "(~Vibrator;)~VibratorManager;"
                   (dex-check-cast "~Vibrator;"
                     (dex-invoke-virtual c "~Context;" "getSystemService" "(~String;)~Object;"
                       (dex-sget-object "~Context;" "VIBRATOR_SERVICE" "~String;")))))))
(java-class "~SystemServices$Entry;"
  (:super "~Record;" :access (:private :static :final) :source t :outer "~SystemServices;")
  (:field "type" "~Class;" (:private :final))
  (:field "make" "~Function;" (:private :final))
  (:method "<init>" "(~Class;~Function;)V" (type make) (:private :constructor)
    (dex-invoke-direct this "~Record;" "<init>" "()V")
    (java-set-field "type" type)
    (java-set-field "make" make))
  (:get "type" "type")
  (:get "make" "make"))
(java-class "~SystemServices$1;" (:super "~Vibrator;" :source t) (:super-init "()V" () (:constructor)))
(java-class "~WindowManagerImpl;"
  (:super "~Object;" :interfaces ("~WindowManager;") :access (:final) :source t)
  (:field "roots" "~IdentityHashMap;" (:private :static :final))
  (:field "context" "~Context;" (:private :final))
  (:method "<init>" "(~Context;)V" (context) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "context" context))
  (:method "display" "()~Display;" () (:private)
    (let ((d 0))
      (dex-try
        (setq d (if (dex-if-nez (java-field "context"))
                  (dex-invoke-virtual (java-field "context") "~Context;" "getDisplay" "()~Display;")
                  0))
        (:catch ("~RuntimeException;") e))
      (java-return (if (dex-if-nez d) d (dex-sget-object "~Display;" "DEFAULT" "~Display;")))))
  (:method "getDefaultDisplay" "()~Display;" () (:public) (java-return (java-self "display" this)))
  (:method "addView" "(~View;~ViewGroup$LayoutParams;)V" (view params) (:public)
    :form
    (let ((lp 0))
      (block method
        (when (not (java-instance lp "~WindowManager$LayoutParams;" params))
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                       (dex-const-string "Params must be WindowManager.LayoutParams"))))
        (let ((%monitor-1 (java-sget "roots")))
          (dex-monitor-enter %monitor-1)
          (unwind-protect
            (progn
              (when (dex-if-nez (dex-invoke-virtual (java-sget "roots") "~IdentityHashMap;" "containsKey"
                                  "(~Object;)Z" view))
                (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                             (java-string "View " ("~Object;" view)
                               " has already been added to the window manager."))))
              (dex-invoke-virtual view "~View;" "setLayoutParams" "(~ViewGroup$LayoutParams;)V" lp)
              (let ((display (java-self "display" this)))
                (when (not (dex-if-nez (dex-invoke-virtual display "~Display;" "isValid" "()Z")))
                  (dex-throw (java-new "Landroid/view/WindowManager$InvalidDisplayException;" "(~String;)V"
                               (java-string "Unable to add window: the display " ("~Object;" display)
                                 " was removed"))))
                (let ((root (java-new "~ViewRootImpl;" "(~Context;)V"
                              (if (dex-if-nez (dex-invoke-virtual view "~View;" "getContext" "()~Context;"))
                                (dex-invoke-virtual view "~View;" "getContext" "()~Context;")
                                (java-field "context")))))
                  (dex-invoke-virtual root "~ViewRootImpl;" "setDisplay" "(~Display;)V" display)
                  (dex-check-cast "~ViewRootImpl;"
                    (dex-invoke-virtual (java-sget "roots") "~IdentityHashMap;" "put"
                      "(~Object;~Object;)~Object;" view root))
                  (dex-invoke-virtual root "~ViewRootImpl;" "setView"
                    "(~View;~WindowManager$LayoutParams;Landroid/window/OnBackInvokedDispatcher;)V" view lp 0))))
            (dex-monitor-exit %monitor-1))))))
  (:method "updateViewLayout" "(~View;~ViewGroup$LayoutParams;)V" (view params) (:public)
    (dex-invoke-virtual view "~View;" "setLayoutParams" "(~ViewGroup$LayoutParams;)V" params)
    (dex-invoke-virtual view "~View;" "requestLayout" "()V"))
  (:method "removeView" "(~View;)V" (view) (:public) (java-self "removeViewImmediate" this view))
  (:method "removeViewImmediate" "(~View;)V" (view) (:public)
    (let ((root 0))
      (let ((%monitor-1 (java-sget "roots")))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (setq root (dex-check-cast "~ViewRootImpl;"
                       (dex-invoke-virtual (java-sget "roots") "~IdentityHashMap;" "remove"
                         "(~Object;)~Object;" view)))
          (dex-monitor-exit %monitor-1)))
      (when (dex-if-eqz root)
        (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                     (java-string "View=" ("~Object;" view) " not attached to window manager"))))
      (dex-invoke-virtual root "~ViewRootImpl;" "die" "()V")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "roots" (java-new "~IdentityHashMap;" "()V"))))
(java-class "~SQLite;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("OPEN_READONLY" 1) ("OPEN_READWRITE" 2) ("OPEN_CREATE" 4) ("ROW" 100) ("DONE" 101) ("INTEGER" 1)
    ("FLOAT" 2) ("TEXT" 3) ("BLOB" 4) ("NULL" 5))
  (:super-init "()V" () (:private :constructor))
  (:todo "open" "(~String;I)J" (path flags) (:public :static :native))
  (:todo "close" "(J)V" (db) (:public :static :native))
  (:todo "prepare" "(J~String;)J" (db sql) (:public :static :native))
  (:todo "finalizeStatement" "(J)V" (statement) (:public :static :native))
  (:todo "reset" "(J)V" (statement) (:public :static :native))
  (:todo "clearBindings" "(J)V" (statement) (:public :static :native))
  (:todo "parameterCount" "(J)I" (statement) (:public :static :native))
  (:todo "bindNull" "(JI)V" (statement index) (:public :static :native))
  (:todo "bindLong" "(JIJ)V" (statement index value) (:public :static :native))
  (:todo "bindDouble" "(JID)V" (statement index value) (:public :static :native))
  (:todo "bindString" "(JI~String;)V" (statement index value) (:public :static :native))
  (:todo "bindBlob" "(JI[B)V" (statement index value) (:public :static :native))
  (:todo "step" "(J)I" (statement) (:public :static :native))
  (:todo "columnCount" "(J)I" (statement) (:public :static :native))
  (:todo "columnName" "(JI)~String;" (statement index) (:public :static :native))
  (:todo "columnType" "(JI)I" (statement index) (:public :static :native))
  (:todo "columnLong" "(JI)J" (statement index) (:public :static :native))
  (:todo "columnDouble" "(JI)D" (statement index) (:public :static :native))
  (:todo "columnString" "(JI)~String;" (statement index) (:public :static :native))
  (:todo "columnBlob" "(JI)[B" (statement index) (:public :static :native))
  (:todo "changes" "(J)I" (db) (:public :static :native))
  (:todo "lastInsertRowId" "(J)J" (db) (:public :static :native))
  (:todo "readOnly" "(J)Z" (statement) (:public :static :native)))
(java-class "~DisplayList;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "SAVE" "B" (:public :static :final) 1)
  (:field "RESTORE" "B" (:public :static :final) 2)
  (:field "TRANSLATE" "B" (:public :static :final) 4)
  (:field "SCALE" "B" (:public :static :final) 5)
  (:field "ROTATE" "B" (:public :static :final) 6)
  (:field "CONCAT" "B" (:public :static :final) 7)
  (:field "SET_MATRIX" "B" (:public :static :final) 8)
  (:field "CLIP_RECT" "B" (:public :static :final) 10)
  (:field "CLIP_PATH" "B" (:public :static :final) 11)
  (:field "DRAW_COLOR" "B" (:public :static :final) 12)
  (:field "DRAW_PAINT" "B" (:public :static :final) 13)
  (:field "DRAW_RECT" "B" (:public :static :final) 14)
  (:field "DRAW_RRECT" "B" (:public :static :final) 15)
  (:field "DRAW_OVAL" "B" (:public :static :final) 16)
  (:field "DRAW_CIRCLE" "B" (:public :static :final) 17)
  (:field "DRAW_ARC" "B" (:public :static :final) 18)
  (:field "DRAW_LINES" "B" (:public :static :final) 19)
  (:field "DRAW_POINTS" "B" (:public :static :final) 20)
  (:field "DRAW_PATH" "B" (:public :static :final) 21)
  (:field "DRAW_GLYPHS" "B" (:public :static :final) 22)
  (:field "DRAW_BITMAP" "B" (:public :static :final) 23)
  (:field "SAVE_LAYER" "B" (:public :static :final) 25)
  (:field "DRAW_DRRECT" "B" (:public :static :final) 26)
  (:field "NODE_BEGIN" "B" (:public :static :final) 30)
  (:field "NODE_END" "B" (:public :static :final) 31)
  (:fields "~ArrayList;" (:final) "segments" "children" "bitmaps")
  (:field "current" "~DisplayList$Writer;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "segments" (java-new "~ArrayList;" "()V"))
    (java-set-field "children" (java-new "~ArrayList;" "()V"))
    (java-set-field "bitmaps" (java-new "~ArrayList;" "()V"))
    (java-set-field "current" (java-new "~DisplayList$Writer;" "()V")))
  (:get "writer" "current")
  (:method "isEmpty" "()Z" () (:public)
    (java-return (b2i (and
                        (and
                          (dex-if-nez (dex-invoke-virtual (java-field "segments") "~ArrayList;" "isEmpty"
                                        "()Z"))
                          (dex-if-eqz (dex-invoke-virtual (java-field "current") "~DisplayList$Writer;" "size"
                                        "()I")))
                        (dex-if-nez (dex-invoke-virtual (java-field "children") "~ArrayList;" "isEmpty" "()Z"))))))
  (:method "clear" "()V" () (:public)
    (dex-invoke-virtual (java-field "segments") "~ArrayList;" "clear" "()V")
    (dex-invoke-virtual (java-field "children") "~ArrayList;" "clear" "()V")
    (dex-invoke-virtual (java-field "bitmaps") "~ArrayList;" "clear" "()V")
    (dex-invoke-virtual (java-field "current") "~DisplayList$Writer;" "reset" "()V"))
  (:method "addChild" "(~RenderNode;)V" (node) (:public)
    (dex-invoke-virtual (java-field "segments") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-virtual (java-field "current") "~DisplayList$Writer;" "toArray" "()[B"))
    (dex-invoke-virtual (java-field "current") "~DisplayList$Writer;" "reset" "()V")
    (dex-invoke-virtual (java-field "children") "~ArrayList;" "add" "(~Object;)Z" node))
  (:method "addChildList" "(~DisplayList;)V" (list) (:public)
    (dex-invoke-virtual (java-field "segments") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-virtual (java-field "current") "~DisplayList$Writer;" "toArray" "()[B"))
    (dex-invoke-virtual (java-field "current") "~DisplayList$Writer;" "reset" "()V")
    (dex-invoke-virtual (java-field "children") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-static "~RenderNode;" "ofList" "(~DisplayList;)~RenderNode;" list)))
  (:method "addBitmap" "(~Bitmap;)V" (b) (:public)
    (when (not (dex-if-nez (dex-invoke-virtual (java-field "bitmaps") "~ArrayList;" "contains" "(~Object;)Z" b)))
      (dex-invoke-virtual (java-field "bitmaps") "~ArrayList;" "add" "(~Object;)Z" b)))
  (:method "finish" "()V" () (:public)
    (dex-invoke-virtual (java-field "segments") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-virtual (java-field "current") "~DisplayList$Writer;" "toArray" "()[B"))
    (dex-invoke-virtual (java-field "current") "~DisplayList$Writer;" "reset" "()V"))
  (:method "segmentCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "segments") "~ArrayList;" "size" "()I")))
  (:method "segment" "(I)[B" (i) (:public)
    (java-return (dex-check-cast "[B" (dex-invoke-virtual (java-field "segments") "~ArrayList;" "get"
                                        "(I)~Object;" i))))
  (:method "childCount" "()I" () (:public)
    (java-return (dex-invoke-virtual (java-field "children") "~ArrayList;" "size" "()I")))
  (:method "child" "(I)~RenderNode;" (i) (:public)
    (java-return (dex-check-cast "~RenderNode;"
                   (dex-invoke-virtual (java-field "children") "~ArrayList;" "get" "(I)~Object;" i))))
  (:method "bitmaps" "()~List;" () (:public) (java-return (java-field "bitmaps"))))
(java-class "~DisplayList$Writer;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~DisplayList;")
  (:field "data" "[B" (:private))
  (:field "size" "I" (:private))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "data" (dex-new-array "[B" 256)))
  (:get "size" "size")
  (:method "reset" "()V" () (:public) (java-set-field "size" 0))
  (:get "array" "data")
  (:method "toArray" "()[B" () (:public)
    (java-return (dex-invoke-static "~Arrays;" "copyOf" "([BI)[B" (java-field "data") (java-field "size"))))
  (:method "need" "(I)V" (n) (:private)
    (when (dex-if-gt (dex-add-int (java-field "size") n) (dex-array-length (java-field "data")))
      (java-set-field "data" (dex-invoke-static "~Arrays;" "copyOf" "([BI)[B" (java-field "data")
                               (dex-invoke-static "~Math;" "max" "(II)I"
                                 (dex-mul-int (dex-array-length (java-field "data")) 2)
                                 (dex-add-int (java-field "size") n))))))
  (:method "u8" "(I)V" (v) (:public)
    (java-self "need" this 1)
    (let* ((%array-1 (java-field "data"))
           (%index-2 (let* ((%old-3 (java-field "size")) (%new-4 (dex-add-int %old-3 1)))
                       (java-set-field "size" %new-4)
                       %old-3)))
      (dex-aput-byte %array-1 %index-2 (dex-int-to-byte v))))
  (:method "i32" "(I)V" (v) (:public)
    (java-self "need" this 4)
    (let* ((%array-1 (java-field "data"))
           (%index-2 (let* ((%old-3 (java-field "size")) (%new-4 (dex-add-int %old-3 1)))
                       (java-set-field "size" %new-4)
                       %old-3)))
      (dex-aput-byte %array-1 %index-2 (dex-int-to-byte v)))
    (let* ((%array-5 (java-field "data"))
           (%index-6 (let* ((%old-7 (java-field "size")) (%new-8 (dex-add-int %old-7 1)))
                       (java-set-field "size" %new-8)
                       %old-7)))
      (dex-aput-byte %array-5 %index-6 (dex-int-to-byte (dex-shr-int v 8))))
    (let* ((%array-9 (java-field "data"))
           (%index-10 (let* ((%old-11 (java-field "size")) (%new-12 (dex-add-int %old-11 1)))
                        (java-set-field "size" %new-12)
                        %old-11)))
      (dex-aput-byte %array-9 %index-10 (dex-int-to-byte (dex-shr-int v 16))))
    (let* ((%array-13 (java-field "data"))
           (%index-14 (let* ((%old-15 (java-field "size")) (%new-16 (dex-add-int %old-15 1)))
                        (java-set-field "size" %new-16)
                        %old-15)))
      (dex-aput-byte %array-13 %index-14 (dex-int-to-byte (dex-shr-int v 24)))))
  (:method "f32" "(F)V" (v) (:public)
    (java-self "i32" this (dex-invoke-static "~Float;" "floatToRawIntBits" "(F)I" v)))
  (:method "u16" "(I)V" (v) (:public)
    (java-self "need" this 2)
    (let* ((%array-1 (java-field "data"))
           (%index-2 (let* ((%old-3 (java-field "size")) (%new-4 (dex-add-int %old-3 1)))
                       (java-set-field "size" %new-4)
                       %old-3)))
      (dex-aput-byte %array-1 %index-2 (dex-int-to-byte v)))
    (let* ((%array-5 (java-field "data"))
           (%index-6 (let* ((%old-7 (java-field "size")) (%new-8 (dex-add-int %old-7 1)))
                       (java-set-field "size" %new-8)
                       %old-7)))
      (dex-aput-byte %array-5 %index-6 (dex-int-to-byte (dex-shr-int v 8)))))
  (:method "bytes" "([BII)V" (b off n) (:public)
    (java-self "need" this n)
    (dex-invoke-static "~System;" "arraycopy" "(~Object;I~Object;II)V" b off (java-field "data")
      (java-field "size") n)
    (java-set-field "size" (dex-add-int (java-field "size") n)))
  (:method "pad4" "()V" () (:public)
    (java-loop ((dex-if-nez (dex-and-int (java-field "size") 3))) (java-self "u8" this 0))))
(java-class "~Image;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("PNG" 1) ("JPEG" 2) ("WEBP" 3) ("GIF" 4) ("BMP" 5))
  (:field "MIME_TYPES" "[~String;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "mimeType" "(I)~String;" (format) (:public :static)
    (java-return (if (and (dex-if-gtz format) (dex-if-lt format (dex-array-length (java-sget "MIME_TYPES"))))
                   (dex-aget-object (java-sget "MIME_TYPES") format)
                   0)))
  (:todo "decode" "([BIIIF[I)[I" (data offset length sample scale info) (:public :static :native))
  (:todo "encode" "([IIIIIZ)[B" (pixels width height format quality alpha) (:public :static :native))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "MIME_TYPES" (java-array "[~String;" 0 (dex-const-string "image/png")
                              (dex-const-string "image/jpeg") (dex-const-string "image/webp")
                              (dex-const-string "image/gif") (dex-const-string "image/bmp")))))
(java-class "~Pdf;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "KAPPA" "F" (:private :static :final) (dex-const-float #x3F0D6289))
  (:field "pages" "~List;" (:private :final))
  (:field "fonts" "~Map;" (:private :final))
  (:field "images" "~List;" (:private :final))
  (:field "imageOf" "~Map;" (:private :final))
  (:field "alphas" "~TreeMap;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "pages" (java-new "~ArrayList;" "()V"))
    (java-set-field "fonts" (java-new "~LinkedHashMap;" "()V"))
    (java-set-field "images" (java-new "~ArrayList;" "()V"))
    (java-set-field "imageOf" (java-new "~LinkedHashMap;" "()V"))
    (java-set-field "alphas" (java-new "~TreeMap;" "()V")))
  (:method "addPage" "(~DisplayList;II)V" (list width height) (:public)
    (let ((out (java-new "~Pdf$Writer;" "(~Pdf;I)V" this height)))
      (dex-invoke-virtual list "~DisplayList;" "finish" "()V")
      (dex-invoke-virtual out "~Pdf$Writer;" "list" "(~DisplayList;)V" list)
      (dex-invoke-interface (java-field "pages") "~List;" "add" "(~Object;)Z"
        (java-new "~Pdf$Page;" "([BII)V" (dex-invoke-virtual out "~Pdf$Writer;" "content" "()[B") width height))))
  (:method "pageCount" "()I" () (:public)
    (java-return (dex-invoke-interface (java-field "pages") "~List;" "size" "()I")))
  (:method "paint" "(~ByteBuffer;)~Pdf$Paint;" (b) (:private :static)
    (let ((p (java-new "~Pdf$Paint;" "()V")))
      (dex-iput p "~Pdf$Paint;" "color" "I" (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I"))
      (dex-iput p "~Pdf$Paint;" "style" "I" (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
      (dex-iput p "~Pdf$Paint;" "cap" "I" (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
      (dex-iput p "~Pdf$Paint;" "join" "I" (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
      (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
      (dex-iput p "~Pdf$Paint;" "width" "F" (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F"))
      (dex-iput p "~Pdf$Paint;" "miter" "F" (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F"))
      (dex-iput p "~Pdf$Paint;" "blend" "I" (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
      (let ((shader (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")))
        (dex-iput p "~Pdf$Paint;" "filter" "I" (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
        (let ((dashes (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "get" "()B") 255)))
          (when (dex-if-nez shader)
            (progn
              (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
              (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
              (let ((colors (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "getShort" "()S") 65535)))
                (java-static "floats" b (dex-add-int 6 9))
                (let ((r (dex-int-to-long 0)))
                  (let ((g (dex-int-to-long 0)))
                    (let ((bl (dex-int-to-long 0)))
                      (let ((a (dex-int-to-long 0)))
                        (let* ((i 0))
                          (java-loop ((dex-if-lt i colors) (setq i (dex-add-int i 1)))
                            (let ((c (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
                              (setq a (dex-add-long a (dex-int-to-long (dex-ushr-int c 24))))
                              (setq r (dex-add-long r (dex-int-to-long (dex-and-int (dex-shr-int c 16) 255))))
                              (setq g (dex-add-long g (dex-int-to-long (dex-and-int (dex-shr-int c 8) 255))))
                              (setq bl (dex-add-long bl (dex-int-to-long (dex-and-int c 255)))))))
                        (let ((positions (b2i (dex-if-nez (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")))))
                          (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
                          (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
                          (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
                          (when (dex-if-nez positions) (java-static "floats" b colors))
                          (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")
                          (when (dex-if-gtz colors)
                            (let ((alpha (dex-div-int
                                           (dex-mul-int
                                             (dex-long-to-int (dex-div-long a (dex-int-to-long colors)))
                                             (dex-ushr-int (dex-iget p "~Pdf$Paint;" "color" "I") 24)) 255)))
                              (dex-iput p "~Pdf$Paint;" "color" "I"
                                (dex-or-int
                                  (dex-or-int
                                    (dex-or-int (dex-shl-int alpha 24)
                                      (dex-shl-int (dex-long-to-int (dex-div-long r (dex-int-to-long colors)))
                                        16)) (dex-shl-int
                                               (dex-long-to-int (dex-div-long g (dex-int-to-long colors))) 8))
                                  (dex-long-to-int (dex-div-long bl (dex-int-to-long colors)))))))))))))))
          (if (dex-if-eq (dex-iget p "~Pdf$Paint;" "filter" "I") 1)
            (progn
              (dex-iput p "~Pdf$Paint;" "filterColor" "I" (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I"))
              (dex-iput p "~Pdf$Paint;" "filterBlend" "I" (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
              (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
              (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
              (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
            (when (dex-if-eq (dex-iget p "~Pdf$Paint;" "filter" "I") 2) (java-static "floats" b 20)))
          (when (dex-if-gtz dashes)
            (progn
              (dex-iput p "~Pdf$Paint;" "phase" "F" (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F"))
              (dex-iput-object p "~Pdf$Paint;" "dash" "[F" (java-static "floats" b dashes))))
          (java-return p)))))
  (:method "n" "(F)~String;" (v) (:private :static)
    (when (and
            (dex-if-eqz (dex-cmpl-float v (dex-long-to-float (dex-float-to-long v))))
            (dex-if-ltz (dex-cmpg-double (dex-float-to-double (dex-invoke-static "~Math;" "abs" "(F)F" v))
                          (dex-const-double #x41CDCD6500000000))))
      (java-return (dex-invoke-static "~Long;" "toString" "(J)~String;" (dex-float-to-long v))))
    (let ((t% (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                (dex-sget-object "~Locale;" "ROOT" "~Locale;") (dex-const-string "%.4f")
                (java-array "[~Object;" (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" v)))))
      (setq t% (dex-invoke-virtual t% "~String;" "replaceAll" "(~String;~String;)~String;"
                 (dex-const-string "0+$") (dex-const-string "")))
      (java-return (if (dex-if-nez (dex-invoke-virtual t% "~String;" "endsWith" "(~String;)Z"
                                     (dex-const-string ".")))
                     (dex-invoke-virtual t% "~String;" "substring" "(II)~String;" 0
                       (dex-sub-int (dex-invoke-virtual t% "~String;" "length" "()I") 1))
                     t%))))
  (:method "rgb" "(I)~String;" (color) (:private :static)
    (java-return (java-string
                   ("~String;" (java-static "n" (dex-div-float
                                                  (dex-int-to-float (dex-and-int (dex-shr-int color 16) 255))
                                                  (dex-const-float #x437F0000)))) " "
                   ("~String;" (java-static "n" (dex-div-float
                                                  (dex-int-to-float (dex-and-int (dex-shr-int color 8) 255))
                                                  (dex-const-float #x437F0000)))) " "
                   ("~String;" (java-static "n" (dex-div-float (dex-int-to-float (dex-and-int color 255))
                                                  (dex-const-float #x437F0000)))))))
  (:method "rect" "(FFFF)~String;" (l t% r b) (:private :static)
    (java-return (java-string ("~String;" (java-static "n" l)) " " ("~String;" (java-static "n" t%)) " "
                   ("~String;" (java-static "n" (dex-sub-float r l))) " "
                   ("~String;" (java-static "n" (dex-sub-float b t%)))
                   ("~String;" (dex-const-string (dex-utf16 32 114 101 10))))))
  (:method "roundRect" "(FFFFFF)~String;" (l t% r b rx ry) (:private :static)
    (setq rx (dex-invoke-static "~Math;" "min" "(FF)F" (dex-invoke-static "~Math;" "abs" "(F)F" rx)
               (dex-div-float (dex-sub-float r l) (dex-int-to-float 2))))
    (setq ry (dex-invoke-static "~Math;" "min" "(FF)F" (dex-invoke-static "~Math;" "abs" "(F)F" ry)
               (dex-div-float (dex-sub-float b t%) (dex-int-to-float 2))))
    (when (or
            (dex-if-lez (dex-cmpg-float rx (dex-int-to-float 0)))
            (dex-if-lez (dex-cmpg-float ry (dex-int-to-float 0))))
      (java-return (java-static "rect" l t% r b)))
    (let ((kx (dex-mul-float rx (java-sget "KAPPA"))))
      (let ((ky (dex-mul-float ry (java-sget "KAPPA"))))
        (java-return (java-string ("~String;" (java-static "n" (dex-add-float l rx))) " "
                       ("~String;" (java-static "n" t%)) ("~String;" (dex-const-string (dex-utf16 32 109 10)))
                       ("~String;" (java-static "n" (dex-sub-float r rx))) " "
                       ("~String;" (java-static "n" t%)) ("~String;" (dex-const-string (dex-utf16 32 108 10)))
                       ("~String;" (java-static "curve" (dex-add-float (dex-sub-float r rx) kx) t% r
                                     (dex-sub-float (dex-add-float t% ry) ky) r (dex-add-float t% ry)))
                       ("~String;" (java-static "n" r)) " "
                       ("~String;" (java-static "n" (dex-sub-float b ry)))
                       ("~String;" (dex-const-string (dex-utf16 32 108 10)))
                       ("~String;" (java-static "curve" r (dex-add-float (dex-sub-float b ry) ky)
                                     (dex-add-float (dex-sub-float r rx) kx) b (dex-sub-float r rx) b))
                       ("~String;" (java-static "n" (dex-add-float l rx))) " "
                       ("~String;" (java-static "n" b)) ("~String;" (dex-const-string (dex-utf16 32 108 10)))
                       ("~String;" (java-static "curve" (dex-sub-float (dex-add-float l rx) kx) b l
                                     (dex-add-float (dex-sub-float b ry) ky) l (dex-sub-float b ry)))
                       ("~String;" (java-static "n" l)) " "
                       ("~String;" (java-static "n" (dex-add-float t% ry)))
                       ("~String;" (dex-const-string (dex-utf16 32 108 10)))
                       ("~String;" (java-static "curve" l (dex-sub-float (dex-add-float t% ry) ky)
                                     (dex-sub-float (dex-add-float l rx) kx) t% (dex-add-float l rx) t%))
                       ("~String;" (dex-const-string (dex-utf16 104 10))))))))
  (:method "oval" "(FFFF)~String;" (l t% r b) (:private :static)
    (java-return (java-static "roundRect" l t% r b (dex-div-float (dex-sub-float r l) (dex-int-to-float 2))
                   (dex-div-float (dex-sub-float b t%) (dex-int-to-float 2)))))
  (:method "curve" "(FFFFFF)~String;" (x1 y1 x2 y2 x3 y3) (:private :static)
    (java-return (java-string ("~String;" (java-static "n" x1)) " " ("~String;" (java-static "n" y1)) " "
                   ("~String;" (java-static "n" x2)) " " ("~String;" (java-static "n" y2)) " "
                   ("~String;" (java-static "n" x3)) " " ("~String;" (java-static "n" y3))
                   ("~String;" (dex-const-string (dex-utf16 32 99 10))))))
  (:method "arc" "(FFFFFFZZ)~String;" (l t% r b start sweep center closed) (:private :static)
    (let ((cx (dex-div-float (dex-add-float l r) (dex-int-to-float 2))))
      (let ((cy (dex-div-float (dex-add-float t% b) (dex-int-to-float 2))))
        (let ((rx (dex-div-float (dex-sub-float r l) (dex-int-to-float 2))))
          (let ((ry (dex-div-float (dex-sub-float b t%) (dex-int-to-float 2))))
            (setq sweep (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float -360)
                          (dex-invoke-static "~Math;" "min" "(FF)F" (dex-int-to-float 360) sweep)))
            (let ((parts (dex-invoke-static "~Math;" "max" "(II)I" 1
                           (dex-double-to-int (dex-invoke-static "~Math;" "ceil" "(D)D"
                                                (dex-float-to-double (dex-div-float
                                                                       (dex-invoke-static "~Math;" "abs"
                                                                         "(F)F" sweep) (dex-int-to-float 90))))))))
              (let ((step (dex-div-double
                            (dex-invoke-static "~Math;" "toRadians" "(D)D" (dex-float-to-double sweep))
                            (dex-int-to-double parts))))
                (let ((a (dex-invoke-static "~Math;" "toRadians" "(D)D" (dex-float-to-double start))))
                  (let ((k (dex-mul-double
                             (dex-div-double (dex-const-double #x4010000000000000) (dex-int-to-double 3))
                             (dex-invoke-static "~Math;" "tan" "(D)D"
                               (dex-div-double step (dex-int-to-double 4))))))
                    (let ((s (java-new "~StringBuilder;" "()V")))
                      (let ((x0 (dex-add-float cx (dex-mul-float rx (dex-double-to-float (dex-invoke-static
                                                                                           "~Math;" "cos"
                                                                                           "(D)D" a))))))
                        (let ((y0 (dex-add-float cy (dex-mul-float ry (dex-double-to-float (dex-invoke-static
                                                                                             "~Math;" "sin"
                                                                                             "(D)D" a))))))
                          (when (dex-if-nez center)
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual
                                  (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                    (java-static "n" cx)) "~StringBuilder;" "append" "(C)~StringBuilder;" 32)
                                "~StringBuilder;" "append" "(~String;)~StringBuilder;" (java-static "n" cy))
                              "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string (dex-utf16 32 109 10))))
                          (dex-invoke-virtual
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                  (java-static "n" x0)) "~StringBuilder;" "append" "(C)~StringBuilder;" 32)
                              "~StringBuilder;" "append" "(~String;)~StringBuilder;" (java-static "n" y0))
                            "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                            (if (dex-if-nez center)
                              (dex-const-string (dex-utf16 32 108 10))
                              (dex-const-string (dex-utf16 32 109 10))))
                          (let* ((i 0))
                            (java-loop ((dex-if-lt i parts)
                                        (setq i (dex-add-int i 1))
                                        (setq a (dex-add-double a step)))
                              (let ((c0 (dex-invoke-static "~Math;" "cos" "(D)D" a)))
                                (let ((s0 (dex-invoke-static "~Math;" "sin" "(D)D" a)))
                                  (let ((c1 (dex-invoke-static "~Math;" "cos" "(D)D" (dex-add-double a step))))
                                    (let ((s1 (dex-invoke-static "~Math;" "sin" "(D)D" (dex-add-double a step))))
                                      (dex-invoke-virtual s "~StringBuilder;" "append"
                                        "(~String;)~StringBuilder;"
                                        (java-static "curve"
                                          (dex-add-float cx (dex-mul-float rx (dex-double-to-float (dex-sub-double
                                                                                                     c0 (dex-mul-double
                                                                                                          k s0)))))
                                          (dex-add-float cy (dex-mul-float ry (dex-double-to-float (dex-add-double
                                                                                                     s0 (dex-mul-double
                                                                                                          k c0)))))
                                          (dex-add-float cx (dex-mul-float rx (dex-double-to-float (dex-add-double
                                                                                                     c1 (dex-mul-double
                                                                                                          k s1)))))
                                          (dex-add-float cy (dex-mul-float ry (dex-double-to-float (dex-sub-double
                                                                                                     s1 (dex-mul-double
                                                                                                          k c1)))))
                                          (dex-add-float cx (dex-mul-float rx (dex-double-to-float c1)))
                                          (dex-add-float cy (dex-mul-float ry (dex-double-to-float s1)))))))))))
                          (when (dex-if-nez closed)
                            (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string (dex-utf16 104 10))))
                          (java-return (dex-invoke-virtual s "~StringBuilder;" "toString" "()~String;"))))))))))))))
  (:method "path" "(~ByteBuffer;)~String;" (b) (:private :static)
    (let ((verbs (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
      (let ((count (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
        (let ((v (dex-new-array "[B" verbs)))
          (dex-invoke-virtual b "~ByteBuffer;" "get" "([B)~ByteBuffer;" v)
          (let ((p (java-static "floats" b count)))
            (let ((s (java-new "~StringBuilder;" "()V")))
              (let ((at 0))
                (let ((last-x (dex-int-to-float 0)))
                  (let ((last-y (dex-int-to-float 0)))
                    (java-for-each (verb "[B" v)
                      (block break-3
                        (let ((%switch-4 verb))
                          (tagbody
                            (dex-sparse-switch %switch-4 ((0) case-5) ((1) case-10) ((2) case-15)
                              ((3) case-24) ((4) case-25) (:default case-26))
                            case-5
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual
                                  (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                    (java-static "n" (setq last-x (dex-aget p (let* ((%old-8 at)
                                                                                     (%new-9 (dex-add-int
                                                                                               %old-8 1)))
                                                                                (setq at %new-9)
                                                                                %old-8))))) "~StringBuilder;"
                                  "append" "(C)~StringBuilder;" 32) "~StringBuilder;" "append"
                                "(~String;)~StringBuilder;"
                                (java-static "n" (setq last-y (dex-aget p (let* ((%old-6 at)
                                                                                 (%new-7 (dex-add-int %old-6 1)))
                                                                            (setq at %new-7)
                                                                            %old-6))))) "~StringBuilder;"
                              "append" "(~String;)~StringBuilder;" (dex-const-string (dex-utf16 32 109 10)))
                            (return-from break-3)
                            case-10
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual
                                  (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                    (java-static "n" (setq last-x (dex-aget p (let* ((%old-13 at)
                                                                                     (%new-14 (dex-add-int
                                                                                                %old-13 1)))
                                                                                (setq at %new-14)
                                                                                %old-13))))) "~StringBuilder;"
                                  "append" "(C)~StringBuilder;" 32) "~StringBuilder;" "append"
                                "(~String;)~StringBuilder;"
                                (java-static "n" (setq last-y (dex-aget p (let* ((%old-11 at)
                                                                                 (%new-12 (dex-add-int %old-11
                                                                                            1)))
                                                                            (setq at %new-12)
                                                                            %old-11))))) "~StringBuilder;"
                              "append" "(~String;)~StringBuilder;" (dex-const-string (dex-utf16 32 108 10)))
                            (return-from break-3)
                            case-15
                            (let ((qx (dex-aget p (let* ((%old-16 at) (%new-17 (dex-add-int %old-16 1)))
                                                    (setq at %new-17)
                                                    %old-16))))
                              (let ((qy (dex-aget p (let* ((%old-18 at) (%new-19 (dex-add-int %old-18 1)))
                                                      (setq at %new-19)
                                                      %old-18))))
                                (let ((x (dex-aget p (let* ((%old-20 at) (%new-21 (dex-add-int %old-20 1)))
                                                       (setq at %new-21)
                                                       %old-20))))
                                  (let ((y (dex-aget p (let* ((%old-22 at) (%new-23 (dex-add-int %old-22 1)))
                                                         (setq at %new-23)
                                                         %old-22))))
                                    (dex-invoke-virtual s "~StringBuilder;" "append"
                                      "(~String;)~StringBuilder;"
                                      (java-static "curve"
                                        (dex-add-float last-x (dex-mul-float
                                                                (dex-div-float (dex-const-float #x40000000)
                                                                  (dex-int-to-float 3))
                                                                (dex-sub-float qx last-x)))
                                        (dex-add-float last-y (dex-mul-float
                                                                (dex-div-float (dex-const-float #x40000000)
                                                                  (dex-int-to-float 3))
                                                                (dex-sub-float qy last-y)))
                                        (dex-add-float x (dex-mul-float
                                                           (dex-div-float (dex-const-float #x40000000)
                                                             (dex-int-to-float 3)) (dex-sub-float qx x)))
                                        (dex-add-float y (dex-mul-float
                                                           (dex-div-float (dex-const-float #x40000000)
                                                             (dex-int-to-float 3)) (dex-sub-float qy y))) x y))
                                    (setq last-x x)
                                    (setq last-y y)))))
                            (return-from break-3)
                            case-24
                            (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (java-static "curve" (dex-aget p at) (dex-aget p (dex-add-int at 1))
                                (dex-aget p (dex-add-int at 2)) (dex-aget p (dex-add-int at 3))
                                (setq last-x (dex-aget p (dex-add-int at 4)))
                                (setq last-y (dex-aget p (dex-add-int at 5)))))
                            (setq at (dex-add-int at 6))
                            (return-from break-3)
                            case-25
                            (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string (dex-utf16 104 10)))
                            (return-from break-3)
                            case-26
                            (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                                         (java-string "snx: PdfDocument: path verb " ("I" verb))))
                            (return-from break-3)))))
                    (java-return (dex-invoke-virtual s "~StringBuilder;" "toString" "()~String;")))))))))))
  (:method "pathBytes" "(Landroid/graphics/Path;)[B" (path) (:private :static)
    (let ((w (java-new "~DisplayList$Writer;" "()V")))
      (dex-invoke-virtual w "~DisplayList$Writer;" "u8" "(I)V"
        (dex-invoke-virtual
          (dex-invoke-virtual path "Landroid/graphics/Path;" "getFillType" "()~Path$FillType;")
          "~Path$FillType;" "ordinal" "()I"))
      (dex-invoke-virtual w "~DisplayList$Writer;" "i32" "(I)V"
        (dex-invoke-virtual path "Landroid/graphics/Path;" "verbCount" "()I"))
      (dex-invoke-virtual w "~DisplayList$Writer;" "i32" "(I)V"
        (dex-invoke-virtual path "Landroid/graphics/Path;" "pointCount" "()I"))
      (dex-invoke-virtual w "~DisplayList$Writer;" "bytes" "([BII)V"
        (dex-invoke-virtual path "Landroid/graphics/Path;" "verbs" "()[B") 0
        (dex-invoke-virtual path "Landroid/graphics/Path;" "verbCount" "()I"))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual path "Landroid/graphics/Path;" "pointCount" "()I"))
                    (setq i (dex-add-int i 1)))
          (dex-invoke-virtual w "~DisplayList$Writer;" "f32" "(F)V"
            (dex-aget (dex-invoke-virtual path "Landroid/graphics/Path;" "points" "()[F") i))))
      (java-return (dex-invoke-virtual w "~DisplayList$Writer;" "toArray" "()[B"))))
  (:method "floats" "(~ByteBuffer;I)[F" (b count) (:private :static)
    (let ((f (dex-new-array "[F" count)))
      (let* ((i 0))
        (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
          (let* ((%array-3 f) (%index-4 i))
            (dex-aput %array-3 %index-4 (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))))
      (java-return f)))
  (:method "values" "(~Matrix;)[F" (m) (:private :static)
    (let ((v (dex-new-array "[F" 9))) (dex-invoke-virtual m "~Matrix;" "getValues" "([F)V" v) (java-return v)))
  (:method "identity" "()[F" () (:private :static)
    (java-return (java-array "[F" (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0)
                   (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0))))
  (:method "fromAndroid" "([F)[F" (v) (:private :static)
    (java-return (java-array "[F" (dex-aget v 0) (dex-aget v 3) (dex-aget v 1) (dex-aget v 4) (dex-aget v 2)
                   (dex-aget v 5))))
  (:method "multiply" "([F[F)[F" (m n) (:private :static)
    (java-return (java-array "[F"
                   (dex-add-float (dex-mul-float (dex-aget m 0) (dex-aget n 0))
                     (dex-mul-float (dex-aget m 1) (dex-aget n 2)))
                   (dex-add-float (dex-mul-float (dex-aget m 0) (dex-aget n 1))
                     (dex-mul-float (dex-aget m 1) (dex-aget n 3)))
                   (dex-add-float (dex-mul-float (dex-aget m 2) (dex-aget n 0))
                     (dex-mul-float (dex-aget m 3) (dex-aget n 2)))
                   (dex-add-float (dex-mul-float (dex-aget m 2) (dex-aget n 1))
                     (dex-mul-float (dex-aget m 3) (dex-aget n 3)))
                   (dex-add-float
                     (dex-add-float (dex-mul-float (dex-aget m 4) (dex-aget n 0))
                       (dex-mul-float (dex-aget m 5) (dex-aget n 2))) (dex-aget n 4))
                   (dex-add-float
                     (dex-add-float (dex-mul-float (dex-aget m 4) (dex-aget n 1))
                       (dex-mul-float (dex-aget m 5) (dex-aget n 3))) (dex-aget n 5)))))
  (:method "invert" "([F)[F" (m) (:private :static)
    (let ((det (dex-sub-float (dex-mul-float (dex-aget m 0) (dex-aget m 3))
                 (dex-mul-float (dex-aget m 1) (dex-aget m 2)))))
      (when (dex-if-eqz (dex-cmpl-float det (dex-int-to-float 0))) (java-return (java-static "identity")))
      (java-return (java-array "[F" (dex-div-float (dex-aget m 3) det)
                     (dex-div-float (dex-neg-float (dex-aget m 1)) det)
                     (dex-div-float (dex-neg-float (dex-aget m 2)) det) (dex-div-float (dex-aget m 0) det)
                     (dex-div-float
                       (dex-sub-float (dex-mul-float (dex-aget m 2) (dex-aget m 5))
                         (dex-mul-float (dex-aget m 3) (dex-aget m 4))) det)
                     (dex-div-float
                       (dex-sub-float (dex-mul-float (dex-aget m 1) (dex-aget m 4))
                         (dex-mul-float (dex-aget m 0) (dex-aget m 5))) det)))))
  (:method "image" "([IIII)~Pdf$Image;" (pixels width height tint) (:private :static)
    (let ((rgb (dex-new-array "[B" (dex-mul-int (dex-mul-int width height) 3))))
      (let ((alpha (dex-new-array "[B" (dex-mul-int width height))))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-mul-int width height)) (setq i (dex-add-int i 1)))
            (let ((c (if (dex-if-nez tint) tint (dex-aget pixels i))))
              (let* ((%array-3 rgb) (%index-4 (dex-mul-int 3 i)))
                (dex-aput-byte %array-3 %index-4 (dex-int-to-byte (dex-shr-int c 16))))
              (let* ((%array-5 rgb) (%index-6 (dex-add-int (dex-mul-int 3 i) 1)))
                (dex-aput-byte %array-5 %index-6 (dex-int-to-byte (dex-shr-int c 8))))
              (let* ((%array-7 rgb) (%index-8 (dex-add-int (dex-mul-int 3 i) 2)))
                (dex-aput-byte %array-7 %index-8 (dex-int-to-byte c)))
              (let* ((%array-9 alpha) (%index-10 i))
                (dex-aput-byte %array-9 %index-10 (dex-int-to-byte (dex-ushr-int (dex-aget pixels i) 24)))))))
        (java-return (java-new "~Pdf$Image;" "(II[B[B)V" width height rgb alpha)))))
  (:method "writeTo" "(~OutputStream;)V" (out) (:public)
    (let ((o (java-new "~Pdf$Objects;" "()V")))
      (let ((catalog (dex-invoke-virtual o "~Pdf$Objects;" "reserve" "()I")))
        (let ((pages-ref (dex-invoke-virtual o "~Pdf$Objects;" "reserve" "()I")))
          (let ((font-refs (dex-new-array "[I" (dex-invoke-interface (java-field "fonts") "~Map;" "size" "()I"))))
            (let* ((i 0))
              (java-loop ((dex-if-lt i (dex-array-length font-refs)) (setq i (dex-add-int i 1)))
                (let* ((%array-3 font-refs) (%index-4 i))
                  (dex-aput %array-3 %index-4 (dex-invoke-virtual o "~Pdf$Objects;" "reserve" "()I")))))
            (let ((image-refs (dex-new-array "[I" (dex-invoke-interface (java-field "images") "~List;" "size"
                                                    "()I"))))
              (let* ((i-2 0))
                (java-loop ((dex-if-lt i-2 (dex-array-length image-refs)) (setq i-2 (dex-add-int i-2 1)))
                  (let* ((%array-8 image-refs) (%index-9 i-2))
                    (dex-aput %array-8 %index-9 (dex-invoke-virtual o "~Pdf$Objects;" "reserve" "()I")))))
              (let ((resources (java-new "~StringBuilder;" "(~String;)V"
                                 (dex-const-string "<< /ProcSet [/PDF /Text /ImageB /ImageC]"))))
                (when (not (dex-if-nez (dex-invoke-interface (java-field "fonts") "~Map;" "isEmpty" "()Z")))
                  (progn
                    (dex-invoke-virtual resources "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (dex-const-string " /Font <<"))
                    (let* ((i-3 0))
                      (java-loop ((dex-if-lt i-3 (dex-array-length font-refs)) (setq i-3 (dex-add-int i-3 1)))
                        (dex-invoke-virtual
                          (dex-invoke-virtual
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual resources "~StringBuilder;" "append"
                                  "(~String;)~StringBuilder;" (dex-const-string " /F")) "~StringBuilder;"
                                "append" "(I)~StringBuilder;" (dex-add-int i-3 1)) "~StringBuilder;" "append"
                              "(C)~StringBuilder;" 32) "~StringBuilder;" "append" "(I)~StringBuilder;"
                            (dex-aget font-refs i-3)) "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                          (dex-const-string " 0 R"))))
                    (dex-invoke-virtual resources "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (dex-const-string " >>"))))
                (when (not (dex-if-nez (dex-invoke-interface (java-field "images") "~List;" "isEmpty" "()Z")))
                  (progn
                    (dex-invoke-virtual resources "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (dex-const-string " /XObject <<"))
                    (let* ((i-4 0))
                      (java-loop ((dex-if-lt i-4 (dex-array-length image-refs))
                                  (setq i-4 (dex-add-int i-4 1)))
                        (dex-invoke-virtual
                          (dex-invoke-virtual
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual resources "~StringBuilder;" "append"
                                  "(~String;)~StringBuilder;" (dex-const-string " /Im")) "~StringBuilder;"
                                "append" "(I)~StringBuilder;" (dex-add-int i-4 1)) "~StringBuilder;" "append"
                              "(C)~StringBuilder;" 32) "~StringBuilder;" "append" "(I)~StringBuilder;"
                            (dex-aget image-refs i-4)) "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                          (dex-const-string " 0 R"))))
                    (dex-invoke-virtual resources "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (dex-const-string " >>"))))
                (when (not (dex-if-nez (dex-invoke-virtual (java-field "alphas") "~TreeMap;" "isEmpty" "()Z")))
                  (progn
                    (dex-invoke-virtual resources "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (dex-const-string " /ExtGState <<"))
                    (java-for-each (e "~Set;"
                                     (dex-invoke-virtual (java-field "alphas") "~TreeMap;" "entrySet"
                                       "()~Set;") :as "~Map$Entry;")
                      (let ((a (java-static "n" (dex-div-float
                                                  (dex-int-to-float (dex-invoke-static "~Math;" "max" "(II)I"
                                                                      0 (dex-invoke-static "~Math;" "min"
                                                                          "(II)I" 255 (dex-invoke-virtual
                                                                                        (dex-check-cast
                                                                                          "~Integer;" (dex-invoke-interface
                                                                                                        e
                                                                                                        "~Map$Entry;"
                                                                                                        "getKey"
                                                                                                        "()~Object;"))
                                                                                        "~Integer;" "intValue"
                                                                                        "()I"))))
                                                  (dex-const-float #x437F0000)))))
                        (dex-invoke-virtual
                          (dex-invoke-virtual
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual
                                  (dex-invoke-virtual
                                    (dex-invoke-virtual
                                      (dex-invoke-virtual
                                        (dex-invoke-virtual resources "~StringBuilder;" "append"
                                          "(~String;)~StringBuilder;" (dex-const-string " /GS"))
                                        "~StringBuilder;" "append" "(~Object;)~StringBuilder;"
                                        (dex-check-cast "~Integer;"
                                          (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;")))
                                      "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                      (dex-const-string " << /ca ")) "~StringBuilder;" "append"
                                    "(~String;)~StringBuilder;" a) "~StringBuilder;" "append"
                                  "(~String;)~StringBuilder;" (dex-const-string " >> /GS")) "~StringBuilder;"
                                "append" "(~Object;)~StringBuilder;"
                                (dex-check-cast "~Integer;"
                                  (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;")))
                              "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string "s << /CA ")) "~StringBuilder;" "append"
                            "(~String;)~StringBuilder;" a) "~StringBuilder;" "append"
                          "(~String;)~StringBuilder;" (dex-const-string " >>"))))
                    (dex-invoke-virtual resources "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (dex-const-string " >>"))))
                (dex-invoke-virtual resources "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                  (dex-const-string " >>"))
                (let ((kids (java-new "~StringBuilder;" "()V")))
                  (java-for-each (p "~List;" (java-field "pages") :as "~Pdf$Page;")
                    (let ((content (dex-invoke-virtual o "~Pdf$Objects;" "stream" "(~String;[B)I"
                                     (dex-const-string "") (dex-iget-object p "~Pdf$Page;" "content" "[B"))))
                      (let ((page (dex-invoke-virtual o "~Pdf$Objects;" "add" "(~String;)I"
                                    (java-string "<< /Type /Page /Parent " ("I" pages-ref)
                                      " 0 R /MediaBox [0 0 " ("I" (dex-iget p "~Pdf$Page;" "width" "I")) " "
                                      ("I" (dex-iget p "~Pdf$Page;" "height" "I")) "] /Resources "
                                      ("~Object;" resources) " /Contents " ("I" content) " 0 R >>"))))
                        (dex-invoke-virtual
                          (dex-invoke-virtual kids "~StringBuilder;" "append" "(I)~StringBuilder;" page)
                          "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string " 0 R ")))))
                  (dex-invoke-virtual o "~Pdf$Objects;" "set" "(I~String;)V" catalog
                    (java-string "<< /Type /Catalog /Pages " ("I" pages-ref) " 0 R >>"))
                  (dex-invoke-virtual o "~Pdf$Objects;" "set" "(I~String;)V" pages-ref
                    (java-string "<< /Type /Pages /Kids [" ("~Object;" kids) "] /Count "
                      ("I" (dex-invoke-interface (java-field "pages") "~List;" "size" "()I")) " >>"))
                  (let ((i-5 0))
                    (java-for-each (f "~Collection;"
                                     (dex-invoke-interface (java-field "fonts") "~Map;" "values"
                                       "()~Collection;") :as "~Pdf$Font;")
                      (java-static "font" o
                        (dex-aget font-refs (let* ((%old-25 i-5) (%new-26 (dex-add-int %old-25 1)))
                                              (setq i-5 %new-26)
                                              %old-25)) f))
                    (progn
                      (setq i-5 0)
                      (java-loop ((dex-if-lt i-5 (dex-invoke-interface (java-field "images") "~List;" "size"
                                                   "()I"))
                                  (setq i-5 (dex-add-int i-5 1)))
                        (let ((im (dex-check-cast "~Pdf$Image;"
                                    (dex-invoke-interface (java-field "images") "~List;" "get" "(I)~Object;"
                                      i-5))))
                          (let ((mask (dex-invoke-virtual o "~Pdf$Objects;" "stream" "(~String;[B)I"
                                        (java-string "/Type /XObject /Subtype /Image /Width "
                                          ("I" (dex-iget im "~Pdf$Image;" "width" "I")) " /Height "
                                          ("I" (dex-iget im "~Pdf$Image;" "height" "I"))
                                          " /ColorSpace /DeviceGray /BitsPerComponent 8")
                                        (dex-iget-object im "~Pdf$Image;" "alpha" "[B"))))
                            (dex-invoke-virtual o "~Pdf$Objects;" "setStream" "(I~String;[B)V"
                              (dex-aget image-refs i-5)
                              (java-string "/Type /XObject /Subtype /Image /Width "
                                ("I" (dex-iget im "~Pdf$Image;" "width" "I")) " /Height "
                                ("I" (dex-iget im "~Pdf$Image;" "height" "I"))
                                " /ColorSpace /DeviceRGB /BitsPerComponent 8 /SMask " ("I" mask) " 0 R")
                              (dex-iget-object im "~Pdf$Image;" "rgb" "[B"))))))
                    (dex-invoke-virtual o "~Pdf$Objects;" "writeTo" "(~OutputStream;I)V" out catalog))))))))))
  (:method "font" "(~Pdf$Objects;I~Pdf$Font;)V" (o ref f) (:private :static)
    (let ((file (dex-invoke-static "~Files;" "readAllBytes" "(~Path;)[B"
                  (dex-invoke-static "~Path;" "of" "(~String;[~String;)~Path;"
                    (dex-iget-object f "~Pdf$Font;" "path" "~String;") (java-array "[~String;")))))
      (let ((tt (java-new "~TrueType;" "([BI)V" file (dex-iget f "~Pdf$Font;" "index" "I"))))
        (let ((subset (dex-invoke-virtual tt "~TrueType;" "subset" "(~BitSet;)[B"
                        (dex-iget-object f "~Pdf$Font;" "glyphs" "~BitSet;"))))
          (let ((scale (dex-div-float (dex-const-float #x447A0000)
                         (dex-int-to-float (dex-iget tt "~TrueType;" "unitsPerEm" "I")))))
            (let ((font-file (dex-invoke-virtual o "~Pdf$Objects;" "stream" "(~String;[B)I"
                               (java-string "/Length1 " ("I" (dex-array-length subset))) subset)))
              (let ((name (java-string "SNXAAA+" ("~String;" (dex-invoke-virtual tt "~TrueType;" "name"
                                                               "()~String;")))))
                (let ((descriptor (dex-invoke-virtual o "~Pdf$Objects;" "add" "(~String;)I"
                                    (java-string "<< /Type /FontDescriptor /FontName /" ("~String;" name)
                                      " /Flags 4 /FontBBox ["
                                      ("~String;" (java-static "n" (dex-mul-float
                                                                     (dex-int-to-float (dex-iget tt
                                                                                         "~TrueType;" "xMin"
                                                                                         "I")) scale))) " "
                                      ("~String;" (java-static "n" (dex-mul-float
                                                                     (dex-int-to-float (dex-iget tt
                                                                                         "~TrueType;" "yMin"
                                                                                         "I")) scale))) " "
                                      ("~String;" (java-static "n" (dex-mul-float
                                                                     (dex-int-to-float (dex-iget tt
                                                                                         "~TrueType;" "xMax"
                                                                                         "I")) scale))) " "
                                      ("~String;" (java-static "n" (dex-mul-float
                                                                     (dex-int-to-float (dex-iget tt
                                                                                         "~TrueType;" "yMax"
                                                                                         "I")) scale)))
                                      "] /ItalicAngle 0 /Ascent "
                                      ("~String;" (java-static "n" (dex-mul-float
                                                                     (dex-int-to-float (dex-iget tt
                                                                                         "~TrueType;" "ascent"
                                                                                         "I")) scale)))
                                      " /Descent "
                                      ("~String;" (java-static "n" (dex-mul-float
                                                                     (dex-int-to-float (dex-iget tt
                                                                                         "~TrueType;"
                                                                                         "descent" "I")) scale)))
                                      " /CapHeight "
                                      ("~String;" (java-static "n" (dex-mul-float
                                                                     (dex-int-to-float (dex-iget tt
                                                                                         "~TrueType;" "ascent"
                                                                                         "I")) scale)))
                                      " /StemV 80 /FontFile2 " ("I" font-file) " 0 R >>"))))
                  (let ((widths (java-new "~StringBuilder;" "()V")))
                    (let* ((g (dex-invoke-virtual (dex-iget-object f "~Pdf$Font;" "glyphs" "~BitSet;")
                                "~BitSet;" "nextSetBit" "(I)I" 0)))
                      (java-loop ((dex-if-gez g)
                                  (setq g (dex-invoke-virtual
                                            (dex-iget-object f "~Pdf$Font;" "glyphs" "~BitSet;") "~BitSet;"
                                            "nextSetBit" "(I)I" (dex-add-int g 1))))
                        (dex-invoke-virtual
                          (dex-invoke-virtual
                            (dex-invoke-virtual
                              (dex-invoke-virtual widths "~StringBuilder;" "append" "(I)~StringBuilder;" g)
                              "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string " ["))
                            "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                            (java-static "n" (dex-mul-float
                                               (dex-int-to-float (dex-invoke-virtual tt "~TrueType;" "advance"
                                                                   "(I)I" g)) scale))) "~StringBuilder;"
                          "append" "(~String;)~StringBuilder;" (dex-const-string "] "))))
                    (let ((cid (dex-invoke-virtual o "~Pdf$Objects;" "add" "(~String;)I"
                                 (java-string "<< /Type /Font /Subtype /CIDFontType2 /BaseFont /"
                                   ("~String;" name)
                                   " /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor "
                                   ("I" descriptor) " 0 R /CIDToGIDMap /Identity /W [" ("~Object;" widths)
                                   "] >>"))))
                      (let ((to-unicode (dex-invoke-virtual o "~Pdf$Objects;" "stream" "(~String;[B)I"
                                          (dex-const-string "") (dex-invoke-virtual
                                                                  (dex-invoke-virtual tt "~TrueType;"
                                                                    "toUnicode" "(~BitSet;)~String;"
                                                                    (dex-iget-object f "~Pdf$Font;" "glyphs"
                                                                      "~BitSet;")) "~String;" "getBytes"
                                                                  "(~Charset;)[B" (dex-sget-object
                                                                                    "~StandardCharsets;"
                                                                                    "ISO_8859_1" "~Charset;")))))
                        (dex-invoke-virtual o "~Pdf$Objects;" "set" "(I~String;)V" ref
                          (java-string "<< /Type /Font /Subtype /Type0 /BaseFont /" ("~String;" name)
                            " /Encoding /Identity-H /DescendantFonts [" ("I" cid) " 0 R] /ToUnicode "
                            ("I" to-unicode) " 0 R >>"))))))))))))))
(java-class "~Pdf$Page;"
  (:super "~Record;" :access (:private :static :final) :source t :outer "~Pdf;")
  (:field "content" "[B" (:private :final))
  (:fields "I" (:private :final) "width" "height")
  (:method "<init>" "([BII)V" (content width height) (:private :constructor)
    (dex-invoke-direct this "~Record;" "<init>" "()V")
    (java-set-field "content" content)
    (java-set-field "width" width)
    (java-set-field "height" height))
  (:get "content" "content")
  (:get "width" "width")
  (:get "height" "height"))
(java-class "~Pdf$Font;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~Pdf;")
  (:field "path" "~String;" (:final))
  (:field "index" "I" (:final))
  (:field "glyphs" "~BitSet;" (:final))
  (:method "<init>" "(~String;I)V" (path index) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "glyphs" (java-new "~BitSet;" "()V"))
    (java-set-field "path" path)
    (java-set-field "index" index)))
(java-class "~Pdf$Image;"
  (:super "~Record;" :access (:private :static :final) :source t :outer "~Pdf;")
  (:fields "I" (:private :final) "width" "height")
  (:fields "[B" (:private :final) "rgb" "alpha")
  (:method "<init>" "(II[B[B)V" (width height rgb alpha) (:private :constructor)
    (dex-invoke-direct this "~Record;" "<init>" "()V")
    (java-set-field "width" width)
    (java-set-field "height" height)
    (java-set-field "rgb" rgb)
    (java-set-field "alpha" alpha))
  (:get "width" "width")
  (:get "height" "height")
  (:get "rgb" "rgb")
  (:get "alpha" "alpha"))
(java-class "~Pdf$Writer;"
  (:super "~Object;" :access (:private :final) :source t :outer "~Pdf;")
  (:field "this$0" "~Pdf;" (:final :synthetic))
  (:field "s" "~StringBuilder;" (:private :final))
  (:fields "~ArrayList;" (:private :final) "alphaStack" "matrices")
  (:field "alpha" "F" (:private))
  (:field "matrix" "[F" (:private))
  (:field "floor" "I" (:private))
  (:field "bitmaps" "~Map;" (:private :final))
  (:method "<init>" "(~Pdf;I)V" (%outer height) (:constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "s" (java-new "~StringBuilder;" "()V"))
    (java-set-field "alphaStack" (java-new "~ArrayList;" "()V"))
    (java-set-field "matrices" (java-new "~ArrayList;" "()V"))
    (java-set-field "alpha" (dex-int-to-float 1))
    (java-set-field "matrix" (dex-invoke-static "~Pdf;" "identity" "()[F"))
    (java-set-field "bitmaps" (java-new "~HashMap;" "()V"))
    (dex-invoke-virtual
      (dex-invoke-virtual
        (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
          (dex-const-string "1 0 0 -1 0 ")) "~StringBuilder;" "append" "(I)~StringBuilder;" height)
      "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string (dex-utf16 32 99 109 10))))
  (:method "content" "()[B" () ()
    (java-return (dex-invoke-virtual
                   (dex-invoke-virtual (java-field "s") "~StringBuilder;" "toString" "()~String;") "~String;"
                   "getBytes" "(~Charset;)[B" (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;"))))
  (:method "list" "(~DisplayList;)V" (list) ()
    (java-for-each (b "~List;" (dex-invoke-virtual list "~DisplayList;" "bitmaps" "()~List;") :as "~Bitmap;")
      (dex-check-cast "~Bitmap;"
        (dex-invoke-interface (java-field "bitmaps") "~Map;" "put" "(~Object;~Object;)~Object;"
          (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (dex-invoke-virtual b "~Bitmap;" "id" "()I"))
          b)))
    (let ((outer (java-field "floor")))
      (java-set-field "floor" (dex-invoke-virtual (java-field "alphaStack") "~ArrayList;" "size" "()I"))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual list "~DisplayList;" "segmentCount" "()I"))
                    (setq i (dex-add-int i 1)))
          (java-self "ops" this (dex-invoke-virtual list "~DisplayList;" "segment" "(I)[B" i))
          (when (dex-if-lt i (dex-invoke-virtual list "~DisplayList;" "childCount" "()I"))
            (java-self "node" this (dex-invoke-virtual list "~DisplayList;" "child" "(I)~RenderNode;" i)))))
      (java-loop ((dex-if-gt (dex-invoke-virtual (java-field "alphaStack") "~ArrayList;" "size" "()I")
                    (java-field "floor")))
        (java-self "pop" this))
      (java-set-field "floor" outer)))
  (:method "node" "(~RenderNode;)V" (n) (:private)
    (let ((list (dex-invoke-virtual n "~RenderNode;" "displayList" "()~DisplayList;")))
      (when (or
              (dex-if-eqz list)
              (dex-if-lez (dex-cmpg-float (dex-invoke-virtual n "~RenderNode;" "getAlpha" "()F")
                            (dex-int-to-float 0))))
        (java-return))
      (java-self "push" this)
      (let ((m (java-new "~Matrix;" "()V")))
        (dex-invoke-virtual n "~RenderNode;" "transformInParent" "(~Matrix;)V" m)
        (java-self "cm" this (dex-invoke-static "~Pdf;" "fromAndroid" "([F)[F"
                               (dex-invoke-static "~Pdf;" "values" "(~Matrix;)[F" m)))
        (java-set-field "matrix" (dex-invoke-static "~Pdf;" "identity" "()[F"))
        (java-set-field "alpha" (dex-mul-float (java-field "alpha")
                                  (dex-invoke-virtual n "~RenderNode;" "getAlpha" "()F")))
        (when (dex-if-nez (dex-invoke-virtual n "~RenderNode;" "getClipToBounds" "()Z"))
          (java-self "clip" this
            (dex-invoke-static "~Pdf;" "rect" "(FFFF)~String;" (dex-int-to-float 0) (dex-int-to-float 0)
              (dex-int-to-float (dex-invoke-virtual n "~RenderNode;" "getWidth" "()I"))
              (dex-int-to-float (dex-invoke-virtual n "~RenderNode;" "getHeight" "()I"))) 0))
        (let ((o (dex-invoke-virtual n "~RenderNode;" "outline" "()~Outline;")))
          (if (and
                (dex-if-nez (dex-invoke-virtual n "~RenderNode;" "getClipToOutline" "()Z"))
                (dex-if-eq (dex-iget o "~Outline;" "mMode" "I") (dex-sget "~Outline;" "MODE_ROUND_RECT" "I")))
            (let ((r (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
                       (dex-iget o "~Outline;" "mRadius" "F"))))
              (java-self "clip" this
                (dex-invoke-static "~Pdf;" "roundRect" "(FFFFFF)~String;"
                  (dex-int-to-float (dex-iget (dex-iget-object o "~Outline;" "mRect" "~Rect;") "~Rect;" "left"
                                      "I"))
                  (dex-int-to-float (dex-iget (dex-iget-object o "~Outline;" "mRect" "~Rect;") "~Rect;" "top"
                                      "I"))
                  (dex-int-to-float (dex-iget (dex-iget-object o "~Outline;" "mRect" "~Rect;") "~Rect;"
                                      "right" "I"))
                  (dex-int-to-float (dex-iget (dex-iget-object o "~Outline;" "mRect" "~Rect;") "~Rect;"
                                      "bottom" "I")) r r) 0))
            (when (and
                    (and
                      (dex-if-nez (dex-invoke-virtual n "~RenderNode;" "getClipToOutline" "()Z"))
                      (dex-if-eq (dex-iget o "~Outline;" "mMode" "I") (dex-sget "~Outline;" "MODE_PATH" "I")))
                    (dex-if-nez (dex-iget-object o "~Outline;" "mPath" "Landroid/graphics/Path;")))
              (let ((b (dex-invoke-virtual
                         (dex-invoke-static "~ByteBuffer;" "wrap" "([B)~ByteBuffer;"
                           (dex-invoke-static "~Pdf;" "pathBytes" "(Landroid/graphics/Path;)[B"
                             (dex-iget-object o "~Outline;" "mPath" "Landroid/graphics/Path;")))
                         "~ByteBuffer;" "order" "(~ByteOrder;)~ByteBuffer;"
                         (dex-sget-object "~ByteOrder;" "LITTLE_ENDIAN" "~ByteOrder;"))))
                (let ((fill (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")))
                  (java-self "clip" this (dex-invoke-static "~Pdf;" "path" "(~ByteBuffer;)~String;" b)
                    (b2i (or (dex-if-eq fill 1) (dex-if-eq fill 3))))))))
          (when (dex-if-nez (dex-invoke-virtual n "~RenderNode;" "hasClipRect" "()Z"))
            (java-self "clip" this
              (dex-invoke-static "~Pdf;" "rect" "(FFFF)~String;"
                (dex-int-to-float (dex-iget (dex-invoke-virtual n "~RenderNode;" "clipRect" "()~Rect;")
                                    "~Rect;" "left" "I"))
                (dex-int-to-float (dex-iget (dex-invoke-virtual n "~RenderNode;" "clipRect" "()~Rect;")
                                    "~Rect;" "top" "I"))
                (dex-int-to-float (dex-iget (dex-invoke-virtual n "~RenderNode;" "clipRect" "()~Rect;")
                                    "~Rect;" "right" "I"))
                (dex-int-to-float (dex-iget (dex-invoke-virtual n "~RenderNode;" "clipRect" "()~Rect;")
                                    "~Rect;" "bottom" "I"))) 0))
          (dex-invoke-virtual list "~DisplayList;" "finish" "()V")
          (java-self "list" this list)
          (java-self "pop" this)))))
  (:method "push" "()V" () (:private)
    (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
      (dex-const-string (dex-utf16 113 10)))
    (dex-invoke-virtual (java-field "alphaStack") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-static "~Float;" "valueOf" "(F)~Float;" (java-field "alpha")))
    (dex-invoke-virtual (java-field "matrices") "~ArrayList;" "add" "(~Object;)Z" (java-field "matrix")))
  (:method "pop" "()V" () (:private)
    (when (dex-if-nez (dex-invoke-virtual (java-field "alphaStack") "~ArrayList;" "isEmpty" "()Z"))
      (java-return))
    (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
      (dex-const-string (dex-utf16 81 10)))
    (java-set-field "alpha" (dex-invoke-virtual
                              (dex-check-cast "~Float;"
                                (dex-invoke-virtual (java-field "alphaStack") "~ArrayList;" "remove"
                                  "(I)~Object;" (dex-sub-int
                                                  (dex-invoke-virtual (java-field "alphaStack") "~ArrayList;"
                                                    "size" "()I") 1))) "~Float;" "floatValue" "()F"))
    (java-set-field "matrix" (dex-check-cast "[F" (dex-invoke-virtual (java-field "matrices") "~ArrayList;"
                                                    "remove" "(I)~Object;" (dex-sub-int
                                                                             (dex-invoke-virtual
                                                                               (java-field "matrices")
                                                                               "~ArrayList;" "size" "()I") 1)))))
  (:method "ops" "([B)V" (bytes) (:private)
    (let ((b (dex-invoke-virtual (dex-invoke-static "~ByteBuffer;" "wrap" "([B)~ByteBuffer;" bytes)
               "~ByteBuffer;" "order" "(~ByteOrder;)~ByteBuffer;"
               (dex-sget-object "~ByteOrder;" "LITTLE_ENDIAN" "~ByteOrder;"))))
      (java-loop ((dex-if-nez (dex-invoke-virtual b "~ByteBuffer;" "hasRemaining" "()Z")))
        (let ((op (dex-and-int (dex-invoke-virtual b "~ByteBuffer;" "get" "()B") 255)))
          (block break-3
            (let ((%switch-4 op))
              (tagbody
                (dex-sparse-switch %switch-4 ((1) case-5) ((2) case-6) ((4) case-7) ((5) case-8) ((6) case-9)
                  ((7) case-10) ((8) case-11) ((10) case-12) ((11) case-13) ((12) case-14) ((13) case-15)
                  ((14) case-16) ((15) case-17) ((16) case-18) ((17) case-19) ((18) case-20) ((19) case-21)
                  ((20) case-24) ((21) case-27) ((22) case-28) ((23) case-29) ((25) case-30)
                  (:default case-31))
                case-5
                (java-self "push" this)
                (return-from break-3)
                case-6
                (when (dex-if-gt (dex-invoke-virtual (java-field "alphaStack") "~ArrayList;" "size" "()I")
                        (java-field "floor"))
                  (java-self "pop" this))
                (return-from break-3)
                case-7
                (java-self "transform" this
                  (java-array "[F" (dex-int-to-float 1) (dex-int-to-float 0) (dex-int-to-float 0)
                    (dex-int-to-float 1) (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                    (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                (return-from break-3)
                case-8
                (let ((sx (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                  (let ((sy (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                    (java-self "transform" this
                      (java-array "[F" sx (dex-int-to-float 0) (dex-int-to-float 0) sy (dex-int-to-float 0)
                        (dex-int-to-float 0)))))
                (return-from break-3)
                case-9
                (let ((r (dex-invoke-static "~Math;" "toRadians" "(D)D"
                           (dex-float-to-double (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))))
                  (let ((c (dex-double-to-float (dex-invoke-static "~Math;" "cos" "(D)D" r))))
                    (let ((sn (dex-double-to-float (dex-invoke-static "~Math;" "sin" "(D)D" r))))
                      (java-self "transform" this
                        (java-array "[F" c sn (dex-neg-float sn) c (dex-int-to-float 0) (dex-int-to-float 0))))))
                (return-from break-3)
                case-10
                (java-self "transform" this
                  (dex-invoke-static "~Pdf;" "fromAndroid" "([F)[F"
                    (dex-invoke-static "~Pdf;" "floats" "(~ByteBuffer;I)[F" b 9)))
                (return-from break-3)
                case-11
                (let ((to (dex-invoke-static "~Pdf;" "fromAndroid" "([F)[F"
                            (dex-invoke-static "~Pdf;" "floats" "(~ByteBuffer;I)[F" b 9))))
                  (java-self "cm" this (dex-invoke-static "~Pdf;" "multiply" "([F[F)[F" to
                                         (dex-invoke-static "~Pdf;" "invert" "([F)[F" (java-field "matrix"))))
                  (java-set-field "matrix" to))
                (return-from break-3)
                case-12
                (let ((l (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                  (let ((t% (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                    (let ((r-2 (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                      (let ((bt (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                        (when (dex-if-eqz (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
                          (java-self "clip" this
                            (dex-invoke-static "~Pdf;" "rect" "(FFFF)~String;" l t% r-2 bt) 0))))))
                (return-from break-3)
                case-13
                (let ((fill (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")))
                  (let ((p (dex-invoke-static "~Pdf;" "path" "(~ByteBuffer;)~String;" b)))
                    (when (dex-if-eqz (dex-invoke-virtual b "~ByteBuffer;" "get" "()B"))
                      (java-self "clip" this (if (dex-if-ge fill 2) (java-self "inverse" this p) p)
                        (b2i (or (dex-if-eq fill 1) (dex-if-ge fill 2)))))))
                (return-from break-3)
                case-14
                (let ((color (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
                  (let ((blend (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")))
                    (when (and (dex-if-nez blend) (dex-if-nez (dex-ushr-int color 24)))
                      (java-self "fill" this color (java-self "everything" this) 0))))
                (return-from break-3)
                case-15
                (java-self "draw" this (java-self "everything" this) 0
                  (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b) 0)
                (return-from break-3)
                case-16
                (let ((r-3 (dex-invoke-static "~Pdf;" "rect" "(FFFF)~String;"
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F"))))
                  (java-self "draw" this r-3 0
                    (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b) 1))
                (return-from break-3)
                case-17
                (let ((r-4 (dex-invoke-static "~Pdf;" "roundRect" "(FFFFFF)~String;"
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                             (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F"))))
                  (java-self "draw" this r-4 0
                    (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b) 1))
                (return-from break-3)
                case-18
                (let ((o (dex-invoke-static "~Pdf;" "oval" "(FFFF)~String;"
                           (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                           (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                           (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")
                           (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F"))))
                  (java-self "draw" this o 0 (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b)
                    1))
                (return-from break-3)
                case-19
                (let ((cx (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                  (let ((cy (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                    (let ((r-5 (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                      (java-self "draw" this
                        (dex-invoke-static "~Pdf;" "oval" "(FFFF)~String;" (dex-sub-float cx r-5)
                          (dex-sub-float cy r-5) (dex-add-float cx r-5) (dex-add-float cy r-5)) 0
                        (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b) 1))))
                (return-from break-3)
                case-20
                (let ((l-2 (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                  (let ((t%-2 (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                    (let ((r-6 (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                      (let ((bt-2 (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                        (let ((start (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                          (let ((sweep (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                            (let ((center (b2i (dex-if-nez (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")))))
                              (let ((p-2 (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b)))
                                (java-self "draw" this
                                  (dex-invoke-static "~Pdf;" "arc" "(FFFFFFZZ)~String;" l-2 t%-2 r-6 bt-2
                                    start sweep center (b2i (or
                                                              (dex-if-ne
                                                                (dex-iget p-2 "~Pdf$Paint;" "style" "I") 1)
                                                              (dex-if-nez center)))) 0 p-2 1)))))))))
                (return-from break-3)
                case-21
                (let ((count (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
                  (let ((v (dex-invoke-static "~Pdf;" "floats" "(~ByteBuffer;I)[F" b count)))
                    (let ((lines (java-new "~StringBuilder;" "()V")))
                      (let* ((i 0))
                        (java-loop ((dex-if-lt (dex-add-int i 3) count) (setq i (dex-add-int i 4)))
                          (dex-invoke-virtual
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual
                                  (dex-invoke-virtual
                                    (dex-invoke-virtual
                                      (dex-invoke-virtual
                                        (dex-invoke-virtual lines "~StringBuilder;" "append"
                                          "(~String;)~StringBuilder;"
                                          (dex-invoke-static "~Pdf;" "n" "(F)~String;" (dex-aget v i)))
                                        "~StringBuilder;" "append" "(C)~StringBuilder;" 32) "~StringBuilder;"
                                      "append" "(~String;)~StringBuilder;"
                                      (dex-invoke-static "~Pdf;" "n" "(F)~String;"
                                        (dex-aget v (dex-add-int i 1)))) "~StringBuilder;" "append"
                                    "(~String;)~StringBuilder;" (dex-const-string " m ")) "~StringBuilder;"
                                  "append" "(~String;)~StringBuilder;"
                                  (dex-invoke-static "~Pdf;" "n" "(F)~String;" (dex-aget v (dex-add-int i 2))))
                                "~StringBuilder;" "append" "(C)~StringBuilder;" 32) "~StringBuilder;" "append"
                              "(~String;)~StringBuilder;"
                              (dex-invoke-static "~Pdf;" "n" "(F)~String;" (dex-aget v (dex-add-int i 3))))
                            "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                            (dex-const-string (dex-utf16 32 108 10)))))
                      (let ((p-3 (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b)))
                        (dex-iput p-3 "~Pdf$Paint;" "style" "I" 1)
                        (java-self "draw" this
                          (dex-invoke-virtual lines "~StringBuilder;" "toString" "()~String;") 0 p-3 1)))))
                (return-from break-3)
                case-24
                (let ((count-2 (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
                  (let ((v-2 (dex-invoke-static "~Pdf;" "floats" "(~ByteBuffer;I)[F" b count-2)))
                    (let ((p-4 (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b)))
                      (let ((half (dex-div-float
                                    (dex-invoke-static "~Math;" "max" "(FF)F"
                                      (dex-iget p-4 "~Pdf$Paint;" "width" "F") (dex-int-to-float 1))
                                    (dex-int-to-float 2))))
                        (let ((dots (java-new "~StringBuilder;" "()V")))
                          (let* ((i-2 0))
                            (java-loop ((dex-if-lt (dex-add-int i-2 1) count-2)
                                        (setq i-2 (dex-add-int i-2 2)))
                              (let ((x (dex-aget v-2 i-2)))
                                (let ((y (dex-aget v-2 (dex-add-int i-2 1))))
                                  (dex-invoke-virtual dots "~StringBuilder;" "append"
                                    "(~String;)~StringBuilder;"
                                    (if (dex-if-eq (dex-iget p-4 "~Pdf$Paint;" "cap" "I") 1)
                                      (dex-invoke-static "~Pdf;" "oval" "(FFFF)~String;"
                                        (dex-sub-float x half) (dex-sub-float y half) (dex-add-float x half)
                                        (dex-add-float y half))
                                      (dex-invoke-static "~Pdf;" "rect" "(FFFF)~String;"
                                        (dex-sub-float x half) (dex-sub-float y half) (dex-add-float x half)
                                        (dex-add-float y half))))))))
                          (dex-iput p-4 "~Pdf$Paint;" "style" "I" 0)
                          (java-self "draw" this
                            (dex-invoke-virtual dots "~StringBuilder;" "toString" "()~String;") 0 p-4 0))))))
                (return-from break-3)
                case-27
                (let ((fill-2 (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")))
                  (let ((p-5 (dex-invoke-static "~Pdf;" "path" "(~ByteBuffer;)~String;" b)))
                    (java-self "draw" this (if (dex-if-ge fill-2 2) (java-self "inverse" this p-5) p-5)
                      (b2i (or (dex-if-eq fill-2 1) (dex-if-ge fill-2 2)))
                      (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b) 1)))
                (return-from break-3)
                case-28
                (java-self "glyphs" this b)
                (return-from break-3)
                case-29
                (java-self "bitmap" this b)
                (return-from break-3)
                case-30
                (dex-invoke-static "~Pdf;" "floats" "(~ByteBuffer;I)[F" b 4)
                (let ((layer-alpha (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
                  (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")
                  (java-self "push" this)
                  (java-set-field "alpha" (dex-mul-float (java-field "alpha")
                                            (dex-div-float (dex-int-to-float layer-alpha)
                                              (dex-const-float #x437F0000)))))
                (return-from break-3)
                case-31
                (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                             (java-string "snx: PdfDocument: display list operation " ("I" op) " at byte "
                               ("I" (dex-sub-int (dex-invoke-virtual b "~ByteBuffer;" "position" "()I") 1)))))
                (return-from break-3))))))))
  (:method "transform" "([F)V" (m) (:private)
    (java-self "cm" this m)
    (java-set-field "matrix" (dex-invoke-static "~Pdf;" "multiply" "([F[F)[F" m (java-field "matrix"))))
  (:method "cm" "([F)V" (m) (:private)
    (java-for-each (v "[F" m)
      (dex-invoke-virtual
        (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
          (dex-invoke-static "~Pdf;" "n" "(F)~String;" v)) "~StringBuilder;" "append" "(C)~StringBuilder;" 32))
    (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
      (dex-const-string (dex-utf16 99 109 10))))
  (:method "clip" "(~String;Z)V" (path even-odd) (:private)
    (dex-invoke-virtual
      (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;" path)
      "~StringBuilder;" "append" "(~String;)~StringBuilder;"
      (if (dex-if-nez even-odd)
        (dex-const-string (dex-utf16 87 42 32 110 10))
        (dex-const-string (dex-utf16 87 32 110 10)))))
  (:method "everything" "()~String;" () (:private)
    (java-return (dex-const-string (dex-utf16 45 49 48 48 48 48 48 32 45 49 48 48 48 48 48 32 50 48 48 48 48
                                     48 32 50 48 48 48 48 48 32 114 101 10))))
  (:method "inverse" "(~String;)~String;" (path) (:private)
    (java-return (java-string ("~String;" (java-self "everything" this)) ("~String;" path))))
  (:method "fill" "(I~String;Z)V" (color path even-odd) (:private)
    (java-self "state" this (dex-ushr-int color 24) 255)
    (dex-invoke-virtual
      (dex-invoke-virtual
        (dex-invoke-virtual
          (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
            (dex-invoke-static "~Pdf;" "rgb" "(I)~String;" color)) "~StringBuilder;" "append"
          "(~String;)~StringBuilder;" (dex-const-string (dex-utf16 32 114 103 10))) "~StringBuilder;" "append"
        "(~String;)~StringBuilder;" path) "~StringBuilder;" "append" "(~String;)~StringBuilder;"
      (if (dex-if-nez even-odd)
        (dex-const-string (dex-utf16 102 42 10))
        (dex-const-string (dex-utf16 102 10)))))
  (:method "draw" "(~String;Z~Pdf$Paint;Z)V" (path even-odd p shape) (:private)
    (let ((a (dex-ushr-int (dex-iget p "~Pdf$Paint;" "color" "I") 24)))
      (when (or (dex-if-eqz a) (dex-if-eqz (dex-iget p "~Pdf$Paint;" "blend" "I"))) (java-return))
      (let ((c (dex-invoke-static "~Pdf;" "rgb" "(I)~String;" (dex-iget p "~Pdf$Paint;" "color" "I"))))
        (let ((fill (b2i (dex-if-ne (dex-iget p "~Pdf$Paint;" "style" "I") 1))))
          (let ((stroke (b2i (dex-if-nez (dex-iget p "~Pdf$Paint;" "style" "I")))))
            (java-self "state" this (if (dex-if-nez fill) a 255) (if (dex-if-nez stroke) a 255))
            (when (dex-if-nez stroke)
              (progn
                (dex-invoke-virtual
                  (dex-invoke-virtual
                    (dex-invoke-virtual
                      (dex-invoke-virtual
                        (dex-invoke-virtual
                          (dex-invoke-virtual
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual
                                  (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append"
                                    "(~String;)~StringBuilder;" c) "~StringBuilder;" "append"
                                  "(~String;)~StringBuilder;" (dex-const-string " RG ")) "~StringBuilder;"
                                "append" "(~String;)~StringBuilder;"
                                (dex-invoke-static "~Pdf;" "n" "(F)~String;"
                                  (dex-iget p "~Pdf$Paint;" "width" "F"))) "~StringBuilder;" "append"
                              "(~String;)~StringBuilder;" (dex-const-string " w ")) "~StringBuilder;" "append"
                            "(I)~StringBuilder;" (dex-iget p "~Pdf$Paint;" "cap" "I")) "~StringBuilder;"
                          "append" "(~String;)~StringBuilder;" (dex-const-string " J ")) "~StringBuilder;"
                        "append" "(I)~StringBuilder;" (dex-iget p "~Pdf$Paint;" "join" "I")) "~StringBuilder;"
                      "append" "(~String;)~StringBuilder;" (dex-const-string " j ")) "~StringBuilder;"
                    "append" "(~String;)~StringBuilder;"
                    (dex-invoke-static "~Pdf;" "n" "(F)~String;"
                      (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 1)
                        (dex-iget p "~Pdf$Paint;" "miter" "F")))) "~StringBuilder;" "append"
                  "(~String;)~StringBuilder;" (dex-const-string " M "))
                (if (dex-if-nez (dex-iget-object p "~Pdf$Paint;" "dash" "[F"))
                  (progn
                    (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(C)~StringBuilder;" 91)
                    (java-for-each (d "[F" (dex-iget-object p "~Pdf$Paint;" "dash" "[F"))
                      (dex-invoke-virtual
                        (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append"
                          "(~String;)~StringBuilder;" (dex-invoke-static "~Pdf;" "n" "(F)~String;" d))
                        "~StringBuilder;" "append" "(C)~StringBuilder;" 32))
                    (dex-invoke-virtual
                      (dex-invoke-virtual
                        (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append"
                          "(~String;)~StringBuilder;" (dex-const-string "] ")) "~StringBuilder;" "append"
                        "(~String;)~StringBuilder;"
                        (dex-invoke-static "~Pdf;" "n" "(F)~String;" (dex-iget p "~Pdf$Paint;" "phase" "F")))
                      "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string " d")))
                  (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                    (dex-const-string "[] 0 d")))
                (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(C)~StringBuilder;" 10)))
            (when (dex-if-nez fill)
              (dex-invoke-virtual
                (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;" c)
                "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-const-string (dex-utf16 32 114 103 10))))
            (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;" path)
            (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
              (if (and (dex-if-nez fill) (dex-if-nez stroke))
                (if (dex-if-nez even-odd)
                  (dex-const-string (dex-utf16 66 42 10))
                  (dex-const-string (dex-utf16 66 10)))
                (if (dex-if-nez fill)
                  (if (dex-if-nez even-odd)
                    (dex-const-string (dex-utf16 102 42 10))
                    (dex-const-string (dex-utf16 102 10)))
                  (dex-const-string (dex-utf16 83 10))))))))))
  (:method "state" "(II)V" (fill-alpha stroke-alpha) (:private)
    (let ((f (dex-invoke-static "~Math;" "round" "(F)I"
               (dex-mul-float (dex-int-to-float fill-alpha) (java-field "alpha")))))
      (let ((k (dex-invoke-static "~Math;" "round" "(F)I"
                 (dex-mul-float (dex-int-to-float stroke-alpha) (java-field "alpha")))))
        (dex-invoke-virtual
          (dex-invoke-virtual
            (dex-invoke-virtual
              (dex-invoke-virtual
                (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                  (dex-const-string "/GS")) "~StringBuilder;" "append" "(I)~StringBuilder;"
                (java-self "gs" this f)) "~StringBuilder;" "append" "(~String;)~StringBuilder;"
              (dex-const-string " gs /GS")) "~StringBuilder;" "append" "(I)~StringBuilder;"
            (java-self "gs" this k)) "~StringBuilder;" "append" "(~String;)~StringBuilder;"
          (dex-const-string (dex-utf16 115 32 103 115 10))))))
  (:method "gs" "(I)I" (a) (:private)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Integer;"
                     (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~Pdf;" "alphas" "~TreeMap;")
                       "~TreeMap;" "computeIfAbsent" "(~Object;~Function;)~Object;"
                       (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" a)
                       (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                         (:invoke-direct :self "lambda$gs$0" "(~Integer;)~Integer;") this))) "~Integer;"
                   "intValue" "()I")))
  (:method "glyphs" "(~ByteBuffer;)V" (b) (:private)
    (let ((font (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
      (let ((size (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
        (let ((scale-x (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
          (let ((skew (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
            (let ((bold (b2i (dex-if-nez (dex-invoke-virtual b "~ByteBuffer;" "get" "()B")))))
              (let ((count (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
                (let ((ids (dex-new-array "[I" count)))
                  (let* ((i 0))
                    (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
                      (let* ((%array-3 ids) (%index-4 i))
                        (dex-aput %array-3 %index-4 (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))))
                  (let ((pos (dex-invoke-static "~Pdf;" "floats" "(~ByteBuffer;I)[F" b (dex-mul-int 2 count))))
                    (let ((p (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b)))
                      (when (or
                              (dex-if-eqz (dex-ushr-int (dex-iget p "~Pdf$Paint;" "color" "I") 24))
                              (dex-if-eqz count))
                        (java-return))
                      (let ((f (dex-check-cast "~Pdf$Font;"
                                 (dex-invoke-interface
                                   (dex-iget-object (java-field "this$0") "~Pdf;" "fonts" "~Map;") "~Map;"
                                   "computeIfAbsent" "(~Object;~Function;)~Object;"
                                   (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" font)
                                   (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                     (:invoke-static :self "lambda$glyphs$1" "(~Integer;)~Pdf$Font;"))))))
                        (let ((number (dex-add-int 1 (dex-invoke-virtual
                                                       (java-new "~ArrayList;" "(~Collection;)V"
                                                         (dex-invoke-interface
                                                           (dex-iget-object (java-field "this$0") "~Pdf;"
                                                             "fonts" "~Map;") "~Map;" "keySet" "()~Set;"))
                                                       "~ArrayList;" "indexOf" "(~Object;)I"
                                                       (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                                                         font)))))
                          (java-self "state" this (dex-ushr-int (dex-iget p "~Pdf$Paint;" "color" "I") 24)
                            (dex-ushr-int (dex-iget p "~Pdf$Paint;" "color" "I") 24))
                          (let ((c (dex-invoke-static "~Pdf;" "rgb" "(I)~String;"
                                     (dex-iget p "~Pdf$Paint;" "color" "I"))))
                            (dex-invoke-virtual
                              (dex-invoke-virtual
                                (dex-invoke-virtual
                                  (dex-invoke-virtual
                                    (dex-invoke-virtual
                                      (dex-invoke-virtual
                                        (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append"
                                          "(~String;)~StringBuilder;"
                                          (dex-const-string (dex-utf16 66 84 10 47 70))) "~StringBuilder;"
                                        "append" "(I)~StringBuilder;" number) "~StringBuilder;" "append"
                                      "(C)~StringBuilder;" 32) "~StringBuilder;" "append"
                                    "(~String;)~StringBuilder;"
                                    (dex-invoke-static "~Pdf;" "n" "(F)~String;" size)) "~StringBuilder;"
                                  "append" "(~String;)~StringBuilder;" (dex-const-string " Tf "))
                                "~StringBuilder;" "append" "(~String;)~StringBuilder;" c) "~StringBuilder;"
                              "append" "(~String;)~StringBuilder;" (dex-const-string " rg "))
                            (if (dex-if-nez bold)
                              (dex-invoke-virtual
                                (dex-invoke-virtual
                                  (dex-invoke-virtual
                                    (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append"
                                      "(~String;)~StringBuilder;" c) "~StringBuilder;" "append"
                                    "(~String;)~StringBuilder;" (dex-const-string " RG ")) "~StringBuilder;"
                                  "append" "(~String;)~StringBuilder;"
                                  (dex-invoke-static "~Pdf;" "n" "(F)~String;"
                                    (dex-div-float size (dex-int-to-float 24)))) "~StringBuilder;" "append"
                                "(~String;)~StringBuilder;"
                                (dex-const-string (dex-utf16 32 119 32 50 32 84 114 10)))
                              (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append"
                                "(~String;)~StringBuilder;" (dex-const-string (dex-utf16 48 32 84 114 10))))
                            (let* ((i-2 0))
                              (java-loop ((dex-if-lt i-2 count) (setq i-2 (dex-add-int i-2 1)))
                                (dex-invoke-virtual (dex-iget-object f "~Pdf$Font;" "glyphs" "~BitSet;")
                                  "~BitSet;" "set" "(I)V" (dex-aget ids i-2))
                                (dex-invoke-virtual
                                  (dex-invoke-virtual
                                    (dex-invoke-virtual
                                      (dex-invoke-virtual
                                        (dex-invoke-virtual
                                          (dex-invoke-virtual
                                            (dex-invoke-virtual
                                              (dex-invoke-virtual
                                                (dex-invoke-virtual
                                                  (dex-invoke-virtual (java-field "s") "~StringBuilder;"
                                                    "append" "(~String;)~StringBuilder;"
                                                    (dex-invoke-static "~Pdf;" "n" "(F)~String;" scale-x))
                                                  "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                                  (dex-const-string " 0 ")) "~StringBuilder;" "append"
                                                "(~String;)~StringBuilder;"
                                                (dex-invoke-static "~Pdf;" "n" "(F)~String;"
                                                  (dex-neg-float skew))) "~StringBuilder;" "append"
                                              "(~String;)~StringBuilder;" (dex-const-string " -1 "))
                                            "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                            (dex-invoke-static "~Pdf;" "n" "(F)~String;"
                                              (dex-aget pos (dex-mul-int 2 i-2)))) "~StringBuilder;" "append"
                                          "(C)~StringBuilder;" 32) "~StringBuilder;" "append"
                                        "(~String;)~StringBuilder;"
                                        (dex-invoke-static "~Pdf;" "n" "(F)~String;"
                                          (dex-aget pos (dex-add-int (dex-mul-int 2 i-2) 1))))
                                      "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                      (dex-const-string " Tm <")) "~StringBuilder;" "append"
                                    "(~String;)~StringBuilder;"
                                    (dex-invoke-static "~String;" "format"
                                      "(~Locale;~String;[~Object;)~String;"
                                      (dex-sget-object "~Locale;" "ROOT" "~Locale;") (dex-const-string "%04x")
                                      (java-array "[~Object;" (dex-invoke-static "~Integer;" "valueOf"
                                                                "(I)~Integer;" (dex-aget ids i-2)))))
                                  "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                  (dex-const-string (dex-utf16 62 32 84 106 10)))))
                            (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append"
                              "(~String;)~StringBuilder;" (dex-const-string (dex-utf16 69 84 10))))))))))))))))
  (:method "bitmap" "(~ByteBuffer;)V" (b) (:private)
    (let ((id (dex-invoke-virtual b "~ByteBuffer;" "getInt" "()I")))
      (let ((sl (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
        (let ((st (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
          (let ((sr (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
            (let ((sb (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
              (let ((dl (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                (let ((dt (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                  (let ((dr (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                    (let ((db (dex-invoke-virtual b "~ByteBuffer;" "getFloat" "()F")))
                      (let ((p (dex-invoke-static "~Pdf;" "paint" "(~ByteBuffer;)~Pdf$Paint;" b)))
                        (let ((bm (dex-check-cast "~Bitmap;"
                                    (dex-invoke-interface (java-field "bitmaps") "~Map;" "get"
                                      "(~Object;)~Object;" (dex-invoke-static "~Integer;" "valueOf"
                                                             "(I)~Integer;" id)))))
                          (when (or
                                  (or (dex-if-eqz bm) (dex-if-lez (dex-cmpg-float sr sl)))
                                  (dex-if-lez (dex-cmpg-float sb st)))
                            (java-return))
                          (let ((pixels (dex-invoke-virtual bm "~Bitmap;" "pixels" "()[I")))
                            (when (dex-if-eqz pixels)
                              (progn
                                (when (dex-if-nez (dex-invoke-virtual bm "~Bitmap;" "drawingOrNull"
                                                    "()~DisplayList;"))
                                  (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;"
                                               "(~String;)V" (java-string "snx: PdfDocument: bitmap " ("I" id)
                                                               " ("
                                                               ("I" (dex-invoke-virtual bm "~Bitmap;"
                                                                      "getWidth" "()I")) "x"
                                                               ("I" (dex-invoke-virtual bm "~Bitmap;"
                                                                      "getHeight" "()I"))
                                                               ") was drawn by a canvas, whose pixels only the GPU has"))))
                                (java-return)))
                            (let ((tint (if (and
                                              (dex-if-eq (dex-iget p "~Pdf$Paint;" "filter" "I") 1)
                                              (or
                                                (dex-if-eq (dex-iget p "~Pdf$Paint;" "filterBlend" "I") 5)
                                                (dex-if-eq (dex-iget p "~Pdf$Paint;" "filterBlend" "I") 9)))
                                          (dex-iget p "~Pdf$Paint;" "filterColor" "I")
                                          0)))
                              (let ((image (dex-invoke-virtual
                                             (dex-check-cast "~Integer;"
                                               (dex-invoke-interface
                                                 (dex-iget-object (java-field "this$0") "~Pdf;" "imageOf"
                                                   "~Map;") "~Map;" "computeIfAbsent"
                                                 "(~Object;~Function;)~Object;"
                                                 (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                                                   (dex-add-int (dex-mul-int 31 id) tint))
                                                 (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                                                   (:invoke-direct :self "lambda$bitmap$2"
                                                     "([I~Bitmap;I~Integer;)~Integer;") this pixels bm tint)))
                                             "~Integer;" "intValue" "()I")))
                                (let ((sx (dex-div-float (dex-sub-float dr dl) (dex-sub-float sr sl))))
                                  (let ((sy (dex-div-float (dex-sub-float db dt) (dex-sub-float sb st))))
                                    (java-self "push" this)
                                    (java-self "clip" this
                                      (dex-invoke-static "~Pdf;" "rect" "(FFFF)~String;" dl dt dr db) 0)
                                    (java-self "state" this
                                      (dex-div-int
                                        (dex-mul-int (if (dex-if-nez tint) (dex-ushr-int tint 24) 255)
                                          (dex-ushr-int (dex-iget p "~Pdf$Paint;" "color" "I") 24)) 255) 255)
                                    (let ((w (dex-mul-float
                                               (dex-int-to-float (dex-invoke-virtual bm "~Bitmap;" "getWidth"
                                                                   "()I")) sx)))
                                      (let ((h (dex-mul-float
                                                 (dex-int-to-float (dex-invoke-virtual bm "~Bitmap;"
                                                                     "getHeight" "()I")) sy)))
                                        (java-self "cm" this (java-array "[F" w (dex-int-to-float 0)
                                                               (dex-int-to-float 0) (dex-neg-float h)
                                                               (dex-sub-float dl (dex-mul-float sl sx))
                                                               (dex-add-float
                                                                 (dex-sub-float dt (dex-mul-float st sy)) h)))
                                        (dex-invoke-virtual
                                          (dex-invoke-virtual
                                            (dex-invoke-virtual (java-field "s") "~StringBuilder;" "append"
                                              "(~String;)~StringBuilder;" (dex-const-string "/Im"))
                                            "~StringBuilder;" "append" "(I)~StringBuilder;" image)
                                          "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                                          (dex-const-string (dex-utf16 32 68 111 10)))
                                        (java-self "pop" this))))))))))))))))))))
  (:method "lambda$gs$0" "(~Integer;)~Integer;" (x) (:private :synthetic)
    (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                   (dex-add-int
                     (dex-invoke-virtual (dex-iget-object (java-field "this$0") "~Pdf;" "alphas" "~TreeMap;")
                       "~TreeMap;" "size" "()I") 1))))
  (:method "lambda$glyphs$1" "(~Integer;)~Pdf$Font;" (h) (:private :static :synthetic)
    (let ((file (dex-invoke-static "~Text;" "file" "(I)[~Object;"
                  (dex-invoke-virtual h "~Integer;" "intValue" "()I"))))
      (when (dex-if-eqz file)
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "snx: PdfDocument: font " ("~Object;" h) " has no file"))))
      (java-return (java-new "~Pdf$Font;" "(~String;I)V" (dex-check-cast "~String;" (dex-aget-object file 0))
                     (dex-invoke-virtual (dex-check-cast "~Integer;" (dex-aget-object file 1)) "~Integer;"
                       "intValue" "()I")))))
  (:method "lambda$bitmap$2" "([I~Bitmap;I~Integer;)~Integer;" (pixels bm tint k) (:private :synthetic)
    (dex-invoke-interface (dex-iget-object (java-field "this$0") "~Pdf;" "images" "~List;") "~List;" "add"
      "(~Object;)Z" (dex-invoke-static "~Pdf;" "image" "([IIII)~Pdf$Image;" pixels
                      (dex-invoke-virtual bm "~Bitmap;" "getWidth" "()I")
                      (dex-invoke-virtual bm "~Bitmap;" "getHeight" "()I") tint))
    (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                   (dex-invoke-interface (dex-iget-object (java-field "this$0") "~Pdf;" "images" "~List;")
                     "~List;" "size" "()I")))))
(java-class "~Pdf$Paint;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~Pdf;")
  (:field "color" "I")
  (:field "style" "I")
  (:field "cap" "I")
  (:field "join" "I")
  (:field "blend" "I")
  (:field "filter" "I")
  (:field "filterColor" "I")
  (:field "filterBlend" "I")
  (:field "width" "F")
  (:field "miter" "F")
  (:field "phase" "F")
  (:field "dash" "[F")
  (:super-init "()V" () (:private :constructor)))
(java-class "~Pdf$Objects;"
  (:super "~Object;" :access (:private :static :final) :source t :outer "~Pdf;")
  (:field "bodies" "~ArrayList;" (:private :final))
  (:method "<init>" "()V" () (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "bodies" (java-new "~ArrayList;" "()V")))
  (:method "reserve" "()I" () ()
    (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "add" "(~Object;)Z" 0)
    (java-return (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "size" "()I")))
  (:method "set" "(I~String;)V" (ref body) ()
    (dex-check-cast "[B" (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "set" "(I~Object;)~Object;"
                           (dex-sub-int ref 1) (dex-invoke-virtual body "~String;" "getBytes" "(~Charset;)[B"
                                                 (dex-sget-object "~StandardCharsets;" "ISO_8859_1"
                                                   "~Charset;")))))
  (:method "add" "(~String;)I" (body) ()
    (let ((ref (java-self "reserve" this))) (java-self "set" this ref body) (java-return ref)))
  (:method "stream" "(~String;[B)I" (dictionary data) ()
    (let ((ref (java-self "reserve" this)))
      (java-self "setStream" this ref dictionary data)
      (java-return ref)))
  (:method "setStream" "(I~String;[B)V" (ref dictionary data) ()
    (let ((d (java-new "~Deflater;" "(I)V" (dex-sget "~Deflater;" "BEST_COMPRESSION" "I"))))
      (dex-invoke-virtual d "~Deflater;" "setInput" "([B)V" data)
      (dex-invoke-virtual d "~Deflater;" "finish" "()V")
      (let ((z (java-new "~ByteArrayOutputStream;" "()V")))
        (let ((buf (dex-new-array "[B" 65536)))
          (java-loop ((not (dex-if-nez (dex-invoke-virtual d "~Deflater;" "finished" "()Z"))))
            (dex-invoke-virtual z "~ByteArrayOutputStream;" "write" "([BII)V" buf 0
              (dex-invoke-virtual d "~Deflater;" "deflate" "([B)I" buf)))
          (dex-invoke-virtual d "~Deflater;" "end" "()V")
          (let ((body (java-new "~ByteArrayOutputStream;" "()V")))
            (let ((head (dex-invoke-virtual
                          (java-string "<< " ("~String;" dictionary) " /Filter /FlateDecode /Length "
                            ("I" (dex-invoke-virtual z "~ByteArrayOutputStream;" "size" "()I"))
                            ("~String;" (dex-const-string (dex-utf16 32 62 62 10 115 116 114 101 97 109 10))))
                          "~String;" "getBytes" "(~Charset;)[B"
                          (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;"))))
              (dex-invoke-virtual body "~ByteArrayOutputStream;" "write" "([BII)V" head 0
                (dex-array-length head))
              (dex-invoke-virtual body "~ByteArrayOutputStream;" "write" "([BII)V"
                (dex-invoke-virtual z "~ByteArrayOutputStream;" "toByteArray" "()[B") 0
                (dex-invoke-virtual z "~ByteArrayOutputStream;" "size" "()I"))
              (let ((tail (dex-invoke-virtual
                            (dex-const-string (dex-utf16 10 101 110 100 115 116 114 101 97 109)) "~String;"
                            "getBytes" "(~Charset;)[B"
                            (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;"))))
                (dex-invoke-virtual body "~ByteArrayOutputStream;" "write" "([BII)V" tail 0
                  (dex-array-length tail))
                (dex-check-cast "[B" (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "set"
                                       "(I~Object;)~Object;" (dex-sub-int ref 1)
                                       (dex-invoke-virtual body "~ByteArrayOutputStream;" "toByteArray" "()[B"))))))))))
  (:method "writeTo" "(~OutputStream;I)V" (out root) ()
    (let ((f (java-new "~ByteArrayOutputStream;" "()V")))
      (let ((header (dex-invoke-virtual
                      (dex-const-string (dex-utf16 37 80 68 70 45 49 46 52 10 37 226 227 207 211 10))
                      "~String;" "getBytes" "(~Charset;)[B"
                      (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;"))))
        (dex-invoke-virtual f "~ByteArrayOutputStream;" "write" "([BII)V" header 0 (dex-array-length header))
        (let ((offsets (dex-new-array "[J" (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "size"
                                             "()I"))))
          (let* ((i 0))
            (java-loop ((dex-if-lt i (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "size" "()I"))
                        (setq i (dex-add-int i 1)))
              (let* ((%array-3 offsets) (%index-4 i))
                (dex-aput-wide %array-3 %index-4
                  (dex-int-to-long (dex-invoke-virtual f "~ByteArrayOutputStream;" "size" "()I"))))
              (let ((head (dex-invoke-virtual
                            (java-string ("I" (dex-add-int i 1))
                              ("~String;" (dex-const-string (dex-utf16 32 48 32 111 98 106 10)))) "~String;"
                            "getBytes" "(~Charset;)[B"
                            (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;"))))
                (dex-invoke-virtual f "~ByteArrayOutputStream;" "write" "([BII)V" head 0
                  (dex-array-length head))
                (dex-invoke-virtual f "~ByteArrayOutputStream;" "write" "([BII)V"
                  (dex-check-cast "[B" (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "get"
                                         "(I)~Object;" i)) 0
                  (dex-array-length (dex-check-cast "[B" (dex-invoke-virtual (java-field "bodies")
                                                           "~ArrayList;" "get" "(I)~Object;" i))))
                (let ((end (dex-invoke-virtual (dex-const-string (dex-utf16 10 101 110 100 111 98 106 10))
                             "~String;" "getBytes" "(~Charset;)[B"
                             (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;"))))
                  (dex-invoke-virtual f "~ByteArrayOutputStream;" "write" "([BII)V" end 0
                    (dex-array-length end))))))
          (let ((xref (dex-int-to-long (dex-invoke-virtual f "~ByteArrayOutputStream;" "size" "()I"))))
            (let ((t% (dex-invoke-virtual
                        (dex-invoke-virtual
                          (java-new "~StringBuilder;" "(~String;)V"
                            (dex-const-string (dex-utf16 120 114 101 102 10 48 32))) "~StringBuilder;"
                          "append" "(I)~StringBuilder;"
                          (dex-add-int (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "size" "()I") 1))
                        "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                        (dex-const-string (dex-utf16 10 48 48 48 48 48 48 48 48 48 48 32 54 53 53 51 53 32 102
                                            32 10)))))
              (java-for-each (off "[J" offsets)
                (dex-invoke-virtual t% "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                  (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                    (dex-sget-object "~Locale;" "ROOT" "~Locale;")
                    (dex-const-string (dex-utf16 37 48 49 48 100 32 48 48 48 48 48 32 110 32 10))
                    (java-array "[~Object;" (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" off)))))
              (dex-invoke-virtual
                (dex-invoke-virtual
                  (dex-invoke-virtual
                    (dex-invoke-virtual
                      (dex-invoke-virtual
                        (dex-invoke-virtual
                          (dex-invoke-virtual t% "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                            (dex-const-string (dex-utf16 116 114 97 105 108 101 114 10 60 60 32 47 83 105 122
                                                101 32))) "~StringBuilder;" "append" "(I)~StringBuilder;"
                          (dex-add-int (dex-invoke-virtual (java-field "bodies") "~ArrayList;" "size" "()I") 1))
                        "~StringBuilder;" "append" "(~String;)~StringBuilder;" (dex-const-string " /Root "))
                      "~StringBuilder;" "append" "(I)~StringBuilder;" root) "~StringBuilder;" "append"
                    "(~String;)~StringBuilder;"
                    (dex-const-string (dex-utf16 32 48 32 82 32 62 62 10 115 116 97 114 116 120 114 101 102 10)))
                  "~StringBuilder;" "append" "(J)~StringBuilder;" xref) "~StringBuilder;" "append"
                "(~String;)~StringBuilder;" (dex-const-string (dex-utf16 10 37 37 69 79 70 10)))
              (let ((tail (dex-invoke-virtual
                            (dex-invoke-virtual t% "~StringBuilder;" "toString" "()~String;") "~String;"
                            "getBytes" "(~Charset;)[B"
                            (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;"))))
                (dex-invoke-virtual f "~ByteArrayOutputStream;" "write" "([BII)V" tail 0
                  (dex-array-length tail))
                (dex-invoke-virtual f "~ByteArrayOutputStream;" "writeTo" "(~OutputStream;)V" out)))))))))
(java-class "~Text;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "FILES" "~HashMap;" (:private :static :final))
  (:field "defaultFont" "I" (:private :static))
  (:super-init "()V" () (:private :constructor))
  (:method "loadFont" "(~String;I)I" (path index) (:public :static :synchronized)
    (let ((font (java-static "nativeLoadFont" path index)))
      (when (dex-if-nez font)
        (dex-check-cast "[~Object;"
          (dex-invoke-virtual (java-sget "FILES") "~HashMap;" "put" "(~Object;~Object;)~Object;"
            (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" font)
            (java-array "[~Object;" path (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" index)))))
      (java-return font)))
  (:todo "nativeLoadFont" "(~String;I)I" (path index) (:private :static :native))
  (:method "file" "(I)[~Object;" (font) (:public :static :synchronized)
    (java-return (dex-check-cast "[~Object;"
                   (dex-invoke-virtual (java-sget "FILES") "~HashMap;" "get" "(~Object;)~Object;"
                     (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" font)))))
  (:todo "metrics" "(IF[F)V" (font size out) (:public :static :native))
  (:todo "shape" "(IFFF[CIIIIZ[I[F[F[F)I"
    (font size scale-x letter-spacing text start count context-start context-end rtl glyphs positions advances
      total) (:public :static :native))
  (:todo "hasGlyph" "(II)Z" (font code-point) (:public :static :native))
  (:todo "bounds" "(IF[I[FI[F)V" (font size glyphs positions count out) (:public :static :native))
  (:method "defaultFont" "()I" () (:public :static :synchronized)
    (when (dex-if-eqz (java-sget "defaultFont"))
      (let ((dir (dex-invoke-static "~System;" "getProperty" "(~String;~String;)~String;"
                   (dex-const-string "snx.android.fonts") (dex-const-string "android-fonts"))))
        (java-sput "defaultFont" (java-static "loadFont"
                                   (dex-invoke-virtual
                                     (java-new "~File;" "(~String;~String;)V" dir
                                       (dex-const-string "NotoSansJP-Subset.ttf")) "~File;" "getPath"
                                     "()~String;") 0))
        (when (dex-if-eqz (java-sget "defaultFont"))
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (java-string "snx: no font in " ("~String;" dir)))))))
    (java-return (java-sget "defaultFont")))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "FILES" (java-new "~HashMap;" "()V"))))
(java-class "~TrueType;"
  (:super "~Object;" :access (:final) :source t)
  (:field "font" "~ByteBuffer;" (:private :final))
  (:field "tables" "~Map;" (:private :final))
  (:fields "I" (:final) "unitsPerEm" "xMin" "yMin" "xMax" "yMax" "ascent" "descent")
  (:fields "I" (:private :final) "glyphCount" "metricCount")
  (:field "longOffsets" "Z" (:private :final))
  (:method "<init>" "([BI)V" (file index) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "tables" (java-new "~TreeMap;" "()V"))
    (java-set-field "font" (dex-invoke-static "~ByteBuffer;" "wrap" "([B)~ByteBuffer;" file))
    (let ((directory 0))
      (when (dex-if-eq (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I" 0) 1953784678)
        (progn
          (when (or
                  (dex-if-ltz index)
                  (dex-if-ge index (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I" 8)))
            (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                         (java-string "snx: the font collection has "
                           ("I" (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I" 8))
                           " faces, not " ("I" index)))))
          (setq directory (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I"
                            (dex-add-int 12 (dex-mul-int 4 index))))))
      (let ((version (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I" directory)))
        (when (and (dex-if-ne version 65536) (dex-if-ne version 1953658213))
          (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                       (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                         (dex-sget-object "~Locale;" "ROOT" "~Locale;")
                         (dex-const-string
                           "snx: a PDF carries TrueType outlines; this font's version is 0x%08x (0x4f54544f is CFF)")
                         (java-array "[~Object;" (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                                                   version))))))
        (let ((count (dex-and-int
                       (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                         (dex-add-int directory 4)) 65535)))
          (let* ((i 0))
            (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
              (let ((at (dex-add-int (dex-add-int directory 12) (dex-mul-int 16 i))))
                (let ((tag (dex-new-array "[B" 4)))
                  (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "get" "(I[B)~ByteBuffer;" at tag)
                  (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "put"
                                         "(~Object;~Object;)~Object;"
                                         (java-new "~String;" "([B~Charset;)V" tag
                                           (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;"))
                                         (java-array "[I"
                                           (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt"
                                             "(I)I" (dex-add-int at 8))
                                           (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt"
                                             "(I)I" (dex-add-int at 12)))))))))
          (java-for-each (need "[~String;" (java-array "[~String;" (dex-const-string "head")
                                             (dex-const-string "hhea") (dex-const-string "hmtx")
                                             (dex-const-string "maxp") (dex-const-string "loca")
                                             (dex-const-string "glyf")))
            (when (not (dex-if-nez (dex-invoke-interface (java-field "tables") "~Map;" "containsKey"
                                     "(~Object;)Z" need)))
              (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                           (java-string "snx: the font has no " ("~String;" need) " table")))))
          (let ((head (dex-aget
                        (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                               "(~Object;)~Object;" (dex-const-string "head"))) 0)))
            (java-set-field "unitsPerEm"
              (dex-and-int
                (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S" (dex-add-int head 18))
                65535))
            (java-set-field "xMin" (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                     (dex-add-int head 36)))
            (java-set-field "yMin" (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                     (dex-add-int head 38)))
            (java-set-field "xMax" (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                     (dex-add-int head 40)))
            (java-set-field "yMax" (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                     (dex-add-int head 42)))
            (java-set-field "longOffsets"
              (b2i (dex-if-nez (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                 (dex-add-int head 50)))))
            (let ((hhea (dex-aget
                          (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                                 "(~Object;)~Object;" (dex-const-string "hhea"))) 0)))
              (java-set-field "ascent" (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort"
                                         "(I)S" (dex-add-int hhea 4)))
              (java-set-field "descent"
                (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S" (dex-add-int hhea 6)))
              (java-set-field "metricCount"
                (dex-and-int
                  (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                    (dex-add-int hhea 34)) 65535))
              (java-set-field "glyphCount"
                (dex-and-int
                  (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                    (dex-add-int
                      (dex-aget
                        (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                               "(~Object;)~Object;" (dex-const-string "maxp"))) 0) 4)) 65535))))))))
  (:method "advance" "(I)I" (glyph) ()
    (let ((hmtx (dex-aget
                  (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                         "(~Object;)~Object;" (dex-const-string "hmtx"))) 0)))
      (java-return (dex-and-int
                     (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                       (dex-add-int hmtx (dex-mul-int 4 (dex-invoke-static "~Math;" "min" "(II)I" glyph
                                                          (dex-sub-int (java-field "metricCount") 1))))) 65535))))
  (:method "name" "()~String;" () ()
    (let ((t% (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                     "(~Object;)~Object;" (dex-const-string "name")))))
      (when (dex-if-nez t%)
        (let ((count (dex-and-int
                       (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                         (dex-add-int (dex-aget t% 0) 2)) 65535)))
          (let ((strings (dex-add-int (dex-aget t% 0)
                           (dex-and-int
                             (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                               (dex-add-int (dex-aget t% 0) 4)) 65535))))
            (let* ((i 0))
              (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
                (let ((r (dex-add-int (dex-add-int (dex-aget t% 0) 6) (dex-mul-int 12 i))))
                  (let ((platform (dex-and-int
                                    (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S" r)
                                    65535)))
                    (let ((id (dex-and-int
                                (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                  (dex-add-int r 6)) 65535)))
                      (let ((length (dex-and-int
                                      (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                        (dex-add-int r 8)) 65535)))
                        (let ((offset (dex-and-int
                                        (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort"
                                          "(I)S" (dex-add-int r 10)) 65535)))
                          (when (dex-if-ne id 6) (return-from continue))
                          (let ((raw (dex-new-array "[B" length)))
                            (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "get" "(I[B)~ByteBuffer;"
                              (dex-add-int strings offset) raw)
                            (let ((s (java-new "~String;" "([B~Charset;)V" raw
                                       (if (dex-if-eq platform 1)
                                         (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;")
                                         (dex-sget-object "~StandardCharsets;" "UTF_16BE" "~Charset;")))))
                              (let ((clean (dex-invoke-virtual s "~String;" "replaceAll"
                                             "(~String;~String;)~String;" (dex-const-string "[^A-Za-z0-9-]")
                                             (dex-const-string ""))))
                                (when (not (dex-if-nez (dex-invoke-virtual clean "~String;" "isEmpty" "()Z")))
                                  (java-return clean)))))))))))))))
      (java-return (dex-const-string "Font"))))
  (:method "glyphStart" "(I)I" (glyph) (:private)
    (let ((loca (dex-aget
                  (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                         "(~Object;)~Object;" (dex-const-string "loca"))) 0)))
      (java-return (if (dex-if-nez (java-field "longOffsets"))
                     (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I"
                       (dex-add-int loca (dex-mul-int 4 glyph)))
                     (dex-mul-int 2 (dex-and-int
                                      (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                        (dex-add-int loca (dex-mul-int 2 glyph))) 65535))))))
  (:method "subset" "(~BitSet;)[B" (used) ()
    (let ((keep (dex-check-cast "~BitSet;" (dex-invoke-virtual used "~BitSet;" "clone" "()~Object;"))))
      (dex-invoke-virtual keep "~BitSet;" "set" "(I)V" 0)
      (let ((glyf (dex-aget
                    (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                           "(~Object;)~Object;" (dex-const-string "glyf"))) 0)))
        (let* ((grew 1))
          (java-loop ((dex-if-nez grew))
            (setq grew 0)
            (let* ((g (dex-invoke-virtual keep "~BitSet;" "nextSetBit" "(I)I" 0)))
              (java-loop ((and (dex-if-gez g) (dex-if-lt g (java-field "glyphCount")))
                          (setq g (dex-invoke-virtual keep "~BitSet;" "nextSetBit" "(I)I" (dex-add-int g 1))))
                (let ((start (java-self "glyphStart" this g)))
                  (let ((end (java-self "glyphStart" this (dex-add-int g 1))))
                    (when (or
                            (dex-if-lt (dex-sub-int end start) 10)
                            (dex-if-gez (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort"
                                          "(I)S" (dex-add-int glyf start))))
                      (return-from continue))
                    (let ((at (dex-add-int (dex-add-int glyf start) 10)))
                      (let* ((flags 32))
                        (java-loop ((dex-if-nez (dex-and-int flags 32)))
                          (setq flags (dex-and-int
                                        (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort"
                                          "(I)S" at) 65535))
                          (let ((component (dex-and-int
                                             (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort"
                                               "(I)S" (dex-add-int at 2)) 65535)))
                            (when (not (dex-if-nez (dex-invoke-virtual keep "~BitSet;" "get" "(I)Z" component)))
                              (progn
                                (dex-invoke-virtual keep "~BitSet;" "set" "(I)V" component)
                                (setq grew 1)))
                            (setq at (dex-add-int at (dex-add-int 4 (if (dex-if-nez (dex-and-int flags 1))
                                                                      4
                                                                      2))))
                            (if (dex-if-nez (dex-and-int flags 8))
                              (setq at (dex-add-int at 2))
                              (if (dex-if-nez (dex-and-int flags 64))
                                (setq at (dex-add-int at 4))
                                (when (dex-if-nez (dex-and-int flags 128)) (setq at (dex-add-int at 8)))))))))))))))
        (let ((glyphs (java-new "~ByteArrayOutputStream;" "()V")))
          (let ((loca (dex-invoke-static "~ByteBuffer;" "allocate" "(I)~ByteBuffer;"
                        (dex-mul-int 4 (dex-add-int (java-field "glyphCount") 1)))))
            (let* ((g-2 0))
              (java-loop ((dex-if-lt g-2 (java-field "glyphCount")) (setq g-2 (dex-add-int g-2 1)))
                (dex-invoke-virtual loca "~ByteBuffer;" "putInt" "(I)~ByteBuffer;"
                  (dex-invoke-virtual glyphs "~ByteArrayOutputStream;" "size" "()I"))
                (when (not (dex-if-nez (dex-invoke-virtual keep "~BitSet;" "get" "(I)Z" g-2)))
                  (return-from continue))
                (let ((start-2 (java-self "glyphStart" this g-2)))
                  (let ((end-2 (java-self "glyphStart" this (dex-add-int g-2 1))))
                    (let ((data (dex-new-array "[B" (dex-invoke-static "~Math;" "max" "(II)I" 0
                                                      (dex-sub-int end-2 start-2)))))
                      (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "get" "(I[B)~ByteBuffer;"
                        (dex-add-int glyf start-2) data)
                      (dex-invoke-virtual glyphs "~ByteArrayOutputStream;" "write" "([BII)V" data 0
                        (dex-array-length data))
                      (java-loop ((dex-if-nez (dex-and-int
                                                (dex-invoke-virtual glyphs "~ByteArrayOutputStream;" "size"
                                                  "()I") 3)))
                        (dex-invoke-virtual glyphs "~ByteArrayOutputStream;" "write" "(I)V" 0)))))))
            (dex-invoke-virtual loca "~ByteBuffer;" "putInt" "(I)~ByteBuffer;"
              (dex-invoke-virtual glyphs "~ByteArrayOutputStream;" "size" "()I"))
            (let ((out (java-new "~TreeMap;" "()V")))
              (java-for-each (tag "[~String;" (java-array "[~String;" (dex-const-string "head")
                                                (dex-const-string "hhea") (dex-const-string "hmtx")
                                                (dex-const-string "maxp") (dex-const-string "cvt ")
                                                (dex-const-string "fpgm") (dex-const-string "prep")))
                (let ((t% (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                                 "(~Object;)~Object;" tag))))
                  (when (dex-if-eqz t%) (return-from continue))
                  (let ((data-2 (dex-new-array "[B" (dex-aget t% 1))))
                    (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "get" "(I[B)~ByteBuffer;"
                      (dex-aget t% 0) data-2)
                    (dex-check-cast "[B" (dex-invoke-interface out "~Map;" "put" "(~Object;~Object;)~Object;"
                                           tag data-2)))))
              (dex-invoke-virtual
                (dex-invoke-virtual
                  (dex-invoke-static "~ByteBuffer;" "wrap" "([B)~ByteBuffer;"
                    (dex-check-cast "[B" (dex-invoke-interface out "~Map;" "get" "(~Object;)~Object;"
                                           (dex-const-string "head")))) "~ByteBuffer;" "putShort"
                  "(IS)~ByteBuffer;" 50 (dex-int-to-short 1)) "~ByteBuffer;" "putInt" "(II)~ByteBuffer;" 8 0)
              (dex-check-cast "[B" (dex-invoke-interface out "~Map;" "put" "(~Object;~Object;)~Object;"
                                     (dex-const-string "loca")
                                     (dex-invoke-virtual loca "~ByteBuffer;" "array" "()[B")))
              (dex-check-cast "[B" (dex-invoke-interface out "~Map;" "put" "(~Object;~Object;)~Object;"
                                     (dex-const-string "glyf")
                                     (dex-invoke-virtual glyphs "~ByteArrayOutputStream;" "toByteArray" "()[B")))
              (java-return (java-static "sfnt" out))))))))
  (:method "sfnt" "(~Map;)[B" (tables) (:private :static)
    (let ((count (dex-invoke-interface tables "~Map;" "size" "()I")))
      (let ((log (dex-sub-int 31 (dex-invoke-static "~Integer;" "numberOfLeadingZeros" "(I)I" count))))
        (let ((size (dex-add-int 12 (dex-mul-int 16 count))))
          (java-for-each (t% "~Collection;" (dex-invoke-interface tables "~Map;" "values" "()~Collection;")
                           :as "[B")
            (setq size (dex-add-int size (dex-and-int (dex-add-int (dex-array-length t%) 3) (dex-not-int 3)))))
          (let ((f (dex-invoke-static "~ByteBuffer;" "allocate" "(I)~ByteBuffer;" size)))
            (dex-invoke-virtual
              (dex-invoke-virtual
                (dex-invoke-virtual
                  (dex-invoke-virtual (dex-invoke-virtual f "~ByteBuffer;" "putInt" "(I)~ByteBuffer;" 65536)
                    "~ByteBuffer;" "putShort" "(S)~ByteBuffer;" (dex-int-to-short count)) "~ByteBuffer;"
                  "putShort" "(S)~ByteBuffer;" (dex-int-to-short (dex-shl-int 16 log))) "~ByteBuffer;"
                "putShort" "(S)~ByteBuffer;" (dex-int-to-short log)) "~ByteBuffer;" "putShort"
              "(S)~ByteBuffer;" (dex-int-to-short (dex-sub-int (dex-mul-int 16 count) (dex-shl-int 16 log))))
            (let ((offset (dex-add-int 12 (dex-mul-int 16 count))))
              (let ((at 12))
                (let ((head 0))
                  (java-for-each (e "~Set;" (dex-invoke-interface tables "~Map;" "entrySet" "()~Set;")
                                   :as "~Map$Entry;")
                    (let ((t%-2 (dex-check-cast "[B" (dex-invoke-interface e "~Map$Entry;" "getValue"
                                                       "()~Object;"))))
                      (when (dex-if-nez (dex-invoke-virtual
                                          (dex-check-cast "~String;"
                                            (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;"))
                                          "~String;" "equals" "(~Object;)Z" (dex-const-string "head")))
                        (setq head offset))
                      (dex-invoke-virtual f "~ByteBuffer;" "put" "(I[B)~ByteBuffer;" at
                        (dex-invoke-virtual
                          (dex-check-cast "~String;"
                            (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;")) "~String;"
                          "getBytes" "(~Charset;)[B"
                          (dex-sget-object "~StandardCharsets;" "ISO_8859_1" "~Charset;")))
                      (dex-invoke-virtual
                        (dex-invoke-virtual
                          (dex-invoke-virtual f "~ByteBuffer;" "putInt" "(II)~ByteBuffer;" (dex-add-int at 4)
                            (java-static "checksum" t%-2)) "~ByteBuffer;" "putInt" "(II)~ByteBuffer;"
                          (dex-add-int at 8) offset) "~ByteBuffer;" "putInt" "(II)~ByteBuffer;"
                        (dex-add-int at 12) (dex-array-length t%-2))
                      (dex-invoke-virtual f "~ByteBuffer;" "put" "(I[B)~ByteBuffer;" offset t%-2)
                      (setq offset (dex-add-int offset (dex-and-int (dex-add-int (dex-array-length t%-2) 3)
                                                         (dex-not-int 3))))
                      (setq at (dex-add-int at 16))))
                  (let ((file (dex-invoke-virtual f "~ByteBuffer;" "array" "()[B")))
                    (dex-invoke-virtual f "~ByteBuffer;" "putInt" "(II)~ByteBuffer;" (dex-add-int head 8)
                      (dex-sub-int -1313820742 (java-static "checksum" file)))
                    (java-return file))))))))))
  (:method "checksum" "([B)I" (data) (:private :static)
    (let ((sum 0))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-array-length data)) (setq i (dex-add-int i 4)))
          (let ((word 0))
            (let* ((k 0))
              (java-loop ((dex-if-lt k 4) (setq k (dex-add-int k 1)))
                (setq word (dex-or-int (dex-shl-int word 8)
                             (if (dex-if-lt (dex-add-int i k) (dex-array-length data))
                               (dex-and-int (dex-aget-byte data (dex-add-int i k)) 255)
                               0)))))
            (setq sum (dex-add-int sum word)))))
      (java-return sum)))
  (:method "codePoints" "()~Map;" () (:private)
    (let ((of (java-new "~TreeMap;" "()V")))
      (let ((t% (dex-check-cast "[I" (dex-invoke-interface (java-field "tables") "~Map;" "get"
                                       "(~Object;)~Object;" (dex-const-string "cmap")))))
        (when (dex-if-eqz t%) (java-return of))
        (let ((count (dex-and-int
                       (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                         (dex-add-int (dex-aget t% 0) 2)) 65535)))
          (let ((best -1))
            (let ((best-format 0))
              (let* ((i 0))
                (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
                  (let ((r (dex-add-int (dex-add-int (dex-aget t% 0) 4) (dex-mul-int 8 i))))
                    (let ((platform (dex-and-int
                                      (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                        r) 65535)))
                      (let ((encoding (dex-and-int
                                        (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort"
                                          "(I)S" (dex-add-int r 2)) 65535)))
                        (let ((sub (dex-add-int (dex-aget t% 0)
                                     (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I"
                                       (dex-add-int r 4)))))
                          (let ((format (dex-and-int
                                          (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort"
                                            "(I)S" sub) 65535)))
                            (let ((unicode (b2i (or
                                                  (dex-if-eqz platform)
                                                  (and
                                                    (dex-if-eq platform 3)
                                                    (or (dex-if-eq encoding 1) (dex-if-eq encoding 10)))))))
                              (when (and
                                      (dex-if-nez unicode)
                                      (or
                                        (dex-if-eq format 12)
                                        (and (dex-if-eq format 4) (dex-if-ne best-format 12))))
                                (progn (setq best sub) (setq best-format format)))))))))))
              (when (dex-if-ltz best) (java-return of))
              (if (dex-if-eq best-format 12)
                (let ((groups (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I"
                                (dex-add-int best 12))))
                  (let* ((i-2 0))
                    (java-loop ((dex-if-lt i-2 groups) (setq i-2 (dex-add-int i-2 1)))
                      (let ((g (dex-add-int (dex-add-int best 16) (dex-mul-int 12 i-2))))
                        (let ((first (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I" g)))
                          (let ((last (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt" "(I)I"
                                        (dex-add-int g 4))))
                            (let ((glyph (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getInt"
                                           "(I)I" (dex-add-int g 8))))
                              (let* ((c first))
                                (java-loop ((and (dex-if-le c last) (dex-if-lt (dex-sub-int c first) 1114112))
                                            (setq c (dex-add-int c 1)))
                                  (dex-check-cast "~Integer;"
                                    (dex-invoke-interface of "~Map;" "putIfAbsent"
                                      "(~Object;~Object;)~Object;"
                                      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                                        (dex-sub-int (dex-add-int glyph c) first))
                                      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" c))))))))))))
                (let ((segments (dex-div-int
                                  (dex-and-int
                                    (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort" "(I)S"
                                      (dex-add-int best 6)) 65535) 2)))
                  (let ((ends (dex-add-int best 14)))
                    (let ((starts (dex-add-int (dex-add-int ends (dex-mul-int 2 segments)) 2)))
                      (let ((deltas (dex-add-int starts (dex-mul-int 2 segments))))
                        (let ((offsets (dex-add-int deltas (dex-mul-int 2 segments))))
                          (let* ((i-3 0))
                            (java-loop ((dex-if-lt i-3 segments) (setq i-3 (dex-add-int i-3 1)))
                              (let ((end (dex-and-int
                                           (dex-invoke-virtual (java-field "font") "~ByteBuffer;" "getShort"
                                             "(I)S" (dex-add-int ends (dex-mul-int 2 i-3))) 65535)))
                                (let ((start (dex-and-int
                                               (dex-invoke-virtual (java-field "font") "~ByteBuffer;"
                                                 "getShort" "(I)S" (dex-add-int starts (dex-mul-int 2 i-3)))
                                               65535)))
                                  (let ((delta (dex-invoke-virtual (java-field "font") "~ByteBuffer;"
                                                 "getShort" "(I)S" (dex-add-int deltas (dex-mul-int 2 i-3)))))
                                    (let ((offset (dex-and-int
                                                    (dex-invoke-virtual (java-field "font") "~ByteBuffer;"
                                                      "getShort" "(I)S" (dex-add-int offsets (dex-mul-int 2
                                                                                               i-3))) 65535)))
                                      (let* ((c-2 start))
                                        (java-loop ((and (dex-if-le c-2 end) (dex-if-ne c-2 65535))
                                                    (setq c-2 (dex-add-int c-2 1)))
                                          (let ((glyph-2 0))
                                            (if (dex-if-eqz offset)
                                              (setq glyph-2 (dex-and-int (dex-add-int c-2 delta) 65535))
                                              (progn
                                                (setq glyph-2 (dex-and-int
                                                                (dex-invoke-virtual (java-field "font")
                                                                  "~ByteBuffer;" "getShort" "(I)S"
                                                                  (dex-add-int
                                                                    (dex-add-int
                                                                      (dex-add-int offsets (dex-mul-int 2 i-3))
                                                                      offset) (dex-mul-int 2 (dex-sub-int c-2
                                                                                               start)))) 65535))
                                                (when (dex-if-nez glyph-2)
                                                  (setq glyph-2 (dex-and-int (dex-add-int glyph-2 delta) 65535)))))
                                            (when (dex-if-nez glyph-2)
                                              (dex-check-cast "~Integer;"
                                                (dex-invoke-interface of "~Map;" "putIfAbsent"
                                                  "(~Object;~Object;)~Object;"
                                                  (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                                                    glyph-2) (dex-invoke-static "~Integer;" "valueOf"
                                                               "(I)~Integer;" c-2)))))))))))))))))))
              (java-return of)))))))
  (:method "toUnicode" "(~BitSet;)~String;" (used) ()
    (let ((of (java-self "codePoints" this)))
      (let ((s (java-new "~StringBuilder;" "(~String;)V"
                 (dex-const-string (dex-utf16 47 67 73 68 73 110 105 116 32 47 80 114 111 99 83 101 116 32 102
                                     105 110 100 114 101 115 111 117 114 99 101 32 98 101 103 105 110 10 49 50
                                     32 100 105 99 116 32 98 101 103 105 110 10 98 101 103 105 110 99 109 97
                                     112 10 47 67 73 68 83 121 115 116 101 109 73 110 102 111 32 60 60 32 47
                                     82 101 103 105 115 116 114 121 32 40 65 100 111 98 101 41 32 47 79 114
                                     100 101 114 105 110 103 32 40 85 67 83 41 32 47 83 117 112 112 108 101
                                     109 101 110 116 32 48 32 62 62 32 100 101 102 10 47 67 77 97 112 78 97
                                     109 101 32 47 65 100 111 98 101 45 73 100 101 110 116 105 116 121 45 85
                                     67 83 32 100 101 102 10 47 67 77 97 112 84 121 112 101 32 50 32 100 101
                                     102 10 49 32 98 101 103 105 110 99 111 100 101 115 112 97 99 101 114 97
                                     110 103 101 10 60 48 48 48 48 62 32 60 102 102 102 102 62 10 101 110 100
                                     99 111 100 101 115 112 97 99 101 114 97 110 103 101 10)))))
        (let ((chars (java-new "~StringBuilder;" "()V")))
          (let ((n 0))
            (let* ((g (dex-invoke-virtual used "~BitSet;" "nextSetBit" "(I)I" 0)))
              (java-loop ((dex-if-gez g)
                          (setq g (dex-invoke-virtual used "~BitSet;" "nextSetBit" "(I)I" (dex-add-int g 1))))
                (let ((c (dex-check-cast "~Integer;"
                           (dex-invoke-interface of "~Map;" "get" "(~Object;)~Object;"
                             (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" g)))))
                  (when (dex-if-eqz c) (return-from continue))
                  (let ((hex (java-new "~StringBuilder;" "()V")))
                    (java-for-each (u "[C" (dex-invoke-static "Ljava/lang/Character;" "toChars" "(I)[C"
                                             (dex-invoke-virtual c "~Integer;" "intValue" "()I")))
                      (dex-invoke-virtual hex "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                        (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                          (dex-sget-object "~Locale;" "ROOT" "~Locale;") (dex-const-string "%04x")
                          (java-array "[~Object;" (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" u)))))
                    (dex-invoke-virtual chars "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                      (dex-invoke-static "~String;" "format" "(~Locale;~String;[~Object;)~String;"
                        (dex-sget-object "~Locale;" "ROOT" "~Locale;")
                        (dex-const-string (dex-utf16 60 37 48 52 120 62 32 60 37 115 62 10))
                        (java-array "[~Object;" (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" g) hex)))
                    (when (dex-if-eq (setq n (dex-add-int n 1)) 100)
                      (progn
                        (dex-invoke-virtual
                          (dex-invoke-virtual
                            (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                              (dex-const-string (dex-utf16 49 48 48 32 98 101 103 105 110 98 102 99 104 97 114
                                                  10))) "~StringBuilder;" "append"
                            "(~CharSequence;)~StringBuilder;" chars) "~StringBuilder;" "append"
                          "(~String;)~StringBuilder;"
                          (dex-const-string (dex-utf16 101 110 100 98 102 99 104 97 114 10)))
                        (dex-invoke-virtual chars "~StringBuilder;" "setLength" "(I)V" 0)
                        (setq n 0)))))))
            (when (dex-if-gtz n)
              (dex-invoke-virtual
                (dex-invoke-virtual
                  (dex-invoke-virtual (dex-invoke-virtual s "~StringBuilder;" "append" "(I)~StringBuilder;" n)
                    "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                    (dex-const-string (dex-utf16 32 98 101 103 105 110 98 102 99 104 97 114 10)))
                  "~StringBuilder;" "append" "(~CharSequence;)~StringBuilder;" chars) "~StringBuilder;"
                "append" "(~String;)~StringBuilder;"
                (dex-const-string (dex-utf16 101 110 100 98 102 99 104 97 114 10))))
            (java-return (dex-invoke-virtual
                           (dex-invoke-virtual s "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                             (dex-const-string (dex-utf16 101 110 100 99 109 97 112 10 67 77 97 112 78 97 109
                                                 101 32 99 117 114 114 101 110 116 100 105 99 116 32 47 67 77
                                                 97 112 32 100 101 102 105 110 101 114 101 115 111 117 114 99
                                                 101 32 112 111 112 10 101 110 100 10 101 110 100 10)))
                           "~StringBuilder;" "toString" "()~String;"))))))))
(java-class "~Audio;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("PAUSE" 0) ("RESUME" 1) ("STOP" 2) ("VOLUME" 3) ("LOOPS" 4) ("RATE" 5) ("SEEK" 6))
  (:field "watched" "~Map;" (:private :static :final))
  (:field "watcher" "~Thread;" (:private :static))
  (:super-init "()V" () (:private :constructor))
  (:todo "nativeLoad" "([B)J" (data) (:public :static :native))
  (:todo "nativeUnload" "(J)V" (sound) (:public :static :native))
  (:todo "nativePlay" "(JFFIF)I" (sound left right loops rate) (:public :static :native))
  (:todo "nativeOpen" "([B[J)I" (data duration) (:public :static :native))
  (:todo "nativeSet" "(IIDD)V" (voice what x y) (:public :static :native))
  (:todo "nativePosition" "(I[Z)J" (voice completed) (:public :static :native))
  (:method "set" "(IIDD)V" (voice what x y) (:public :static)
    (when (dex-if-nez voice) (java-static "nativeSet" voice what x y)))
  (:method "set" "(II)V" (voice what) (:public :static)
    (dex-invoke-static :self "set" "(IIDD)V" voice what (dex-int-to-double 0) (dex-int-to-double 0)))
  (:method "volume" "(F)F" (v) (:public :static)
    (java-return (if (dex-if-ltz (dex-cmpg-float v (dex-int-to-float 0)))
                   (dex-int-to-float 0)
                   (if (dex-if-gtz (dex-cmpl-float v (dex-int-to-float 1))) (dex-int-to-float 1) v))))
  (:method "read" "(~InputStream;)[B" (in) (:public :static)
    (dex-try-with ((s in)) (java-return (dex-invoke-virtual s "~InputStream;" "readAllBytes" "()[B"))))
  (:method "read" "(~String;)[B" (path) (:public :static)
    (java-return (dex-invoke-static "~Files;" "readAllBytes" "(~Path;)[B"
                   (dex-invoke-static "~Path;" "of" "(~String;[~String;)~Path;" path (java-array "[~String;")))))
  (:method "read" "(~Context;I)[B" (context res-id) (:public :static)
    (java-return (dex-invoke-static :self "read" "(~InputStream;)[B"
                   (dex-invoke-virtual (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
                     "~Resources;" "openRawResource" "(I)~InputStream;" res-id))))
  (:method "read" "(~FileDescriptor;JJ)[B" (fd offset length) (:public :static)
    (let ((channel (dex-invoke-virtual (java-new "~FileInputStream;" "(~FileDescriptor;)V" fd)
                     "~FileInputStream;" "getChannel" "()~FileChannel;")))
      (let ((end (dex-invoke-virtual channel "~FileChannel;" "size" "()J")))
        (let ((n (if (or
                       (or
                         (dex-if-ltz (dex-cmp-long length (dex-int-to-long 0)))
                         (dex-if-gtz (dex-cmp-long (dex-add-long offset length) end)))
                       (dex-if-ltz (dex-cmp-long (dex-add-long offset length) (dex-int-to-long 0))))
                   (dex-sub-long end offset)
                   length)))
          (when (or
                  (dex-if-ltz (dex-cmp-long n (dex-int-to-long 0)))
                  (dex-if-gtz (dex-cmp-long n (dex-int-to-long (dex-sub-int
                                                                 (dex-sget "~Integer;" "MAX_VALUE" "I") 8)))))
            (dex-throw (java-new "~IOException;" "(~String;)V" (dex-const-string "bad source range"))))
          (let ((b (dex-invoke-static "~ByteBuffer;" "allocate" "(I)~ByteBuffer;" (dex-long-to-int n))))
            (java-loop ((and
                          (dex-if-nez (dex-invoke-virtual b "~ByteBuffer;" "hasRemaining" "()Z"))
                          (dex-if-gtz (dex-invoke-virtual channel "~FileChannel;" "read" "(~ByteBuffer;J)I" b
                                        (dex-add-long offset (dex-int-to-long (dex-invoke-virtual b
                                                                                "~ByteBuffer;" "position"
                                                                                "()I"))))))))
            (java-return (dex-invoke-virtual b "~ByteBuffer;" "array" "()[B")))))))
  (:method "read" "(~Context;~Uri;)[B" (context uri) (:public :static)
    (let ((scheme (dex-invoke-virtual uri "~Uri;" "getScheme" "()~String;")))
      (when (or
              (dex-if-eqz scheme)
              (dex-if-nez (dex-invoke-virtual (dex-const-string "file") "~String;" "equals" "(~Object;)Z"
                            scheme)))
        (java-return (dex-invoke-static :self "read" "(~String;)[B"
                       (dex-invoke-virtual uri "~Uri;" "getPath" "()~String;"))))
      (when (dex-if-nez (dex-invoke-virtual (dex-const-string "android.resource") "~String;" "equals"
                          "(~Object;)Z" scheme))
        (let ((parts (dex-invoke-virtual uri "~Uri;" "getPathSegments" "()~List;")))
          (let ((pkg (dex-invoke-virtual uri "~Uri;" "getAuthority" "()~String;")))
            (let ((id 0))
              (if (dex-if-eq (dex-invoke-interface parts "~List;" "size" "()I") 1)
                (dex-try
                  (setq id (dex-invoke-static "~Integer;" "parseInt" "(~String;)I"
                             (dex-check-cast "~String;"
                               (dex-invoke-interface parts "~List;" "get" "(I)~Object;" 0))))
                  (:catch ("Ljava/lang/NumberFormatException;") e (setq id 0)))
                (when (dex-if-eq (dex-invoke-interface parts "~List;" "size" "()I") 2)
                  (setq id (dex-invoke-virtual
                             (dex-invoke-virtual context "~Context;" "getResources" "()~Resources;")
                             "~Resources;" "getIdentifier" "(~String;~String;~String;)I"
                             (dex-check-cast "~String;"
                               (dex-invoke-interface parts "~List;" "get" "(I)~Object;" 1))
                             (dex-check-cast "~String;"
                               (dex-invoke-interface parts "~List;" "get" "(I)~Object;" 0)) pkg))))
              (when (dex-if-eqz id)
                (dex-throw (java-new "~IOException;" "(~String;)V"
                             (java-string "no resource for " ("~Object;" uri)))))
              (java-return (dex-invoke-static :self "read" "(~Context;I)[B" context id))))))
      (java-return (dex-invoke-static :self "read" "(~InputStream;)[B"
                     (dex-invoke-virtual
                       (dex-invoke-virtual context "~Context;" "getContentResolver" "()~ContentResolver;")
                       "~ContentResolver;" "openInputStream" "(~Uri;)~InputStream;" uri)))))
  (:method "watch" "(I~Runnable;)V" (voice on-end) (:public :static :synchronized)
    (when (dex-if-eqz voice) (java-return))
    (dex-check-cast "~Runnable;"
      (dex-invoke-interface (java-sget "watched") "~Map;" "put" "(~Object;~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" voice) on-end))
    (when (dex-if-eqz (java-sget "watcher"))
      (progn
        (java-sput "watcher" (java-new "~Thread;" "(~Runnable;~String;)V"
                               (dex-invoke-custom "~Runnable;" "run" "()V"
                                 (:invoke-static :self "watchLoop" "()V")) (dex-const-string "snx-audio")))
        (dex-invoke-virtual (java-sget "watcher") "~Thread;" "setDaemon" "(Z)V" 1)
        (dex-invoke-virtual (java-sget "watcher") "~Thread;" "start" "()V"))))
  (:method "unwatch" "(I)V" (voice) (:public :static :synchronized)
    (dex-check-cast "~Runnable;"
      (dex-invoke-interface (java-sget "watched") "~Map;" "remove" "(~Object;)~Object;"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" voice))))
  (:method "watchLoop" "()V" () (:private :static)
    (let ((completed (dex-new-array "[Z" 1)))
      (java-loop (t)
        (let ((now 0))
          (let ((%monitor-3 (dex-const-class :self)))
            (dex-monitor-enter %monitor-3)
            (unwind-protect
              (setq now (java-new "~HashMap;" "(~Map;)V" (java-sget "watched")))
              (dex-monitor-exit %monitor-3)))
          (java-for-each (e "~Set;" (dex-invoke-interface now "~Map;" "entrySet" "()~Set;") :as "~Map$Entry;")
            (let* ((%array-6 completed) (%index-7 0)) (dex-aput-boolean %array-6 %index-7 0))
            (let ((position (java-static "nativePosition"
                              (dex-invoke-virtual
                                (dex-check-cast "~Integer;"
                                  (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;")) "~Integer;"
                                "intValue" "()I") completed)))
              (when (dex-if-nez (dex-aget-boolean completed 0))
                (dex-invoke-interface
                  (dex-check-cast "~Runnable;" (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;"))
                  "~Runnable;" "run" "()V"))
              (when (dex-if-ltz (dex-cmp-long position (dex-int-to-long 0)))
                (java-static "unwatch" (dex-invoke-virtual
                                         (dex-check-cast "~Integer;"
                                           (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;"))
                                         "~Integer;" "intValue" "()I")))))
          (dex-try
            (dex-invoke-static "~Thread;" "sleep" "(J)V" (dex-int-to-long 20))
            (:catch ("~InterruptedException;") e-2 (java-return)))))))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "watched" (java-new "~HashMap;" "()V"))))
(java-class "~NativeBridge;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "loaded" "~HashSet;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "load" "(~String;)V" (path) (:public :static :synchronized)
    (when (dex-if-nez (dex-invoke-virtual (java-sget "loaded") "~HashSet;" "contains" "(~Object;)Z" path))
      (java-return))
    (let ((error (dex-invoke-static :self "nativeLoad" "(~String;)~String;" path)))
      (when (dex-if-nez error) (dex-throw (java-new "~UnsatisfiedLinkError;" "(~String;)V" error)))
      (dex-invoke-virtual (java-sget "loaded") "~HashSet;" "add" "(~Object;)Z" path)))
  (:todo "isSystemLibrary" "(~String;)Z" (name) (:public :static :native))
  (:method "nativeLoad" "(~String;)~String;" (path) (:private :static)
    (java-return (dex-invoke-static :self "nativeLoad" "(~String;~String;)~String;" path
                   (dex-invoke-static "~Apk;" "libraryDir" "()~String;"))))
  (:todo "nativeLoad" "(~String;~String;)~String;" (path library-dir) (:private :static :native))
  (:todo "invokeJ" "(~String;~Object;[J[~Object;)J" (key self prims refs) (:public :static :native))
  (:todo "invokeL" "(~String;~Object;[J[~Object;)~Object;" (key self prims refs) (:public :static :native))
  (:todo "invokeV" "(~String;~Object;[J[~Object;)V" (key self prims refs) (:public :static :native))
  (:todo "allocateGuest" "(I[J)~ByteBuffer;" (capacity address) (:public :static :native))
  (:todo "freeGuest" "(J)V" (address) (:public :static :native))
  (:todo "activityCreate" "(~Object;~String;~String;~String;I)J"
    (activity function internal-path external-path sdk) (:public :static :native))
  (:todo "activityCall" "(JIJ)V" (activity callback argument) (:public :static :native))
  (:stub "inputQueueNew" "()J" (:public :static :native))
  (:todo "inputQueueMotion" "(JIIIIIIIJJFF[I[I[F)V"
    (queue device source action flags meta buttons edges down-nanos event-nanos x-precision y-precision ids
      tools axes) (:public :static :native))
  (:todo "inputQueueKey" "(JIIIIIIIIJJ)V"
    (queue device source action flags key-code scan-code meta repeat down-nanos event-nanos)
    (:public :static :native))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "loaded" (java-new "~HashSet;" "()V"))))
(java-class "~OfflineResolver;"
  (:super "Ljava/net/spi/InetAddressResolverProvider;" :access (:public :final) :source t)
  (:super-init "()V" ())
  (:method "get" "(Ljava/net/spi/InetAddressResolverProvider$Configuration;)~InetAddressResolver;"
      (configuration) (:public)
    (let ((builtin (dex-invoke-interface configuration
                     "Ljava/net/spi/InetAddressResolverProvider$Configuration;" "builtinResolver"
                     "()~InetAddressResolver;")))
      (let ((online (dex-invoke-static "~Network;" "online" "()Z")))
        (java-return (java-new "~OfflineResolver$1;" "(~OfflineResolver;Z~InetAddressResolver;)V" this online
                       builtin)))))
  (:method "name" "()~String;" () (:public) (java-return (dex-const-string "scarletnx-offline")))
  (:method "hosts" "(~String;~InetAddressResolver$LookupPolicy;)~Stream;" (host policy) (:static)
    (let ((v4 (dex-invoke-virtual host "~String;" "equalsIgnoreCase" "(~String;)Z"
                (dex-const-string "localhost"))))
      (when (and
              (not (dex-if-nez v4))
              (not (dex-if-nez (dex-invoke-virtual host "~String;" "equalsIgnoreCase" "(~String;)Z"
                                 (dex-const-string "ip6-localhost")))))
        (java-return 0))
      (let ((family (if (dex-if-nez v4)
                      (dex-sget "~InetAddressResolver$LookupPolicy;" "IPV4" "I")
                      (dex-sget "~InetAddressResolver$LookupPolicy;" "IPV6" "I"))))
        (when (dex-if-eqz (dex-and-int
                            (dex-invoke-virtual policy "~InetAddressResolver$LookupPolicy;" "characteristics"
                              "()I") family))
          (dex-throw (java-new "~UnknownHostException;" "(~String;)V"
                       (java-string ("~String;" host)
                         ": Android's /etc/hosts gives it no address of the family asked"))))
        (let ((address (if (dex-if-nez v4)
                         (java-array "[B" 127 0 0 1)
                         (java-array "[B" 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 1))))
          (java-return (dex-invoke-static "~Stream;" "of" "(~Object;)~Stream;"
                         (dex-invoke-static "~InetAddress;" "getByAddress" "(~String;[B)~InetAddress;" host
                           address))))))))
(java-class "~OfflineResolver$1;"
  (:super "~Object;" :interfaces ("~InetAddressResolver;") :source t)
  (:field "this$0" "~OfflineResolver;" (:final :synthetic))
  (:field "val$online" "Z" (:final :synthetic))
  (:field "val$builtin" "~InetAddressResolver;" (:final :synthetic))
  (:method "<init>" "(~OfflineResolver;Z~InetAddressResolver;)V" (%outer online builtin) (:constructor)
    (java-set-field "this$0" %outer)
    (java-set-field "val$online" online)
    (java-set-field "val$builtin" builtin)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "lookupByName" "(~String;~InetAddressResolver$LookupPolicy;)~Stream;" (host policy) (:public)
    (let ((device (dex-invoke-static "~OfflineResolver;" "hosts"
                    "(~String;~InetAddressResolver$LookupPolicy;)~Stream;" host policy)))
      (when (dex-if-nez device) (java-return device))
      (when (dex-if-nez (java-field "val$online"))
        (java-return (dex-invoke-interface (java-field "val$builtin") "~InetAddressResolver;" "lookupByName"
                       "(~String;~InetAddressResolver$LookupPolicy;)~Stream;" host policy)))
      (when (dex-if-nez (dex-invoke-static "~Network;" "local" "(~String;)Z" host))
        (java-return (dex-invoke-interface (java-field "val$builtin") "~InetAddressResolver;" "lookupByName"
                       "(~String;~InetAddressResolver$LookupPolicy;)~Stream;" host policy)))
      (dex-throw (java-new "~UnknownHostException;" "(~String;)V"
                   (java-string ("~String;" host) ": the network is off (ScarletNX's Network setting)")))))
  (:method "lookupByAddress" "([B)~String;" (addr) (:public)
    (when (dex-if-nez (java-field "val$online"))
      (java-return (dex-invoke-interface (java-field "val$builtin") "~InetAddressResolver;" "lookupByAddress"
                     "([B)~String;" addr)))
    (dex-throw (java-new "~UnknownHostException;" "(~String;)V"
                 (dex-const-string "the network is off (ScarletNX's Network setting)")))))
(java-class "~Egl10;"
  (:super "~Object;" :interfaces ("~EGL11;") :access (:public :final) :source t)
  (:field "objects" "~HashMap;" (:private :static :final))
  (:super-init "()V" ())
  (:method "object" "(J~LongFunction;)~Object;" (h make) (:private :static :synchronized)
    (when (dex-if-eqz (dex-cmp-long h (dex-int-to-long 0))) (java-return 0))
    (java-return (dex-invoke-virtual (java-sget "objects") "~HashMap;" "computeIfAbsent"
                   "(~Object;~Function;)~Object;" (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" h)
                   (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                     (:invoke-static :self "lambda$object$0" "(~LongFunction;~Long;)~Object;") make))))
  (:method "forget" "(J)V" (h) (:private :static :synchronized)
    (dex-invoke-virtual (java-sget "objects") "~HashMap;" "remove" "(~Object;)~Object;"
      (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" h)))
  (:method "h" "(~EGLDisplay;)J" (d) (:private :static)
    :form
    (let ((x 0))
      (block method
        (java-return (if (java-instance x "~Egl10$Display;" d)
                       (dex-iget-wide x "~Egl10$Display;" "h" "J")
                       (dex-int-to-long 0))))))
  (:method "h" "(~EGLConfig;)J" (c) (:private :static)
    :form
    (let ((x 0))
      (block method
        (java-return (if (java-instance x "~Egl10$Config;" c)
                       (dex-iget-wide x "~Egl10$Config;" "h" "J")
                       (dex-int-to-long 0))))))
  (:method "h" "(~EGLSurface;)J" (s) (:private :static)
    :form
    (let ((x 0))
      (block method
        (java-return (if (java-instance x "~Egl10$Surface;" s)
                       (dex-iget-wide x "~Egl10$Surface;" "h" "J")
                       (dex-int-to-long 0))))))
  (:method "h" "(~EGLContext;)J" (c) (:private :static)
    :form
    (let ((x 0))
      (block method
        (java-return (if (java-instance x "~Egl10$Context;" c)
                       (dex-iget-wide x "~Egl10$Context;" "h" "J")
                       (dex-int-to-long 0))))))
  (:method "eglGetDisplay" "(~Object;)~EGLDisplay;" (native_display) (:public)
    (java-return (dex-check-cast "~Egl10$Display;"
                   (java-static "object" (java-static "nativeDisplay")
                     (dex-invoke-custom "~LongFunction;" "apply" "(J)~Object;"
                       (:new-instance "~Egl10$Display;" "<init>" "(J)V"))))))
  (:method "eglInitialize" "(~EGLDisplay;[I)Z" (display major_minor) (:public)
    (java-return (java-static "nativeInitialize" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                   major_minor)))
  (:method "eglTerminate" "(~EGLDisplay;)Z" (display) (:public)
    (java-return (java-static "nativeTerminate" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display))))
  (:method "eglQueryString" "(~EGLDisplay;I)~String;" (display name) (:public)
    (java-return (java-static "nativeQueryString" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display) name)))
  (:method "eglGetError" "()I" () (:public) (java-return (java-static "nativeError")))
  (:method "eglChooseConfig" "(~EGLDisplay;[I[~EGLConfig;I[I)Z"
      (display attrib_list configs config_size num_config) (:public)
    (when (or
            (dex-if-eqz num_config)
            (and (dex-if-nez configs) (dex-if-lt (dex-array-length configs) config_size)))
      (dex-throw (java-new "~IllegalArgumentException;" "()V")))
    (let ((found (dex-new-array "[J" (if (dex-if-nez configs) config_size 0))))
      (let ((n (java-static "nativeChooseConfig" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                 attrib_list (if (dex-if-nez configs) found 0))))
        (when (dex-if-ltz n) (java-return 0))
        (let* ((%array-1 num_config) (%index-2 0)) (dex-aput %array-1 %index-2 n))
        (let* ((i 0))
          (java-loop ((and
                        (dex-if-nez configs)
                        (dex-if-lt i (dex-invoke-static "~Math;" "min" "(II)I" n config_size)))
                      (setq i (dex-add-int i 1)))
            (let* ((%array-5 configs) (%index-6 i))
              (dex-aput-object %array-5 %index-6
                (dex-check-cast "~Egl10$Config;"
                  (java-static "object" (dex-aget-wide found i)
                    (dex-invoke-custom "~LongFunction;" "apply" "(J)~Object;"
                      (:new-instance "~Egl10$Config;" "<init>" "(J)V"))))))))
        (java-return 1))))
  (:method "eglGetConfigs" "(~EGLDisplay;[~EGLConfig;I[I)Z" (display configs config_size num_config) (:public)
    (java-return (java-self "eglChooseConfig" this display
                   (java-array "[I" (dex-sget "~EGL10;" "EGL_NONE" "I")) configs config_size num_config)))
  (:method "eglGetConfigAttrib" "(~EGLDisplay;~EGLConfig;I[I)Z" (display config attribute value) (:public)
    (java-return (java-static "nativeConfigAttrib" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                   (dex-invoke-static :self "h" "(~EGLConfig;)J" config) attribute value)))
  (:method "eglCreateContext" "(~EGLDisplay;~EGLConfig;~EGLContext;[I)~EGLContext;"
      (display config share_context attrib_list) (:public)
    (java-return (dex-check-cast "~Egl10$Context;"
                   (java-static "object"
                     (java-static "nativeCreateContext"
                       (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                       (dex-invoke-static :self "h" "(~EGLConfig;)J" config)
                       (dex-invoke-static :self "h" "(~EGLContext;)J" share_context) attrib_list)
                     (dex-invoke-custom "~LongFunction;" "apply" "(J)~Object;"
                       (:new-instance "~Egl10$Context;" "<init>" "(J)V"))))))
  (:method "eglDestroyContext" "(~EGLDisplay;~EGLContext;)Z" (display context) (:public)
    (let ((c (dex-invoke-static :self "h" "(~EGLContext;)J" context)))
      (let ((ok (java-static "nativeDestroyContext" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display) c)))
        (when (dex-if-nez ok) (java-static "forget" c))
        (java-return ok))))
  (:method "eglQueryContext" "(~EGLDisplay;~EGLContext;I[I)Z" (display context attribute value) (:public)
    (java-return (java-static "nativeQueryContext" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                   (dex-invoke-static :self "h" "(~EGLContext;)J" context) attribute value)))
  (:method "eglCreateWindowSurface" "(~EGLDisplay;~EGLConfig;~Object;[I)~EGLSurface;"
      (display config native_window attrib_list) (:public)
    :form
    (let ((holder 0) (surface 0) (view 0))
      (block method
        (let ((s 0))
          (if (java-instance holder "~SurfaceHolder;" native_window)
            (setq s (dex-invoke-interface holder "~SurfaceHolder;" "getSurface" "()~Surface;"))
            (if (java-instance surface "~Surface;" native_window)
              (setq s surface)
              (when (java-instance view "~SurfaceView;" native_window)
                (setq s (dex-invoke-interface
                          (dex-invoke-virtual view "~SurfaceView;" "getHolder" "()~SurfaceHolder;")
                          "~SurfaceHolder;" "getSurface" "()~Surface;")))))
          (when (or (dex-if-eqz s) (not (dex-if-nez (dex-invoke-virtual s "~Surface;" "isWindow" "()Z"))))
            (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                         (dex-const-string
                           "Make sure the SurfaceView or associated SurfaceHolder has a valid Surface"))))
          (java-return (dex-check-cast "~Egl10$Surface;"
                         (java-static "object"
                           (java-static "nativeCreateWindowSurface"
                             (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                             (dex-invoke-static :self "h" "(~EGLConfig;)J" config)
                             (dex-invoke-virtual s "~Surface;" "width" "()I")
                             (dex-invoke-virtual s "~Surface;" "height" "()I") attrib_list)
                           (dex-invoke-custom "~LongFunction;" "apply" "(J)~Object;"
                             (:new-instance "~Egl10$Surface;" "<init>" "(J)V")))))))))
  (:method "eglCreatePbufferSurface" "(~EGLDisplay;~EGLConfig;[I)~EGLSurface;" (display config attrib_list)
      (:public)
    (java-return (dex-check-cast "~Egl10$Surface;"
                   (java-static "object"
                     (java-static "nativeCreatePbufferSurface"
                       (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                       (dex-invoke-static :self "h" "(~EGLConfig;)J" config) attrib_list)
                     (dex-invoke-custom "~LongFunction;" "apply" "(J)~Object;"
                       (:new-instance "~Egl10$Surface;" "<init>" "(J)V"))))))
  (:method "eglCreatePixmapSurface" "(~EGLDisplay;~EGLConfig;~Object;[I)~EGLSurface;"
      (display config native_pixmap attrib_list) (:public)
    (dex-throw (java-new "Ljava/lang/UnsupportedOperationException;" "(~String;)V"
                 (dex-const-string "eglCreatePixmapSurface"))))
  (:method "eglDestroySurface" "(~EGLDisplay;~EGLSurface;)Z" (display surface) (:public)
    (let ((s (dex-invoke-static :self "h" "(~EGLSurface;)J" surface)))
      (let ((ok (java-static "nativeDestroySurface" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display) s)))
        (when (dex-if-nez ok) (java-static "forget" s))
        (java-return ok))))
  (:method "eglQuerySurface" "(~EGLDisplay;~EGLSurface;I[I)Z" (display surface attribute value) (:public)
    (java-return (java-static "nativeQuerySurface" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                   (dex-invoke-static :self "h" "(~EGLSurface;)J" surface) attribute value)))
  (:method "eglMakeCurrent" "(~EGLDisplay;~EGLSurface;~EGLSurface;~EGLContext;)Z" (display draw read context)
      (:public)
    (java-return (java-static "nativeMakeCurrent" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                   (dex-invoke-static :self "h" "(~EGLSurface;)J" draw)
                   (dex-invoke-static :self "h" "(~EGLSurface;)J" read)
                   (dex-invoke-static :self "h" "(~EGLContext;)J" context))))
  (:method "eglGetCurrentContext" "()~EGLContext;" () (:public)
    (java-return (dex-check-cast "~Egl10$Context;"
                   (java-static "object" (java-static "nativeCurrent" 0)
                     (dex-invoke-custom "~LongFunction;" "apply" "(J)~Object;"
                       (:new-instance "~Egl10$Context;" "<init>" "(J)V"))))))
  (:method "eglGetCurrentDisplay" "()~EGLDisplay;" () (:public)
    (java-return (dex-check-cast "~Egl10$Display;"
                   (java-static "object" (java-static "nativeCurrent" 1)
                     (dex-invoke-custom "~LongFunction;" "apply" "(J)~Object;"
                       (:new-instance "~Egl10$Display;" "<init>" "(J)V"))))))
  (:method "eglGetCurrentSurface" "(I)~EGLSurface;" (readdraw) (:public)
    (java-return (dex-check-cast "~Egl10$Surface;"
                   (java-static "object"
                     (java-static "nativeCurrent"
                       (if (dex-if-eq readdraw (dex-sget "~EGL10;" "EGL_READ" "I")) 3 2))
                     (dex-invoke-custom "~LongFunction;" "apply" "(J)~Object;"
                       (:new-instance "~Egl10$Surface;" "<init>" "(J)V"))))))
  (:method "eglSwapBuffers" "(~EGLDisplay;~EGLSurface;)Z" (display surface) (:public)
    (java-return (java-static "nativeSwapBuffers" (dex-invoke-static :self "h" "(~EGLDisplay;)J" display)
                   (dex-invoke-static :self "h" "(~EGLSurface;)J" surface))))
  (:method "eglCopyBuffers" "(~EGLDisplay;~EGLSurface;~Object;)Z" (display surface native_pixmap) (:public)
    (java-return 0))
  (:method "eglWaitGL" "()Z" () (:public) (java-return 1))
  (:method "eglWaitNative" "(I~Object;)Z" (engine bind-target) (:public) (java-return 1))
  (:stub "nativeDisplay" "()J" (:public :static :native))
  (:todo "nativeInitialize" "(J[I)Z" (display version) (:public :static :native))
  (:todo "nativeTerminate" "(J)Z" (display) (:public :static :native))
  (:todo "nativeQueryString" "(JI)~String;" (display name) (:public :static :native))
  (:stub "nativeError" "()I" (:public :static :native))
  (:todo "nativeChooseConfig" "(J[I[J)I" (display attributes out) (:public :static :native))
  (:todo "nativeConfigAttrib" "(JJI[I)Z" (display config attribute value) (:public :static :native))
  (:todo "nativeCreateContext" "(JJJ[I)J" (display config share attributes) (:public :static :native))
  (:todo "nativeDestroyContext" "(JJ)Z" (display context) (:public :static :native))
  (:todo "nativeQueryContext" "(JJI[I)Z" (display context attribute value) (:public :static :native))
  (:todo "nativeCreateWindowSurface" "(JJII[I)J" (display config width height attributes)
    (:public :static :native))
  (:todo "nativeCreatePbufferSurface" "(JJ[I)J" (display config attributes) (:public :static :native))
  (:todo "nativeDestroySurface" "(JJ)Z" (display surface) (:public :static :native))
  (:todo "nativeQuerySurface" "(JJI[I)Z" (display surface attribute value) (:public :static :native))
  (:todo "nativeMakeCurrent" "(JJJJ)Z" (display draw read context) (:public :static :native))
  (:todo "nativeCurrent" "(I)J" (which) (:public :static :native))
  (:todo "nativeSwapBuffers" "(JJ)Z" (display surface) (:public :static :native))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "objects" (java-new "~HashMap;" "()V")))
  (:method "lambda$object$0" "(~LongFunction;~Long;)~Object;" (make k) (:private :static :synthetic)
    (java-return (dex-invoke-interface make "~LongFunction;" "apply" "(J)~Object;"
                   (dex-invoke-virtual k "~Long;" "longValue" "()J")))))
(java-class "~Egl10$Display;"
  (:super "~EGLDisplay;" :access (:private :static :final) :source t :outer "~Egl10;")
  (:field "h" "J" (:final))
  (:method "<init>" "(J)V" (h) (:constructor)
    (dex-invoke-direct this "~EGLDisplay;" "<init>" "()V")
    (java-set-field "h" h)))
(java-class "~Egl10$Config;"
  (:super "~EGLConfig;" :access (:private :static :final) :source t :outer "~Egl10;")
  (:field "h" "J" (:final))
  (:method "<init>" "(J)V" (h) (:constructor)
    (dex-invoke-direct this "~EGLConfig;" "<init>" "()V")
    (java-set-field "h" h)))
(java-class "~Egl10$Surface;"
  (:super "~EGLSurface;" :access (:private :static :final) :source t :outer "~Egl10;")
  (:field "h" "J" (:final))
  (:method "<init>" "(J)V" (h) (:constructor)
    (dex-invoke-direct this "~EGLSurface;" "<init>" "()V")
    (java-set-field "h" h)))
(java-class "~Egl10$Context;"
  (:super "~EGLContext;" :access (:private :static :final) :source t :outer "~Egl10;")
  (:field "h" "J" (:final))
  (:method "<init>" "(J)V" (h) (:constructor)
    (dex-invoke-direct this "~EGLContext;" "<init>" "()V")
    (java-set-field "h" h))
  (:method "getGL" "()~GL;" () (:public) (java-return (dex-sget-object "~Gl;" "INSTANCE" "~Gl;"))))
(java-class "~Gl;"
  (:super "~Object;" :interfaces ("~GL11;") :access (:final) :source t)
  (:field "INSTANCE" "~Gl;" (:static :final))
  (:field "NO_INTS" "[J" (:private :static :final))
  (:field "NO_FLOATS" "[F" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:todo "nativeCall" "(~String;~String;[J[F~Object;I)J" (name params ints floats pointer byte-offset)
    (:private :static :native))
  (:todo "nativeGetString" "(I)~String;" (name) (:private :static :native))
  (:method "call" "(~String;~String;[J[F)J" (name params ints floats) (:private :static)
    (java-return (java-static "nativeCall" name params ints floats 0 0)))
  (:method "ints" "(~String;[J)J" (name ints) (:private :static :varargs)
    (java-return (java-static "call" name
                   (dex-invoke-virtual (dex-const-string "iiiiiiiii") "~String;" "substring" "(II)~String;" 0
                     (dex-array-length ints)) ints (java-sget "NO_FLOATS"))))
  (:method "floats" "(~String;[F)V" (name floats) (:private :static :varargs)
    (java-static "call" name
      (dex-invoke-virtual (dex-const-string "ffffff") "~String;" "substring" "(II)~String;" 0
        (dex-array-length floats)) (java-sget "NO_INTS") floats))
  (:method "shift" "(~Buffer;)I" (b) (:private :static)
    (when (dex-if-nez (dex-instance-of b "~ByteBuffer;")) (java-return 0))
    (when (or
            (dex-if-nez (dex-instance-of b "~ShortBuffer;"))
            (dex-if-nez (dex-instance-of b "~CharBuffer;")))
      (java-return 1))
    (when (or
            (dex-if-nez (dex-instance-of b "~LongBuffer;"))
            (dex-if-nez (dex-instance-of b "~DoubleBuffer;")))
      (java-return 3))
    (java-return 2))
  (:method "buffer" "(~String;~String;[J[F~Buffer;)J" (name params ints floats b) (:private :static)
    (when (dex-if-eqz b) (java-return (java-static "nativeCall" name params ints floats 0 0)))
    (let ((base (if (dex-if-nez (dex-invoke-virtual b "~Buffer;" "isDirect" "()Z"))
                  b
                  (if (dex-if-nez (dex-invoke-virtual b "~Buffer;" "hasArray" "()Z"))
                    (dex-invoke-virtual b "~Buffer;" "array" "()~Object;")
                    0))))
      (when (dex-if-eqz base)
        (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                     (dex-const-string "a buffer must be direct or have an array"))))
      (let ((offset (dex-shl-int
                      (dex-add-int
                        (if (dex-if-nez (dex-invoke-virtual b "~Buffer;" "isDirect" "()Z"))
                          0
                          (dex-invoke-virtual b "~Buffer;" "arrayOffset" "()I"))
                        (dex-invoke-virtual b "~Buffer;" "position" "()I")) (java-static "shift" b))))
        (java-return (java-static "nativeCall" name params ints floats base offset)))))
  (:method "array" "(~String;~String;[J~Object;I)J" (name params ints array byte-offset) (:private :static)
    (when (dex-if-eqz array)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "the array must not be null"))))
    (java-return (java-static "nativeCall" name params ints (java-sget "NO_FLOATS") array byte-offset)))
  (:method "glActiveTexture" "(I)V" (texture) (:public)
    (java-static "ints" (dex-const-string "glActiveTexture") (java-array "[J" (dex-int-to-long texture))))
  (:method "glAlphaFunc" "(IF)V" (func ref) (:public)
    (java-static "call" (dex-const-string "glAlphaFunc") (dex-const-string "if")
      (java-array "[J" (dex-int-to-long func)) (java-array "[F" ref)))
  (:method "glBindTexture" "(II)V" (target texture) (:public)
    (java-static "ints" (dex-const-string "glBindTexture")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long texture))))
  (:method "glBlendFunc" "(II)V" (sfactor dfactor) (:public)
    (java-static "ints" (dex-const-string "glBlendFunc")
      (java-array "[J" (dex-int-to-long sfactor) (dex-int-to-long dfactor))))
  (:method "glClear" "(I)V" (mask) (:public)
    (java-static "ints" (dex-const-string "glClear") (java-array "[J" (dex-int-to-long mask))))
  (:method "glClearColor" "(FFFF)V" (r g b a) (:public)
    (java-static "floats" (dex-const-string "glClearColor") (java-array "[F" r g b a)))
  (:method "glClientActiveTexture" "(I)V" (texture) (:public)
    (java-static "ints" (dex-const-string "glClientActiveTexture") (java-array "[J" (dex-int-to-long texture))))
  (:method "glColor4f" "(FFFF)V" (r g b a) (:public)
    (java-static "floats" (dex-const-string "glColor4f") (java-array "[F" r g b a)))
  (:method "glColor4x" "(IIII)V" (r g b a) (:public)
    (java-static "ints" (dex-const-string "glColor4x")
      (java-array "[J" (dex-int-to-long r) (dex-int-to-long g) (dex-int-to-long b) (dex-int-to-long a))))
  (:method "glColor4ub" "(BBBB)V" (r g b a) (:public)
    (java-static "ints" (dex-const-string "glColor4ub")
      (java-array "[J" (dex-int-to-long (dex-and-int r 255)) (dex-int-to-long (dex-and-int g 255))
        (dex-int-to-long (dex-and-int b 255)) (dex-int-to-long (dex-and-int a 255)))))
  (:method "glColorMask" "(ZZZZ)V" (r g b a) (:public)
    (java-static "ints" (dex-const-string "glColorMask")
      (java-array "[J" (dex-int-to-long (if (dex-if-nez r) 1 0)) (dex-int-to-long (if (dex-if-nez g) 1 0))
        (dex-int-to-long (if (dex-if-nez b) 1 0)) (dex-int-to-long (if (dex-if-nez a) 1 0)))))
  (:method "glColorPointer" "(III~Buffer;)V" (size type stride pointer) (:public)
    (java-static "buffer" (dex-const-string "glColorPointer") (dex-const-string "iiip")
      (java-array "[J" (dex-int-to-long size) (dex-int-to-long type) (dex-int-to-long stride))
      (java-sget "NO_FLOATS") pointer))
  (:method "glCullFace" "(I)V" (mode) (:public)
    (java-static "ints" (dex-const-string "glCullFace") (java-array "[J" (dex-int-to-long mode))))
  (:method "glDeleteTextures" "(I[II)V" (n textures offset) (:public)
    (java-static "array" (dex-const-string "glDeleteTextures") (dex-const-string "ip")
      (java-array "[J" (dex-int-to-long n)) textures (dex-mul-int offset 4)))
  (:method "glDeleteTextures" "(I~IntBuffer;)V" (n textures) (:public)
    (java-static "buffer" (dex-const-string "glDeleteTextures") (dex-const-string "ip")
      (java-array "[J" (dex-int-to-long n)) (java-sget "NO_FLOATS") textures))
  (:method "glDepthFunc" "(I)V" (func) (:public)
    (java-static "ints" (dex-const-string "glDepthFunc") (java-array "[J" (dex-int-to-long func))))
  (:method "glDepthMask" "(Z)V" (flag) (:public)
    (java-static "ints" (dex-const-string "glDepthMask")
      (java-array "[J" (dex-int-to-long (if (dex-if-nez flag) 1 0)))))
  (:method "glDisable" "(I)V" (cap) (:public)
    (java-static "ints" (dex-const-string "glDisable") (java-array "[J" (dex-int-to-long cap))))
  (:method "glDisableClientState" "(I)V" (array) (:public)
    (java-static "ints" (dex-const-string "glDisableClientState") (java-array "[J" (dex-int-to-long array))))
  (:method "glDrawArrays" "(III)V" (mode first count) (:public)
    (java-static "ints" (dex-const-string "glDrawArrays")
      (java-array "[J" (dex-int-to-long mode) (dex-int-to-long first) (dex-int-to-long count))))
  (:method "glDrawElements" "(III~Buffer;)V" (mode count type indices) (:public)
    (java-static "buffer" (dex-const-string "glDrawElements") (dex-const-string "iiip")
      (java-array "[J" (dex-int-to-long mode) (dex-int-to-long count) (dex-int-to-long type))
      (java-sget "NO_FLOATS") indices))
  (:method "glEnable" "(I)V" (cap) (:public)
    (java-static "ints" (dex-const-string "glEnable") (java-array "[J" (dex-int-to-long cap))))
  (:method "glEnableClientState" "(I)V" (array) (:public)
    (java-static "ints" (dex-const-string "glEnableClientState") (java-array "[J" (dex-int-to-long array))))
  (:method "glFinish" "()V" () (:public) (java-static "ints" (dex-const-string "glFinish") (java-array "[J")))
  (:method "glFlush" "()V" () (:public) (java-static "ints" (dex-const-string "glFlush") (java-array "[J")))
  (:method "glFrontFace" "(I)V" (mode) (:public)
    (java-static "ints" (dex-const-string "glFrontFace") (java-array "[J" (dex-int-to-long mode))))
  (:method "glGenTextures" "(I[II)V" (n textures offset) (:public)
    (java-static "array" (dex-const-string "glGenTextures") (dex-const-string "ip")
      (java-array "[J" (dex-int-to-long n)) textures (dex-mul-int offset 4)))
  (:method "glGenTextures" "(I~IntBuffer;)V" (n textures) (:public)
    (java-static "buffer" (dex-const-string "glGenTextures") (dex-const-string "ip")
      (java-array "[J" (dex-int-to-long n)) (java-sget "NO_FLOATS") textures))
  (:method "glGetError" "()I" () (:public)
    (java-return (dex-long-to-int (java-static "ints" (dex-const-string "glGetError") (java-array "[J")))))
  (:method "glGetIntegerv" "(I[II)V" (pname params offset) (:public)
    (java-static "array" (dex-const-string "glGetIntegerv") (dex-const-string "ip")
      (java-array "[J" (dex-int-to-long pname)) params (dex-mul-int offset 4)))
  (:method "glGetIntegerv" "(I~IntBuffer;)V" (pname params) (:public)
    (java-static "buffer" (dex-const-string "glGetIntegerv") (dex-const-string "ip")
      (java-array "[J" (dex-int-to-long pname)) (java-sget "NO_FLOATS") params))
  (:method "glGetString" "(I)~String;" (name) (:public) (java-return (java-static "nativeGetString" name)))
  (:method "glHint" "(II)V" (target mode) (:public)
    (java-static "ints" (dex-const-string "glHint")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long mode))))
  (:method "glLoadIdentity" "()V" () (:public)
    (java-static "ints" (dex-const-string "glLoadIdentity") (java-array "[J")))
  (:method "glLoadMatrixf" "([FI)V" (m offset) (:public)
    (java-static "array" (dex-const-string "glLoadMatrixf") (dex-const-string "p") (java-sget "NO_INTS") m
      (dex-mul-int offset 4)))
  (:method "glLoadMatrixf" "(~FloatBuffer;)V" (m) (:public)
    (java-static "buffer" (dex-const-string "glLoadMatrixf") (dex-const-string "p") (java-sget "NO_INTS")
      (java-sget "NO_FLOATS") m))
  (:method "glMatrixMode" "(I)V" (mode) (:public)
    (java-static "ints" (dex-const-string "glMatrixMode") (java-array "[J" (dex-int-to-long mode))))
  (:method "glMultMatrixf" "([FI)V" (m offset) (:public)
    (java-static "array" (dex-const-string "glMultMatrixf") (dex-const-string "p") (java-sget "NO_INTS") m
      (dex-mul-int offset 4)))
  (:method "glMultMatrixf" "(~FloatBuffer;)V" (m) (:public)
    (java-static "buffer" (dex-const-string "glMultMatrixf") (dex-const-string "p") (java-sget "NO_INTS")
      (java-sget "NO_FLOATS") m))
  (:method "glOrthof" "(FFFFFF)V" (l r b t% n f) (:public)
    (java-static "floats" (dex-const-string "glOrthof") (java-array "[F" l r b t% n f)))
  (:method "glOrthox" "(IIIIII)V" (l r b t% n f) (:public)
    (java-static "ints" (dex-const-string "glOrthox")
      (java-array "[J" (dex-int-to-long l) (dex-int-to-long r) (dex-int-to-long b) (dex-int-to-long t%)
        (dex-int-to-long n) (dex-int-to-long f))))
  (:method "glPixelStorei" "(II)V" (pname param) (:public)
    (java-static "ints" (dex-const-string "glPixelStorei")
      (java-array "[J" (dex-int-to-long pname) (dex-int-to-long param))))
  (:method "glPopMatrix" "()V" () (:public)
    (java-static "ints" (dex-const-string "glPopMatrix") (java-array "[J")))
  (:method "glPushMatrix" "()V" () (:public)
    (java-static "ints" (dex-const-string "glPushMatrix") (java-array "[J")))
  (:method "glReadPixels" "(IIIIII~Buffer;)V" (x y width height format type pixels) (:public)
    (java-static "buffer" (dex-const-string "glReadPixels") (dex-const-string "iiiiiip")
      (java-array "[J" (dex-int-to-long x) (dex-int-to-long y) (dex-int-to-long width)
        (dex-int-to-long height) (dex-int-to-long format) (dex-int-to-long type)) (java-sget "NO_FLOATS")
      pixels))
  (:method "glRotatef" "(FFFF)V" (angle x y z) (:public)
    (java-static "floats" (dex-const-string "glRotatef") (java-array "[F" angle x y z)))
  (:method "glScalef" "(FFF)V" (x y z) (:public)
    (java-static "floats" (dex-const-string "glScalef") (java-array "[F" x y z)))
  (:method "glScissor" "(IIII)V" (x y width height) (:public)
    (java-static "ints" (dex-const-string "glScissor")
      (java-array "[J" (dex-int-to-long x) (dex-int-to-long y) (dex-int-to-long width)
        (dex-int-to-long height))))
  (:method "glShadeModel" "(I)V" (mode) (:public)
    (java-static "ints" (dex-const-string "glShadeModel") (java-array "[J" (dex-int-to-long mode))))
  (:method "glTexCoordPointer" "(III~Buffer;)V" (size type stride pointer) (:public)
    (java-static "buffer" (dex-const-string "glTexCoordPointer") (dex-const-string "iiip")
      (java-array "[J" (dex-int-to-long size) (dex-int-to-long type) (dex-int-to-long stride))
      (java-sget "NO_FLOATS") pointer))
  (:method "glTexEnvf" "(IIF)V" (target pname param) (:public)
    (java-static "call" (dex-const-string "glTexEnvf") (dex-const-string "iif")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long pname)) (java-array "[F" param)))
  (:method "glTexEnvi" "(III)V" (target pname param) (:public)
    (java-static "ints" (dex-const-string "glTexEnvi")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long pname) (dex-int-to-long param))))
  (:method "glTexImage2D" "(IIIIIIII~Buffer;)V"
      (target level internalformat width height border format type pixels) (:public)
    (java-static "buffer" (dex-const-string "glTexImage2D") (dex-const-string "iiiiiiiip")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long level) (dex-int-to-long internalformat)
        (dex-int-to-long width) (dex-int-to-long height) (dex-int-to-long border) (dex-int-to-long format)
        (dex-int-to-long type)) (java-sget "NO_FLOATS") pixels))
  (:method "glTexParameterf" "(IIF)V" (target pname param) (:public)
    (java-static "call" (dex-const-string "glTexParameterf") (dex-const-string "iif")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long pname)) (java-array "[F" param)))
  (:method "glTexParameteri" "(III)V" (target pname param) (:public)
    (java-static "ints" (dex-const-string "glTexParameteri")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long pname) (dex-int-to-long param))))
  (:method "glTexParameteriv" "(II[II)V" (target pname params offset) (:public)
    (java-static "array" (dex-const-string "glTexParameteriv") (dex-const-string "iip")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long pname)) params (dex-mul-int offset 4)))
  (:method "glTexSubImage2D" "(IIIIIIII~Buffer;)V"
      (target level xoffset yoffset width height format type pixels) (:public)
    (java-static "buffer" (dex-const-string "glTexSubImage2D") (dex-const-string "iiiiiiiip")
      (java-array "[J" (dex-int-to-long target) (dex-int-to-long level) (dex-int-to-long xoffset)
        (dex-int-to-long yoffset) (dex-int-to-long width) (dex-int-to-long height) (dex-int-to-long format)
        (dex-int-to-long type)) (java-sget "NO_FLOATS") pixels))
  (:method "glTranslatef" "(FFF)V" (x y z) (:public)
    (java-static "floats" (dex-const-string "glTranslatef") (java-array "[F" x y z)))
  (:method "glVertexPointer" "(III~Buffer;)V" (size type stride pointer) (:public)
    (java-static "buffer" (dex-const-string "glVertexPointer") (dex-const-string "iiip")
      (java-array "[J" (dex-int-to-long size) (dex-int-to-long type) (dex-int-to-long stride))
      (java-sget "NO_FLOATS") pointer))
  (:method "glViewport" "(IIII)V" (x y width height) (:public)
    (java-static "ints" (dex-const-string "glViewport")
      (java-array "[J" (dex-int-to-long x) (dex-int-to-long y) (dex-int-to-long width)
        (dex-int-to-long height))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))
    (java-sput "NO_INTS" (java-array "[J"))
    (java-sput "NO_FLOATS" (java-array "[F"))))
(java-class "~Gles;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor))
  (:todo "call" "(~String;~String;[J[F[~Object;[I)J" (name kinds ints floats objects offsets)
    (:public :static :native))
  (:todo "string" "(I)~String;" (name) (:public :static :native))
  (:method "shift" "(~Buffer;)I" (b) (:private :static)
    (when (dex-if-nez (dex-instance-of b "~ByteBuffer;")) (java-return 0))
    (when (or
            (dex-if-nez (dex-instance-of b "~ShortBuffer;"))
            (dex-if-nez (dex-instance-of b "~CharBuffer;")))
      (java-return 1))
    (when (or
            (dex-if-nez (dex-instance-of b "~LongBuffer;"))
            (dex-if-nez (dex-instance-of b "~DoubleBuffer;")))
      (java-return 3))
    (java-return 2))
  (:method "base" "(~Buffer;)~Object;" (b) (:public :static)
    (when (dex-if-eqz b) (java-return 0))
    (when (dex-if-nez (dex-invoke-virtual b "~Buffer;" "isDirect" "()Z")) (java-return b))
    (when (dex-if-nez (dex-invoke-virtual b "~Buffer;" "hasArray" "()Z"))
      (java-return (dex-invoke-virtual b "~Buffer;" "array" "()~Object;")))
    (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                 (dex-const-string "a buffer must be direct or have an array"))))
  (:method "offset" "(~Buffer;)I" (b) (:public :static)
    (java-return (if (dex-if-eqz b)
                   0
                   (dex-shl-int
                     (dex-add-int
                       (if (dex-if-nez (dex-invoke-virtual b "~Buffer;" "isDirect" "()Z"))
                         0
                         (dex-invoke-virtual b "~Buffer;" "arrayOffset" "()I"))
                       (dex-invoke-virtual b "~Buffer;" "position" "()I")) (java-static "shift" b)))))
  (:method "checkArray" "(~Object;I)V" (array offset) (:public :static)
    (when (dex-if-eqz array)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "the array must not be null"))))
    (when (dex-if-ltz offset)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "offset < 0"))))))
(java-class "~Fds;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor))
  (:todo "of" "(~FileDescriptor;)I" (fd) (:public :static :native))
  (:todo "wrap" "(I)~FileDescriptor;" (fd) (:public :static :native))
  (:todo "dup" "(I)I" (fd) (:public :static :native))
  (:todo "close" "(I)I" (fd) (:public :static :native))
  (:todo "size" "(I)J" (fd) (:public :static :native)))
(java-class "~ExternalStorageProvider;"
  (:super "Landroid/provider/DocumentsProvider;" :access (:public :final) :source t)
  (:field "AUTHORITY" "~String;" (:public :static :final)
    (dex-const-string "com.android.externalstorage.documents"))
  (:field "ROOT" "~String;" (:private :static :final) (dex-const-string "primary"))
  (:fields "[~String;" (:private :static :final) "DOCUMENT_COLUMNS" "ROOT_COLUMNS")
  (:field "FILE_FLAGS" "I" (:private :static :final) 6)
  (:field "DIR_FLAGS" "I" (:private :static :final) 12)
  (:super-init "()V" ())
  (:method "root" "()~File;" () (:private :static)
    (java-return (dex-invoke-virtual
                   (dex-invoke-static "Landroid/os/Environment;" "getExternalStorageDirectory" "()~File;")
                   "~File;" "getAbsoluteFile" "()~File;")))
  (:method "documentId" "(~File;)~String;" (file) (:public :static)
    (let ((path (dex-invoke-virtual file "~File;" "getAbsolutePath" "()~String;")))
      (let ((root (dex-invoke-virtual (java-static "root") "~File;" "getPath" "()~String;")))
        (when (dex-if-nez (dex-invoke-virtual path "~String;" "equals" "(~Object;)Z" root))
          (java-return (java-string ("~String;" (java-sget "ROOT")) ":")))
        (when (not (dex-if-nez (dex-invoke-virtual path "~String;" "startsWith" "(~String;)Z"
                                 (java-string ("~String;" root) "/"))))
          (java-return 0))
        (java-return (java-string ("~String;" (java-sget "ROOT")) ":"
                       ("~String;" (dex-invoke-virtual path "~String;" "substring" "(I)~String;"
                                     (dex-add-int (dex-invoke-virtual root "~String;" "length" "()I") 1))))))))
  (:method "shared" "(~File;)~File;" (file) (:public :static)
    (let ((f (dex-invoke-virtual file "~File;" "getAbsoluteFile" "()~File;")))
      (when (dex-if-nez (java-static "documentId" f)) (java-return f))
      (let ((top (java-static "root")))
        (dex-invoke-virtual top "~File;" "mkdirs" "()Z")
        (let* ((i 0))
          (java-loop ((dex-if-lt i 100) (setq i (dex-add-int i 1)))
            (let ((link (java-new "~File;" "(~File;~String;)V" top
                          (if (dex-if-eqz i)
                            (dex-invoke-virtual f "~File;" "getName" "()~String;")
                            (java-string ("~String;" (dex-invoke-virtual f "~File;" "getName" "()~String;"))
                              " (" ("I" i) ")")))))
              (let ((lp (dex-invoke-virtual link "~File;" "toPath" "()~Path;")))
                (dex-try
                  (progn
                    (when (dex-if-nez (dex-invoke-static "~Files;" "isSymbolicLink" "(~Path;)Z" lp))
                      (progn
                        (when (dex-if-nez (dex-invoke-interface
                                            (dex-invoke-static "~Files;" "readSymbolicLink" "(~Path;)~Path;"
                                              lp) "~Path;" "equals" "(~Object;)Z"
                                            (dex-invoke-virtual f "~File;" "toPath" "()~Path;")))
                          (java-return link))
                        (return-from continue)))
                    (when (dex-if-nez (dex-invoke-virtual link "~File;" "exists" "()Z"))
                      (return-from continue))
                    (dex-invoke-static "~Files;" "createSymbolicLink" "(~Path;~Path;[~FileAttribute;)~Path;"
                      lp (dex-invoke-virtual f "~File;" "toPath" "()~Path;") (java-array "[~FileAttribute;"))
                    (java-return link))
                  (:catch ("~IOException;") e (java-return 0)))))))
        (java-return 0))))
  (:method "fileOf" "(~String;)~File;" (document-id) (:private :static)
    (let ((colon (if (dex-if-nez document-id)
                   (dex-invoke-virtual document-id "~String;" "indexOf" "(I)I" 58)
                   -1)))
      (when (or
              (dex-if-ltz colon)
              (not (dex-if-nez (dex-invoke-virtual (java-sget "ROOT") "~String;" "equals" "(~Object;)Z"
                                 (dex-invoke-virtual document-id "~String;" "substring" "(II)~String;" 0 colon)))))
        (dex-throw (java-new "~FileNotFoundException;" "(~String;)V"
                     (java-string "No root for " ("~String;" document-id)))))
      (let ((rel (dex-invoke-virtual document-id "~String;" "substring" "(I)~String;" (dex-add-int colon 1))))
        (java-return (if (dex-if-nez (dex-invoke-virtual rel "~String;" "isEmpty" "()Z"))
                       (java-static "root")
                       (java-new "~File;" "(~File;~String;)V" (java-static "root") rel))))))
  (:method "onCreate" "()Z" () (:public) (java-return 1))
  (:method "queryRoots" "([~String;)~Cursor;" (projection) (:public)
    (let ((c (java-new "~MatrixCursor;" "([~String;)V"
               (if (dex-if-nez projection) projection (java-sget "ROOT_COLUMNS")))))
      (let ((root (java-static "root")))
        (dex-invoke-virtual
          (dex-invoke-virtual
            (dex-invoke-virtual
              (dex-invoke-virtual
                (dex-invoke-virtual
                  (dex-invoke-virtual c "~MatrixCursor;" "newRow" "()~MatrixCursor$RowBuilder;")
                  "~MatrixCursor$RowBuilder;" "add" "(~String;~Object;)~MatrixCursor$RowBuilder;"
                  (dex-const-string "root_id") (java-sget "ROOT")) "~MatrixCursor$RowBuilder;" "add"
                "(~String;~Object;)~MatrixCursor$RowBuilder;" (dex-const-string "flags")
                (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" (dex-or-int (dex-or-int 1 2) 16)))
              "~MatrixCursor$RowBuilder;" "add" "(~String;~Object;)~MatrixCursor$RowBuilder;"
              (dex-const-string "title") (dex-const-string "Internal storage")) "~MatrixCursor$RowBuilder;"
            "add" "(~String;~Object;)~MatrixCursor$RowBuilder;" (dex-const-string "document_id")
            (java-static "documentId" root)) "~MatrixCursor$RowBuilder;" "add"
          "(~String;~Object;)~MatrixCursor$RowBuilder;" (dex-const-string "available_bytes")
          (dex-invoke-static "~Long;" "valueOf" "(J)~Long;"
            (dex-invoke-virtual root "~File;" "getUsableSpace" "()J")))
        (java-return c))))
  (:method "row" "(~MatrixCursor;~File;)V" (c f) (:private :static)
    (let ((dir (dex-invoke-virtual f "~File;" "isDirectory" "()Z")))
      (dex-invoke-virtual
        (dex-invoke-virtual
          (dex-invoke-virtual
            (dex-invoke-virtual
              (dex-invoke-virtual
                (dex-invoke-virtual
                  (dex-invoke-virtual c "~MatrixCursor;" "newRow" "()~MatrixCursor$RowBuilder;")
                  "~MatrixCursor$RowBuilder;" "add" "(~String;~Object;)~MatrixCursor$RowBuilder;"
                  (dex-sget-object "~DocumentsContract$Document;" "COLUMN_DOCUMENT_ID" "~String;")
                  (java-static "documentId" f)) "~MatrixCursor$RowBuilder;" "add"
                "(~String;~Object;)~MatrixCursor$RowBuilder;"
                (dex-sget-object "~DocumentsContract$Document;" "COLUMN_MIME_TYPE" "~String;")
                (if (dex-if-nez dir)
                  (dex-sget-object "~DocumentsContract$Document;" "MIME_TYPE_DIR" "~String;")
                  (java-static "mimeType" (dex-invoke-virtual f "~File;" "getName" "()~String;"))))
              "~MatrixCursor$RowBuilder;" "add" "(~String;~Object;)~MatrixCursor$RowBuilder;"
              (dex-sget-object "~DocumentsContract$Document;" "COLUMN_DISPLAY_NAME" "~String;")
              (if (dex-if-nez (dex-invoke-virtual (dex-invoke-virtual f "~File;" "getName" "()~String;")
                                "~String;" "isEmpty" "()Z"))
                (dex-const-string "/")
                (dex-invoke-virtual f "~File;" "getName" "()~String;"))) "~MatrixCursor$RowBuilder;" "add"
            "(~String;~Object;)~MatrixCursor$RowBuilder;"
            (dex-sget-object "~DocumentsContract$Document;" "COLUMN_LAST_MODIFIED" "~String;")
            (dex-invoke-static "~Long;" "valueOf" "(J)~Long;"
              (dex-invoke-virtual f "~File;" "lastModified" "()J"))) "~MatrixCursor$RowBuilder;" "add"
          "(~String;~Object;)~MatrixCursor$RowBuilder;"
          (dex-sget-object "~DocumentsContract$Document;" "COLUMN_FLAGS" "~String;")
          (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
            (if (dex-if-nez dir) (java-sget "DIR_FLAGS") (java-sget "FILE_FLAGS"))))
        "~MatrixCursor$RowBuilder;" "add" "(~String;~Object;)~MatrixCursor$RowBuilder;"
        (dex-sget-object "~DocumentsContract$Document;" "COLUMN_SIZE" "~String;")
        (if (dex-if-nez dir)
          0
          (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" (dex-invoke-virtual f "~File;" "length" "()J"))))))
  (:method "mimeType" "(~String;)~String;" (name) (:private :static)
    (let ((dot (dex-invoke-virtual name "~String;" "lastIndexOf" "(I)I" 46)))
      (let ((type (if (dex-if-gez dot)
                    (dex-invoke-virtual (dex-invoke-static "~MimeTypeMap;" "getSingleton" "()~MimeTypeMap;")
                      "~MimeTypeMap;" "getMimeTypeFromExtension" "(~String;)~String;"
                      (dex-invoke-virtual
                        (dex-invoke-virtual name "~String;" "substring" "(I)~String;" (dex-add-int dot 1))
                        "~String;" "toLowerCase" "()~String;"))
                    0)))
        (java-return (if (dex-if-nez type) type (dex-const-string "application/octet-stream"))))))
  (:method "queryDocument" "(~String;[~String;)~Cursor;" (document-id projection) (:public)
    (let ((f (java-static "fileOf" document-id)))
      (when (not (dex-if-nez (dex-invoke-virtual f "~File;" "exists" "()Z")))
        (dex-throw (java-new "~FileNotFoundException;" "(~String;)V"
                     (java-string "Missing file for " ("~String;" document-id) " at " ("~Object;" f)))))
      (let ((c (java-new "~MatrixCursor;" "([~String;)V"
                 (if (dex-if-nez projection) projection (java-sget "DOCUMENT_COLUMNS")))))
        (java-static "row" c f)
        (java-return c))))
  (:method "queryChildDocuments" "(~String;[~String;~String;)~Cursor;"
      (parent-document-id projection sort-order) (:public)
    (let ((dir (java-static "fileOf" parent-document-id)))
      (when (not (dex-if-nez (dex-invoke-virtual dir "~File;" "isDirectory" "()Z")))
        (dex-throw (java-new "~FileNotFoundException;" "(~String;)V"
                     (java-string "Not a directory: " ("~String;" parent-document-id)))))
      (let ((c (java-new "~MatrixCursor;" "([~String;)V"
                 (if (dex-if-nez projection) projection (java-sget "DOCUMENT_COLUMNS")))))
        (let ((files (dex-invoke-virtual dir "~File;" "listFiles" "()[~File;")))
          (when (dex-if-nez files)
            (progn
              (dex-invoke-static "~Arrays;" "sort" "([~Object;)V" files)
              (java-for-each (f "[~File;" files) (java-static "row" c f))))
          (java-return c)))))
  (:method "isChildDocument" "(~String;~String;)Z" (parent-document-id document-id) (:public)
    (dex-try
      (let ((parent (dex-invoke-virtual (java-static "fileOf" parent-document-id) "~File;" "getPath"
                      "()~String;")))
        (let ((child (dex-invoke-virtual (java-static "fileOf" document-id) "~File;" "getPath" "()~String;")))
          (java-return (dex-invoke-virtual child "~String;" "startsWith" "(~String;)Z"
                         (if (dex-if-nez (dex-invoke-virtual parent "~String;" "endsWith" "(~String;)Z"
                                           (dex-const-string "/")))
                           parent
                           (java-string ("~String;" parent) "/"))))))
      (:catch ("~FileNotFoundException;") e (java-return 0))))
  (:method "openDocument" "(~String;~String;Landroid/os/CancellationSignal;)~ParcelFileDescriptor;"
      (document-id mode signal) (:public)
    (java-return (dex-invoke-static "~ParcelFileDescriptor;" "open" "(~File;I)~ParcelFileDescriptor;"
                   (java-static "fileOf" document-id)
                   (dex-invoke-static "~ParcelFileDescriptor;" "parseMode" "(~String;)I" mode))))
  (:method "createDocument" "(~String;~String;~String;)~String;" (parent-document-id mime-type display-name)
      (:public)
    (let ((f (java-new "~File;" "(~File;~String;)V" (java-static "fileOf" parent-document-id) display-name)))
      (let ((made 0))
        (dex-try
          (setq made (if (dex-if-nez (dex-invoke-virtual
                                       (dex-sget-object "~DocumentsContract$Document;" "MIME_TYPE_DIR"
                                         "~String;") "~String;" "equals" "(~Object;)Z" mime-type))
                       (dex-invoke-virtual f "~File;" "mkdir" "()Z")
                       (dex-invoke-virtual f "~File;" "createNewFile" "()Z")))
          (:catch ("~IOException;") e
            (dex-throw (java-new "~IllegalStateException;" "(~String;~Throwable;)V"
                         (java-string "Failed to create " ("~Object;" f)) e))))
        (when (not (dex-if-nez made))
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (java-string "Failed to create " ("~Object;" f)))))
        (java-return (java-static "documentId" f)))))
  (:method "deleteDocument" "(~String;)V" (document-id) (:public)
    (let ((f (java-static "fileOf" document-id)))
      (when (not (dex-if-nez (java-static "delete" f)))
        (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                     (java-string "Failed to delete " ("~Object;" f)))))))
  (:method "delete" "(~File;)Z" (f) (:private :static)
    (let ((children (if (dex-if-nez (dex-invoke-static "~Files;" "isSymbolicLink" "(~Path;)Z"
                                      (dex-invoke-virtual f "~File;" "toPath" "()~Path;")))
                      0
                      (dex-invoke-virtual f "~File;" "listFiles" "()[~File;"))))
      (when (dex-if-nez children) (java-for-each (c "[~File;" children) (java-static "delete" c)))
      (java-return (dex-invoke-virtual f "~File;" "delete" "()Z"))))
  (:method "copyDocument" "(~String;~String;)~String;" (source-document-id target-parent-document-id)
      (:public)
    (let ((from (java-static "fileOf" source-document-id)))
      (let ((to (java-new "~File;" "(~File;~String;)V" (java-static "fileOf" target-parent-document-id)
                  (dex-invoke-virtual from "~File;" "getName" "()~String;"))))
        (dex-try
          (dex-invoke-static "~Files;" "copy" "(~Path;~Path;[~CopyOption;)~Path;"
            (dex-invoke-virtual from "~File;" "toPath" "()~Path;")
            (dex-invoke-virtual to "~File;" "toPath" "()~Path;") (java-array "[~CopyOption;"))
          (:catch ("~IOException;") e
            (dex-throw (java-new "~IllegalStateException;" "(~String;~Throwable;)V"
                         (java-string "Failed to copy " ("~Object;" from)) e))))
        (java-return (java-static "documentId" to)))))
  (:method "moveDocument" "(~String;~String;~String;)~String;"
      (source-document-id source-parent-document-id target-parent-document-id) (:public)
    (let ((from (java-static "fileOf" source-document-id)))
      (let ((to (java-new "~File;" "(~File;~String;)V" (java-static "fileOf" target-parent-document-id)
                  (dex-invoke-virtual from "~File;" "getName" "()~String;"))))
        (when (not (dex-if-nez (dex-invoke-virtual from "~File;" "renameTo" "(~File;)Z" to)))
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (java-string "Failed to move " ("~Object;" from)))))
        (java-return (java-static "documentId" to)))))
  (:method "removeDocument" "(~String;~String;)V" (document-id parent-document-id) (:public)
    (java-self "deleteDocument" this document-id))
  (:method "renameDocument" "(~String;~String;)~String;" (document-id display-name) (:public)
    (let ((f (java-static "fileOf" document-id)))
      (let ((to (java-new "~File;" "(~File;~String;)V"
                  (dex-invoke-virtual f "~File;" "getParentFile" "()~File;") display-name)))
        (when (not (dex-if-nez (dex-invoke-virtual f "~File;" "renameTo" "(~File;)Z" to)))
          (dex-throw (java-new "~IllegalStateException;" "(~String;)V"
                       (java-string "Failed to rename " ("~Object;" f)))))
        (java-return (java-static "documentId" to)))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "DOCUMENT_COLUMNS"
      (java-array "[~String;" (dex-sget-object "~DocumentsContract$Document;" "COLUMN_DOCUMENT_ID" "~String;")
        (dex-sget-object "~DocumentsContract$Document;" "COLUMN_MIME_TYPE" "~String;")
        (dex-sget-object "~DocumentsContract$Document;" "COLUMN_DISPLAY_NAME" "~String;")
        (dex-sget-object "~DocumentsContract$Document;" "COLUMN_LAST_MODIFIED" "~String;")
        (dex-sget-object "~DocumentsContract$Document;" "COLUMN_FLAGS" "~String;")
        (dex-sget-object "~DocumentsContract$Document;" "COLUMN_SIZE" "~String;")))
    (java-sput "ROOT_COLUMNS"
      (java-array "[~String;" (dex-const-string "root_id") (dex-const-string "flags")
        (dex-const-string "title") (dex-const-string "document_id") (dex-const-string "available_bytes")))))
(java-class "~Frame;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "w" "~DisplayList$Writer;" (:private :final))
  (:fields "~ArrayList;" (:private :final) "bitmaps" "drawings" "uploads")
  (:field "nodes" "I" (:private))
  (:fields "I" (:public :final) "width" "height")
  (:method "<init>" "(II)V" (width height) (:private :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "w" (java-new "~DisplayList$Writer;" "()V"))
    (java-set-field "bitmaps" (java-new "~ArrayList;" "()V"))
    (java-set-field "drawings" (java-new "~ArrayList;" "()V"))
    (java-set-field "uploads" (java-new "~ArrayList;" "()V"))
    (java-set-field "width" width)
    (java-set-field "height" height))
  (:method "flatten" "(~RenderNode;II)~Frame;" (root width height) (:public :static)
    (let ((f (java-new :self "(II)V" width height))) (java-self "node" f root) (java-return f)))
  (:method "flatten" "(~List;II)~Frame;" (roots width height) (:public :static)
    (let ((f (java-new :self "(II)V" width height)))
      (java-for-each (root "~List;" roots :as "~RenderNode;") (java-self "node" f root))
      (java-return f)))
  (:delegate "size" "()I" () "w")
  (:get "nodes" "nodes")
  (:method "bytes" "()[B" () (:public)
    (java-return (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "array" "()[B")))
  (:method "bitmaps" "()~List;" () (:public) (java-return (java-field "bitmaps")))
  (:method "node" "(~RenderNode;)V" (n) (:private)
    (let ((list (dex-invoke-virtual n "~RenderNode;" "displayList" "()~DisplayList;")))
      (when (or
              (dex-if-eqz list)
              (dex-if-lez (dex-cmpg-float (dex-invoke-virtual n "~RenderNode;" "getAlpha" "()F")
                            (dex-int-to-float 0))))
        (java-return))
      (java-set-field "nodes" (dex-add-int (java-field "nodes") 1))
      (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
        (dex-sget-byte "~DisplayList;" "NODE_BEGIN" "B"))
      (let ((m (java-new "~Matrix;" "()V")))
        (dex-invoke-virtual n "~RenderNode;" "transformInParent" "(~Matrix;)V" m)
        (java-for-each (v "[F" (dex-invoke-virtual m "~Matrix;" "values" "()[F"))
          (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V" v))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-invoke-virtual n "~RenderNode;" "getAlpha" "()F"))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-int-to-float (dex-invoke-virtual n "~RenderNode;" "getWidth" "()I")))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-int-to-float (dex-invoke-virtual n "~RenderNode;" "getHeight" "()I")))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
          (if (dex-if-nez (dex-invoke-virtual n "~RenderNode;" "getClipToBounds" "()Z")) 1 0))
        (let ((o (dex-invoke-virtual n "~RenderNode;" "outline" "()~Outline;")))
          (if (and
                (dex-if-nez (dex-invoke-virtual n "~RenderNode;" "getClipToOutline" "()Z"))
                (dex-if-eq (dex-iget o "~Outline;" "mMode" "I") (dex-sget "~Outline;" "MODE_ROUND_RECT" "I")))
            (progn
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V" 1)
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-int-to-float (dex-iget (dex-iget-object o "~Outline;" "mRect" "~Rect;") "~Rect;" "left"
                                    "I")))
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-int-to-float (dex-iget (dex-iget-object o "~Outline;" "mRect" "~Rect;") "~Rect;" "top"
                                    "I")))
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-int-to-float (dex-iget (dex-iget-object o "~Outline;" "mRect" "~Rect;") "~Rect;" "right"
                                    "I")))
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-int-to-float (dex-iget (dex-iget-object o "~Outline;" "mRect" "~Rect;") "~Rect;" "bottom"
                                    "I")))
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-invoke-static "~Math;" "max" "(FF)F" (dex-int-to-float 0)
                  (dex-iget o "~Outline;" "mRadius" "F"))))
            (if (and
                  (and
                    (dex-if-nez (dex-invoke-virtual n "~RenderNode;" "getClipToOutline" "()Z"))
                    (dex-if-eq (dex-iget o "~Outline;" "mMode" "I") (dex-sget "~Outline;" "MODE_PATH" "I")))
                  (dex-if-nez (dex-iget-object o "~Outline;" "mPath" "Landroid/graphics/Path;")))
              (progn
                (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V" 2)
                (java-self "path" this (dex-iget-object o "~Outline;" "mPath" "Landroid/graphics/Path;")))
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V" 0)))
          (if (dex-if-nez (dex-invoke-virtual n "~RenderNode;" "hasClipRect" "()Z"))
            (progn
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V" 1)
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-int-to-float (dex-iget (dex-invoke-virtual n "~RenderNode;" "clipRect" "()~Rect;")
                                    "~Rect;" "left" "I")))
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-int-to-float (dex-iget (dex-invoke-virtual n "~RenderNode;" "clipRect" "()~Rect;")
                                    "~Rect;" "top" "I")))
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-int-to-float (dex-iget (dex-invoke-virtual n "~RenderNode;" "clipRect" "()~Rect;")
                                    "~Rect;" "right" "I")))
              (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
                (dex-int-to-float (dex-iget (dex-invoke-virtual n "~RenderNode;" "clipRect" "()~Rect;")
                                    "~Rect;" "bottom" "I"))))
            (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V" 0))
          (java-for-each (b "~List;" (dex-invoke-virtual list "~DisplayList;" "bitmaps" "()~List;")
                           :as "~Bitmap;")
            (java-self "bitmap" this b))
          (let ((segments (dex-invoke-virtual list "~DisplayList;" "segmentCount" "()I")))
            (let* ((i 0))
              (java-loop ((dex-if-lt i segments) (setq i (dex-add-int i 1)))
                (let ((s (dex-invoke-virtual list "~DisplayList;" "segment" "(I)[B" i)))
                  (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "bytes" "([BII)V" s 0
                    (dex-array-length s))
                  (when (dex-if-lt i (dex-invoke-virtual list "~DisplayList;" "childCount" "()I"))
                    (java-self "node" this (dex-invoke-virtual list "~DisplayList;" "child" "(I)~RenderNode;"
                                             i))))))
            (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
              (dex-sget-byte "~DisplayList;" "NODE_END" "B")))))))
  (:method "bitmap" "(~Bitmap;)V" (b) (:private)
    (when (dex-if-nez (dex-invoke-virtual (java-field "bitmaps") "~ArrayList;" "contains" "(~Object;)Z" b))
      (java-return))
    (let ((d (dex-invoke-virtual b "~Bitmap;" "drawingOrNull" "()~DisplayList;")))
      (let ((ops 0))
        (when (and (dex-if-nez d) (not (dex-if-nez (dex-invoke-virtual d "~DisplayList;" "isEmpty" "()Z"))))
          (progn
            (dex-invoke-virtual d "~DisplayList;" "finish" "()V")
            (java-for-each (inner "~List;" (dex-invoke-virtual d "~DisplayList;" "bitmaps" "()~List;")
                             :as "~Bitmap;")
              (java-self "bitmap" this inner))
            (let ((f (java-new :self "(II)V" (dex-invoke-virtual b "~Bitmap;" "getWidth" "()I")
                       (dex-invoke-virtual b "~Bitmap;" "getHeight" "()I"))))
              (java-self "list" f d)
              (let* ((i 0))
                (java-loop ((dex-if-lt i (dex-invoke-virtual (dex-iget-object f :self "bitmaps" "~ArrayList;")
                                           "~ArrayList;" "size" "()I"))
                            (setq i (dex-add-int i 1)))
                  (when (dex-if-nez (dex-invoke-virtual (java-field "bitmaps") "~ArrayList;" "contains"
                                      "(~Object;)Z" (dex-check-cast "~Bitmap;"
                                                      (dex-invoke-virtual
                                                        (dex-iget-object f :self "bitmaps" "~ArrayList;")
                                                        "~ArrayList;" "get" "(I)~Object;" i))))
                    (return-from continue))
                  (dex-invoke-virtual (java-field "bitmaps") "~ArrayList;" "add" "(~Object;)Z"
                    (dex-check-cast "~Bitmap;"
                      (dex-invoke-virtual (dex-iget-object f :self "bitmaps" "~ArrayList;") "~ArrayList;"
                        "get" "(I)~Object;" i)))
                  (dex-invoke-virtual (java-field "drawings") "~ArrayList;" "add" "(~Object;)Z"
                    (dex-check-cast "[B" (dex-invoke-virtual
                                           (dex-iget-object f :self "drawings" "~ArrayList;") "~ArrayList;"
                                           "get" "(I)~Object;" i)))
                  (dex-invoke-virtual (java-field "uploads") "~ArrayList;" "add" "(~Object;)Z"
                    (dex-check-cast "[I" (dex-invoke-virtual (dex-iget-object f :self "uploads" "~ArrayList;")
                                           "~ArrayList;" "get" "(I)~Object;" i)))))
              (setq ops (dex-invoke-static "~Arrays;" "copyOf" "([BI)[B"
                          (dex-invoke-virtual (dex-iget-object f :self "w" "~DisplayList$Writer;")
                            "~DisplayList$Writer;" "array" "()[B")
                          (dex-invoke-virtual (dex-iget-object f :self "w" "~DisplayList$Writer;")
                            "~DisplayList$Writer;" "size" "()I")))
              (dex-invoke-virtual d "~DisplayList;" "clear" "()V"))))
        (dex-invoke-virtual (java-field "bitmaps") "~ArrayList;" "add" "(~Object;)Z" b)
        (dex-invoke-virtual (java-field "drawings") "~ArrayList;" "add" "(~Object;)Z" ops)
        (dex-invoke-virtual (java-field "uploads") "~ArrayList;" "add" "(~Object;)Z"
          (dex-invoke-virtual b "~Bitmap;" "takePixels" "()[I")))))
  (:method "list" "(~DisplayList;)V" (list) (:private)
    (java-for-each (b "~List;" (dex-invoke-virtual list "~DisplayList;" "bitmaps" "()~List;") :as "~Bitmap;")
      (java-self "bitmap" this b))
    (let ((segments (dex-invoke-virtual list "~DisplayList;" "segmentCount" "()I")))
      (let* ((i 0))
        (java-loop ((dex-if-lt i segments) (setq i (dex-add-int i 1)))
          (let ((s (dex-invoke-virtual list "~DisplayList;" "segment" "(I)[B" i)))
            (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "bytes" "([BII)V" s 0
              (dex-array-length s))
            (when (dex-if-lt i (dex-invoke-virtual list "~DisplayList;" "childCount" "()I"))
              (java-self "node" this (dex-invoke-virtual list "~DisplayList;" "child" "(I)~RenderNode;" i))))))))
  (:method "drawings" "()~List;" () (:public) (java-return (java-field "drawings")))
  (:method "uploads" "()~List;" () (:public) (java-return (java-field "uploads")))
  (:method "path" "(Landroid/graphics/Path;)V" (p) (:private)
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "u8" "(I)V"
      (dex-invoke-virtual (dex-invoke-virtual p "Landroid/graphics/Path;" "getFillType" "()~Path$FillType;")
        "~Path$FillType;" "ordinal" "()I"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V"
      (dex-invoke-virtual p "Landroid/graphics/Path;" "verbCount" "()I"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "i32" "(I)V"
      (dex-invoke-virtual p "Landroid/graphics/Path;" "pointCount" "()I"))
    (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "bytes" "([BII)V"
      (dex-invoke-virtual p "Landroid/graphics/Path;" "verbs" "()[B") 0
      (dex-invoke-virtual p "Landroid/graphics/Path;" "verbCount" "()I"))
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-invoke-virtual p "Landroid/graphics/Path;" "pointCount" "()I"))
                  (setq i (dex-add-int i 1)))
        (dex-invoke-virtual (java-field "w") "~DisplayList$Writer;" "f32" "(F)V"
          (dex-aget (dex-invoke-virtual p "Landroid/graphics/Path;" "points" "()[F") i))))))
(java-class "~Host;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "roots" "~ArrayList;" (:private :static :final))
  (:field "nodes" "~HashMap;" (:private :static :final))
  (:field "frames" "J" (:private :static))
  (:field "TRACE" "Z" (:private :static :final))
  (:field "touched" "~ViewRootImpl;" (:private :static))
  (:super-init "()V" () (:private :constructor))
  (:method "attach" "(~ViewRootImpl;)V" (root) (:public :static :synchronized)
    (let ((at (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "size" "()I")))
      (let ((a (dex-invoke-virtual root "~ViewRootImpl;" "getWindowAttributes"
                 "()~WindowManager$LayoutParams;")))
        (when (and
                (and
                  (dex-if-nez a)
                  (dex-if-eq (dex-iget a "~WindowManager$LayoutParams;" "type" "I")
                    (dex-sget "~WindowManager$LayoutParams;" "TYPE_BASE_APPLICATION" "I")))
                (dex-if-nez (dex-iget-object a "~WindowManager$LayoutParams;" "token" "~IBinder;")))
          (let* ((i 0))
            (java-loop ((and
                          (dex-if-lt i (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "size" "()I"))
                          (dex-if-eq at (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "size" "()I")))
                        (setq i (dex-add-int i 1)))
              (let ((b (dex-invoke-virtual
                         (dex-check-cast "~ViewRootImpl;"
                           (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "get" "(I)~Object;" i))
                         "~ViewRootImpl;" "getWindowAttributes" "()~WindowManager$LayoutParams;")))
                (when (and
                        (dex-if-nez b)
                        (dex-if-eq (dex-iget-object b "~WindowManager$LayoutParams;" "token" "~IBinder;")
                          (dex-iget-object a "~WindowManager$LayoutParams;" "token" "~IBinder;")))
                  (setq at i))))))
        (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "add" "(I~Object;)V" at root)
        (when (dex-if-nez (java-sget "TRACE"))
          (dex-invoke-static "~Log;" "d" "(~String;~String;)I" (dex-const-string "snx")
            (java-string "window " ("~Object;" root) " attached, "
              ("I" (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "size" "()I")) " now"))))))
  (:method "detach" "(~ViewRootImpl;)V" (root) (:public :static)
    (let ((drew 0))
      (let ((%monitor-1 (dex-const-class :self)))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (progn
            (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "remove" "(~Object;)Z" root)
            (setq drew (b2i (dex-if-nez (dex-check-cast "~RenderNode;"
                                          (dex-invoke-virtual (java-sget "nodes") "~HashMap;" "remove"
                                            "(~Object;)~Object;" root)))))
            (when (dex-if-nez (java-sget "TRACE"))
              (dex-invoke-static "~Log;" "d" "(~String;~String;)I" (dex-const-string "snx")
                (java-string "window " ("~Object;" root) " detached, "
                  ("I" (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "size" "()I")) " left"))))
          (dex-monitor-exit %monitor-1)))
      (when (dex-if-nez drew) (java-static "present"))))
  (:method "resize" "(II)V" (width height) (:public :static)
    (when (dex-if-ne (dex-invoke-static "~Looper;" "myLooper" "()~Looper;")
            (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))
      (progn
        (dex-invoke-virtual
          (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))
          "~Handler;" "post" "(~Runnable;)Z"
          (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-static :self "lambda$resize$0" "(II)V") width
            height))
        (java-return)))
    (let ((all 0))
      (let ((%monitor-1 (dex-const-class :self)))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (setq all (dex-check-cast "[~ViewRootImpl;"
                      (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "toArray" "([~Object;)[~Object;"
                        (dex-new-array "[~ViewRootImpl;" 0))))
          (dex-monitor-exit %monitor-1)))
      (java-for-each (r "[~ViewRootImpl;" all)
        (dex-invoke-virtual r "~ViewRootImpl;" "resize" "(II)V" width height))))
  (:method "touchTarget" "(FFI~List;)~ViewRootImpl;" (x y action outside) (:public :static)
    (let ((%monitor-1 (dex-const-class :self)))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (progn
          (when (and
                  (and
                    (dex-if-ne action (dex-sget "~MotionEvent;" "ACTION_DOWN" "I"))
                    (dex-if-nez (java-sget "touched")))
                  (dex-if-nez (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "contains" "(~Object;)Z"
                                (java-sget "touched"))))
            (java-return (java-sget "touched")))
          (java-sput "touched" 0)
          (let* ((i (dex-sub-int (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "size" "()I") 1)))
            (java-loop ((and (dex-if-gez i) (dex-if-eqz (java-sget "touched"))) (setq i (dex-sub-int i 1)))
              (let ((r (dex-check-cast "~ViewRootImpl;"
                         (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "get" "(I)~Object;" i))))
                (let ((flags (dex-invoke-virtual r "~ViewRootImpl;" "windowFlags" "()I")))
                  (let ((takes (b2i (dex-if-eqz (dex-and-int flags (dex-sget "~WindowManager$LayoutParams;"
                                                                     "FLAG_NOT_TOUCHABLE" "I"))))))
                    (let ((modal (b2i (dex-if-eqz (dex-and-int flags (dex-or-int
                                                                       (dex-sget
                                                                         "~WindowManager$LayoutParams;"
                                                                         "FLAG_NOT_FOCUSABLE" "I")
                                                                       (dex-sget
                                                                         "~WindowManager$LayoutParams;"
                                                                         "FLAG_NOT_TOUCH_MODAL" "I")))))))
                      (if (and
                            (dex-if-nez takes)
                            (or
                              (dex-if-nez (dex-invoke-virtual r "~ViewRootImpl;" "frameContains" "(FF)Z" x y))
                              (dex-if-nez modal)))
                        (java-sput "touched" r)
                        (when (and
                                (dex-if-eq action (dex-sget "~MotionEvent;" "ACTION_DOWN" "I"))
                                (dex-if-nez (dex-and-int flags (dex-sget "~WindowManager$LayoutParams;"
                                                                 "FLAG_WATCH_OUTSIDE_TOUCH" "I"))))
                          (dex-invoke-interface outside "~List;" "add" "(~Object;)Z" r)))))))))
          (java-return (java-sget "touched")))
        (dex-monitor-exit %monitor-1))))
  (:method "keyTarget" "()~ViewRootImpl;" () (:public :static :synchronized)
    (let* ((i (dex-sub-int (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "size" "()I") 1)))
      (java-loop ((dex-if-gez i) (setq i (dex-sub-int i 1)))
        (when (dex-if-eqz (dex-and-int
                            (dex-invoke-virtual
                              (dex-check-cast "~ViewRootImpl;"
                                (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "get" "(I)~Object;" i))
                              "~ViewRootImpl;" "windowFlags" "()I")
                            (dex-sget "~WindowManager$LayoutParams;" "FLAG_NOT_FOCUSABLE" "I")))
          (java-return (dex-check-cast "~ViewRootImpl;"
                         (dex-invoke-virtual (java-sget "roots") "~ArrayList;" "get" "(I)~Object;" i))))))
    (java-return 0))
  (:method "touch" "(~MotionEvent;)V" (e) (:static)
    (let ((outside (java-new "~ArrayList;" "()V")))
      (let ((root (java-static "touchTarget" (dex-invoke-virtual e "~MotionEvent;" "getX" "()F")
                    (dex-invoke-virtual e "~MotionEvent;" "getY" "()F")
                    (dex-invoke-virtual e "~MotionEvent;" "getActionMasked" "()I") outside)))
        (java-for-each (r "~ArrayList;" outside :as "~ViewRootImpl;" :by dex-invoke-virtual)
          (let ((o (dex-invoke-static "~MotionEvent;" "obtain" "(~MotionEvent;)~MotionEvent;" e)))
            (dex-invoke-virtual o "~MotionEvent;" "setAction" "(I)V"
              (dex-sget "~MotionEvent;" "ACTION_OUTSIDE" "I"))
            (dex-invoke-virtual r "~ViewRootImpl;" "dispatchInputEvent" "(~InputEvent;)Z" o)))
        (when (dex-if-nez root)
          (dex-invoke-virtual root "~ViewRootImpl;" "dispatchInputEvent" "(~InputEvent;)Z" e)))))
  (:method "frames" "()J" () (:public :static) (java-return (java-sget "frames")))
  (:method "draw" "(~ViewRootImpl;~RenderNode;)V" (root node) (:public :static)
    (let ((%monitor-1 (dex-const-class :self)))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-check-cast "~RenderNode;"
          (dex-invoke-virtual (java-sget "nodes") "~HashMap;" "put" "(~Object;~Object;)~Object;" root node))
        (dex-monitor-exit %monitor-1)))
    (java-static "present"))
  (:method "refresh" "()V" () (:static) (java-static "present"))
  (:method "present" "()V" () (:private :static)
    (let ((frame 0))
      (let ((%monitor-1 (dex-const-class :self)))
        (dex-monitor-enter %monitor-1)
        (unwind-protect
          (let ((list (java-new "~ArrayList;" "()V")))
            (let ((width 0))
              (let ((height 0))
                (java-for-each (r "~ArrayList;" (java-sget "roots") :as "~ViewRootImpl;"
                                 :by dex-invoke-virtual)
                  (let ((n (dex-check-cast "~RenderNode;"
                             (dex-invoke-virtual (java-sget "nodes") "~HashMap;" "get" "(~Object;)~Object;" r))))
                    (when (dex-if-eqz n) (return-from continue))
                    (dex-invoke-virtual list "~ArrayList;" "add" "(~Object;)Z" n)
                    (setq width (dex-invoke-static "~Math;" "max" "(II)I" width
                                  (dex-invoke-virtual r "~ViewRootImpl;" "width" "()I")))
                    (setq height (dex-invoke-static "~Math;" "max" "(II)I" height
                                   (dex-invoke-virtual r "~ViewRootImpl;" "height" "()I")))))
                (when (dex-if-nez (dex-invoke-virtual list "~ArrayList;" "isEmpty" "()Z")) (java-return))
                (setq frame (dex-invoke-static "~Frame;" "flatten" "(~List;II)~Frame;" list width height))
                (java-sput "frames" (dex-add-long (java-sget "frames") 1)))))
          (dex-monitor-exit %monitor-1)))
      (when (dex-if-nez (java-sget "TRACE"))
        (dex-invoke-static "~Log;" "d" "(~String;~String;)I" (dex-const-string "snx")
          (java-string "frame " ("J" (java-sget "frames")) ": "
            ("I" (dex-invoke-virtual frame "~Frame;" "size" "()I")) " bytes, "
            ("I" (dex-invoke-virtual frame "~Frame;" "nodes" "()I")) " nodes")))
      (dex-invoke-static "~Window;" "present" "(~Frame;)V" frame)))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "roots" (java-new "~ArrayList;" "()V"))
    (java-sput "nodes" (java-new "~HashMap;" "()V"))
    (java-sput "TRACE" (dex-invoke-static "~Boolean;" "getBoolean" "(~String;)Z"
                         (dex-const-string "snx.android.trace_frames"))))
  (:method "lambda$resize$0" "(II)V" (width height) (:private :static :synthetic)
    (java-static "resize" width height)))
(java-class "~Window;"
  (:super "~Object;" :access (:public :final) :source t)
  (:fields "Z" (:private :static) "open" "failed")
  (:field "headless" "Z" (:private :static :final))
  (:field "events" "[F" (:private :static :final))
  (:field "downTime" "J" (:private :static))
  (:field "POLL_MS" "I" (:private :static :final) 4)
  (:field "tapFrames" "[J" (:private :static :final))
  (:field "tapPoints" "[[F" (:private :static :final))
  (:field "frames" "J" (:private :static))
  (:field "keyFrames" "[J" (:private :static :final))
  (:field "keyPace" "I" (:private :static :final))
  (:field "keyTexts" "[~String;" (:private :static :final))
  (:field "appFrames" "Z" (:private :static :volatile))
  (:field "lastPresent" "J" (:private :static :volatile))
  (:field "refreshing" "~AtomicBoolean;" (:private :static :final))
  (:stub "nativeAppPresents" "()J" (:private :static :native))
  (:super-init "()V" () (:private :constructor))
  (:method "present" "(~Frame;)V" (frame) (:static :synchronized)
    (when (or (dex-if-nez (java-sget "headless")) (dex-if-nez (java-sget "failed"))) (java-return))
    (dex-try
      (progn
        (when (not (dex-if-nez (java-sget "open")))
          (progn
            (java-sput "open" (java-static "nativeOpen" (dex-iget frame "~Frame;" "width" "I")
                                (dex-iget frame "~Frame;" "height" "I")
                                (dex-invoke-static "~Main;" "processName" "()~String;")))
            (when (not (dex-if-nez (java-sget "open")))
              (progn
                (java-sput "failed" 1)
                (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "snx")
                  (dex-const-string "no Vulkan renderer: running headless"))
                (java-return)))
            (when (dex-if-nez (java-static "nativeHasWindow"))
              (dex-invoke-virtual
                (dex-invoke-virtual (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;") "~Looper;"
                  "getQueue" "()~MessageQueue;") "~MessageQueue;" "setWaiter"
                "(Landroid/os/MessageQueue$Waiter;)V" (java-new "~Window$Pump;" "()V")))))
        (let ((bitmaps (dex-invoke-virtual frame "~Frame;" "bitmaps" "()~List;")))
          (let ((n (dex-invoke-interface bitmaps "~List;" "size" "()I")))
            (let ((info (dex-new-array "[I" (dex-mul-int 3 n))))
              (let* ((i 0))
                (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
                  (let ((b (dex-check-cast "~Bitmap;"
                             (dex-invoke-interface bitmaps "~List;" "get" "(I)~Object;" i))))
                    (let* ((%array-3 info) (%index-4 (dex-mul-int 3 i)))
                      (dex-aput %array-3 %index-4 (dex-invoke-virtual b "~Bitmap;" "id" "()I")))
                    (let* ((%array-5 info) (%index-6 (dex-add-int (dex-mul-int 3 i) 1)))
                      (dex-aput %array-5 %index-6 (dex-invoke-virtual b "~Bitmap;" "getWidth" "()I")))
                    (let* ((%array-7 info) (%index-8 (dex-add-int (dex-mul-int 3 i) 2)))
                      (dex-aput %array-7 %index-8 (dex-invoke-virtual b "~Bitmap;" "getHeight" "()I"))))))
              (java-static "nativePresent" (dex-iget frame "~Frame;" "width" "I")
                (dex-iget frame "~Frame;" "height" "I") (dex-invoke-virtual frame "~Frame;" "bytes" "()[B")
                (dex-invoke-virtual frame "~Frame;" "size" "()I") info
                (dex-check-cast "[[I" (dex-invoke-interface
                                        (dex-invoke-virtual frame "~Frame;" "uploads" "()~List;") "~List;"
                                        "toArray" "([~Object;)[~Object;" (dex-new-array "[[I" 0)))
                (dex-check-cast "[[B" (dex-invoke-interface
                                        (dex-invoke-virtual frame "~Frame;" "drawings" "()~List;") "~List;"
                                        "toArray" "([~Object;)[~Object;" (dex-new-array "[[B" 0)))
                (dex-invoke-static "~Bitmap;" "takeFreed" "()[I"))
              (java-sput "lastPresent" (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J"))
              (when (not (dex-if-nez (java-sget "appFrames")))
                (progn
                  (java-static "script" (let* ((%old-10 (java-sget "frames"))
                                               (%new-11 (dex-add-long %old-10 1)))
                                          (java-sput "frames" %new-11)
                                          %new-11))
                  (java-static "scriptKeys" (java-sget "frames"))))))))
      (:catch ("~UnsatisfiedLinkError;") e
        (java-sput "failed" 1)
        (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "snx")
          (dex-const-string "no renderer in this runtime: running headless")))))
  (:method "rotate" "(II)V" (width height) (:public :static)
    (let ((%monitor-1 (dex-const-class :self)))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (when (dex-if-nez (java-sget "open")) (java-static "nativeResize" width height))
        (dex-monitor-exit %monitor-1)))
    (dex-invoke-static "~Device;" "resize" "(II)V" width height)
    (dex-invoke-static "~Host;" "resize" "(II)V" width height))
  (:method "script" "(J)V" (frame) (:private :static)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-array-length (java-sget "tapFrames"))) (setq i (dex-add-int i 1)))
        (let ((action (if (dex-if-eqz (dex-cmp-long frame (dex-aget-wide (java-sget "tapFrames") i)))
                        (dex-sget "~MotionEvent;" "ACTION_DOWN" "I")
                        (if (dex-if-eqz (dex-cmp-long frame (dex-add-long
                                                              (dex-aget-wide (java-sget "tapFrames") i)
                                                              (dex-int-to-long 3))))
                          (dex-sget "~MotionEvent;" "ACTION_UP" "I")
                          -1))))
          (when (dex-if-ltz action) (return-from continue))
          (let ((x (dex-aget (dex-aget-object (java-sget "tapPoints") i) 0)))
            (let ((y (dex-aget (dex-aget-object (java-sget "tapPoints") i) 1)))
              (dex-invoke-virtual
                (java-new "~Handler;" "(~Looper;)V"
                  (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")) "~Handler;" "post"
                "(~Runnable;)Z" (dex-invoke-custom "~Runnable;" "run" "()V"
                                  (:invoke-static :self "lambda$script$0" "(IFF)V") action x y))))))))
  (:method "keyOf" "(C)[I" (c) (:static)
    (when (dex-if-eq c 10) (java-return (java-array "[I" (dex-sget "~KeyEvent;" "KEYCODE_ENTER" "I") 0)))
    (java-for-each (meta "[I" (java-array "[I" 0 (dex-sget "~KeyEvent;" "META_SHIFT_ON" "I")))
      (let* ((code 1))
        (java-loop ((dex-if-lt code 300) (setq code (dex-add-int code 1)))
          (when (dex-if-eq
                  (dex-invoke-virtual
                    (java-new "~KeyEvent;" "(JJIIII)V" (dex-int-to-long 0) (dex-int-to-long 0)
                      (dex-sget "~KeyEvent;" "ACTION_DOWN" "I") code 0 meta) "~KeyEvent;" "getUnicodeChar"
                    "()I") c)
            (java-return (java-array "[I" code meta))))))
    (java-return 0))
  (:method "scriptKeys" "(J)V" (frame) (:private :static)
    (let* ((i 0))
      (java-loop ((dex-if-lt i (dex-array-length (java-sget "keyFrames"))) (setq i (dex-add-int i 1)))
        (let ((k (dex-sub-long frame (dex-aget-wide (java-sget "keyFrames") i))))
          (when (or
                  (or
                    (dex-if-ltz (dex-cmp-long k (dex-int-to-long 0)))
                    (dex-if-nez (dex-cmp-long (dex-rem-long k (dex-int-to-long (java-sget "keyPace")))
                                  (dex-int-to-long 0))))
                  (dex-if-gez (dex-cmp-long (dex-div-long k (dex-int-to-long (java-sget "keyPace")))
                                (dex-int-to-long (dex-invoke-virtual
                                                   (dex-aget-object (java-sget "keyTexts") i) "~String;"
                                                   "length" "()I")))))
            (return-from continue))
          (let ((c (dex-invoke-virtual (dex-aget-object (java-sget "keyTexts") i) "~String;" "charAt" "(I)C"
                     (dex-long-to-int (dex-div-long k (dex-int-to-long (java-sget "keyPace")))))))
            (dex-invoke-virtual
              (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))
              "~Handler;" "post" "(~Runnable;)Z"
              (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-static :self "lambda$scriptKeys$1" "(C)V")
                c)))))))
  (:method "poll" "()V" () (:static)
    (let ((n (java-static "nativePoll" (java-sget "events"))))
      (let* ((i 0))
        (java-loop ((dex-if-lt i n) (setq i (dex-add-int i 1)))
          (let ((o (dex-mul-int 8 i)))
            (let ((kind (dex-float-to-int (dex-aget (java-sget "events") o))))
              (let ((action (dex-float-to-int (dex-aget (java-sget "events") (dex-add-int o 1)))))
                (let ((root (dex-invoke-static "~Host;" "keyTarget" "()~ViewRootImpl;")))
                  (let ((now (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J")))
                    (block break-3
                      (let ((%switch-4 kind))
                        (tagbody
                          (dex-sparse-switch %switch-4 ((1) case-5) ((2) case-6) ((3) case-7) ((4) case-8)
                            (:default case-9))
                          case-5
                          (let ((a (if (dex-if-eqz action)
                                     (dex-sget "~MotionEvent;" "ACTION_DOWN" "I")
                                     (if (dex-if-eq action 1)
                                       (dex-sget "~MotionEvent;" "ACTION_UP" "I")
                                       (dex-sget "~MotionEvent;" "ACTION_MOVE" "I")))))
                            (when (dex-if-eq a (dex-sget "~MotionEvent;" "ACTION_DOWN" "I"))
                              (java-sput "downTime" now))
                            (let ((e (dex-invoke-static "~MotionEvent;" "obtain" "(JJIFFI)~MotionEvent;"
                                       (java-sget "downTime") now a
                                       (dex-aget (java-sget "events") (dex-add-int o 2))
                                       (dex-aget (java-sget "events") (dex-add-int o 3)) 0)))
                              (dex-invoke-virtual e "~MotionEvent;" "setSource" "(I)V"
                                (dex-sget "~InputDevice;" "SOURCE_TOUCHSCREEN" "I"))
                              (dex-invoke-static "~Host;" "touch" "(~MotionEvent;)V" e)))
                          (return-from break-3)
                          case-6
                          (when (or (dex-if-eqz root) (dex-if-gt action 1)) (return-from break-3))
                          (let ((code (java-static "keyCode" (dex-float-to-int (dex-aget (java-sget "events")
                                                                                 (dex-add-int o 4))))))
                            (when (dex-if-eq code (dex-sget "~KeyEvent;" "KEYCODE_UNKNOWN" "I"))
                              (return-from break-3))
                            (let ((meta (java-static "meta" (dex-float-to-int (dex-aget (java-sget "events")
                                                                                (dex-add-int o 5))))))
                              (dex-invoke-virtual root "~ViewRootImpl;" "dispatchInputEvent" "(~InputEvent;)Z"
                                (java-new "~KeyEvent;" "(JJIIII)V" now now
                                  (if (dex-if-eqz action)
                                    (dex-sget "~KeyEvent;" "ACTION_DOWN" "I")
                                    (dex-sget "~KeyEvent;" "ACTION_UP" "I")) code 0 meta))))
                          (return-from break-3)
                          case-7
                          (let ((w (dex-float-to-int (dex-aget (java-sget "events") (dex-add-int o 2)))))
                            (let ((h (dex-float-to-int (dex-aget (java-sget "events") (dex-add-int o 3)))))
                              (dex-invoke-static "~Device;" "resize" "(II)V" w h)
                              (dex-invoke-static "~Host;" "resize" "(II)V" w h)))
                          (return-from break-3)
                          case-8
                          (dex-invoke-static "~Activities;" "finishAll" "()V")
                          (return-from break-3)
                          case-9
                          (return-from break-3)))))))))))))
  (:method "keyCode" "(I)I" (sdl) (:static)
    (when (and (dex-if-ge sdl 97) (dex-if-le sdl 122))
      (java-return (dex-add-int (dex-sget "~KeyEvent;" "KEYCODE_A" "I") (dex-sub-int sdl 97))))
    (when (and (dex-if-ge sdl 48) (dex-if-le sdl 57))
      (java-return (dex-add-int (dex-sget "~KeyEvent;" "KEYCODE_0" "I") (dex-sub-int sdl 48))))
    (java-return (block switch-1
                   (let ((%switch-2 sdl))
                     (tagbody
                       (dex-sparse-switch %switch-2 ((13) case-3) ((8) case-4) ((127) case-5) ((9) case-6)
                         ((27) case-7) ((32) case-8) ((45) case-9) ((61) case-10) ((91) case-11)
                         ((93) case-12) ((92) case-13) ((59) case-14) ((39) case-15) ((44) case-16)
                         ((46) case-17) ((47) case-18) ((96) case-19) ((1073741903) case-20)
                         ((1073741904) case-21) ((1073741905) case-22) ((1073741906) case-23)
                         ((1073741898) case-24) ((1073741901) case-25) ((1073741899) case-26)
                         ((1073741902) case-27) ((1073742049 1073742053) case-28)
                         ((1073742048 1073742052) case-29) (:default case-30))
                       case-3
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_ENTER" "I"))
                       case-4
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_DEL" "I"))
                       case-5
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_FORWARD_DEL" "I"))
                       case-6
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_TAB" "I"))
                       case-7
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_ESCAPE" "I"))
                       case-8
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_SPACE" "I"))
                       case-9
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_MINUS" "I"))
                       case-10
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_EQUALS" "I"))
                       case-11
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_LEFT_BRACKET" "I"))
                       case-12
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_RIGHT_BRACKET" "I"))
                       case-13
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_BACKSLASH" "I"))
                       case-14
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_SEMICOLON" "I"))
                       case-15
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_APOSTROPHE" "I"))
                       case-16
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_COMMA" "I"))
                       case-17
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_PERIOD" "I"))
                       case-18
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_SLASH" "I"))
                       case-19
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_GRAVE" "I"))
                       case-20
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_DPAD_RIGHT" "I"))
                       case-21
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_DPAD_LEFT" "I"))
                       case-22
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_DPAD_DOWN" "I"))
                       case-23
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_DPAD_UP" "I"))
                       case-24
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_MOVE_HOME" "I"))
                       case-25
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_MOVE_END" "I"))
                       case-26
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_PAGE_UP" "I"))
                       case-27
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_PAGE_DOWN" "I"))
                       case-28
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_SHIFT_LEFT" "I"))
                       case-29
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_CTRL_LEFT" "I"))
                       case-30
                       (return-from switch-1 (dex-sget "~KeyEvent;" "KEYCODE_UNKNOWN" "I")))))))
  (:method "meta" "(I)I" (mod) (:static)
    (let ((m 0))
      (when (dex-if-nez (dex-and-int mod 3))
        (setq m (dex-or-int m (dex-sget "~KeyEvent;" "META_SHIFT_ON" "I"))))
      (when (dex-if-nez (dex-and-int mod 192))
        (setq m (dex-or-int m (dex-sget "~KeyEvent;" "META_CTRL_ON" "I"))))
      (when (dex-if-nez (dex-and-int mod 768))
        (setq m (dex-or-int m (dex-sget "~KeyEvent;" "META_ALT_ON" "I"))))
      (when (dex-if-nez (dex-and-int mod 8192))
        (setq m (dex-or-int m (dex-sget "~KeyEvent;" "META_CAPS_LOCK_ON" "I"))))
      (java-return m)))
  (:todo "nativeOpen" "(II~String;)Z" (width height title) (:private :static :native))
  (:stub "nativeHasWindow" "()Z" (:private :static :native))
  (:todo "nativeResize" "(II)V" (width height) (:private :static :native))
  (:todo "nativePresent" "(II[BI[I[[I[[B[I)V" (width height list size info pixels drawings freed)
    (:private :static :native))
  (:todo "nativePoll" "([F)I" (events) (:private :static :native))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "headless" (dex-invoke-static "~Boolean;" "getBoolean" "(~String;)Z"
                            (dex-const-string "snx.android.headless")))
    (java-sput "events" (dex-new-array "[F" (dex-mul-int 8 64)))
    (java-sput "keyPace" (dex-invoke-static "~Math;" "max" "(II)I" 1
                           (dex-invoke-static "~Integer;" "parseInt" "(~String;)I"
                             (dex-invoke-static "~System;" "getProperty" "(~String;~String;)~String;"
                               (dex-const-string "snx.android.key_frames") (dex-const-string "4")))))
    (let ((keys (dex-invoke-static "~System;" "getProperty" "(~String;)~String;"
                  (dex-const-string "snx.android.type"))))
      (let ((parts (if (and
                         (dex-if-nez keys)
                         (not (dex-if-nez (dex-invoke-virtual keys "~String;" "isEmpty" "()Z"))))
                     (dex-invoke-virtual keys "~String;" "split" "(~String;)[~String;"
                       (dex-const-string "\\|"))
                     (dex-new-array "[~String;" 0))))
        (java-sput "keyFrames" (dex-new-array "[J" (dex-array-length parts)))
        (java-sput "keyTexts" (dex-new-array "[~String;" (dex-array-length parts)))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-array-length parts)) (setq i (dex-add-int i 1)))
            (let ((colon (dex-invoke-virtual (dex-aget-object parts i) "~String;" "indexOf" "(I)I" 58)))
              (let* ((%array-3 (java-sget "keyFrames")) (%index-4 i))
                (dex-aput-wide %array-3 %index-4
                  (dex-invoke-static "~Long;" "parseLong" "(~String;)J"
                    (dex-invoke-virtual (dex-aget-object parts i) "~String;" "substring" "(II)~String;" 0
                      colon))))
              (let* ((%array-5 (java-sget "keyTexts")) (%index-6 i))
                (dex-aput-object %array-5 %index-6
                  (dex-invoke-virtual
                    (dex-invoke-virtual (dex-aget-object parts i) "~String;" "substring" "(I)~String;"
                      (dex-add-int colon 1)) "~String;" "replace" "(~CharSequence;~CharSequence;)~String;"
                    (dex-const-string "\\n") (dex-const-string (dex-utf16 10))))))))))
    (let ((script (dex-invoke-static "~System;" "getProperty" "(~String;)~String;"
                    (dex-const-string "snx.android.taps"))))
      (let ((items (if (and
                         (dex-if-nez script)
                         (not (dex-if-nez (dex-invoke-virtual script "~String;" "isBlank" "()Z"))))
                     (dex-invoke-virtual (dex-invoke-virtual script "~String;" "trim" "()~String;") "~String;"
                       "split" "(~String;)[~String;" (dex-const-string "\\s+"))
                     (dex-new-array "[~String;" 0))))
        (java-sput "tapFrames" (dex-new-array "[J" (dex-array-length items)))
        (java-sput "tapPoints" (dex-new-array "[[F" (dex-array-length items)))
        (let* ((i-2 0))
          (java-loop ((dex-if-lt i-2 (dex-array-length items)) (setq i-2 (dex-add-int i-2 1)))
            (let ((fx (dex-invoke-virtual (dex-aget-object items i-2) "~String;" "split" "(~String;)[~String;"
                        (dex-const-string ":"))))
              (let ((xy (dex-invoke-virtual (dex-aget-object fx 1) "~String;" "split" "(~String;)[~String;"
                          (dex-const-string ","))))
                (let* ((%array-10 (java-sget "tapFrames")) (%index-11 i-2))
                  (dex-aput-wide %array-10 %index-11
                    (dex-invoke-static "~Long;" "parseLong" "(~String;)J" (dex-aget-object fx 0))))
                (let* ((%array-12 (java-sget "tapPoints")) (%index-13 i-2))
                  (dex-aput-object %array-12 %index-13
                    (java-array "[F"
                      (dex-invoke-static "~Float;" "parseFloat" "(~String;)F" (dex-aget-object xy 0))
                      (dex-invoke-static "~Float;" "parseFloat" "(~String;)F" (dex-aget-object xy 1)))))))))))
    (when (or
            (dex-if-gtz (dex-array-length (java-sget "tapFrames")))
            (dex-if-gtz (dex-array-length (java-sget "keyFrames"))))
      (let ((follower (java-new "~Thread;" "(~Runnable;~String;)V"
                        (dex-invoke-custom "~Runnable;" "run" "()V"
                          (:invoke-static :self "lambda$static$2" "()V")) (dex-const-string "snx-script"))))
        (dex-invoke-virtual follower "~Thread;" "setDaemon" "(Z)V" 1)
        (dex-invoke-virtual follower "~Thread;" "start" "()V")))
    (java-sput "refreshing" (java-new "~AtomicBoolean;" "()V"))
    (let ((end (dex-int-to-long 0)))
      (java-for-each (f "[J" (java-sget "tapFrames"))
        (setq end (dex-invoke-static "~Math;" "max" "(JJ)J" end (dex-add-long f (dex-int-to-long 3)))))
      (let* ((i-3 0))
        (java-loop ((dex-if-lt i-3 (dex-array-length (java-sget "keyFrames"))) (setq i-3 (dex-add-int i-3 1)))
          (setq end (dex-invoke-static "~Math;" "max" "(JJ)J" end
                      (dex-add-long (dex-aget-wide (java-sget "keyFrames") i-3)
                        (dex-mul-long
                          (dex-mul-long 2 (dex-int-to-long (dex-add-int
                                                             (dex-invoke-virtual
                                                               (dex-aget-object (java-sget "keyTexts") i-3)
                                                               "~String;" "length" "()I") 1)))
                          (dex-int-to-long (java-sget "keyPace"))))))))
      (let ((shots (dex-invoke-static "~System;" "getProperty" "(~String;~String;)~String;"
                     (dex-const-string "snx.android.shot_frames") (dex-const-string ""))))
        (java-for-each (f-2 "[~String;" (dex-invoke-virtual shots "~String;" "split" "(~String;)[~String;"
                                          (dex-const-string ",")))
          (dex-try
            (setq end (dex-invoke-static "~Math;" "max" "(JJ)J" end
                        (dex-invoke-static "~Long;" "parseLong" "(~String;)J"
                          (dex-invoke-virtual f-2 "~String;" "trim" "()~String;"))))
            (:catch ("Ljava/lang/NumberFormatException;") e)))
        (let ((last end))
          (when (and
                  (dex-if-gtz (dex-cmp-long last (dex-int-to-long 0)))
                  (not (dex-if-nez (java-sget "headless"))))
            (let ((refresher (java-new "~Thread;" "(~Runnable;~String;)V"
                               (dex-invoke-custom "~Runnable;" "run" "()V"
                                 (:invoke-static :self "lambda$static$3" "(J)V") last)
                               (dex-const-string "snx-refresh"))))
              (dex-invoke-virtual refresher "~Thread;" "setDaemon" "(Z)V" 1)
              (dex-invoke-virtual refresher "~Thread;" "start" "()V")))))))
  (:method "lambda$script$0" "(IFF)V" (action x y) (:private :static :synthetic)
    (let ((now (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J")))
      (when (dex-if-eq action (dex-sget "~MotionEvent;" "ACTION_DOWN" "I")) (java-sput "downTime" now))
      (let ((e (dex-invoke-static "~MotionEvent;" "obtain" "(JJIFFI)~MotionEvent;" (java-sget "downTime") now
                 action x y 0)))
        (dex-invoke-virtual e "~MotionEvent;" "setSource" "(I)V"
          (dex-sget "~InputDevice;" "SOURCE_TOUCHSCREEN" "I"))
        (dex-invoke-static "~Host;" "touch" "(~MotionEvent;)V" e))))
  (:method "lambda$scriptKeys$1" "(C)V" (c) (:private :static :synthetic)
    (let ((key (java-static "keyOf" c)))
      (let ((root (dex-invoke-static "~Host;" "keyTarget" "()~ViewRootImpl;")))
        (when (or (dex-if-eqz key) (dex-if-eqz root)) (java-return))
        (let ((now (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J")))
          (dex-invoke-virtual root "~ViewRootImpl;" "dispatchInputEvent" "(~InputEvent;)Z"
            (java-new "~KeyEvent;" "(JJIIII)V" now now (dex-sget "~KeyEvent;" "ACTION_DOWN" "I")
              (dex-aget key 0) 0 (dex-aget key 1)))
          (dex-invoke-virtual root "~ViewRootImpl;" "dispatchInputEvent" "(~InputEvent;)Z"
            (java-new "~KeyEvent;" "(JJIIII)V" now now (dex-sget "~KeyEvent;" "ACTION_UP" "I")
              (dex-aget key 0) 0 (dex-aget key 1)))))))
  (:method "lambda$static$2" "()V" () (:private :static :synthetic)
    (let ((seen (dex-int-to-long 0)))
      (dex-try
        (java-loop (t)
          (let ((n 0))
            (dex-try
              (setq n (java-static "nativeAppPresents"))
              (:catch ("~UnsatisfiedLinkError;") e (setq n (dex-int-to-long 0))))
            (java-loop ((dex-if-ltz (dex-cmp-long seen n)))
              (java-sput "appFrames" 1)
              (java-static "script" (setq seen (dex-add-long seen 1)))
              (java-static "scriptKeys" seen))
            (dex-invoke-static "~Thread;" "sleep" "(J)V" (dex-int-to-long 2))))
        (:catch ("~InterruptedException;") e-2))))
  (:method "lambda$static$4" "()V" () (:private :static :synthetic)
    (dex-invoke-virtual (java-sget "refreshing") "~AtomicBoolean;" "set" "(Z)V" 0)
    (when (dex-if-gez (dex-cmp-long
                        (dex-sub-long (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J")
                          (java-sget "lastPresent")) (dex-int-to-long 16)))
      (dex-invoke-static "~Host;" "refresh" "()V")))
  (:method "lambda$static$3" "(J)V" (last) (:private :static :synthetic)
    (dex-try
      (java-loop ((dex-if-ltz (dex-cmp-long (java-sget "frames") last)))
        (dex-invoke-static "~Thread;" "sleep" "(J)V" (dex-int-to-long 16))
        (when (or
                (or
                  (or (dex-if-nez (java-sget "appFrames")) (not (dex-if-nez (java-sget "open"))))
                  (dex-if-ltz (dex-cmp-long
                                (dex-sub-long (dex-invoke-static "~SystemClock;" "uptimeMillis" "()J")
                                  (java-sget "lastPresent")) (dex-int-to-long 16))))
                (not (dex-if-nez (dex-invoke-virtual (java-sget "refreshing") "~AtomicBoolean;"
                                   "compareAndSet" "(ZZ)Z" 0 1))))
          (return-from continue))
        (dex-invoke-virtual
          (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))
          "~Handler;" "post" "(~Runnable;)Z"
          (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-static :self "lambda$static$4" "()V"))))
      (:catch ("~InterruptedException;") e))))
(java-class "~Window$Pump;"
  (:super "~Object;" :interfaces ("Landroid/os/MessageQueue$Waiter;") :access (:private :static :final)
    :source t :outer "~Window;")
  (:super-init "()V" () (:private :constructor))
  (:method "await" "(~MessageQueue;J)V" (queue timeout) (:public)
    (let ((step (if (or
                      (dex-if-ltz (dex-cmp-long timeout (dex-int-to-long 0)))
                      (dex-if-gtz (dex-cmp-long timeout (dex-int-to-long (dex-sget "~Window;" "POLL_MS" "I")))))
                  (dex-int-to-long (dex-sget "~Window;" "POLL_MS" "I"))
                  timeout)))
      (when (dex-if-gtz (dex-cmp-long step (dex-int-to-long 0)))
        (dex-invoke-virtual queue "~MessageQueue;" "wait" "(J)V" step))
      (dex-invoke-static "~Window;" "poll" "()V")))
  (:method "wake" "(~MessageQueue;)V" (queue) (:public)
    (dex-invoke-virtual queue "~MessageQueue;" "notifyAll" "()V")))
(java-class "~AppClassLoader;"
  (:super "~PathClassLoader;" :access (:public :final) :source t)
  (:field "apks" "~List;" (:private :static))
  (:method "<init>" "(~ClassLoader;)V" (parent) (:public :constructor)
    (dex-invoke-direct this "~PathClassLoader;" "<init>" "(~ClassLoader;~String;~String;~String;)V" parent
      (dex-const-string "app") 0 0))
  (:method "findLibrary" "(~String;)~String;" (name) (:public)
    (let ((file (java-new "~File;" "(~String;~String;)V" (dex-invoke-static "~Apk;" "libraryDir" "()~String;")
                  (dex-invoke-static "~System;" "mapLibraryName" "(~String;)~String;" name))))
      (java-return (if (dex-if-nez (dex-invoke-virtual file "~File;" "isFile" "()Z"))
                     (dex-invoke-virtual file "~File;" "getPath" "()~String;")
                     0))))
  (:method "getLdLibraryPath" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Apk;" "libraryDir" "()~String;")))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "dalvik.system.PathClassLoader[DexPathList[[zip file \""
                   ("~String;" (dex-invoke-static "~Apk;" "path" "()~String;"))
                   "\"],nativeLibraryDirectories=["
                   ("~String;" (dex-invoke-static "~Apk;" "libraryDir" "()~String;")) "]]]")))
  (:method "apks" "()~List;" () (:private :static :synchronized)
    (when (dex-if-eqz (java-sget "apks"))
      (progn
        (java-sput "apks" (java-new "~ArrayList;" "()V"))
        (let ((paths (java-new "~ArrayList;" "()V")))
          (dex-invoke-interface paths "~List;" "add" "(~Object;)Z"
            (dex-invoke-static "~Apk;" "path" "()~String;"))
          (let ((splits (dex-invoke-static "~Apk;" "splitPaths" "()[~String;")))
            (when (dex-if-nez splits)
              (dex-invoke-static "~Collections;" "addAll" "(~Collection;[~Object;)Z" paths splits))
            (java-for-each (path "~List;" paths :as "~String;")
              (dex-try
                (when (dex-if-nez path)
                  (dex-invoke-interface (java-sget "apks") "~List;" "add" "(~Object;)Z"
                    (java-new "~ZipFile;" "(~String;)V" path)))
                (:catch ("~IOException;") e
                  (dex-invoke-static "~Log;" "w" "(~String;~String;)I" (dex-const-string "snx")
                    (java-string "the APK " ("~String;" path) " is not readable for its resources: "
                      ("~Object;" e))))))))))
    (java-return (java-sget "apks")))
  (:method "url" "(~ZipFile;~String;)~URL;" (apk name) (:private :static)
    (dex-try
      (java-return (dex-invoke-virtual
                     (java-new "~URI;" "(~String;)V"
                       (java-string "jar:"
                         ("~Object;" (dex-invoke-virtual
                                       (java-new "~File;" "(~String;)V"
                                         (dex-invoke-virtual apk "~ZipFile;" "getName" "()~String;")) "~File;"
                                       "toURI" "()~URI;")) "!/" ("~String;" name))) "~URI;" "toURL" "()~URL;"))
      (:catch ("Ljava/net/URISyntaxException;" "Ljava/net/MalformedURLException;") e (java-return 0))))
  (:method "findResource" "(~String;)~URL;" (name) (:protected)
    (java-for-each (apk "~List;" (java-static "apks") :as "~ZipFile;")
      (let ((e (dex-invoke-virtual apk "~ZipFile;" "getEntry" "(~String;)~ZipEntry;" name)))
        (when (and (dex-if-nez e) (not (dex-if-nez (dex-invoke-virtual e "~ZipEntry;" "isDirectory" "()Z"))))
          (java-return (java-static "url" apk name)))))
    (java-return 0))
  (:method "findResources" "(~String;)~Enumeration;" (name) (:protected)
    (let ((found (java-new "~ArrayList;" "()V")))
      (java-for-each (apk "~List;" (java-static "apks") :as "~ZipFile;")
        (let ((e (dex-invoke-virtual apk "~ZipFile;" "getEntry" "(~String;)~ZipEntry;" name)))
          (let ((u (if (and
                         (dex-if-nez e)
                         (not (dex-if-nez (dex-invoke-virtual e "~ZipEntry;" "isDirectory" "()Z"))))
                     (java-static "url" apk name)
                     0)))
            (when (dex-if-nez u) (dex-invoke-interface found "~List;" "add" "(~Object;)Z" u)))))
      (java-return (dex-invoke-static "~Collections;" "enumeration" "(~Collection;)~Enumeration;" found))))
  (:method "findClass" "(~String;)~Class;" (name) (:protected)
    (let ((bytes (java-static "translate" name)))
      (when (dex-if-eqz bytes) (dex-throw (java-new "Ljava/lang/ClassNotFoundException;" "(~String;)V" name)))
      (java-return (dex-invoke-virtual this :self "defineClass" "(~String;[BII)~Class;" name bytes 0
                     (dex-array-length bytes)))))
  (:todo "translate" "(~String;)[B" (name) (:private :static :native))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-invoke-static "~ClassLoader;" "registerAsParallelCapable" "()Z")))
(java-class "~Digits;"
  (:super "~Object;" :access (:public :final) :source t)
  (:fields "~MethodHandle;" (:private :static :final) "DOUBLE" "FLOAT")
  (:super-init "()V" () (:private :constructor))
  (:method "toString" "(D)~String;" (d) (:public :static)
    (dex-try
      (java-return (dex-check-cast "~String;"
                     (dex-invoke-virtual (java-sget "DOUBLE") "~MethodHandle;" "invokeExact"
                       "([~Object;)~Object;" (java-array "[~Object;" (dex-invoke-static "~Double;" "valueOf"
                                                                       "(D)~Double;" d)))))
      (:catch ("~Throwable;") t%
        (dex-throw (java-new "~IllegalStateException;" "(~String;~Throwable;)V"
                     (java-string "FloatingDecimal.toJavaFormatString(" ("D" d) ") threw " ("~Object;" t%)) t%)))))
  (:method "toString" "(F)~String;" (f) (:public :static)
    (dex-try
      (java-return (dex-check-cast "~String;"
                     (dex-invoke-virtual (java-sget "FLOAT") "~MethodHandle;" "invokeExact"
                       "([~Object;)~Object;" (java-array "[~Object;" (dex-invoke-static "~Float;" "valueOf"
                                                                       "(F)~Float;" f)))))
      (:catch ("~Throwable;") t%
        (dex-throw (java-new "~IllegalStateException;" "(~String;~Throwable;)V"
                     (java-string "FloatingDecimal.toJavaFormatString(" ("F" f) "f) threw " ("~Object;" t%))
                     t%)))))
  (:method "toString" "(~Double;)~String;" (d) (:public :static)
    (when (dex-if-eqz d)
      (dex-throw (java-static "nullReceiver" (dex-const-string "java.lang.String java.lang.Double.toString()"))))
    (java-return (dex-invoke-static :self "toString" "(D)~String;"
                   (dex-invoke-virtual d "~Double;" "doubleValue" "()D"))))
  (:method "toString" "(~Float;)~String;" (f) (:public :static)
    (when (dex-if-eqz f)
      (dex-throw (java-static "nullReceiver" (dex-const-string "java.lang.String java.lang.Float.toString()"))))
    (java-return (dex-invoke-static :self "toString" "(F)~String;"
                   (dex-invoke-virtual f "~Float;" "floatValue" "()F"))))
  (:method "valueOf" "(~Object;)~String;" (o) (:public :static)
    :form
    (let ((d 0) (f 0))
      (block method
        (when (java-instance d "~Double;" o)
          (java-return (dex-invoke-static :self "toString" "(D)~String;"
                         (dex-invoke-virtual d "~Double;" "doubleValue" "()D"))))
        (when (java-instance f "~Float;" o)
          (java-return (dex-invoke-static :self "toString" "(F)~String;"
                         (dex-invoke-virtual f "~Float;" "floatValue" "()F"))))
        (java-return (dex-invoke-static "~String;" "valueOf" "(~Object;)~String;" o)))))
  (:method "append" "(~StringBuilder;D)~StringBuilder;" (b d) (:public :static)
    (when (dex-if-eqz b)
      (dex-throw (java-static "nullReceiver"
                   (dex-const-string "java.lang.StringBuilder java.lang.StringBuilder.append(double)"))))
    (java-return (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                   (dex-invoke-static :self "toString" "(D)~String;" d))))
  (:method "append" "(~StringBuilder;F)~StringBuilder;" (b f) (:public :static)
    (when (dex-if-eqz b)
      (dex-throw (java-static "nullReceiver"
                   (dex-const-string "java.lang.StringBuilder java.lang.StringBuilder.append(float)"))))
    (java-return (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                   (dex-invoke-static :self "toString" "(F)~String;" f))))
  (:method "append" "(~StringBuffer;D)~StringBuffer;" (b d) (:public :static)
    (when (dex-if-eqz b)
      (dex-throw (java-static "nullReceiver"
                   (dex-const-string "java.lang.StringBuffer java.lang.StringBuffer.append(double)"))))
    (java-return (dex-invoke-virtual b "~StringBuffer;" "append" "(~String;)~StringBuffer;"
                   (dex-invoke-static :self "toString" "(D)~String;" d))))
  (:method "append" "(~StringBuffer;F)~StringBuffer;" (b f) (:public :static)
    (when (dex-if-eqz b)
      (dex-throw (java-static "nullReceiver"
                   (dex-const-string "java.lang.StringBuffer java.lang.StringBuffer.append(float)"))))
    (java-return (dex-invoke-virtual b "~StringBuffer;" "append" "(~String;)~StringBuffer;"
                   (dex-invoke-static :self "toString" "(F)~String;" f))))
  (:method "insert" "(~StringBuilder;ID)~StringBuilder;" (b offset d) (:public :static)
    (when (dex-if-eqz b)
      (dex-throw (java-static "nullReceiver"
                   (dex-const-string "java.lang.StringBuilder java.lang.StringBuilder.insert(int, double)"))))
    (java-return (dex-invoke-virtual b "~StringBuilder;" "insert" "(I~String;)~StringBuilder;" offset
                   (dex-invoke-static :self "toString" "(D)~String;" d))))
  (:method "insert" "(~StringBuilder;IF)~StringBuilder;" (b offset f) (:public :static)
    (when (dex-if-eqz b)
      (dex-throw (java-static "nullReceiver"
                   (dex-const-string "java.lang.StringBuilder java.lang.StringBuilder.insert(int, float)"))))
    (java-return (dex-invoke-virtual b "~StringBuilder;" "insert" "(I~String;)~StringBuilder;" offset
                   (dex-invoke-static :self "toString" "(F)~String;" f))))
  (:method "insert" "(~StringBuffer;ID)~StringBuffer;" (b offset d) (:public :static)
    (when (dex-if-eqz b)
      (dex-throw (java-static "nullReceiver"
                   (dex-const-string "java.lang.StringBuffer java.lang.StringBuffer.insert(int, double)"))))
    (java-return (dex-invoke-virtual b "~StringBuffer;" "insert" "(I~String;)~StringBuffer;" offset
                   (dex-invoke-static :self "toString" "(D)~String;" d))))
  (:method "insert" "(~StringBuffer;IF)~StringBuffer;" (b offset f) (:public :static)
    (when (dex-if-eqz b)
      (dex-throw (java-static "nullReceiver"
                   (dex-const-string "java.lang.StringBuffer java.lang.StringBuffer.insert(int, float)"))))
    (java-return (dex-invoke-virtual b "~StringBuffer;" "insert" "(I~String;)~StringBuffer;" offset
                   (dex-invoke-static :self "toString" "(F)~String;" f))))
  (:method "print" "(~PrintStream;D)V" (s d) (:public :static)
    (when (dex-if-eqz s)
      (dex-throw (java-static "nullReceiver" (dex-const-string "void java.io.PrintStream.print(double)"))))
    (dex-invoke-virtual s "~PrintStream;" "print" "(~String;)V"
      (dex-invoke-static :self "toString" "(D)~String;" d)))
  (:method "print" "(~PrintStream;F)V" (s f) (:public :static)
    (when (dex-if-eqz s)
      (dex-throw (java-static "nullReceiver" (dex-const-string "void java.io.PrintStream.print(float)"))))
    (dex-invoke-virtual s "~PrintStream;" "print" "(~String;)V"
      (dex-invoke-static :self "toString" "(F)~String;" f)))
  (:method "println" "(~PrintStream;D)V" (s d) (:public :static)
    (when (dex-if-eqz s)
      (dex-throw (java-static "nullReceiver" (dex-const-string "void java.io.PrintStream.println(double)"))))
    (dex-invoke-virtual s "~PrintStream;" "println" "(~String;)V"
      (dex-invoke-static :self "toString" "(D)~String;" d)))
  (:method "println" "(~PrintStream;F)V" (s f) (:public :static)
    (when (dex-if-eqz s)
      (dex-throw (java-static "nullReceiver" (dex-const-string "void java.io.PrintStream.println(float)"))))
    (dex-invoke-virtual s "~PrintStream;" "println" "(~String;)V"
      (dex-invoke-static :self "toString" "(F)~String;" f)))
  (:method "print" "(~PrintWriter;D)V" (w d) (:public :static)
    (when (dex-if-eqz w)
      (dex-throw (java-static "nullReceiver" (dex-const-string "void java.io.PrintWriter.print(double)"))))
    (dex-invoke-virtual w "~PrintWriter;" "print" "(~String;)V"
      (dex-invoke-static :self "toString" "(D)~String;" d)))
  (:method "print" "(~PrintWriter;F)V" (w f) (:public :static)
    (when (dex-if-eqz w)
      (dex-throw (java-static "nullReceiver" (dex-const-string "void java.io.PrintWriter.print(float)"))))
    (dex-invoke-virtual w "~PrintWriter;" "print" "(~String;)V"
      (dex-invoke-static :self "toString" "(F)~String;" f)))
  (:method "println" "(~PrintWriter;D)V" (w d) (:public :static)
    (when (dex-if-eqz w)
      (dex-throw (java-static "nullReceiver" (dex-const-string "void java.io.PrintWriter.println(double)"))))
    (dex-invoke-virtual w "~PrintWriter;" "println" "(~String;)V"
      (dex-invoke-static :self "toString" "(D)~String;" d)))
  (:method "println" "(~PrintWriter;F)V" (w f) (:public :static)
    (when (dex-if-eqz w)
      (dex-throw (java-static "nullReceiver" (dex-const-string "void java.io.PrintWriter.println(float)"))))
    (dex-invoke-virtual w "~PrintWriter;" "println" "(~String;)V"
      (dex-invoke-static :self "toString" "(F)~String;" f)))
  (:method "nullReceiver" "(~String;)~NullPointerException;" (method) (:private :static)
    (java-return (java-new "~NullPointerException;" "(~String;)V"
                   (java-string "Attempt to invoke virtual method '" ("~String;" method)
                     "' on a null object reference"))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-try
      (let ((c (dex-invoke-static "~Class;" "forName" "(~String;)~Class;"
                 (dex-const-string "jdk.internal.math.FloatingDecimal"))))
        (let ((lookup (dex-invoke-static "~MethodHandles;" "lookup" "()~MethodHandles$Lookup;")))
          (java-sput "DOUBLE" (dex-invoke-virtual lookup "~MethodHandles$Lookup;" "findStatic"
                                "(~Class;~String;~MethodType;)~MethodHandle;" c
                                (dex-const-string "toJavaFormatString")
                                (dex-invoke-static "~MethodType;" "methodType" "(~Class;~Class;)~MethodType;"
                                  (dex-const-class "~String;") (dex-const-class "D"))))
          (java-sput "FLOAT" (dex-invoke-virtual lookup "~MethodHandles$Lookup;" "findStatic"
                               "(~Class;~String;~MethodType;)~MethodHandle;" c
                               (dex-const-string "toJavaFormatString")
                               (dex-invoke-static "~MethodType;" "methodType" "(~Class;~Class;)~MethodType;"
                                 (dex-const-class "~String;") (dex-const-class "F"))))))
      (:catch ("~ReflectiveOperationException;") e
        (dex-throw (java-new "Ljava/lang/ExceptionInInitializerError;" "(~Throwable;)V"
                     (java-new "~IllegalStateException;" "(~String;~Throwable;)V"
                       (java-string
                         "ART's digits of a double are jdk.internal.math.FloatingDecimal.toJavaFormatString's, which this JDK ("
                         ("~String;" (dex-invoke-static "~System;" "getProperty" "(~String;)~String;"
                                       (dex-const-string "java.version"))) ") does not give the framework: "
                         ("~Object;" e)) e)))))))
(java-class "Lsnx/dalvik/Runtime;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "cleaner" "~Cleaner;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "loadLibrary" "(~String;)V" (name) (:public :static)
    (when (dex-if-eqz name)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "libName == null"))))
    (let ((file (java-new "~File;" "(~String;~String;)V" (dex-invoke-static "~Apk;" "libraryDir" "()~String;")
                  (java-string "lib" ("~String;" name) ".so"))))
      (when (and
              (not (dex-if-nez (dex-invoke-virtual file "~File;" "isFile" "()Z")))
              (dex-if-nez (dex-invoke-static "~NativeBridge;" "isSystemLibrary" "(~String;)Z"
                            (java-string "lib" ("~String;" name) ".so"))))
        (java-return))
      (when (not (dex-if-nez (dex-invoke-virtual file "~File;" "isFile" "()Z")))
        (dex-throw (java-new "~UnsatisfiedLinkError;" "(~String;)V"
                     (java-string "dlopen failed: library \"lib" ("~String;" name) ".so\" not found"))))
      (java-static "load" (dex-invoke-virtual file "~File;" "getPath" "()~String;"))))
  (:method "load" "(~String;)V" (path) (:public :static)
    (when (dex-if-eqz path)
      (dex-throw (java-new "~NullPointerException;" "(~String;)V" (dex-const-string "filename == null"))))
    (dex-invoke-static "~NativeBridge;" "load" "(~String;)V" path))
  (:method "runtimeLoadLibrary" "(~Runtime;~String;)V" (runtime name) (:public :static)
    (java-static "loadLibrary" name))
  (:method "cloneObject" "(~Object;)~Object;" (o) (:public :static)
    :form
    (let ((a 0) (a-2 0) (a-3 0) (a-4 0) (a-5 0) (a-6 0) (a-7 0) (a-8 0) (a-9 0) (c 0) (r 0))
      (block method
        (when (dex-if-eqz o)
          (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                       (dex-const-string
                         "Attempt to invoke virtual method 'Object.clone()' on a null object reference"))))
        (when (java-instance a "[~Object;" o)
          (java-return (dex-check-cast "[~Object;" (dex-invoke-virtual a "[~Object;" "clone" "()~Object;"))))
        (when (java-instance a-2 "[I" o)
          (java-return (dex-check-cast "[I" (dex-invoke-virtual a-2 "[I" "clone" "()~Object;"))))
        (when (java-instance a-3 "[B" o)
          (java-return (dex-check-cast "[B" (dex-invoke-virtual a-3 "[B" "clone" "()~Object;"))))
        (when (java-instance a-4 "[C" o)
          (java-return (dex-check-cast "[C" (dex-invoke-virtual a-4 "[C" "clone" "()~Object;"))))
        (when (java-instance a-5 "[J" o)
          (java-return (dex-check-cast "[J" (dex-invoke-virtual a-5 "[J" "clone" "()~Object;"))))
        (when (java-instance a-6 "[F" o)
          (java-return (dex-check-cast "[F" (dex-invoke-virtual a-6 "[F" "clone" "()~Object;"))))
        (when (java-instance a-7 "[D" o)
          (java-return (dex-check-cast "[D" (dex-invoke-virtual a-7 "[D" "clone" "()~Object;"))))
        (when (java-instance a-8 "[S" o)
          (java-return (dex-check-cast "[S" (dex-invoke-virtual a-8 "[S" "clone" "()~Object;"))))
        (when (java-instance a-9 "[Z" o)
          (java-return (dex-check-cast "[Z" (dex-invoke-virtual a-9 "[Z" "clone" "()~Object;"))))
        (dex-try
          (java-return (dex-invoke-virtual
                         (dex-invoke-virtual (dex-invoke-virtual o "~Object;" "getClass" "()~Class;")
                           "~Class;" "getMethod" "(~String;[~Class;)~Method;" (dex-const-string "clone")
                           (java-array "[~Class;")) "~Method;" "invoke" "(~Object;[~Object;)~Object;" o
                         (java-array "[~Object;")))
          (:catch ("Ljava/lang/NoSuchMethodException;" "Ljava/lang/IllegalAccessException;") e
            (dex-throw (java-new "Ljava/lang/CloneNotSupportedException;" "(~String;)V"
                         (dex-invoke-virtual (dex-invoke-virtual o "~Object;" "getClass" "()~Class;")
                           "~Class;" "getName" "()~String;"))))
          (:catch ("~InvocationTargetException;") e-2
            (when (java-instance c "Ljava/lang/CloneNotSupportedException;"
                    (dex-invoke-virtual e-2 "~InvocationTargetException;" "getCause" "()~Throwable;"))
              (dex-throw c))
            (when (java-instance r "~RuntimeException;"
                    (dex-invoke-virtual e-2 "~InvocationTargetException;" "getCause" "()~Throwable;"))
              (dex-throw r))
            (dex-throw (java-new "~RuntimeException;" "(~Throwable;)V"
                         (dex-invoke-virtual e-2 "~InvocationTargetException;" "getCause" "()~Throwable;"))))))))
  (:method "allocateDirect" "(I)~ByteBuffer;" (capacity) (:public :static)
    (when (dex-if-ltz capacity)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "capacity < 0: (" ("I" capacity) " < 0)"))))
    (let ((address (dex-new-array "[J" 1)))
      (let ((b (dex-invoke-static "~NativeBridge;" "allocateGuest" "(I[J)~ByteBuffer;" capacity address)))
        (when (dex-if-eqz b)
          (java-return (dex-invoke-static "~ByteBuffer;" "allocateDirect" "(I)~ByteBuffer;" capacity)))
        (let ((a (dex-aget-wide address 0)))
          (dex-invoke-virtual (java-sget "cleaner") "~Cleaner;" "register"
            "(~Object;~Runnable;)Ljava/lang/ref/Cleaner$Cleanable;" b
            (dex-invoke-custom "~Runnable;" "run" "()V"
              (:invoke-static :self "lambda$allocateDirect$0" "(J)V") a))
          (java-return b)))))
  (:method "runtimeLoad" "(~Runtime;~String;)V" (runtime path) (:public :static) (java-static "load" path))
  (:method "fillArrayData" "(~Object;I~String;I)V" (array offset data width) (:public :static)
    :form
    (let ((a 0) (a-2 0) (a-3 0) (a-4 0) (a-5 0) (a-6 0) (a-7 0) (a-8 0))
      (block method
        (when (dex-if-eqz array)
          (dex-throw (java-new "~NullPointerException;" "(~String;)V"
                       (dex-const-string "fill-array-data on a null array"))))
        (let ((count (dex-div-int (dex-invoke-virtual data "~String;" "length" "()I") width)))
          (let* ((i 0))
            (java-loop ((dex-if-lt i count) (setq i (dex-add-int i 1)))
              (let ((value (dex-int-to-long 0)))
                (let* ((b (dex-sub-int width 1)))
                  (java-loop ((dex-if-gez b) (setq b (dex-sub-int b 1)))
                    (setq value (dex-or-long (dex-shl-long value 8)
                                  (dex-int-to-long (dex-and-int
                                                     (dex-invoke-virtual data "~String;" "charAt" "(I)C"
                                                       (dex-add-int (dex-mul-int i width) b)) 255))))))
                (let ((at (dex-add-int (dex-div-int offset width) i)))
                  (if (java-instance a "[I" array)
                    (let* ((%array-6 a) (%index-7 at)) (dex-aput %array-6 %index-7 (dex-long-to-int value)))
                    (if (java-instance a-2 "[J" array)
                      (let* ((%array-8 a-2) (%index-9 at)) (dex-aput-wide %array-8 %index-9 value))
                      (if (java-instance a-3 "[F" array)
                        (let* ((%array-10 a-3) (%index-11 at))
                          (dex-aput %array-10 %index-11
                            (dex-invoke-static "~Float;" "intBitsToFloat" "(I)F" (dex-long-to-int value))))
                        (if (java-instance a-4 "[D" array)
                          (let* ((%array-12 a-4) (%index-13 at))
                            (dex-aput-wide %array-12 %index-13
                              (dex-invoke-static "~Double;" "longBitsToDouble" "(J)D" value)))
                          (if (java-instance a-5 "[S" array)
                            (let* ((%array-14 a-5) (%index-15 at))
                              (dex-aput-short %array-14 %index-15 (dex-int-to-short (dex-long-to-int value))))
                            (if (java-instance a-6 "[C" array)
                              (let* ((%array-16 a-6) (%index-17 at))
                                (dex-aput-char %array-16 %index-17 (dex-int-to-char (dex-long-to-int value))))
                              (if (java-instance a-7 "[B" array)
                                (let* ((%array-18 a-7) (%index-19 at))
                                  (dex-aput-byte %array-18 %index-19 (dex-int-to-byte (dex-long-to-int value))))
                                (if (java-instance a-8 "[Z" array)
                                  (let* ((%array-20 a-8) (%index-21 at))
                                    (dex-aput-boolean %array-20 %index-21
                                      (b2i (dex-if-nez (dex-cmp-long value (dex-int-to-long 0))))))
                                  (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                                               (java-string "fill-array-data on a "
                                                 ("~String;" (dex-invoke-virtual
                                                               (dex-invoke-virtual array "~Object;" "getClass"
                                                                 "()~Class;") "~Class;" "getName" "()~String;")))))))))))))))))))))
  (:method "forName" "(~String;)~Class;" (name) (:public :static)
    (java-return (dex-invoke-static "~Class;" "forName" "(~String;Z~ClassLoader;)~Class;" name 1
                   (dex-invoke-static "~App;" "classLoader" "()~ClassLoader;"))))
  (:method "signature" "(~Executable;)~String;" (e) (:public :static)
    :form
    (let ((m 0))
      (block method
        (let ((b (java-new "~StringBuilder;" "(~String;)V" (dex-const-string "("))))
          (java-for-each (p "[~Class;" (dex-invoke-virtual e "~Executable;" "getParameterTypes" "()[~Class;"))
            (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
              (dex-invoke-virtual p "~Class;" "descriptorString" "()~String;")))
          (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 41)
          (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
            (if (java-instance m "~Method;" e)
              (dex-invoke-virtual (dex-invoke-virtual m "~Method;" "getReturnType" "()~Class;") "~Class;"
                "descriptorString" "()~String;")
              (dex-const-string "V")))
          (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;"))))))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "cleaner" (dex-invoke-static "~Cleaner;" "create" "()~Cleaner;")))
  (:method "lambda$allocateDirect$0" "(J)V" (a) (:private :static :synthetic)
    (dex-invoke-static "~NativeBridge;" "freeGuest" "(J)V" a)))
