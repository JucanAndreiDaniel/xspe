;;;; am.lisp - appletOE and appletAE: the applet manager as the one application sees it, its state and its launch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/services/am.c ([SCARLETNX]), which
;;;; is ported from Eden (src/core/hle/service/am/, its
;;;; service/common_state_getter.cpp, self_controller.cpp,
;;;; application_functions.cpp, storage_accessor.cpp, am_results.h):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2018, 2021, 2024 yuzu Emulator Project (GPL-2.0-or-later)
;;;;
;;;; The interfaces are am.swipc's (a copy of ScarletNX's, here;
;;;; src/sys/horizon/ipc/gen/ifaces.lisp).
;;;;
;;;;   * The proxy: appletOE's OpenApplicationProxy (0, 10) and appletAE's
;;;;     OpenSystemApplicationProxy (350) give the same IApplicationProxy,
;;;;     and it each controller and function object.
;;;;   * The common state: the application's message queue (16 at most),
;;;;     at the launch FocusStateChanged (15) then PerformanceModeChanged
;;;;     (31), its event signaled while a message waits; ReceiveMessage
;;;;     takes the oldest (NoMessages when there is none).
;;;;     EnableStartupLogoDisappearedMessage queues StartupLogoDisappeared
;;;;     (95) at once: there is no logo here. The focus is InFocus (1)
;;;;     from the start. The operation mode and the performance mode are
;;;;     Console and Boost (1) while *AM-DOCKED* is 1 (ScarletNX's docked=1,
;;;;     its default), else Handheld and Normal (0); the default display
;;;;     resolution 1920x1080 or 1280x720 to go with them. The performance
;;;;     configuration: apm's default of both modes, 0x00020003. HDCP is
;;;;     authenticated (1, as Eden answers), the platform region Global (1).
;;;;     The VR modes and the sleep lock are kept; each lock accessor is free
;;;;     until TryLock, its event signaled while it is free.
;;;;   * The self controller: Exit ends the run as ExitProcess does. The
;;;;     managed display layers count from 1. The idle time extension and
;;;;     the auto sleep flag are kept. The library applet launchable event
;;;;     is signaled.
;;;;   * The window controller: the applet resource user id is the
;;;;     process's id (+PROCESS-ID+, as hid and the other services take it).
;;;;   * The audio controller: the expected volumes, 1.0 at first, each
;;;;     clamped to 0 to 1 and kept (for every controller: one application).
;;;;   * The application's functions: PopLaunchParameter's PreselectedUser
;;;;     (kind 2) once, a storage of 0x88 bytes: the magic 0xC79497CA, 1,
;;;;     then acc's user (LaunchParameterAccountPreselectedUser); the user
;;;;     channel (kind 1) is empty, no other program ran before
;;;;     (GetPreviousProgramIndex -1); any other kind, NotAvailable. With no
;;;;     control.nacp read by the kit yet: GetDesiredLanguage answers the
;;;;     system's language (set's *SET-LANGUAGE*, ns's choice for a game
;;;;     that names none), GetDisplayVersion "1.0.0", the save data sizes 64
;;;;     MiB each until ExtendSaveData sets them. NotifyRunning: running.
;;;;     The pseudo device id: the title's id is not known to the services
;;;;     yet, so 0, then the first half of acc's uid.
;;;;   * The storages: IStorage, IStorageAccessor's size, Read and Write (a
;;;;     range past the end: OutOfBounds, not cut); AM-STORAGE-MAX of
;;;;     AM-STORAGE-BYTES each, kept until their objects go.
;;;;
;;;; Not ported: the library applets (ILibraryAppletCreator and its
;;;; storages over a transfer memory), ExecuteProgram and the user channel's
;;;; storages, the movie maker and the graphics supervisor. Their commands
;;;; answer with success and zeros, counted and said once (*IPC-TODO*).
;;;;
;;;; Results: Switchbrew "Error codes", module 128.

(in-package :sys.horizon.service)

(defconstant rc-am-not-available #x480)            ; 128-2 NotAvailable
(defconstant rc-am-no-messages #x680)              ; 128-3 NoMessages
(defconstant rc-am-out-of-bounds #x3EE80)          ; 128-503 OutOfBounds
(defconstant rc-am-opened-as-wrong-type #x3FE80)   ; 128-511 OpenedAsWrongType

(defconstant am-msg-focus-state-changed 15)
(defconstant am-msg-performance-mode-changed 31)
(defconstant am-msg-startup-logo-gone 95)
(defconstant am-messages 16)
(defconstant am-preselected-user-magic #xC79497CA)
(defconstant am-default-save-size #x4000000)
(defconstant am-volume-one #x3F800000)             ; 1.0f
(defconstant am-storage-max 8)
(defconstant am-storage-bytes #x400)
(defconstant am-display-version #x302E302E31)      ; "1.0.0"

(declaim (type (simple-array (unsigned-byte 32) (16)) *am-msgs*)
         (type (unsigned-byte 32) *am-head* *am-count* *am-msg-ev* *am-sleep-ev* *am-launch-ev* *am-res-ev*
               *am-idle-extension* *am-main-volume* *am-library-volume* *am-docked*)
         (type (unsigned-byte 8) *am-vr* *am-vr3d* *am-auto-sleep-disabled* *am-preselected-popped*)
         (type (unsigned-byte 64) *am-next-layer*)
         (type (simple-array (unsigned-byte 64) (4)) *am-save-size*)
         (type (simple-array (unsigned-byte 8) (2)) *am-save-extended*)
         (type (simple-array (unsigned-byte 32) (8)) *am-st-refs* *am-st-size*)
         (type (simple-array (unsigned-byte 8) (8192)) *am-st-bytes*))
(defparameter *am-docked* 1)                       ; 1: in the dock (TV mode), 0: handheld
(defparameter *am-msgs* (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *am-head* 0)
(defparameter *am-count* 0)
(defparameter *am-msg-ev* 0)
(defparameter *am-sleep-ev* 0)
(defparameter *am-launch-ev* 0)
(defparameter *am-res-ev* 0)
(defparameter *am-idle-extension* 0)
(defparameter *am-main-volume* am-volume-one)
(defparameter *am-library-volume* am-volume-one)
(defparameter *am-vr* 0)
(defparameter *am-vr3d* 0)
(defparameter *am-auto-sleep-disabled* 0)
(defparameter *am-preselected-popped* 0)
(defparameter *am-next-layer* 1)
(defparameter *am-save-size* (make-array 4 :element-type '(unsigned-byte 64) :initial-element 0)) ; account, device: normal, journal
(defparameter *am-save-extended* (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *am-st-refs* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *am-st-size* (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *am-st-bytes* (make-array 8192 :element-type '(unsigned-byte 8) :initial-element 0))

;;; ---- the message queue -----------------------------------------------------------------------------

(defun am-push (m)
  "message M queued (dropped when the queue is full), the event signaled"
  (declare (type (unsigned-byte 32) m))
  (when (< *am-count* am-messages)
    (setf (aref *am-msgs* (mod (+ *am-head* *am-count*) am-messages)) m)
    (setq *am-count* (+ *am-count* 1)))
  (event-signal *am-msg-ev*)
  nil)

;; am's part of SERVICES-RESET (hooks.lisp): the application in focus from the start, and told so, then that the
;; performance mode is set (the SDK reads it on that message)
(defun am-reset ()
  (setq *am-head* 0 *am-count* 0 *am-idle-extension* 0 *am-vr* 0 *am-vr3d* 0 *am-auto-sleep-disabled* 0
        *am-preselected-popped* 0 *am-next-layer* 1 *am-main-volume* am-volume-one *am-library-volume* am-volume-one)
  (dotimes (i 4) (setf (aref *am-save-size* i) 0))
  (dotimes (i 2) (setf (aref *am-save-extended* i) 0))
  (dotimes (i am-storage-max) (setf (aref *am-st-refs* i) 0))
  (setq *am-msg-ev* +ev-am+ *am-sleep-ev* (+ +ev-am+ 1) *am-launch-ev* (+ +ev-am+ 2) *am-res-ev* (+ +ev-am+ 3))
  (dotimes (i +am-events+) (event-clear (+ +ev-am+ i)))
  (event-signal *am-launch-ev*)
  (am-push am-msg-focus-state-changed)
  (am-push am-msg-performance-mode-changed)
  nil)

;;; ---- the objects ----------------------------------------------------------------------------------

;; an object of IFACE out into VAR whose data is DATA -> the result
(defmacro am-give (var iface &optional (data 0))
  (let ((o (gensym "OBJ")))
    `(let ((,o (obj-new (iface-of ,iface) (aref *obj-name* self))))
       (declare (type (unsigned-byte 32) ,o))
       (if (= ,o obj-max)
           rc-out-of-handles
           (progn (setf (aref *obj-data* ,o) ,data) (setq ,var (+ ,o 1)) rc-ok)))))

;; a handle to am's event E into VAR -> the result
(defmacro am-event (var e)
  `(progn (setq ,var (event-new-handle ,e)) (if (= ,var 0) rc-out-of-handles rc-ok)))

;; a new event for one handle into VAR -> the result
(defmacro am-new-event (var signaled)
  `(progn (setq ,var (event-give ,signaled)) (if (= ,var 0) rc-out-of-handles rc-ok)))

;;; ---- the storages ---------------------------------------------------------------------------------

(defun am-storage-new (size)
  "a storage of SIZE zeros -> its slot, or AM-STORAGE-MAX"
  (declare (type (unsigned-byte 32) size))
  (if (> size am-storage-bytes)
      am-storage-max
      (dotimes (s am-storage-max am-storage-max)
        (when (= (aref *am-st-refs* s) 0)
          (setf (aref *am-st-refs* s) 1 (aref *am-st-size* s) size)
          (dotimes (i am-storage-bytes) (setf (aref *am-st-bytes* (+ (* s am-storage-bytes) i)) 0))
          (return s)))))

(defun am-storage-put32 (s off v)
  (declare (type (unsigned-byte 32) s off v))
  (dotimes (i 4) (setf (aref *am-st-bytes* (+ (* s am-storage-bytes) off i)) (ldb (byte 8 (* 8 i)) v)))
  nil)

(defun am-storage-unref (s)
  (declare (type (unsigned-byte 32) s))
  (when (and (< s am-storage-max) (> (aref *am-st-refs* s) 0))
    (setf (aref *am-st-refs* s) (- (aref *am-st-refs* s) 1)))
  nil)

(defun am-obj-freed (o)
  "the last reference to object O went: a storage's or an accessor's slot, a lock accessor's event"
  (declare (type (unsigned-byte 32) o))
  (let ((i (aref *obj-iface* o)) (d (aref *obj-data* o)))
    (cond ((or (= i (iface-of "nn::am::service::IStorage")) (= i (iface-of "nn::am::service::IStorageAccessor")))
           (am-storage-unref d))
          ((= i (iface-of "nn::am::service::ILockAccessor")) (event-unref (logand d #xFFFF)))))
  nil)

(defun am-range-ok (s offset size)
  (declare (type (unsigned-byte 32) s) (type (signed-byte 64) offset) (type (unsigned-byte 64) size))
  (and (>= offset 0) (<= offset (aref *am-st-size* s)) (<= size (- (aref *am-st-size* s) offset))))

;;; ---- the interfaces -------------------------------------------------------------------------------

(defservice amoe "nn::am::service::IApplicationProxyService"
  (open-application-proxy (am-give proxy "nn::am::service::IApplicationProxy"))
  (open-application-proxy2 (am-give proxy "nn::am::service::IApplicationProxy")))

(defservice amae "nn::am::service::IAllSystemAppletProxiesService"
  (open-system-application-proxy (am-give proxy "nn::am::service::IApplicationProxy")))

(defservice amproxy "nn::am::service::IApplicationProxy"
  (get-common-state-getter (am-give getter "nn::am::service::ICommonStateGetter"))
  (get-self-controller (am-give controller "nn::am::service::ISelfController"))
  (get-window-controller (am-give controller "nn::am::service::IWindowController"))
  (get-audio-controller (am-give controller "nn::am::service::IAudioController"))
  (get-display-controller (am-give controller "nn::am::service::IDisplayController"))
  (get-process-winding-controller (am-give controller "nn::am::service::IProcessWindingController"))
  (get-library-applet-creator (am-give creator "nn::am::service::ILibraryAppletCreator"))
  (get-application-functions (am-give functions "nn::am::service::IApplicationFunctions"))
  (get-performance-functions (am-give functions "nn::am::service::IPerformanceFunctions"))
  (get-graphics-scaling-parameters-functions
   (am-give functions "nn::am::service::IGraphicsScalingParametersFunctions"))
  (get-debug-functions (am-give functions "nn::am::service::IDebugFunctions")))

;; Eden's prototype policy: the lowest SDK scale (10, the public scale 0), a unit screen ratio
(defservice amscale "nn::am::service::IGraphicsScalingParametersFunctions"
  (get-graphics-scaling-parameters
   (setq graphics-scale 10 screen-ratio-numerator 1 screen-ratio-denominator 1)
   rc-ok)
  (set-graphics-scale-changed-notification-enabled rc-ok))

;; a lock accessor: its data is its event and, at bit 16, the lock
(defun am-lock-new ()
  "a lock accessor's data: a new event, signaled (free), or AM's refusal: #xFFFFFFFF"
  (let ((e (event-new 1)))
    (declare (type (unsigned-byte 32) e))
    (if (= e event-max) #xFFFFFFFF e)))

(defmacro am-give-lock (var)
  (let ((d (gensym "DATA")) (r (gensym "RC")))
    `(let ((,d (am-lock-new)))
       (declare (type (unsigned-byte 32) ,d))
       (if (= ,d #xFFFFFFFF)
           rc-out-of-handles
           (let ((,r (am-give ,var "nn::am::service::ILockAccessor" ,d)))
             (declare (type (unsigned-byte 32) ,r))
             (unless (= ,r rc-ok) (event-unref ,d))
             ,r)))))

(defservice amstate "nn::am::service::ICommonStateGetter"
  (get-event-handle (am-event event *am-msg-ev*))
  (receive-message
   (if (= *am-count* 0)
       rc-am-no-messages
       (progn (setq message (aref *am-msgs* *am-head*))
              (setq *am-head* (mod (+ *am-head* 1) am-messages) *am-count* (- *am-count* 1))
              (when (= *am-count* 0) (event-clear *am-msg-ev*))
              rc-ok)))
  (get-operation-mode (setq mode *am-docked*) rc-ok)             ; nn::oe::OperationMode: Handheld, Console
  (get-performance-mode (setq mode *am-docked*) rc-ok)           ; Normal, Boost: Boost when docked, as apm says
  (get-current-focus-state (setq state 1) rc-ok)                 ; nn::am::service::FocusState::InFocus
  (request-to-acquire-sleep-lock (event-signal *am-sleep-ev*) rc-ok)
  (get-acquired-sleep-lock-event (am-event event *am-sleep-ev*))
  (get-home-button-reader-lock-accessor (am-give-lock accessor))
  (get-reader-lock-accessor-ex (am-give-lock accessor))
  (get-writer-lock-accessor-ex (am-give-lock accessor))
  (is-vr-mode-enabled (setq enabled *am-vr*) rc-ok)
  (set-vr-mode-enabled (setq *am-vr* (if (= enabled 0) 0 1)) rc-ok)
  (begin-vr-mode-ex (setq *am-vr* 1) rc-ok)
  (end-vr-mode-ex (setq *am-vr* 0) rc-ok)
  (get-default-display-resolution
   (if (= *am-docked* 1) (setq width 1920 height 1080) (setq width 1280 height 720))
   rc-ok)
  (get-default-display-resolution-change-event (am-event event *am-res-ev*))
  (get-hdcp-authentication-state (setq state 1) rc-ok)
  (get-hdcp-authentication-state-change-event (am-event event *am-res-ev*))
  (set-cpu-boost-mode rc-ok)
  (get-current-performance-configuration (setq configuration #x00020003) rc-ok)
  (enable-startup-logo-disappeared-message (am-push am-msg-startup-logo-gone) rc-ok)
  (get-settings-platform-region (setq region 1) rc-ok)            ; Global
  (begin-vr-mode3d (setq *am-vr3d* 1) rc-ok)
  (end-vr-mode3d (setq *am-vr3d* 0) rc-ok)
  (is-vr-mode-enabled3d (setq enabled *am-vr3d*) rc-ok))

(defservice amlock "nn::am::service::ILockAccessor"
  (try-lock
   (let ((d (aref *obj-data* self)))
     (declare (type (unsigned-byte 32) d))
     (setq is-locked (if (logbitp 16 d) 0 1))
     (setf (aref *obj-data* self) (logior d #x10000))
     (if (= return-handle 0)
         rc-ok
         (progn (setq event (event-new-handle (logand d #xFFFF))) (if (= event 0) rc-out-of-handles rc-ok)))))
  (unlock
   (setf (aref *obj-data* self) (logand (aref *obj-data* self) #xFFFF))
   (event-signal (logand (aref *obj-data* self) #xFFFF))
   rc-ok)
  (get-event (am-event event (logand (aref *obj-data* self) #xFFFF)))
  (is-locked (setq is-locked (if (logbitp 16 (aref *obj-data* self)) 1 0)) rc-ok))

(defservice amself "nn::am::service::ISelfController"
  ;; the application ends, as with ExitProcess
  (exit (ipc-say 1 "am: the application exited") (setq *k-exit* 1) (sched-kill-all) rc-ok)
  (get-library-applet-launchable-event (am-event event *am-launch-ev*))
  (create-managed-display-layer (setq layer-id *am-next-layer*) (setq *am-next-layer* (+ *am-next-layer* 1)) rc-ok)
  (create-managed-display-separable-layer
   (setq layer-id *am-next-layer* recording-layer-id (+ *am-next-layer* 1))
   (setq *am-next-layer* (+ *am-next-layer* 2))
   rc-ok)
  (set-idle-time-detection-extension (setq *am-idle-extension* extension) rc-ok)
  (get-idle-time-detection-extension (setq extension *am-idle-extension*) rc-ok)
  (set-auto-sleep-disabled (setq *am-auto-sleep-disabled* (if (= disabled 0) 0 1)) rc-ok)
  (is-auto-sleep-disabled (setq disabled *am-auto-sleep-disabled*) rc-ok)
  (get-accumulated-suspended-tick-changed-event (am-new-event event 1)))

(defservice amwindow "nn::am::service::IWindowController"
  (get-applet-resource-user-id (setq aruid +process-id+) rc-ok))

(defun am-volume (v)
  "the f32 V's bits clamped to 0.0 to 1.0 (a NaN or a negative to 0)"
  (declare (type (unsigned-byte 32) v))
  (cond ((logbitp 31 v) 0)
        ((> v #x7F800000) 0)
        ((> v am-volume-one) am-volume-one)
        (t v)))

(defservice amaudio "nn::am::service::IAudioController"
  (set-expected-master-volume
   (setq *am-main-volume* (am-volume main-volume) *am-library-volume* (am-volume library-volume))
   rc-ok)
  (get-main-applet-expected-master-volume (setq volume *am-main-volume*) rc-ok)
  (get-library-applet-expected-master-volume (setq volume *am-library-volume*) rc-ok)
  ;; the fade is not played: nothing here plays the game at its expected volume
  (change-main-applet-master-volume (setq *am-main-volume* (am-volume volume)) rc-ok))

(defun am-save-size (type journal)
  "the save data's size of TYPE (1 the account's, 3 the device's): ExtendSaveData's, else 64 MiB, the size of
   each type with no NACP"
  (declare (type (unsigned-byte 32) type journal))
  (let ((d (if (= type 3) 1 0)))
    (if (and (or (= type 1) (= type 3)) (= (aref *am-save-extended* d) 1))
        (aref *am-save-size* (+ (* d 2) journal))
        am-default-save-size)))

(defservice amfunc "nn::am::service::IApplicationFunctions"
  (pop-launch-parameter
   (cond ((/= kind 2) rc-am-not-available)        ; the user channel (1) is empty; PreselectedUser (2) has data
         ((= *am-preselected-popped* 1) rc-am-not-available)
         (t (let ((s (am-storage-new #x88)))
              (declare (type (unsigned-byte 32) s))
              (if (= s am-storage-max)
                  rc-out-of-handles
                  (let ((r (am-give storage "nn::am::service::IStorage" s)))
                    (declare (type (unsigned-byte 32) r))
                    (if (/= r rc-ok)
                        (progn (am-storage-unref s) r)
                        (progn (setq *am-preselected-popped* 1)
                               (am-storage-put32 s 0 am-preselected-user-magic)
                               (am-storage-put32 s 4 1)
                               (am-storage-put32 s 8 (ldb (byte 32 0) +acc-uid0+))
                               (am-storage-put32 s 12 (ldb (byte 32 32) +acc-uid0+))
                               (am-storage-put32 s 16 (ldb (byte 32 0) +acc-uid1+))
                               (am-storage-put32 s 20 (ldb (byte 32 32) +acc-uid1+))
                               rc-ok))))))))
  (get-desired-language (out-put code 8 (aref *set-code* (set-language))) rc-ok)
  (get-display-version
   (out-put version 8 am-display-version)
   (out-put (+ version 8) 8 0)
   rc-ok)
  (extend-save-data
   (when (or (= type 1) (= type 3))
     (let ((d (if (= type 3) 1 0)))
       (setf (aref *am-save-size* (* d 2)) (ldb (byte 64 0) normal-size)
             (aref *am-save-size* (+ (* d 2) 1)) (ldb (byte 64 0) journal-size)
             (aref *am-save-extended* d) 1)))
   (setq required-size 0)                       ; the space still missing: there always is enough
   rc-ok)
  (get-save-data-size
   (setq normal-size (am-save-size type 0) journal-size (am-save-size type 1))
   rc-ok)
  ;; the largest save data the console allows, as Eden answers
  (get-save-data-size-max (setq normal-size #xFFFFFFF journal-size #xFFFFFFF) rc-ok)
  ;; no cache storage is kept, so nothing is required, as Eden's stub answers; Nand
  (create-cache-storage (setq target-media 1 required-size 0) rc-ok)
  (get-limited-application-license-upgradable-event (am-new-event event 0))
  (notify-running (setq became-running 1) rc-ok)
  (get-pseudo-device-id
   (out-put id 8 0)
   (out-put (+ id 8) 8 +acc-uid0+)
   rc-ok)
  (clear-user-channel rc-ok)
  (get-previous-program-index (setq index -1) rc-ok)
  (get-gpu-error-detected-system-event (am-new-event event 0))
  (get-friend-invitation-storage-channel-event (am-new-event event 0))
  (try-pop-from-friend-invitation-storage-channel rc-am-not-available)
  (get-notification-storage-channel-event (am-new-event event 0))
  (try-pop-from-notification-storage-channel rc-am-not-available)
  (get-health-warning-disappeared-system-event (am-new-event event 0))
  (get-unknown-event210 (am-new-event event 0)))

(defservice amstore "nn::am::service::IStorage"
  (open
   (let ((s (aref *obj-data* self)))
     (declare (type (unsigned-byte 32) s))
     (setf (aref *am-st-refs* s) (+ (aref *am-st-refs* s) 1))
     (let ((r (am-give accessor "nn::am::service::IStorageAccessor" s)))
       (declare (type (unsigned-byte 32) r))
       (unless (= r rc-ok) (am-storage-unref s))
       r)))
  ;; the storages here are not over a transfer memory
  (open-transfer-storage rc-am-opened-as-wrong-type))

(defservice amacc "nn::am::service::IStorageAccessor"
  (get-size (setq size (aref *am-st-size* (aref *obj-data* self))) rc-ok)
  (write
   (let ((s (aref *obj-data* self)))
     (declare (type (unsigned-byte 32) s))
     (if (not (am-range-ok s offset data-size))
         rc-am-out-of-bounds
         (progn (dotimes (i data-size)
                  (setf (aref *am-st-bytes* (+ (* s am-storage-bytes) offset i)) (wr8 (+ data i))))
                rc-ok))))
  ;; the whole buffer, as Eden checks a read: one that runs past the end is refused, not cut
  (read
   (let ((s (aref *obj-data* self)))
     (declare (type (unsigned-byte 32) s))
     (if (not (am-range-ok s offset data-size))
         rc-am-out-of-bounds
         (progn (dotimes (i data-size)
                  (ww8 (+ data i) (aref *am-st-bytes* (+ (* s am-storage-bytes) offset i))))
                rc-ok)))))
