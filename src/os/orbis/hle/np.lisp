;;;; np.lisp - libSceNpManager, libSceNpWebApi2 and libSceRemoteplay for a user not signed in to PSN.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The one user is signed out and the console is offline. libSceNpManager
;;;; says so: the state SIGNED_OUT (1), PSN not reachable (0); the account
;;;; id and the country are SIGNED_OUT errors, the outputs zero.
;;;; libSceNpWebApi2's set-up works (library and user contexts, requests,
;;;; kept as handles); a request sent is NOT_SIGNED_IN and has no
;;;; response: no data, no headers. libSceRemoteplay is never connected.
;;;; The codes, the values and the checks are those [KYTYPS5]
;;;; src/libs/network.cpp (NpManager), src/libs/libNpWebApi2.cpp,
;;;; src/libs/libNet.cpp (Remoteplay) and [ANYPS5]
;;;; core/libs/prx/libSceRemoteplay/Export.cpp give.

(in-package :os.orbis)

;;; ---- libSceNpManager ----------------------------------------------------------------------------

(defconstant +np-error-invalid-argument+ #x80550003)
(defconstant +np-error-signed-out+ #x80550006)
(defconstant +np-state-signed-out+ 1)
(defconstant +np-reachability-unavailable+ 0)

;; (userId *state)
(defhle "libSceNpManager" "sceNpGetState" :ret :i32 :args ((user :i32) (state :addr))
  (if (= state 0)
      +np-error-invalid-argument+
      (progn (mem-write 32 state +np-state-signed-out+ :le) 0)))
(defhle "libSceNpManager" "sceNpGetNpReachabilityState" :ret :i32 :args ((user :i32) (state :addr))
  (if (= state 0)
      +np-error-invalid-argument+
      (progn (mem-write 32 state +np-reachability-unavailable+ :le) 0)))
;; (userId *accountId): 0, SIGNED_OUT
(defhle "libSceNpManager" "sceNpGetAccountIdA" :ret :i32 :args ((user :i32) (id :addr))
  (if (= id 0)
      +np-error-invalid-argument+
      (progn (mem-write 64 id 0 :le) +np-error-signed-out+)))
;; (userId *SceNpCountryCode): {data[2], term, padding}: zeros, SIGNED_OUT
(defhle "libSceNpManager" "sceNpGetAccountCountryA" :ret :i32 :args ((user :i32) (cc :addr))
  (if (= cc 0)
      +np-error-invalid-argument+
      (progn (mem-write 32 cc 0 :le) +np-error-signed-out+)))

;;; Requests: ids #x20000001 + a slot, 32 at most (REQUEST_MAX); an id not live REQUEST_NOT_FOUND.
;;; State callbacks (A): 8 at most (CALLBACK_MAX), each its id from 1; the same function twice
;;; CALLBACK_ALREADY_REGISTERED. A new one is pending: the next sceNpCheckCallback calls it once with
;;; (user, SIGNED_OUT, userdata); a reachability callback likewise with (user, UNAVAILABLE, userdata).
;;; Premium: the user has none; a check is SIGNED_OUT, its result {authorized (bool), reserved[32]}
;;; zeros; SceNpCheckPremiumParameter is {size (u64), userId, features (u64) at 16, reserved[32]}: 56
;;; bytes. sceNpHasSignedUp: false (no PSN account on the console). [ANYPS5]
;;; core/libs/prx/libSceNpManager/Export.cpp and [KYTYPS5] src/libs/network.cpp.

(defconstant +np-error-callback-already-registered+ #x80550008)
(defconstant +np-error-callback-not-registered+ #x80550009)
(defconstant +np-error-invalid-size+ #x80550011)
(defconstant +np-error-request-max+ #x80550013)
(defconstant +np-error-request-not-found+ #x80550014)
(defconstant +np-error-invalid-id+ #x80550015)
(defconstant +np-error-callback-max+ #x8055001D)
(defconstant +np-request-id+ #x20000001)
(defconstant +np-requests+ 32)
(defconstant +np-callbacks+ 8)

(declaim (type (simple-array u64 (32)) *np-req*)
         (type (simple-array u64 (8)) *np-cb* *np-cb-arg* *np-cb-pending*))
(defparameter *np-req* (make-array 32 :element-type 'u64 :initial-element 0))          ; 1 live
(defparameter *np-cb* (make-array 8 :element-type 'u64 :initial-element 0))            ; 0 free
(defparameter *np-cb-arg* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *np-cb-pending* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *np-reach-cb* 0)
(defparameter *np-reach-arg* 0)
(defparameter *np-reach-pending* 0)
(declaim (type u64 *np-reach-cb* *np-reach-arg* *np-reach-pending*))
(defparameter *np-legacy-cb* 0)                ; sceNpRegisterStateCallback's
(defparameter *np-legacy-arg* 0)
(defparameter *np-legacy-pending* 0)
(declaim (type u64 *np-legacy-cb* *np-legacy-arg* *np-legacy-pending*))
(defparameter *np-toolkit-cb* 0)               ; sceNpRegisterStateCallbackForToolkit's (npmgr.lisp)
(defparameter *np-toolkit-arg* 0)
(defparameter *np-toolkit-pending* 0)
(declaim (type u64 *np-toolkit-cb* *np-toolkit-arg* *np-toolkit-pending*))

(defun np-req-of (id)
  "request ID's slot, or +np-requests+ when it is not live"
  (declare (type u64 id))
  (let ((i (wrap 32 id)))
    (if (and (>= i +np-request-id+) (< i (+ +np-request-id+ +np-requests+))
             (/= (aref *np-req* (- i +np-request-id+)) 0))
        (- i +np-request-id+)
        +np-requests+)))

;; a request: 1 synchronous, 2 asynchronous (sceNpCreateAsyncRequest); its operation's state (0 not
;; started, 1 complete, 2 aborted) and result, which sceNpPollAsync and sceNpWaitAsync give
(declaim (type (simple-array u64 (32)) *np-req-state* *np-req-result*))
(defparameter *np-req-state* (make-array 32 :element-type 'u64 :initial-element 0))
(defparameter *np-req-result* (make-array 32 :element-type 'u64 :initial-element 0))
(defun np-req-new (kind)
  "a new request of KIND (1 sync, 2 async) -> its id, or REQUEST_MAX"
  (declare (type u64 kind))
  (let ((free +np-requests+))
    (declare (type u64 free))
    (dotimes (i +np-requests+) (when (and (= free +np-requests+) (= (aref *np-req* i) 0)) (setq free i)))
    (if (= free +np-requests+)
        +np-error-request-max+
        (progn (setf (aref *np-req* free) kind (aref *np-req-state* free) 0 (aref *np-req-result* free) 0)
               (+ +np-request-id+ free)))))
(defhle "libSceNpManager" "sceNpCreateRequest" :ret :i32 :args () (np-req-new 1))
(defhle "libSceNpManager" "sceNpDeleteRequest" :ret :i32 :args ((id :i32))
  (let ((r (np-req-of id)))
    (cond ((or (= (wrap 32 id) 0) (logbitp 31 id)) +np-error-invalid-argument+)
          ((= r +np-requests+) +np-error-request-not-found+)
          (t (setf (aref *np-req* r) 0) 0))))

;; (req *param *result)
(defhle "libSceNpManager" "sceNpCheckPremium" :ret :i32 :args ((id :i32) (param :addr) (result :addr))
  (cond ((or (= param 0) (= result 0)) +np-error-invalid-argument+)
        ((< (mem-read 64 param :le) 56) +np-error-invalid-size+)
        ((= (np-req-of id) +np-requests+) +np-error-request-not-found+)
        (t (guest-zero (wrap 32 result) 33) +np-error-signed-out+)))
;; (*param): the use of a premium feature told to PSN: nothing to tell
(defhle "libSceNpManager" "sceNpNotifyPremiumFeature" :ret :i32 :args ((param :addr)) 0)
;; (callback userdata): no premium event ever comes
(defhle "libSceNpManager" "sceNpRegisterPremiumEventCallback" :ret :i32 :args ((cb :addr) (arg :addr))
  (if (= cb 0) +np-error-invalid-argument+ 0))
(defhle "libSceNpManager" "sceNpUnregisterPremiumEventCallback" :ret :i32 :args () 0)
;; (user *bool)
(defhle "libSceNpManager" "sceNpHasSignedUp" :ret :i32 :args ((user :i32) (out :addr))
  (if (= out 0) +np-error-invalid-argument+ (progn (mem-write 8 out 0) 0)))

;; (callback userdata) -> its id
(defhle "libSceNpManager" "sceNpRegisterStateCallbackA" :ret :i32 :args ((cb :addr) (arg :addr))
  (let ((free +np-callbacks+) (dup 0))
    (declare (type u64 free dup))
    (dotimes (i +np-callbacks+)
      (when (and (/= cb 0) (= (aref *np-cb* i) cb)) (setq dup 1))
      (when (and (= free +np-callbacks+) (= (aref *np-cb* i) 0)) (setq free i)))
    (cond ((= cb 0) +np-error-invalid-argument+)
          ((= dup 1) +np-error-callback-already-registered+)
          ((= free +np-callbacks+) +np-error-callback-max+)
          (t (setf (aref *np-cb* free) cb (aref *np-cb-arg* free) arg (aref *np-cb-pending* free) 1)
             (+ free 1)))))
(defhle "libSceNpManager" "sceNpUnregisterStateCallbackA" :ret :i32 :args ((id :i32))
  (let ((i (wrap 32 (- (wrap 32 id) 1))))
    (declare (type u64 i))
    (cond ((>= i +np-callbacks+) +np-error-invalid-id+)
          ((= (aref *np-cb* i) 0) +np-error-callback-not-registered+)
          (t (setf (aref *np-cb* i) 0 (aref *np-cb-arg* i) 0 (aref *np-cb-pending* i) 0) 0))))
(defhle "libSceNpManager" "sceNpRegisterNpReachabilityStateCallback" :ret :i32 :args ((cb :addr) (arg :addr))
  (cond ((= cb 0) +np-error-invalid-argument+)
        ((/= *np-reach-cb* 0) +np-error-callback-already-registered+)
        (t (setq *np-reach-cb* cb *np-reach-arg* arg *np-reach-pending* 1) 0)))
(defhle "libSceNpManager" "sceNpUnregisterNpReachabilityStateCallback" :ret :i32 :args ()
  (if (= *np-reach-cb* 0)
      +np-error-callback-not-registered+
      (progn (setq *np-reach-cb* 0 *np-reach-arg* 0 *np-reach-pending* 0) 0)))

;; the pending callbacks, each called once (the flag cleared first: a callback may register another)
(defhle "libSceNpManager" "sceNpCheckCallback" :ret :i32 :args ()
  (dotimes (i +np-callbacks+)
    (when (and (= (aref *np-cb-pending* i) 1) (/= (aref *np-cb* i) 0))
      (setf (aref *np-cb-pending* i) 0)
      (guest-call (aref *np-cb* i) +user-id+ +np-state-signed-out+ (aref *np-cb-arg* i) 0)))
  (when (and (= *np-reach-pending* 1) (/= *np-reach-cb* 0))
    (setq *np-reach-pending* 0)
    (guest-call *np-reach-cb* +user-id+ +np-reachability-unavailable+ *np-reach-arg* 0))
  (when (and (= *np-legacy-pending* 1) (/= *np-legacy-cb* 0))
    (setq *np-legacy-pending* 0)
    ;; its fourth argument, the userdata, in RCX ([X8664ABI] 3.2.3)
    (guest-call *np-legacy-cb* +user-id+ +np-state-signed-out+ 0 *np-legacy-arg*))
  (when (and (= *np-toolkit-pending* 1) (/= *np-toolkit-cb* 0))
    (setq *np-toolkit-pending* 0)
    (guest-call *np-toolkit-cb* +user-id+ +np-state-signed-out+ *np-toolkit-arg* 0))
  0)

;;; ---- requests' operations, the user's ids --------------------------------------------------------
;;; An operation on a request completes at once with the signed-out answer: a synchronous request returns
;;; it, an asynchronous one returns 0 and keeps it for sceNpPollAsync / sceNpWaitAsync; on a request
;;; completed already, INVALID_ARGUMENT; on one aborted, ABORTED. The outputs are zeros: an age of 0, an
;;; empty language code (SceNpLanguageCode, 48 bytes), an online id (SceNpOnlineId, 20 bytes) and an NpId
;;; (36 bytes) of zeros. [KYTYPS5] src/libs/network.cpp (np_complete_locked, NpGetAccountAge ...); the
;;; checks of the arguments as [ANYPS5] core/libs/prx/libSceNpManager/Export.cpp has them (a user id of
;;; -1 refused, SceNpCreateAsyncRequestParameter's size 24).

(defconstant +np-error-user-not-found+ #x80550007)
(defconstant +np-error-aborted+ #x80550012)
(defconstant +np-user-invalid+ #xFFFFFFFF)

(defun np-complete (r result)
  "complete the operation of request slot R with RESULT -> what the call returns"
  (declare (type u64 r result))
  (case (aref *np-req-state* r)
    (1 (setf (aref *np-req-result* r) +np-error-invalid-argument+) +np-error-invalid-argument+)
    (2 (setf (aref *np-req-result* r) +np-error-aborted+) +np-error-aborted+)
    (otherwise (setf (aref *np-req-state* r) 1 (aref *np-req-result* r) result)
               (if (= (aref *np-req* r) 2) 0 result))))

(defun np-req-bad (id)
  "1 when request id ID is 0 or negative"
  (declare (type u64 id))
  (if (or (= (wrap 32 id) 0) (logbitp 31 id)) 1 0))

;; (*SceNpCreateAsyncRequestParameter {size, cpuAffinityMask, threadPriority})
(defhle "libSceNpManager" "sceNpCreateAsyncRequest" :ret :i32 :args ((param :addr))
  (cond ((= param 0) +np-error-invalid-argument+)
        ((/= (mem-read 64 param :le) 24) +np-error-invalid-size+)
        (t (np-req-new 2))))
(defhle "libSceNpManager" "sceNpAbortRequest" :ret :i32 :args ((id :i32))
  (let ((r (np-req-of id)))
    (cond ((= (np-req-bad id) 1) +np-error-invalid-argument+)
          ((= r +np-requests+) +np-error-request-not-found+)
          (t (setf (aref *np-req-state* r) 2 (aref *np-req-result* r) +np-error-aborted+) 0))))
;; (req *result): the result of an asynchronous request's operation; one not started INVALID_ID
(defun np-poll (id result)
  (declare (type u64 id result))
  (let ((r (np-req-of id)))
    (cond ((or (= result 0) (= (np-req-bad id) 1)) +np-error-invalid-argument+)
          ((= r +np-requests+) +np-error-request-not-found+)
          ((or (/= (aref *np-req* r) 2) (= (aref *np-req-state* r) 0)) +np-error-invalid-id+)
          (t (mem-write 32 result (aref *np-req-result* r) :le) 0))))
(defhle "libSceNpManager" "sceNpPollAsync" :ret :i32 :args ((id :i32) (result :addr)) (np-poll id result))
(defhle "libSceNpManager" "sceNpWaitAsync" :ret :i32 :args ((id :i32) (result :addr)) (np-poll id result))

;; (req user *u8 age)
(defhle "libSceNpManager" "sceNpGetAccountAge" :ret :i32 :args ((id :i32) (user :i32) (age :addr))
  (let ((r (np-req-of id)))
    (cond ((or (= age 0) (= (np-req-bad id) 1)) +np-error-invalid-argument+)
          ((= r +np-requests+) +np-error-request-not-found+)
          (t (mem-write 8 age 0) (np-complete r +np-error-signed-out+)))))
;; (req user *SceNpLanguageCode)
(defhle "libSceNpManager" "sceNpGetAccountLanguage2" :ret :i32 :args ((id :i32) (user :i32) (code :addr))
  (let ((r (np-req-of id)))
    (cond ((or (= code 0) (= (np-req-bad id) 1)) +np-error-invalid-argument+)
          ((= r +np-requests+) +np-error-request-not-found+)
          (t (guest-zero (wrap 32 code) 48) (np-complete r +np-error-signed-out+)))))
(defhle "libSceNpManager" "sceNpGetAccountLanguageA" :ret :i32 :args ((req-id :i32) (user-id :i32) (language :addr))
  (hle-as "sceNpGetAccountLanguage2"))
;; (req *SceNpOnlineId *result): no online id is known offline
(defhle "libSceNpManager" "sceNpCheckNpAvailability" :ret :i32 :args ((id :i32) (online :addr) (result :addr))
  (let ((r (np-req-of id)))
    (cond ((or (= online 0) (= (np-req-bad id) 1)) +np-error-invalid-argument+)
          (t (when (/= result 0) (mem-write 32 result 0 :le))
             (if (= r +np-requests+) +np-error-request-not-found+ (np-complete r +np-error-signed-out+))))))
;; (req user)
(defhle "libSceNpManager" "sceNpCheckNpAvailabilityA" :ret :i32 :args ((id :i32) (user :i32))
  (let ((r (np-req-of id)))
    (cond ((or (= (wrap 32 user) +np-user-invalid+) (= (np-req-bad id) 1)) +np-error-invalid-argument+)
          ((= r +np-requests+) +np-error-request-not-found+)
          (t (np-complete r +np-error-signed-out+)))))
(defhle "libSceNpManager" "sceNpCheckNpReachability" :ret :i32 :args ((req-id :i32) (user-id :i32))
  (hle-as "sceNpCheckNpAvailabilityA"))
;; (user *SceNpOnlineId), (user *SceNpId): zeros, SIGNED_OUT
(defhle "libSceNpManager" "sceNpGetOnlineId" :ret :i32 :args ((user :i32) (out :addr))
  (if (or (= out 0) (= (wrap 32 user) +np-user-invalid+))
      +np-error-invalid-argument+
      (progn (guest-zero (wrap 32 out) 20) +np-error-signed-out+)))
(defhle "libSceNpManager" "sceNpGetNpId" :ret :i32 :args ((user :i32) (out :addr))
  (if (or (= out 0) (= (wrap 32 user) +np-user-invalid+))
      +np-error-invalid-argument+
      (progn (guest-zero (wrap 32 out) 36) +np-error-signed-out+)))
;; (accountId *userId): no account is signed in
(defhle "libSceNpManager" "sceNpGetUserIdByAccountId" :ret :i32 :args ((account :u64) (out :addr))
  (if (or (= account 0) (= out 0)) +np-error-invalid-argument+ +np-error-signed-out+))

;; (*SceNpTitleId {id[12], term, padding[3]}, *SceNpTitleSecret {data[128]}): kept for the libraries that
;; read them
(declaim (type (simple-array u8 (144)) *np-title*))
(defparameter *np-title* (make-array 144 :element-type 'u8 :initial-element 0))   ; id 0-15, secret 16-143
(defparameter *np-title-set* 0)
(declaim (type u32 *np-title-set*))
(defhle "libSceNpManager" "sceNpSetNpTitleId" :ret :i32 :args ((id :addr) (secret :addr))
  (if (or (= id 0) (= secret 0))
      +np-error-invalid-argument+
      (progn (dotimes (i 16) (setf (aref *np-title* i) (mem-read 8 (+ id i))))
             (dotimes (i 128) (setf (aref *np-title* (+ 16 i)) (mem-read 8 (+ secret i))))
             (setq *np-title-set* 1)
             0)))
;; (*SceNpContentRestriction {size (u64), defaultAgeRestriction (s8), ageRestrictionCount (s32) at 12,
;; ageRestriction* at 16}): checked; nothing restricts a console offline
(defhle "libSceNpManager" "sceNpSetContentRestriction" :ret :i32 :args ((cr :addr))
  (cond ((= cr 0) +np-error-invalid-argument+)
        ((/= (mem-read 64 cr :le) 24) +np-error-invalid-size+)
        ((or (logbitp 7 (mem-read 8 (+ cr 8))) (logbitp 31 (mem-read 32 (+ cr 12) :le))
             (> (mem-read 32 (+ cr 12) :le) #x100)
             (and (> (mem-read 32 (+ cr 12) :le) 0) (= (mem-read 64 (+ cr 16) :le) 0)))
         +np-error-invalid-argument+)
        (t 0)))

;; (callback userdata): the first form of the state callback, one at most, called once by
;; sceNpCheckCallback with (user, SIGNED_OUT, NULL npId, userdata)
(defhle "libSceNpManager" "sceNpRegisterStateCallback" :ret :i32 :args ((cb :addr) (arg :addr))
  (cond ((= cb 0) +np-error-invalid-argument+)
        ((/= *np-legacy-cb* 0) +np-error-callback-already-registered+)
        (t (setq *np-legacy-cb* cb *np-legacy-arg* arg *np-legacy-pending* 1) 0)))
(defhle "libSceNpManager" "sceNpUnregisterStateCallback" :ret :i32 :args ()
  (if (= *np-legacy-cb* 0)
      +np-error-callback-not-registered+
      (progn (setq *np-legacy-cb* 0 *np-legacy-arg* 0 *np-legacy-pending* 0) 0)))
;; no PlayStation Plus event and no game presence ever comes offline
(defhle "libSceNpManager" "sceNpRegisterPlusEventCallback" :ret :i32 :args ((cb :addr) (arg :addr)) (if (= cb 0) +np-error-invalid-argument+ 0))
(defhle "libSceNpManager" "sceNpUnregisterPlusEventCallback" :ret :i32 :args () 0)
(defhle "libSceNpManager" "sceNpRegisterGamePresenceCallback" :ret :void :args ((cb :addr) (arg :addr)) 0)

;;; ---- libSceNpWebApi2 ----------------------------------------------------------------------------
;;; Library contexts from 1 (16 at most), user contexts from 1 (16), request ids from 1001 (64).
;;; SceNpWebApi2ResponseInformationOption {httpStatus s32, errorObject char* at 8, errorObjectSize at
;;; 16, responseDataSize at 24}.

(defconstant +webapi2-error-invalid-argument+ #x80553402)
(defconstant +webapi2-error-invalid-lib-context-id+ #x80553403)
(defconstant +webapi2-error-lib-context-not-found+ #x80553404)
(defconstant +webapi2-error-request-not-found+ #x80553406)
(defconstant +webapi2-error-not-signed-in+ #x80553407)

(defconstant +webapi2-libs+ 16)
(defconstant +webapi2-users+ 16)
(defconstant +webapi2-requests+ 64)
(defconstant +webapi2-request-id+ 1001)
(declaim (type (simple-array u64 (16)) *webapi2-lib-pool* *webapi2-user*)
         (type (simple-array u64 (64)) *webapi2-req*))
(defparameter *webapi2-lib-pool* (make-array 16 :element-type 'u64 :initial-element 0))   ; 0 free
(defparameter *webapi2-user* (make-array 16 :element-type 'u64 :initial-element 0))       ; 0 free
(defparameter *webapi2-req* (make-array 64 :element-type 'u64 :initial-element 0))        ; 0 free
(defconstant +webapi2-error-invalid-handle+ #x8055340D)
(defconstant +webapi2-handles+ 16)
(declaim (type (simple-array u64 (16)) *webapi2-push-lib*))
(defparameter *webapi2-push-lib* (make-array 16 :element-type 'u64 :initial-element 0))   ; its lib, 0 free

(defun webapi2-lib-check (id)
  "0 when library context ID is there, else its error"
  (declare (type u64 id))
  (let ((i (sext 32 (wrap 32 id))))
    (declare (type (signed-byte 64) i))
    (cond ((<= i 0) +webapi2-error-invalid-lib-context-id+)
          ((or (> i +webapi2-libs+) (= (aref *webapi2-lib-pool* (- i 1)) 0)) +webapi2-error-lib-context-not-found+)
          (t 0))))

(defun webapi2-req-of (id)
  "request ID's slot, or +webapi2-requests+"
  (declare (type u64 id))
  (if (and (>= id +webapi2-request-id+) (< id (+ +webapi2-request-id+ +webapi2-requests+))
           (/= (aref *webapi2-req* (- id +webapi2-request-id+)) 0))
      (- id +webapi2-request-id+)
      +webapi2-requests+))

;; the first free row (0) of the N-row TABLE, or N
(defmacro webapi2-free-slot (table n)
  (let ((free (gensym "FREE")) (i (gensym "I")))
    `(let ((,free ,n))
       (declare (type u64 ,free))
       (dotimes (,i ,n ,free) (when (and (= ,free ,n) (= (aref ,table ,i) 0)) (setq ,free ,i))))))

;; (libHttpCtxId poolSize): the pool rounded up to 16 KiB
(defhle "libSceNpWebApi2" "sceNpWebApi2Initialize" :ret :i32 :args ((http :i32) (pool :usize))
  (let ((free (webapi2-free-slot *webapi2-lib-pool* +webapi2-libs+)))
    (declare (type u64 free))
    (if (or (= free +webapi2-libs+) (> pool (- #xFFFFFFFFFFFFFFFF #x3FFF)))
        +webapi2-error-invalid-argument+
        (progn (setf (aref *webapi2-lib-pool* free) (logior 1 (logand (+ pool #x3FFF) (lognot #x3FFF))))
               (+ free 1)))))
(defhle "libSceNpWebApi2" "sceNpWebApi2Terminate" :ret :i32 :args ((lib :i32))
  (let ((e (webapi2-lib-check lib)))
    (if (/= e 0)
        e
        (progn (setf (aref *webapi2-lib-pool* (- lib 1)) 0)
               ;; its push handles go with it
               (dotimes (i +webapi2-handles+)
                 (when (= (aref *webapi2-push-lib* i) (wrap 32 lib)) (setf (aref *webapi2-push-lib* i) 0)))
               0))))
;; (libCtxId userId) -> a user context id
(defhle "libSceNpWebApi2" "sceNpWebApi2CreateUserContext" :ret :i32 :args ((lib :i32) (user :i32))
  (let ((e (webapi2-lib-check lib)) (free (webapi2-free-slot *webapi2-user* +webapi2-users+)))
    (declare (type u64 e free))
    (cond ((/= e 0) e)
          ((= free +webapi2-users+) +webapi2-error-invalid-argument+)
          (t (setf (aref *webapi2-user* free) lib) (+ free 1)))))
(defhle "libSceNpWebApi2" "sceNpWebApi2DeleteUserContext" :ret :i32 :args ((uc :i32))
  (when (and (>= uc 1) (<= uc +webapi2-users+)) (setf (aref *webapi2-user* (- uc 1)) 0))
  0)
;; (userCtxId apiGroup path method *contentParameter *requestId)
(defhle "libSceNpWebApi2" "sceNpWebApi2CreateRequest" :ret :i32 :args ((uc :i32) (group :addr) (path :addr) (method :addr) (content :addr) (out :addr))
  (let ((free (webapi2-free-slot *webapi2-req* +webapi2-requests+)))
    (declare (type u64 free))
    (cond ((= out 0) +webapi2-error-invalid-argument+)
          ((= free +webapi2-requests+) +webapi2-error-invalid-argument+)
          (t (setf (aref *webapi2-req* free) 1)
             (mem-write 64 out (+ +webapi2-request-id+ free) :le)
             0))))
(defhle "libSceNpWebApi2" "sceNpWebApi2DeleteRequest" :ret :i32 :args ((req :i64))
  (let ((s (webapi2-req-of req)))
    (unless (= s +webapi2-requests+) (setf (aref *webapi2-req* s) 0))
    0))
(defhle "libSceNpWebApi2" "sceNpWebApi2AbortRequest" :ret :i32 :args ((req :i64))
  (if (= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+ 0))
;; (requestId name value)
(defhle "libSceNpWebApi2" "sceNpWebApi2AddHttpRequestHeader" :ret :i32 :args ((req :i64) (name :addr) (value :addr))
  (cond ((or (= name 0) (= value 0)) +webapi2-error-invalid-argument+)
        ((= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+)
        (t 0)))
;; (requestId data size *responseInformationOption): not signed in; the option's status and sizes 0
(defhle "libSceNpWebApi2" "sceNpWebApi2SendRequest" :ret :i32 :args ((req :i64) (data :addr) (size :usize) (info :addr))
  (if (= (webapi2-req-of req) +webapi2-requests+)
      +webapi2-error-request-not-found+
      (progn
        (unless (= info 0)
          (mem-write 32 info 0 :le)
          (mem-write 64 (+ info 24) 0 :le)
          (let ((eo (mem-read 64 (+ info 8) :le)))
            (when (and (/= eo 0) (/= (mem-read 64 (+ info 16) :le) 0)) (mem-write 8 eo 0))))
        (say 1 "npwebapi2: request " (udec req) " sent: not signed in")
        +webapi2-error-not-signed-in+)))
;; (requestId data size): no response, 0 bytes
(defhle "libSceNpWebApi2" "sceNpWebApi2ReadData" :ret :i32 :args ((req :i64) (data :addr) (size :usize))
  (cond ((or (= data 0) (= size 0)) +webapi2-error-invalid-argument+)
        ((= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+)
        (t 0)))
;; (requestId fieldName *valueLength): no response, no header: 0
(defhle "libSceNpWebApi2" "sceNpWebApi2GetHttpResponseHeaderValueLength" :ret :i32 :args ((req :i64) (name :addr) (len :addr))
  (cond ((or (= name 0) (= len 0)) +webapi2-error-invalid-argument+)
        ((= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+)
        (t (mem-write 64 len 0 :le) 0)))
;; (requestId fieldName value valueSize): an empty string
(defhle "libSceNpWebApi2" "sceNpWebApi2GetHttpResponseHeaderValue" :ret :i32 :args ((req :i64) (name :addr) (value :addr) (size :usize))
  (cond ((or (= name 0) (= value 0) (= size 0)) +webapi2-error-invalid-argument+)
        ((= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+)
        (t (mem-write 8 value 0) 0)))

;;; Push events: no event comes from PSN to a user signed out. Handles belong to a library context
;;; (16 kept; another context's or a deleted one INVALID_HANDLE #x8055340D); filters and callbacks
;;; get increasing ids from 1 and are dropped at their delete. A push context (SceNpWebApi2PushContextId,
;;; char[37]) needs the user signed in: NOT_SIGNED_IN, the id left as it was. ([KYTYPS5]
;;; src/libs/libNpWebApi2.cpp: the ids; [ANYPS5] core/libs/prx/libSceNpWebApi2/Export.cpp: the checks.)

(defparameter *webapi2-push-ids* 0)
(declaim (type u64 *webapi2-push-ids*))

(defun webapi2-push-id ()
  "the next filter or callback id, from 1"
  (setq *webapi2-push-ids* (+ (wrap 31 *webapi2-push-ids*) 1))
  *webapi2-push-ids*)

(defun webapi2-handle-of (lib h)
  "push handle H of library context LIB: its slot, or +webapi2-handles+"
  (declare (type u64 lib h))
  (let ((i (wrap 32 (- (wrap 32 h) 1))))
    (declare (type u64 i))
    (if (and (< i +webapi2-handles+) (/= (aref *webapi2-push-lib* i) 0) (= (aref *webapi2-push-lib* i) (wrap 32 lib)))
        i
        +webapi2-handles+)))

(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventCreateHandle" :ret :i32 :args ((lib :i32))
  (let ((e (webapi2-lib-check lib)) (free +webapi2-handles+))
    (declare (type u64 free))
    (dotimes (i +webapi2-handles+)
      (when (and (= free +webapi2-handles+) (= (aref *webapi2-push-lib* i) 0)) (setq free i)))
    (cond ((/= e 0) e)
          ((= free +webapi2-handles+) +webapi2-error-invalid-argument+)
          (t (setf (aref *webapi2-push-lib* free) (wrap 32 lib)) (+ free 1)))))
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventDeleteHandle" :ret :i32 :args ((lib :i32) (h :i32))
  (let ((e (webapi2-lib-check lib)) (i (webapi2-handle-of lib h)))
    (cond ((/= e 0) e)
          ((= i +webapi2-handles+) +webapi2-error-invalid-handle+)
          (t (setf (aref *webapi2-push-lib* i) 0) 0))))
;; (lib handle service-name service-label *filter-params count) -> a filter id
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventCreateFilter" :ret :i32 :args ((lib :i32) (h :i32) (name :addr) (label :u32) (params :addr) (count :usize))
  (let ((e (webapi2-lib-check lib)))
    (cond ((/= e 0) e)
          ((= (webapi2-handle-of lib h) +webapi2-handles+) +webapi2-error-invalid-handle+)
          (t (webapi2-push-id)))))
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventDeleteFilter" :ret :i32 :args ((lib :i32) (filter :i32)) 0)
;; (user-context filter callback arg) -> a callback id: never called
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventRegisterCallback" :ret :i32 :args ((uc :i32) (filter :i32) (cb :addr) (arg :addr))
  (if (= cb 0) +webapi2-error-invalid-argument+ (webapi2-push-id)))
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventUnregisterCallback" :ret :i32 :args ((uc :i32) (id :i32)) 0)
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventRegisterPushContextCallback" :ret :i32 :args ((uc :i32) (filter :i32) (cb :addr) (arg :addr))
  (if (= cb 0) +webapi2-error-invalid-argument+ (webapi2-push-id)))
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventUnregisterPushContextCallback" :ret :i32 :args ((uc :i32) (id :i32)) 0)
;; (user-context *push-context-id)
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventCreatePushContext" :ret :i32 :args ((uc :i32) (out :addr))
  (if (= out 0) +webapi2-error-invalid-argument+ +webapi2-error-not-signed-in+))
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventDeletePushContext" :ret :i32 :args ((uc :i32) (id :addr)) 0)
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventStartPushContextCallback" :ret :i32 :args ((uc :i32) (id :addr))
  (if (= id 0) +webapi2-error-invalid-argument+ 0))

;; (libCtxId *SceNpWebApi2MemoryPoolStats {poolSize, maxInuseSize, currentInuseSize, reserved}): the pool
;; given, none of it used (requests keep their state host-side), as [KYTYPS5] src/libs/libNpWebApi2.cpp
(defhle "libSceNpWebApi2" "sceNpWebApi2GetMemoryPoolStats" :ret :i32 :args ((lib :i32) (stats :addr))
  (let ((e (webapi2-lib-check lib)))
    (cond ((= stats 0) +webapi2-error-invalid-argument+)
          ((/= e 0) e)
          (t (guest-zero (wrap 32 stats) 32)
             (mem-write 64 stats (logand (aref *webapi2-lib-pool* (- (wrap 32 lib) 1)) (lognot 1)) :le)
             0))))
;; (): no request waits on a timer offline
(defhle "libSceNpWebApi2" "sceNpWebApi2CheckTimeout" :ret :void :args () 0)

;; multipart, timeout, trace and push handle extras for libSceNpWebApi2
(defhle "libSceNpWebApi2" "sceNpWebApi2InitializeForPresence" :ret :i32 :args ((lib-http-ctx-id :i32) (pool-size :u64))
  (hle-as "sceNpWebApi2Initialize"))
(defhle "libSceNpWebApi2" "sceNpWebApi2CreateMultipartRequest" :ret :i32 :args ((uc :i32) (api-group :addr) (path :addr) (method :addr) (out :addr))
  (let ((free (webapi2-free-slot *webapi2-req* +webapi2-requests+)))
    (declare (type u64 free))
    (cond ((= out 0) +webapi2-error-invalid-argument+)
          ((= free +webapi2-requests+) +webapi2-error-invalid-argument+)
          (t (setf (aref *webapi2-req* free) 1)
             (mem-write 64 out (+ +webapi2-request-id+ free) :le)
             0))))
(defhle "libSceNpWebApi2" "sceNpWebApi2AddMultipartPart" :ret :i32 :args ((req :i64) (part-parameter :addr) (part-index :addr))
  (cond ((= part-parameter 0) +webapi2-error-invalid-argument+)
        ((= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+)
        (t (when (/= part-index 0) (mem-write 32 part-index 0 :le)) 0)))
(defhle "libSceNpWebApi2" "sceNpWebApi2SetMultipartContentType" :ret :i32 :args ((req :i64) (type-name :addr) (boundary :addr))
  (cond ((= type-name 0) +webapi2-error-invalid-argument+)
        ((= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+)
        (t 0)))
(defhle "libSceNpWebApi2" "sceNpWebApi2SendMultipartRequest" :ret :i32 :args ((req :i64) (part-index :i32) (data :addr) (data-size :u64) (info :addr))
  (if (= (webapi2-req-of req) +webapi2-requests+)
      +webapi2-error-request-not-found+
      (progn
        (unless (= info 0)
          (mem-write 32 info 0 :le)
          (mem-write 64 (+ info 24) 0 :le))
        +webapi2-error-not-signed-in+)))
(defhle "libSceNpWebApi2" "sceNpWebApi2SetRequestTimeout" :ret :i32 :args ((req :i64) (timeout :u32))
  (if (= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+ 0))
(defhle "libSceNpWebApi2" "sceNpWebApi2AddWebTraceTag" :ret :i32 :args ((req :i64) (value :addr))
  (cond ((= value 0) +webapi2-error-invalid-argument+)
        ((= (webapi2-req-of req) +webapi2-requests+) +webapi2-error-request-not-found+)
        (t 0)))
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventAbortHandle" :ret :i32 :args ((lib :i32) (h :i32))
  (let ((e (webapi2-lib-check lib)))
    (cond ((/= e 0) e)
          ((= (webapi2-handle-of lib h) +webapi2-handles+) +webapi2-error-invalid-handle+)
          (t 0))))
(defhle "libSceNpWebApi2" "sceNpWebApi2PushEventSetHandleTimeout" :ret :i32 :args ((lib :i32) (h :i32) (timeout :u32))
  (let ((e (webapi2-lib-check lib)))
    (cond ((/= e 0) e)
          ((= (webapi2-handle-of lib h) +webapi2-handles+) +webapi2-error-invalid-handle+)
          (t 0))))

;;; ---- libSceNpWebApi (PS4 v1) ----------------------------------------------------------------------
;;; Separate context, handle, request and push-event filter tables for libSceNpWebApi. Setup calls
;;; succeed locally; SendRequest* returns NOT_SIGNED_IN (#x80552907) offline. Facts: [SHADPS4].

(defconstant +webapi-error-invalid-argument+ #x80552902)
(defconstant +webapi-error-invalid-lib-context-id+ #x80552903)
(defconstant +webapi-error-lib-context-not-found+ #x80552904)
(defconstant +webapi-error-request-not-found+ #x80552906)
(defconstant +webapi-error-not-signed-in+ #x80552907)
(defconstant +webapi-error-invalid-handle+ #x8055290D)
(defconstant +webapi-libs+ 16)
(defconstant +webapi-users+ 16)
(defconstant +webapi-requests+ 64)
(defconstant +webapi-handles+ 16)
(defconstant +webapi-request-id+ 2001)

(declaim (type (simple-array u64 (16)) *webapi-lib-pool* *webapi-user* *webapi-push-lib*)
         (type (simple-array u64 (64)) *webapi-req*)
         (type u64 *webapi-push-ids*))
(defparameter *webapi-lib-pool* (make-array 16 :element-type 'u64 :initial-element 0))
(defparameter *webapi-user* (make-array 16 :element-type 'u64 :initial-element 0))
(defparameter *webapi-req* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *webapi-push-lib* (make-array 16 :element-type 'u64 :initial-element 0))
(defparameter *webapi-push-ids* 0)

(defun webapi-lib-check (id)
  (declare (type u64 id))
  (let ((i (sext 32 (wrap 32 id))))
    (declare (type (signed-byte 64) i))
    (cond ((<= i 0) +webapi-error-invalid-lib-context-id+)
          ((or (> i +webapi-libs+) (= (aref *webapi-lib-pool* (- i 1)) 0)) +webapi-error-lib-context-not-found+)
          (t 0))))

(defun webapi-req-of (id)
  (declare (type u64 id))
  (if (and (>= id +webapi-request-id+) (< id (+ +webapi-request-id+ +webapi-requests+))
           (/= (aref *webapi-req* (- id +webapi-request-id+)) 0))
      (- id +webapi-request-id+)
      +webapi-requests+))

(defun webapi-handle-of (lib h)
  (declare (type u64 lib h))
  (let ((i (wrap 32 (- (wrap 32 h) 1))))
    (declare (type u64 i))
    (if (and (< i +webapi-handles+) (/= (aref *webapi-push-lib* i) 0) (= (aref *webapi-push-lib* i) (wrap 32 lib)))
        i
        +webapi-handles+)))

(defun webapi-next-id ()
  (setq *webapi-push-ids* (+ (wrap 31 *webapi-push-ids*) 1))
  *webapi-push-ids*)

(defun webapi-init (pool)
  (declare (type u64 pool))
  (let ((free (webapi2-free-slot *webapi-lib-pool* +webapi-libs+)))
    (declare (type u64 free))
    (if (or (= free +webapi-libs+) (> pool (- #xFFFFFFFFFFFFFFFF #x3FFF)))
        +webapi-error-invalid-argument+
        (progn (setf (aref *webapi-lib-pool* free) (logior 1 (logand (+ pool #x3FFF) (lognot #x3FFF))))
               (+ free 1)))))

(defun webapi-new-req (out)
  (declare (type u64 out))
  (let ((free (webapi2-free-slot *webapi-req* +webapi-requests+)))
    (declare (type u64 free))
    (cond ((or (= out 0) (= free +webapi-requests+)) +webapi-error-invalid-argument+)
          (t (setf (aref *webapi-req* free) 1)
             (mem-write 64 out (+ +webapi-request-id+ free) :le)
             0))))

(defhle "libSceNpWebApi" "sceNpWebApiInitialize" :ret :i32 :args ((lib-http-ctx-id :i32) (pool-size :usize))
  (webapi-init pool-size))
(defhle "libSceNpWebApi" "sceNpWebApiInitializeForPresence" :ret :i32 :args ((lib-http-ctx-id :i32) (pool-size :usize))
  (webapi-init pool-size))
(defhle "libSceNpWebApi" "sceNpWebApiVshInitialize" :ret :i32 :args ((lib-http-ctx-id :i32) (pool-size :usize))
  (webapi-init pool-size))
(defhle "libSceNpWebApi" "sceNpWebApiTerminate" :ret :i32 :args ((lib-ctx-id :i32))
  (let ((e (webapi-lib-check lib-ctx-id)))
    (if (/= e 0)
        e
        (progn (setf (aref *webapi-lib-pool* (- (wrap 32 lib-ctx-id) 1)) 0)
               (dotimes (i +webapi-handles+)
                 (when (= (aref *webapi-push-lib* i) (wrap 32 lib-ctx-id)) (setf (aref *webapi-push-lib* i) 0)))
               0))))
(defhle "libSceNpWebApi" "sceNpWebApiCreateContext" :ret :i32 :args ((lib-ctx-id :i32) (online-id :addr))
  (let ((e (webapi-lib-check lib-ctx-id)) (free (webapi2-free-slot *webapi-user* +webapi-users+)))
    (declare (type u64 e free))
    (cond ((/= e 0) e)
          ((= free +webapi-users+) +webapi-error-invalid-argument+)
          (t (setf (aref *webapi-user* free) (wrap 32 lib-ctx-id)) (+ free 1)))))
(defhle "libSceNpWebApi" "sceNpWebApiCreateContextA" :ret :i32 :args ((lib-ctx-id :i32) (user-id :i32))
  (let ((e (webapi-lib-check lib-ctx-id)) (free (webapi2-free-slot *webapi-user* +webapi-users+)))
    (declare (type u64 e free))
    (cond ((/= e 0) e)
          ((= free +webapi-users+) +webapi-error-invalid-argument+)
          (t (setf (aref *webapi-user* free) (wrap 32 lib-ctx-id)) (+ free 1)))))
(defhle "libSceNpWebApi" "sceNpWebApiDeleteContext" :ret :i32 :args ((title-user-ctx-id :i32))
  (let ((u (wrap 32 title-user-ctx-id)))
    (when (and (>= u 1) (<= u +webapi-users+)) (setf (aref *webapi-user* (- u 1)) 0)))
  0)
(defhle "libSceNpWebApi" "sceNpWebApiCreateHandle" :ret :i32 :args ((lib-ctx-id :i32))
  (let ((e (webapi-lib-check lib-ctx-id)) (free (webapi2-free-slot *webapi-push-lib* +webapi-handles+)))
    (declare (type u64 e free))
    (cond ((/= e 0) e)
          ((= free +webapi-handles+) +webapi-error-invalid-argument+)
          (t (setf (aref *webapi-push-lib* free) (wrap 32 lib-ctx-id)) (+ free 1)))))
(defhle "libSceNpWebApi" "sceNpWebApiDeleteHandle" :ret :i32 :args ((lib-ctx-id :i32) (handle-id :i32))
  (let ((e (webapi-lib-check lib-ctx-id)) (i (webapi-handle-of lib-ctx-id handle-id)))
    (cond ((/= e 0) e)
          ((= i +webapi-handles+) +webapi-error-invalid-handle+)
          (t (setf (aref *webapi-push-lib* i) 0) 0))))
(defhle "libSceNpWebApi" "sceNpWebApiAbortHandle" :ret :i32 :args ((lib-ctx-id :i32) (handle-id :i32))
  (let ((e (webapi-lib-check lib-ctx-id)))
    (cond ((/= e 0) e)
          ((= (webapi-handle-of lib-ctx-id handle-id) +webapi-handles+) +webapi-error-invalid-handle+)
          (t 0))))
(defhle "libSceNpWebApi" "sceNpWebApiCreateRequest" :ret :i32 :args ((title-user-ctx-id :i32) (api-group :addr) (path :addr) (method :i32) (content-parameter :addr) (request-id :addr))
  (webapi-new-req request-id))
(defhle "libSceNpWebApi" "sceNpWebApiCreateMultipartRequest" :ret :i32 :args ((title-user-ctx-id :i32) (api-group :addr) (path :addr) (method :i32) (request-id :addr))
  (webapi-new-req request-id))
(defhle "libSceNpWebApi" "sceNpWebApiDeleteRequest" :ret :i32 :args ((request-id :i64))
  (let ((s (webapi-req-of request-id)))
    (unless (= s +webapi-requests+) (setf (aref *webapi-req* s) 0)))
  0)
(defhle "libSceNpWebApi" "sceNpWebApiAbortRequest" :ret :i32 :args ((request-id :i64))
  (if (= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+ 0))
(defhle "libSceNpWebApi" "sceNpWebApiAddHttpRequestHeader" :ret :i32 :args ((request-id :i64) (field-name :addr) (value :addr))
  (cond ((or (= field-name 0) (= value 0)) +webapi-error-invalid-argument+)
        ((= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+)
        (t 0)))
(defhle "libSceNpWebApi" "sceNpWebApiAddMultipartPart" :ret :i32 :args ((request-id :i64) (parameter :addr) (part-index :addr))
  (cond ((= parameter 0) +webapi-error-invalid-argument+)
        ((= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+)
        (t (when (/= part-index 0) (mem-write 32 part-index 0 :le)) 0)))
(defhle "libSceNpWebApi" "sceNpWebApiSetMultipartContentType" :ret :i32 :args ((request-id :i64) (type-name :addr) (boundary :addr))
  (cond ((= type-name 0) +webapi-error-invalid-argument+)
        ((= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+)
        (t 0)))
(defhle "libSceNpWebApi" "sceNpWebApiSendRequest" :ret :i32 :args ((request-id :i64) (data :addr) (data-size :usize))
  (if (= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+ +webapi-error-not-signed-in+))
(defhle "libSceNpWebApi" "sceNpWebApiSendRequest2" :ret :i32 :args ((request-id :i64) (data :addr) (data-size :usize) (response-information :addr))
  (if (= (webapi-req-of request-id) +webapi-requests+)
      +webapi-error-request-not-found+
      (progn (when (/= response-information 0) (mem-write 32 response-information 0 :le))
             +webapi-error-not-signed-in+)))
(defhle "libSceNpWebApi" "sceNpWebApiSendMultipartRequest" :ret :i32 :args ((request-id :i64) (part-index :i32) (data :addr) (data-size :usize))
  (if (= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+ +webapi-error-not-signed-in+))
(defhle "libSceNpWebApi" "sceNpWebApiSendMultipartRequest2" :ret :i32 :args ((request-id :i64) (part-index :i32) (data :addr) (data-size :usize) (response-information :addr))
  (if (= (webapi-req-of request-id) +webapi-requests+)
      +webapi-error-request-not-found+
      (progn (when (/= response-information 0) (mem-write 32 response-information 0 :le))
             +webapi-error-not-signed-in+)))
(defhle "libSceNpWebApi" "sceNpWebApiReadData" :ret :i32 :args ((request-id :i64) (data :addr) (size :usize))
  (cond ((or (= data 0) (= size 0)) +webapi-error-invalid-argument+)
        ((= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+)
        (t 0)))
(defhle "libSceNpWebApi" "sceNpWebApiGetHttpStatusCode" :ret :i32 :args ((request-id :i64) (status-code :addr))
  (cond ((= status-code 0) +webapi-error-invalid-argument+)
        ((= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+)
        (t (mem-write 32 status-code 0 :le) +webapi-error-not-signed-in+)))
(defhle "libSceNpWebApi" "sceNpWebApiGetHttpResponseHeaderValueLength" :ret :i32 :args ((request-id :i64) (field-name :addr) (value-length :addr))
  (cond ((or (= field-name 0) (= value-length 0)) +webapi-error-invalid-argument+)
        ((= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+)
        (t (mem-write 64 value-length 0 :le) 0)))
(defhle "libSceNpWebApi" "sceNpWebApiGetHttpResponseHeaderValue" :ret :i32 :args ((request-id :i64) (field-name :addr) (value :addr) (value-size :usize))
  (cond ((or (= field-name 0) (= value 0) (= value-size 0)) +webapi-error-invalid-argument+)
        ((= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+)
        (t (mem-write 8 value 0) 0)))
(defhle "libSceNpWebApi" "sceNpWebApiGetMemoryPoolStats" :ret :i32 :args ((lib-ctx-id :i32) (stats :addr))
  (let ((e (webapi-lib-check lib-ctx-id)))
    (cond ((= stats 0) +webapi-error-invalid-argument+)
          ((/= e 0) e)
          (t (guest-zero (wrap 32 stats) 32)
             (mem-write 64 stats (logand (aref *webapi-lib-pool* (- (wrap 32 lib-ctx-id) 1)) (lognot 1)) :le)
             0))))
(defhle "libSceNpWebApi" "sceNpWebApiGetConnectionStats" :ret :i32 :args ((title-user-ctx-id :i32) (target :addr) (result :addr))
  (if (= result 0) +webapi-error-invalid-argument+ (progn (guest-zero (wrap 32 result) 16) 0)))
(defhle "libSceNpWebApi" "sceNpWebApiClearUnusedConnection" :ret :i32 :args ((title-user-ctx-id :i32) (target :addr) (keep :bool)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiClearAllUnusedConnection" :ret :i32 :args ((title-user-ctx-id :i32) (keep :bool)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiSetMaxConnection" :ret :i32 :args ((lib-ctx-id :i32) (max-connection :i32))
  (let ((e (webapi-lib-check lib-ctx-id)))
    (cond ((/= e 0) e) ((<= (sext 32 (wrap 32 max-connection)) 0) +webapi-error-invalid-argument+) (t 0))))
(defhle "libSceNpWebApi" "sceNpWebApiSetHandleTimeout" :ret :i32 :args ((lib-ctx-id :i32) (handle-id :i32) (timeout :u32))
  (let ((e (webapi-lib-check lib-ctx-id)))
    (cond ((/= e 0) e) ((= (webapi-handle-of lib-ctx-id handle-id) +webapi-handles+) +webapi-error-invalid-handle+) (t 0))))
(defhle "libSceNpWebApi" "sceNpWebApiSetRequestTimeout" :ret :i32 :args ((request-id :i64) (timeout :u32))
  (if (= (webapi-req-of request-id) +webapi-requests+) +webapi-error-request-not-found+ 0))
(defhle "libSceNpWebApi" "sceNpWebApiCheckTimeout" :ret :void :args () 0)
(defhle "libSceNpWebApi" "sceNpWebApiCreatePushEventFilter" :ret :i32 :args ((lib-ctx-id :i32) (filter-param :addr) (filter-param-num :usize))
  (let ((e (webapi-lib-check lib-ctx-id))) (if (/= e 0) e (webapi-next-id))))
(defhle "libSceNpWebApi" "sceNpWebApiDeletePushEventFilter" :ret :i32 :args ((lib-ctx-id :i32) (filter-id :i32)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiCreateExtdPushEventFilter" :ret :i32 :args ((lib-ctx-id :i32) (handle-id :i32) (np-service-name :addr) (np-service-label :u32) (filter-param :addr) (filter-param-num :usize))
  (let ((e (webapi-lib-check lib-ctx-id)))
    (cond ((/= e 0) e)
          ((= (webapi-handle-of lib-ctx-id handle-id) +webapi-handles+) +webapi-error-invalid-handle+)
          (t (webapi-next-id)))))
(defhle "libSceNpWebApi" "sceNpWebApiDeleteExtdPushEventFilter" :ret :i32 :args ((lib-ctx-id :i32) (filter-id :i32)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiCreateServicePushEventFilter" :ret :i32 :args ((lib-ctx-id :i32) (handle-id :i32) (np-service-name :addr) (np-service-label :u32) (filter-param :addr) (filter-param-num :usize))
  (let ((e (webapi-lib-check lib-ctx-id)))
    (cond ((/= e 0) e)
          ((= (webapi-handle-of lib-ctx-id handle-id) +webapi-handles+) +webapi-error-invalid-handle+)
          (t (webapi-next-id)))))
(defhle "libSceNpWebApi" "sceNpWebApiDeleteServicePushEventFilter" :ret :i32 :args ((lib-ctx-id :i32) (filter-id :i32)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiRegisterPushEventCallback" :ret :i32 :args ((title-user-ctx-id :i32) (filter-id :i32) (callback :addr) (user-arg :addr))
  (if (= callback 0) +webapi-error-invalid-argument+ (webapi-next-id)))
(defhle "libSceNpWebApi" "sceNpWebApiUnregisterPushEventCallback" :ret :i32 :args ((title-user-ctx-id :i32) (callback-id :i32)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiRegisterExtdPushEventCallback" :ret :i32 :args ((title-user-ctx-id :i32) (filter-id :i32) (callback :addr) (user-arg :addr))
  (if (= callback 0) +webapi-error-invalid-argument+ (webapi-next-id)))
(defhle "libSceNpWebApi" "sceNpWebApiRegisterExtdPushEventCallbackA" :ret :i32 :args ((title-user-ctx-id :i32) (filter-id :i32) (callback :addr) (user-arg :addr))
  (if (= callback 0) +webapi-error-invalid-argument+ (webapi-next-id)))
(defhle "libSceNpWebApi" "sceNpWebApiUnregisterExtdPushEventCallback" :ret :i32 :args ((title-user-ctx-id :i32) (callback-id :i32)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiRegisterServicePushEventCallback" :ret :i32 :args ((title-user-ctx-id :i32) (filter-id :i32) (callback :addr) (user-arg :addr))
  (if (= callback 0) +webapi-error-invalid-argument+ (webapi-next-id)))
(defhle "libSceNpWebApi" "sceNpWebApiUnregisterServicePushEventCallback" :ret :i32 :args ((title-user-ctx-id :i32) (callback-id :i32)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiRegisterNotificationCallback" :ret :i32 :args ((title-user-ctx-id :i32) (callback :addr) (user-arg :addr))
  (if (= callback 0) +webapi-error-invalid-argument+ 0))
(defhle "libSceNpWebApi" "sceNpWebApiUnregisterNotificationCallback" :ret :i32 :args ((title-user-ctx-id :i32)) 0)
(defhle "libSceNpWebApi" "sceNpWebApiUtilityParseNpId" :ret :i32 :args ((json-np-id :addr) (np-id :addr))
  (if (or (= json-np-id 0) (= np-id 0))
      +webapi-error-invalid-argument+
      (progn (guest-zero (wrap 32 np-id) 36) 0)))
(defhle "libSceNpWebApi" "sceNpWebApiGetErrorCode" :ret :i32 :args ((http-status :i32) (json :addr) (length :usize))
  +webapi-error-not-signed-in+)

;;; ---- libSceRemoteplay ---------------------------------------------------------------------------

(defconstant +remoteplay-error-invalid-arg+ #x80FC0001)
(defconstant +remoteplay-error-already-initialized+ #x80FC0003)
(defconstant +remoteplay-error-not-initialized+ #x80FC0004)
(defconstant +remoteplay-min-heap+ #x1800)
(defconstant +remoteplay-disconnected+ 0)
(declaim (type u32 *remoteplay-up*))
(defparameter *remoteplay-up* 0)

;; (heap heapSize): a heap given must hold #x1800 bytes
(defhle "libSceRemoteplay" "sceRemoteplayInitialize" :ret :i32 :args ((heap :addr) (size :usize))
  (cond ((= *remoteplay-up* 1) +remoteplay-error-already-initialized+)
        ((and (/= heap 0) (< size +remoteplay-min-heap+)) +remoteplay-error-invalid-arg+)
        (t (setq *remoteplay-up* 1) 0)))
;; (userId *status): disconnected
(defhle "libSceRemoteplay" "sceRemoteplayGetConnectionStatus" :ret :i32 :args ((user :i32) (status :addr))
  (cond ((= *remoteplay-up* 0) +remoteplay-error-not-initialized+)
        ((= status 0) +remoteplay-error-invalid-arg+)
        (t (mem-write 32 status +remoteplay-disconnected+ :le) 0)))
(defhle "libSceRemoteplay" "sceRemoteplayTerminate" :ret :i32 :args ()
  (if (= *remoteplay-up* 0) +remoteplay-error-not-initialized+ (progn (setq *remoteplay-up* 0) 0)))
