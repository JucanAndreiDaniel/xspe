;;;; amd_ags_x64.lisp - amd_ags_x64.dll, a virtual DLL: its exports, the stubs made from Wine's spec (tools/winspec).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Patched by tools/winspec (XSPE_REGEN, cmake/win32.cmake): the header and the stubs after the line
;;;; STUBS are made again from Wine 957ac7cfa dlls/amd_ags_x64/amd_ags_x64.spec ([WINESRC]: names, ordinals, argument
;;;; kinds, forwards; facts only), the forms between them are kept. Filling a function: its form moved
;;;; above STUBS with its :ret and :args from the documentation and a body (src/os/win32/README.md).

(in-package :os.win32)

(defwin32-dll "amd_ags_x64.dll" :path "C:\\Windows\\System32\\amd_ags_x64.dll")

;;; ---- AMD GPU Services (AGS) Proton/Wine parity ([WINESRC] dlls/amd_ags_x64/) ----

(defconstant +ags-success+ 0)
(defconstant +ags-failure+ 1)
(defconstant +ags-invalid-args+ 2)
(defconstant +ags-out-of-memory+ 3)
(defconstant +ags-ver-ok+ 1) ; AGS_SOFTWAREVERSIONCHECK_OK
;; AGS_MAKE_VERSION(6, 0, 1) = (6 << 22) | (0 << 12) | 1
(defconstant +ags-version-601+ #x01800001)

(declaim (type u64 *ags-str-drv* *ags-str-name* *ags-dev-block*))
(defparameter *ags-str-drv* 0)
(defparameter *ags-str-name* 0)
(defparameter *ags-dev-block* 0)

(defmacro ags-put-lit (dst lit)
  (let ((a (gensym "A")))
    `(let ((,a ,dst))
       (declare (type u64 ,a))
       ,@(loop for c across lit for i from 0 collect `(mem-write 8 (+ ,a ,i) ,(char-code c)))
       (mem-write 8 (+ ,a ,(length lit)) 0)
       nil)))

(defun ags-ensure-info ()
  (when (= *ags-str-drv* 0)
    (setq *ags-str-drv* (d3-alloc 16) *ags-str-name* (d3-alloc 32) *ags-dev-block* (d3-alloc 256))
    (when (/= *ags-str-drv* 0) (ags-put-lit *ags-str-drv* "24.1.1"))
    (when (/= *ags-str-name* 0) (ags-put-lit *ags-str-name* "xspe GPU"))
    (when (/= *ags-dev-block* 0)
      (guest-zero *ags-dev-block* 256)
      ;; AGSDeviceInfo (x64): adapterString @ 0, asicFamily @ 8, flags @ 12, vendorId @ 16, deviceId @ 20,
      ;; revisionId @ 24, numCUs @ 28, numWGPs @ 32, numROPs @ 36, coreClock @ 40, memoryClock @ 44,
      ;; memoryBandwidth @ 48, teraFlops @ 52, localMemoryInBytes @ 56, sharedMemoryInBytes @ 64
      (mem-write 64 *ags-dev-block* *ags-str-name* :le)
      (mem-write 32 (+ *ags-dev-block* 8) 9 :le)             ; RDNA2
      (mem-write 32 (+ *ags-dev-block* 16) #x1002 :le)       ; AMD vendor ID
      (mem-write 32 (+ *ags-dev-block* 20) #x73DF :le)       ; Navi 22
      (mem-write 32 (+ *ags-dev-block* 28) 36 :le)           ; numCUs
      (mem-write 32 (+ *ags-dev-block* 32) 18 :le)           ; numWGPs
      (mem-write 32 (+ *ags-dev-block* 36) 64 :le)           ; numROPs
      (mem-write 32 (+ *ags-dev-block* 40) 2000 :le)         ; coreClock MHz
      (mem-write 32 (+ *ags-dev-block* 44) 2000 :le)         ; memoryClock MHz
      (mem-write 64 (+ *ags-dev-block* 56) #x100000000 :le)  ; 4 GiB VRAM
      (mem-write 64 (+ *ags-dev-block* 64) #x100000000 :le)))
  nil)

(defun ags-fill-gpu-info-v6 (gpu-info)
  (declare (type u64 gpu-info))
  (ags-ensure-info)
  (when (/= gpu-info 0)
    ;; AGSGPUInfo (v6.0.0 x64): driverVersion @ 0, radeonSoftwareVersion @ 8, numDevices @ 16, devices @ 24
    (mem-write 64 gpu-info *ags-str-drv* :le)
    (mem-write 64 (+ gpu-info 8) *ags-str-drv* :le)
    (mem-write 32 (+ gpu-info 16) 1 :le)
    (mem-write 64 (+ gpu-info 24) *ags-dev-block* :le))
  nil)

(defun ags-fill-gpu-info-v5 (gpu-info)
  (declare (type u64 gpu-info))
  (ags-ensure-info)
  (when (/= gpu-info 0)
    ;; AGSGPUInfo (v5.1.1 x64): agsVersionMajor/Minor/Patch @ 0..8, isWACK @ 12,
    ;; driverVersion @ 16, radeonSoftwareVersion @ 24, numDevices @ 32, devices @ 40
    (mem-write 32 gpu-info 5 :le)
    (mem-write 32 (+ gpu-info 4) 1 :le)
    (mem-write 32 (+ gpu-info 8) 1 :le)
    (mem-write 32 (+ gpu-info 12) 0 :le)
    (mem-write 64 (+ gpu-info 16) *ags-str-drv* :le)
    (mem-write 64 (+ gpu-info 24) *ags-str-drv* :le)
    (mem-write 32 (+ gpu-info 32) 1 :le)
    (mem-write 64 (+ gpu-info 40) *ags-dev-block* :le))
  nil)

;; [WINESRC] dlls/amd_ags_x64/amd_ags_x64.c, agsGetVersionNumber
(defwin32-stdcall "agsGetVersionNumber" :ret :i32 :args () :win-ret win-int :win-args ()
  +ags-version-601+)

;; [WINESRC] dlls/amd_ags_x64/amd_ags_x64.c, agsInit / agsInitialize
(defwin32-stdcall "agsInit" :ret :i32 :args ((context :addr) (config :addr) (gpu-info :addr)) :win-ret win-agsreturncode :win-args (win-agscontext** win-agsconfiguration* win-agsgpuinfo_511*)
  (cond ((= context 0) +ags-invalid-args+)
        (t (let ((ctx (d3-alloc 64)))
             (declare (type u64 ctx))
             (if (= ctx 0)
                 +ags-out-of-memory+
                 (progn (mem-write 32 ctx #x53474135 :le)
                        (mem-write 64 context ctx :le)
                        (ags-fill-gpu-info-v5 gpu-info)
                        +ags-success+))))))

(defwin32-stdcall "agsInitialize" :ret :i32 :args ((ags-version :i32) (config :addr) (context :addr) (gpu-info :addr)) :win-ret win-agsreturncode :win-args (win-int win-agsconfiguration* win-agscontext** win-agsgpuinfo_600*)
  (cond ((= context 0) +ags-invalid-args+)
        (t (let ((ctx (d3-alloc 64)))
             (declare (type u64 ctx))
             (if (= ctx 0)
                 +ags-out-of-memory+
                 (progn (mem-write 32 ctx #x53474136 :le)
                        (mem-write 64 context ctx :le)
                        (ags-fill-gpu-info-v6 gpu-info)
                        +ags-success+))))))

(defwin32-stdcall "agsDeInit" :ret :i32 :args ((context :addr)) :win-ret win-agsreturncode :win-args (win-agscontext*)
  (if (= context 0) +ags-invalid-args+ +ags-success+))

(defwin32-stdcall "agsDeInitialize" :ret :i32 :args ((context :addr)) :win-ret win-agsreturncode :win-args (win-agscontext*)
  (if (= context 0) +ags-invalid-args+ +ags-success+))

(defwin32-stdcall "agsCheckDriverVersion" :ret :i32 :args ((radeon-software-version-reported :addr) (radeon-software-version-required :u32)) :win-ret win-agsdriverversionresult :win-args (win-char* win-unsigned-int)
  +ags-ver-ok+)

(defwin32-stdcall "agsGetTotalGPUCount" :ret :i32 :args ((context :addr) (num-gpus :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-int*)
  (cond ((or (= context 0) (= num-gpus 0)) +ags-invalid-args+)
        (t (mem-write 32 num-gpus 1 :le) +ags-success+)))

(defwin32-stdcall "agsGetCrossfireGPUCount" :ret :i32 :args ((context :addr) (num-gpus :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-int*)
  (cond ((or (= context 0) (= num-gpus 0)) +ags-invalid-args+)
        (t (mem-write 32 num-gpus 1 :le) +ags-success+)))

(defwin32-stdcall "agsGetGPUMemorySize" :ret :i32 :args ((context :addr) (gpu-index :i32) (size-in-bytes :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-int win-long-long*)
  (cond ((or (= context 0) (= size-in-bytes 0) (/= (wrap 32 gpu-index) 0)) +ags-invalid-args+)
        (t (mem-write 64 size-in-bytes #x100000000 :le) +ags-success+)))

(defwin32-stdcall "agsGetGPUInfo" :ret :i32 :args ((context :addr) (gpu-info :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-agsgpuinfo_600*)
  (cond ((or (= context 0) (= gpu-info 0)) +ags-invalid-args+)
        (t (ags-fill-gpu-info-v6 gpu-info) +ags-success+)))

(defwin32-stdcall "agsDriverExtensions_Init" :ret :i32 :args ((context :addr) (device :addr) (extensions-supported :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-id3d11device* win-unsigned-int*)
  (when (/= extensions-supported 0) (mem-write 32 extensions-supported 0 :le))
  (if (= context 0) +ags-invalid-args+ +ags-success+))

(defwin32-stdcall "agsDriverExtensions_DeInit" :ret :i32 :args ((context :addr)) :win-ret win-agsreturncode :win-args (win-agscontext*)
  (if (= context 0) +ags-invalid-args+ +ags-success+))

(defwin32-stdcall "agsDriverExtensionsDX11_Init" :ret :i32 :args ((context :addr) (device :addr) (uav-slot :u32) (extensions-supported :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-id3d11device* win-unsigned-int win-unsigned-int*)
  (when (/= extensions-supported 0) (mem-write 32 extensions-supported 0 :le))
  (if (= context 0) +ags-invalid-args+ +ags-success+))

(defwin32-stdcall "agsDriverExtensionsDX11_DeInit" :ret :i32 :args ((context :addr)) :win-ret win-agsreturncode :win-args (win-agscontext*)
  (if (= context 0) +ags-invalid-args+ +ags-success+))

(defwin32-stdcall "agsDriverExtensionsDX12_Init" :ret :i32 :args ((context :addr) (device :addr) (extensions-supported :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-id3d12device* win-unsigned-int*)
  (when (/= extensions-supported 0) (mem-write 32 extensions-supported 0 :le))
  (if (= context 0) +ags-invalid-args+ +ags-success+))

(defwin32-stdcall "agsDriverExtensionsDX12_DeInit" :ret :i32 :args ((context :addr)) :win-ret win-agsreturncode :win-args (win-agscontext*)
  (if (= context 0) +ags-invalid-args+ +ags-success+))

(defwin32-stdcall "agsDriverExtensionsDX12_PushMarker" :ret :i32 :args ((context :addr) (command-list :addr) (data :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-id3d12graphicscommandlist* win-char*)
  +ags-success+)

(defwin32-stdcall "agsDriverExtensionsDX12_PopMarker" :ret :i32 :args ((context :addr) (command-list :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-id3d12graphicscommandlist*)
  +ags-success+)

(defwin32-stdcall "agsDriverExtensionsDX12_SetMarker" :ret :i32 :args ((context :addr) (command-list :addr) (data :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-id3d12graphicscommandlist* win-char*)
  +ags-success+)

;;; STUBS (tools/winspec): 47. A stub says its name at its first call and returns 0.
(defwin32-stdcall "agsDriverExtensions_BeginUAVOverlap" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensionsDX11_BeginUAVOverlap" :ret :u64 :args ())
(defwin32-stub "agsDriverExtensions_IASetPrimitiveTopology")
(defwin32-stub "agsDriverExtensionsDX11_CreateBuffer")
(defwin32-stub "agsDriverExtensions_CreateBuffer")
(defwin32-stdcall "agsDriverExtensionsDX11_CreateDevice" :ret :i32 :args ((context :addr) (creation-params :addr) (extension-params :addr) (returned-params :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-agsdx11devicecreationparams* win-agsdx11extensionparams* win-agsdx11returnedparams*))
(defwin32-stub "agsDriverExtensionsDX11_CreateFromDevice")
(defwin32-stub "agsDriverExtensionsDX11_CreateTexture1D")
(defwin32-stub "agsDriverExtensionsDX11_CreateTexture2D")
(defwin32-stub "agsDriverExtensionsDX11_CreateTexture3D")
(defwin32-stub "agsDriverExtensions_CreateTexture1D")
(defwin32-stub "agsDriverExtensions_CreateTexture2D")
(defwin32-stub "agsDriverExtensions_CreateTexture3D")
(defwin32-stub "agsDriverExtensionsDX11_Destroy")
(defwin32-stdcall "agsDriverExtensionsDX11_DestroyDevice" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensions_EndUAVOverlap" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensionsDX11_EndUAVOverlap" :ret :u64 :args ())
(defwin32-stub "agsDriverExtensionsDX11_GetMaxClipRects")
(defwin32-stub "agsDriverExtensionsDX11_IASetPrimitiveTopology")
(defwin32-stdcall "agsDriverExtensions_MultiDrawIndexedInstancedIndirect" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensionsDX11_MultiDrawIndexedInstancedIndirect" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensionsDX11_MultiDrawIndexedInstancedIndirectCountIndirect" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensions_MultiDrawInstancedIndirect" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensionsDX11_MultiDrawInstancedIndirect" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensionsDX11_MultiDrawInstancedIndirectCountIndirect" :ret :u64 :args ())
(defwin32-stub "agsDriverExtensionsDX11_NotifyResourceBeginAllAccess")
(defwin32-stub "agsDriverExtensionsDX11_NotifyResourceEndAllAccess")
(defwin32-stub "agsDriverExtensionsDX11_NotifyResourceEndWrites")
(defwin32-stub "agsDriverExtensions_NotifyResourceBeginAllAccess")
(defwin32-stub "agsDriverExtensions_NotifyResourceEndAllAccess")
(defwin32-stub "agsDriverExtensions_NotifyResourceEndWrites")
(defwin32-stub "agsDriverExtensionsDX11_NumPendingAsyncCompileJobs")
(defwin32-stub "agsDriverExtensionsDX11_SetClipRects")
(defwin32-stdcall "agsDriverExtensions_SetDepthBounds" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensionsDX11_SetDepthBounds" :ret :u64 :args ())
(defwin32-stdcall "agsDriverExtensionsDX11_SetDiskShaderCacheEnabled" :ret :i32 :args ((context :addr) (enable :i32)) :win-ret win-agsreturncode :win-args (win-agscontext* win-int))
(defwin32-stdcall "agsDriverExtensionsDX11_SetMaxAsyncCompileThreadCount" :ret :i32 :args ((context :addr) (number-of-threads :u32)) :win-ret win-agsreturncode :win-args (win-agscontext* win-unsigned-int))
(defwin32-stub "agsDriverExtensionsDX11_SetViewBroadcastMasks")
(defwin32-stub "agsDriverExtensionsDX11_WriteBreadcrumb")
(defwin32-stdcall "agsDriverExtensionsDX12_CreateDevice" :ret :i32 :args ((context :addr) (creation-params :addr) (extension-params :addr) (returned-params :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-agsdx12devicecreationparams* win-agsdx12extensionparams* win-agsdx12returnedparams*))
(defwin32-stub "agsDriverExtensionsDX12_CreateFromDevice")
(defwin32-stub "agsDriverExtensionsDX12_Destroy")
(defwin32-stdcall "agsDriverExtensionsDX12_DestroyDevice" :ret :i32 :args ((context :addr) (device :addr) (device-references :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-id3d12device* win-unsigned-int*))
(defwin32-stdcall "agsGetDriverVersionInfo" :ret :i32 :args ((context :addr) (ver :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-struct-agsdriverversioninfo*))
(defwin32-stdcall "agsSetDisplayMode" :ret :i32 :args ((context :addr) (device-index :i32) (display-index :i32) (settings :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-int win-int win-agsdisplaysettings*))
(defwin32-stdcall "agsGetEyefinityConfigInfo" :ret :i32 :args ((context :addr) (display-index :i32) (eyefinity-info :addr) (num-displays-info :addr) (displays-info :addr)) :win-ret win-agsreturncode :win-args (win-agscontext* win-int win-agseyefinityinfo* win-int* win-agsdisplayinfo_403*))
(defwin32-stdcall "agsDriverExtensions_SetCrossfireMode" :ret :i32 :args ((context :addr) (mode :i32)) :win-ret win-agsreturncode :win-args (win-agscontext* win-agscrossfiremode))
