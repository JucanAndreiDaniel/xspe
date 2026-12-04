;;;; acc.lisp - acc:u0, acc:u1 and acc:su: the console's one user, its profile, a network service account with no server.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/services/acc.c and
;;;; src/common/utilities/users.c ([SCARLETNX]), which are ported from Eden
;;;; (src/core/hle/service/acc/acc.cpp, errors.h):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2018 yuzu Emulator Project (GPL-2.0-or-later)
;;;;
;;;; The interfaces are acc.swipc's (a copy of ScarletNX's, here;
;;;; src/sys/horizon/ipc/gen/ifaces.lisp).
;;;;
;;;;   * One user: ScarletNX's first, uid 0123456789ABCDEF FEDCBA9876543210
;;;;     (its two halves, little-endian, as the program keeps them),
;;;;     nickname "Player", its profile last changed 2019-01-01. It is open
;;;;     since the launch: the open users, the last opened, the qualified
;;;;     users, and TrySelectUserWithoutInteraction's choice (one user, so
;;;;     no selector). A list is the users, then zeros to the buffer's end.
;;;;   * GetProfile and GetBaasAccountManager*: InvalidUserId for a uid no
;;;;     user has. The profile's user data (icon, colours) is zeros, the
;;;;     default. The user has no picture: GetImageSize answers 0 and
;;;;     LoadImage writes nothing, as ScarletNX when it cannot draw its own
;;;;     (said once); its picture is a JPEG the kit does not encode.
;;;;   * The network service account: an id made from the uid as Eden makes
;;;;     it (the first half xor the second turned left by one bit), no id
;;;;     token (LoadIdTokenCache, 19.0.0+, 0x100 zeros at most; the
;;;;     deprecated one, nothing), each operation done at once and succeeded
;;;;     (an IAsyncContext whose event is signaled), no license, no online
;;;;     account (the system's pages that read one: UnderMaintenance).
;;;;   * ListOpenContextStoredUsers: none until StoreOpenContext.
;;;;   * IsUserAccountSwitchLocked: 0. ScarletNX reads it from the game's
;;;;     control.nacp, which the kit does not read yet.
;;;;   * StoreSaveDataThumbnail: checked (a uid, 256x144 RGBA) and not kept.
;;;;
;;;; Not ported: acc:su's registration, deletion, order and profile editor
;;;; (200 to 205), which write ScarletNX's users.ini: answered with success
;;;; and zeros, counted and said once (*IPC-TODO*).
;;;;
;;;; Results: Switchbrew "Error codes", module 124.

(in-package :sys.horizon.service)

(defconstant rc-acc-invalid-user-id #x287C)        ; 124-20 InvalidUserId
(defconstant rc-acc-invalid-array-length #x407C)   ; 124-32 InvalidArrayLength
(defconstant rc-acc-under-maintenance #x28F07C)    ; 124-5249 UnderMaintenance

(defconstant +acc-uid0+ #x0123456789ABCDEF)
(defconstant +acc-uid1+ #xFEDCBA9876543210)
(defconstant +acc-nickname+ #x726579616C50)        ; "Player"
(defconstant +acc-last-edit+ 1546300800)            ; 2019-01-01 00:00:00 UTC
(defconstant +acc-thumbnail-size+ #x24000)          ; a save's thumbnail: 256x144 RGBA
(defconstant +acc-empty-token+ #x100)

(declaim (type (unsigned-byte 8) *acc-context-stored* *acc-said*))
(defparameter *acc-context-stored* 0)
(defparameter *acc-said* 0)                         ; bit 0: no picture said

;; acc's part of SERVICES-RESET (hooks.lisp)
(defun acc-reset ()
  (setq *acc-context-stored* 0 *acc-said* 0)
  nil)

(defun acc-user-at-p (a)
  "the uid at guest address A is the user's"
  (declare (type (unsigned-byte 64) a))
  (and (= (wr64 a) +acc-uid0+) (= (wr64 (+ a 8)) +acc-uid1+)))

(defun acc-list (buf size n)
  "the user N times (0 or 1) into the list at BUF of SIZE bytes, then zeros"
  (declare (type (unsigned-byte 64) buf size) (type (unsigned-byte 32) n))
  (dotimes (i size) (ww8 (+ buf i) 0))
  (when (and (= n 1) (>= size 16))
    (ww64 buf +acc-uid0+)
    (ww64 (+ buf 8) +acc-uid1+))
  nil)

(defun acc-put-uid (off)
  (declare (type (unsigned-byte 32) off))
  (out-put off 8 +acc-uid0+)
  (out-put (+ off 8) 8 +acc-uid1+)
  nil)

(defun acc-put-base (off)
  "the ProfileBase (0x38 bytes) at offset OFF of the reply's data"
  (declare (type (unsigned-byte 32) off))
  (acc-put-uid off)
  (out-put (+ off 16) 8 +acc-last-edit+)
  (out-put (+ off 24) 8 +acc-nickname+)
  (dotimes (i 3) (out-put (+ off 32 (* 8 i)) 8 0))
  nil)

(defun acc-account-id ()
  (logxor +acc-uid0+ (logior (ldb (byte 64 0) (ash +acc-uid1+ 1)) (ash +acc-uid1+ -63))))

;; an object of IFACE out into VAR, for the user at UID -> the result
(defmacro acc-give (var uid iface)
  (let ((o (gensym "OBJ")))
    `(if (not (acc-user-at-p ,uid))
         rc-acc-invalid-user-id
         (let ((,o (obj-new (iface-of ,iface) (aref *obj-name* self))))
           (declare (type (unsigned-byte 32) ,o))
           (if (= ,o obj-max) rc-out-of-handles (progn (setq ,var (+ ,o 1)) rc-ok))))))

(defmacro acc-async (var)
  (let ((o (gensym "OBJ")))
    `(let ((,o (obj-new (iface-of "nn::account::detail::IAsyncContext") (aref *obj-name* self))))
       (declare (type (unsigned-byte 32) ,o))
       (if (= ,o obj-max) rc-out-of-handles (progn (setq ,var (+ ,o 1)) rc-ok)))))

;; the token: none here. LoadIdTokenCache answers zeros, as far as the buffer takes up to 0x100; the
;; deprecated one writes nothing and answers 0 (ScarletNX's acc_load_token: a game tells the two apart)
(defun acc-token (buf bsize pad)
  (declare (type (unsigned-byte 64) buf bsize) (type (unsigned-byte 8) pad))
  (let ((n (if (= pad 1) (min bsize +acc-empty-token+) 0)))
    (declare (type (unsigned-byte 64) n))
    (dotimes (i n) (ww8 (+ buf i) 0))
    n))

;; the commands acc:u0, acc:u1 and acc:su share (0 to 60, 140 or 141), for DEFSERVICE PREFIX of IFACE
(defmacro acc-users-service (prefix iface qualified &rest more)
  `(defservice ,prefix ,iface
     (get-user-count (setq count 1) rc-ok)
     (get-user-existence (setq exists (if (acc-user-at-p uid) 1 0)) rc-ok)
     (list-all-users (acc-list users users-size 1) rc-ok)
     (list-open-users (acc-list users users-size 1) rc-ok)
     (get-last-opened-user (acc-put-uid uid) rc-ok)
     (get-profile (acc-give profile uid "nn::account::profile::IProfile"))
     (is-user-registration-request-permitted (setq permitted 1) rc-ok)
     (try-select-user-without-interaction-deprecated (acc-put-uid uid) rc-ok)
     (try-select-user-without-interaction (acc-put-uid uid) rc-ok)
     (list-open-context-stored-users-old (acc-list users users-size *acc-context-stored*) rc-ok)
     (,qualified (acc-list users users-size 1) rc-ok)
     ,@more))

(defun acc-thumbnail (uid size)
  (declare (type (unsigned-byte 64) uid size))
  (cond ((and (= (wr64 uid) 0) (= (wr64 (+ uid 8)) 0)) rc-acc-invalid-user-id)
        ((/= size +acc-thumbnail-size+) rc-acc-invalid-array-length)
        (t rc-ok)))

(acc-users-service accapp "nn::account::IAccountServiceForApplication" list-qualified-users
  (get-baas-account-manager-for-application (acc-give manager uid "nn::account::baas::IManagerForApplication"))
  (load-open-context (acc-give manager uid "nn::account::baas::IManagerForApplication"))
  (list-open-context-stored-users (acc-list users users-size *acc-context-stored*) rc-ok)
  (is-user-account-switch-locked (setq locked 0) rc-ok)
  (store-save-data-thumbnail (acc-thumbnail uid image-size)))

(acc-users-service accsys "nn::account::IAccountServiceForSystemService" list-qualified-users
  (get-baas-account-manager-for-system-service
   (acc-give manager uid "nn::account::baas::IManagerForSystemService"))
  (store-save-data-thumbnail (acc-thumbnail uid image-size))
  (get-pin-code-length (setq length 0) rc-ok))

(acc-users-service accadm "nn::account::IAccountServiceForAdministrator" list-qualified-users
  (get-baas-account-manager-for-system-service
   (acc-give manager uid "nn::account::baas::IManagerForSystemService"))
  (get-baas-account-administrator (acc-give administrator uid "nn::account::baas::IAdministrator"))
  (store-save-data-thumbnail (acc-thumbnail uid image-size))
  (get-pin-code-length (setq length 0) rc-ok))

(defun acc-no-picture ()
  (when (= (logand *acc-said* 1) 0)
    (setq *acc-said* (logior *acc-said* 1))
    (ipc-say 1 "acc: the user has no picture (no JPEG here): games get none"))
  0)

(defservice accprof "nn::account::profile::IProfile"
  (get (dotimes (i (min user-data-size #x80)) (ww8 (+ user-data i) 0)) (acc-put-base base) rc-ok)
  (get-base (acc-put-base base) rc-ok)
  (get-image-size (setq size (acc-no-picture)) rc-ok)
  (load-image (setq size (acc-no-picture)) rc-ok))

;; the network service account, for the application and for the system
(defservice accmgr "nn::account::baas::IManagerForApplication"
  (get-account-id (setq id (acc-account-id)) rc-ok)
  (ensure-id-token-cache-async (acc-async context))
  (load-id-token-cache-deprecated (setq size (acc-token token token-size 0)) rc-ok)
  (load-id-token-cache (setq size (acc-token token token-size 1)) rc-ok)
  ;; the online account's cached user resource: none of it is known, zeros; its id the account's
  (get-nintendo-account-user-resource-cache-for-application
   (dotimes (i base-size) (ww8 (+ base i) 0))
   (dotimes (i extra-size) (ww8 (+ extra i) 0))
   (setq id (acc-account-id))
   rc-ok)
  ;; what a program does before ExecuteProgram: the open user kept for the next one
  (store-open-context (setq *acc-context-stored* 1) rc-ok))

(defservice accsmgr "nn::account::baas::IManagerForSystemService"
  (get-account-id (setq id (acc-account-id)) rc-ok)
  (ensure-id-token-cache-async (acc-async context))
  (load-id-token-cache-deprecated (setq size (acc-token token token-size 0)) rc-ok)
  (load-id-token-cache (setq size (acc-token token token-size 1)) rc-ok)
  (refresh-network-service-license-cache-async (acc-async context))
  (get-network-service-license-cache-ex (setq license 0 expiration 0) rc-ok))

(defservice accadmin "nn::account::baas::IAdministrator"
  (refresh-network-service-license-cache-async (acc-async context))
  (get-network-service-license-cache-ex (setq license 0 expiration 0) rc-ok)
  (is-linked-with-nintendo-account (setq linked 0) rc-ok))

(defservice accasync "nn::account::detail::IAsyncContext"
  (get-system-event (setq event (event-give 1)) (if (= event 0) rc-out-of-handles rc-ok))
  (has-done (setq done 1) rc-ok)
  (get-result rc-ok))

;; the online account's caches (IManagerForSystemService 130 and 133) and page (IAdministrator 290): no online
;; account service, which the system's pages show as not available now; the other commands as stub_ok
(defun acc-system-manager-other (o)
  (declare (type (unsigned-byte 32) o))
  (if (or (= *rq-cmd* 130) (= *rq-cmd* 133)) rc-acc-under-maintenance (ipc-stub-ok o)))
(defun acc-administrator-other (o)
  (declare (type (unsigned-byte 32) o))
  (if (= *rq-cmd* 290) rc-acc-under-maintenance (ipc-stub-ok o)))

(defipc-fallback "acc_system_manager_other" acc-system-manager-other)
(defipc-fallback "acc_administrator_other" acc-administrator-other)
