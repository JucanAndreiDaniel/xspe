;;;; sched_lock_reentry.lisp - verify same-thread sched_lock re-entry traps loudly instead of hanging (Issue #5135).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Lowered with hostmode.lisp (:threads-host) and ontrap.c (which catches SIGABRT and exits cleanly):
;;;; acquires sched_lock as +SCHED-LC-THREAD+, enables SCHED-LOCK-CHECK-SET, and attempts an unlocked
;;;; WORK-PUSH (which enters SCHED-LOCK-ENTER +SCHED-LC-UNIT-SYNC+ while sched_lock is already held).
;;;; Must print the diagnostic and trap immediately instead of deadlocking.

(in-package :sched)

(defunit work
  :body work-item :items 16 :batch 4 :arity 2
  :role :compute :work-ns 80000 :switches 1)

(define-unit-stream work)

(defun work-item (a0 a1)
  (declare (type (unsigned-byte 64) a0 a1) (ignore a0 a1))
  nil)

(define-unit-runs)

(define-entry main "main" ()
  (sched-threads-reset)
  (sched-reset)
  (sched-host-set 1)
  (setf (ccrt-nclusters *sched-conc-table*) 1
        (ccrt-total-cores *sched-conc-table*) 4)
  (sched-conc-set-cluster 0 0 4 4000 15 0)
  ;; 1. With lock-check=1 and lock-prof=0, sched-lock-wait must refresh *sched-lock-held-caller*.
  (sched-lock-check-set 1)
  (sched-lock-enter +sched-lc-thread+)
  (setq *sched-lock-held-caller* +sched-lc-loop+)
  (sched-lock-wait thread-max 1 +sched-lc-unit-sync+)
  (if (= *sched-lock-held-caller* +sched-lc-unit-sync+)
      (host-write-string "wait-caller ok")
      (host-write-string "wait-caller FAIL"))
  (host-newline)
  (sched-lock-leave)
  ;; 2. With lock-check=0 and lock-prof=1, same-thread re-entry must still trap with held-by=thread.
  (sched-lock-check-set 0)
  (sched-lock-prof-set 1)
  (work-stream-reset)
  (work-thread-start)
  (sched-lock-enter +sched-lc-thread+)
  ;; Unlocked WORK-PUSH while holding sched_lock must trap loudly instead of deadlocking.
  (work-push 1 2)
  (host-write-string "FAIL: did not trap")
  (host-newline)
  (sched-lock-leave)
  nil)

#-ctil (main)
