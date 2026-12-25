;;;; ulock.lisp - Darwin XNU __ulock_wait/__ulock_wake syncpoint host (XSPE_SYNC_HOST=ulock), as a command ISA.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Direct XNU address-wait primitives (tools/ctil/resolute/unix/darwinw.h [XNU-ULOCK] [MACH-TIME]):
;;;;   - __ulock_wait / __ulock_wake (UL_COMPARE_AND_WAIT, ULF_WAKE_ALL, ULF_NO_ERRNO) for CBC futex
;;;;     syscalls, per-slot scheduler thread parking, and multi-object event/semaphore syncpoint waits;
;;;;   - mach_wait_until / mach_absolute_time for sub-millisecond deadline sleeps.
;;;; Costs marked estimate await live macOS calibration.

(in-package :isel)

(defhostisa wait-ulock :row ("XSPE_SYNC_HOST" "ulock"))

;; uncontended no-sleep check on a signaled syncpoint, ns (estimate)
(defhostcmd wait-ulock nosleep :kind :wait :on :kernel :cost (:cpu 250 :p99 600))

;; cross-core wake via __ulock_wake / __ulock_wait on wait-any, ns (estimate)
(defhostcmd wait-ulock wait-any :kind :wait :on :kernel :cost (:cpu 1800 :p99 4500))

;; cross-core wake on atomic wait-all (4 objects), ns (estimate)
(defhostcmd wait-ulock wait-all :kind :wait :on :kernel :cost (:cpu 2100 :p99 5500))

;; 1 ms deadline timeout lateness via mach_wait_until / __ulock_wait (median, p99), ns (estimate)
(defhostcmd wait-ulock mux-wait :kind :wait :on :kernel :late 4000 :p99 25000)
