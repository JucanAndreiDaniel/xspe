;;;; powrprof.lisp - powrprof.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/powrprof/powrprof.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "powrprof.dll" :path "C:\\Windows\\System32\\powrprof.dll")

;;; ---- powrprof.dll implementations ([PROTON-WINE] dlls/powrprof/powrprof.c, [MSDOCS]) ----

(defun pwr-fill-caps (out)
  "fill SYSTEM_POWER_CAPABILITIES (76 bytes) at OUT"
  (declare (type u64 out))
  (guest-zero out 76)
  (mem-write 8 (+ out 0) 1)   ; PowerButtonPresent
  (mem-write 8 (+ out 3) 1)   ; SystemS1
  (mem-write 8 (+ out 5) 1)   ; SystemS3
  (mem-write 8 (+ out 7) 1)   ; SystemS5
  (mem-write 8 (+ out 9) 1)   ; FullWake
  (mem-write 8 (+ out 10) 1)  ; VideoDimPresent
  (mem-write 8 (+ out 11) 1)  ; ApmPresent
  (mem-write 8 (+ out 16) 0)  ; SystemBatteriesPresent (desktop AC)
  (mem-write 8 (+ out 20) 1)  ; AcOnLineWake
  (mem-write 32 (+ out 24) 4 :le) ; RtcWake = PowerSystemSleeping3
  (mem-write 8 (+ out 48) 1)  ; DiskSpinDown
  (mem-write 8 (+ out 65) 1)  ; ProcessorThrottle
  (mem-write 8 (+ out 66) 10) ; ProcessorMinThrottle
  (mem-write 8 (+ out 67) 100) ; ProcessorMaxThrottle
  nil)

(defwin32-stdcall "CallNtPowerInformation" :ret :i32 :args ((level :i32) (in-buf :addr) (in-size :u32) (out-buf :addr) (out-size :u32))
  (let ((lv (wrap 32 level)) (osz (wrap 32 out-size)))
    (declare (type u32 lv osz))
    (cond
      ((= lv 4) ; SystemPowerCapabilities (76 bytes)
       (cond ((or (= out-buf 0) (< osz 76)) +status-buffer-too-small+)
             (t (pwr-fill-caps out-buf) +status-success+)))
      ((= lv 5) ; SystemBatteryState (32 bytes)
       (cond ((or (= out-buf 0) (< osz 32)) +status-buffer-too-small+)
             (t (guest-zero out-buf 32)
                (mem-write 8 out-buf 1) ; AcOnLine = TRUE
                +status-success+)))
      ((= lv 11) ; ProcessorInformation (PROCESSOR_POWER_INFORMATION, 24 bytes per CPU)
       (cond ((or (= out-buf 0) (< osz 24)) +status-buffer-too-small+)
             (t (let ((ncpu (floor osz 24)))
                  (declare (type u32 ncpu))
                  (dotimes (i ncpu)
                    (let ((p (+ out-buf (* 24 i))))
                      (declare (type u64 p))
                      (mem-write 32 p i :le)           ; Number
                      (mem-write 32 (+ p 4) 3600 :le)  ; MaxMhz
                      (mem-write 32 (+ p 8) 3600 :le)  ; CurrentMhz
                      (mem-write 32 (+ p 12) 3600 :le) ; MhzLimit
                      (mem-write 32 (+ p 16) 1 :le)    ; MaxIdleState
                      (mem-write 32 (+ p 20) 0 :le)))) ; CurrentIdleState
                +status-success+)))
      ((= lv 12) ; SystemPowerInformation (16 bytes)
       (cond ((or (= out-buf 0) (< osz 16)) +status-buffer-too-small+)
             (t (guest-zero out-buf 16)
                (mem-write 32 out-buf 50 :le) ; MaxIdlenessAllowed
                +status-success+)))
      ((= lv 16) ; SystemExecutionState (4 bytes)
       (cond ((or (= out-buf 0) (< osz 4)) +status-buffer-too-small+)
             (t (mem-write 32 out-buf 0 :le) +status-success+)))
      (t +status-not-implemented+))))

(defwin32-stdcall "GetPwrCapabilities" :ret :u8 :args ((caps :addr))
  (cond ((= caps 0) (w32-set-last-error 87) 0)
        (t (pwr-fill-caps caps) 1)))

(defwin32-stdcall "IsPwrHibernateAllowed" :ret :u8 :args () 0)
(defwin32-stdcall "IsPwrShutdownAllowed" :ret :u8 :args () 1)
(defwin32-stdcall "IsPwrSuspendAllowed" :ret :u8 :args () 1)

;; [MSDOCS]: PlatformRoleDesktop = 1
(defwin32-stdcall "PowerDeterminePlatformRole" :ret :i32 :args () 1)
(defwin32-stdcall "PowerDeterminePlatformRoleEx" :ret :i32 :args ((version :u32)) 1)

(defwin32-stdcall "PowerGetActiveScheme" :ret :u32 :args ((root-key :addr) (polguid :addr))
  (cond ((= polguid 0) 87)
        (t (let ((p (kb-galloc #x40 16)))
             (declare (type u64 p))
             (cond ((= p 0) 8)
                   (t ;; GUID_TYPICAL_POWER_SETTINGS {381b4222-f694-41f0-9685-ff5bb260df2e}
                    (mem-write 32 p #x381B4222 :le)
                    (mem-write 16 (+ p 4) #xF694 :le)
                    (mem-write 16 (+ p 6) #x41F0 :le)
                    (mem-write 8 (+ p 8) #x96) (mem-write 8 (+ p 9) #x85)
                    (mem-write 8 (+ p 10) #xFF) (mem-write 8 (+ p 11) #x5B)
                    (mem-write 8 (+ p 12) #xB2) (mem-write 8 (+ p 13) #x60)
                    (mem-write 8 (+ p 14) #xDF) (mem-write 8 (+ p 15) #x2E)
                    (put-u64 polguid p)
                    0))))))

(defwin32-stdcall "PowerSetActiveScheme" :ret :u32 :args ((root-key :addr) (polguid :addr)) 0)

;;; STUBS (tools/winspec): 33. A stub says its name at its first call and returns 0.
(defwin32-stdcall "CanUserWritePwrScheme" :ret :u64 :args ())
(defwin32-stdcall "DeletePwrScheme" :ret :u8 :args ((ui-index :u32)) :win-ret win-boolean :win-args (win-uint))
(defwin32-stdcall "EnumPwrSchemes" :ret :u64 :args ((ptr1 :addr) (long2 :i64)))
(defwin32-stdcall "GetActivePwrScheme" :ret :u8 :args ((pui-id :addr)) :win-ret win-boolean :win-args (win-puint))
(defwin32-stdcall "GetCurrentPowerPolicies" :ret :u8 :args ((p-global-power-policy :addr) (p-power-policy :addr)) :win-ret win-boolean :win-args (win-pglobal_power_policy win-ppower_policy))
(defwin32-stdcall "GetPwrDiskSpindownRange" :ret :u8 :args ((range-max :addr) (range-min :addr)) :win-ret win-boolean :win-args (win-puint win-puint))
(defwin32-stdcall "IsAdminOverrideActive" :ret :u8 :args ((p :addr)) :win-ret win-boolean :win-args (win-padministrator_power_policy))
(defwin32-stdcall "PowerEnumerate" :ret :u32 :args ((key :addr) (scheme :addr) (subgroup :addr) (flags :i32) (index :u32) (buffer :addr) (buffer-size :addr)) :win-ret win-dword :win-args (win-hkey win-guid* win-guid* win-power_data_accessor win-ulong win-uchar* win-dword*))
(defwin32-stdcall "PowerReadDCValue" :ret :u32 :args ((root-power-key :addr) (scheme :addr) (sub-group :addr) (power-settings :addr) (type :addr) (buffer :addr) (buffer-size :addr)) :win-ret win-dword :win-args (win-hkey win-guid* win-guid* win-guid* win-pulong win-puchar win-dword*))
(defwin32-stdcall "PowerReadFriendlyName" :ret :u32 :args ((root-power-key :addr) (scheme :addr) (sub-group :addr) (power-settings :addr) (buffer :addr) (buffer-size :addr)) :win-ret win-dword :win-args (win-hkey win-guid* win-guid* win-guid* win-uchar* win-dword*))
(defwin32-stdcall "PowerRegisterForEffectivePowerModeNotifications" :ret :i32 :args ((version :u32) (callback :addr) (context :addr) (handle :addr)) :win-ret win-hresult :win-args (win-ulong win-effective_power_mode_callback* win-void* win-void**))
(defwin32-stdcall "PowerRegisterSuspendResumeNotification" :ret :u32 :args ((flags :u32) (recipient :addr) (handle :addr)) :win-ret win-dword :win-args (win-dword win-handle win-phpowernotify))
(defwin32-stdcall "PowerUnregisterSuspendResumeNotification" :ret :u32 :args ((handle :addr)) :win-ret win-dword :win-args (win-hpowernotify))
(defwin32-stdcall "PowerSettingRegisterNotification" :ret :u32 :args ((setting :addr) (flags :u32) (recipient :addr) (handle :addr)) :win-ret win-dword :win-args (win-guid* win-dword win-handle win-phpowernotify))
(defwin32-stdcall "PowerSettingUnregisterNotification" :ret :u32 :args ((handle :addr)) :win-ret win-dword :win-args (win-hpowernotify))
(defwin32-stdcall "PowerWriteACValueIndex" :ret :u32 :args ((key :addr) (scheme :addr) (subgroup :addr) (setting :addr) (index :u32)) :win-ret win-dword :win-args (win-hkey win-guid* win-guid* win-guid* win-dword))
(defwin32-stdcall "ReadGlobalPwrPolicy" :ret :u8 :args ((p-global-power-policy :addr)) :win-ret win-boolean :win-args (win-pglobal_power_policy))
(defwin32-stdcall "ReadProcessorPwrScheme" :ret :u8 :args ((ui-id :u32) (p-machine-processor-power-policy :addr)) :win-ret win-boolean :win-args (win-uint win-pmachine_processor_power_policy))
(defwin32-stdcall "ReadPwrScheme" :ret :u8 :args ((ui-id :u32) (p-power-policy :addr)) :win-ret win-boolean :win-args (win-uint win-ppower_policy))
(defwin32-stdcall "SetActivePwrScheme" :ret :u8 :args ((ui-id :u32) (lp-global-power-policy :addr) (lp-power-policy :addr)) :win-ret win-boolean :win-args (win-uint win-pglobal_power_policy win-ppower_policy))
(defwin32-stdcall "SetSuspendState" :ret :u8 :args ((hibernate :u8) (force-critical :u8) (disable-wake-event :u8)) :win-ret win-boolean :win-args (win-boolean win-boolean win-boolean))
(defwin32-stdcall "WriteGlobalPwrPolicy" :ret :u8 :args ((p-global-power-policy :addr)) :win-ret win-boolean :win-args (win-pglobal_power_policy))
(defwin32-stdcall "WriteProcessorPwrScheme" :ret :u8 :args ((id :u32) (p-machine-processor-power-policy :addr)) :win-ret win-boolean :win-args (win-uint win-pmachine_processor_power_policy))
(defwin32-stdcall "WritePwrScheme" :ret :u8 :args ((pui-id :addr) (lpsz-name :addr) (lpsz-description :addr) (p-power-policy :addr)) :win-ret win-boolean :win-args (win-puint win-lpwstr win-lpwstr win-ppower_policy))
