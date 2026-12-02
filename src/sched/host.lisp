;;;; host.lisp - the host mode: each guest thread on a host thread, one machine lock.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; In a build with XSPE_THREADS=host the guest threads run their guest code
;;;; in parallel, each on a host thread (host-sched-start). One machine lock
;;;; (host-sched-lock) guards the kernel and HLE state, this machinery's
;;;; table included:
;;;;
;;;;   * A thread holds the lock while it runs a call (os-call), and sets
;;;;     *THR-CURRENT* to its slot when it takes it: the system's calls read
;;;;     the calling thread from there, as in the deterministic mode.
;;;;   * It lets the lock go while it runs guest code (os-step), up to
;;;;     *SCHED-QUANTUM* instructions, then takes it again to count them and
;;;;     to see whether the run goes on.
;;;;   * A call that must wait blocks with sched-block (the futex form,
;;;;     wait.lisp); when it returns, the thread sees itself waiting and
;;;;     sleeps on its host thread (host-sched-wait), which lets the lock go.
;;;;     sched-wake signals it.
;;;;   * The guest's own atomics (exclusives, reservations) do not take the
;;;;     lock: each ISA's are host compare-and-swaps in this mode (the
;;;;     a64-cas and ppc-cas switches, core's cas-mem), and the reservation
;;;;     stores of a 128-byte line take its stripe (core's line-locked), with
;;;;     the SPU's putllc (spu-cas). A plain store of another thread takes no
;;;;     stripe: it can still fall between a putllc's compare and its copy.
;;;;
;;;; The run loop (sched-loop-host, on the binary's main thread) starts a
;;;; host thread for each ready thread that has none, runs the platform
;;;; (os-tick), ends the waits whose deadline passed (sched-expire) and
;;;; sleeps until the next deadline. Priorities and core masks do not
;;;; choose who runs: the host's scheduler does. When the loop stops (a
;;;; limit, a fault, the end), each thread stops at its next turn of the
;;;; lock and sleeps until the next sched-loop.

(in-package :sched)

(defconstant sched-host-tick 1000)        ; the loop looks at the limits at least each millisecond

(defun sched-host-spawn ()
  "start a host thread for each ready thread that has none (the lock held)"
  (dotimes (i thread-max)
    (when (and (= (aref *thr-host* i) 0) (= (aref *thr-state* i) thread-ready))
      (when (>= (host-sched-start i) 0)
        (setf (aref *thr-host* i) 1)))))

(defun sched-host-run (slot)
  "run guest code of SLOT, the lock not held, until a call, a fault or a
   quantum -> the instructions run"
  (declare (type (unsigned-byte 32) slot))
  (let ((n 0))
    (declare (type (unsigned-byte 64) n))
    (loop
      (when (or (>= n *sched-quantum*) (os-call-p slot) (os-fault-p slot)) (return))
      (setq n (+ n (os-step slot (- *sched-quantum* n)))))
    n))

(defun sched-host-stop (code)
  "the run stops with CODE: the loop learns it"
  (declare (type (unsigned-byte 8) code))
  (when (= *sched-stop* sched-stop-running)
    (setq *sched-stop* code))
  (host-sched-signal thread-max))

(defun sched-host-thread (slot)
  "the life of the host thread of SLOT"
  (declare (type (unsigned-byte 32) slot))
  (host-sched-lock)
  (loop
    (let ((state (aref *thr-state* slot)))
      (cond
        ((and (/= state thread-ready) (/= state thread-waiting)) (return))
        ((or (= state thread-waiting) (/= *sched-stop* sched-stop-running))
         (host-sched-wait slot 0))
        (t
         (when (= (aref *thr-fresh* slot) 1)
           (setf (aref *thr-fresh* slot) 0)
           (os-setup slot))
         (host-sched-unlock)
         (let ((n (sched-host-run slot)))
           (host-sched-lock)
           (setq *thr-current* slot *sched-switch* 0
                 *sched-steps* (wrap 64 (+ *sched-steps* n)) *sched-ran* (wrap 64 (+ *sched-ran* n))))
         (cond ((os-fault-p slot) (sched-host-stop sched-stop-exception))
               ((os-call-p slot)
                (setq *sched-steps* (wrap 64 (+ *sched-steps* 1)) *sched-ran* (wrap 64 (+ *sched-ran* 1)))
                (let ((r (os-call slot)))
                  (unless (= r 0) (sched-host-stop r)))
                (sched-host-spawn)
                (when (os-exit-p) (host-sched-signal thread-max))))))))
  (setf (aref *thr-host* slot) 0)
  (host-sched-signal thread-max)
  (host-sched-unlock))

;; the C entry of a host thread: the resolute's host-sched-start runs it
(define-entry sched-thread-entry "sched_thread" (slot)
  (declare (type (unsigned-byte 32) slot))
  (sched-host-thread slot)
  nil)

(defun sched-ready-p ()
  (dotimes (i thread-max nil)
    (when (= (aref *thr-state* i) thread-ready) (return t))))

(defun sched-loop-host (max)
  "the host mode's loop, on the binary's main thread"
  (declare (type (unsigned-byte 64) max))
  (host-sched-lock)
  (setq *sched-stop* sched-stop-running *sched-ran* 0 *sched-idle* 0)
  (host-sched-broadcast)                  ; the threads a previous stop put to sleep go on
  (loop
    (when (os-exit-p)
      (sched-kill-all)
      (setq *sched-stop* sched-stop-exit))
    (when (/= *sched-stop* sched-stop-running) (return))
    (when (or (>= *sched-ran* max) (>= (clock-now) *sched-until*))
      (setq *sched-stop* sched-stop-max-steps)
      (return))
    (os-tick)
    (sched-expire (clock-now))
    (sched-host-spawn)
    (let ((now (clock-now)) (next (sched-next-deadline)))
      (declare (type (unsigned-byte 64) now next))
      (cond
        ((os-busy-p)
         (setq *sched-ran* (wrap 64 (+ *sched-ran* (os-idle-run))))
         ;; what runs without a thread runs under the lock: let the threads' calls in between
         (when (sched-ready-p) (host-sched-wait thread-max 1)))
        ((sched-ready-p)
         (host-sched-wait thread-max (if (> next now) (min sched-host-tick (- next now)) 1)))
        ((/= next no-deadline)
         (host-sched-wait thread-max (if (> next now) (min sched-host-tick (- next now)) 1)))
        ((sched-waiting-p) (setq *sched-stop* sched-stop-deadlock))
        (t (setq *sched-stop* sched-stop-exit)))))
  (host-sched-unlock))
