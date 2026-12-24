;;;; svc.lisp - the Xbox 360's kernel and XAM exports that are implemented, each declared once.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;;   (defsvc-decl (xkrnl-number LIBRARY ORDINAL) lisp-name "library::Name" :ret type :args ((name type) ...))
;;;;
;;;; A program imports a call by its library and ordinal ([XENIA], [FREE60]). Types are src/core/hook.lisp's, and the
;;;; ABI is :ppc64-elf. Ordinals that one body answers have its one name.

(in-package :os.x360krnl)

(os:define-svc-table)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun xkrnl-number (library ordinal)
    "a call's number among the declarations: the library in bits 16 up, the ordinal below"
    (logior (ash library 16) ordinal)))

;; xboxkrnl.exe
(defsvc-decl (xkrnl-number 1   1) dbg-breakpoint "xboxkrnl::DbgBreakPoint" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1   2) dbg-breakpoint-status "xboxkrnl::DbgBreakPoint" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1   3) dbg-print "xboxkrnl::DbgPrint" :ret :u32 :args ((fmt :addr)))
(defsvc-decl (xkrnl-number 1  12) ex-create-thread "xboxkrnl::ExCreateThread"
  :ret :u32 :args ((p-hdl :addr) (stack-sz :u32) (p-tid :addr)))
(defsvc-decl (xkrnl-number 1  13) ex-terminate-thread "xboxkrnl::ExTerminateThread"
  :ret :u32 :args ((code :u32)) :outcomes (:ended))
(defsvc-decl (xkrnl-number 1  15) ex-get-xconfig-setting "xboxkrnl::ExGetXConfigSetting"
  :ret :u32 :args ((category :u32) (setting :u32) (buf :addr) (buf-size :u32) (req-size :addr)))
(defsvc-decl (xkrnl-number 1  98) ke-delay-exec-thread "xboxkrnl::KeDelayExecutionThread" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 102) ke-get-cur-proc-type "xboxkrnl::KeGetCurrentProcessType" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 114) ke-query-perf-freq "xboxkrnl::KeQueryPerformanceFrequency" :ret :u64 :args ())
(defsvc-decl (xkrnl-number 1 115) ke-query-sys-time "xboxkrnl::KeQuerySystemTime" :ret :u32 :args ((p-ft :addr)))
(defsvc-decl (xkrnl-number 1 129) ke-set-base-prio-thread "xboxkrnl::KeSetThreadSched" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 131) ke-set-affinity-thread "xboxkrnl::KeSetThreadSched" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 154) ke-tls-alloc "xboxkrnl::KeTlsAlloc" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 155) ke-tls-free "xboxkrnl::KeTlsFree" :ret :u32 :args ((idx :u32)))
(defsvc-decl (xkrnl-number 1 156) ke-tls-get-value "xboxkrnl::KeTlsGetValue" :ret :u32 :args ((idx :u32)))
(defsvc-decl (xkrnl-number 1 157) ke-tls-set-value "xboxkrnl::KeTlsSetValue" :ret :u32 :args ((idx :u32) (val :u32)))
(defsvc-decl (xkrnl-number 1 177) mm-alloc-phys "xboxkrnl::MmAllocatePhysicalMemory"
  :ret :addr :args ((access :u32) (size :u32)))
(defsvc-decl (xkrnl-number 1 178) mm-alloc-phys-ex "xboxkrnl::MmAllocatePhysicalMemoryEx"
  :ret :addr :args ((flags :u32) (size :u32) (protect :u32) (min-addr :u32) (max-addr :u32) (align :u32)))
(defsvc-decl (xkrnl-number 1 185) mm-free-phys "xboxkrnl::MmFreePhysicalMemory"
  :ret :u32 :args ((kind :u32) (base :addr)))
(defsvc-decl (xkrnl-number 1 190) mm-get-phys-addr "xboxkrnl::MmGetPhysicalAddress" :ret :u32 :args ((va :addr)))
(defsvc-decl (xkrnl-number 1 196) mm-query-alloc-size "xboxkrnl::MmQueryAllocationSize" :ret :u32 :args ((va :addr)))
(defsvc-decl (xkrnl-number 1 197) mm-query-statistics "xboxkrnl::MmQueryStatistics" :ret :u32 :args ((p-stat :addr)))
(defsvc-decl (xkrnl-number 1 204) nt-alloc-virt "xboxkrnl::NtAllocateVirtualMemory"
  :ret :u32 :args ((p-base :addr) (p-size :addr)))
(defsvc-decl (xkrnl-number 1 220) nt-free-virt "xboxkrnl::NtFreeVirtualMemory" :ret :u32 :args ((p-base :addr)))
(defsvc-decl (xkrnl-number 1 252) nt-yield-execution "xboxkrnl::NtYieldExecution" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 299) rtl-init-ansi-string "xboxkrnl::RtlInitAnsiString"
  :ret :u32 :args ((p-str :addr) (cstr :addr)))
(defsvc-decl (xkrnl-number 1 300) rtl-init-unicode-string "xboxkrnl::RtlInitUnicodeString"
  :ret :u32 :args ((p-str :addr) (wstr :addr)))
(defsvc-decl (xkrnl-number 1 402) xex-check-priv "xboxkrnl::XexCheckExecutablePrivilege" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 405) xex-get-module-handle "xboxkrnl::XexGetModuleHandle"
  :ret :u32 :args ((name :addr) (p-hdl :addr)))
(defsvc-decl (xkrnl-number 1 407) xex-get-proc-addr "xboxkrnl::XexGetProcedureAddress"
  :ret :u32 :args ((hdl :u32) (ordinal :u32) (p-out :addr)))
(defsvc-decl (xkrnl-number 1 443) vd-get-cur-display-info "xboxkrnl::VdGetCurrentDisplayInformation"
  :ret :u32 :args ((p-info :addr)))
(defsvc-decl (xkrnl-number 1 445) vd-init-engines "xboxkrnl::VdInitNoop" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 446) vd-init-ring-buffer "xboxkrnl::VdInitNoop" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 447) vd-init-scaler-cmd-buf "xboxkrnl::VdInitNoop" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 450) vd-persist-display "xboxkrnl::VdInitNoop" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 451) vd-query-video-flags "xboxkrnl::VdQueryVideoFlags" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 452) vd-query-video-mode "xboxkrnl::VdQueryVideoMode" :ret :u32 :args ((p-mode :addr)))
(defsvc-decl (xkrnl-number 1 456) vd-set-display-mode "xboxkrnl::VdSetDisplayMode"
  :ret :u32 :args ((w :u32) (h :u32) (stride :u32) (fmt :u32)))
(defsvc-decl (xkrnl-number 1 461) vd-swap "xboxkrnl::VdSwap" :ret :u32 :args ((fb-va :addr)))
(defsvc-decl (xkrnl-number 1 462) vd-enable-clock-gating "xboxkrnl::VdInitNoop" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 1 466) vd-set-gfx-irq-cb "xboxkrnl::VdInitNoop" :ret :u32 :args ())

;; xam.xex
(defsvc-decl (xkrnl-number 2 400) xam-input-get-caps "xam::XamInputGetCapabilities" :ret :u32 :args ((user :u32)))
(defsvc-decl (xkrnl-number 2 401) xam-input-get-state "xam::XamInputGetState"
  :ret :u32 :args ((user :u32) (flags :u32) (p-state :addr)))
(defsvc-decl (xkrnl-number 2 402) xam-input-set-state "xam::XamInputSetState" :ret :u32 :args ((user :u32)))
(defsvc-decl (xkrnl-number 2 522) xam-get-system-version "xam::XamGetSystemVersion" :ret :u32 :args ())
(defsvc-decl (xkrnl-number 2 651) xam-loader-terminate-title "xam::XamLoaderTerminateTitle"
  :ret :u32 :args () :outcomes (:ended))
(defsvc-decl (xkrnl-number 2 656) xam-notify-create-listener "xam::XamNotifyCreateListener" :ret :u32 :args ())

(defmacro define-xkrnl-ordinals ()
  "+ORD-name+ (xboxkrnl) or +name+ (xam, XAM- in its name) for each declared call, its ordinal"
  `(progn
     ,@(loop for d in *svc-decls*
             collect `(defconstant ,(intern (format nil (if (= (ash (first d) -16) 1) "+ORD-~A+" "+~A+")
                                                    (symbol-name (second d)))
                                            :os.x360krnl)
                        ,(logand (first d) #xFFFF)))))

(define-xkrnl-ordinals)
