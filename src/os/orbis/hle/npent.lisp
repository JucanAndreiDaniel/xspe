;;;; npent.lisp - libSceNpEntitlementAccess for an offline console: the game is the full one, no add-on or service entitlement.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The SKU is the full game (SKU_FLAG_FULL 3). No add-on is installed:
;;;; the add-on list is empty, an add-on's information and an
;;;; entitlement's key NO_ENTITLEMENT. Requests to PSN are made and kept
;;;; (ids from 1, 32 at most: OUT_OF_MEMORY past that) and come back at
;;;; once: a list empty (its result 0, no hits, both offsets -1), one
;;;; entitlement's information or a consumption NO_ENTITLEMENT. A poll of
;;;; a request of another kind is PARAMETER. As [KYTYPS5]
;;;; src/libs/libNpEntitlementAccess.cpp (the model, the layouts, the
;;;; checks) and [ANYPS5] core/libs/prx/libSceNpEntitlementAccess
;;;; (Export.cpp: the service calls' arguments).
;;;;
;;;; Layouts: a unified label is char[17] + 3 pad (20 bytes), a service
;;;; label char[7] + 13 (20); SceNpEntitlementAccessTransactionId char[65]
;;;; + 7 (72); the add-on information {label, packageType u32, downloadStatus
;;;; u32} (28); a unified or service entitlement's information 64 bytes;
;;;; SceNpEntitlementAccessRequestEntitlementInfoListParam {size u64 (32),
;;;; entitlementType u32 at 8, offset s32 12, limit s32 16, sort u32 20,
;;;; direction u32 24, packageType u32 28}.

(in-package :os.orbis)

(defconstant +npent-error-not-initialized+ #x817D0001)
(defconstant +npent-error-parameter+ #x817D0002)
(defconstant +npent-error-no-entitlement+ #x817D0007)
(defconstant +npent-error-out-of-memory+ #x817D0010)
(defconstant +npent-error-request-not-found+ #x817D0015)
(defconstant +npent-sku-full+ 3)
(defconstant +npent-requests+ 32)
;; the kinds of request
(defconstant +npent-unified-info+ 1)
(defconstant +npent-unified-list+ 2)
(defconstant +npent-service-list+ 3)
(defconstant +npent-consume-unified+ 4)
(defconstant +npent-service-info+ 5)
(defconstant +npent-consume-service+ 6)
(defconstant +npent-consumable-info+ 7)

(declaim (type (simple-array u64 (32)) *npent-req-id* *npent-req-kind* *npent-req-result*))
(defparameter *npent-req-id* (make-array 32 :element-type 'u64 :initial-element 0))     ; 0 free
(defparameter *npent-req-kind* (make-array 32 :element-type 'u64 :initial-element 0))
(defparameter *npent-req-result* (make-array 32 :element-type 'u64 :initial-element 0))
(defparameter *npent-up* 0)
(defparameter *npent-next-id* 1)
(defparameter *npent-next-tx* 1)
(declaim (type u64 *npent-up* *npent-next-id* *npent-next-tx*))

(defun npent-req-of (id)
  "request ID's slot, or +npent-requests+"
  (declare (type u64 id))
  (let ((r +npent-requests+))
    (declare (type u64 r))
    (dotimes (i +npent-requests+) (when (and (/= id 0) (= (aref *npent-req-id* i) id)) (setq r i)))
    r))

(defun npent-request (kind result out)
  "a new request of KIND whose answer is RESULT, its id at OUT -> 0 or the error"
  (declare (type u64 kind result out))
  (let ((free +npent-requests+))
    (declare (type u64 free))
    (dotimes (i +npent-requests+) (when (and (= free +npent-requests+) (= (aref *npent-req-id* i) 0)) (setq free i)))
    (cond ((= *npent-up* 0) +npent-error-not-initialized+)
          ((= out 0) +npent-error-parameter+)
          ((= free +npent-requests+) +npent-error-out-of-memory+)
          (t (setf (aref *npent-req-id* free) *npent-next-id* (aref *npent-req-kind* free) kind
                   (aref *npent-req-result* free) result)
             (mem-write 64 out *npent-next-id* :le)
             (setq *npent-next-id* (+ *npent-next-id* 1))
             0))))

(defun npent-poll (id kind result)
  "request ID's answer at RESULT -> 0 or the error (another KIND is PARAMETER)"
  (declare (type u64 id kind result))
  (let ((r (npent-req-of id)))
    (cond ((= *npent-up* 0) +npent-error-not-initialized+)
          ((= result 0) +npent-error-parameter+)
          ((= r +npent-requests+) +npent-error-request-not-found+)
          ((/= (aref *npent-req-kind* r) kind) +npent-error-parameter+)
          (t (mem-write 32 result (aref *npent-req-result* r) :le) 0))))

;; (*initParam *bootParam): the boot parameter (32 bytes) cleared
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessInitialize" :ret :i32 :args ((init :addr) (boot :addr))
  (if (or (= init 0) (= boot 0))
      +npent-error-parameter+
      (progn (guest-zero (wrap 32 boot) 32) (setq *npent-up* 1) 0)))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessGetSkuFlag" :ret :i32 :args ((out :addr))
  (if (= out 0) +npent-error-parameter+ (progn (mem-write 32 out +npent-sku-full+ :le) 0)))
;; (*transactionId): 64 hex digits of a counter, its NUL, the padding cleared
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessGenerateTransactionId" :ret :i32 :args ((out :addr))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= out 0) +npent-error-parameter+)
        (t (guest-zero (wrap 32 out) 72)
           (dotimes (i 64)
             (let ((d (if (< i 48) 0 (logand (ash *npent-next-tx* (- (* 4 (- 63 i)))) 15))))
               (mem-write 8 (+ out i) (if (< d 10) (+ 48 d) (+ 87 d)))))
           (setq *npent-next-tx* (+ *npent-next-tx* 1))
           0)))

;;; add-ons: (serviceLabel *list listNum *hitNum), (serviceLabel *label *info), (serviceLabel *label *key)
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessGetAddcontEntitlementInfoList" :ret :i32 :args ((label :u32) (list :addr) (n :u32) (hits :addr))
  (if (or (= hits 0) (and (= list 0) (/= (wrap 32 n) 0)))
      +npent-error-parameter+
      (progn (mem-write 32 hits 0 :le) 0)))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessGetAddcontEntitlementInfo" :ret :i32 :args ((label :u32) (ent :addr) (info :addr))
  (if (or (= ent 0) (= info 0))
      +npent-error-parameter+
      (progn (guest-zero (wrap 32 info) 28) +npent-error-no-entitlement+)))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessGetEntitlementKey" :ret :i32 :args ((label :u32) (ent :addr) (key :addr))
  (if (or (= ent 0) (= key 0)) +npent-error-parameter+ +npent-error-no-entitlement+))

;;; lists: (user serviceLabel *labels labelNum *param *requestId); a unified list's entitlement type is
;;; 2 and its package type 0 or 4..6, a service list's 1 and 0; offset not negative, limit 1..100, sort
;;; 0..1, direction 0..2

(defun npent-list-request (kind labels n param out)
  (declare (type u64 kind labels n param out))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((or (= param 0) (= out 0) (and (= labels 0) (/= (wrap 32 n) 0))) +npent-error-parameter+)
        ((let ((type (mem-read 32 (+ param 8) :le)) (off (mem-read 32 (+ param 12) :le))
               (lim (mem-read 32 (+ param 16) :le)) (pk (mem-read 32 (+ param 28) :le)))
           (or (/= (mem-read 64 param :le) 32) (logbitp 31 off) (logbitp 31 lim) (< lim 1) (> lim 100)
               (> (mem-read 32 (+ param 20) :le) 1) (> (mem-read 32 (+ param 24) :le) 2)
               (if (= kind +npent-unified-list+)
                   (or (/= type 2) (and (/= pk 0) (or (< pk 4) (> pk 6))))
                   (or (/= type 1) (/= pk 0)))))
         +npent-error-parameter+)
        (t (npent-request kind 0 out))))

(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessRequestUnifiedEntitlementInfoList" :ret :i32 :args ((user :i32) (label :u32) (labels :addr) (n :u32) (param :addr) (out :addr))
  (npent-list-request +npent-unified-list+ labels n param out))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessRequestServiceEntitlementInfoList" :ret :i32 :args ((user :i32) (label :u32) (labels :addr) (n :u32) (param :addr) (out :addr))
  (npent-list-request +npent-service-list+ labels n param out))

;;; (requestId *result *list listNum *hitNum *nextOffset *previousOffset)
(defun npent-poll-list (id kind result list n hits next prev)
  (declare (type u64 id kind result list n hits next prev))
  (progn
    (cond ((= *npent-up* 0) +npent-error-not-initialized+)
          ((or (= result 0) (= hits 0) (= next 0) (= prev 0) (and (= list 0) (/= (wrap 32 n) 0)))
           +npent-error-parameter+)
          (t (let ((e (npent-poll id kind result)))
               (when (= e 0)
                 (mem-write 32 hits 0 :le) (mem-write 32 next #xFFFFFFFF :le) (mem-write 32 prev #xFFFFFFFF :le))
               e)))))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessPollUnifiedEntitlementInfoList" :ret :i32 :args ((id :i64) (result :addr) (list :addr) (n :u32) (hits :addr) (next :addr) (third-result :addr))
  (npent-poll-list id +npent-unified-list+ result list n hits next (stack-arg 0)))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessPollServiceEntitlementInfoList" :ret :i32 :args ((id :i64) (result :addr) (list :addr) (n :u32) (hits :addr) (next :addr) (third-result :addr))
  (npent-poll-list id +npent-service-list+ result list n hits next (stack-arg 0)))

;;; one entitlement: (user serviceLabel *label *requestId), its poll (requestId *result *info)
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessRequestUnifiedEntitlementInfo" :ret :i32 :args ((user :i32) (label :u32) (ent :addr) (out :addr))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= ent 0) +npent-error-parameter+)
        (t (npent-request +npent-unified-info+ +npent-error-no-entitlement+ out))))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessRequestServiceEntitlementInfo" :ret :i32 :args ((user :i32) (label :u32) (ent :addr) (out :addr))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= ent 0) +npent-error-parameter+)
        (t (npent-request +npent-service-info+ +npent-error-no-entitlement+ out))))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessPollUnifiedEntitlementInfo" :ret :i32 :args ((id :i64) (result :addr) (info :addr))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= info 0) +npent-error-parameter+)
        (t (npent-poll id +npent-unified-info+ result))))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessPollServiceEntitlementInfo" :ret :i32 :args ((id :i64) (result :addr) (info :addr))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= info 0) +npent-error-parameter+)
        (t (npent-poll id +npent-service-info+ result))))

;;; consumption: (user serviceLabel *label *transactionId useCount *requestId); its poll (requestId
;;; *result *useLimit), the limit written only for a consumption that worked (never here)
(defun npent-consume (kind ent tx count out)
  (declare (type u64 kind ent tx count out))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((or (= ent 0) (= tx 0) (= (wrap 32 count) 0) (logbitp 31 count)) +npent-error-parameter+)
        (t (npent-request kind +npent-error-no-entitlement+ out))))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessRequestConsumeUnifiedEntitlement" :ret :i32 :args ((user :i32) (label :u32) (ent :addr) (tx :addr) (count :i32) (out :addr))
  (npent-consume +npent-consume-unified+ ent tx count out))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessRequestConsumeServiceEntitlement" :ret :i32 :args ((user :i32) (label :u32) (ent :addr) (tx :addr) (count :i32) (out :addr))
  (npent-consume +npent-consume-service+ ent tx count out))
;; a consumption of either kind
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessPollConsumeEntitlement" :ret :i32 :args ((id :i64) (result :addr) (limit :addr))
  (let ((r (npent-req-of id)))
    (cond ((= *npent-up* 0) +npent-error-not-initialized+)
          ((or (= limit 0) (= result 0)) +npent-error-parameter+)
          ((= r +npent-requests+) +npent-error-request-not-found+)
          (t (npent-poll id (if (= (aref *npent-req-kind* r) +npent-consume-service+) +npent-consume-service+ +npent-consume-unified+)
                         result)))))

;; (requestId): the answer is there at once, so an abort has nothing to stop
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessAbortRequest" :ret :i32 :args ((id :i64))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= (npent-req-of id) +npent-requests+) +npent-error-request-not-found+)
        (t 0)))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessDeleteRequest" :ret :i32 :args ((id :i64))
  (let ((r (npent-req-of id)))
    (cond ((= *npent-up* 0) +npent-error-not-initialized+)
          ((= r +npent-requests+) +npent-error-request-not-found+)
          (t (setf (aref *npent-req-id* r) 0) 0))))

;; (*flag): the game is no trial ([KYTYPS5] src/libs/libNpEntitlementAccess.cpp, GAME_TRIALS_FLAG_OFF)
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessGetGameTrialsFlag" :ret :i32 :args ((flag :addr))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= flag 0) +npent-error-parameter+)
        (t (mem-write 32 flag 0 :le) 0)))
;; eDXKe9FndlE, a function of no known name: (*u32) gets 2, as [KYTYPS5] answers it
;; (NpEntitlementAccessPftUnknowneDXKe9FndlE, its own guess: *unverified*)
(defhle "libSceNpEntitlementAccess" "#eDXKe9FndlE" :ret :i32 :args ((state :addr))
  (if (= state 0) +npent-error-parameter+ (progn (mem-write 32 state 2 :le) 0)))

;; individual user add-on queries and consumable entitlement requests (no add-ons or consumables offline)
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessGetAddcontEntitlementInfoIndividual" :ret :i32 :args ((user-id :i32) (service-label :u32) (entitlement-label :addr) (info :addr))
  (if (or (= entitlement-label 0) (= info 0))
      +npent-error-parameter+
      (progn (guest-zero (wrap 32 info) 28) +npent-error-no-entitlement+)))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessGetAddcontEntitlementInfoListIndividual" :ret :i32 :args ((user-id :i32) (service-label :u32) (list :addr) (list-num :u32) (hit-num :addr))
  (if (or (= hit-num 0) (and (= list 0) (/= (wrap 32 list-num) 0)))
      +npent-error-parameter+
      (progn (mem-write 32 hit-num 0 :le) 0)))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessRequestConsumableEntitlementInfo" :ret :i32 :args ((user-id :i32) (service-label :u32) (entitlement-label :addr) (request-id :addr))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= entitlement-label 0) +npent-error-parameter+)
        (t (npent-request +npent-consumable-info+ +npent-error-no-entitlement+ request-id))))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessPollConsumableEntitlementInfo" :ret :i32 :args ((request-id :i64) (result :addr) (info :addr))
  (cond ((= *npent-up* 0) +npent-error-not-initialized+)
        ((= info 0) +npent-error-parameter+)
        (t (npent-poll request-id +npent-consumable-info+ result))))
(defhle "libSceNpEntitlementAccess" "sceNpEntitlementAccessRequestConsumeEntitlement" :ret :i32 :args ((user-id :i32) (service-label :u32) (entitlement-label :addr) (transaction-id :addr) (use-count :i32) (request-id :addr))
  (npent-consume +npent-consume-unified+ entitlement-label transaction-id use-count request-id))
