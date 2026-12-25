;;;; kernel.lisp - the process, its modules, time, and the variables the system exports.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; SceProcessmgr and SceLibKernel's process calls: the process parameters
;;;; (the eboot's sceProcessParam), its ID, its exit. Time: the process's
;;;; time in microseconds is the guest's clock (params.lisp: the instructions
;;;; run at 444 MHz); the system's real-time clock starts at a fixed date, so
;;;; that a run is the same each time: 2013-01-01 00:00:00 UTC, as a tick
;;;; (microseconds since 0001-01-01) [VITAHEADERS psp2/rtc.h]. The module
;;;; manager knows the modules the loader placed; SceSysmodule's system
;;;; modules are the HLE's, loaded as soon as asked. The variables the system
;;;; exports that no loaded module does: SceLibcParam's __sce_libcparam (a
;;;; pointer to the SceLibcParam the process parameters point at, #x2C) and
;;;; ScePerf's capture flag pointer (to a zero word) [SCARLETNX
;;;; src/vita/hle/hle.c, vita_hle_variables; the offset as vita-headers'
;;;; SceProcessParam has it, which LittleBigPlanet's agrees with].

(in-package :sys.vita)

(defconstant +process-id+ #x10005)
(defconstant +rtc-epoch-tick+ (* (+ 719162 15706) 86400 1000000))   ; 2013-01-01 00:00 in microseconds since 0001-01-01

(defun process-usec () (floor *cpu-insns* +insns-per-usec+))

;;; ---- the system's variables ---------------------------------------------------------------------------

(defconstant +hle-vars+ (+ +kdata-base+ #x3000))   ; the HLE's exported variables, 16 bytes each

(defun hle-variable (lib nid)
  (declare (type u32 lib nid) (ignorable lib))
  (cond ((= nid #xDF084DFA)                     ; SceLibcParam::__sce_libcparam
         (let ((pp (aref *mod-procparam* 0)) (v +hle-vars+))
           (mem-write 32 v (if (and (/= pp 0) (>= (mem-read 32 pp :le) #x30)) (mem-read 32 (+ pp #x2C) :le) 0) :le)
           v))
        ((= nid #x936A5F31)                     ; ScePerf::_pLibPerfCaptureFlagPtr
         (let ((v (+ +hle-vars+ 16)))
           (mem-write 32 v (+ v 4) :le)
           (mem-write 32 (+ v 4) 0 :le)
           v))
        (t 0)))

;;; ---- the process --------------------------------------------------------------------------------------

(defvhle "sceKernelGetProcessParam" :ret :u32 :args () (aref *mod-procparam* 0))
(defvhle "sceKernelGetProcessId" :ret :u32 :args () +process-id+)
(defvhle "sceKernelExitProcess" :ret :u32 :args ((code :i32))
  (say 1 "kernel: the process exits (" (hex code 8) ")")
  (setq *cpu-stopped* 1 *exit-code* code *cpu-pc-set* 1)
  0)

;; the standard streams' descriptors (io.lisp writes descriptors 1 and 2 to the host's)
;; NIDs as vita-headers' db.yml has them for SceProcessmgr (unsure: not in ScarletNX's table)
(defvhle-nid #xC1727F59 "sceKernelGetStdin" :ret :u32 :args () 0)
(defvhle-nid #xE5AA625C "sceKernelGetStdout" :ret :u32 :args () 1)
(defvhle-nid #xFA5E3ADA "sceKernelGetStderr" :ret :u32 :args () 2)

;;; ---- time ---------------------------------------------------------------------------------------------

(defvhle "sceKernelGetProcessTimeWide" :ret :u64 :args () (process-usec))
(defvhle "sceKernelGetProcessTimeLow" :ret :u32 :args () (wrap 32 (process-usec)))
;; sceKernelGetProcessTime(SceKernelSysClock *): the time written there
(defvhle "sceKernelGetProcessTime" :ret :u64 :args ()
  (let ((p (gr 0)))
    (unless (= p 0) (mem-write 64 p (process-usec) :le))
    0))
(defvhle "sceKernelGetSystemTimeWide" :ret :u64 :args () (process-usec))
(defvhle "sceKernelPowerTick" :ret :u32 :args () 0)
;; gettimeofday: seconds and microseconds since 1970 (the epoch tick less 1970's)
(defvhle "sceKernelLibcGettimeofday" :ret :u32 :args ((tv :addr) (tz :addr))
  (let ((t70 (+ (- +rtc-epoch-tick+ (* 62135596800 1000000)) (process-usec))))
    (unless (= tv 0)
      (mem-write 32 tv (floor t70 1000000) :le)
      (mem-write 32 (+ tv 4) (mod t70 1000000) :le))
    0))

(defun rtc-tick () (+ +rtc-epoch-tick+ (process-usec)))

(defvhle "sceRtcGetCurrentTick" :ret :u32 :args ((out :addr)) (mem-write 64 out (rtc-tick) :le) 0)
(defvhle "sceRtcGetCurrentNetworkTick" :ret :u32 :args ((out :addr)) (mem-write 64 out (rtc-tick) :le) 0)
(defvhle "sceRtcGetTickResolution" :ret :u32 :args () 1000000)
(defvhle "sceRtcGetAccumulativeTime" :ret :u64 :args () (process-usec))

(defun days-from-civil (y m d)
  "days since 0001-01-01 of the proleptic Gregorian date Y-M-D"
  (declare (type u32 y m d))
  (civil-to-days y m d +civil-epoch-0001+))

;; SceDateTime: year u16, month, day, hour, minute, second u16, microsecond u32
(defun rtc-write-date (out tick)
  "the SceDateTime of TICK at OUT"
  (declare (type u32 out) (type u64 tick))
  (let* ((days (floor tick 86400000000)) (us (- tick (* days 86400000000)))
         (ymd (days-to-civil days +civil-epoch-0001+))
         (y (civil-year ymd)) (m (civil-month ymd)) (d (civil-day ymd)))
    (declare (type u64 days us) (type (signed-byte 64) ymd y m d))
    (mem-write 16 out y :le)
    (mem-write 16 (+ out 2) m :le)
    (mem-write 16 (+ out 4) d :le)
    (mem-write 16 (+ out 6) (floor us 3600000000) :le)
    (mem-write 16 (+ out 8) (mod (floor us 60000000) 60) :le)
    (mem-write 16 (+ out 10) (mod (floor us 1000000) 60) :le)
    (mem-write 32 (+ out 12) (mod us 1000000) :le)
    nil))

(defvhle "sceRtcGetCurrentClockLocalTime" :ret :u32 :args ((out :addr)) (rtc-write-date out (rtc-tick)) 0)
(defvhle "sceRtcSetTick" :ret :u32 :args ((out :u32) (tick :addr)) (rtc-write-date out (mem-read 64 tick :le)) 0)
(defvhle "sceRtcGetTick" :ret :u32 :args ((date :addr) (out :addr))
  (let ((days (days-from-civil (mem-read 16 date :le) (mem-read 16 (+ date 2) :le) (mem-read 16 (+ date 4) :le))))
    (mem-write 64 out (+ (* days 86400000000) (* (mem-read 16 (+ date 6) :le) 3600000000)
                         (* (mem-read 16 (+ date 8) :le) 60000000) (* (mem-read 16 (+ date 10) :le) 1000000)
                         (mem-read 32 (+ date 12) :le))
               :le)
    0))
(defconstant +ticks-1970+ (* 719162 86400 1000000))
;; time_t (seconds since 1970) and the 64-bit one, from and to SceDateTime
(defun date-tick (date)
  (declare (type u32 date))
  (+ (* (days-from-civil (mem-read 16 date :le) (mem-read 16 (+ date 2) :le) (mem-read 16 (+ date 4) :le)) 86400000000)
     (* (mem-read 16 (+ date 6) :le) 3600000000) (* (mem-read 16 (+ date 8) :le) 60000000)
     (* (mem-read 16 (+ date 10) :le) 1000000) (mem-read 32 (+ date 12) :le)))
(defvhle "sceRtcGetTime_t" :ret :u32 :args ((date :u32) (out :addr)) (mem-write 32 out (floor (- (date-tick date) +ticks-1970+) 1000000) :le) 0)
(defvhle "sceRtcGetTime64_t" :ret :u32 :args ((date :u32) (out :addr)) (mem-write 64 out (floor (- (date-tick date) +ticks-1970+) 1000000) :le) 0)
(defvhle "sceRtcSetTime_t" :ret :u32 :args ((out :addr) (time :i32)) (rtc-write-date out (+ +ticks-1970+ (* time 1000000))) 0)
(defvhle "sceRtcSetTime64_t" :ret :u32 :args ((out :addr) (time :u64)) (rtc-write-date out (+ +ticks-1970+ (* time 1000000))) 0)

(defvhle "sceRtcGetDayOfWeek" :ret :u32 :args ((y :u32) (m :u32) (d :u32)) (mod (+ (days-from-civil y m d) 1) 7))

;;; ---- modules ------------------------------------------------------------------------------------------

;; SceSysmodule: the system's modules are the HLE's; loading one is answered, and kept for IsLoaded
;; (SCE_SYSMODULE_LOADED 0, SCE_SYSMODULE_ERROR_UNLOADED #x805A1001) [VITAHEADERS psp2/sysmodule.h]; the
;; internal IDs (#x80000000 and above) as well
(declaim (type (simple-array u8 (1024)) *sysmod-loaded*))
(defparameter *sysmod-loaded* (make-array 1024 :element-type 'u8 :initial-element 0))
(defun sysmod-row (id) (declare (type u32 id)) (logand (logior id (ash id -21)) 1023))
(defun sysmod-load (id)
  (declare (type u32 id))
  (say 2 "kernel: system module " (hex id 4) " loaded")
  (setf (aref *sysmod-loaded* (sysmod-row id)) 1)
  0)
(defun sysmod-unload (id)
  (declare (type u32 id))
  (if (= (aref *sysmod-loaded* (sysmod-row id)) 0)
      #x805A1001
      (progn (setf (aref *sysmod-loaded* (sysmod-row id)) 0) 0)))
(defun sysmod-loaded (id)
  (declare (type u32 id))
  (if (= (aref *sysmod-loaded* (sysmod-row id)) 1) 0 #x805A1001))
(defvhle "sceSysmoduleLoadModule" :ret :u32 :args ((id :u32)) (sysmod-load id))
(defvhle "sceSysmoduleUnloadModule" :ret :u32 :args ((id :u32)) (sysmod-unload id))
(defvhle "sceSysmoduleIsLoaded" :ret :u32 :args ((id :u32)) (sysmod-loaded id))
(defvhle "sceSysmoduleLoadModuleInternal" :ret :u32 :args ((id :u32)) (sysmod-load id))
(defvhle "sceSysmoduleLoadModuleInternalWithArg" :ret :u32 :args ((id :u32)) (sysmod-load id))
(defvhle "sceSysmoduleUnloadModuleInternal" :ret :u32 :args ((id :u32)) (sysmod-unload id))
(defvhle "sceSysmoduleUnloadModuleInternalWithArg" :ret :u32 :args ((id :u32)) (sysmod-unload id))
(defvhle "sceSysmoduleIsLoadedInternal" :ret :u32 :args ((id :u32)) (sysmod-loaded id))

(defun module-uid (m) (declare (type u32 m)) (+ #x10001 (* 2 m)))

;; sceKernelGetModuleList(flags, SceUID *ids, SceSize *count): the loaded modules' UIDs
(defvhle "sceKernelGetModuleList" :ret :u32 :args ((flags :u32) (ids :addr) (count :addr))
  (let ((n (min *mod-count* (mem-read 32 count :le))))
    (dotimes (m n) (mem-write 32 (+ ids (* 4 m)) (module-uid m) :le))
    (mem-write 32 count n :le)
    0))

;; SceKernelModuleInfo (#x1B8 bytes): size 0, handle 4, flags 8, name #xC (28), ... tls #x58..#x64,
;; module_start #x68, module_stop #x6C, exidx and extab #x70..#x7C, segments from #x84 (24 bytes each: size,
;; perms, vaddr, memsz, flags, res)
(defun module-info-write (m info)
  "module M's SceKernelModuleInfo at INFO"
  (declare (type u32 m info))
  (guest-zero info #x1B8)
  (mem-write 32 info #x1B8 :le)
  (mem-write 32 (+ info 4) (module-uid m) :le)
  (guest-move (+ info #xC) (aref *mod-name* m) (cstr-len (aref *mod-name* m) 27))
  (mem-write 32 (+ info #x5C) (aref *mod-tls-image* m) :le)
  (mem-write 32 (+ info #x60) (aref *mod-tls-filesz* m) :le)
  (mem-write 32 (+ info #x64) (aref *mod-tls-memsz* m) :le)
  (mem-write 32 (+ info #x68) (aref *mod-start* m) :le)
  (mem-write 32 (+ info #x6C) (aref *mod-stop* m) :le)
  (let ((k 0))
    (declare (type u32 k))
    (dotimes (i 16)
      (let ((b (aref *modseg-base* (+ (* m 16) i))))
        (when (and (/= b 0) (< k 4))
          (let ((s (+ info #x84 (* 24 k))))
            (mem-write 32 s 24 :le)
            (mem-write 32 (+ s 8) b :le)
            (setq k (+ k 1)))))))
  0)

(defvhle "sceKernelGetModuleInfo" :ret :u32 :args ((uid :u32) (info :addr))
  (let ((m (floor (- uid #x10001) 2)))
    (if (or (< uid #x10001) (>= m *mod-count*)) +kerr-unknown-uid+ (module-info-write m info))))

;; sceKernelGetModuleInfoByAddr(addr, info): the module whose range holds ADDR (libc asks for the program's
;; at its start); the NID as vita-headers' db/360/SceLibKernel.yml names it (not in ScarletNX's table)
(defvhle-nid #xD11A5103 "sceKernelGetModuleInfoByAddr" :ret :u32 :args ((addr :u32) (info :u32))
  (let ((r +kerr-unknown-uid+))
    (declare (type u32 r))
    (dotimes (m *mod-count*)
      (when (and (= r +kerr-unknown-uid+) (>= addr (aref *mod-base* m)) (< addr (aref *mod-end* m)))
        (setq r (module-info-write m info))))
    r))

;; SceUlobjMgr: libult registers its protocol revision at its start (vita-headers: db/360/SceUlobjMgr.yml)
(defvhle-nid #x50F2F2AA "_sceUlobjMgrRegisterLibultProtocolRevision" :ret :u32 :args ((rev :u32)) 0)

