;; Horizon's SVC table, generated at build time from ScarletNX's hos.svc
;; (tools/svcgen, cmake/horizon.cmake). The registers of some SVCs against
;; Switchbrew's "SVC" page ([SWITCHBREW]): the 64-bit ABI's, and the 32-bit
;; ABI's where a 64-bit value takes two registers; the names and the stubs at
;; run time. Only facts of the table are printed, so a later hos.svc that
;; adds SVCs changes the count line alone.
(in-package :sys.horizon)

(defvar *fails* 0)

(defun want (what got expected)
  (format t "~48A ~S~:[  WRONG, want ~S~;~]~%" what got (equal got expected) expected)
  (unless (equal got expected) (incf *fails*)))

;; the registers of SVC N's argument ARG in ABI 64 or 32
(defun regs (n arg abi)
  (let ((a (svc-arg n arg)))
    (if a (if (= abi 64) (fourth a) (fifth a)) :none)))

(defun ret (n abi) (getf (fourth (svc-decl n)) (if (= abi 64) :ret64 :ret32)))

(format t "~:[fewer than 120 SVCs~;at least 120 SVCs~]~%" (>= (length *svc-decls*) 120))
(want "0x01 SetHeapSize: name" (third (svc-decl 1)) "SetHeapSize")
(want "  size in x1" (regs 1 'size 64) '(1))
(want "  out_address out in x1" (regs 1 'out-address 64) '(1))
(want "  result in w0" (ret 1 64) '(0))
(want "0x07 ExitProcess: no result" (ret 7 64) nil)
(want "0x08 CreateThread: func x1" (regs 8 'func 64) '(1))
(want "  arg x2" (regs 8 'arg 64) '(2))
(want "  stack_bottom x3" (regs 8 'stack-bottom 64) '(3))
(want "  priority w4" (regs 8 'priority 64) '(4))
(want "  core_id w5" (regs 8 'core-id 64) '(5))
(want "  out_handle out in w1" (regs 8 'out-handle 64) '(1))
(want "  32-bit: core_id in r4 (r0 holds priority)" (regs 8 'core-id 32) '(4))
(want "0x0B SleepThread: ns x0" (regs #x0B 'ns 64) '(0))
(want "  32-bit: ns in r0 and r1" (regs #x0B 'ns 32) '(0 1))
(want "0x18 WaitSynchronization: handles x1" (regs #x18 'handles 64) '(1))
(want "  num_handles w2" (regs #x18 'num-handles 64) '(2))
(want "  timeout_ns x3" (regs #x18 'timeout-ns 64) '(3))
(want "  32-bit: timeout_ns in r0 and r3" (regs #x18 'timeout-ns 32) '(0 3))
(want "0x1E GetSystemTick: the tick out in x0" (ret #x1E 64) '(0))
(want "  32-bit: in r0 and r1" (ret #x1E 32) '(0 1))
(want "0x21 SendSyncRequest: session_handle w0" (regs #x21 'session-handle 64) '(0))
(want "0x29 GetInfo: info_type w1" (regs #x29 'info-type 64) '(1))
(want "  handle w2" (regs #x29 'handle 64) '(2))
(want "  info_subtype x3" (regs #x29 'info-subtype 64) '(3))
(want "  out out in x1" (regs #x29 'out 64) '(1))
(want "0x34 WaitForAddress: timeout_ns x3" (regs #x34 'timeout-ns 64) '(3))
(want "0x20 SendSyncRequestLight: a stub" (svc-stub-p #x20) 1)
(want "0x21 SendSyncRequest: not a stub" (svc-stub-p #x21) 0)
(want "0x00: no SVC" (svc-known-p 0) 0)
(want "0x7F CallSecureMonitor: an SVC" (svc-known-p #x7F) 1)
(format t "name of 0x26: ") (svc-say-name #x26) (terpri)
(format t "name of 0xFF: ") (svc-say-name #xFF) (terpri)

(format t "~:[FAIL~;PASS~]~%" (= *fails* 0))
