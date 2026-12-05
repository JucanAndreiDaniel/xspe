;;;; boot.lisp - the program's launch on the kernel, and its run, for a machine's binary.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A machine's binary calls these in a build that has the kernel (the
;;;; services switch; src/sys/nx/main.lisp), after Horizon's loader placed the
;;;; program. Loaded after every area of the kernel: it uses IPC's and fs's.
;;;; The nn hooks (src/sys/horizon/nn, the hle switch's area) load after it
;;;; and define HOOK-INSTALL again; without them it does nothing.
;;;;
;;;;   (horizon-boot entry dir len stack) the kernel, IPC and the services
;;;;       reset as on a console fresh from the factory; the file system's
;;;;       launch (fs-launch: the temporary storage emptied, the RomFS of the
;;;;       game folder, the LEN bytes at flat DIR, LEN 0 for none); in an hle
;;;;       build, the nn hooks put in the program's modules (hook-install); the main
;;;;       thread ready at ENTRY, its stack pointer at STACK, with the
;;;;       NPDM's priority and core -> 0, or 1 (said)
;;;;   (horizon-run until max) the services' timed work (services-tick: hid's
;;;;       samples), then the threads for at most MAX instructions and to
;;;;       virtual time UNTIL -> 0 on, 1 the process exited, 2 a stop
;;;;       (said); the instructions run in *HORIZON-RAN*
;;;;   (horizon-clock) the virtual clock, microseconds
;;;;
;;;; A stop is said as the other machines say theirs (a line, then the run
;;;; ends as a fault: the kit's status 3). A deadlock (every thread waits,
;;;; and no deadline or work of the system is left: src/sched/run.lisp) also
;;;; names each thread that waits, its wait kind and the word or address it
;;;; waits on (horizon-say-waits): a request parked with no deadline, in an
;;;; mle build, is the case that the console has too, which waits for ever.

(in-package :sys.horizon.kernel)

(declaim (type (unsigned-byte 64) *horizon-ran*))
(defparameter *horizon-ran* 0)

(defun horizon-boot (entry dir len stack)
  (declare (type (unsigned-byte 64) entry stack) (type (unsigned-byte 32) dir len))
  (kernel-reset)
  (sys.horizon.ipc:ipc-reset)
  (sys.horizon.fs:fs-launch dir len)
  (hook-install)
  (if (= (kernel-boot entry 0 stack *npdm-prio* *npdm-core*) 0)
      (progn (say 0 "nx: the kernel could not make the main thread") 1)
      0))

(defun horizon-write-wait (w)
  "the name of the wait kind W"
  (declare (type (unsigned-byte 8) w))
  (host-write-string (cond ((= w wait-sleep) "SleepThread") ((= w wait-lock) "a mutex")
                           ((= w wait-cv) "a condition variable") ((= w wait-addr) "WaitForAddress")
                           ((= w wait-sync) "WaitSynchronization") ((= w wait-request) "a parked IPC request")
                           (t "?"))))

(defun horizon-say-waits ()
  "each thread that waits, on a line: its slot and handle, its wait kind, the word or address it waits on (the
   handles of WaitSynchronization; a parked request's word of its service, which nvdrv makes of its tag, the
   syncpoint's id and the value), its deadline and its pc"
  (dotimes (i thread-max)
    (when (= (aref *thr-state* i) thread-waiting)
      (let ((w (aref *thr-wait* i)) (d (aref *thr-deadline* i)))
        (declare (type (unsigned-byte 8) w) (type (unsigned-byte 64) d))
        (host-write-string "nx:   thread ") (host-write-udec i)
        (host-write-string " (handle ") (host-write-hex (aref *k-handle* i) 8)
        (host-write-string ") waits on ") (horizon-write-wait w)
        (cond ((= w wait-sync)
               (host-write-string ", ") (host-write-udec (aref *thr-warg1* i))
               (host-write-string " handles at ") (host-write-hex (aref *thr-warg0* i) 10))
              ((= w wait-request)
               (host-write-string ", the word ") (host-write-hex (aref *thr-wobj* i) 16))
              ((/= w wait-sleep)
               (host-write-string ", the address ") (host-write-hex (aref *thr-wobj* i) 10)))
        (if (= d no-deadline)
            (host-write-string ", no deadline")
            (progn (host-write-string ", until ") (host-write-udec d) (host-write-string " us")))
        (say 0 ", pc " (hex (a64-pc (aref *k-cpu* i)) 10)))))
  nil)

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
          ((= stop sched-stop-deadlock)
           (say 0 "nx: deadlock: every thread waits:")
           (horizon-say-waits))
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
