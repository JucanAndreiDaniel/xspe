;;;; svc.lisp - Cafe OS's calls (coreinit, gx2, vpad, proc_ui), each declared once.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc-decl ID lisp-name "symbol" :aliases ("symbol" ...) :ret type :args ((name type) ...))
;;;;
;;;; A program imports a call by its symbol (or an alias). The number is this description's, not Cafe OS's: the
;;;; place of the call's thunk. Types are src/core/hook.lisp's, and the ABI is :ppc32-eabi. :variadic and :outcomes
;;;; are DEFHOOK's. The names and arguments are those the Wii U machine had.

(in-package :os.cafe)

(os:define-svc-table)

(defsvc-decl  0 exit "_Exit" :aliases ("OSExitThread") :ret :void :args ((code :u32)) :outcomes (:ended))
(defsvc-decl  1 os-get-core-id "OSGetCoreId" :ret :u32 :args ())
(defsvc-decl  2 os-get-core-count "OSGetCoreCount" :ret :u32 :args ())
(defsvc-decl  3 os-get-time "OSGetTime" :aliases ("OSGetSystemTime") :ret :u64 :args ())
(defsvc-decl  4 os-get-tick "OSGetTick" :aliases ("OSGetSystemTick") :ret :u32 :args ())
(defsvc-decl  5 os-report "OSReport" :ret :u32 :args ((fmt :addr)) :variadic 1)
(defsvc-decl  6 os-alloc "OSAllocFromSystem" :aliases ("MEMAllocFromDefaultHeap" "MEMAllocFromDefaultHeapEx")
  :ret :addr :args ((size :u32) (align :u32)))
(defsvc-decl  7 os-screen-init "OSScreenInit" :ret :u32 :args ())
(defsvc-decl  8 os-screen-get-buf-size "OSScreenGetBufferSizeEx" :ret :u32 :args ((disp :u32)))
(defsvc-decl  9 os-screen-set-buf "OSScreenSetBufferEx" :ret :u32 :args ((disp :u32) (addr :addr)))
(defsvc-decl 10 os-screen-enable "OSScreenEnableEx" :ret :u32 :args ((disp :u32) (enable :u32)))
(defsvc-decl 11 os-screen-clear "OSScreenClearBufferEx" :ret :u32 :args ((disp :u32) (colour :u32)))
(defsvc-decl 12 os-screen-put-pixel "OSScreenPutPixelEx"
  :ret :u32 :args ((disp :u32) (x :u32) (y :u32) (colour :u32)))
(defsvc-decl 13 os-screen-flip "OSScreenFlipBuffersEx" :ret :u32 :args ((disp :u32)))
(defsvc-decl 14 gx2-init "GX2Init" :ret :u32 :args ())
(defsvc-decl 15 gx2-shutdown "GX2Shutdown" :ret :u32 :args ())
(defsvc-decl 16 gx2-set-tv-buf "GX2SetTVBuffer" :ret :u32 :args ((addr :addr) (size :u32) (mode :u32) (fmt :u32)))
(defsvc-decl 17 gx2-set-drc-buf "GX2SetDRCBuffer" :ret :u32 :args ((addr :addr)))
(defsvc-decl 18 gx2-set-tv-enable "GX2SetTVEnable" :ret :u32 :args ((enable :u32)))
(defsvc-decl 19 gx2-set-drc-enable "GX2SetDRCEnable" :ret :u32 :args ((enable :u32)))
(defsvc-decl 20 gx2-copy-color "GX2CopyColorBufferToScanBuffer" :ret :u32 :args ((cbuf :addr) (target :u32)))
(defsvc-decl 21 gx2-swap "GX2SwapScanBuffers" :ret :u32 :args ())
(defsvc-decl 22 gx2-flush "GX2Flush" :ret :u32 :args ())
(defsvc-decl 23 gx2-wait-vsync "GX2WaitForVsync" :ret :u32 :args ())
(defsvc-decl 24 gx2-get-swap-status "GX2GetSwapStatus"
  :ret :u32 :args ((swap-ptr :addr) (flip-ptr :addr) (time-ptr :addr) (vbl-ptr :addr)))
(defsvc-decl 25 vpad-init "VPADInit" :ret :u32 :args ())
(defsvc-decl 26 vpad-read "VPADRead" :ret :u32 :args ((chan :u32) (buf :addr) (count :u32) (err-ptr :addr)))
(defsvc-decl 27 procui-init "ProcUIInit" :ret :u32 :args ())
(defsvc-decl 28 procui-process "ProcUIProcessMessages" :ret :u32 :args ())
(defsvc-decl 29 procui-shutdown "ProcUIShutdown" :ret :u32 :args ())
(defsvc-decl 30 os-free "OSFreeToSystem" :aliases ("MEMFreeToDefaultHeap") :ret :u32 :args ((ptr :addr)))

(defmacro define-cafe-ids ()
  "+CAFE-name+ for each declared call, its number"
  `(progn
     ,@(loop for d in *svc-decls*
             collect `(defconstant ,(intern (format nil "+CAFE-~A+" (symbol-name (second d))) :os.cafe)
                        ,(first d)))))

(define-cafe-ids)

;; an import that no declaration names answers from this thunk
(defconstant +cafe-unknown-stub+ 31)
(defconstant +cafe-max-id+ 64)
