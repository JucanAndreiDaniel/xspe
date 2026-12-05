;;;; package.lisp - the SYS.HORIZON.KERNEL package: Horizon's kernel, high-level emulated.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The threads and their synchronization of Horizon's kernel
;;;; (src/sys/horizon/kernel/README.md), on the thread machinery (src/sched):
;;;; the SVCs that create, start, end and schedule threads, the mutexes and
;;;; condition variables of guest memory (address arbitration),
;;;; WaitSynchronization, and the events and shared memory the services
;;;; keep. The SVCs' registers come from the table the build
;;;; generates from ScarletNX's hos.svc (svcdef.lisp).

(defpackage :sys.horizon.kernel
  (:use :cl :core :lib :isa.a64 :sys.horizon :sched)
  (:export
    ;; the kernel's results (thread.lisp)
    #:rc-ok #:rc-invalid-address #:rc-out-of-resource #:rc-invalid-current-memory #:rc-invalid-priority
    #:rc-invalid-core-id #:rc-invalid-handle #:rc-invalid-pointer #:rc-invalid-combination #:rc-timed-out
    #:rc-out-of-range #:rc-invalid-enum-value #:rc-invalid-state #:rc-out-of-handles #:rc-not-found
    #:rc-session-closed #:rc-message-too-large #:rc-invalid-size #:rc-invalid-new-memory-permission
    ;; the threads (thread.lisp)
    #:*k-cpu* #:*k-tls* #:kernel-reset #:kernel-boot #:kernel-run #:*k-exit* #:thread-handle
    ;; the handles (thread.lisp): the kinds, and what another kind's area uses
    #:handle-max #:handle-none #:handle-thread #:handle-session #:handle-new-kind #:handle-object #:handle-close
    #:handle-closed
    ;; events (event.lisp) and shared memory (shmem.lisp), which the services keep and hand out
    #:handle-event #:event-max #:event-new #:event-new-handle #:event-give #:event-signal #:event-clear
    #:event-signaled-p #:event-unref
    #:handle-shmem #:shm-max #:shm-new #:shm-new-handle #:shm-at #:shm-unref
    ;; the SVCs (svc.lisp, dispatch.lisp)
    #:defsvc #:svc-dispatch
    ;; what the nn hooks (src/sys/horizon/nn) describe their functions with: the trap, the threads' handles,
    ;; the words of mutexes and condition variables and their waits (thread.lisp, sync.lisp)
    #:+hook-trap+ #:hook-trap #:hook-install #:*k-handle* #:+handle-wait+ #:word-cas #:mutex-hand-on #:cv-take-mutex
    #:thread-object #:addr-wake #:addr-signal #:cv-signal #:ns-usec #:wait-sleep #:wait-lock #:wait-cv #:wait-addr #:+cores+
    ;; a request that waits in the kernel (thread.lisp): the services park it, IPC writes no reply then
    #:wait-request #:request-park #:request-late-p #:request-resume #:do-parked-requests #:*k-parked*
    #:*k-late*))
