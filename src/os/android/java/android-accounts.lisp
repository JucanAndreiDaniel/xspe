;;;; android-accounts.lisp - Java classes of android-accounts, their methods' bodies in DEX constructs (tools/dexpar).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From ScarletNX's src/android/framework, commit 0f2475458 [SCARLETNX-ANDROID] [DEXFMT] [DEX039].
;;;; dex-* names the Dalvik instruction an operation is, java-* a shape of src/os/android/defjava.lisp.

(in-package :os.android)

(java-imports
  ("android/accounts/" "Account" "Account$1" "AccountManager" "AccountManager$Done" "AccountManagerCallback"
    "AccountManagerFuture")
  ("android/content/" "Context")
  ("android/os/" "Handler" "Looper" "Parcel" "Parcelable$Creator")
  ("android/util/" "AndroidException")
  ("java/lang/" "Exception" "Object" "Runnable" "String" "Throwable")
  ("java/util/concurrent/" "TimeUnit"))
(java-class "~Account;"
  (:super "~Object;" :interfaces ("Landroid/os/Parcelable;") :access (:public) :source t)
  (:fields "~String;" (:public :final) "name" "type")
  (:field "CREATOR" "~Parcelable$Creator;" (:public :static :final))
  (:method "<init>" "(~String;~String;)V" (name type) (:public :constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "name" name)
    (java-set-field "type" type))
  (:method "<init>" "(~Parcel;)V" (in) (:public :constructor)
    (dex-invoke-direct this :self "<init>" "(~String;~String;)V"
      (dex-invoke-virtual in "~Parcel;" "readString" "()~String;")
      (dex-invoke-virtual in "~Parcel;" "readString" "()~String;")))
  (:method "equals" "(~Object;)Z" (o) (:public)
    :form
    (let ((a 0))
      (block method
        (java-return (b2i (and
                            (and
                              (java-instance a :self o)
                              (dex-if-nez (dex-invoke-virtual (java-field "name") "~String;" "equals"
                                            "(~Object;)Z" (dex-iget-object a :self "name" "~String;"))))
                            (dex-if-nez (dex-invoke-virtual (java-field "type") "~String;" "equals"
                                          "(~Object;)Z" (dex-iget-object a :self "type" "~String;")))))))))
  (:method "hashCode" "()I" () (:public)
    (java-return (dex-add-int
                   (dex-mul-int 31 (dex-invoke-virtual (java-field "name") "~String;" "hashCode" "()I"))
                   (dex-invoke-virtual (java-field "type") "~String;" "hashCode" "()I"))))
  (:method "toString" "()~String;" () (:public)
    (java-return (java-string "Account {name=" ("~String;" (java-field "name")) ", type="
                   ("~String;" (java-field "type")) "}")))
  (:method "describeContents" "()I" () (:public) (java-return 0))
  (:method "writeToParcel" "(~Parcel;I)V" (dest flags) (:public)
    (dex-invoke-virtual dest "~Parcel;" "writeString" "(~String;)V" (java-field "name"))
    (dex-invoke-virtual dest "~Parcel;" "writeString" "(~String;)V" (java-field "type")))
  (:method "<clinit>" "()V" () (:static :constructor) (java-sput "CREATOR" (java-new "~Account$1;" "()V"))))
(java-class "~Account$1;"
  (:super "~Object;" :interfaces ("~Parcelable$Creator;") :source t)
  (:super-init "()V" () (:constructor))
  (:method "createFromParcel" "(~Parcel;)~Account;" (in) (:public)
    (java-return (java-new "~Account;" "(~Parcel;)V" in)))
  (:method "newArray" "(I)[~Account;" (size) (:public) (java-return (dex-new-array "[~Account;" size)))
  (:bridge "createFromParcel" "(~Parcel;)~Object;" "(~Parcel;)~Account;")
  (:bridge "newArray" "(I)[~Object;" "(I)[~Account;"))
(java-class "~AccountManager;"
  (:super "~Object;" :access (:public) :source t)
  (:field "KEY_ACCOUNT_NAME" "~String;" (:public :static :final) (dex-const-string "authAccount"))
  (:field "KEY_ACCOUNT_TYPE" "~String;" (:public :static :final) (dex-const-string "accountType"))
  (:field "KEY_AUTHTOKEN" "~String;" (:public :static :final) (dex-const-string "authtoken"))
  (:field "KEY_INTENT" "~String;" (:public :static :final) (dex-const-string "intent"))
  (:field "KEY_ERROR_CODE" "~String;" (:public :static :final) (dex-const-string "errorCode"))
  (:field "KEY_ERROR_MESSAGE" "~String;" (:public :static :final) (dex-const-string "errorMessage"))
  (:field "INSTANCE" "~AccountManager;" (:private :static :final))
  (:super-init "()V" () (:private :constructor))
  (:method "get" "(~Context;)~AccountManager;" (context) (:public :static)
    (java-return (dex-sget-object :self "INSTANCE" :self)))
  (:method "getAccounts" "()[~Account;" () (:public) (java-return (dex-new-array "[~Account;" 0)))
  (:method "getAccountsByType" "(~String;)[~Account;" (type) (:public)
    (java-return (dex-new-array "[~Account;" 0)))
  (:method "getAccountsByTypeAndFeatures"
      "(~String;[~String;~AccountManagerCallback;~Handler;)~AccountManagerFuture;"
      (type features callback handler) (:public)
    (let ((future (java-new "~AccountManager$Done;" "(~Object;)V" (dex-new-array "[~Account;" 0))))
      (when (dex-if-nez callback)
        (dex-invoke-virtual
          (java-new "~Handler;" "(~Looper;)V"
            (if (dex-if-nez handler)
              (dex-invoke-virtual handler "~Handler;" "getLooper" "()~Looper;")
              (dex-invoke-static "~Looper;" "getMainLooper" "()~Looper;"))) "~Handler;" "post" "(~Runnable;)Z"
          (dex-invoke-custom "~Runnable;" "run" "()V"
            (:invoke-static :self "lambda$getAccountsByTypeAndFeatures$0"
              "(~AccountManagerCallback;~AccountManagerFuture;)V") callback future)))
      (java-return future)))
  (:method "invalidateAuthToken" "(~String;~String;)V" (account-type auth-token) (:public))
  (:method "<clinit>" "()V" () (:static :constructor)
    (dex-sput-object :self "INSTANCE" :self (java-new :self "()V")))
  (:method "lambda$getAccountsByTypeAndFeatures$0" "(~AccountManagerCallback;~AccountManagerFuture;)V"
      (callback future) (:private :static :synthetic)
    (dex-invoke-interface callback "~AccountManagerCallback;" "run" "(~AccountManagerFuture;)V" future)))
(java-class "~AccountManager$Done;"
  (:super "~Object;" :interfaces ("~AccountManagerFuture;") :access (:private :static :final) :source t
    :outer "~AccountManager;")
  (:field "result" "~Object;" (:private :final))
  (:method "<init>" "(~Object;)V" (result) (:constructor)
    (dex-invoke-direct this "~Object;" "<init>" "()V")
    (java-set-field "result" result))
  (:method "cancel" "(Z)Z" (may-interrupt-if-running) (:public) (java-return 0))
  (:method "isCancelled" "()Z" () (:public) (java-return 0))
  (:method "isDone" "()Z" () (:public) (java-return 1))
  (:get "getResult" "result")
  (:method "getResult" "(J~TimeUnit;)~Object;" (timeout unit) (:public) (java-return (java-field "result"))))
(java-class "~AccountManagerCallback;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "run" "(~AccountManagerFuture;)V" (future) (:public :abstract)))
(java-class "~AccountManagerFuture;"
  (:super "~Object;" :access (:public :abstract :interface) :source t)
  (:method "cancel" "(Z)Z" (may-interrupt-if-running) (:public :abstract))
  (:method "isCancelled" "()Z" () (:public :abstract))
  (:method "isDone" "()Z" () (:public :abstract))
  (:method "getResult" "()~Object;" () (:public :abstract))
  (:method "getResult" "(J~TimeUnit;)~Object;" (timeout unit) (:public :abstract)))
(java-class "Landroid/accounts/AuthenticatorException;"
  (:super "~AndroidException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (message))
  (:method "<init>" "(~String;~Throwable;)V" (message cause) (:public :constructor)
    (dex-invoke-direct this "~AndroidException;" "<init>" "(~String;)V" message)
    (dex-invoke-virtual this :self "initCause" "(~Throwable;)~Throwable;" cause))
  (:method "<init>" "(~Exception;)V" (cause) (:public :constructor)
    (dex-invoke-direct this "~AndroidException;" "<init>" "(~String;)V"
      (if (dex-if-nez cause) (dex-invoke-virtual cause "~Exception;" "toString" "()~String;") 0))
    (dex-invoke-virtual this :self "initCause" "(~Throwable;)~Throwable;" cause)))
(java-class "Landroid/accounts/OperationCanceledException;"
  (:super "~AndroidException;" :access (:public) :source t)
  (:super-init "()V" ())
  (:super-init "(~String;)V" (message))
  (:method "<init>" "(~String;~Throwable;)V" (message cause) (:public :constructor)
    (dex-invoke-direct this "~AndroidException;" "<init>" "(~String;)V" message)
    (dex-invoke-virtual this :self "initCause" "(~Throwable;)~Throwable;" cause))
  (:method "<init>" "(~Exception;)V" (cause) (:public :constructor)
    (dex-invoke-direct this "~AndroidException;" "<init>" "(~String;)V"
      (if (dex-if-nez cause) (dex-invoke-virtual cause "~Exception;" "toString" "()~String;") 0))
    (dex-invoke-virtual this :self "initCause" "(~Throwable;)~Throwable;" cause)))
