;;;; boot.lisp - the program's launch on the kernel, and its run, for a machine's binary.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A machine's binary calls these in a build that has the kernel (the hle
;;;; switch; src/sys/nx/main.lisp), after Horizon's loader placed the
;;;; program. Loaded after every area of the kernel: it uses IPC's, fs's and nn's.
;;;;
;;;;   (horizon-boot entry dir len stack) the kernel, IPC and the services
;;;;       reset as on a console fresh from the factory; the file system's
;;;;       launch (fs-launch: the temporary storage emptied, the RomFS of the
;;;;       game folder, the LEN bytes at flat DIR, LEN 0 for none); the nn
;;;;       hooks put in the program's modules (hook-install); the main
;;;;       thread ready at ENTRY, its stack pointer at STACK, with the
;;;;       NPDM's priority and core -> 0, or 1 (said)
;;;;   (horizon-run until max) the services' timed work (services-tick: hid's
;;;;       samples), then the threads for at most MAX instructions and to
;;;;       virtual time UNTIL -> 0 on, 1 the process exited, 2 a stop
;;;;       (said); the instructions run in *HORIZON-RAN*
;;;;   (horizon-clock) the virtual clock, microseconds

(in-package :sys.horizon.kernel)

(declaim (type (unsigned-byte 64) *horizon-ran*))
(defparameter *horizon-ran* 0)

(defun horizon-boot (entry dir len stack)
  (declare (type (unsigned-byte 64) entry stack) (type (unsigned-byte 32) dir len))
  (kernel-reset)
  (sys.horizon.ipc:ipc-reset)
  (sys.horizon.fs:fs-launch dir len)
  (sys.horizon.nn:hook-install)
  (if (= (kernel-boot entry 0 stack *npdm-prio* *npdm-core*) 0)
      (progn (say 0 "nx: the kernel could not make the main thread") 1)
      0))

(defun horizon-say-stop (stop)
  "the run stopped for STOP, which is not a limit or the exit"
  (declare (type (unsigned-byte 32) stop))
  (let* ((cpu (aref *k-cpu* *thr-current*)) (pc (a64-pc cpu)))
    (cond ((or (= stop sched-stop-syscall-todo) (= stop sched-stop-syscall-unknown))
           ;; os-call moved the pc past the SVC
           (let ((n (ldb (byte 16 5) (wr32 (wrap 64 (- pc 4))))))
             (host-write-string "nx: svc #")
             (host-write-hex n 2)
             (host-write-string " ")
             (svc-say-name n)
             (if (= stop sched-stop-syscall-todo)
                 (say 0 " at " (hex (wrap 64 (- pc 4)) 10) ": the kernel has no body for it")
                 (say 0 " at " (hex (wrap 64 (- pc 4)) 10) ": no SVC has the number"))))
          ((= stop sched-stop-exception)
           (say 0 "nx: exception " (udec (a64-exc cpu)) " at " (hex pc 10)))
          ((= stop sched-stop-deadlock) (say 0 "nx: deadlock: every thread waits"))
          (t (say 0 "nx: the run stopped (" (udec stop) ")")))
    nil))

(defun horizon-run (until max)
  (declare (type (unsigned-byte 64) until max))
  (setq *sched-until* until)
  (sys.horizon.ipc:services-tick (clock-now))
  (setq *horizon-ran* (kernel-run max))
  (let ((stop *sched-stop*))
    (cond ((= stop sched-stop-max-steps) 0)
          ((= stop sched-stop-exit) (say 1 "nx: the process exited") 1)
          (t (horizon-say-stop stop) 2))))

(defun horizon-clock () (clock-now))
