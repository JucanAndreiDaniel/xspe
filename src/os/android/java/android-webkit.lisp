;;;; android-webkit.lisp - Java classes of android-webkit, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/content/" "Context" "Intent")
  ("android/content/pm/" "PackageInfo")
  ("android/content/res/" "Resources")
  ("android/graphics/" "Bitmap" "Canvas")
  ("android/net/" "Uri")
  ("android/net/http/" "SslError")
  ("android/os/" "Bundle" "Handler" "Looper" "Message")
  ("android/util/" "AttributeSet" "DisplayMetrics")
  ("android/view/" "KeyEvent" "View")
  ("android/webkit/" "ConsoleMessage" "ConsoleMessage$MessageLevel" "CookieManager" "CookieSyncManager"
    "DownloadListener" "GeolocationPermissions" "HttpAuthHandler" "JsResult" "MimeTypeMap" "PermissionRequest"
    "RenderProcessGoneDetail" "ServiceWorkerClient" "ServiceWorkerController" "ServiceWorkerController$1"
    "ServiceWorkerWebSettings" "SslErrorHandler" "URLUtil" "ValueCallback" "WebBackForwardList"
    "WebChromeClient" "WebHistoryItem" "WebMessage" "WebMessagePort" "WebMessagePort$WebMessageCallback"
    "WebResourceError" "WebResourceRequest" "WebResourceResponse" "WebSettings" "WebSettings$LayoutAlgorithm"
    "WebSettings$PluginState" "WebSettings$RenderPriority" "WebSettings$Values" "WebSettings$ZoomDensity"
    "WebStorage" "WebView" "WebView$FindListener" "WebView$HitTestResult" "WebViewClient" "WebViewDatabase")
  ("android/widget/" "FrameLayout")
  ("java/io/" "InputStream")
  ("java/lang/" "Boolean" "CharSequence" "Class" "ClassLoader" "Cloneable" "Enum" "Integer" "Long" "Object"
    "Runnable" "String" "StringBuilder" "System")
  ("java/lang/annotation/" "Annotation")
  ("java/net/" "URI")
  ("java/util/" "ArrayList" "HashMap" "LinkedHashMap" "List" "Locale" "Map" "Map$Entry" "Set")
  ("java/util/function/" "Function")
  ("java/util/regex/" "Matcher" "Pattern"))
(java-class "~ConsoleMessage;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "~String;" (:private :final) "message" "sourceId")
  (:field "line" "I" (:private :final))
  (:field "level" "~ConsoleMessage$MessageLevel;" (:private :final))
  (:method "<init>" "(~String;~String;I~ConsoleMessage$MessageLevel;)V" (message source-id line-number level)
      (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "message" message)
    (java-set-field "sourceId" source-id)
    (java-set-field "line" line-number)
    (java-set-field "level" level))
  (:get "messageLevel" "level")
  (:get "message" "message")
  (:get "sourceId" "sourceId")
  (:get "lineNumber" "line"))
(java-class "~ConsoleMessage$MessageLevel;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~ConsoleMessage;")
  (:enums "TIP" "LOG" "WARNING" "ERROR" "DEBUG")
  (:field "$VALUES" "[~ConsoleMessage$MessageLevel;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "TIP" :self (java-new :self "(~String;I)V" (dex-const-string "TIP") 0))
    (dex-sput-object :self "LOG" :self (java-new :self "(~String;I)V" (dex-const-string "LOG") 1))
    (dex-sput-object :self "WARNING" :self (java-new :self "(~String;I)V" (dex-const-string "WARNING") 2))
    (dex-sput-object :self "ERROR" :self (java-new :self "(~String;I)V" (dex-const-string "ERROR") 3))
    (dex-sput-object :self "DEBUG" :self (java-new :self "(~String;I)V" (dex-const-string "DEBUG") 4))
    (let ((%values (dex-new-array "[~ConsoleMessage$MessageLevel;" 5)))
      (dex-aput-object %values 0 (dex-sget-object :self "TIP" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "LOG" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "WARNING" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "ERROR" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "DEBUG" :self))
      (java-sput "$VALUES" %values))))
(java-class "~CookieManager;"
  (:super "~Object;" :access (:public) :source t)
  (:field "instance" "~CookieManager;" (:private :static :final))
  (:field "cookies" "~Map;" (:private :final))
  (:field "accept" "Z" (:private))
  (:method "<init>" "()V" () (:protected :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "cookies" (java-new "~LinkedHashMap;" "()V"))
    (java-set-field "accept" 1))
  (:method "getInstance" "()~CookieManager;" () (:public :static)
    (java-return (dex-sget-object :self "instance" :self)))
  (:method "host" "(~String;)~String;" (url) (:private :static)
    (dex-try
      (let ((h (dex-invoke-virtual (dex-invoke-static "~URI;" "create" "(~String;)~URI;" url) "~URI;"
                 "getHost" "()~String;")))
        (java-return (if (dex-if-nez h) h url)))
      (:catch ("Ljava/lang/IllegalArgumentException;") e (java-return url))))
  (:set "setAcceptCookie" "accept" accept (:public :synchronized))
  (:get "acceptCookie" "accept" (:public :synchronized))
  (:method "setAcceptThirdPartyCookies" "(~WebView;Z)V" (webview accept) (:public))
  (:method "acceptThirdPartyCookies" "(~WebView;)Z" (webview) (:public) (java-return 0))
  (:method "setCookie" "(~String;~String;)V" (url value) (:public :synchronized)
    (let ((eq (dex-invoke-virtual value "~String;" "indexOf" "(I)I" 61)))
      (let ((semi (dex-invoke-virtual value "~String;" "indexOf" "(I)I" 59)))
        (when (dex-if-lez eq) (java-return))
        (let ((name (dex-invoke-virtual (dex-invoke-virtual value "~String;" "substring" "(II)~String;" 0 eq)
                      "~String;" "trim" "()~String;")))
          (let ((v (dex-invoke-virtual
                     (dex-invoke-virtual value "~String;" "substring" "(II)~String;" (dex-add-int eq 1)
                       (if (dex-if-gt semi eq) semi (dex-invoke-virtual value "~String;" "length" "()I")))
                     "~String;" "trim" "()~String;")))
            (dex-check-cast "~String;"
              (dex-invoke-virtual
                (dex-check-cast "~LinkedHashMap;"
                  (dex-invoke-interface (java-field "cookies") "~Map;" "computeIfAbsent"
                    "(~Object;~Function;)~Object;" (java-static "host" url)
                    (dex-invoke-custom "~Function;" "apply" "(~Object;)~Object;"
                      (:invoke-static :self "lambda$setCookie$0" "(~String;)~LinkedHashMap;"))))
                "~LinkedHashMap;" "put" "(~Object;~Object;)~Object;" name v)))))))
  (:method "setCookie" "(~String;~String;~ValueCallback;)V" (url value callback) (:public)
    (dex-invoke-virtual this :self "setCookie" "(~String;~String;)V" url value)
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 1))))
  (:method "getCookie" "(~String;)~String;" (url) (:public :synchronized)
    (let ((m (dex-check-cast "~LinkedHashMap;"
               (dex-invoke-interface (java-field "cookies") "~Map;" "get" "(~Object;)~Object;"
                 (java-static "host" url)))))
      (when (or (dex-if-eqz m) (dex-if-nez (dex-invoke-virtual m "~LinkedHashMap;" "isEmpty" "()Z")))
        (java-return 0))
      (let ((b (java-new "~StringBuilder;" "()V")))
        (java-for-each (e "~Set;" (dex-invoke-virtual m "~LinkedHashMap;" "entrySet" "()~Set;")
                         :as "~Map$Entry;")
          (when (dex-if-gtz (dex-invoke-virtual b "~StringBuilder;" "length" "()I"))
            (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
              (dex-const-string "; ")))
          (dex-invoke-virtual
            (dex-invoke-virtual
              (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-check-cast "~String;" (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;")))
              "~StringBuilder;" "append" "(C)~StringBuilder;" 61) "~StringBuilder;" "append"
            "(~String;)~StringBuilder;"
            (dex-check-cast "~String;" (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;"))))
        (java-return (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;")))))
  (:method "removeAllCookie" "()V" () (:public :synchronized)
    (dex-invoke-interface (java-field "cookies") "~Map;" "clear" "()V"))
  (:method "removeAllCookies" "(~ValueCallback;)V" (callback) (:public)
    (let ((%monitor-1 this))
      (dex-monitor-enter %monitor-1)
      (unwind-protect
        (dex-invoke-interface (java-field "cookies") "~Map;" "clear" "()V")
        (dex-monitor-exit %monitor-1)))
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 1))))
  (:method "removeSessionCookie" "()V" () (:public))
  (:method "removeSessionCookies" "(~ValueCallback;)V" (callback) (:public)
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 1))))
  (:method "removeExpiredCookie" "()V" () (:public))
  (:method "hasCookies" "()Z" () (:public :synchronized)
    (java-return (b2i (not (dex-if-nez (dex-invoke-interface (java-field "cookies") "~Map;" "isEmpty" "()Z"))))))
  (:method "flush" "()V" () (:public))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "instance" :self (java-new :self "()V")))
  (:method "lambda$setCookie$0" "(~String;)~LinkedHashMap;" (k) (:private :static :synthetic)
    (java-return (java-new "~LinkedHashMap;" "()V"))))
(java-class "~CookieSyncManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:field "instance" "~CookieSyncManager;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "createInstance" "(~Context;)~CookieSyncManager;" (context) (:public :static)
    (java-return (dex-sget-object :self "instance" :self)))
  (:method "getInstance" "()~CookieSyncManager;" () (:public :static)
    (java-return (dex-sget-object :self "instance" :self)))
  (:method "sync" "()V" () (:public))
  (:method "startSync" "()V" () (:public))
  (:method "stopSync" "()V" () (:public))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "instance" :self (java-new :self "()V"))))
(java-class "~DownloadListener;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "onDownloadStart" "(~String;~String;~String;~String;J)V"
      (url user-agent content-disposition mimetype content-length) (:public :abstract)))
(java-class "~GeolocationPermissions;"
  (:super "~Object;" :access (:public) :source t)
  (:field "INSTANCE" "~GeolocationPermissions;" (:private :static :final))
  (:super-init "()V" ())
  (:method "getInstance" "()~GeolocationPermissions;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "getOrigins" "(~ValueCallback;)V" (callback) (:public)
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (java-new "Ljava/util/HashSet;" "()V"))))
  (:method "getAllowed" "(~String;~ValueCallback;)V" (origin callback) (:public)
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 0))))
  (:method "clear" "(~String;)V" (origin) (:public))
  (:method "allow" "(~String;)V" (origin) (:public))
  (:method "clearAll" "()V" () (:public))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))))
(java-class "Landroid/webkit/GeolocationPermissions$Callback;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t
    :outer "~GeolocationPermissions;")
  (:method "invoke" "(~String;ZZ)V" (origin allow retain) (:public :abstract)))
(java-class "~HttpAuthHandler;"
  (:super "~Handler;" :access (:public) :source t)
  (:super-init "()V" () (:constructor))
  (:method "useHttpAuthUsernamePassword" "()Z" () (:public) (java-return 0))
  (:method "cancel" "()V" () (:public))
  (:method "proceed" "(~String;~String;)V" (username password) (:public)))
(java-class "Landroid/webkit/JavascriptInterface;"
  (:super "~Object;" :interfaces ("~Annotation;") :access (:public :abstract :interface :annotation) :source t))
(java-class "~JsResult;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "cancel" "()V" () (:public :final))
  (:method "confirm" "()V" () (:public :final)))
(java-class "~MimeTypeMap;"
  (:super "~Object;" :access (:public) :source t)
  (:field "INSTANCE" "~MimeTypeMap;" (:private :static :final))
  (:field "TYPES" "~Map;" (:private :static :final))
  (:super-init "()V" ())
  (:method "getSingleton" "()~MimeTypeMap;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "getFileExtensionFromUrl" "(~String;)~String;" (url) (:public :static)
    (when (dex-if-eqz url) (java-return (dex-const-string "")))
    (let ((q (dex-invoke-virtual url "~String;" "indexOf" "(I)I" 63)))
      (when (dex-if-gez q) (setq url (dex-invoke-virtual url "~String;" "substring" "(II)~String;" 0 q)))
      (let ((slash (dex-invoke-virtual url "~String;" "lastIndexOf" "(I)I" 47)))
        (let ((dot (dex-invoke-virtual url "~String;" "lastIndexOf" "(I)I" 46)))
          (java-return (if (dex-if-gt dot slash)
                         (dex-invoke-virtual url "~String;" "substring" "(I)~String;" (dex-add-int dot 1))
                         (dex-const-string "")))))))
  (:method "hasMimeType" "(~String;)Z" (mime-type) (:public)
    (java-return (dex-invoke-interface (java-sget "TYPES") "~Map;" "containsValue" "(~Object;)Z" mime-type)))
  (:method "getMimeTypeFromExtension" "(~String;)~String;" (extension) (:public)
    (java-return (if (dex-if-nez extension)
                   (dex-check-cast "~String;"
                     (dex-invoke-interface (java-sget "TYPES") "~Map;" "get" "(~Object;)~Object;"
                       (dex-invoke-virtual extension "~String;" "toLowerCase" "(~Locale;)~String;"
                         (dex-sget-object "~Locale;" "ROOT" "~Locale;"))))
                   0)))
  (:method "hasExtension" "(~String;)Z" (extension) (:public)
    (java-return (b2i (dex-if-nez (java-self "getMimeTypeFromExtension" this extension)))))
  (:method "getExtensionFromMimeType" "(~String;)~String;" (mime-type) (:public)
    (java-for-each (e "~Set;" (dex-invoke-interface (java-sget "TYPES") "~Map;" "entrySet" "()~Set;")
                     :as "~Map$Entry;")
      (when (dex-if-nez (dex-invoke-virtual
                          (dex-check-cast "~String;"
                            (dex-invoke-interface e "~Map$Entry;" "getValue" "()~Object;")) "~String;"
                          "equals" "(~Object;)Z" mime-type))
        (java-return (dex-check-cast "~String;" (dex-invoke-interface e "~Map$Entry;" "getKey" "()~Object;")))))
    (java-return 0))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))
    (java-sput "TYPES" (dex-invoke-static "~Map;" "ofEntries" "([~Map$Entry;)~Map;"
                         (java-array "[~Map$Entry;"
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "txt") (dex-const-string "text/plain"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "html") (dex-const-string "text/html"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "htm") (dex-const-string "text/html"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "css") (dex-const-string "text/css"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "js") (dex-const-string "text/javascript"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "json") (dex-const-string "application/json"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "xml") (dex-const-string "text/xml"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "csv") (dex-const-string "text/csv"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "md") (dex-const-string "text/markdown"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "png") (dex-const-string "image/png"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "jpg") (dex-const-string "image/jpeg"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "jpeg") (dex-const-string "image/jpeg"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "gif") (dex-const-string "image/gif"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "webp") (dex-const-string "image/webp"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "svg") (dex-const-string "image/svg+xml"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "pdf") (dex-const-string "application/pdf"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "zip") (dex-const-string "application/zip"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "mp3") (dex-const-string "audio/mpeg"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "mp4") (dex-const-string "video/mp4"))
                           (dex-invoke-static "~Map;" "entry" "(~Object;~Object;)~Map$Entry;"
                             (dex-const-string "apk")
                             (dex-const-string "application/vnd.android.package-archive")))))))
(java-class "~PermissionRequest;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:field "RESOURCE_VIDEO_CAPTURE" "~String;" (:public :static :final)
    (dex-const-string "android.webkit.resource.VIDEO_CAPTURE"))
  (:field "RESOURCE_AUDIO_CAPTURE" "~String;" (:public :static :final)
    (dex-const-string "android.webkit.resource.AUDIO_CAPTURE"))
  (:super-init "()V" ())
  (:method "getOrigin" "()~Uri;" () (:public :abstract))
  (:method "getResources" "()[~String;" () (:public :abstract))
  (:method "grant" "([~String;)V" (resources) (:public :abstract))
  (:method "deny" "()V" () (:public :abstract)))
(java-class "~RenderProcessGoneDetail;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "didCrash" "()Z" () (:public :abstract))
  (:method "rendererPriorityAtExit" "()I" () (:public :abstract)))
(java-class "~ServiceWorkerClient;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "shouldInterceptRequest" "(~WebResourceRequest;)~WebResourceResponse;" (request) (:public)
    (java-return 0)))
(java-class "~ServiceWorkerController;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:field "INSTANCE" "~ServiceWorkerController;" (:private :static :final))
  (:super-init "()V" ())
  (:method "getInstance" "()~ServiceWorkerController;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "getServiceWorkerWebSettings" "()~ServiceWorkerWebSettings;" () (:public :abstract))
  (:method "setServiceWorkerClient" "(~ServiceWorkerClient;)V" (client) (:public :abstract))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new "~ServiceWorkerController$1;" "()V"))))
(java-class "~ServiceWorkerController$1;"
  (:super "~ServiceWorkerController;" :source t)
  (:field "settings" "~ServiceWorkerWebSettings;" (:private :final))
  (:field "client" "~ServiceWorkerClient;" (:private))
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~ServiceWorkerController;" "<init>" "()V")
    (java-set-field "settings" (java-new "Landroid/webkit/ServiceWorkerWebSettings$Values;" "()V")))
  (:get "getServiceWorkerWebSettings" "settings")
  (:set "setServiceWorkerClient" "client" client))
(java-class "~ServiceWorkerWebSettings;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "setCacheMode" "(I)V" (mode) (:public :abstract))
  (:method "getCacheMode" "()I" () (:public :abstract))
  (:method "setAllowContentAccess" "(Z)V" (allow) (:public :abstract))
  (:method "getAllowContentAccess" "()Z" () (:public :abstract))
  (:method "setAllowFileAccess" "(Z)V" (allow) (:public :abstract))
  (:method "getAllowFileAccess" "()Z" () (:public :abstract))
  (:method "setBlockNetworkLoads" "(Z)V" (flag) (:public :abstract))
  (:method "getBlockNetworkLoads" "()Z" () (:public :abstract)))
(java-class "Landroid/webkit/ServiceWorkerWebSettings$Values;"
  (:super "~ServiceWorkerWebSettings;" :access (:static :final) :source t :outer "~ServiceWorkerWebSettings;")
  (:field "cacheMode" "I" (:private))
  (:fields "Z" (:private) "content" "file" "block")
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~ServiceWorkerWebSettings;" "<init>" "()V")
    (java-set-field "cacheMode" (dex-sget "~WebSettings;" "LOAD_DEFAULT" "I"))
    (java-set-field "content" 1))
  (:set "setCacheMode" "cacheMode" mode)
  (:get "getCacheMode" "cacheMode")
  (:set "setAllowContentAccess" "content" allow)
  (:get "getAllowContentAccess" "content")
  (:set "setAllowFileAccess" "file" allow)
  (:get "getAllowFileAccess" "file")
  (:set "setBlockNetworkLoads" "block" flag)
  (:get "getBlockNetworkLoads" "block"))
(java-class "~SslErrorHandler;"
  (:super "~Handler;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "proceed" "()V" () (:public))
  (:method "cancel" "()V" () (:public)))
(java-class "~URLUtil;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor))
  (:method "starts" "(~String;~String;)Z" (url prefix) (:private :static)
    (java-return (b2i (and
                        (and
                          (dex-if-nez url)
                          (dex-if-ge (dex-invoke-virtual url "~String;" "length" "()I")
                            (dex-invoke-virtual prefix "~String;" "length" "()I")))
                        (dex-if-nez (dex-invoke-virtual url "~String;" "regionMatches" "(ZI~String;II)Z" 1 0
                                      prefix 0 (dex-invoke-virtual prefix "~String;" "length" "()I")))))))
  (:method "isAssetUrl" "(~String;)Z" (url) (:public :static)
    (java-return (b2i (and
                        (dex-if-nez url)
                        (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                                      (dex-const-string "file:///android_asset/")))))))
  (:method "isResourceUrl" "(~String;)Z" (url) (:public :static)
    (java-return (b2i (and
                        (dex-if-nez url)
                        (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                                      (dex-const-string "file:///android_res/")))))))
  (:method "isCookielessProxyUrl" "(~String;)Z" (url) (:public :static)
    (java-return (b2i (and
                        (dex-if-nez url)
                        (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                                      (dex-const-string "file:///cookieless_proxy/")))))))
  (:method "isFileUrl" "(~String;)Z" (url) (:public :static)
    (java-return (b2i (and
                        (and
                          (and
                            (dex-if-nez url)
                            (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                                          (dex-const-string "file://"))))
                          (not (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                                             (dex-const-string "file:///android_asset/")))))
                        (not (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                                           (dex-const-string "file:///cookieless_proxy/"))))))))
  (:method "isAboutUrl" "(~String;)Z" (url) (:public :static)
    (java-return (java-static "starts" url (dex-const-string "about:"))))
  (:method "isDataUrl" "(~String;)Z" (url) (:public :static)
    (java-return (java-static "starts" url (dex-const-string "data:"))))
  (:method "isJavaScriptUrl" "(~String;)Z" (url) (:public :static)
    (java-return (java-static "starts" url (dex-const-string "javascript:"))))
  (:method "isHttpUrl" "(~String;)Z" (url) (:public :static)
    (java-return (b2i (and
                        (and
                          (dex-if-nez url)
                          (dex-if-gt (dex-invoke-virtual url "~String;" "length" "()I") 6))
                        (dex-if-nez (dex-invoke-virtual
                                      (dex-invoke-virtual url "~String;" "substring" "(II)~String;" 0 7)
                                      "~String;" "equalsIgnoreCase" "(~String;)Z" (dex-const-string "http://")))))))
  (:method "isHttpsUrl" "(~String;)Z" (url) (:public :static)
    (java-return (b2i (and
                        (and
                          (dex-if-nez url)
                          (dex-if-gt (dex-invoke-virtual url "~String;" "length" "()I") 7))
                        (dex-if-nez (dex-invoke-virtual
                                      (dex-invoke-virtual url "~String;" "substring" "(II)~String;" 0 8)
                                      "~String;" "equalsIgnoreCase" "(~String;)Z"
                                      (dex-const-string "https://")))))))
  (:method "isNetworkUrl" "(~String;)Z" (url) (:public :static)
    (java-return (b2i (and
                        (and
                          (dex-if-nez url)
                          (not (dex-if-nez (dex-invoke-virtual url "~String;" "isEmpty" "()Z"))))
                        (or
                          (dex-if-nez (java-static "isHttpUrl" url))
                          (dex-if-nez (java-static "isHttpsUrl" url)))))))
  (:method "isContentUrl" "(~String;)Z" (url) (:public :static)
    (java-return (java-static "starts" url (dex-const-string "content:"))))
  (:method "isValidUrl" "(~String;)Z" (url) (:public :static)
    (java-return (b2i (and
                        (and
                          (dex-if-nez url)
                          (not (dex-if-nez (dex-invoke-virtual url "~String;" "isEmpty" "()Z"))))
                        (or
                          (or
                            (or
                              (or
                                (or
                                  (or
                                    (or
                                      (dex-if-nez (java-static "isAssetUrl" url))
                                      (dex-if-nez (java-static "isResourceUrl" url)))
                                    (dex-if-nez (java-static "isFileUrl" url)))
                                  (dex-if-nez (java-static "isAboutUrl" url)))
                                (dex-if-nez (java-static "isHttpUrl" url)))
                              (dex-if-nez (java-static "isHttpsUrl" url)))
                            (dex-if-nez (java-static "isJavaScriptUrl" url)))
                          (dex-if-nez (java-static "isContentUrl" url)))))))
  (:method "stripAnchor" "(~String;)~String;" (url) (:public :static)
    (let ((anchor (dex-invoke-virtual url "~String;" "indexOf" "(I)I" 35)))
      (java-return (if (dex-if-ne anchor -1)
                     (dex-invoke-virtual url "~String;" "substring" "(II)~String;" 0 anchor)
                     url))))
  (:method "guessUrl" "(~String;)~String;" (in-url) (:public :static)
    (let ((url (dex-invoke-virtual in-url "~String;" "trim" "()~String;")))
      (when (or
              (or
                (or
                  (or
                    (dex-if-nez (dex-invoke-virtual url "~String;" "isEmpty" "()Z"))
                    (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                                  (dex-const-string "about:"))))
                  (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                                (dex-const-string "data:"))))
                (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                              (dex-const-string "file:"))))
              (dex-if-nez (dex-invoke-virtual url "~String;" "startsWith" "(~String;)Z"
                            (dex-const-string "javascript:"))))
        (java-return url))
      (when (dex-if-nez (dex-invoke-virtual url "~String;" "endsWith" "(~String;)Z" (dex-const-string ".")))
        (setq url (dex-invoke-virtual url "~String;" "substring" "(II)~String;" 0
                    (dex-sub-int (dex-invoke-virtual url "~String;" "length" "()I") 1))))
      (dex-try
        (let ((u (java-new "~URI;" "(~String;)V" url)))
          (when (dex-if-eqz (dex-invoke-virtual u "~URI;" "getScheme" "()~String;"))
            (setq url (java-string "http://" ("~String;" url)))))
        (:catch ("Ljava/net/URISyntaxException;") e (setq url (java-string "http://" ("~String;" url)))))
      (java-return url)))
  (:method "guessFileName" "(~String;~String;~String;)~String;" (url content-disposition mime-type)
      (:public :static)
    (let ((name 0))
      (when (dex-if-nez content-disposition)
        (let ((m (dex-invoke-virtual
                   (dex-invoke-static "~Pattern;" "compile" "(~String;I)~Pattern;"
                     (dex-const-string "attachment;\\s*filename\\s*=\\s*(\"?)([^\"]*)\\1\\s*$")
                     (dex-sget "~Pattern;" "CASE_INSENSITIVE" "I")) "~Pattern;" "matcher"
                   "(~CharSequence;)~Matcher;" content-disposition)))
          (when (dex-if-nez (dex-invoke-virtual m "~Matcher;" "find" "()Z"))
            (setq name (dex-invoke-virtual m "~Matcher;" "group" "(I)~String;" 2)))
          (when (dex-if-nez name)
            (setq name (dex-invoke-virtual name "~String;" "substring" "(I)~String;"
                         (dex-add-int (dex-invoke-virtual name "~String;" "lastIndexOf" "(I)I" 47) 1))))))
      (when (dex-if-eqz name)
        (let ((decoded (dex-invoke-static "~Uri;" "decode" "(~String;)~String;" url)))
          (when (dex-if-nez decoded)
            (let ((q (dex-invoke-virtual decoded "~String;" "indexOf" "(I)I" 63)))
              (when (dex-if-gtz q)
                (setq decoded (dex-invoke-virtual decoded "~String;" "substring" "(II)~String;" 0 q)))
              (when (not (dex-if-nez (dex-invoke-virtual decoded "~String;" "endsWith" "(~String;)Z"
                                       (dex-const-string "/"))))
                (let ((slash (dex-add-int (dex-invoke-virtual decoded "~String;" "lastIndexOf" "(I)I" 47) 1)))
                  (when (dex-if-gtz slash)
                    (setq name (dex-invoke-virtual decoded "~String;" "substring" "(I)~String;" slash)))))))))
      (when (or (dex-if-eqz name) (dex-if-nez (dex-invoke-virtual name "~String;" "isEmpty" "()Z")))
        (setq name (dex-const-string "downloadfile")))
      (when (dex-if-ltz (dex-invoke-virtual name "~String;" "indexOf" "(I)I" 46))
        (let ((ext (if (dex-if-nez mime-type)
                     (dex-invoke-virtual (dex-invoke-static "~MimeTypeMap;" "getSingleton" "()~MimeTypeMap;")
                       "~MimeTypeMap;" "getExtensionFromMimeType" "(~String;)~String;" mime-type)
                     0)))
          (setq name (java-string ("~String;" name)
                       ("~String;" (if (dex-if-nez ext)
                                     (java-string "." ("~String;" ext))
                                     (if (and
                                           (dex-if-nez mime-type)
                                           (dex-if-nez (dex-invoke-virtual
                                                         (dex-invoke-virtual mime-type "~String;"
                                                           "toLowerCase" "()~String;") "~String;" "startsWith"
                                                         "(~String;)Z" (dex-const-string "text/"))))
                                       (if (dex-if-nez (dex-invoke-virtual mime-type "~String;"
                                                         "equalsIgnoreCase" "(~String;)Z"
                                                         (dex-const-string "text/html")))
                                         (dex-const-string ".html")
                                         (dex-const-string ".txt"))
                                       (dex-const-string ".bin"))))))))
      (java-return name))))
(java-class "~ValueCallback;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "onReceiveValue" "(~Object;)V" (value) (:public :abstract)))
(java-class "~WebBackForwardList;"
  (:super "~Object;" :interfaces ("~Cloneable;" "Ljava/io/Serializable;") :access (:public) :source t)
  (:field "items" "~ArrayList;" (:private :final))
  (:field "current" "I" (:private :final))
  (:method "<init>" "(~List;I)V" (items current) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "items" (java-new "~ArrayList;" "(Ljava/util/Collection;)V" items))
    (java-set-field "current" current))
  (:method "getCurrentItem" "()~WebHistoryItem;" () (:public :synchronized)
    (java-return (if (and
                       (dex-if-gez (java-field "current"))
                       (dex-if-lt (java-field "current")
                         (dex-invoke-virtual (java-field "items") "~ArrayList;" "size" "()I")))
                   (dex-check-cast "~WebHistoryItem;"
                     (dex-invoke-virtual (java-field "items") "~ArrayList;" "get" "(I)~Object;"
                       (java-field "current")))
                   0)))
  (:get "getCurrentIndex" "current" (:public :synchronized))
  (:method "getItemAtIndex" "(I)~WebHistoryItem;" (index) (:public :synchronized)
    (java-return (if (and
                       (dex-if-gez index)
                       (dex-if-lt index (dex-invoke-virtual (java-field "items") "~ArrayList;" "size" "()I")))
                   (dex-check-cast "~WebHistoryItem;"
                     (dex-invoke-virtual (java-field "items") "~ArrayList;" "get" "(I)~Object;" index))
                   0)))
  (:method "getSize" "()I" () (:public :synchronized)
    (java-return (dex-invoke-virtual (java-field "items") "~ArrayList;" "size" "()I")))
  (:method "clone" "()~WebBackForwardList;" () (:protected :synchronized)
    (java-return (java-new :self "(~List;I)V" (java-field "items") (java-field "current"))))
  (:bridge "clone" "()~Object;" "()~WebBackForwardList;" (:protected :bridge :synthetic)))
(java-class "~WebChromeClient;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" ())
  (:method "onProgressChanged" "(~WebView;I)V" (view new-progress) (:public))
  (:method "onReceivedTitle" "(~WebView;~String;)V" (view title) (:public))
  (:method "onReceivedIcon" "(~WebView;~Bitmap;)V" (view icon) (:public))
  (:method "onShowCustomView" "(~View;Landroid/webkit/WebChromeClient$CustomViewCallback;)V" (view callback)
      (:public))
  (:method "onHideCustomView" "()V" () (:public))
  (:method "onCreateWindow" "(~WebView;ZZ~Message;)Z" (view is-dialog is-user-gesture result-msg) (:public)
    (java-return 0))
  (:method "onCloseWindow" "(~WebView;)V" (window) (:public))
  (:method "onJsAlert" "(~WebView;~String;~String;~JsResult;)Z" (view url message result) (:public)
    (java-return 0))
  (:method "onJsConfirm" "(~WebView;~String;~String;~JsResult;)Z" (view url message result) (:public)
    (java-return 0))
  (:method "onPermissionRequest" "(~PermissionRequest;)V" (request) (:public)
    (dex-invoke-virtual request "~PermissionRequest;" "deny" "()V"))
  (:method "onPermissionRequestCanceled" "(~PermissionRequest;)V" (request) (:public))
  (:method "onConsoleMessage" "(~ConsoleMessage;)Z" (console-message) (:public) (java-return 0))
  (:method "getDefaultVideoPoster" "()~Bitmap;" () (:public) (java-return 0))
  (:method "getVideoLoadingProgressView" "()~View;" () (:public) (java-return 0))
  (:method "onShowFileChooser" "(~WebView;~ValueCallback;Landroid/webkit/WebChromeClient$FileChooserParams;)Z"
      (web-view file-path-callback file-chooser-params) (:public)
    (java-return 0))
  (:method "onReceivedTouchIconUrl" "(~WebView;~String;Z)V" (view url precomposed) (:public)))
(java-class "Landroid/webkit/WebChromeClient$CustomViewCallback;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~WebChromeClient;")
  (:method "onCustomViewHidden" "()V" () (:public :abstract)))
(java-class "Landroid/webkit/WebChromeClient$FileChooserParams;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~WebChromeClient;")
  (:consts ("MODE_OPEN" 0) ("MODE_OPEN_MULTIPLE" 1) ("MODE_SAVE" 3))
  (:super-init "()V" ())
  (:method "getMode" "()I" () (:public :abstract))
  (:method "getAcceptTypes" "()[~String;" () (:public :abstract))
  (:method "isCaptureEnabled" "()Z" () (:public :abstract))
  (:method "getTitle" "()~CharSequence;" () (:public :abstract))
  (:method "getFilenameHint" "()~String;" () (:public :abstract))
  (:method "createIntent" "()~Intent;" () (:public :abstract))
  (:method "parseResult" "(I~Intent;)[~Uri;" (result-code data) (:public :static) (java-return 0)))
(java-class "~WebHistoryItem;"
  (:super "~Object;" :interfaces ("~Cloneable;") :access (:public) :source t)
  (:fields "~String;" (:private :final) "url" "originalUrl" "title")
  (:method "<init>" "(~String;~String;~String;)V" (url original-url title) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "url" url)
    (java-set-field "originalUrl" original-url)
    (java-set-field "title" title))
  (:method "getId" "()I" () (:public)
    (java-return (dex-invoke-static "~System;" "identityHashCode" "(~Object;)I" this)))
  (:get "getUrl" "url")
  (:get "getOriginalUrl" "originalUrl")
  (:get "getTitle" "title")
  (:method "getFavicon" "()~Bitmap;" () (:public) (java-return 0))
  (:method "clone" "()~WebHistoryItem;" () (:protected)
    (java-return (java-new :self "(~String;~String;~String;)V" (java-field "url") (java-field "originalUrl")
                   (java-field "title"))))
  (:bridge "clone" "()~Object;" "()~WebHistoryItem;" (:protected :bridge :synthetic)))
(java-class "~WebMessage;"
  (:super "~Object;" :access (:public) :source t)
  (:field "data" "~String;" (:private :final))
  (:field "ports" "[~WebMessagePort;" (:private :final))
  (:method "<init>" "(~String;)V" (data) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~String;[~WebMessagePort;)V" data 0))
  (:method "<init>" "(~String;[~WebMessagePort;)V" (data ports) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "data" data)
    (java-set-field "ports" ports))
  (:get "getData" "data")
  (:get "getPorts" "ports"))
(java-class "~WebMessagePort;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "postMessage" "(~WebMessage;)V" (message) (:public :abstract))
  (:method "close" "()V" () (:public :abstract))
  (:method "setWebMessageCallback" "(~WebMessagePort$WebMessageCallback;)V" (callback) (:public :abstract))
  (:method "setWebMessageCallback" "(~WebMessagePort$WebMessageCallback;~Handler;)V" (callback handler)
      (:public :abstract)))
(java-class "~WebMessagePort$WebMessageCallback;"
  (:super "~Object;" :access (:public :static :abstract) :source t :outer "~WebMessagePort;")
  (:super-init "()V" ())
  (:method "onMessage" "(~WebMessagePort;~WebMessage;)V" (port message) (:public)))
(java-class "~WebResourceError;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:super-init "()V" ())
  (:method "getErrorCode" "()I" () (:public :abstract))
  (:method "getDescription" "()~CharSequence;" () (:public :abstract)))
(java-class "~WebResourceRequest;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "getUrl" "()~Uri;" () (:public :abstract))
  (:method "isForMainFrame" "()Z" () (:public :abstract))
  (:method "isRedirect" "()Z" () (:public :abstract))
  (:method "hasGesture" "()Z" () (:public :abstract))
  (:method "getMethod" "()~String;" () (:public :abstract))
  (:method "getRequestHeaders" "()~Map;" () (:public :abstract)))
(java-class "~WebResourceResponse;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "~String;" (:private) "mimeType" "encoding" "reason")
  (:field "status" "I" (:private))
  (:field "headers" "~Map;" (:private))
  (:field "data" "~InputStream;" (:private))
  (:method "<init>" "(~String;~String;~InputStream;)V" (mime-type encoding data) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "status" 200)
    (java-set-field "mimeType" mime-type)
    (java-set-field "encoding" encoding)
    (java-set-field "data" data))
  (:method "<init>" "(~String;~String;I~String;~Map;~InputStream;)V"
      (mime-type encoding status-code reason-phrase response-headers data) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~String;~String;~InputStream;)V" mime-type encoding data)
    (java-set-field "status" status-code)
    (java-set-field "reason" reason-phrase)
    (java-set-field "headers" response-headers))
  (:set "setMimeType" "mimeType" mime-type)
  (:get "getMimeType" "mimeType")
  (:set "setEncoding" "encoding" encoding)
  (:get "getEncoding" "encoding")
  (:method "setStatusCodeAndReasonPhrase" "(I~String;)V" (status-code reason-phrase) (:public)
    (java-set-field "status" status-code)
    (java-set-field "reason" reason-phrase))
  (:get "getStatusCode" "status")
  (:get "getReasonPhrase" "reason")
  (:set "setResponseHeaders" "headers" headers)
  (:get "getResponseHeaders" "headers")
  (:set "setData" "data" data)
  (:get "getData" "data"))
(java-class "~WebSettings;"
  (:super "~Object;" :access (:public :abstract) :source t)
  (:consts ("LOAD_DEFAULT" -1) ("LOAD_NORMAL" 0) ("LOAD_CACHE_ELSE_NETWORK" 1) ("LOAD_NO_CACHE" 2)
    ("LOAD_CACHE_ONLY" 3) ("MIXED_CONTENT_ALWAYS_ALLOW" 0) ("MIXED_CONTENT_NEVER_ALLOW" 1)
    ("MIXED_CONTENT_COMPATIBILITY_MODE" 2))
  (:super-init "()V" ())
  (:method "getDefaultUserAgent" "(~Context;)~String;" (context) (:public :static)
    (java-return (dex-const-string
                   "Mozilla/5.0 (Linux; Android 16; ScarletNX) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Mobile Safari/537.36")))
  (:method "setJavaScriptEnabled" "(Z)V" (flag) (:public :abstract))
  (:method "getJavaScriptEnabled" "()Z" () (:public :abstract))
  (:method "setDomStorageEnabled" "(Z)V" (flag) (:public :abstract))
  (:method "getDomStorageEnabled" "()Z" () (:public :abstract))
  (:method "setUserAgentString" "(~String;)V" (ua) (:public :abstract))
  (:method "getUserAgentString" "()~String;" () (:public :abstract))
  (:method "setCacheMode" "(I)V" (mode) (:public :abstract))
  (:method "getCacheMode" "()I" () (:public :abstract))
  (:method "setTextZoom" "(I)V" (text-zoom) (:public :abstract))
  (:method "getTextZoom" "()I" () (:public :abstract))
  (:method "setMixedContentMode" "(I)V" (mode) (:public :abstract))
  (:method "getMixedContentMode" "()I" () (:public :abstract))
  (:method "setLayoutAlgorithm" "(~WebSettings$LayoutAlgorithm;)V" (l) (:public :abstract))
  (:method "getLayoutAlgorithm" "()~WebSettings$LayoutAlgorithm;" () (:public :abstract))
  (:method "setPluginState" "(~WebSettings$PluginState;)V" (state) (:public :abstract))
  (:method "setFlag" "(~String;Z)V" (name flag) (:abstract))
  (:method "setValue" "(~String;I)V" (name value) (:abstract))
  (:method "setSupportZoom" "(Z)V" (support) (:public)
    (java-self "setFlag" this (dex-const-string "supportZoom") support))
  (:method "setBuiltInZoomControls" "(Z)V" (enabled) (:public)
    (java-self "setFlag" this (dex-const-string "builtInZoom") enabled))
  (:method "setDisplayZoomControls" "(Z)V" (enabled) (:public)
    (java-self "setFlag" this (dex-const-string "displayZoom") enabled))
  (:method "setAllowFileAccess" "(Z)V" (allow) (:public)
    (java-self "setFlag" this (dex-const-string "fileAccess") allow))
  (:method "setAllowContentAccess" "(Z)V" (allow) (:public)
    (java-self "setFlag" this (dex-const-string "contentAccess") allow))
  (:method "setLoadWithOverviewMode" "(Z)V" (overview) (:public)
    (java-self "setFlag" this (dex-const-string "overview") overview))
  (:method "setUseWideViewPort" "(Z)V" (use) (:public)
    (java-self "setFlag" this (dex-const-string "wideViewPort") use))
  (:method "setSupportMultipleWindows" "(Z)V" (support) (:public)
    (java-self "setFlag" this (dex-const-string "multipleWindows") support))
  (:method "setLoadsImagesAutomatically" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "images") flag))
  (:method "setBlockNetworkImage" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "blockImages") flag))
  (:method "setBlockNetworkLoads" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "blockLoads") flag))
  (:method "setDatabaseEnabled" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "database") flag))
  (:method "setAppCacheEnabled" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "appCache") flag))
  (:method "setAppCachePath" "(~String;)V" (path) (:public))
  (:method "setSavePassword" "(Z)V" (save) (:public))
  (:method "setSaveFormData" "(Z)V" (save) (:public))
  (:method "setGeolocationEnabled" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "geolocation") flag))
  (:method "setAllowFileAccessFromFileURLs" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "fileFromFile") flag))
  (:method "setAllowUniversalAccessFromFileURLs" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "universal") flag))
  (:method "setJavaScriptCanOpenWindowsAutomatically" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "jsWindows") flag))
  (:method "setMediaPlaybackRequiresUserGesture" "(Z)V" (require) (:public)
    (java-self "setFlag" this (dex-const-string "mediaGesture") require))
  (:method "setNeedInitialFocus" "(Z)V" (flag) (:public)
    (java-self "setFlag" this (dex-const-string "initialFocus") flag))
  (:method "setDefaultTextEncodingName" "(~String;)V" (encoding) (:public))
  (:method "setDefaultFontSize" "(I)V" (size) (:public)
    (java-self "setValue" this (dex-const-string "fontSize") size))
  (:method "setMinimumFontSize" "(I)V" (size) (:public)
    (java-self "setValue" this (dex-const-string "minFontSize") size))
  (:method "setRenderPriority" "(~WebSettings$RenderPriority;)V" (priority) (:public))
  (:method "setDefaultZoom" "(~WebSettings$ZoomDensity;)V" (zoom) (:public))
  (:method "setOffscreenPreRaster" "(Z)V" (enabled) (:public)
    (java-self "setFlag" this (dex-const-string "preRaster") enabled))
  (:method "setSafeBrowsingEnabled" "(Z)V" (enabled) (:public)
    (java-self "setFlag" this (dex-const-string "safeBrowsing") enabled))
  (:method "setForceDark" "(I)V" (force-dark) (:public)
    (java-self "setValue" this (dex-const-string "forceDark") force-dark))
  (:method "setAlgorithmicDarkeningAllowed" "(Z)V" (allow) (:public)
    (java-self "setFlag" this (dex-const-string "darkening") allow)))
(java-class "~WebSettings$LayoutAlgorithm;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~WebSettings;")
  (:enums "NORMAL" "SINGLE_COLUMN" "NARROW_COLUMNS" "TEXT_AUTOSIZING")
  (:field "$VALUES" "[~WebSettings$LayoutAlgorithm;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "NORMAL" :self (java-new :self "(~String;I)V" (dex-const-string "NORMAL") 0))
    (dex-sput-object :self "SINGLE_COLUMN"
      :self (java-new :self "(~String;I)V" (dex-const-string "SINGLE_COLUMN") 1))
    (dex-sput-object :self "NARROW_COLUMNS"
      :self (java-new :self "(~String;I)V" (dex-const-string "NARROW_COLUMNS") 2))
    (dex-sput-object :self "TEXT_AUTOSIZING"
      :self (java-new :self "(~String;I)V" (dex-const-string "TEXT_AUTOSIZING") 3))
    (let ((%values (dex-new-array "[~WebSettings$LayoutAlgorithm;" 4)))
      (dex-aput-object %values 0 (dex-sget-object :self "NORMAL" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "SINGLE_COLUMN" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "NARROW_COLUMNS" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "TEXT_AUTOSIZING" :self))
      (java-sput "$VALUES" %values))))
(java-class "~WebSettings$PluginState;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~WebSettings;")
  (:enums "ON" "ON_DEMAND" "OFF")
  (:field "$VALUES" "[~WebSettings$PluginState;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "ON" :self (java-new :self "(~String;I)V" (dex-const-string "ON") 0))
    (dex-sput-object :self "ON_DEMAND" :self (java-new :self "(~String;I)V" (dex-const-string "ON_DEMAND") 1))
    (dex-sput-object :self "OFF" :self (java-new :self "(~String;I)V" (dex-const-string "OFF") 2))
    (let ((%values (dex-new-array "[~WebSettings$PluginState;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "ON" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "ON_DEMAND" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "OFF" :self))
      (java-sput "$VALUES" %values))))
(java-class "~WebSettings$RenderPriority;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~WebSettings;")
  (:enums "NORMAL" "HIGH" "LOW")
  (:field "$VALUES" "[~WebSettings$RenderPriority;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "NORMAL" :self (java-new :self "(~String;I)V" (dex-const-string "NORMAL") 0))
    (dex-sput-object :self "HIGH" :self (java-new :self "(~String;I)V" (dex-const-string "HIGH") 1))
    (dex-sput-object :self "LOW" :self (java-new :self "(~String;I)V" (dex-const-string "LOW") 2))
    (let ((%values (dex-new-array "[~WebSettings$RenderPriority;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "NORMAL" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "HIGH" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "LOW" :self))
      (java-sput "$VALUES" %values))))
(java-class "~WebSettings$ZoomDensity;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~WebSettings;")
  (:enums "FAR" "MEDIUM" "CLOSE")
  (:field "$VALUES" "[~WebSettings$ZoomDensity;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "FAR" :self (java-new :self "(~String;I)V" (dex-const-string "FAR") 0))
    (dex-sput-object :self "MEDIUM" :self (java-new :self "(~String;I)V" (dex-const-string "MEDIUM") 1))
    (dex-sput-object :self "CLOSE" :self (java-new :self "(~String;I)V" (dex-const-string "CLOSE") 2))
    (let ((%values (dex-new-array "[~WebSettings$ZoomDensity;" 3)))
      (dex-aput-object %values 0 (dex-sget-object :self "FAR" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "MEDIUM" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "CLOSE" :self))
      (java-sput "$VALUES" %values))))
(java-class "~WebSettings$Values;"
  (:super "~WebSettings;" :access (:static :final) :source t :outer "~WebSettings;")
  (:field "values" "~HashMap;" (:private :final))
  (:field "userAgent" "~String;" (:private))
  (:method "<init>" "()V" () (:constructor)
    (dex-invoke-direct this "~WebSettings;" "<init>" "()V")
    (java-set-field "values" (java-new "~HashMap;" "()V"))
    (java-set-field "userAgent"
      (dex-invoke-static "~WebSettings;" "getDefaultUserAgent" "(~Context;)~String;" 0)))
  (:method "get" "(~String;~Object;)~Object;" (key fallback) (:private)
    (let ((v (dex-invoke-virtual (java-field "values") "~HashMap;" "get" "(~Object;)~Object;" key)))
      (java-return (if (dex-if-nez v) v fallback))))
  (:method "setJavaScriptEnabled" "(Z)V" (flag) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-const-string "js") (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" flag)))
  (:method "getJavaScriptEnabled" "()Z" () (:public :synchronized)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Boolean;"
                     (java-self "get" this (dex-const-string "js")
                       (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 0))) "~Boolean;" "booleanValue"
                   "()Z")))
  (:method "setDomStorageEnabled" "(Z)V" (flag) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-const-string "dom") (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" flag)))
  (:method "getDomStorageEnabled" "()Z" () (:public :synchronized)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Boolean;"
                     (java-self "get" this (dex-const-string "dom")
                       (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 0))) "~Boolean;" "booleanValue"
                   "()Z")))
  (:method "setUserAgentString" "(~String;)V" (ua) (:public :synchronized)
    (java-set-field "userAgent"
      (if (dex-if-nez ua)
        ua
        (dex-invoke-static "~WebSettings;" "getDefaultUserAgent" "(~Context;)~String;" 0))))
  (:get "getUserAgentString" "userAgent" (:public :synchronized))
  (:method "setCacheMode" "(I)V" (mode) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-const-string "cache") (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" mode)))
  (:method "getCacheMode" "()I" () (:public :synchronized)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Integer;"
                     (java-self "get" this (dex-const-string "cache")
                       (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                         (dex-sget "~WebSettings;" "LOAD_DEFAULT" "I")))) "~Integer;" "intValue" "()I")))
  (:method "setTextZoom" "(I)V" (text-zoom) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-const-string "zoom") (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" text-zoom)))
  (:method "getTextZoom" "()I" () (:public :synchronized)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Integer;"
                     (java-self "get" this (dex-const-string "zoom")
                       (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" 100))) "~Integer;" "intValue"
                   "()I")))
  (:method "setMixedContentMode" "(I)V" (mode) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-const-string "mixed") (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" mode)))
  (:method "getMixedContentMode" "()I" () (:public :synchronized)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Integer;"
                     (java-self "get" this (dex-const-string "mixed")
                       (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;"
                         (dex-sget "~WebSettings;" "MIXED_CONTENT_NEVER_ALLOW" "I")))) "~Integer;" "intValue"
                   "()I")))
  (:method "setLayoutAlgorithm" "(~WebSettings$LayoutAlgorithm;)V" (l) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-const-string "layout") l))
  (:method "getLayoutAlgorithm" "()~WebSettings$LayoutAlgorithm;" () (:public :synchronized)
    (java-return (dex-check-cast "~WebSettings$LayoutAlgorithm;"
                   (java-self "get" this (dex-const-string "layout")
                     (dex-sget-object "~WebSettings$LayoutAlgorithm;" "NARROW_COLUMNS"
                       "~WebSettings$LayoutAlgorithm;")))))
  (:method "setPluginState" "(~WebSettings$PluginState;)V" (state) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;"
      (dex-const-string "plugins") state))
  (:method "setFlag" "(~String;Z)V" (name flag) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;" name
      (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" flag)))
  (:method "setValue" "(~String;I)V" (name value) (:public :synchronized)
    (dex-invoke-virtual (java-field "values") "~HashMap;" "put" "(~Object;~Object;)~Object;" name
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" value))))
(java-class "~WebStorage;"
  (:super "~Object;" :access (:public) :source t)
  (:field "INSTANCE" "~WebStorage;" (:private :static :final))
  (:super-init "()V" ())
  (:method "getInstance" "()~WebStorage;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "getOrigins" "(~ValueCallback;)V" (callback) (:public)
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (java-new "~HashMap;" "()V"))))
  (:method "getUsageForOrigin" "(~String;~ValueCallback;)V" (origin callback) (:public)
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" 0))))
  (:method "getQuotaForOrigin" "(~String;~ValueCallback;)V" (origin callback) (:public)
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (dex-invoke-static "~Long;" "valueOf" "(J)~Long;" 0))))
  (:method "deleteOrigin" "(~String;)V" (origin) (:public))
  (:method "deleteAllData" "()V" () (:public))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))))
(java-class "Landroid/webkit/WebStorage$QuotaUpdater;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~WebStorage;")
  (:method "updateQuota" "(J)V" (new-quota) (:public :abstract)))
(java-class "Landroid/webkit/WebStorage$Origin;"
  (:super "~Object;" :access (:public :static) :source t :outer "~WebStorage;")
  (:super-init "()V" ())
  (:method "getOrigin" "()~String;" () (:public) (java-return 0))
  (:method "getQuota" "()J" () (:public) (java-return (dex-int-to-long 0)))
  (:method "getUsage" "()J" () (:public) (java-return (dex-int-to-long 0))))
(java-class "~WebView;"
  (:super "~FrameLayout;" :access (:public) :source t)
  (:consts ("RENDERER_PRIORITY_WAIVED" 0) ("RENDERER_PRIORITY_BOUND" 1) ("RENDERER_PRIORITY_IMPORTANT" 2))
  (:field "settings" "~WebSettings;" (:private :final))
  (:field "client" "~WebViewClient;" (:private))
  (:field "chrome" "~WebChromeClient;" (:private))
  (:fields "~String;" (:private) "url" "title")
  (:field "main" "~Handler;" (:private :final))
  (:method "<init>" "(~Context;)V" (context) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;)V" context 0))
  (:method "<init>" "(~Context;~AttributeSet;)V" (context attrs) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;I)V" context attrs 0))
  (:method "<init>" "(~Context;~AttributeSet;I)V" (context attrs def-style-attr) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~Context;~AttributeSet;II)V" context attrs def-style-attr 0))
  (:method "<init>" "(~Context;~AttributeSet;II)V" (context attrs def-style-attr def-style-res)
      (:public :constructor)
    (dex-invoke-direct this "~FrameLayout;" "<init>" "(~Context;~AttributeSet;II)V" context attrs
      def-style-attr def-style-res)
    (java-set-field "settings" (java-new "~WebSettings$Values;" "()V"))
    (java-set-field "client" (java-new "~WebViewClient;" "()V"))
    (java-set-field "main" (java-new "~Handler;" "(~Looper;)V"
                             (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))
  (:method "setWebContentsDebuggingEnabled" "(Z)V" (enabled) (:public :static))
  (:method "setDataDirectorySuffix" "(~String;)V" (suffix) (:public :static))
  (:method "findAddress" "(~String;)~String;" (addr) (:public :static) (java-return 0))
  (:method "getCurrentWebViewPackage" "()~PackageInfo;" () (:public :static)
    (let ((info (java-new "~PackageInfo;" "()V")))
      (dex-iput-object info "~PackageInfo;" "packageName" "~String;" (dex-const-string "com.android.webview"))
      (dex-iput-object info "~PackageInfo;" "versionName" "~String;" (dex-const-string "136.0.0.0"))
      (dex-invoke-virtual info "~PackageInfo;" "setLongVersionCode" "(J)V" 713600000)
      (java-return info)))
  (:method "clearClientCertPreferences" "(~Runnable;)V" (on-cleared) (:public :static)
    (when (dex-if-nez on-cleared) (dex-invoke-interface on-cleared "~Runnable;" "run" "()V")))
  (:get "getSettings" "settings")
  (:method "setWebViewClient" "(~WebViewClient;)V" (client) (:public)
    (java-set-field "client" (if (dex-if-nez client) client (java-new "~WebViewClient;" "()V"))))
  (:get "getWebViewClient" "client")
  (:set "setWebChromeClient" "chrome" client)
  (:get "getWebChromeClient" "chrome")
  (:method "loadUrl" "(~String;)V" (url) (:public)
    (java-set-field "url" url)
    (dex-invoke-virtual (java-field "main") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V" (:invoke-direct :self "lambda$loadUrl$0" "(~String;)V") this
        url)))
  (:method "loadUrl" "(~String;~Map;)V" (url additional-http-headers) (:public)
    (dex-invoke-virtual this :self "loadUrl" "(~String;)V" url))
  (:method "copyBackForwardList" "()~WebBackForwardList;" () (:public)
    (java-return (java-new "~WebBackForwardList;" "(~List;I)V" (dex-invoke-static "~List;" "of" "()~List;") -1)))
  (:method "canGoBackOrForward" "(I)Z" (steps) (:public) (java-return 0))
  (:method "goBackOrForward" "(I)V" (steps) (:public))
  (:method "saveState" "(~Bundle;)~WebBackForwardList;" (out-state) (:public) (java-return 0))
  (:method "restoreState" "(~Bundle;)~WebBackForwardList;" (in-state) (:public) (java-return 0))
  (:method "findAllAsync" "(~String;)V" (find) (:public))
  (:method "findNext" "(Z)V" (forward) (:public))
  (:method "clearMatches" "()V" () (:public))
  (:method "postWebMessage" "(~WebMessage;~Uri;)V" (message target-origin) (:public))
  (:method "createWebMessageChannel" "()[~WebMessagePort;" () (:public)
    (java-return (dex-new-array "[~WebMessagePort;" 0)))
  (:method "getCertificate" "()Landroid/net/http/SslCertificate;" () (:public) (java-return 0))
  (:method "getScale" "()F" () (:public)
    (java-return (dex-iget
                   (dex-invoke-virtual (dex-invoke-virtual this :self "getResources" "()~Resources;")
                     "~Resources;" "getDisplayMetrics" "()~DisplayMetrics;") "~DisplayMetrics;" "density" "F")))
  (:method "getWebViewClassLoader" "()~ClassLoader;" () (:public :static)
    (java-return (dex-invoke-virtual (dex-const-class :self) "~Class;" "getClassLoader" "()~ClassLoader;")))
  (:method "getWebViewLooper" "()~Looper;" () (:public)
    (java-return (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;")))
  (:method "createPrintDocumentAdapter" "(~String;)Landroid/print/PrintDocumentAdapter;" (document-name)
      (:public)
    (java-return 0))
  (:method "loadData" "(~String;~String;~String;)V" (data mime-type encoding) (:public)
    (dex-invoke-virtual this :self "loadUrl" "(~String;)V" (dex-const-string "about:blank")))
  (:method "loadDataWithBaseURL" "(~String;~String;~String;~String;~String;)V"
      (base-url data mime-type encoding history-url) (:public)
    (dex-invoke-virtual this :self "loadUrl" "(~String;)V"
      (if (dex-if-nez base-url) base-url (dex-const-string "about:blank"))))
  (:method "postUrl" "(~String;[B)V" (url post-data) (:public)
    (dex-invoke-virtual this :self "loadUrl" "(~String;)V" url))
  (:method "reload" "()V" () (:public)
    (when (dex-if-nez (java-field "url"))
      (dex-invoke-virtual this :self "loadUrl" "(~String;)V" (java-field "url"))))
  (:method "stopLoading" "()V" () (:public))
  (:method "canGoBack" "()Z" () (:public) (java-return 0))
  (:method "canGoForward" "()Z" () (:public) (java-return 0))
  (:method "goBack" "()V" () (:public))
  (:method "goForward" "()V" () (:public))
  (:get "getUrl" "url")
  (:get "getOriginalUrl" "url")
  (:get "getTitle" "title")
  (:method "getProgress" "()I" () (:public) (java-return 100))
  (:method "getContentHeight" "()I" () (:public) (java-return 0))
  (:method "evaluateJavascript" "(~String;~ValueCallback;)V" (script result-callback) (:public)
    (when (dex-if-nez result-callback)
      (dex-invoke-virtual (java-field "main") "~Handler;" "post" "(~Runnable;)Z"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-static :self "lambda$evaluateJavascript$1" "(~ValueCallback;)V") result-callback))))
  (:method "addJavascriptInterface" "(~Object;~String;)V" (object name) (:public))
  (:method "removeJavascriptInterface" "(~String;)V" (name) (:public))
  (:method "clearCache" "(Z)V" (include-disk-files) (:public))
  (:method "clearHistory" "()V" () (:public))
  (:method "clearFormData" "()V" () (:public))
  (:method "clearSslPreferences" "()V" () (:public))
  (:method "onPause" "()V" () (:public))
  (:method "onResume" "()V" () (:public))
  (:method "pauseTimers" "()V" () (:public))
  (:method "resumeTimers" "()V" () (:public))
  (:method "destroy" "()V" () (:public))
  (:method "setInitialScale" "(I)V" (scale-in-percent) (:public))
  (:method "setNetworkAvailable" "(Z)V" (network-up) (:public))
  (:method "setDownloadListener" "(~DownloadListener;)V" (listener) (:public))
  (:method "setFindListener" "(~WebView$FindListener;)V" (listener) (:public))
  (:method "setRendererPriorityPolicy" "(IZ)V" (renderer-requested-priority waived-when-not-visible) (:public))
  (:method "getHitTestResult" "()~WebView$HitTestResult;" () (:public)
    (java-return (java-new "~WebView$HitTestResult;" "()V")))
  (:method "requestFocusNodeHref" "(~Message;)V" (href-msg) (:public))
  (:method "zoomIn" "()Z" () (:public) (java-return 0))
  (:method "zoomOut" "()Z" () (:public) (java-return 0))
  (:method "flingScroll" "(II)V" (vx vy) (:public))
  (:method "pageUp" "(Z)Z" (top) (:public) (java-return 0))
  (:method "pageDown" "(Z)Z" (bottom) (:public) (java-return 0))
  (:method "startSafeBrowsing" "(~Context;~ValueCallback;)V" (context callback) (:public :static)
    (when (dex-if-nez callback)
      (dex-invoke-interface callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
        (dex-invoke-static "~Boolean;" "valueOf" "(Z)~Boolean;" 0))))
  (:method "buildLayer" "()V" () (:public))
  (:method "setScrollContainer" "(Z)V" (is-scroll-container) (:public))
  (:method "onOverScrolled" "(IIZZ)V" (scroll-x scroll-y clamped-x clamped-y) (:protected)
    (dex-invoke-virtual this :self "scrollTo" "(II)V" scroll-x scroll-y))
  (:method "onDraw" "(~Canvas;)V" (canvas) (:protected))
  (:method "lambda$loadUrl$0" "(~String;)V" (url) (:private :synthetic)
    (dex-invoke-virtual (java-field "client") "~WebViewClient;" "onPageStarted" "(~WebView;~String;~Bitmap;)V"
      this url 0)
    (when (dex-if-nez (java-field "chrome"))
      (dex-invoke-virtual (java-field "chrome") "~WebChromeClient;" "onProgressChanged" "(~WebView;I)V" this
        100))
    (dex-invoke-virtual (java-field "client") "~WebViewClient;" "onPageFinished" "(~WebView;~String;)V" this
      url))
  (:method "lambda$evaluateJavascript$1" "(~ValueCallback;)V" (result-callback) (:private :static :synthetic)
    (dex-invoke-interface result-callback "~ValueCallback;" "onReceiveValue" "(~Object;)V"
      (dex-const-string "null"))))
(java-class "Landroid/webkit/WebView$WebViewTransport;"
  (:super "~Object;" :access (:public) :source t :outer "~WebView;")
  (:field "this$0" "~WebView;" (:final :synthetic))
  (:field "view" "~WebView;" (:private))
  (:method "<init>" "(~WebView;)V" (%outer) (:public :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:set "setWebView" "view" webview (:public :synchronized))
  (:get "getWebView" "view" (:public :synchronized)))
(java-class "~WebView$HitTestResult;"
  (:super "~Object;" :access (:public :static) :source t :outer "~WebView;")
  (:const "UNKNOWN_TYPE" 0)
  (:super-init "()V" ())
  (:method "getType" "()I" () (:public) (java-return (java-sget "UNKNOWN_TYPE")))
  (:method "getExtra" "()~String;" () (:public) (java-return 0)))
(java-class "~WebView$FindListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~WebView;")
  (:method "onFindResultReceived" "(IIZ)V" (active-match-ordinal number-of-matches is-done-counting)
      (:public :abstract)))
(java-class "~WebViewClient;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("ERROR_UNKNOWN" -1) ("ERROR_HOST_LOOKUP" -2) ("ERROR_CONNECT" -6) ("ERROR_TIMEOUT" -8))
  (:super-init "()V" ())
  (:method "shouldOverrideUrlLoading" "(~WebView;~String;)Z" (view url) (:public) (java-return 0))
  (:method "shouldOverrideUrlLoading" "(~WebView;~WebResourceRequest;)Z" (view request) (:public)
    (java-return (dex-invoke-virtual this :self "shouldOverrideUrlLoading" "(~WebView;~String;)Z" view
                   (dex-invoke-virtual
                     (dex-invoke-interface request "~WebResourceRequest;" "getUrl" "()~Uri;") "~Uri;"
                     "toString" "()~String;"))))
  (:method "onPageStarted" "(~WebView;~String;~Bitmap;)V" (view url favicon) (:public))
  (:method "onPageFinished" "(~WebView;~String;)V" (view url) (:public))
  (:method "onLoadResource" "(~WebView;~String;)V" (view url) (:public))
  (:method "onPageCommitVisible" "(~WebView;~String;)V" (view url) (:public))
  (:method "shouldInterceptRequest" "(~WebView;~String;)~WebResourceResponse;" (view url) (:public)
    (java-return 0))
  (:method "shouldInterceptRequest" "(~WebView;~WebResourceRequest;)~WebResourceResponse;" (view request)
      (:public)
    (java-return (dex-invoke-virtual this :self "shouldInterceptRequest"
                   "(~WebView;~String;)~WebResourceResponse;" view
                   (dex-invoke-virtual
                     (dex-invoke-interface request "~WebResourceRequest;" "getUrl" "()~Uri;") "~Uri;"
                     "toString" "()~String;"))))
  (:method "onReceivedError" "(~WebView;I~String;~String;)V" (view error-code description failing-url)
      (:public))
  (:method "onReceivedError" "(~WebView;~WebResourceRequest;~WebResourceError;)V" (view request error)
      (:public))
  (:method "onReceivedHttpError" "(~WebView;~WebResourceRequest;~WebResourceResponse;)V"
      (view request error-response) (:public))
  (:method "onReceivedSslError" "(~WebView;~SslErrorHandler;~SslError;)V" (view handler error) (:public)
    (dex-invoke-virtual handler "~SslErrorHandler;" "cancel" "()V"))
  (:method "onUnhandledKeyEvent" "(~WebView;~KeyEvent;)V" (view event) (:public))
  (:method "shouldOverrideKeyEvent" "(~WebView;~KeyEvent;)Z" (view event) (:public) (java-return 0))
  (:method "doUpdateVisitedHistory" "(~WebView;~String;Z)V" (view url is-reload) (:public))
  (:method "onScaleChanged" "(~WebView;FF)V" (view old-scale new-scale) (:public))
  (:method "onRenderProcessGone" "(~WebView;~RenderProcessGoneDetail;)Z" (view detail) (:public)
    (java-return 0))
  (:method "onReceivedHttpAuthRequest" "(~WebView;~HttpAuthHandler;~String;~String;)V"
      (view handler host realm) (:public)
    (dex-invoke-virtual handler "~HttpAuthHandler;" "cancel" "()V")))
(java-class "~WebViewDatabase;"
  (:super "~Object;" :access (:public) :source t)
  (:field "INSTANCE" "~WebViewDatabase;" (:private :static :final))
  (:field "auth" "~HashMap;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "auth" (java-new "~HashMap;" "()V")))
  (:method "getInstance" "(~Context;)~WebViewDatabase;" (context) (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "hasUsernamePassword" "()Z" () (:public) (java-return 0))
  (:method "clearUsernamePassword" "()V" () (:public))
  (:method "hasHttpAuthUsernamePassword" "()Z" () (:public :synchronized)
    (java-return (b2i (not (dex-if-nez (dex-invoke-virtual (java-field "auth") "~HashMap;" "isEmpty" "()Z"))))))
  (:method "clearHttpAuthUsernamePassword" "()V" () (:public :synchronized)
    (dex-invoke-virtual (java-field "auth") "~HashMap;" "clear" "()V"))
  (:method "setHttpAuthUsernamePassword" "(~String;~String;~String;~String;)V" (host realm username password)
      (:public :synchronized)
    (dex-check-cast "[~String;"
      (dex-invoke-virtual (java-field "auth") "~HashMap;" "put" "(~Object;~Object;)~Object;"
        (java-string ("~String;" host) ("~String;" (dex-const-string (dex-utf16 10))) ("~String;" realm))
        (java-array "[~String;" username password))))
  (:method "getHttpAuthUsernamePassword" "(~String;~String;)[~String;" (host realm) (:public :synchronized)
    (let ((v (dex-check-cast "[~String;"
               (dex-invoke-virtual (java-field "auth") "~HashMap;" "get" "(~Object;)~Object;"
                 (java-string ("~String;" host) ("~String;" (dex-const-string (dex-utf16 10)))
                   ("~String;" realm))))))
      (java-return (if (dex-if-nez v)
                     (dex-check-cast "[~String;" (dex-invoke-virtual v "[~String;" "clone" "()~Object;"))
                     0))))
  (:method "hasFormData" "()Z" () (:public) (java-return 0))
  (:method "clearFormData" "()V" () (:public))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V"))))
