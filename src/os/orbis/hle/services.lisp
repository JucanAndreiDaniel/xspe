;;;; services.lisp - the system services a game initializes: dialogs, system
;;;; modules, notifications, the disc map, the mouse, audio out, signals,
;;;; exception handlers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; What a game asks of the system at start-up before it draws (its user:
;;;; user.lisp; its content: appcont.lisp; the input method: ime.lisp): every
;;;; system module "loaded" (the HLE is the module), no system dialogs, the system UI never over
;;;; the game (pads: pad.lisp). Audio out paces its caller as the device would (a port's
;;;; output call returns when its previous buffer has played) and plays
;;;; nothing yet. Names, NIDs, arguments, structures and error codes as
;;;; shadPS4's src/core/libraries (sysmodule,
;;;; disc_map, audio/audioout, ajm) declare them
;;;; [SHADPS4]; signals as FreeBSD's (sys/signal.h).

(in-package :os.orbis)

;;; ---- dialogs, system modules ----------------------------------------------------------

(defhle "libSceCommonDialog" "sceCommonDialogInitialize" :ret :i32 :args () 0)
(defhle "libSceCommonDialog" "sceCommonDialogIsUsed" :ret :bool :args () 0)
;; A system module the game ships (sysmodule's "game" modules, flag 4 in shadPS4's
;; sysmodule_table.h: /app0/sce_module/<name>.prx) is loaded and started as guest code (LLE),
;; once (load-start-module); the others are the HLE, "loaded" already. The names by id, as the table
;; shadPS4's sysmodule_table.h has them:
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *sysmodule-game*
    '((#x38 "libSceFace") (#x39 "libSceSmart") (#x86 "libSceS3DConversion") (#x93 "libSceHand")
      (#xCB "libSceHeadTracker") (#xD8 "libSceFaceTracker") (#xD9 "libSceHandTracker")
      (#xE8 "libSceAudioLatencyEstimation") (#xF7 "libSceNpToolkit") (#xFE "libSceJobManager")
      (#x102 "libSceNpToolkit2") (#x115 "libSceNpCppWebApi") (#x135 "libSceFontGsm"))))
(defmacro define-sysmodule-game-load ()
  `(defun sysmodule-game-load (id)
     "load the game's module for sysmodule ID -> 0, an error, or #xFFFFFFFF when ID is not a game module"
     (declare (type u64 id))
     (case id
       ,@(mapcar (lambda (p)
                   `(,(first p)
                     (let* ((top *stage-top*) (buf (stage-alloc 256))
                            (n (put-literal buf ,(format nil "/app0/sce_module/~A.prx" (second p)))))
                       (mem-write 8 (+ buf n) 0)
                       (let ((r (load-start-module buf 0 0 0)))
                         (setq *stage-top* top)
                         r))))
                 *sysmodule-game*)
       (otherwise #xFFFFFFFF))))
(define-sysmodule-game-load)
;; 1 when module M is one of them (<name>.prx)
(defmacro define-sysmodule-game-p ()
  `(defun sysmodule-game-p (m)
     (declare (type u32 m))
     (b2i (or ,@(mapcar (lambda (p) `(guest-str= (aref *mod-name* m) (aref *mod-namelen* m) ,(format nil "~A.prx" (second p))))
                        *sysmodule-game*)))))
(define-sysmodule-game-p)

;; Track loaded module IDs (0..511) while keeping HLE modules treated as loaded.
(defconstant +sysmodule-invalid+ #x805A1000)
(declaim (type (simple-array u32 (16)) *sysmod-loaded*))
(defparameter *sysmod-loaded* (make-array 16 :element-type 'u32 :initial-element 0))

(defun sysmod-mark (id on)
  (declare (type u64 id on))
  (when (< id 512)
    (let* ((w (ash id -5)) (b (ash 1 (logand id 31))) (v (aref *sysmod-loaded* w)))
      (setf (aref *sysmod-loaded* w) (if (= on 1) (logior v b) (logand v (lognot b))))))
  nil)

(defhle "libSceSysmodule" "sceSysmoduleLoadModule" :ret :i32 :args ((id :u16))
  (let ((r (sysmodule-game-load id)))
    (if (= r #xFFFFFFFF)
        (progn (sysmod-mark id 1) 0)
        (progn (when (= r 0) (sysmod-mark id 1)) r))))
(defhle "libSceSysmodule" "sceSysmoduleLoadModuleInternal" :ret :i32 :args ((id :u32))
  (if (= (logand id #x7FFFFFFF) 0) +sysmodule-invalid+ 0))
(defhle "libSceSysmodule" "sceSysmoduleLoadModuleInternalWithArg" :ret :i32 :args ((id :u32) (argc :i32) (argv :addr) (unk :u64) (ret :addr))
  (cond ((= (logand id #x7FFFFFFF) 0) +sysmodule-invalid+)
        (t (unless (= ret 0) (mem-write 32 ret 0 :le)) 0)))
(defhle "libSceSysmodule" "sceSysmoduleUnloadModule" :ret :i32 :args ((id :u16))
  (sysmod-mark id 0) 0)
(defhle "libSceSysmodule" "sceSysmoduleIsLoaded" :ret :i32 :args ((id :u16)) 0)
;; the Internal calls ([ANYPS5] core/libs/prx/libSceSysmodule/Export.cpp): an id of 0 (its top bit aside)
;; is SCE_SYSMODULE_ERROR_INVALID_VALUE; any other is a module loaded (the HLE's), unloaded with success
;; (it stays, as sceSysmoduleUnloadModule's do); WithArg's *RET 0
(defhle "libSceSysmodule" "sceSysmoduleIsLoadedInternal" :ret :i32 :args ((id :u32))
  (if (= (logand id #x7FFFFFFF) 0) +sysmodule-invalid+ 0))
(defhle "libSceSysmodule" "sceSysmoduleUnloadModuleInternal" :ret :i32 :args ((id :u32))
  (if (= (logand id #x7FFFFFFF) 0) +sysmodule-invalid+ 0))
(defhle "libSceSysmodule" "sceSysmoduleUnloadModuleInternalWithArg" :ret :i32
  :args ((id :u32) (argc :i32) (argv :addr) (unk :u64) (ret :addr))
  (cond ((= (logand id #x7FFFFFFF) 0) +sysmodule-invalid+)
        (t (unless (= ret 0) (mem-write 32 ret 0 :le)) 0)))
(defhle "libSceSysmodule" "sceSysmoduleGetModuleHandleInternal" :ret :i32 :args ((id :u32) (handle :addr))
  (cond ((= (logand id #x7FFFFFFF) 0) +sysmodule-invalid+)
        ((= handle 0) +sysmodule-invalid+)
        (t (mem-write 32 handle 1 :le) 0)))
(defhle "libSceSysmodule" "sceSysmoduleMapLibcForLibkernel" :ret :i32 :args ((handle :addr))
  (when (/= handle 0) (mem-write 32 handle 1 :le)) 0)
;; the system's module FNAME from /system/.../lib/FNAME.sprx: the kit has no firmware, so none is found
;; (ENOENT, as AnyPS5 when every path fails)
(defhle "libSceSysmodule" "sceSysmoduleLoadModuleByNameInternal" :ret :i32
  :args ((fname :addr) (args :usize) (argp :addr) (flags :u32) (res :addr))
  (if (= fname 0)
      (kerr -22)
      (progn (say 1 "sysmodule: the system's module " (text (wrap 32 fname) (cstr-len (wrap 32 fname) 64))
                  " is not in the kit (no firmware): ENOENT")
             (kerr -2))))
;; sceKernelStopUnloadModule's checks with no options (posix.lisp)
(defhle "libSceSysmodule" "sceSysmoduleUnloadModuleByNameInternal" :ret :i32
  :args ((handle :i32) (args :usize) (argp :addr) (flags :u32) (res :addr))
  (cond ((or (/= flags 0) (= handle 0)) (kerr -22))
        ((> handle *mod-count*) (kerr -3))
        (t (unless (= res 0) (mem-write 32 res 0 :le)) 0)))
;; 1 when ADDRESS is in a system module's image: here only the game's own copies the sysmodule loads
;; (the HLE's modules have no code in the guest's memory)
(defhle "libSceSysmodule" "sceSysmoduleIsCalledFromSysModule" :ret :i32 :args ((address :addr))
  (let ((m (module-of-addr address))) (if (< m 0) 0 (sysmodule-game-p (wrap 32 m)))))

;;; ---- notifications --------------------------------------------------------------------------------

;; (device *request size blocking): a notification the system shows over the program, here said on
;; the log. The request's message is a C string at offset #x2D of the request (of #xC30 bytes) and the
;; result 0 *unverified*: neither reference declares the function; the layout is the homebrew SDKs'
;; OrbisNotificationRequest as remembered, and a PS5 test program writes its text at #x2D with a size
;; of #xC30
(defhle "libkernel" "sceKernelSendNotificationRequest" :ret :i32 :args ((device :i32) (req :addr) (size :usize) (blocking :i32))
  (when (and (/= req 0) (> size #x2D))
    (let ((msg (wrap 32 (+ req #x2D))))
      (say 0 "notification: " (text msg (cstr-len msg (wrap 32 (min 1023 (- size #x2E))))))))
  0)

;;; ---- the disc map (libSceDiscMap: Fios2 asks where a file's bytes lie) -----------------------------
;;; no bitmap: every request is read from the package, as shadPS4's src/core/libraries/disc_map

(defconstant +disc-map-error-no-bitmap-info+ #x81100004)
(defhle "libSceDiscMap" "sceDiscMapIsRequestOnHDD" :ret :i32 :args ((path :addr) (offset :i64) (nbytes :i64) (ret :addr)) +disc-map-error-no-bitmap-info+)
(defhle "libSceDiscMap" "sceDiscMapGetPackageSize" :ret :i32 :args ((flags :i64) (r1 :addr) (r2 :addr)) +disc-map-error-no-bitmap-info+)
(defhle "libSceDiscMap" "Func_7C980FFB0AA27E7A" :ret :u64 :args ((path :u64) (offset :u64) (nbytes :u64) (flags :u64) (r1 :u64) (r2 :u64))
  (when (/= flags 0) (mem-write 32 flags 0 :le))
  (when (/= r1 0) (mem-write 32 r1 0 :le))
  (when (/= r2 0) (mem-write 32 r2 0 :le))
  0)
(defhle "libSceDiscMap" "sceDiscMapUnknown_fJgP_plus_wqifno" :ret :i32
  :args ((path :addr) (offset :i64) (size :i64) (location :addr) (lba :addr) (lba-count :addr))
  (when (/= location 0) (mem-write 32 location 0 :le))
  (when (/= lba 0) (mem-write 64 lba 0 :le))
  (when (/= lba-count 0) (mem-write 64 lba-count 0 :le))
  0)
(defhle "libSceDiscMap" "sceDiscMapUnknown_ioKMruft1ek" :ret :i32
  :args ((path :addr) (offset :i64) (size :i64) (flags :addr) (out1 :addr) (out2 :addr))
  (when (/= flags 0) (mem-write 32 flags 0 :le))
  (when (/= out1 0) (mem-write 32 out1 0 :le))
  (when (/= out2 0) (mem-write 32 out2 0 :le))
  0)

;;; ---- hardware zlib decompression (libSceZlib) -----------------------------------------------------
;;; Synchronous decompression through lib:inflate (raw deflate, PS4/PS5 HW Zlib stream) with
;;; lib:zlib-inflate fallback, recording each request's output size and status in a 64-slot ring.

(defconstant +zlib-error-invalid-arg+ #x80C90001)
(defconstant +zlib-error-not-init+ #x80C90002)
(defconstant +zlib-error-inflate+ #x80C90005)
(declaim (type u8 *zlib-init*) (type u64 *zlib-next*)
         (type (simple-array u32 (64)) *zlib-len* *zlib-status*))
(defparameter *zlib-init* 0)
(defparameter *zlib-next* 1)
(defparameter *zlib-len* (make-array 64 :element-type 'u32 :initial-element 0))
(defparameter *zlib-status* (make-array 64 :element-type 'u32 :initial-element 0))

(defhle "libSceZlib" "sceZlibInitialize" :ret :i32 :args ((buffer :addr) (length :u64))
  (setq *zlib-init* 1) 0)
(defhle "libSceZlib" "sceZlibFinalize" :ret :i32 :args ()
  (setq *zlib-init* 0) 0)
(defhle "libSceZlib" "sceZlibInflate" :ret :i32
  :args ((source :addr) (source-length :u32) (destination :addr) (destination-length :u32) (request-id :addr))
  (cond ((= *zlib-init* 0) +zlib-error-not-init+)
        ((or (= source 0) (= destination 0) (= (wrap 32 source-length) 0) (= (wrap 32 destination-length) 0))
         +zlib-error-invalid-arg+)
        (t (let* ((id *zlib-next*) (slot (logand id 63))
                  (r (lib:inflate (wrap 32 source) (wrap 32 source-length)
                                  (wrap 32 destination) (wrap 32 destination-length))))
             (declare (type u64 id slot) (type (signed-byte 64) r))
             (when (< r 0)
               (setq r (lib:zlib-inflate (wrap 32 source) (wrap 32 source-length)
                                         (wrap 32 destination) (wrap 32 destination-length))))
             (setq *zlib-next* (+ id 1))
             (if (>= r 0)
                 (setf (aref *zlib-len* slot) (wrap 32 r) (aref *zlib-status* slot) 0)
                 (setf (aref *zlib-len* slot) 0 (aref *zlib-status* slot) +zlib-error-inflate+))
             (when (/= request-id 0) (mem-write 64 request-id id :le))
             0))))
(defhle "libSceZlib" "sceZlibWaitForDone" :ret :i32 :args ((request-id :addr) (timeout :addr))
  (cond ((= *zlib-init* 0) +zlib-error-not-init+)
        ((= request-id 0) +zlib-error-invalid-arg+)
        (t 0)))
(defhle "libSceZlib" "sceZlibGetResult" :ret :i32
  :args ((request-id :u64) (destination-length :addr) (status :addr))
  (if (= *zlib-init* 0)
      +zlib-error-not-init+
      (let ((slot (logand request-id 63)))
        (declare (type u64 slot))
        (when (/= destination-length 0) (mem-write 32 destination-length (aref *zlib-len* slot) :le))
        (when (/= status 0) (mem-write 32 status (aref *zlib-status* slot) :le))
        0)))

;;; ---- background file transfer (libSceBgft): no active downloads -----------------------------------

(defconstant +bgft-error-invalid-arg+ #x80990001)
(defconstant +bgft-error-not-init+ #x80990002)
(defconstant +bgft-error-not-found+ #x80990005)
(declaim (type u8 *bgft-init*) (type u32 *bgft-next-task*))
(defparameter *bgft-init* 0)
(defparameter *bgft-next-task* 1)

(defhle "libSceBgft" "sceBgftServiceInit" :ret :i32 :args ((param :addr)) (setq *bgft-init* 1) 0)
(defhle "libSceBgft" "sceBgftServiceTerm" :ret :i32 :args () (setq *bgft-init* 0) 0)
(defhle "libSceBgft" "sceBgftServiceIntInit" :ret :i32 :args ((param :addr)) (setq *bgft-init* 1) 0)
(defhle "libSceBgft" "sceBgftServiceIntTerm" :ret :i32 :args () (setq *bgft-init* 0) 0)
(defhle "libSceBgft" "sceBgftServiceDownloadRegisterTask" :ret :i32 :args ((param :addr) (task-id :addr))
  (cond ((= *bgft-init* 0) +bgft-error-not-init+)
        ((or (= param 0) (= task-id 0)) +bgft-error-invalid-arg+)
        (t (let ((id *bgft-next-task*))
             (setq *bgft-next-task* (+ id 1))
             (mem-write 32 task-id id :le)
             0))))
(defhle "libSceBgft" "sceBgftServiceDownloadRegisterTaskByStorageEx" :ret :i32
  :args ((param :addr) (task-id :addr))
  (cond ((= *bgft-init* 0) +bgft-error-not-init+)
        ((or (= param 0) (= task-id 0)) +bgft-error-invalid-arg+)
        (t (let ((id *bgft-next-task*))
             (setq *bgft-next-task* (+ id 1))
             (mem-write 32 task-id id :le)
             0))))
(defhle "libSceBgft" "sceBgftServiceDownloadStartTask" :ret :i32 :args ((task-id :i32))
  (if (= *bgft-init* 0) +bgft-error-not-init+ 0))
(defhle "libSceBgft" "sceBgftServiceDownloadStartTaskAll" :ret :i32 :args ()
  (if (= *bgft-init* 0) +bgft-error-not-init+ 0))
(defhle "libSceBgft" "sceBgftServiceDownloadStopTask" :ret :i32 :args ((task-id :i32))
  (if (= *bgft-init* 0) +bgft-error-not-init+ 0))
(defhle "libSceBgft" "sceBgftServiceDownloadStopTaskAll" :ret :i32 :args ()
  (if (= *bgft-init* 0) +bgft-error-not-init+ 0))
(defhle "libSceBgft" "sceBgftServiceDownloadPauseTask" :ret :i32 :args ((task-id :i32))
  (if (= *bgft-init* 0) +bgft-error-not-init+ 0))
(defhle "libSceBgft" "sceBgftServiceDownloadPauseTaskAll" :ret :i32 :args ()
  (if (= *bgft-init* 0) +bgft-error-not-init+ 0))
(defhle "libSceBgft" "sceBgftServiceDownloadResumeTask" :ret :i32 :args ((task-id :i32))
  (if (= *bgft-init* 0) +bgft-error-not-init+ 0))
(defhle "libSceBgft" "sceBgftServiceDownloadResumeTaskAll" :ret :i32 :args ()
  (if (= *bgft-init* 0) +bgft-error-not-init+ 0))
(defhle "libSceBgft" "sceBgftServiceDownloadFindTaskByContentId" :ret :i32
  :args ((content-id :addr) (sub-type :i32) (task-id :addr))
  (cond ((= *bgft-init* 0) +bgft-error-not-init+)
        ((or (= content-id 0) (= task-id 0)) +bgft-error-invalid-arg+)
        (t (mem-write 32 task-id #xFFFFFFFF :le) +bgft-error-not-found+)))
(defhle "libSceBgft" "sceBgftServiceDownloadGetProgress" :ret :i32 :args ((task-id :i32) (progress :addr))
  (cond ((= *bgft-init* 0) +bgft-error-not-init+)
        ((= progress 0) +bgft-error-invalid-arg+)
        (t (guest-zero (wrap 32 progress) 32) 0)))
(defhle "libSceBgft" "sceBgftServiceDownloadGetTaskStatus" :ret :i32 :args ((task-id :i32) (status :addr))
  (cond ((= *bgft-init* 0) +bgft-error-not-init+)
        ((= status 0) +bgft-error-invalid-arg+)
        (t (mem-write 32 status 0 :le) 0)))

;;; ---- remote play (libSceRemoteplay): remaining calls (Initialize/GetConnectionStatus/Terminate in np.lisp)


;;; ---- Companion App utilities & HTTP daemon (no companion device connected) ------------------------

(defconstant +comp-error-no-event+ #x80E50004)
(defconstant +comp-error-invalid-arg+ #x80E50002)
(declaim (type u8 *comp-util-init* *comp-httpd-init*))
(defparameter *comp-util-init* 0)
(defparameter *comp-httpd-init* 0)

(defhle "libSceCompanionUtil" "sceCompanionUtilInitialize" :ret :i32 :args ((param :addr))
  (setq *comp-util-init* 1) 0)
(defhle "libSceCompanionUtil" "sceCompanionUtilTerminate" :ret :i32 :args ()
  (setq *comp-util-init* 0) 0)
(defhle "libSceCompanionUtil" "sceCompanionUtilOptParamInitialize" :ret :i32 :args ((param :addr))
  (if (= param 0) +comp-error-invalid-arg+ (progn (guest-zero (wrap 32 param) 16) 0)))
(defhle "libSceCompanionUtil" "sceCompanionUtilGetEvent" :ret :i32 :args ((event :addr))
  (if (= event 0) +comp-error-invalid-arg+ +comp-error-no-event+))
(defhle "libSceCompanionUtil" "sceCompanionUtilGetRemoteOskEvent" :ret :i32 :args ((event :addr))
  (if (= event 0) +comp-error-invalid-arg+ +comp-error-no-event+))
(defhle "libSceCompanionUtil" "sceCompanionUtilGetUserId" :ret :i32 :args ((user-id :addr))
  (if (= user-id 0) +comp-error-invalid-arg+ (progn (mem-write 32 user-id #xFFFFFFFF :le) 0)))

(defhle "libSceCompanionHttpd" "sceCompanionHttpdInitialize" :ret :i32 :args ((param :addr))
  (setq *comp-httpd-init* 1) 0)
(defhle "libSceCompanionHttpd" "sceCompanionHttpdTerminate" :ret :i32 :args ()
  (setq *comp-httpd-init* 0) 0)
(defhle "libSceCompanionHttpd" "sceCompanionHttpdOptParamInitialize" :ret :i32 :args ((param :addr))
  (if (= param 0) +comp-error-invalid-arg+ (progn (guest-zero (wrap 32 param) 32) 0)))
(defhle "libSceCompanionHttpd" "sceCompanionHttpdGetEvent" :ret :i32 :args ((event :addr))
  (if (= event 0) +comp-error-invalid-arg+ +comp-error-no-event+))
(defhle "libSceCompanionHttpd" "sceCompanionHttpdGetUserId" :ret :i32 :args ((trans-id :i32) (user-id :addr))
  (if (= user-id 0) +comp-error-invalid-arg+ (progn (mem-write 32 user-id #xFFFFFFFF :le) 0)))

;;; ---- signals --------------------------------------------------------------------------------------
;;; masks and POSIX actions are kept nowhere: an old set or action reads empty (sigset_t: 128 bits;
;;; struct sigaction: handler, flags, mask: 32 bytes). The exception handlers (sceKernelRaiseException's
;;; signals) are thread.lisp's

(defhle "libkernel" "_sigprocmask" :ret :i32 :args ((how :i32) (set :addr) (oset :addr)) (when (/= oset 0) (mem-write 128 oset 0 :le)) 0)
(defhle "libkernel" "sigprocmask" :ret :i32 :args ((how :i32) (set :addr) (oset :addr)) (when (/= oset 0) (mem-write 128 oset 0 :le)) 0)
(defhle "libkernel" "_sigaction" :ret :i32 :args ((sig :i32) (act :addr) (oact :addr))
  (when (/= oact 0) (mem-write 128 oact 0 :le) (mem-write 128 (+ oact 16) 0 :le))
  0)
(defhle "libkernel" "sigaction" :ret :i32 :args ((sig :i32) (act :addr) (oact :addr))
  (when (/= oact 0) (mem-write 128 oact 0 :le) (mem-write 128 (+ oact 16) 0 :le))
  0)
;; signal sets (sigset_t: four 32-bit words, signal N at bit N - 1), as shadPS4's
;; src/core/libraries/kernel/threads/exception.cpp
(defhle "libkernel" "sigemptyset" :ret :i32 :args ((set :addr)) (mem-write 128 set 0 :le) 0)
(defhle "libkernel" "sigfillset" :ret :i32 :args ((set :addr)) (mem-write 128 set (1- (ash 1 128)) :le) 0)
(defun sigset-bit (set sig on)
  (declare (type u64 set sig on))
  (if (or (< sig 1) (> sig 128))
      (progn (set-errno 22) #xFFFFFFFF)                ; EINVAL, -1
      (let* ((w (+ set (* 4 (floor (- sig 1) 32)))) (b (ash 1 (mod (- sig 1) 32))) (v (mem-read 32 w :le)))
        (mem-write 32 w (if (= on 1) (logior v b) (logand v (lognot b))) :le)
        0)))
(defhle "libkernel" "sigaddset" :ret :i32 :args ((set :addr) (sig :i32)) (sigset-bit set sig 1))
(defhle "libkernel" "sigdelset" :ret :i32 :args ((set :addr) (sig :i32)) (sigset-bit set sig 0))
;; the page size: 16 KiB (shadPS4's kernel.cpp posix_getpagesize)
(defhle "libkernel" "getpagesize" :ret :i32 :args () #x4000)
(defhle "libkernel" "_sceKernelRtldSetApplicationHeapAPI" :ret :void :args ((api :addr)) 0)
(defhle "libkernel" "sceLibcHeapGetTraceInfo" :ret :void :args ((info :addr)) 0)

;;; ---- the mouse and the motion controller ------------------------------------------------------------

;; the mouse (libSceMouse, KytyPS5's): one, never moved; a read gives no samples
(defconstant +mouse-error-invalid-arg+ #x80DF0001)
(defconstant +mouse-error-invalid-handle+ #x80DF0003)
(defconstant +mouse-error-no-handle+ #x80DF0008)

(defhle "libSceMouse" "sceMouseInit" :ret :i32 :args () 0)
(defhle "libSceMouse" "sceMouseOpen" :ret :i32 :args ((user :i32) (type :i32) (index :i32) (param :addr))
  (if (or (/= (wrap 32 type) 0) (> (wrap 32 index) 1)) +mouse-error-invalid-arg+ 1))
(defhle "libSceMouse" "sceMouseClose" :ret :i32 :args ((handle :i32)) (if (= (wrap 32 handle) 0) +mouse-error-invalid-handle+ 0))
(defhle "libSceMouse" "sceMouseRead" :ret :i32 :args ((handle :i32) (data :addr) (num :i32))
  (cond ((or (= (wrap 32 handle) 0) (>= (wrap 32 handle) #x80000000)) +mouse-error-invalid-handle+)
        ((or (= data 0) (= (wrap 32 num) 0) (>= (wrap 32 num) #x80000000)) +mouse-error-invalid-arg+)
        (t 0)))
(defhle "libSceMouse" "sceMouseGetHandle" :ret :i32 :args ((user-id :i32) (type :i32) (index :i32))
  (if (and (= (wrap 32 type) 0) (<= (wrap 32 index) 1)) 1 +mouse-error-no-handle+))
(defhle "libSceMouse" "sceMouseDebugGetDeviceId" :ret :i32 :args ((handle :i32) (device-id :addr))
  (cond ((= (wrap 32 handle) 0) +mouse-error-invalid-handle+)
        ((= device-id 0) +mouse-error-invalid-arg+)
        (t (mem-write 32 device-id 1 :le) 0)))
(defhle "libSceMouse" "sceMouseGetDeviceInfo" :ret :i32 :args ((device :i32) (info :addr))
  (if (= info 0) +mouse-error-invalid-arg+ (progn (guest-zero (wrap 32 info) 32) 0)))
(defhle "libSceMouse" "sceMouseReadAbsolutePosition" :ret :i32 :args ((handle :i32) (data :addr) (num :i32))
  (cond ((= (wrap 32 handle) 0) +mouse-error-invalid-handle+)
        ((or (= data 0) (= (wrap 32 num) 0)) +mouse-error-invalid-arg+)
        (t 0)))
(defhle "libSceMouse" "sceMouseResetAbsolutePosition" :ret :i32 :args ((handle :i32) (x :u16) (y :u16))
  (if (= (wrap 32 handle) 0) +mouse-error-invalid-handle+ 0))
(defhle "libSceMouse" "sceMouseSetAbsoluteHighPrecisionMode" :ret :i32 :args ((handle :i32) (mode :i32))
  (if (= (wrap 32 handle) 0) +mouse-error-invalid-handle+ 0))
(defhle "libSceMouse" "sceMouseSetAbsoluteVirtualScreenSize" :ret :i32 :args ((handle :i32) (size :i32))
  (if (= (wrap 32 handle) 0) +mouse-error-invalid-handle+ 0))
(defhle "libSceMouse" "sceMouseSetHandType" :ret :i32 :args ((handle :i32) (type :u32))
  (if (= (wrap 32 handle) 0) +mouse-error-invalid-handle+ 0))
(defhle "libSceMouse" "sceMouseSetPointerSpeed" :ret :i32 :args ((handle :i32) (speed :u32))
  (if (= (wrap 32 handle) 0) +mouse-error-invalid-handle+ 0))
(defhle "libSceMouse" "sceMouseExtensionGetCursor" :ret :i32 :args ((handle :i32) (cursor :addr))
  (cond ((= (wrap 32 handle) 0) +mouse-error-invalid-handle+)
        ((= cursor 0) +mouse-error-invalid-arg+)
        (t (mem-write 32 cursor 0 :le) 0)))
(defhle "libSceMouse" "sceMouseExtensionRead" :ret :i32 :args ((handle :i32) (data :addr) (size :u32) (num :i32))
  (cond ((= (wrap 32 handle) 0) +mouse-error-invalid-handle+)
        ((or (= data 0) (= (wrap 32 num) 0)) +mouse-error-invalid-arg+)
        (t 0)))
(defhle "libSceMouse" "sceMouseExtensionReadState" :ret :i32 :args ((handle :i32) (state :addr) (size :u32))
  (cond ((= (wrap 32 handle) 0) +mouse-error-invalid-handle+)
        ((= state 0) +mouse-error-invalid-arg+)
        (t (when (> (wrap 32 size) 0) (guest-zero (wrap 32 state) (min (wrap 32 size) 256))) 0)))
(defhle "libSceMouse" "sceMouseExtensionScalePosition" :ret :i32 :args ((position :addr) (scale :u16))
  (if (= position 0) +mouse-error-invalid-arg+ 0))
(defhle "libSceMouse" "sceMouseExtensionSetConfig" :ret :i32 :args ((handle :i32) (config :addr))
  (if (= (wrap 32 handle) 0) +mouse-error-invalid-handle+ 0))
(defhle "libSceMouse" "sceMouseExtensionSetCursor" :ret :i32 :args ((handle :i32) (cursor :i32))
  (if (= (wrap 32 handle) 0) +mouse-error-invalid-handle+ 0))
(defhle "libSceMouse" "sceMouseDeviceOpen" :ret :i32 :args () 1)

;; the motion controller (libSceMove): none attached
(defconstant +move-error-invalid-arg+ #x80ED0001)
(defconstant +move-error-invalid-handle+ #x80ED0003)
(defconstant +move-error-not-connected+ #x80ED0006)
(declaim (type u8 *move-init*))
(defparameter *move-init* 0)

(defhle "libSceMove" "sceMoveInit" :ret :i32 :args () (setq *move-init* 1) 0)
(defhle "libSceMove" "sceMoveTerm" :ret :i32 :args () (setq *move-init* 0) 0)
(defhle "libSceMove" "sceMoveOpen" :ret :i32 :args ((user-id :i32) (type :i32) (index :i32))
  (if (> (wrap 32 index) 3) +move-error-invalid-arg+ (+ 1 (wrap 32 index))))
(defhle "libSceMove" "sceMoveClose" :ret :i32 :args ((handle :i32))
  (if (or (= (wrap 32 handle) 0) (> (wrap 32 handle) 4)) +move-error-invalid-handle+ 0))
(defhle "libSceMove" "sceMoveIsValidHandle" :ret :i32 :args ((handle :i32))
  (if (and (>= (wrap 32 handle) 1) (<= (wrap 32 handle) 4)) 1 0))
(defhle "libSceMove" "sceMoveGetDeviceId" :ret :i32 :args ((handle :i32) (device-id :addr))
  (if (= device-id 0) +move-error-invalid-arg+ (progn (mem-write 32 device-id #xFFFFFFFF :le) +move-error-not-connected+)))
(defhle "libSceMove" "sceMoveGetDeviceInfo" :ret :i32 :args ((handle :i32) (info :addr))
  (if (= info 0) +move-error-invalid-arg+ (progn (guest-zero (wrap 32 info) 32) +move-error-not-connected+)))
(defhle "libSceMove" "sceMoveGetBluetoothAddress" :ret :i32 :args ((handle :i32) (address :addr))
  (if (= address 0) +move-error-invalid-arg+ +move-error-not-connected+))
(defhle "libSceMove" "sceMoveGetCalibrationInfo" :ret :i32 :args ((handle :i32) (info :addr))
  (if (= info 0) +move-error-invalid-arg+ +move-error-not-connected+))
(defhle "libSceMove" "sceMoveWriteCalibrationInfo" :ret :i32 :args ((handle :i32) (info :addr))
  (if (= info 0) +move-error-invalid-arg+ +move-error-not-connected+))
(defhle "libSceMove" "sceMoveGetExtensionPortInfo" :ret :i32 :args ((handle :i32) (data :addr))
  (if (= data 0) +move-error-invalid-arg+ +move-error-not-connected+))
(defhle "libSceMove" "sceMoveReadStateLatest" :ret :i32 :args ((handle :i32) (data :addr))
  (if (= data 0) +move-error-invalid-arg+ (progn (guest-zero (wrap 32 data) 64) +move-error-not-connected+)))
(defhle "libSceMove" "sceMoveReadStateRecent" :ret :i32
  :args ((handle :i32) (timestamp :i64) (data :addr) (out-count :addr))
  (cond ((or (= data 0) (= out-count 0)) +move-error-invalid-arg+)
        (t (mem-write 32 out-count 0 :le) +move-error-not-connected+)))
(defhle "libSceMove" "sceMoveReadStateRecentForTracker" :ret :i32
  :args ((handle :i32) (timestamp :i64) (data :addr) (out-count :addr))
  (cond ((or (= data 0) (= out-count 0)) +move-error-invalid-arg+)
        (t (mem-write 32 out-count 0 :le) +move-error-not-connected+)))

;;; ---- audio out (libSceAudioOut) ---------------------------------------------------------------------
;;; Ports by handle (1..8): their grain (samples per output call), rate, type and format (the low
;;; byte of the open's param: 0..2 s16 mono, stereo, 8 channels, 3..5 the same in float, 6 and 7 s16
;;; and float 8 channels in the standard order, as [KYTYPS5] src/libs/audio.cpp AudioOutOpen reads
;;; it). An output call sleeps for its buffer's time (grain / rate), which is what paces a game's
;;; mixer thread; the samples are not played yet (TODO: to the host's audio sink, hosts.lisp's
;;; host-audio-block). The port state and pad speaker calls are audio.lisp's. Error codes as
;;; [KYTYPS5] src/libs/errno.h (INVALID_PORT #x80260003; #x80260004 is INVALID_POINTER)

;;; ---- audio out: port state & host audio output live in audio.lisp --------------------------------

;;; ---- the audio codec manager (libSceAjm): a context, no codec yet -----------------------------------

(defhle "libSceAjm" "sceAjmInitialize" :ret :i32 :args ((reserved :i64) (ctx :addr)) (mem-write 32 ctx 1 :le) 0)
(defhle "libSceAjm" "sceAjmModuleRegister" :ret :i32 :args ((ctx :u32) (codec :u32) (reserved :i64)) 0)
(defhle "libSceAjm" "sceAjmModuleUnregister" :ret :i32 :args ((ctx :u32) (codec :u32)) 0)
(defhle "libSceAjm" "sceAjmFinalize" :ret :i32 :args ((ctx :u32)) 0)

;;; ---- the PS5's system state ---------------------------------------------------------------------
;;; Not a PS5 Pro ("Trinity"): the operation mode 2, submode 0; GPO/GPI registers shared with ksce.lisp;
;;; a UUID from a counter (a run is the same each time). As [KYTYPS5] src/libs/libKernel.cpp answers them.
(declaim (type u64 *uuid-seq*) (type u32 *kernel-gpo* *kernel-gpi*))
(defparameter *uuid-seq* 0)
(defparameter *kernel-gpo* 0)
(defparameter *kernel-gpi* 0)
(defhle "libkernel" "sceKernelIsTrinityMode" :ret :i32 :args () 0)
(defhle "libkernel" "sceKernelGetOperationMode" :ret :void :args ((mode :addr) (submode :addr))
  (when (/= mode 0) (mem-write 32 mode 2 :le))
  (when (/= submode 0) (mem-write 32 submode 0 :le))
  0)
(defhle "libkernel" "sceKernelSetGPO" :ret :void :args ((bits :u32))
  (setq *kernel-gpo* (wrap 32 bits))
  0)
(defhle "libkernel" "sceKernelUuidCreate" :ret :i32 :args ((uuid :addr))
  (if (= uuid 0)
      #x80020016
      (progn (setq *uuid-seq* (wrap 64 (+ *uuid-seq* 1)))
             (mem-write 64 uuid #x4B49543A55554944 :le)       ; "DIUU:TIK", then the counter
             (mem-write 64 (+ uuid 8) *uuid-seq* :le)
             0)))

;;; ---- libSceCommonDialog internal client utilities ------------------------------------------------
;;; Running app id 1; dialog client finishes immediately with OK result and empty finish data.

(defhle "libSceCommonDialog" "_ZN3sce16CommonDialogUtil12getSelfAppIdEv" :ret :i32 :args () 1)
(defhle "libSceCommonDialog" "_ZN3sce16CommonDialogUtil6Client11closeModuleEv" :ret :i32 :args ((self :addr)) 0)
(defhle "libSceCommonDialog" "_ZN3sce16CommonDialogUtil6Client11updateStateEv" :ret :i32 :args ((self :addr)) 3)
(defhle "libSceCommonDialog" "_ZN3sce16CommonDialogUtil6Client15launchCmnDialogEv" :ret :i32 :args ((self :addr)) 0)
(defhle "libSceCommonDialog" "_ZN3sce16CommonDialogUtil6ClientD0Ev" :ret :void :args ((self :addr)) 0)
(defhle "libSceCommonDialog" "_ZN3sce16CommonDialogUtil6ClientD1Ev" :ret :void :args ((self :addr)) 0)
(defhle "libSceCommonDialog" "_ZN3sce16CommonDialogUtil6ClientD2Ev" :ret :void :args ((self :addr)) 0)
(defhle "libSceCommonDialog" "_ZNK3sce16CommonDialogUtil6Client10isCloseReqEv" :ret :i32 :args ((self :addr)) 0)
(defhle "libSceCommonDialog" "_ZNK3sce16CommonDialogUtil6Client13getFinishDataEPvm" :ret :i32
  :args ((self :addr) (data :addr) (size :u64))
  (when (and (/= data 0) (> size 0)) (guest-zero (wrap 32 data) (min size 256)))
  0)
(defhle "libSceCommonDialog" "_ZNK3sce16CommonDialogUtil6Client14getClientStateEv" :ret :i32 :args ((self :addr)) 3)
(defhle "libSceCommonDialog" "_ZNK3sce16CommonDialogUtil6Client19isInitializedStatusEv" :ret :i32 :args ((self :addr)) 1)
(defhle "libSceCommonDialog" "_ZNK3sce16CommonDialogUtil6Client8getAppIdEv" :ret :i32 :args ((self :addr)) 1)
(defhle "libSceCommonDialog" "_ZNK3sce16CommonDialogUtil6Client8isFinishEv" :ret :i32 :args ((self :addr)) 1)

;;; ---- unimplemented exports (logged once via hle-todo-call) --------------------------------------
(defhle-todo "libSceSysmodule"
  "sceSysmodulePreloadModuleForLibkernel" :ret :i32 :args ()
  "sceSysmoduleIsCameraPreloaded" :ret :i32 :args ()
  "#5gs662NWKhE" :ret :i32 :args ()
  "#6XFxHG0KhBg" :ret :i32 :args ((id :u32) (args :usize) (argp :addr) (flags :u32) (res :addr))
  "#9Q9uHJVfB4w" :ret :i32 :args ()
  "#kMn8gDsKp9Y" :ret :i32 :args ((id :u32) (args :usize) (argp :addr) (flags :u32) (res :addr))
  "#uQqnJudN5fY" :ret :i32 :args ())
(defhle-todo "libSceDiscMap"
  "#5+vOlukvkfg" :ret :i32 :args ()
  "#fJgP+wqifno" :ret :i32
  :args ((path :addr) (offset :i64) (size :i64) (location :addr) (lba :addr) (lba-count :addr))
  "#ioKMruft1ek" :ret :i32
  :args ((path :addr) (offset :i64) (size :i64) (flags :addr) (out1 :addr) (out2 :addr)))
(defhle-todo "libSceRemoteplay"
  "sceRemoteplayApprove" :ret :i32 :args ()
  "sceRemoteplayClearAllRegistData" :ret :i32 :args ()
  "sceRemoteplayClearConnectHistory" :ret :i32 :args ()
  "sceRemoteplayConfirmDeviceRegist" :ret :i32 :args ()
  "sceRemoteplayDisableInputDevice" :ret :i32 :args ()
  "sceRemoteplayDisconnect" :ret :i32 :args ()
  "sceRemoteplayEnableInputDevice" :ret :i32 :args ()
  "sceRemoteplayGeneratePinCode" :ret :i32 :args ()
  "sceRemoteplayGetApMode" :ret :i32 :args ()
  "sceRemoteplayGetClientInfo" :ret :i32 :args ()
  "sceRemoteplayGetConnectHistory" :ret :i32 :args ()
  "sceRemoteplayGetConnectUserId" :ret :i32 :args ()
  "sceRemoteplayGetMbusDeviceInfo" :ret :i32 :args ()
  "sceRemoteplayGetOperationStatus" :ret :i32 :args ()
  "sceRemoteplayGetPrimaryUserId" :ret :i32 :args ()
  "sceRemoteplayGetRemoteplayStatus" :ret :i32 :args ()
  "sceRemoteplayGetRpMode" :ret :i32 :args ()
  "sceRemoteplayImeClose" :ret :i32 :args ()
  "sceRemoteplayImeFilterResult" :ret :i32 :args ()
  "sceRemoteplayImeGetEvent" :ret :i32 :args ()
  "sceRemoteplayImeNotify" :ret :i32 :args ()
  "sceRemoteplayImeNotifyEventResult" :ret :i32 :args ()
  "sceRemoteplayImeOpen" :ret :i32 :args ()
  "sceRemoteplayImeSetCaret" :ret :i32 :args ()
  "sceRemoteplayImeSetText" :ret :i32 :args ()
  "sceRemoteplayIsRemoteOskReady" :ret :i32 :args ()
  "sceRemoteplayIsRemotePlaying" :ret :i32 :args ()
  "sceRemoteplayIsRemoteViewering" :ret :i32 :args ()
  "sceRemoteplayNotifyCanWakeup" :ret :i32 :args ()
  "sceRemoteplayNotifyMbusDeviceRegistComplete" :ret :i32 :args ()
  "sceRemoteplayNotifyNpPushWakeup" :ret :i32 :args ()
  "sceRemoteplayNotifyPinCodeError" :ret :i32 :args ()
  "sceRemoteplayNotifySubmitCode" :ret :i32 :args ()
  "sceRemoteplayNotifyUserDelete" :ret :i32 :args ()
  "sceRemoteplayPrintAllRegistData" :ret :i32 :args ()
  "sceRemoteplayProhibit" :ret :i32 :args ()
  "sceRemoteplayProhibitStreaming" :ret :i32 :args ()
  "sceRemoteplayRegistCallback" :ret :i32 :args ()
  "sceRemoteplayServerLock" :ret :i32 :args ()
  "sceRemoteplayServerUnLock" :ret :i32 :args ()
  "sceRemoteplaySetApMode" :ret :i32 :args ()
  "sceRemoteplaySetLogLevel" :ret :i32 :args ()
  "sceRemoteplaySetProhibition" :ret :i32 :args ()
  "sceRemoteplaySetProhibitionForVsh" :ret :i32 :args ()
  "sceRemoteplaySetRpMode" :ret :i32 :args ()
  "sceRemoteplayUnregistCallback" :ret :i32 :args ()
  "#HV7jZe1frbM" :ret :i32 :args ())
(defhle-todo "libSceCompanionHttpd"
  "sceCompanionHttpdStart" :ret :i32 :args ()
  "sceCompanionHttpdStop" :ret :i32 :args ()
  "sceCompanionHttpdAddHeader" :ret :i32 :args ((key :addr) (val :addr) (res :addr))
  "sceCompanionHttpdSetBody" :ret :i32 :args ((body :addr) (len :usize) (res :addr))
  "sceCompanionHttpdSetStatus" :ret :i32 :args ((status :i32) (res :addr))
  "sceCompanionHttpdRegisterRequestCallback" :ret :i32 :args ((cb :addr) (param :addr))
  "sceCompanionHttpdUnregisterRequestCallback" :ret :i32 :args ()
  "sceCompanionHttpdRegisterRequestBodyCallback" :ret :i32 :args ((cb :addr) (param :addr))
  "sceCompanionHttpdUnregisterRequestBodyCallback" :ret :i32 :args ())
(defhle-todo "libSceMouse"
  "sceMouseConnectPort" :ret :i32 :args ()
  "sceMouseDisconnectAll" :ret :i32 :args ()
  "sceMouseDisconnectDevice" :ret :i32 :args ()
  "sceMouseDisconnectPort" :ret :i32 :args ()
  "sceMouseMbusInit" :ret :i32 :args ()
  "sceMouseSetProcessPrivilege" :ret :i32 :args ()
  "sceMouseVirtualDeviceAddDevice" :ret :i32 :args ()
  "sceMouseVirtualDeviceDeleteDevice" :ret :i32 :args ()
  "sceMouseVirtualDeviceGetCursor" :ret :i32 :args ())
(defhle-todo "libSceMove"
  "sceMoveIsReproductionModel" :ret :i32 :args ((handle :i32))
  "sceMoveResetLightSphere" :ret :i32 :args ((handle :i32))
  "sceMoveSetCalibrationMode" :ret :i32 :args ((handle :i32) (mode :i32))
  "sceMoveSetExtensionPortOutput" :ret :i32 :args ((handle :i32) (data :addr))
  "sceMoveSetLightSphere" :ret :i32 :args ((handle :i32) (red :u8) (green :u8) (blue :u8))
  "sceMoveSetLightSphereForTracker" :ret :i32 :args ((handle :i32) (red :u8) (green :u8) (blue :u8))
  "sceMoveSetVibration" :ret :i32 :args ((handle :i32) (motor :u8)))
(defhle-todo "libSceCommonDialog"
  "_ZNK3sce16CommonDialogUtil6Client9getResultEv" :ret :i32 :args ((self :addr))
  "#8q7icGBWIrA" :ret :i32 :args ()
  "#D-V35OhFeIM" :ret :i32 :args ()
  "#QXFsLON5QWw" :ret :i32 :args ()
  "#SDpCfY9uB0g" :ret :i32 :args ((self :addr))
  "#Zaa6fhiKQDE" :ret :i32 :args ((self :addr))
  "#aUS4PgJye98" :ret :i32 :args ((self :addr))
  "#afLdI6i0lQw" :ret :i32 :args ((param :addr))
  "#mVRnPerBcK0" :ret :i32 :args ((self :addr))
  "#p9TTq4bLdFU" :ret :i32 :args ()
  "#q3-8WWCG2N0" :ret :i32 :args ()
  "#txNJzxX6yrA" :ret :i32 :args ()
  "#yxjgDvqUbGQ" :ret :i32 :args ((self :addr)))
