;;;; netctl.lisp - libSceNetCtl's state, results and callbacks, its IPC forms; libSceNetCtlAp; offline.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The console is offline (scenet.lisp): the state is DISCONNECTED (0), for IPv4 and IPv6, and the
;;;; calls that need an address are NOT_CONNECTED. A call other than GetInfo and GetNatInfo needs
;;;; sceNetCtlInit first (NOT_INITIALIZED, #x80412101). Callbacks: four tables of 8 (the game's, IPv6,
;;;; NpToolkit's, the libraries'), a callback id its index; a check calls each callback of its table (the
;;;; game's: and the IPv6 table's) once with the event DISCONNECTED (1), the next checks not again until
;;;; the state changes, which it does not here: callback (event, arg). A result of the events
;;;; DISCONNECT_REQ_FINISHED (2) and IPOBTAINED (3) is refused (#x8041210F); DISCONNECTED's is 0.
;;;; The access point calls (ApRp*) answer 0. libSceNetCtlAp: its own init, 8 callbacks never called
;;;; (no event), the state STOPPED (0), info and connection info NOT_STARTED (#x8041298F) after their
;;;; size checks (152 and 184 bytes). Facts: [ANYPS5] core/libs/prx/libSceNetCtl/Export.cpp and
;;;; libSceNetCtlAp/Export.cpp (codes, checks, states, sizes); [KYTYPS5] src/libs/network.cpp.

(in-package :os.orbis)

(defconstant +netctl-not-init+ #x80412101)
(defconstant +netctl-callback-max+ #x80412103)
(defconstant +netctl-id-not-found+ #x80412104)
(defconstant +netctl-invalid-id+ #x80412105)
(defconstant +netctl-event-refused+ #x8041210F)

;; the tables: 0 the game's, 1 IPv6, 2 NpToolkit's, 3 the libraries'; 8 slots each
(declaim (type (simple-array u64 (32)) *netctl-cb* *netctl-cb-arg* *netctl-cb-last*))
(defparameter *netctl-cb* (make-array 32 :element-type 'u64 :initial-element 0))
(defparameter *netctl-cb-arg* (make-array 32 :element-type 'u64 :initial-element 0))
(defparameter *netctl-cb-last* (make-array 32 :element-type 'u64 :initial-element 0))

(defmacro with-netctl (&body body) `(if (= *netctl-inited* 0) +netctl-not-init+ (progn ,@body)))

(defun netctl-register (tab fn arg cid)
  (declare (type u64 tab fn arg cid))
  (with-netctl
    (if (or (= fn 0) (= cid 0))
        +netctl-error-invalid-addr+
        (let ((free 8))
          (declare (type u64 free))
          (dotimes (i 8) (when (and (= free 8) (= (aref *netctl-cb* (+ (* tab 8) i)) 0)) (setq free i)))
          (if (= free 8)
              +netctl-callback-max+
              (let ((k (+ (* tab 8) free)))
                (setf (aref *netctl-cb* k) fn (aref *netctl-cb-arg* k) arg (aref *netctl-cb-last* k) 0)
                (mem-write 32 cid free :le)
                0))))))
(defun netctl-unregister (tab cid)
  (declare (type u64 tab cid))
  (with-netctl
    (cond ((>= (wrap 32 cid) 8) +netctl-invalid-id+)
          ((= (aref *netctl-cb* (+ (* tab 8) cid)) 0) +netctl-id-not-found+)
          (t (setf (aref *netctl-cb* (+ (* tab 8) cid)) 0) 0))))
(defun netctl-deliver (tab)
  "each callback of table TAB not told yet: called with DISCONNECTED"
  (declare (type u64 tab))
  (dotimes (i 8)
    (let ((k (+ (* tab 8) i)))
      (when (and (/= (aref *netctl-cb* k) 0) (/= (aref *netctl-cb-last* k) 1))
        (setf (aref *netctl-cb-last* k) 1)
        (guest-call (aref *netctl-cb* k) 1 (aref *netctl-cb-arg* k) 0 0))))
  nil)
(defun netctl-check (tab v6)
  (declare (type u64 tab v6))
  (with-netctl (netctl-deliver tab) (when (= v6 1) (netctl-deliver 1)) 0))

(defmacro defnetctl-callbacks (tab check register unregister)
  `(progn
     ,@(when check `((defhle "libSceNetCtl" ,check () (netctl-check ,tab ,(if (= tab 0) 1 0)))))
     ,@(mapcar (lambda (n) `(defhle "libSceNetCtl" ,n (fn arg cid) (netctl-register ,tab fn arg cid))) register)
     ,@(mapcar (lambda (n) `(defhle "libSceNetCtl" ,n (cid) (netctl-unregister ,tab cid))) unregister)))
(defnetctl-callbacks 0 "sceNetCtlCheckCallback" ("sceNetCtlRegisterCallback" "sceNetCtlRegisterCallbackIpcInt")
  ("sceNetCtlUnregisterCallback" "sceNetCtlUnregisterCallbackIpcInt"))
(defnetctl-callbacks 1 nil ("sceNetCtlRegisterCallbackV6" "sceNetCtlRegisterCallbackV6IpcInt")
  ("sceNetCtlUnregisterCallbackV6" "sceNetCtlUnregisterCallbackV6IpcInt"))
(defnetctl-callbacks 2 "sceNetCtlCheckCallbackForNpToolkit" ("sceNetCtlRegisterCallbackForNpToolkit")
  ("sceNetCtlUnregisterCallbackForNpToolkit"))
(defnetctl-callbacks 3 "sceNetCtlCheckCallbackForLibIpcInt" ("sceNetCtlRegisterCallbackForLibIpcInt")
  ("sceNetCtlUnregisterCallbackForLibIpcInt"))

;;; ---- state and results -----------------------------------------------------------------------------

(defun netctl-state (out)
  (declare (type u64 out))
  (with-netctl (if (= out 0) +netctl-error-invalid-addr+ (progn (mem-write 32 out 0 :le) 0))))
(defhle "libSceNetCtl" "sceNetCtlGetState" :ret :i32 :args ((out :addr)) (netctl-state out))
(defhle "libSceNetCtl" "sceNetCtlGetStateIpcInt" :ret :i32 :args ((out :addr)) (netctl-state out))
(defhle "libSceNetCtl" "sceNetCtlGetStateV6" :ret :i32 :args ((out :addr)) (netctl-state out))
(defhle "libSceNetCtl" "sceNetCtlGetStateV6IpcInt" :ret :i32 :args ((out :addr)) (netctl-state out))
;; (event *result): another event than 1..3 is not known to [ANYPS5]: it is answered as DISCONNECTED's
;; (*unverified*)
(defun netctl-result (event out)
  (declare (type u64 event out))
  (with-netctl (cond ((= out 0) +netctl-error-invalid-addr+)
                     ((or (= (wrap 32 event) 2) (= (wrap 32 event) 3)) +netctl-event-refused+)
                     (t (mem-write 32 out 0 :le) 0))))
(defhle "libSceNetCtl" "sceNetCtlGetResult" :ret :i32 :args ((event :i32) (out :addr)) (netctl-result event out))
(defhle "libSceNetCtl" "sceNetCtlGetResultIpcInt" :ret :i32 :args ((event :i32) (out :addr)) (netctl-result event out))
(defun netctl-result-v6 (event out)
  (declare (type u64 event out))
  (if (= out 0) +netctl-error-invalid-addr+ (progn (mem-write 32 out 0 :le) 0)))
(defhle "libSceNetCtl" "sceNetCtlGetResultV6" :ret :i32 :args ((event :i32) (out :addr)) (netctl-result-v6 event out))
(defhle "libSceNetCtl" "sceNetCtlGetResultV6IpcInt" :ret :i32 :args ((event :i32) (out :addr)) (netctl-result-v6 event out))
(defhle "libSceNetCtl" "sceNetCtlGetInfoIpcInt" :ret :i32 :args ((code :u32) (info :addr)) (netctl-info code info))
(defhle "libSceNetCtl" "sceNetCtlGetNatInfoIpcInt" :ret :i32 :args ((info :addr)) (netctl-nat-info info))
;; (code *info): codes 1..5; no IPv6 address
(defun netctl-info-v6 (code info)
  (declare (type u64 code info))
  (with-netctl (cond ((= info 0) +netctl-error-invalid-addr+)
                     ((or (< (wrap 32 code) 1) (> (wrap 32 code) 5)) +netctl-error-invalid-code+)
                     (t +netctl-error-not-connected+))))
(defhle "libSceNetCtl" "sceNetCtlGetInfoV6" :ret :i32 :args ((code :u32) (info :addr)) (netctl-info-v6 code info))
(defhle "libSceNetCtl" "sceNetCtlGetInfoV6IpcInt" :ret :i32 :args ((code :u32) (info :addr)) (netctl-info-v6 code info))
(defhle "libSceNetCtl" "sceNetCtlGetIfStat" :ret :i32 :args ((stat :addr))
  (with-netctl (if (= stat 0) +netctl-error-invalid-addr+ +netctl-error-not-connected+)))
;; (*mode) and (*type): 0 ([ANYPS5] writes 0 and goes no further)
(defhle "libSceNetCtl" "sceNetCtlGetEtherLinkMode" :ret :i32 :args ((out :addr)) (if (= out 0) +netctl-error-invalid-addr+ (progn (mem-write 32 out 0 :le) 0)))
(defhle "libSceNetCtl" "sceNetCtlGetWifiType" :ret :i32 :args ((out :addr)) (if (= out 0) +netctl-error-invalid-addr+ (progn (mem-write 32 out 0 :le) 0)))
(defhle "libSceNetCtl" "sceNetCtlGetIfName" :ret :i32 :args ((name :addr) (size :usize))
  (with-netctl
    (cond ((= name 0) +netctl-error-invalid-addr+)
          ((< size 5) +netctl-error-invalid-size+)
          (t (put-literal name "eth0") (mem-write 8 (+ name 4) 0) 0))))
;; (*info): SceNetCtlEthernetInfo {mac[6], pad[2], linkStatus u32}: wired MAC, link down
(defhle "libSceNetCtl" "sceNetCtlGetEthernetInfo" :ret :i32 :args ((info :addr))
  (with-netctl
    (if (= info 0)
        +netctl-error-invalid-addr+
        (progn (guest-zero (wrap 32 info) 16)
               (mem-write 8 info 2) (mem-write 8 (+ info 5) 1)
               0))))
(defhle "libSceNetCtl" "sceInetStatInit" :ret :i32 :args () (setq *netctl-inited* 1) 0)
(defhle "libSceNetCtl" "sceInetStatTerm" :ret :i32 :args () (setq *netctl-inited* 0) 0)

(defmacro defnetctl-zero (&rest names) `(progn ,@(mapcar (lambda (n) `(defhle "libSceNetCtl" ,n () 0)) names)))
(defnetctl-zero "sceNetCtlApRpCheckCallback" "sceNetCtlApRpClearEvent" "sceNetCtlApRpGetInfo" "sceNetCtlApRpGetResult"
  "sceNetCtlApRpGetState" "sceNetCtlApRpRegisterCallback" "sceNetCtlApRpStart" "sceNetCtlApRpStartConf"
  "sceNetCtlApRpStartWithRetry" "sceNetCtlApRpStop" "sceNetCtlApRpUnregisterCallback")

;;; ---- bandwidth estimation (BWE), IPC control and AP helpers (offline) -----------------------------
;;; No network link exists offline: connection tests and scan queries report NOT_CONNECTED, callbacks
;;; are registered in an 8-slot table and never fire, and bandwidth management keeps its toggle flag.

(declaim (type (simple-array u64 (8)) *netbwe-cb* *netbwe-cb-arg*)
         (type u64 *netctl-bw-mgmt* *netctl-err-notify* *netctl-stun-pad*))
(defparameter *netbwe-cb* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *netbwe-cb-arg* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *netctl-bw-mgmt* 0)
(defparameter *netctl-err-notify* 0)
(defparameter *netctl-stun-pad* 0)

(defun netctl-clear-event (event)
  (declare (type u64 event))
  (with-netctl
    (let ((e (wrap 32 event)))
      (if (and (>= e 1) (<= e 3)) 0 +netctl-error-invalid-code+))))

(defhle "libSceNetCtl" "sceNetBweCheckCallbackIpcInt" :ret :i32 :args () (with-netctl 0))
(defhle "libSceNetCtl" "sceNetBweClearEventIpcInt" :ret :i32 :args ((event :i32)) (with-netctl 0))
(defhle "libSceNetCtl" "sceNetBweFinishInternetConnectionTestIpcInt" :ret :i32 :args () (with-netctl 0))
(defhle "libSceNetCtl" "sceNetBweGetInfoIpcInt" :ret :i32 :args ((info :addr))
  (with-netctl (if (= info 0) +netctl-error-invalid-addr+ +netctl-error-not-connected+)))
(defhle "libSceNetCtl" "sceNetBweRegisterCallbackIpcInt" :ret :i32 :args ((callback :addr) (argument :addr) (callback-id :addr))
  (with-netctl
    (if (or (= callback 0) (= callback-id 0))
        +netctl-error-invalid-addr+
        (let ((free 8))
          (declare (type u64 free))
          (dotimes (i 8) (when (and (= free 8) (= (aref *netbwe-cb* i) 0)) (setq free i)))
          (if (= free 8)
              +netctl-callback-max+
              (progn (setf (aref *netbwe-cb* free) callback (aref *netbwe-cb-arg* free) argument)
                     (mem-write 32 callback-id free :le)
                     0))))))
(defhle "libSceNetCtl" "sceNetBweSetInternetConnectionTestResultIpcInt" :ret :i32 :args ((first-result :i32) (second-result :i32))
  (with-netctl 0))
(defhle "libSceNetCtl" "sceNetBweStartInternetConnectionTestBandwidthTestIpcInt" :ret :i32 :args ()
  (with-netctl +netctl-error-not-connected+))
(defhle "libSceNetCtl" "sceNetBweStartInternetConnectionTestIpcInt" :ret :i32 :args ()
  (with-netctl +netctl-error-not-connected+))
(defhle "libSceNetCtl" "sceNetBweUnregisterCallbackIpcInt" :ret :i32 :args ((callback-id :i32))
  (with-netctl
    (let ((cid (wrap 32 callback-id)))
      (cond ((>= cid 8) +netctl-invalid-id+)
            ((= (aref *netbwe-cb* cid) 0) +netctl-id-not-found+)
            (t (setf (aref *netbwe-cb* cid) 0 (aref *netbwe-cb-arg* cid) 0) 0)))))
(defhle "libSceNetCtl" "sceNetConnSwitcherStop" :ret :i32 :args () 0)

(defhle "libSceNetCtl" "sceNetCtlApAppInitWpaKey" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApAppInitWpaKeyForQa" :ret :i32 :args ((mode :u8)) 0)
(defhle "libSceNetCtl" "sceNetCtlApAppStartWithRetry" :ret :i32 :args ((passcode :addr))
  (if (= passcode 0) +netctl-error-invalid-addr+ 0))
(defhle "libSceNetCtl" "sceNetCtlApAppStartWithRetryPid" :ret :i32 :args ((process-id :i32) (passcode :addr))
  (if (= passcode 0) +netctl-error-invalid-addr+ 0))
(defhle "libSceNetCtl" "sceNetCtlApCpCheckCallback" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpClearEvent" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpGetConnectInfo" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpGetInfo" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpGetResult" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpGetState" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpRegisterCallback" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpStart" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpStartWithRetry" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpStop" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApCpUnregisterCallback" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "sceNetCtlApRestart" :ret :i32 :args () 0)

(defhle "libSceNetCtl" "sceNetCtlClearEventForLibIpcInt" :ret :i32 :args ((event :i32)) (netctl-clear-event event))
(defhle "libSceNetCtl" "sceNetCtlClearEventForNpToolkit" :ret :i32 :args ((event :i32)) (netctl-clear-event event))
(defhle "libSceNetCtl" "sceNetCtlClearEventIpcInt" :ret :i32 :args ((event :i32)) (netctl-clear-event event))
(defhle "libSceNetCtl" "sceNetCtlConnectConfIpcInt" :ret :i32 :args ((configuration :addr))
  (with-netctl (if (= configuration 0) +netctl-error-invalid-addr+ +netctl-error-not-connected+)))
(defhle "libSceNetCtl" "sceNetCtlConnectIpcInt" :ret :i32 :args () (with-netctl +netctl-error-not-connected+))
(defhle "libSceNetCtl" "sceNetCtlConnectWithRetryIpcInt" :ret :i32 :args () (with-netctl +netctl-error-not-connected+))
(defhle "libSceNetCtl" "sceNetCtlDisableBandwidthManagementIpcInt" :ret :i32 :args ()
  (with-netctl (setq *netctl-bw-mgmt* 0) 0))
(defhle "libSceNetCtl" "sceNetCtlDisconnectIpcInt" :ret :i32 :args () (with-netctl 0))
(defhle "libSceNetCtl" "sceNetCtlEnableBandwidthManagementIpcInt" :ret :i32 :args ()
  (with-netctl (setq *netctl-bw-mgmt* 1) 0))
(defhle "libSceNetCtl" "sceNetCtlGetBandwidthInfoIpcInt" :ret :i32 :args ((info :addr))
  (with-netctl (if (= info 0) +netctl-error-invalid-addr+ (progn (guest-zero (wrap 32 info) 16) 0))))
(defhle "libSceNetCtl" "sceNetCtlGetConnectionElapsedTimeIpcInt" :ret :i32 :args ((elapsed-time :addr))
  (with-netctl (if (= elapsed-time 0) +netctl-error-invalid-addr+ (progn (mem-write 64 elapsed-time 0 :le) +netctl-error-not-connected+))))
(defhle "libSceNetCtl" "sceNetCtlGetNetEvConfigInfoIpcInt" :ret :i32 :args ((configuration :addr))
  (with-netctl (if (= configuration 0) +netctl-error-invalid-addr+ +netctl-error-not-connected+)))
(defhle "libSceNetCtl" "sceNetCtlGetScanInfoBssidForSsidListScanIpcInt" :ret :i32 :args ((bssids :addr) (capacity :u32))
  (with-netctl (if (and (= bssids 0) (/= (wrap 32 capacity) 0)) +netctl-error-invalid-addr+ 0)))
(defhle "libSceNetCtl" "sceNetCtlGetScanInfoBssidIpcInt" :ret :i32 :args ((bssids :addr) (capacity :u32))
  (with-netctl (if (and (= bssids 0) (/= (wrap 32 capacity) 0)) +netctl-error-invalid-addr+ 0)))
(defhle "libSceNetCtl" "sceNetCtlGetScanInfoByBssidIpcInt" :ret :i32 :args ((bssid :addr) (info :addr) (buffer :addr) (size :addr))
  (with-netctl
    (cond ((or (= bssid 0) (= info 0)) +netctl-error-invalid-addr+)
          (t (when (/= size 0) (mem-write 32 size 0 :le)) +netctl-error-not-connected+))))
(defhle "libSceNetCtl" "sceNetCtlGetScanInfoForSsidListScanIpcInt" :ret :i32 :args ((bssid :addr) (info :addr) (buffer :addr) (size :addr))
  (with-netctl
    (cond ((or (= bssid 0) (= info 0)) +netctl-error-invalid-addr+)
          (t (when (/= size 0) (mem-write 32 size 0 :le)) +netctl-error-not-connected+))))
(defhle "libSceNetCtl" "sceNetCtlGetScanInfoForSsidScanIpcInt" :ret :i32 :args ((info :addr) (buffer :addr) (size :addr))
  (with-netctl
    (cond ((= info 0) +netctl-error-invalid-addr+)
          (t (when (/= size 0) (mem-write 32 size 0 :le)) +netctl-error-not-connected+))))
(defhle "libSceNetCtl" "sceNetCtlGetState2IpcInt" :ret :i32 :args ((state :addr)) (netctl-state state))
(defhle "libSceNetCtl" "sceNetCtlGetWifiInfoIpcInt" :ret :i32 :args ((info :addr))
  (with-netctl (if (= info 0) +netctl-error-invalid-addr+ +netctl-error-not-connected+)))
(defhle "libSceNetCtl" "sceNetCtlIsBandwidthManagementEnabledIpcInt" :ret :i32 :args () (with-netctl *netctl-bw-mgmt*))
(defhle "libSceNetCtl" "sceNetCtlScanIpcInt" :ret :i32 :args ((ssids :addr) (count :u32) (options :addr))
  (with-netctl +netctl-error-not-connected+))
(defhle "libSceNetCtl" "sceNetCtlSetErrorNotificationEnabledIpcInt" :ret :i32 :args ((enabled :i32))
  (with-netctl (setq *netctl-err-notify* (if (/= (wrap 32 enabled) 0) 1 0)) 0))
(defhle "libSceNetCtl" "sceNetCtlSetStunWithPaddingFlagIpcInt" :ret :i32 :args ()
  (with-netctl (setq *netctl-stun-pad* 1) 0))
(defhle "libSceNetCtl" "sceNetCtlUnsetStunWithPaddingFlagIpcInt" :ret :i32 :args ()
  (with-netctl (setq *netctl-stun-pad* 0) 0))

;; unnamed internal libSceNetCtl exports (offline no-op; *unverified*)
(defhle "libSceNetCtl" "#1PGApDf96ao" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "#1mrTXfVGn+g" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "#2Ny2lzU3o9w" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "#3cNKxJXXYYk" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "#BSERkV-a9e8" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "#KUdWtCC6w-0" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "#QnQ4RBu546Y" :ret :i32 :args () 0)
(defhle "libSceNetCtl" "#sngJX5nUjVM" :ret :i32 :args () 0)

;;; ---- libSceNetCtlAp ----------------------------------------------------------------------------------

(defconstant +ap-not-started+ #x8041298F)
(defconstant +ap-invalid-type+ #x80412990)
(defconstant +ap-invalid-addr+ #x80412991)
(defconstant +ap-not-init+ #x80412994)
(defparameter *ap-inited* 0)
(declaim (type u64 *ap-inited*) (type (simple-array u64 (8)) *ap-cb*))
(defparameter *ap-cb* (make-array 8 :element-type 'u64 :initial-element 0))
(defmacro with-ap (&body body) `(if (= *ap-inited* 0) +ap-not-init+ (progn ,@body)))
(defun ap-event-ok (e) (declare (type u64 e)) (and (>= (wrap 32 e) 1) (<= (wrap 32 e) 4)))

;; a second Init is not known to [ANYPS5]: 0 (*unverified*)
(defhle "libSceNetCtlAp" "sceNetCtlApInit" :ret :i32 :args () (setq *ap-inited* 1) 0)
(defhle "libSceNetCtlAp" "sceNetCtlApTerm" :ret :void :args () (setq *ap-inited* 0) (dotimes (i 8) (setf (aref *ap-cb* i) 0)) 0)
(defhle "libSceNetCtlAp" "sceNetCtlApCheckCallback" :ret :i32 :args () (with-ap 0))
(defhle "libSceNetCtlAp" "sceNetCtlApClearEvent" :ret :i32 :args ((e :i32)) (with-ap (if (ap-event-ok e) 0 +ap-invalid-type+)))
(defhle "libSceNetCtlAp" "sceNetCtlApStop" :ret :i32 :args () (with-ap +ap-not-started+))
(defhle "libSceNetCtlAp" "sceNetCtlApGetState" :ret :i32 :args ((out :addr))
  (with-ap (if (= out 0) +ap-invalid-addr+ (progn (mem-write 32 out 0 :le) 0))))
(defhle "libSceNetCtlAp" "sceNetCtlApGetResult" :ret :i32 :args ((e :i32) (out :addr))
  (with-ap (cond ((= out 0) +ap-invalid-addr+) ((not (ap-event-ok e)) +ap-invalid-type+) (t (mem-write 32 out 0 :le) 0))))
;; (*info): its size (u64) first, 152
(defhle "libSceNetCtlAp" "sceNetCtlApGetInfo" :ret :i32 :args ((info :addr))
  (with-ap (cond ((= info 0) +ap-invalid-addr+) ((/= (mem-read 64 info :le) 152) #x80412998) (t +ap-not-started+))))
;; (opt *info): OPT a string of 8 at most (else INVALID_OPT_STR), the info's size 184
(defhle "libSceNetCtlAp" "sceNetCtlApGetConnectInfo" :ret :i32 :args ((opt :addr) (info :addr))
  (with-ap (cond ((and (/= opt 0) (> (cstr-len (wrap 32 opt) 9) 8)) #x80412901)
                 ((= info 0) +ap-invalid-addr+)
                 ((/= (mem-read 64 info :le) 184) #x80412998)
                 (t +ap-not-started+))))
(defhle "libSceNetCtlAp" "sceNetCtlApRegisterCallback" :ret :i32 :args ((fn :addr) (arg :addr) (cid :addr))
  (with-ap
    (if (or (= fn 0) (= cid 0))
        +ap-invalid-addr+
        (let ((free 8))
          (declare (type u64 free))
          (dotimes (i 8) (when (and (= free 8) (= (aref *ap-cb* i) 0)) (setq free i)))
          (if (= free 8)
              (progn (mem-write 32 cid #xFFFFFFFF :le) #x80412995)
              (progn (setf (aref *ap-cb* free) fn) (mem-write 32 cid free :le) 0))))))
(defhle "libSceNetCtlAp" "sceNetCtlApUnregisterCallback" :ret :i32 :args ((cid :i32))
  (with-ap (cond ((>= (wrap 32 cid) 8) #x80412996) ((= (aref *ap-cb* cid) 0) #x80412997) (t (setf (aref *ap-cb* cid) 0) 0))))
