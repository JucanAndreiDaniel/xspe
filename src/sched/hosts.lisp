;;;; hosts.lisp - the host interfaces of the thread machinery: host threads, the machine lock, waits.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Only a build with XSPE_THREADS=host calls these (host.lisp). Each guest
;;;; thread is then a host thread, and one machine lock guards the kernel and
;;;; HLE state: a guest thread takes it for each call (an SVC, a syscall, an
;;;; HLE function) and lets it go while it runs guest code.
;;;;
;;;;   (host-sched-start slot)      a host thread that runs the entry
;;;;                                sched_thread (host.lisp) with SLOT -> 0,
;;;;                                or -1 when the host has no thread for it
;;;;   (host-sched-lock)            take the machine lock
;;;;   (host-sched-unlock)          let it go
;;;;   (host-sched-wait who usec)   with the lock held: let it go and sleep
;;;;                                until a signal to WHO (a slot, or
;;;;                                THREAD-MAX for the run loop) or USEC
;;;;                                microseconds (0: no limit), then take it
;;;;                                again. A wake can come with no signal: the
;;;;                                caller looks again at what it waits for.
;;;;   (host-sched-signal who)      wake WHO (the lock held)
;;;;   (host-sched-broadcast)       wake every slot and the run loop
;;;;   (host-sched-self)            the who of the calling host thread: its
;;;;                                slot, a unit's, thread-max for the run loop
;;;;   (host-sched-usec)            the host's monotonic clock, microseconds
;;;;
;;;; The references have no threads: ctil --eval and ECL run the
;;;; deterministic scheduler only (docs/tests.md). They do what one thread
;;;; can do: no lock to take, no thread to start, no wait.

(in-package :sched)

(defhost host-sched-start ((slot (unsigned-byte 32))) (signed-byte 32)
  -1)

(defhost host-sched-lock () nil
  nil)

(defhost host-sched-unlock () nil
  nil)

(defhost host-sched-wait ((who (unsigned-byte 32)) (usec (unsigned-byte 64))) nil
  nil)

(defhost host-sched-signal ((who (unsigned-byte 32))) nil
  nil)

(defhost host-sched-self () (unsigned-byte 32)
  thread-max)

(defhost host-sched-broadcast () nil
  nil)

(defvar *ref-sched-usec* 0 "Reference only: the clock, one millisecond a reading")

(defhost host-sched-usec () (unsigned-byte 64)
  (setq *ref-sched-usec* (+ *ref-sched-usec* 1000)))
