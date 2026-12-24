;;;; android-net.lisp - Java classes of android-net, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/app/" "Service")
  ("android/content/" "Context" "Intent")
  ("android/net/" "ConnectivityManager" "ConnectivityManager$NetworkCallback" "DnsResolver"
    "DnsResolver$Callback" "DnsResolver$DnsException" "LinkProperties" "LinkProperties$1" "Network"
    "NetworkCapabilities" "NetworkInfo" "NetworkInfo$DetailedState" "NetworkInfo$State" "NetworkRequest"
    "NetworkRequest$Builder" "TransportInfo" "Uri" "Uri$1" "Uri$Builder" "Uri$StringUri" "VpnService"
    "VpnService$Builder")
  ("android/net/http/" "HttpResponseCache" "SslCertificate" "SslCertificate$DName" "SslError")
  ("android/net/nsd/" "NsdManager" "NsdManager$RegistrationListener" "NsdServiceInfo" "NsdServiceInfo$1")
  ("android/net/ssl/" "SSLSockets")
  ("android/net/wifi/" "WifiInfo" "WifiInfo$1" "WifiManager")
  ("android/net/wifi/p2p/" "WifiP2pManager")
  ("android/os/" "CancellationSignal" "Handler" "IBinder" "Looper" "Parcel" "Parcelable" "Parcelable$Creator")
  ("java/io/" "ByteArrayOutputStream" "File" "IOException")
  ("java/lang/" "Character" "ClassLoader" "Enum" "Exception" "IllegalArgumentException" "Integer" "Math"
    "Object" "Runnable" "String" "StringBuilder" "Thread" "ThreadLocal" "Throwable")
  ("java/net/" "DatagramSocket" "Inet6Address" "InetAddress" "ResponseCache" "Socket" "URI" "URL"
    "URLConnection")
  ("java/nio/charset/" "Charset" "StandardCharsets")
  ("java/nio/file/" "Files" "Path")
  ("java/security/cert/" "X509Certificate")
  ("java/util/" "ArrayList" "Arrays" "Collections" "Date" "HashMap" "LinkedHashSet" "List" "Locale" "Map"
    "Set")
  ("java/util/concurrent/" "Executor")
  ("java/util/function/" "IntPredicate" "Supplier")
  ("java/util/stream/" "IntStream")
  ("javax/net/ssl/" "SSLSocket" "X509TrustManager")
  ("javax/security/auth/x500/" "X500Principal"))
(java-class "~ConnectivityManager;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("TYPE_MOBILE" 0) ("TYPE_WIFI" 1) ("TYPE_ETHERNET" 9))
  (:field "CONNECTIVITY_ACTION" "~String;" (:public :static :final)
    (dex-const-string "android.net.conn.CONNECTIVITY_CHANGE"))
  (:const "RESTRICT_BACKGROUND_STATUS_DISABLED" 1)
  (:field "handler" "~Handler;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "handler"
      (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))
  (:method "online" "()Z" () (:private :static)
    (java-return (dex-invoke-static "Lsnx/android/Network;" "online" "()Z")))
  (:method "getActiveNetwork" "()~Network;" () (:public)
    (java-return (if (dex-if-nez (java-static "online")) (dex-sget-object "~Network;" "HOST" "~Network;") 0)))
  (:method "getActiveNetworkInfo" "()~NetworkInfo;" () (:public)
    (java-return (if (dex-if-nez (java-static "online")) (java-new "~NetworkInfo;" "()V") 0)))
  (:method "getNetworkInfo" "(~Network;)~NetworkInfo;" (network) (:public)
    (java-return (if (dex-if-nez (java-static "online")) (java-new "~NetworkInfo;" "()V") 0)))
  (:method "getNetworkInfo" "(I)~NetworkInfo;" (network-type) (:public)
    (java-return (if (and
                       (dex-if-nez (java-static "online"))
                       (dex-if-eq network-type (java-sget "TYPE_ETHERNET")))
                   (java-new "~NetworkInfo;" "()V")
                   0)))
  (:method "getAllNetworkInfo" "()[~NetworkInfo;" () (:public)
    (java-return (if (dex-if-nez (java-static "online"))
                   (java-array "[~NetworkInfo;" (java-new "~NetworkInfo;" "()V"))
                   (dex-new-array "[~NetworkInfo;" 0))))
  (:method "getAllNetworks" "()[~Network;" () (:public)
    (java-return (if (dex-if-nez (java-static "online"))
                   (java-array "[~Network;" (dex-sget-object "~Network;" "HOST" "~Network;"))
                   (dex-new-array "[~Network;" 0))))
  (:method "getNetworkCapabilities" "(~Network;)~NetworkCapabilities;" (network) (:public)
    (java-return (if (and (dex-if-nez (java-static "online")) (dex-if-nez network))
                   (java-new "~NetworkCapabilities;" "()V")
                   0)))
  (:method "getLinkProperties" "(~Network;)~LinkProperties;" (network) (:public)
    (java-return (if (and (dex-if-nez (java-static "online")) (dex-if-nez network))
                   (java-new "~LinkProperties;" "()V")
                   0)))
  (:method "reportNetworkConnectivity" "(~Network;Z)V" (network has-connectivity) (:public))
  (:method "isActiveNetworkMetered" "()Z" () (:public) (java-return 0))
  (:method "getRestrictBackgroundStatus" "()I" () (:public)
    (java-return (java-sget "RESTRICT_BACKGROUND_STATUS_DISABLED")))
  (:method "bindProcessToNetwork" "(~Network;)Z" (network) (:public) (java-return 1))
  (:method "getBoundNetworkForProcess" "()~Network;" () (:public) (java-return 0))
  (:method "available" "(~ConnectivityManager$NetworkCallback;)V" (cb) (:private)
    (when (not (dex-if-nez (java-static "online"))) (java-return))
    (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V"
        (:invoke-static :self "lambda$available$0" "(~ConnectivityManager$NetworkCallback;)V") cb)))
  (:method "registerNetworkCallback" "(~NetworkRequest;~ConnectivityManager$NetworkCallback;)V"
      (request network-callback) (:public)
    (java-self "available" this network-callback))
  (:method "registerNetworkCallback" "(~NetworkRequest;~ConnectivityManager$NetworkCallback;~Handler;)V"
      (request network-callback handler) (:public)
    (java-self "available" this network-callback))
  (:method "registerDefaultNetworkCallback" "(~ConnectivityManager$NetworkCallback;)V" (network-callback)
      (:public)
    (java-self "available" this network-callback))
  (:method "registerDefaultNetworkCallback" "(~ConnectivityManager$NetworkCallback;~Handler;)V"
      (network-callback handler) (:public)
    (java-self "available" this network-callback))
  (:method "requestNetwork" "(~NetworkRequest;~ConnectivityManager$NetworkCallback;)V"
      (request network-callback) (:public)
    (java-self "available" this network-callback))
  (:method "unregisterNetworkCallback" "(~ConnectivityManager$NetworkCallback;)V" (network-callback) (:public))
  (:method "lambda$available$0" "(~ConnectivityManager$NetworkCallback;)V" (cb) (:private :static :synthetic)
    (dex-invoke-virtual cb "~ConnectivityManager$NetworkCallback;" "onAvailable" "(~Network;)V"
      (dex-sget-object "~Network;" "HOST" "~Network;"))
    (dex-invoke-virtual cb "~ConnectivityManager$NetworkCallback;" "onCapabilitiesChanged"
      "(~Network;~NetworkCapabilities;)V" (dex-sget-object "~Network;" "HOST" "~Network;")
      (java-new "~NetworkCapabilities;" "()V"))))
(java-class "~ConnectivityManager$NetworkCallback;"
  (:super "~Object;" :access (:public :static) :source t :outer "~ConnectivityManager;")
  (:const "FLAG_INCLUDE_LOCATION_INFO" 1)
  (:super-init "()V" ())
  (:method "<init>" "(I)V" (flags) (:public :constructor) (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "onPreCheck" "(~Network;)V" (network) (:public))
  (:method "onAvailable" "(~Network;)V" (network) (:public))
  (:method "onLosing" "(~Network;I)V" (network max-ms-to-live) (:public))
  (:method "onLost" "(~Network;)V" (network) (:public))
  (:method "onUnavailable" "()V" () (:public))
  (:method "onCapabilitiesChanged" "(~Network;~NetworkCapabilities;)V" (network network-capabilities)
      (:public))
  (:method "onLinkPropertiesChanged" "(~Network;~LinkProperties;)V" (network link-properties) (:public))
  (:method "onBlockedStatusChanged" "(~Network;Z)V" (network blocked) (:public)))
(java-class "~DnsResolver;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("CLASS_IN" 1) ("TYPE_A" 1) ("TYPE_AAAA" 28) ("FLAG_EMPTY" 0) ("FLAG_NO_RETRY" 1)
    ("FLAG_NO_CACHE_STORE" 2) ("FLAG_NO_CACHE_LOOKUP" 4) ("ERROR_PARSE" 0) ("ERROR_SYSTEM" 1))
  (:field "INSTANCE" "~DnsResolver;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "getInstance" "()~DnsResolver;" () (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "query" "(~Network;~String;I~Executor;~CancellationSignal;~DnsResolver$Callback;)V"
      (network domain flags executor cancellation-signal callback) (:public)
    (java-static "lookup" domain -1 executor callback))
  (:method "query" "(~Network;~String;II~Executor;~CancellationSignal;~DnsResolver$Callback;)V"
      (network domain ns-type flags executor cancellation-signal callback) (:public)
    (java-static "lookup" domain ns-type executor callback))
  (:method "lookup" "(~String;I~Executor;~DnsResolver$Callback;)V" (domain type executor callback)
      (:private :static)
    (dex-invoke-virtual
      (java-new "~Thread;" "(~Runnable;~String;)V"
        (dex-invoke-custom "~Runnable;" "run" "()V"
          (:invoke-static :self "lambda$lookup$0" "(~String;I~Executor;~DnsResolver$Callback;)V") domain type
          executor callback) (dex-const-string "DnsResolver")) "~Thread;" "start" "()V"))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V")))
  (:method "lambda$static$1" "(~DnsResolver$Callback;~ArrayList;)V" (callback out)
      (:private :static :synthetic)
    (dex-invoke-interface callback "~DnsResolver$Callback;" "onAnswer" "(~Object;I)V" out 0))
  (:method "lambda$static$2" "(~DnsResolver$Callback;~IOException;)V" (callback e)
      (:private :static :synthetic)
    (dex-invoke-interface callback "~DnsResolver$Callback;" "onError" "(~DnsResolver$DnsException;)V"
      (java-new "~DnsResolver$DnsException;" "(I~Throwable;)V" (java-sget "ERROR_SYSTEM") e)))
  (:method "lambda$lookup$0" "(~String;I~Executor;~DnsResolver$Callback;)V" (domain type executor callback)
      (:private :static :synthetic)
    (dex-try
      (let ((out (java-new "~ArrayList;" "()V")))
        (java-for-each (a "[~InetAddress;" (dex-invoke-static "~InetAddress;" "getAllByName"
                                             "(~String;)[~InetAddress;" domain))
          (let ((v6 (b2i (dex-if-nez (dex-instance-of a "~Inet6Address;")))))
            (when (or (dex-if-eq type -1) (dex-if-eq (b2i (dex-if-eq type (java-sget "TYPE_AAAA"))) v6))
              (dex-invoke-virtual out "~ArrayList;" "add" "(~Object;)Z" a))))
        (dex-invoke-interface executor "~Executor;" "execute" "(~Runnable;)V"
          (dex-invoke-custom "~Runnable;" "run" "()V"
            (:invoke-static :self "lambda$static$1" "(~DnsResolver$Callback;~ArrayList;)V") callback out)))
      (:catch ("~IOException;") e
        (dex-invoke-interface executor "~Executor;" "execute" "(~Runnable;)V"
          (dex-invoke-custom "~Runnable;" "run" "()V"
            (:invoke-static :self "lambda$static$2" "(~DnsResolver$Callback;~IOException;)V") callback e))))))
(java-class "~DnsResolver$Callback;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~DnsResolver;")
  (:method "onAnswer" "(~Object;I)V" (answer rcode) (:public :abstract))
  (:method "onError" "(~DnsResolver$DnsException;)V" (error) (:public :abstract)))
(java-class "~DnsResolver$DnsException;"
  (:super "~Exception;" :access (:public :static) :source t :outer "~DnsResolver;")
  (:field "code" "I" (:public :final))
  (:method "<init>" "(I~Throwable;)V" (code cause) (:public :constructor)
    (dex-invoke-direct this "~Exception;" "<init>" "(~Throwable;)V" cause)
    (java-set-field "code" code)))
(java-class "Landroid/net/InetAddresses;"
  (:super "~Object;" :access (:public :final) :source t)
  (:super-init "()V" () (:private :constructor))
  (:method "isNumericAddress" "(~String;)Z" (address) (:public :static)
    (when (or (dex-if-eqz address) (dex-if-nez (dex-invoke-virtual address "~String;" "isEmpty" "()Z")))
      (java-return 0))
    (when (dex-if-gez (dex-invoke-virtual address "~String;" "indexOf" "(I)I" 58))
      (let ((a (if (and
                     (dex-if-nez (dex-invoke-virtual address "~String;" "startsWith" "(~String;)Z"
                                   (dex-const-string "[")))
                     (dex-if-nez (dex-invoke-virtual address "~String;" "endsWith" "(~String;)Z"
                                   (dex-const-string "]"))))
                 (dex-invoke-virtual address "~String;" "substring" "(II)~String;" 1
                   (dex-sub-int (dex-invoke-virtual address "~String;" "length" "()I") 1))
                 address)))
        (when (not (dex-if-nez (dex-invoke-virtual a "~String;" "matches" "(~String;)Z"
                                 (dex-const-string "[0-9A-Fa-f:.%a-zA-Z_]+"))))
          (java-return 0))
        (dex-try
          (java-return (b2i (dex-if-nez (dex-instance-of
                                          (dex-invoke-static "~InetAddress;" "getByName"
                                            "(~String;)~InetAddress;" a) "~Inet6Address;"))))
          (:catch ("Ljava/net/UnknownHostException;") e (java-return 0)))))
    (let ((parts (dex-invoke-virtual address "~String;" "split" "(~String;I)[~String;"
                   (dex-const-string "\\.") -1)))
      (when (dex-if-ne (dex-array-length parts) 4) (java-return 0))
      (java-for-each (p "[~String;" parts)
        (when (or
                (or
                  (or
                    (dex-if-nez (dex-invoke-virtual p "~String;" "isEmpty" "()Z"))
                    (dex-if-gt (dex-invoke-virtual p "~String;" "length" "()I") 3))
                  (not (dex-if-nez (dex-invoke-interface
                                     (dex-invoke-virtual p "~String;" "chars" "()~IntStream;") "~IntStream;"
                                     "allMatch" "(~IntPredicate;)Z"
                                     (dex-invoke-custom "~IntPredicate;" "test" "(I)Z"
                                       (:invoke-static "~Character;" "isDigit" "(I)Z"))))))
                (dex-if-gt (dex-invoke-static "~Integer;" "parseInt" "(~String;)I" p) 255))
          (java-return 0)))
      (java-return 1)))
  (:method "parseNumericAddress" "(~String;)~InetAddress;" (address) (:public :static)
    (when (not (dex-if-nez (java-static "isNumericAddress" address)))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Not a numeric address: " ("~String;" address)))))
    (dex-try
      (let ((a (if (dex-if-nez (dex-invoke-virtual address "~String;" "startsWith" "(~String;)Z"
                                 (dex-const-string "[")))
                 (dex-invoke-virtual address "~String;" "substring" "(II)~String;" 1
                   (dex-sub-int (dex-invoke-virtual address "~String;" "length" "()I") 1))
                 address)))
        (java-return (dex-invoke-static "~InetAddress;" "getByName" "(~String;)~InetAddress;" a)))
      (:catch ("Ljava/net/UnknownHostException;") e
        (dex-throw (java-new "~IllegalArgumentException;" "(~String;~Throwable;)V"
                     (java-string "Not a numeric address: " ("~String;" address)) e))))))
(java-class "~LinkProperties;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:field "dnsServers" "~List;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "dnsServers" (java-new "~ArrayList;" "()V"))
    (dex-try
      (java-for-each (line "~List;"
                       (dex-invoke-static "~Files;" "readAllLines" "(~Path;)~List;"
                         (dex-invoke-static "~Path;" "of" "(~String;[~String;)~Path;"
                           (dex-const-string "/etc/resolv.conf") (java-array "[~String;"))) :as "~String;")
        (let ((f (dex-invoke-virtual (dex-invoke-virtual line "~String;" "trim" "()~String;") "~String;"
                   "split" "(~String;)[~String;" (dex-const-string "\\s+"))))
          (when (and
                  (and
                    (dex-if-ge (dex-array-length f) 2)
                    (dex-if-nez (dex-invoke-virtual (dex-aget-object f 0) "~String;" "equals" "(~Object;)Z"
                                  (dex-const-string "nameserver"))))
                  (dex-if-nez (dex-invoke-virtual (dex-aget-object f 1) "~String;" "matches" "(~String;)Z"
                                (dex-const-string "[0-9a-fA-F.:]+"))))
            (dex-invoke-interface (java-field "dnsServers") "~List;" "add" "(~Object;)Z"
              (dex-invoke-static "~InetAddress;" "getByName" "(~String;)~InetAddress;" (dex-aget-object f 1))))))
      (:catch ("~IOException;" "Ljava/lang/RuntimeException;") e)))
  (:method "getInterfaceName" "()~String;" () (:public) (java-return (dex-const-string "eth0")))
  (:method "getDnsServers" "()~List;" () (:public)
    (java-return (java-new "~ArrayList;" "(Ljava/util/Collection;)V" (java-field "dnsServers"))))
  (:method "isPrivateDnsActive" "()Z" () (:public) (java-return 0))
  (:method "getPrivateDnsServerName" "()~String;" () (:public) (java-return 0))
  (:method "getDomains" "()~String;" () (:public) (java-return 0))
  (:method "getMtu" "()I" () (:public) (java-return 0))
  (:method "getDhcpServerAddress" "()Ljava/net/Inet4Address;" () (:public) (java-return 0))
  (:method "isWakeOnLanSupported" "()Z" () (:public) (java-return 0))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~LinkProperties$1;" "()V"))))
(java-class "~LinkProperties$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~LinkProperties;" (in) (:public)
    (java-return (dex-check-cast "~LinkProperties;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~LinkProperties;" (size) (:public)
    (java-return (dex-new-array "[~LinkProperties;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~LinkProperties;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~LinkProperties;"))
(java-class "~Network;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public) :source t)
  (:field "HOST" "~Network;" (:public :static :final))
  (:field "netId" "I" (:private :final))
  (:method "<init>" "(I)V" (net-id) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "netId" net-id))
  (:method "getAllByName" "(~String;)[~InetAddress;" (host) (:public)
    (java-return (dex-invoke-static "~InetAddress;" "getAllByName" "(~String;)[~InetAddress;" host)))
  (:method "getByName" "(~String;)~InetAddress;" (host) (:public)
    (java-return (dex-invoke-static "~InetAddress;" "getByName" "(~String;)~InetAddress;" host)))
  (:method "openConnection" "(~URL;)~URLConnection;" (url) (:public)
    (java-return (dex-invoke-virtual url "~URL;" "openConnection" "()~URLConnection;")))
  (:method "getNetworkHandle" "()J" () (:public) (java-return (dex-int-to-long (java-field "netId"))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((n 0))
      (block method
        (java-return (b2i (and
                            (java-instance n :self o)
                            (dex-if-eq (dex-iget n :self "netId" "I") (java-field "netId"))))))))
  (:get "hashCode" "netId")
  (:method "toString" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Integer;" "toString" "(I)~String;" (java-field "netId"))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeInt" "(I)V" (java-field "netId")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "HOST" :self (java-new :self "(I)V" 100))))
(java-class "~NetworkCapabilities;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:consts ("NET_CAPABILITY_MMS" 0) ("NET_CAPABILITY_NOT_METERED" 11) ("NET_CAPABILITY_INTERNET" 12)
    ("NET_CAPABILITY_NOT_RESTRICTED" 13) ("NET_CAPABILITY_TRUSTED" 14) ("NET_CAPABILITY_NOT_VPN" 15)
    ("NET_CAPABILITY_VALIDATED" 16) ("NET_CAPABILITY_CAPTIVE_PORTAL" 17) ("NET_CAPABILITY_NOT_ROAMING" 18)
    ("NET_CAPABILITY_FOREGROUND" 19) ("NET_CAPABILITY_NOT_CONGESTED" 20) ("NET_CAPABILITY_NOT_SUSPENDED" 21)
    ("NET_CAPABILITY_TEMPORARILY_NOT_METERED" 25) ("TRANSPORT_CELLULAR" 0) ("TRANSPORT_WIFI" 1)
    ("TRANSPORT_BLUETOOTH" 2) ("TRANSPORT_ETHERNET" 3) ("TRANSPORT_VPN" 4))
  (:super-init "()V" ())
  (:method "<init>" "(~NetworkCapabilities;)V" (nc) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V"))
  (:method "hasCapability" "(I)Z" (capability) (:public)
    (java-return (b2i (or
                        (or
                          (or
                            (or
                              (or
                                (or
                                  (or
                                    (or
                                      (or
                                        (dex-if-eq capability (java-sget "NET_CAPABILITY_INTERNET"))
                                        (dex-if-eq capability (java-sget "NET_CAPABILITY_VALIDATED")))
                                      (dex-if-eq capability (java-sget "NET_CAPABILITY_NOT_METERED")))
                                    (dex-if-eq capability (java-sget "NET_CAPABILITY_NOT_RESTRICTED")))
                                  (dex-if-eq capability (java-sget "NET_CAPABILITY_TRUSTED")))
                                (dex-if-eq capability (java-sget "NET_CAPABILITY_NOT_VPN")))
                              (dex-if-eq capability (java-sget "NET_CAPABILITY_NOT_ROAMING")))
                            (dex-if-eq capability (java-sget "NET_CAPABILITY_FOREGROUND")))
                          (dex-if-eq capability (java-sget "NET_CAPABILITY_NOT_CONGESTED")))
                        (dex-if-eq capability (java-sget "NET_CAPABILITY_NOT_SUSPENDED"))))))
  (:method "hasTransport" "(I)Z" (transport-type) (:public)
    (java-return (b2i (dex-if-eq transport-type (java-sget "TRANSPORT_ETHERNET")))))
  (:method "getCapabilities" "()[I" () (:public)
    (java-return (java-array "[I" (java-sget "NET_CAPABILITY_INTERNET") (java-sget "NET_CAPABILITY_VALIDATED")
                   (java-sget "NET_CAPABILITY_NOT_METERED"))))
  (:method "getTransportInfo" "()~TransportInfo;" () (:public) (java-return 0))
  (:method "getLinkDownstreamBandwidthKbps" "()I" () (:public) (java-return 1000000))
  (:method "getLinkUpstreamBandwidthKbps" "()I" () (:public) (java-return 1000000))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)))
(java-class "~NetworkInfo;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public) :source t)
  (:super-init "()V" ())
  (:method "isConnected" "()Z" () (:public) (java-return 1))
  (:method "isConnectedOrConnecting" "()Z" () (:public) (java-return 1))
  (:method "isAvailable" "()Z" () (:public) (java-return 1))
  (:method "isRoaming" "()Z" () (:public) (java-return 0))
  (:method "getType" "()I" () (:public) (java-return (dex-sget "~ConnectivityManager;" "TYPE_ETHERNET" "I")))
  (:method "getSubtype" "()I" () (:public) (java-return 0))
  (:method "getSubtypeName" "()~String;" () (:public) (java-return (dex-const-string "")))
  (:method "getExtraInfo" "()~String;" () (:public) (java-return 0))
  (:method "isFailover" "()Z" () (:public) (java-return 0))
  (:method "getDetailedState" "()~NetworkInfo$DetailedState;" () (:public)
    (java-return (dex-sget-object "~NetworkInfo$DetailedState;" "CONNECTED" "~NetworkInfo$DetailedState;")))
  (:method "getTypeName" "()~String;" () (:public) (java-return (dex-const-string "ETHERNET")))
  (:method "getState" "()~NetworkInfo$State;" () (:public)
    (java-return (dex-sget-object "~NetworkInfo$State;" "CONNECTED" "~NetworkInfo$State;")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)))
(java-class "~NetworkInfo$State;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~NetworkInfo;")
  (:enums "CONNECTING" "CONNECTED" "SUSPENDED" "DISCONNECTING" "DISCONNECTED" "UNKNOWN")
  (:field "$VALUES" "[~NetworkInfo$State;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "CONNECTING"
      :self (java-new :self "(~String;I)V" (dex-const-string "CONNECTING") 0))
    (dex-sput-object :self "CONNECTED" :self (java-new :self "(~String;I)V" (dex-const-string "CONNECTED") 1))
    (dex-sput-object :self "SUSPENDED" :self (java-new :self "(~String;I)V" (dex-const-string "SUSPENDED") 2))
    (dex-sput-object :self "DISCONNECTING"
      :self (java-new :self "(~String;I)V" (dex-const-string "DISCONNECTING") 3))
    (dex-sput-object :self "DISCONNECTED"
      :self (java-new :self "(~String;I)V" (dex-const-string "DISCONNECTED") 4))
    (dex-sput-object :self "UNKNOWN" :self (java-new :self "(~String;I)V" (dex-const-string "UNKNOWN") 5))
    (let ((%values (dex-new-array "[~NetworkInfo$State;" 6)))
      (dex-aput-object %values 0 (dex-sget-object :self "CONNECTING" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "CONNECTED" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "SUSPENDED" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "DISCONNECTING" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "DISCONNECTED" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "UNKNOWN" :self))
      (java-sput "$VALUES" %values))))
(java-class "~NetworkInfo$DetailedState;"
  (:super "~Enum;" :access (:public :static :final :enum) :source t :outer "~NetworkInfo;")
  (:enums "IDLE" "SCANNING" "CONNECTING" "AUTHENTICATING" "OBTAINING_IPADDR" "CONNECTED" "SUSPENDED"
    "DISCONNECTING" "DISCONNECTED" "FAILED" "BLOCKED" "VERIFYING_POOR_LINK" "CAPTIVE_PORTAL_CHECK")
  (:field "$VALUES" "[~NetworkInfo$DetailedState;" (:private :static :final :synthetic))
  (:super-init "(~String;I)V" (%name %ordinal) (:private :constructor))
  (:enum-methods)
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "IDLE" :self (java-new :self "(~String;I)V" (dex-const-string "IDLE") 0))
    (dex-sput-object :self "SCANNING" :self (java-new :self "(~String;I)V" (dex-const-string "SCANNING") 1))
    (dex-sput-object :self "CONNECTING"
      :self (java-new :self "(~String;I)V" (dex-const-string "CONNECTING") 2))
    (dex-sput-object :self "AUTHENTICATING"
      :self (java-new :self "(~String;I)V" (dex-const-string "AUTHENTICATING") 3))
    (dex-sput-object :self "OBTAINING_IPADDR"
      :self (java-new :self "(~String;I)V" (dex-const-string "OBTAINING_IPADDR") 4))
    (dex-sput-object :self "CONNECTED" :self (java-new :self "(~String;I)V" (dex-const-string "CONNECTED") 5))
    (dex-sput-object :self "SUSPENDED" :self (java-new :self "(~String;I)V" (dex-const-string "SUSPENDED") 6))
    (dex-sput-object :self "DISCONNECTING"
      :self (java-new :self "(~String;I)V" (dex-const-string "DISCONNECTING") 7))
    (dex-sput-object :self "DISCONNECTED"
      :self (java-new :self "(~String;I)V" (dex-const-string "DISCONNECTED") 8))
    (dex-sput-object :self "FAILED" :self (java-new :self "(~String;I)V" (dex-const-string "FAILED") 9))
    (dex-sput-object :self "BLOCKED" :self (java-new :self "(~String;I)V" (dex-const-string "BLOCKED") 10))
    (dex-sput-object :self "VERIFYING_POOR_LINK"
      :self (java-new :self "(~String;I)V" (dex-const-string "VERIFYING_POOR_LINK") 11))
    (dex-sput-object :self "CAPTIVE_PORTAL_CHECK"
      :self (java-new :self "(~String;I)V" (dex-const-string "CAPTIVE_PORTAL_CHECK") 12))
    (let ((%values (dex-new-array "[~NetworkInfo$DetailedState;" 13)))
      (dex-aput-object %values 0 (dex-sget-object :self "IDLE" :self))
      (dex-aput-object %values 1 (dex-sget-object :self "SCANNING" :self))
      (dex-aput-object %values 2 (dex-sget-object :self "CONNECTING" :self))
      (dex-aput-object %values 3 (dex-sget-object :self "AUTHENTICATING" :self))
      (dex-aput-object %values 4 (dex-sget-object :self "OBTAINING_IPADDR" :self))
      (dex-aput-object %values 5 (dex-sget-object :self "CONNECTED" :self))
      (dex-aput-object %values 6 (dex-sget-object :self "SUSPENDED" :self))
      (dex-aput-object %values 7 (dex-sget-object :self "DISCONNECTING" :self))
      (dex-aput-object %values 8 (dex-sget-object :self "DISCONNECTED" :self))
      (dex-aput-object %values 9 (dex-sget-object :self "FAILED" :self))
      (dex-aput-object %values 10 (dex-sget-object :self "BLOCKED" :self))
      (dex-aput-object %values 11 (dex-sget-object :self "VERIFYING_POOR_LINK" :self))
      (dex-aput-object %values 12 (dex-sget-object :self "CAPTIVE_PORTAL_CHECK" :self))
      (java-sput "$VALUES" %values))))
(java-class "~NetworkRequest;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public) :source t)
  (:super-init "()V" ())
  (:method "hasCapability" "(I)Z" (capability) (:public) (java-return 1))
  (:method "hasTransport" "(I)Z" (transport-type) (:public) (java-return 0))
  (:method "getCapabilities" "()[I" () (:public) (java-return (dex-new-array "[I" 0)))
  (:method "getTransportTypes" "()[I" () (:public) (java-return (dex-new-array "[I" 0)))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)))
(java-class "~NetworkRequest$Builder;"
  (:super "~Object;" :access (:public :static) :source t :outer "~NetworkRequest;")
  (:super-init "()V" ())
  (:method "addCapability" "(I)~NetworkRequest$Builder;" (capability) (:public) (java-return this))
  (:method "removeCapability" "(I)~NetworkRequest$Builder;" (capability) (:public) (java-return this))
  (:method "addTransportType" "(I)~NetworkRequest$Builder;" (transport-type) (:public) (java-return this))
  (:method "removeTransportType" "(I)~NetworkRequest$Builder;" (transport-type) (:public) (java-return this))
  (:method "clearCapabilities" "()~NetworkRequest$Builder;" () (:public) (java-return this))
  (:method "setIncludeOtherUidNetworks" "(Z)~NetworkRequest$Builder;" (include) (:public) (java-return this))
  (:method "build" "()~NetworkRequest;" () (:public) (java-return (java-new "~NetworkRequest;" "()V"))))
(java-class "Landroid/net/TrafficStats;"
  (:super "~Object;" :access (:public) :source t)
  (:field "UNSUPPORTED" "J" (:public :static :final) -1)
  (:field "tag" "~ThreadLocal;" (:private :static :final))
  (:super-init "()V" ())
  (:method "setThreadStatsTag" "(I)V" (t%) (:public :static)
    (dex-invoke-virtual (java-sget "tag") "~ThreadLocal;" "set" "(~Object;)V"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" t%)))
  (:method "getAndSetThreadStatsTag" "(I)I" (t%) (:public :static)
    (let ((old (dex-invoke-virtual
                 (dex-check-cast "~Integer;"
                   (dex-invoke-virtual (java-sget "tag") "~ThreadLocal;" "get" "()~Object;")) "~Integer;"
                 "intValue" "()I")))
      (dex-invoke-virtual (java-sget "tag") "~ThreadLocal;" "set" "(~Object;)V"
        (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" t%))
      (java-return old)))
  (:method "getThreadStatsTag" "()I" () (:public :static)
    (java-return (dex-invoke-virtual
                   (dex-check-cast "~Integer;"
                     (dex-invoke-virtual (java-sget "tag") "~ThreadLocal;" "get" "()~Object;")) "~Integer;"
                   "intValue" "()I")))
  (:method "clearThreadStatsTag" "()V" () (:public :static)
    (dex-invoke-virtual (java-sget "tag") "~ThreadLocal;" "set" "(~Object;)V"
      (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" -1)))
  (:method "tagSocket" "(~Socket;)V" (socket) (:public :static))
  (:method "untagSocket" "(~Socket;)V" (socket) (:public :static))
  (:method "tagDatagramSocket" "(~DatagramSocket;)V" (socket) (:public :static))
  (:method "untagDatagramSocket" "(~DatagramSocket;)V" (socket) (:public :static))
  (:method "incrementOperationCount" "(I)V" (operation-count) (:public :static))
  (:method "incrementOperationCount" "(II)V" (tag operation-count) (:public :static))
  (:method "getMobileRxBytes" "()J" () (:public :static) (java-return (java-sget "UNSUPPORTED")))
  (:method "getMobileTxBytes" "()J" () (:public :static) (java-return (java-sget "UNSUPPORTED")))
  (:method "getTotalRxBytes" "()J" () (:public :static) (java-return (java-sget "UNSUPPORTED")))
  (:method "getTotalTxBytes" "()J" () (:public :static) (java-return (java-sget "UNSUPPORTED")))
  (:method "getUidRxBytes" "(I)J" (uid) (:public :static) (java-return (java-sget "UNSUPPORTED")))
  (:method "getUidTxBytes" "(I)J" (uid) (:public :static) (java-return (java-sget "UNSUPPORTED")))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "tag" (dex-invoke-static "~ThreadLocal;" "withInitial" "(~Supplier;)~ThreadLocal;"
                       (dex-invoke-custom "~Supplier;" "get" "()~Object;"
                         (:invoke-static :self "lambda$static$0" "()~Integer;")))))
  (:method "lambda$static$0" "()~Integer;" () (:private :static :synthetic)
    (java-return (dex-invoke-static "~Integer;" "valueOf" "(I)~Integer;" -1))))
(java-class "~TransportInfo;" (:super "~Object;" :access (:public :abstract :interface) :source t))
(java-class "~Uri;"
  (:super "~Object;" :interfaces ("~Parcelable;" "Ljava/lang/Comparable;") :access (:public :abstract)
    :source t)
  (:field "EMPTY" "~Uri;" (:public :static :final))
  (:field "HEX" "~String;" (:private :static :final) (dex-const-string "0123456789ABCDEF"))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:super-init "()V" () (:constructor))
  (:method "parse" "(~String;)~Uri;" (uri-string) (:public :static)
    (java-return (java-new "~Uri$StringUri;" "(~String;)V" uri-string)))
  (:method "fromFile" "(~File;)~Uri;" (file) (:public :static)
    (java-return (dex-invoke-virtual
                   (dex-invoke-virtual
                     (dex-invoke-virtual
                       (dex-invoke-virtual (java-new "~Uri$Builder;" "()V") "~Uri$Builder;" "scheme"
                         "(~String;)~Uri$Builder;" (dex-const-string "file")) "~Uri$Builder;" "authority"
                       "(~String;)~Uri$Builder;" (dex-const-string "")) "~Uri$Builder;" "path"
                     "(~String;)~Uri$Builder;"
                     (dex-invoke-virtual file "~File;" "getAbsolutePath" "()~String;")) "~Uri$Builder;"
                   "build" "()~Uri;")))
  (:method "fromParts" "(~String;~String;~String;)~Uri;" (scheme ssp fragment) (:public :static)
    (java-return (java-new "~Uri$StringUri;" "(~String;)V"
                   (java-string ("~String;" scheme) ":"
                     ("~String;" (dex-invoke-static :self "encode" "(~String;~String;)~String;" ssp
                                   (dex-const-string "/@:?")))
                     ("~String;" (if (dex-if-nez fragment)
                                   (java-string "#" ("~String;" (dex-invoke-static :self "encode"
                                                                  "(~String;)~String;" fragment)))
                                   (dex-const-string "")))))))
  (:method "withAppendedPath" "(~Uri;~String;)~Uri;" (base-uri path-segment) (:public :static)
    (java-return (dex-invoke-virtual
                   (dex-invoke-virtual (java-self "buildUpon" base-uri) "~Uri$Builder;" "appendEncodedPath"
                     "(~String;)~Uri$Builder;" path-segment) "~Uri$Builder;" "build" "()~Uri;")))
  (:method "isHierarchical" "()Z" () (:public :abstract))
  (:method "isOpaque" "()Z" () (:public)
    (java-return (b2i (not (dex-if-nez (java-self "isHierarchical" this))))))
  (:method "isRelative" "()Z" () (:public) (java-return (b2i (dex-if-eqz (java-self "getScheme" this)))))
  (:method "isAbsolute" "()Z" () (:public)
    (java-return (b2i (not (dex-if-nez (java-self "isRelative" this))))))
  (:method "getScheme" "()~String;" () (:public :abstract))
  (:method "getSchemeSpecificPart" "()~String;" () (:public :abstract))
  (:method "getEncodedSchemeSpecificPart" "()~String;" () (:public :abstract))
  (:method "getAuthority" "()~String;" () (:public :abstract))
  (:method "getEncodedAuthority" "()~String;" () (:public :abstract))
  (:method "getUserInfo" "()~String;" () (:public :abstract))
  (:method "getEncodedUserInfo" "()~String;" () (:public :abstract))
  (:method "getHost" "()~String;" () (:public :abstract))
  (:method "getPort" "()I" () (:public :abstract))
  (:method "getPath" "()~String;" () (:public :abstract))
  (:method "getEncodedPath" "()~String;" () (:public :abstract))
  (:method "getQuery" "()~String;" () (:public :abstract))
  (:method "getEncodedQuery" "()~String;" () (:public :abstract))
  (:method "getFragment" "()~String;" () (:public :abstract))
  (:method "getEncodedFragment" "()~String;" () (:public :abstract))
  (:method "getPathSegments" "()~List;" () (:public :abstract))
  (:method "getLastPathSegment" "()~String;" () (:public :abstract))
  (:method "buildUpon" "()~Uri$Builder;" () (:public :abstract))
  (:method "getQueryParameterNames" "()~Set;" () (:public)
    (let ((q (java-self "getEncodedQuery" this)))
      (when (dex-if-eqz q) (java-return (dex-invoke-static "~Collections;" "emptySet" "()~Set;")))
      (let ((names (java-new "~LinkedHashSet;" "()V")))
        (java-for-each (part "[~String;" (dex-invoke-virtual q "~String;" "split" "(~String;)[~String;"
                                           (dex-const-string "&")))
          (let ((eq (dex-invoke-virtual part "~String;" "indexOf" "(I)I" 61)))
            (dex-invoke-virtual names "~LinkedHashSet;" "add" "(~Object;)Z"
              (java-static "decode" (if (dex-if-gez eq)
                                      (dex-invoke-virtual part "~String;" "substring" "(II)~String;" 0 eq)
                                      part)))))
        (java-return (dex-invoke-static "~Collections;" "unmodifiableSet" "(~Set;)~Set;" names)))))
  (:method "getQueryParameters" "(~String;)~List;" (key) (:public)
    (let ((q (java-self "getEncodedQuery" this)))
      (when (dex-if-eqz q) (java-return (dex-invoke-static "~Collections;" "emptyList" "()~List;")))
      (let ((values (java-new "~ArrayList;" "()V")))
        (java-for-each (part "[~String;" (dex-invoke-virtual q "~String;" "split" "(~String;)[~String;"
                                           (dex-const-string "&")))
          (let ((eq (dex-invoke-virtual part "~String;" "indexOf" "(I)I" 61)))
            (when (dex-if-nez (dex-invoke-virtual
                                (java-static "decode" (if (dex-if-gez eq)
                                                        (dex-invoke-virtual part "~String;" "substring"
                                                          "(II)~String;" 0 eq)
                                                        part)) "~String;" "equals" "(~Object;)Z" key))
              (dex-invoke-virtual values "~ArrayList;" "add" "(~Object;)Z"
                (if (dex-if-gez eq)
                  (java-static "decode" (dex-invoke-virtual
                                          (dex-invoke-virtual part "~String;" "substring" "(I)~String;"
                                            (dex-add-int eq 1)) "~String;" "replace" "(CC)~String;" 43 32))
                  (dex-const-string ""))))))
        (java-return values))))
  (:method "getQueryParameter" "(~String;)~String;" (key) (:public)
    (let ((v (java-self "getQueryParameters" this key)))
      (java-return (if (dex-if-nez (dex-invoke-interface v "~List;" "isEmpty" "()Z"))
                     0
                     (dex-check-cast "~String;" (dex-invoke-interface v "~List;" "get" "(I)~Object;" 0))))))
  (:method "getBooleanQueryParameter" "(~String;Z)Z" (key default-value) (:public)
    (let ((v (java-self "getQueryParameter" this key)))
      (when (dex-if-eqz v) (java-return default-value))
      (setq v (dex-invoke-virtual v "~String;" "toLowerCase" "(~Locale;)~String;"
                (dex-sget-object "~Locale;" "ROOT" "~Locale;")))
      (java-return (b2i (and
                          (not (dex-if-nez (dex-invoke-virtual (dex-const-string "false") "~String;" "equals"
                                             "(~Object;)Z" v)))
                          (not (dex-if-nez (dex-invoke-virtual (dex-const-string "0") "~String;" "equals"
                                             "(~Object;)Z" v))))))))
  (:method "normalizeScheme" "()~Uri;" () (:public)
    (let ((s (java-self "getScheme" this)))
      (java-return (if (or
                         (dex-if-eqz s)
                         (dex-if-nez (dex-invoke-virtual s "~String;" "equals" "(~Object;)Z"
                                       (dex-invoke-virtual s "~String;" "toLowerCase" "(~Locale;)~String;"
                                         (dex-sget-object "~Locale;" "ROOT" "~Locale;")))))
                     this
                     (dex-invoke-virtual
                       (dex-invoke-virtual (java-self "buildUpon" this) "~Uri$Builder;" "scheme"
                         "(~String;)~Uri$Builder;"
                         (dex-invoke-virtual s "~String;" "toLowerCase" "(~Locale;)~String;"
                           (dex-sget-object "~Locale;" "ROOT" "~Locale;"))) "~Uri$Builder;" "build" "()~Uri;")))))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((u 0))
      (block method
        (java-return (b2i (and
                            (java-instance u :self o)
                            (dex-if-nez (dex-invoke-virtual
                                          (dex-invoke-virtual this :self "toString" "()~String;") "~String;"
                                          "equals" "(~Object;)Z" (dex-invoke-virtual u :self "toString"
                                                                   "()~String;")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-invoke-virtual (dex-invoke-virtual this :self "toString" "()~String;") "~String;"
                   "hashCode" "()I")))
  (:method "compareTo" "(~Uri;)I" (other) (:public)
    (java-return (dex-invoke-virtual (dex-invoke-virtual this :self "toString" "()~String;") "~String;"
                   "compareTo" "(~String;)I" (dex-invoke-virtual other :self "toString" "()~String;"))))
  (:method "toSafeString" "()~String;" () (:public)
    (java-return (dex-invoke-virtual this :self "toString" "()~String;")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (out flags) (:public)
    (dex-invoke-virtual out "~Parcel;" "writeString" "(~String;)V"
      (dex-invoke-virtual this :self "toString" "()~String;")))
  (:method "writeToParcel" "(~Parcel;~Uri;)V" (out uri) (:public :static)
    (dex-invoke-virtual out "~Parcel;" "writeString" "(~String;)V"
      (if (dex-if-nez uri) (dex-invoke-virtual uri :self "toString" "()~String;") 0)))
  (:method "encode" "(~String;)~String;" (s) (:public :static)
    (java-return (dex-invoke-static :self "encode" "(~String;~String;)~String;" s 0)))
  (:method "encode" "(~String;~String;)~String;" (s allow) (:public :static)
    (when (dex-if-eqz s) (java-return 0))
    (let ((b 0))
      (let ((bytes (dex-invoke-virtual s "~String;" "getBytes" "(~Charset;)[B"
                     (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;"))))
        (let* ((i 0))
          (java-loop ((dex-if-lt i (dex-array-length bytes)) (setq i (dex-add-int i 1)))
            (let ((c (dex-and-int (dex-aget-byte bytes i) 255)))
              (let ((ok (b2i (and
                               (dex-if-lt c 128)
                               (or
                                 (or
                                   (dex-if-nez (dex-invoke-static "~Character;" "isLetterOrDigit" "(I)Z" c))
                                   (dex-if-gez (dex-invoke-virtual (dex-const-string "_-!.~'()*") "~String;"
                                                 "indexOf" "(I)I" c)))
                                 (and
                                   (dex-if-nez allow)
                                   (dex-if-gez (dex-invoke-virtual allow "~String;" "indexOf" "(I)I" c))))))))
                (if (dex-if-nez ok)
                  (when (dex-if-nez b)
                    (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" (dex-int-to-char c)))
                  (progn
                    (when (dex-if-eqz b)
                      (setq b (java-new "~StringBuilder;" "(~String;)V"
                                (java-new "~String;" "([BII~Charset;)V" bytes 0 i
                                  (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;")))))
                    (dex-invoke-virtual
                      (dex-invoke-virtual
                        (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 37)
                        "~StringBuilder;" "append" "(C)~StringBuilder;"
                        (dex-invoke-virtual (java-sget "HEX") "~String;" "charAt" "(I)C" (dex-shr-int c 4)))
                      "~StringBuilder;" "append" "(C)~StringBuilder;"
                      (dex-invoke-virtual (java-sget "HEX") "~String;" "charAt" "(I)C" (dex-and-int c 15)))))))))
        (java-return (if (dex-if-nez b) (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;") s)))))
  (:method "decode" "(~String;)~String;" (s) (:public :static)
    (when (dex-if-eqz s) (java-return 0))
    (when (dex-if-ltz (dex-invoke-virtual s "~String;" "indexOf" "(I)I" 37)) (java-return s))
    (let ((out (java-new "~ByteArrayOutputStream;" "()V")))
      (let* ((i 0))
        (java-loop ((dex-if-lt i (dex-invoke-virtual s "~String;" "length" "()I")) (setq i (dex-add-int i 1)))
          (let ((c (dex-invoke-virtual s "~String;" "charAt" "(I)C" i)))
            (when (and
                    (dex-if-eq c 37)
                    (dex-if-lt (dex-add-int i 2) (dex-invoke-virtual s "~String;" "length" "()I")))
              (let ((h (dex-invoke-static "~Character;" "digit" "(CI)I"
                         (dex-invoke-virtual s "~String;" "charAt" "(I)C" (dex-add-int i 1)) 16)))
                (let ((l (dex-invoke-static "~Character;" "digit" "(CI)I"
                           (dex-invoke-virtual s "~String;" "charAt" "(I)C" (dex-add-int i 2)) 16)))
                  (when (and (dex-if-gez h) (dex-if-gez l))
                    (progn
                      (dex-invoke-virtual out "~ByteArrayOutputStream;" "write" "(I)V"
                        (dex-or-int (dex-shl-int h 4) l))
                      (setq i (dex-add-int i 2))
                      (return-from continue))))))
            (let ((b (dex-invoke-virtual (dex-invoke-static "~String;" "valueOf" "(C)~String;" c) "~String;"
                       "getBytes" "(~Charset;)[B" (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;"))))
              (dex-invoke-virtual out "~ByteArrayOutputStream;" "write" "([BII)V" b 0 (dex-array-length b))))))
      (java-return (dex-invoke-virtual out "~ByteArrayOutputStream;" "toString" "(~Charset;)~String;"
                     (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;")))))
  (:bridge "compareTo" "(~Object;)I" "(~Uri;)I")
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "EMPTY" :self (java-new "~Uri$StringUri;" "(~String;)V" (dex-const-string "")))
    (java-sput "CREATOR" (java-new "~Uri$1;" "()V"))))
(java-class "~Uri$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~Uri;" (in) (:public)
    (let ((s (dex-invoke-virtual in "~Parcel;" "readString" "()~String;")))
      (java-return (if (dex-if-nez s) (dex-invoke-static "~Uri;" "parse" "(~String;)~Uri;" s) 0))))
  (:method "newArray" "(I)[~Uri;" (size) (:public) (java-return (dex-new-array "[~Uri;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~Uri;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~Uri;"))
(java-class "~Uri$StringUri;"
  (:super "~Uri;" :access (:private :static :final) :source t :outer "~Uri;")
  (:field "s" "~String;" (:private :final))
  (:method "<init>" "(~String;)V" (s) (:constructor)
    (dex-invoke-direct this "~Uri;" "<init>" "()V")
    (java-set-field "s" s))
  (:method "schemeEnd" "()I" () (:private)
    (let ((ssi (dex-invoke-virtual (java-field "s") "~String;" "indexOf" "(I)I" 58)))
      (when (dex-if-ltz ssi) (java-return -1))
      (let* ((i 0))
        (java-loop ((dex-if-lt i ssi) (setq i (dex-add-int i 1)))
          (let ((c (dex-invoke-virtual (java-field "s") "~String;" "charAt" "(I)C" i)))
            (when (or (or (dex-if-eq c 47) (dex-if-eq c 63)) (dex-if-eq c 35)) (java-return -1)))))
      (java-return ssi)))
  (:method "fragmentStart" "()I" () (:private)
    (java-return (dex-invoke-virtual (java-field "s") "~String;" "indexOf" "(II)I" 35
                   (dex-invoke-static "~Math;" "max" "(II)I" 0 (java-self "schemeEnd" this)))))
  (:method "getScheme" "()~String;" () (:public)
    (let ((e (java-self "schemeEnd" this)))
      (java-return (if (dex-if-ltz e)
                     0
                     (dex-invoke-virtual (java-field "s") "~String;" "substring" "(II)~String;" 0 e)))))
  (:method "getEncodedSchemeSpecificPart" "()~String;" () (:public)
    (let ((start (dex-add-int (java-self "schemeEnd" this) 1)))
      (let ((f (java-self "fragmentStart" this)))
        (java-return (if (dex-if-ltz f)
                       (dex-invoke-virtual (java-field "s") "~String;" "substring" "(I)~String;" start)
                       (dex-invoke-virtual (java-field "s") "~String;" "substring" "(II)~String;" start f))))))
  (:method "getSchemeSpecificPart" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Uri;" "decode" "(~String;)~String;"
                   (java-self "getEncodedSchemeSpecificPart" this))))
  (:method "isHierarchical" "()Z" () (:public)
    (let ((e (java-self "schemeEnd" this)))
      (when (dex-if-ltz e) (java-return 1))
      (java-return (b2i (and
                          (dex-if-gt (dex-invoke-virtual (java-field "s") "~String;" "length" "()I")
                            (dex-add-int e 1))
                          (dex-if-eq
                            (dex-invoke-virtual (java-field "s") "~String;" "charAt" "(I)C" (dex-add-int e 1))
                            47))))))
  (:method "getEncodedAuthority" "()~String;" () (:public)
    (let ((ssp (java-self "getEncodedSchemeSpecificPart" this)))
      (when (not (dex-if-nez (dex-invoke-virtual ssp "~String;" "startsWith" "(~String;)Z"
                               (dex-const-string "//"))))
        (java-return 0))
      (let ((end 2))
        (java-loop ((and
                      (dex-if-lt end (dex-invoke-virtual ssp "~String;" "length" "()I"))
                      (dex-if-ltz (dex-invoke-virtual (dex-const-string "/?#") "~String;" "indexOf" "(I)I"
                                    (dex-invoke-virtual ssp "~String;" "charAt" "(I)C" end)))))
          (setq end (dex-add-int end 1)))
        (java-return (dex-invoke-virtual ssp "~String;" "substring" "(II)~String;" 2 end)))))
  (:method "getAuthority" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Uri;" "decode" "(~String;)~String;"
                   (java-self "getEncodedAuthority" this))))
  (:method "getEncodedUserInfo" "()~String;" () (:public)
    (let ((a (java-self "getEncodedAuthority" this)))
      (when (dex-if-eqz a) (java-return 0))
      (let ((at (dex-invoke-virtual a "~String;" "lastIndexOf" "(I)I" 64)))
        (java-return (if (dex-if-ltz at) 0 (dex-invoke-virtual a "~String;" "substring" "(II)~String;" 0 at))))))
  (:method "getUserInfo" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Uri;" "decode" "(~String;)~String;"
                   (java-self "getEncodedUserInfo" this))))
  (:method "getHost" "()~String;" () (:public)
    (let ((a (java-self "getEncodedAuthority" this)))
      (when (dex-if-eqz a) (java-return 0))
      (let ((at (dex-invoke-virtual a "~String;" "lastIndexOf" "(I)I" 64)))
        (let ((colon (dex-invoke-virtual a "~String;" "indexOf" "(II)I" 58 (dex-add-int at 1))))
          (java-return (dex-invoke-static "~Uri;" "decode" "(~String;)~String;"
                         (if (dex-if-gez colon)
                           (dex-invoke-virtual a "~String;" "substring" "(II)~String;" (dex-add-int at 1)
                             colon)
                           (dex-invoke-virtual a "~String;" "substring" "(I)~String;" (dex-add-int at 1)))))))))
  (:method "getPort" "()I" () (:public)
    (let ((a (java-self "getEncodedAuthority" this)))
      (when (dex-if-eqz a) (java-return -1))
      (let ((at (dex-invoke-virtual a "~String;" "lastIndexOf" "(I)I" 64)))
        (let ((colon (dex-invoke-virtual a "~String;" "indexOf" "(II)I" 58 (dex-add-int at 1))))
          (dex-try
            (java-return (if (dex-if-gez colon)
                           (dex-invoke-static "~Integer;" "parseInt" "(~String;)I"
                             (dex-invoke-virtual a "~String;" "substring" "(I)~String;" (dex-add-int colon 1)))
                           -1))
            (:catch ("Ljava/lang/NumberFormatException;") e (java-return -1)))))))
  (:method "getEncodedPath" "()~String;" () (:public)
    (when (not (dex-if-nez (java-self "isHierarchical" this))) (java-return 0))
    (let ((ssp (java-self "getEncodedSchemeSpecificPart" this)))
      (let ((start 0))
        (when (dex-if-nez (dex-invoke-virtual ssp "~String;" "startsWith" "(~String;)Z"
                            (dex-const-string "//")))
          (progn
            (setq start 2)
            (java-loop ((and
                          (dex-if-lt start (dex-invoke-virtual ssp "~String;" "length" "()I"))
                          (dex-if-ltz (dex-invoke-virtual (dex-const-string "/?#") "~String;" "indexOf" "(I)I"
                                        (dex-invoke-virtual ssp "~String;" "charAt" "(I)C" start)))))
              (setq start (dex-add-int start 1)))))
        (let ((end (dex-invoke-virtual ssp "~String;" "indexOf" "(II)I" 63 start)))
          (java-return (if (dex-if-ltz end)
                         (dex-invoke-virtual ssp "~String;" "substring" "(I)~String;" start)
                         (dex-invoke-virtual ssp "~String;" "substring" "(II)~String;" start end)))))))
  (:method "getPath" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Uri;" "decode" "(~String;)~String;" (java-self "getEncodedPath" this))))
  (:method "getEncodedQuery" "()~String;" () (:public)
    (when (not (dex-if-nez (java-self "isHierarchical" this))) (java-return 0))
    (let ((ssp (java-self "getEncodedSchemeSpecificPart" this)))
      (let ((q (dex-invoke-virtual ssp "~String;" "indexOf" "(I)I" 63)))
        (java-return (if (dex-if-ltz q)
                       0
                       (dex-invoke-virtual ssp "~String;" "substring" "(I)~String;" (dex-add-int q 1)))))))
  (:method "getQuery" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Uri;" "decode" "(~String;)~String;" (java-self "getEncodedQuery" this))))
  (:method "getEncodedFragment" "()~String;" () (:public)
    (let ((f (java-self "fragmentStart" this)))
      (java-return (if (dex-if-ltz f)
                     0
                     (dex-invoke-virtual (java-field "s") "~String;" "substring" "(I)~String;"
                       (dex-add-int f 1))))))
  (:method "getFragment" "()~String;" () (:public)
    (java-return (dex-invoke-static "~Uri;" "decode" "(~String;)~String;"
                   (java-self "getEncodedFragment" this))))
  (:method "getPathSegments" "()~List;" () (:public)
    (let ((p (java-self "getEncodedPath" this)))
      (when (dex-if-eqz p) (java-return (dex-invoke-static "~Collections;" "emptyList" "()~List;")))
      (let ((out (java-new "~ArrayList;" "()V")))
        (java-for-each (seg "[~String;" (dex-invoke-virtual p "~String;" "split" "(~String;)[~String;"
                                          (dex-const-string "/")))
          (when (not (dex-if-nez (dex-invoke-virtual seg "~String;" "isEmpty" "()Z")))
            (dex-invoke-virtual out "~ArrayList;" "add" "(~Object;)Z"
              (dex-invoke-static "~Uri;" "decode" "(~String;)~String;" seg))))
        (java-return (dex-invoke-static "~Collections;" "unmodifiableList" "(~List;)~List;" out)))))
  (:method "getLastPathSegment" "()~String;" () (:public)
    (let ((seg (java-self "getPathSegments" this)))
      (java-return (if (dex-if-nez (dex-invoke-interface seg "~List;" "isEmpty" "()Z"))
                     0
                     (dex-check-cast "~String;"
                       (dex-invoke-interface seg "~List;" "get" "(I)~Object;"
                         (dex-sub-int (dex-invoke-interface seg "~List;" "size" "()I") 1)))))))
  (:method "buildUpon" "()~Uri$Builder;" () (:public)
    (let ((b (dex-invoke-virtual (java-new "~Uri$Builder;" "()V") "~Uri$Builder;" "scheme"
               "(~String;)~Uri$Builder;" (java-self "getScheme" this))))
      (if (dex-if-nez (java-self "isHierarchical" this))
        (dex-invoke-virtual
          (dex-invoke-virtual
            (dex-invoke-virtual b "~Uri$Builder;" "encodedAuthority" "(~String;)~Uri$Builder;"
              (java-self "getEncodedAuthority" this)) "~Uri$Builder;" "encodedPath" "(~String;)~Uri$Builder;"
            (java-self "getEncodedPath" this)) "~Uri$Builder;" "encodedQuery" "(~String;)~Uri$Builder;"
          (java-self "getEncodedQuery" this))
        (dex-invoke-virtual b "~Uri$Builder;" "encodedOpaquePart" "(~String;)~Uri$Builder;"
          (java-self "getEncodedSchemeSpecificPart" this)))
      (java-return (dex-invoke-virtual b "~Uri$Builder;" "encodedFragment" "(~String;)~Uri$Builder;"
                     (java-self "getEncodedFragment" this)))))
  (:get "toString" "s")
  (:method "compareTo" "(~Object;)I" (a0) (:public :bridge :synthetic)
    (java-return (dex-invoke-super this "~Uri;" "compareTo" "(~Uri;)I" (dex-check-cast "~Uri;" a0)))))
(java-class "~Uri$Builder;"
  (:super "~Object;" :access (:public :static :final) :source t :outer "~Uri;")
  (:fields "~String;" (:private) "scheme" "authority" "path" "query" "fragment" "opaque")
  (:super-init "()V" ())
  (:method "scheme" "(~String;)~Uri$Builder;" (scheme) (:public)
    (java-set-field "scheme" scheme)
    (java-return this))
  (:method "opaquePart" "(~String;)~Uri$Builder;" (opaque-part) (:public)
    (java-set-field "opaque" (dex-invoke-static "~Uri;" "encode" "(~String;~String;)~String;" opaque-part
                               (dex-const-string "/@:?=&")))
    (java-return this))
  (:method "encodedOpaquePart" "(~String;)~Uri$Builder;" (opaque-part) (:public)
    (java-set-field "opaque" opaque-part)
    (java-return this))
  (:method "authority" "(~String;)~Uri$Builder;" (authority) (:public)
    (java-set-field "authority"
      (dex-invoke-static "~Uri;" "encode" "(~String;~String;)~String;" authority (dex-const-string "@:")))
    (java-set-field "opaque" 0)
    (java-return this))
  (:method "encodedAuthority" "(~String;)~Uri$Builder;" (authority) (:public)
    (java-set-field "authority" authority)
    (java-set-field "opaque" 0)
    (java-return this))
  (:method "path" "(~String;)~Uri$Builder;" (path) (:public)
    (java-set-field "path" (dex-invoke-static "~Uri;" "encode" "(~String;~String;)~String;" path
                             (dex-const-string "/")))
    (java-set-field "opaque" 0)
    (java-return this))
  (:method "encodedPath" "(~String;)~Uri$Builder;" (path) (:public)
    (java-set-field "path" path)
    (java-set-field "opaque" 0)
    (java-return this))
  (:method "appendPath" "(~String;)~Uri$Builder;" (new-segment) (:public)
    (java-return (java-self "appendEncodedPath" this
                   (dex-invoke-static "~Uri;" "encode" "(~String;)~String;" new-segment))))
  (:method "appendEncodedPath" "(~String;)~Uri$Builder;" (new-segment) (:public)
    (java-set-field "opaque" 0)
    (if (or
          (dex-if-eqz (java-field "path"))
          (dex-if-nez (dex-invoke-virtual (java-field "path") "~String;" "isEmpty" "()Z")))
      (java-set-field "path" (if (dex-if-nez (dex-invoke-virtual new-segment "~String;" "startsWith"
                                               "(~String;)Z" (dex-const-string "/")))
                               new-segment
                               (java-string "/" ("~String;" new-segment))))
      (java-set-field "path" (if (dex-if-nez (dex-invoke-virtual (java-field "path") "~String;" "endsWith"
                                               "(~String;)Z" (dex-const-string "/")))
                               (java-string ("~String;" (java-field "path"))
                                 ("~String;" (if (dex-if-nez (dex-invoke-virtual new-segment "~String;"
                                                               "startsWith" "(~String;)Z"
                                                               (dex-const-string "/")))
                                               (dex-invoke-virtual new-segment "~String;" "substring"
                                                 "(I)~String;" 1)
                                               new-segment)))
                               (java-string ("~String;" (java-field "path"))
                                 ("~String;" (if (dex-if-nez (dex-invoke-virtual new-segment "~String;"
                                                               "startsWith" "(~String;)Z"
                                                               (dex-const-string "/")))
                                               new-segment
                                               (java-string "/" ("~String;" new-segment))))))))
    (java-return this))
  (:method "query" "(~String;)~Uri$Builder;" (query) (:public)
    (java-set-field "query" (dex-invoke-static "~Uri;" "encode" "(~String;~String;)~String;" query
                              (dex-const-string "=&")))
    (java-return this))
  (:method "encodedQuery" "(~String;)~Uri$Builder;" (query) (:public)
    (java-set-field "query" query)
    (java-return this))
  (:method "fragment" "(~String;)~Uri$Builder;" (fragment) (:public)
    (java-set-field "fragment" (dex-invoke-static "~Uri;" "encode" "(~String;)~String;" fragment))
    (java-return this))
  (:method "encodedFragment" "(~String;)~Uri$Builder;" (fragment) (:public)
    (java-set-field "fragment" fragment)
    (java-return this))
  (:method "appendQueryParameter" "(~String;~String;)~Uri$Builder;" (key value) (:public)
    (let ((p (java-string ("~String;" (dex-invoke-static "~Uri;" "encode" "(~String;)~String;" key)) "="
               ("~String;" (dex-invoke-static "~Uri;" "encode" "(~String;)~String;" value)))))
      (java-set-field "query" (if (or
                                    (dex-if-eqz (java-field "query"))
                                    (dex-if-nez (dex-invoke-virtual (java-field "query") "~String;" "isEmpty"
                                                  "()Z")))
                                p
                                (java-string ("~String;" (java-field "query")) "&" ("~String;" p))))
      (java-return this)))
  (:method "clearQuery" "()~Uri$Builder;" () (:public) (java-set-field "query" 0) (java-return this))
  (:method "build" "()~Uri;" () (:public)
    (let ((b (java-new "~StringBuilder;" "()V")))
      (when (dex-if-nez (java-field "scheme"))
        (dex-invoke-virtual
          (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;" (java-field "scheme"))
          "~StringBuilder;" "append" "(C)~StringBuilder;" 58))
      (if (dex-if-nez (java-field "opaque"))
        (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;" (java-field "opaque"))
        (progn
          (when (dex-if-nez (java-field "authority"))
            (dex-invoke-virtual
              (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;"
                (dex-const-string "//")) "~StringBuilder;" "append" "(~String;)~StringBuilder;"
              (java-field "authority")))
          (when (dex-if-nez (java-field "path"))
            (progn
              (when (and
                      (and
                        (dex-if-nez (java-field "authority"))
                        (not (dex-if-nez (dex-invoke-virtual (java-field "path") "~String;" "isEmpty" "()Z"))))
                      (not (dex-if-nez (dex-invoke-virtual (java-field "path") "~String;" "startsWith"
                                         "(~String;)Z" (dex-const-string "/")))))
                (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 47))
              (dex-invoke-virtual b "~StringBuilder;" "append" "(~String;)~StringBuilder;" (java-field "path"))))
          (when (dex-if-nez (java-field "query"))
            (dex-invoke-virtual (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 63)
              "~StringBuilder;" "append" "(~String;)~StringBuilder;" (java-field "query")))))
      (when (dex-if-nez (java-field "fragment"))
        (dex-invoke-virtual (dex-invoke-virtual b "~StringBuilder;" "append" "(C)~StringBuilder;" 35)
          "~StringBuilder;" "append" "(~String;)~StringBuilder;" (java-field "fragment")))
      (java-return (java-new "~Uri$StringUri;" "(~String;)V"
                     (dex-invoke-virtual b "~StringBuilder;" "toString" "()~String;")))))
  (:method "toString" "()~String;" () (:public)
    (java-return (dex-invoke-virtual (java-self "build" this) "~Uri;" "toString" "()~String;"))))
(java-class "~VpnService;"
  (:super "~Service;" :access (:public) :source t)
  (:field "SERVICE_INTERFACE" "~String;" (:public :static :final) (dex-const-string "android.net.VpnService"))
  (:field "SERVICE_META_DATA_SUPPORTS_ALWAYS_ON" "~String;" (:public :static :final)
    (dex-const-string "android.net.VpnService.SUPPORTS_ALWAYS_ON"))
  (:super-init "()V" ())
  (:method "prepare" "(~Context;)~Intent;" (context) (:public :static) (java-return 0))
  (:method "protect" "(I)Z" (socket) (:public) (java-return 1))
  (:method "protect" "(~Socket;)Z" (socket) (:public) (java-return 1))
  (:method "protect" "(~DatagramSocket;)Z" (socket) (:public) (java-return 1))
  (:method "addAddress" "(~InetAddress;I)Z" (address prefix-length) (:public) (java-return 0))
  (:method "removeAddress" "(~InetAddress;I)Z" (address prefix-length) (:public) (java-return 0))
  (:method "setUnderlyingNetworks" "([~Network;)Z" (networks) (:public) (java-return 1))
  (:method "isAlwaysOn" "()Z" () (:public :final) (java-return 0))
  (:method "isLockdownEnabled" "()Z" () (:public :final) (java-return 0))
  (:method "onBind" "(~Intent;)~IBinder;" (intent) (:public) (java-return 0))
  (:method "onRevoke" "()V" () (:public) (dex-invoke-virtual this :self "stopSelf" "()V")))
(java-class "~VpnService$Builder;"
  (:super "~Object;" :access (:public) :source t :outer "~VpnService;")
  (:field "this$0" "~VpnService;" (:final :synthetic))
  (:field "session" "~String;" (:private))
  (:field "mtu" "I" (:private))
  (:fields "Z" (:private) "blocking" "metered")
  (:fields "~ArrayList;" (:private :final) "addresses" "routes" "dns" "domains" "allowed" "disallowed")
  (:method "<init>" "(~VpnService;)V" (%outer) (:public :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "mtu" 1500)
    (java-set-field "metered" 1)
    (java-set-field "addresses" (java-new "~ArrayList;" "()V"))
    (java-set-field "routes" (java-new "~ArrayList;" "()V"))
    (java-set-field "dns" (java-new "~ArrayList;" "()V"))
    (java-set-field "domains" (java-new "~ArrayList;" "()V"))
    (java-set-field "allowed" (java-new "~ArrayList;" "()V"))
    (java-set-field "disallowed" (java-new "~ArrayList;" "()V")))
  (:method "setSession" "(~String;)~VpnService$Builder;" (session) (:public)
    (java-set-field "session" session)
    (java-return this))
  (:method "setConfigureIntent" "(Landroid/app/PendingIntent;)~VpnService$Builder;" (intent) (:public)
    (java-return this))
  (:method "setMtu" "(I)~VpnService$Builder;" (mtu) (:public)
    (when (dex-if-lez mtu)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "Bad mtu"))))
    (java-set-field "mtu" mtu)
    (java-return this))
  (:method "addAddress" "(~InetAddress;I)~VpnService$Builder;" (address prefix-length) (:public)
    (dex-invoke-virtual (java-field "addresses") "~ArrayList;" "add" "(~Object;)Z"
      (java-string ("~String;" (dex-invoke-virtual address "~InetAddress;" "getHostAddress" "()~String;")) "/"
        ("I" prefix-length)))
    (java-return this))
  (:method "addAddress" "(~String;I)~VpnService$Builder;" (address prefix-length) (:public)
    (dex-invoke-virtual (java-field "addresses") "~ArrayList;" "add" "(~Object;)Z"
      (java-string ("~String;" address) "/" ("I" prefix-length)))
    (java-return this))
  (:method "addRoute" "(~InetAddress;I)~VpnService$Builder;" (address prefix-length) (:public)
    (dex-invoke-virtual (java-field "routes") "~ArrayList;" "add" "(~Object;)Z"
      (java-string ("~String;" (dex-invoke-virtual address "~InetAddress;" "getHostAddress" "()~String;")) "/"
        ("I" prefix-length)))
    (java-return this))
  (:method "addRoute" "(~String;I)~VpnService$Builder;" (address prefix-length) (:public)
    (dex-invoke-virtual (java-field "routes") "~ArrayList;" "add" "(~Object;)Z"
      (java-string ("~String;" address) "/" ("I" prefix-length)))
    (java-return this))
  (:method "addDnsServer" "(~InetAddress;)~VpnService$Builder;" (address) (:public)
    (dex-invoke-virtual (java-field "dns") "~ArrayList;" "add" "(~Object;)Z"
      (dex-invoke-virtual address "~InetAddress;" "getHostAddress" "()~String;"))
    (java-return this))
  (:method "addDnsServer" "(~String;)~VpnService$Builder;" (address) (:public)
    (dex-invoke-virtual (java-field "dns") "~ArrayList;" "add" "(~Object;)Z" address)
    (java-return this))
  (:method "addSearchDomain" "(~String;)~VpnService$Builder;" (domain) (:public)
    (dex-invoke-virtual (java-field "domains") "~ArrayList;" "add" "(~Object;)Z" domain)
    (java-return this))
  (:method "allowFamily" "(I)~VpnService$Builder;" (family) (:public) (java-return this))
  (:method "allowBypass" "()~VpnService$Builder;" () (:public) (java-return this))
  (:method "setBlocking" "(Z)~VpnService$Builder;" (blocking) (:public)
    (java-set-field "blocking" blocking)
    (java-return this))
  (:method "setUnderlyingNetworks" "([~Network;)~VpnService$Builder;" (networks) (:public) (java-return this))
  (:method "setMetered" "(Z)~VpnService$Builder;" (is-metered) (:public)
    (java-set-field "metered" is-metered)
    (java-return this))
  (:method "addAllowedApplication" "(~String;)~VpnService$Builder;" (package-name) (:public)
    (dex-invoke-virtual (java-field "allowed") "~ArrayList;" "add" "(~Object;)Z" package-name)
    (java-return this))
  (:method "addDisallowedApplication" "(~String;)~VpnService$Builder;" (package-name) (:public)
    (dex-invoke-virtual (java-field "disallowed") "~ArrayList;" "add" "(~Object;)Z" package-name)
    (java-return this))
  (:method "establish" "()Landroid/os/ParcelFileDescriptor;" () (:public) (java-return 0)))
(java-class "~HttpResponseCache;"
  (:super "~ResponseCache;" :interfaces ("Ljava/io/Closeable;") :access (:public :final) :source t)
  (:field "directory" "~File;" (:private :final))
  (:field "maxSize" "J" (:private :final))
  (:fields "I" (:private) "requestCount" "networkCount")
  (:method "<init>" "(~File;J)V" (directory max-size) (:private :constructor)
    (dex-invoke-direct this "~ResponseCache;" "<init>" "()V")
    (java-set-field "directory" directory)
    (java-set-field "maxSize" max-size))
  (:method "getInstalled" "()~HttpResponseCache;" () (:public :static)
    :form
    (let ((c 0))
      (block method
        (java-return (if (java-instance c
                           :self (dex-invoke-static "~ResponseCache;" "getDefault" "()~ResponseCache;"))
                       c
                       0)))))
  (:method "install" "(~File;J)~HttpResponseCache;" (directory max-size) (:public :static :synchronized)
    (let ((installed (java-static "getInstalled")))
      (when (and
              (and
                (dex-if-nez installed)
                (dex-if-nez (dex-invoke-virtual (dex-iget-object installed :self "directory" "~File;")
                              "~File;" "equals" "(~Object;)Z" directory)))
              (dex-if-eqz (dex-cmp-long (dex-iget-wide installed :self "maxSize" "J") max-size)))
        (java-return installed))
      (when (and
              (not (dex-if-nez (dex-invoke-virtual directory "~File;" "isDirectory" "()Z")))
              (not (dex-if-nez (dex-invoke-virtual directory "~File;" "mkdirs" "()Z"))))
        (dex-throw (java-new "~IOException;" "(~String;)V"
                     (java-string "cannot create " ("~Object;" directory)))))
      (let ((cache (java-new :self "(~File;J)V" directory max-size)))
        (dex-invoke-static "~ResponseCache;" "setDefault" "(~ResponseCache;)V" cache)
        (java-return cache))))
  (:method "get" "(~URI;~String;~Map;)Ljava/net/CacheResponse;" (uri request-method request-headers)
      (:public :synchronized)
    (java-set-field "requestCount" (dex-add-int (java-field "requestCount") 1))
    (java-set-field "networkCount" (dex-add-int (java-field "networkCount") 1))
    (java-return 0))
  (:method "put" "(~URI;~URLConnection;)Ljava/net/CacheRequest;" (uri url-connection) (:public)
    (java-return 0))
  (:method "size" "()J" () (:public) (java-return (dex-int-to-long 0)))
  (:get "maxSize" "maxSize")
  (:method "flush" "()V" () (:public))
  (:get "getNetworkCount" "networkCount" (:public :synchronized))
  (:method "getHitCount" "()I" () (:public) (java-return 0))
  (:get "getRequestCount" "requestCount" (:public :synchronized))
  (:method "close" "()V" () (:public)
    (when (dex-if-eq (dex-invoke-static "~ResponseCache;" "getDefault" "()~ResponseCache;") this)
      (dex-invoke-static "~ResponseCache;" "setDefault" "(~ResponseCache;)V" 0)))
  (:method "delete" "()V" () (:public) (java-self "close" this)))
(java-class "~SslCertificate;"
  (:super "~Object;" :access (:public) :source t)
  (:fields "~SslCertificate$DName;" (:private :final) "issuedTo" "issuedBy")
  (:fields "~Date;" (:private :final) "notBefore" "notAfter")
  (:field "certificate" "~X509Certificate;" (:private :final))
  (:method "<init>" "(~X509Certificate;)V" (certificate) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "certificate" certificate)
    (java-set-field "issuedTo"
      (java-new "~SslCertificate$DName;" "(~SslCertificate;~String;)V" this
        (dex-invoke-virtual
          (dex-invoke-virtual certificate "~X509Certificate;" "getSubjectX500Principal" "()~X500Principal;")
          "~X500Principal;" "getName" "()~String;")))
    (java-set-field "issuedBy"
      (java-new "~SslCertificate$DName;" "(~SslCertificate;~String;)V" this
        (dex-invoke-virtual
          (dex-invoke-virtual certificate "~X509Certificate;" "getIssuerX500Principal" "()~X500Principal;")
          "~X500Principal;" "getName" "()~String;")))
    (java-set-field "notBefore" (dex-invoke-virtual certificate "~X509Certificate;" "getNotBefore" "()~Date;"))
    (java-set-field "notAfter" (dex-invoke-virtual certificate "~X509Certificate;" "getNotAfter" "()~Date;")))
  (:method "<init>" "(~String;~String;~String;~String;)V"
      (issued-to issued-by valid-not-before valid-not-after) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "certificate" 0)
    (java-set-field "issuedTo"
      (java-new "~SslCertificate$DName;" "(~SslCertificate;~String;)V" this issued-to))
    (java-set-field "issuedBy"
      (java-new "~SslCertificate$DName;" "(~SslCertificate;~String;)V" this issued-by))
    (java-set-field "notBefore" 0)
    (java-set-field "notAfter" 0))
  (:get "getValidNotBeforeDate" "notBefore")
  (:get "getValidNotAfterDate" "notAfter")
  (:get "getIssuedTo" "issuedTo")
  (:get "getIssuedBy" "issuedBy")
  (:get "getX509Certificate" "certificate")
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Issued to: "
                   ("~String;" (dex-invoke-virtual (java-field "issuedTo") "~SslCertificate$DName;" "getDName"
                                 "()~String;"))
                   ("~String;" (dex-const-string (dex-utf16 59 10 73 115 115 117 101 100 32 98 121 58 32)))
                   ("~String;" (dex-invoke-virtual (java-field "issuedBy") "~SslCertificate$DName;" "getDName"
                                 "()~String;")) ("~String;" (dex-const-string (dex-utf16 59 10)))))))
(java-class "~SslCertificate$DName;"
  (:super "~Object;" :access (:public) :source t :outer "~SslCertificate;")
  (:field "this$0" "~SslCertificate;" (:final :synthetic))
  (:fields "~String;" (:private :final) "dn" "cn" "o" "u")
  (:method "<init>" "(~SslCertificate;~String;)V" (%outer d-name) (:public :constructor)
    (java-set-field "this$0" %outer)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "dn" (if (dex-if-nez d-name) d-name (dex-const-string "")))
    (let ((c (dex-const-string "")))
      (let ((org (dex-const-string "")))
        (let ((unit (dex-const-string "")))
          (java-for-each (part "[~String;" (dex-invoke-virtual (java-field "dn") "~String;" "split"
                                             "(~String;)[~String;" (dex-const-string ",")))
            (let ((kv (dex-invoke-virtual (dex-invoke-virtual part "~String;" "trim" "()~String;") "~String;"
                        "split" "(~String;I)[~String;" (dex-const-string "=") 2)))
              (when (dex-if-ne (dex-array-length kv) 2) (return-from continue))
              (block break-3
                (let ((%switch-4 (dex-invoke-virtual
                                   (dex-invoke-virtual (dex-aget-object kv 0) "~String;" "trim" "()~String;")
                                   "~String;" "toUpperCase" "()~String;")))
                  (tagbody
                    (dex-string-switch %switch-4 (("CN") case-5) (("O") case-6) (("OU") case-7)
                      (:default case-8))
                    case-5
                    (setq c (dex-invoke-virtual (dex-aget-object kv 1) "~String;" "trim" "()~String;"))
                    (return-from break-3)
                    case-6
                    (setq org (dex-invoke-virtual (dex-aget-object kv 1) "~String;" "trim" "()~String;"))
                    (return-from break-3)
                    case-7
                    (setq unit (dex-invoke-virtual (dex-aget-object kv 1) "~String;" "trim" "()~String;"))
                    (return-from break-3)
                    case-8
                    (return-from break-3))))))
          (java-set-field "cn" c)
          (java-set-field "o" org)
          (java-set-field "u" unit)))))
  (:get "getDName" "dn")
  (:get "getCName" "cn")
  (:get "getOName" "o")
  (:get "getUName" "u"))
(java-class "~SslError;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("SSL_NOTYETVALID" 0) ("SSL_EXPIRED" 1) ("SSL_IDMISMATCH" 2) ("SSL_UNTRUSTED" 3)
    ("SSL_DATE_INVALID" 4) ("SSL_INVALID" 5))
  (:field "error" "I" (:private :final))
  (:field "url" "~String;" (:private :final))
  (:method "<init>" "(I~X509Certificate;~String;)V" (error certificate url) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "error" error)
    (java-set-field "url" url))
  (:get "getPrimaryError" "error")
  (:get "getUrl" "url")
  (:method "hasError" "(I)Z" (error) (:public) (java-return (b2i (dex-if-eq (java-field "error") error)))))
(java-class "Landroid/net/http/X509TrustManagerExtensions;"
  (:super "~Object;" :access (:public) :source t)
  (:field "tm" "~X509TrustManager;" (:private :final))
  (:method "<init>" "(~X509TrustManager;)V" (tm) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (when (dex-if-eqz tm)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "tm cannot be null"))))
    (java-set-field "tm" tm))
  (:method "checkServerTrusted" "([~X509Certificate;~String;~String;)~List;" (chain auth-type host) (:public)
    (dex-invoke-interface (java-field "tm") "~X509TrustManager;" "checkServerTrusted"
      "([~X509Certificate;~String;)V" chain auth-type)
    (java-return (dex-invoke-static "~Arrays;" "asList" "([~Object;)~List;" chain)))
  (:method "isUserAddedCertificate" "(~X509Certificate;)Z" (cert) (:public) (java-return 0))
  (:method "isSameTrustConfiguration" "(~String;~String;)Z" (hostname1 hostname2) (:public) (java-return 1)))
(java-class "~NsdManager;"
  (:super "~Object;" :access (:public :final) :source t)
  (:consts ("PROTOCOL_DNS_SD" 1) ("FAILURE_INTERNAL_ERROR" 0) ("FAILURE_ALREADY_ACTIVE" 3)
    ("FAILURE_MAX_LIMIT" 4) ("FAILURE_OPERATION_NOT_RUNNING" 5) ("FAILURE_BAD_PARAMETERS" 6))
  (:field "ACTION_NSD_STATE_CHANGED" "~String;" (:public :static :final)
    (dex-const-string "android.net.nsd.STATE_CHANGED"))
  (:field "EXTRA_NSD_STATE" "~String;" (:public :static :final) (dex-const-string "nsd_state"))
  (:consts ("NSD_STATE_DISABLED" 1) ("NSD_STATE_ENABLED" 2))
  (:field "handler" "~Handler;" (:private :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "handler"
      (java-new "~Handler;" "(~Looper;)V" (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))))
  (:method "registerService" "(~NsdServiceInfo;I~NsdManager$RegistrationListener;)V"
      (service-info protocol-type listener) (:public)
    (when (or
            (dex-if-eqz (dex-invoke-virtual service-info "~NsdServiceInfo;" "getServiceName" "()~String;"))
            (dex-if-nez (dex-invoke-virtual
                          (dex-invoke-virtual service-info "~NsdServiceInfo;" "getServiceName" "()~String;")
                          "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Service name cannot be empty"))))
    (when (or
            (dex-if-eqz (dex-invoke-virtual service-info "~NsdServiceInfo;" "getServiceType" "()~String;"))
            (dex-if-nez (dex-invoke-virtual
                          (dex-invoke-virtual service-info "~NsdServiceInfo;" "getServiceType" "()~String;")
                          "~String;" "isEmpty" "()Z")))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Service type cannot be empty"))))
    (when (dex-if-lez (dex-invoke-virtual service-info "~NsdServiceInfo;" "getPort" "()I"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V" (dex-const-string "Invalid port number"))))
    (when (dex-if-ne protocol-type (java-sget "PROTOCOL_DNS_SD"))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Unsupported protocol"))))
    (when (dex-if-eqz listener)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "listener cannot be null"))))
    (dex-invoke-virtual (java-field "handler") "~Handler;" "post" "(~Runnable;)Z"
      (dex-invoke-custom "~Runnable;" "run" "()V"
        (:invoke-static :self "lambda$registerService$0"
          "(~NsdManager$RegistrationListener;~NsdServiceInfo;)V") listener service-info)))
  (:method "unregisterService" "(~NsdManager$RegistrationListener;)V" (listener) (:public)
    (when (dex-if-eqz listener)
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "listener cannot be null"))))
    (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                 (dex-const-string "listener not registered"))))
  (:method "lambda$registerService$0" "(~NsdManager$RegistrationListener;~NsdServiceInfo;)V"
      (listener service-info) (:private :static :synthetic)
    (dex-invoke-interface listener "~NsdManager$RegistrationListener;" "onRegistrationFailed"
      "(~NsdServiceInfo;I)V" service-info (java-sget "FAILURE_INTERNAL_ERROR"))))
(java-class "~NsdManager$RegistrationListener;"
  (:super "~Object;" :access (:public :static :abstract :interface) :source t :outer "~NsdManager;")
  (:method "onRegistrationFailed" "(~NsdServiceInfo;I)V" (service-info error-code) (:public :abstract))
  (:method "onUnregistrationFailed" "(~NsdServiceInfo;I)V" (service-info error-code) (:public :abstract))
  (:method "onServiceRegistered" "(~NsdServiceInfo;)V" (service-info) (:public :abstract))
  (:method "onServiceUnregistered" "(~NsdServiceInfo;)V" (service-info) (:public :abstract)))
(java-class "~NsdServiceInfo;"
  (:super "~Object;" :interfaces ("~Parcelable;") :access (:public :final) :source t)
  (:fields "~String;" (:private) "serviceName" "serviceType")
  (:field "host" "~InetAddress;" (:private))
  (:field "port" "I" (:private))
  (:field "attributes" "~HashMap;" (:private :final))
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "()V" () (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "attributes" (java-new "~HashMap;" "()V")))
  (:get "getServiceName" "serviceName")
  (:set "setServiceName" "serviceName" s)
  (:get "getServiceType" "serviceType")
  (:set "setServiceType" "serviceType" s)
  (:get "getHost" "host")
  (:set "setHost" "host" s)
  (:get "getPort" "port")
  (:set "setPort" "port" p)
  (:method "setAttribute" "(~String;~String;)V" (key value) (:public)
    (when (or
            (or (dex-if-eqz key) (dex-if-nez (dex-invoke-virtual key "~String;" "isEmpty" "()Z")))
            (dex-if-nez (dex-invoke-virtual key "~String;" "contains" "(Ljava/lang/CharSequence;)Z"
                          (dex-const-string "="))))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (java-string "Invalid attribute key " ("~String;" key)))))
    (dex-check-cast "[B" (dex-invoke-virtual (java-field "attributes") "~HashMap;" "put"
                           "(~Object;~Object;)~Object;" key
                           (if (dex-if-nez value)
                             (dex-invoke-virtual value "~String;" "getBytes" "(~Charset;)[B"
                               (dex-sget-object "~StandardCharsets;" "UTF_8" "~Charset;"))
                             0))))
  (:method "removeAttribute" "(~String;)V" (key) (:public)
    (dex-check-cast "[B" (dex-invoke-virtual (java-field "attributes") "~HashMap;" "remove"
                           "(~Object;)~Object;" key)))
  (:method "getAttributes" "()~Map;" () (:public)
    (java-return (dex-invoke-static "~Collections;" "unmodifiableMap" "(~Map;)~Map;" (java-field "attributes"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "name: " ("~String;" (java-field "serviceName")) ", type: "
                   ("~String;" (java-field "serviceType")) ", host: " ("~Object;" (java-field "host"))
                   ", port: " ("I" (java-field "port")))))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeValue" "(~Object;)V" this))
  (:method "<clinit>" "()V" () (:static :constructor)
    (java-sput "CREATOR" (java-new "~NsdServiceInfo$1;" "()V"))))
(java-class "~NsdServiceInfo$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~NsdServiceInfo;" (in) (:public)
    (java-return (dex-check-cast "~NsdServiceInfo;"
                   (dex-invoke-virtual in "~Parcel;" "readValue" "(~ClassLoader;)~Object;" 0))))
  (:method "newArray" "(I)[~NsdServiceInfo;" (size) (:public)
    (java-return (dex-new-array "[~NsdServiceInfo;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~NsdServiceInfo;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~NsdServiceInfo;"))
(java-class "~SSLSockets;"
  (:super "~Object;" :access (:public) :source t)
  (:super-init "()V" () (:private :constructor))
  (:method "isSupportedSocket" "(~SSLSocket;)Z" (socket) (:public :static)
    (java-return (b2i (dex-if-nez socket))))
  (:method "setUseSessionTickets" "(~SSLSocket;Z)V" (socket use-session-tickets) (:public :static)
    (when (not (dex-if-nez (java-static "isSupportedSocket" socket)))
      (dex-throw (java-new "~IllegalArgumentException;" "(~String;)V"
                   (dex-const-string "Socket is not a supported socket."))))))
(java-class "~WifiInfo;"
  (:super "~Object;" :interfaces ("~TransportInfo;" "~Parcelable;") :access (:public) :source t)
  (:field "LINK_SPEED_UNITS" "~String;" (:public :static :final) (dex-const-string "Mbps"))
  (:field "FREQUENCY_UNITS" "~String;" (:public :static :final) (dex-const-string "MHz"))
  (:const "LINK_SPEED_UNKNOWN" -1)
  (:field "INVALID_RSSI" "I" (:static :final) -127)
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:super-init "()V" () (:constructor))
  (:method "getSSID" "()~String;" () (:public) (java-return (dex-const-string "<unknown ssid>")))
  (:method "getBSSID" "()~String;" () (:public) (java-return 0))
  (:method "getRssi" "()I" () (:public) (java-return (java-sget "INVALID_RSSI")))
  (:method "getLinkSpeed" "()I" () (:public) (java-return (java-sget "LINK_SPEED_UNKNOWN")))
  (:method "getFrequency" "()I" () (:public) (java-return -1))
  (:method "getMacAddress" "()~String;" () (:public) (java-return (dex-const-string "02:00:00:00:00:00")))
  (:method "getIpAddress" "()I" () (:public) (java-return 0))
  (:method "getNetworkId" "()I" () (:public) (java-return -1))
  (:method "getHiddenSSID" "()Z" () (:public) (java-return 0))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "CREATOR" (java-new "~WifiInfo$1;" "()V"))))
(java-class "~WifiInfo$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~WifiInfo;" (in) (:public)
    (java-return (java-new "~WifiInfo;" "()V")))
  (:method "newArray" "(I)[~WifiInfo;" (size) (:public) (java-return (dex-new-array "[~WifiInfo;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~WifiInfo;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~WifiInfo;"))
(java-class "~WifiManager;"
  (:super "~Object;" :access (:public) :source t)
  (:consts ("WIFI_STATE_DISABLING" 0) ("WIFI_STATE_DISABLED" 1) ("WIFI_STATE_ENABLING" 2)
    ("WIFI_STATE_ENABLED" 3) ("WIFI_STATE_UNKNOWN" 4))
  (:field "WIFI_STATE_CHANGED_ACTION" "~String;" (:public :static :final)
    (dex-const-string "android.net.wifi.WIFI_STATE_CHANGED"))
  (:field "NETWORK_STATE_CHANGED_ACTION" "~String;" (:public :static :final)
    (dex-const-string "android.net.wifi.STATE_CHANGE"))
  (:field "RSSI_CHANGED_ACTION" "~String;" (:public :static :final)
    (dex-const-string "android.net.wifi.RSSI_CHANGED"))
  (:field "SCAN_RESULTS_AVAILABLE_ACTION" "~String;" (:public :static :final)
    (dex-const-string "android.net.wifi.SCAN_RESULTS"))
  (:field "EXTRA_WIFI_STATE" "~String;" (:public :static :final) (dex-const-string "wifi_state"))
  (:super-init "()V" ())
  (:method "isWifiEnabled" "()Z" () (:public) (java-return 0))
  (:method "getWifiState" "()I" () (:public) (java-return (java-sget "WIFI_STATE_DISABLED")))
  (:method "setWifiEnabled" "(Z)Z" (enabled) (:public) (java-return 0))
  (:method "getConnectionInfo" "()~WifiInfo;" () (:public) (java-return (java-new "~WifiInfo;" "()V")))
  (:method "startScan" "()Z" () (:public) (java-return 0))
  (:method "is5GHzBandSupported" "()Z" () (:public) (java-return 0))
  (:method "calculateSignalLevel" "(II)I" (rssi num-levels) (:public :static)
    (when (dex-if-le rssi -100) (java-return 0))
    (when (dex-if-ge rssi -55) (java-return (dex-sub-int num-levels 1)))
    (java-return (dex-float-to-int (dex-div-float
                                     (dex-mul-float (dex-int-to-float (dex-add-int rssi 100))
                                       (dex-int-to-float (dex-sub-int num-levels 1))) (dex-int-to-float 45))))))
(java-class "~WifiP2pManager;"
  (:super "~Object;" :access (:public) :source t)
  (:field "WIFI_P2P_STATE_CHANGED_ACTION" "~String;" (:public :static :final)
    (dex-const-string "android.net.wifi.p2p.STATE_CHANGED"))
  (:field "EXTRA_WIFI_STATE" "~String;" (:public :static :final) (dex-const-string "wifi_p2p_state"))
  (:consts ("WIFI_P2P_STATE_DISABLED" 1) ("WIFI_P2P_STATE_ENABLED" 2) ("ERROR" 0) ("P2P_UNSUPPORTED" 1)
    ("BUSY" 2))
  (:super-init "()V" ()))
