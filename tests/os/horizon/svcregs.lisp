;;;; svcregs.lisp - what an SVC leaves of the registers (src/os/horizon/kernel/thread.lisp, SVC-REGISTERS-GONE).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

;; svcregs.nro (svcregs.s, made by mkfix.cmake) run to its ExitProcess, and the words that it wrote for each call.
;; The values to check by hand are the console's kernel's [AMS, kern_svc_handlers_asm.s]: x8 to x17 are 0 after each
;; call, v0 to v7 and v16 to v31 (FFFF00FF) after one that switched the thread, and the others are as before.
(in-package :os.horizon.ipc)

(ref-host-file-slurp (svcregs-nro-path))
(stage-reset)
(kernel-reset)
(ipc-reset)
(if (/= (program-load-nro (stage-svcregs-nro) +svcregs-nro-len+) fmt-ok)
    (format t "svcregs.nro did not load~%")
    (let ((res (+ (aref *mod-base* 0) (aref *mod-data* 0))))
      (os.horizon.kernel::vm-boot +code-base+)
      (kernel-boot *program-entry* 0 +code-base+ 44 0)
      (kernel-run 10000000)
      (format t "stop ~D~%~26A ~8@A ~8@A ~8@A ~8@A~%" *sched-stop* "" "answer" "x8-x17" "v = 0" "changed")
      (loop for what in '("GetSystemTick" "GetCurrentProcessorNumber" "SleepThread 1 ms" "SleepThread 0"
                          "CloseHandle 0" "SendSyncRequest")
            for a from res by 16
            do (format t "~26A ~:[~8,'0X~;~*       -~] ~8,'0X ~8,'0X ~8,'0X~%" what (string= what "GetSystemTick")
                       (wr32 a) (wr32 (+ a 4)) (wr32 (+ a 8)) (wr32 (+ a 12))))))

;; in the program's exception handler the kernel gives every vector register back, and x8 to x17 are 0 all the same;
;; ReturnFromException gives x0 to x8 back from the frame
(defun one-call (n in-handler &optional (switch 0))
  "SVC N on thread 0 with 5A in each register, the scheduler to pick again when SWITCH is 1 -> x8, x9, v0 and v8
   after it"
  (let ((cpu (aref os.horizon.kernel::*k-cpu* 0)))
    (kernel-reset)
    (os.horizon.kernel::vm-reset)
    (os.horizon.kernel::vm-change #x10000000 #x2000 7 os.horizon.kernel::ms-normal os.horizon.kernel::perm-rw
                                  os.horizon.kernel::ma-all 0)
    (setq *thr-current* 0 *sched-switch* switch *npdm-is64* 1)
    (dotimes (i 9) (ww64 (+ #x10001000 (* 8 i)) (+ #x900 i)))
    (dotimes (i 32) (setf (aref (isa.a64:a64-x cpu) i) #x5A (aref (isa.a64:a64-v cpu) i) #x5A))
    (ww32 #x10000000 (logior #xD4000001 (ash n 5)))
    (setf (isa.a64:a64-pc cpu) #x10000000 (aref (isa.a64:a64-x cpu) 0) 0
          (aref *thr-state* 0) thread-ready
          (aref os.horizon.kernel::*k-in-exc* 0) in-handler
          (aref os.horizon.kernel::*k-exc-ctx* 0) (if (= in-handler 1) #x10001000 0))
    (os-call 0)
    (list (aref (isa.a64:a64-x cpu) 8) (aref (isa.a64:a64-x cpu) 9) (aref (isa.a64:a64-v cpu) 0)
          (aref (isa.a64:a64-v cpu) 8))))
(format t "~%x8, x9, v0 and v8 after a yield, in an exception handler and not: ~{~{~X ~X ~X ~X~}~^, ~}~%"
        (list (one-call #x0B 1) (one-call #x0B 0)))
(dolist (switch '(0 1))
  (format t "x8, x9, v0 and v8 after ReturnFromException~:[~;, the thread switched~]: ~{~X ~X ~X ~X~}~%" (= switch 1)
          (one-call #x28 1 switch)))
;; a light request blocks when the kernel takes it, so one that it refuses keeps the vectors (handle 0)
(format t "x8, x9, v0 and v8 after a refused SendSyncRequestLight: ~{~X ~X ~X ~X~}~%" (one-call #x20 0))
