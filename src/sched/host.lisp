;;;; host.lisp - the host mode: each guest thread on a host thread, one machine lock.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; In a run on host threads (sched-host-mode-p) the guest threads run their guest code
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
;;;; The units (table.lisp, the PS3's SPUs) run each on a host thread too
;;;; (sched-host-unit), as the guest threads do: their code without the
;;;; lock, what they do around it (their calls to the system, the state they
;;;; share with it) with the lock, in os-unit-begin and os-unit-end. A unit
;;;; with nothing to run sleeps on its own wake (sched-unit-wake), and for an
;;;; event of time no longer than os-unit-recheck says.
;;;;
;;;; The run loop (sched-loop-host, on the binary's main thread) starts a
;;;; host thread for each ready thread and unit that has none, runs the
;;;; platform (os-tick), ends the waits whose deadline passed (sched-expire)
;;;; and sleeps until the next deadline. Priorities and core masks do not
;;;; choose who runs: the host's scheduler does. When the loop stops (a
;;;; limit, a fault, the end), each thread stops at its next turn of the
;;;; lock and sleeps until the next sched-loop.

(in-package :sched)

(defconstant sched-host-tick 1000)        ; the loop looks at the limits at least each millisecond

(defun sched-unit-wake (u)
  "U may have become ready (the lock held): wake its host thread, or start it"
  (declare (type (unsigned-byte 32) u))
  ;; a stopped run wakes nobody: the loop's start does, so that what the
  ;; machine's owner changes between runs no unit sees half done
  (when (and (sched-host-mode-p) (= *sched-stop* sched-stop-running))
    (if (= (aref *unit-host* u) 1)
        (host-sched-signal (unit-who u))
        (when (and (os-unit-ready-p u) (>= (host-sched-start (unit-who u)) 0))
          (setf (aref *unit-host* u) 1))))
  nil)

(defmacro sched-unit-locked (&body body)
  "BODY with the machine lock, from a unit's code (its lock let go, the
   host mode); BODY alone in the deterministic mode"
  `(if (sched-host-mode-p)
       (progn (host-sched-lock)
              (let ((r (progn ,@body))) (host-sched-unlock) r))
       (progn ,@body)))

(defun sched-host-spawn ()
  "start a host thread for each ready thread and unit that has none (the lock held)"
  (dotimes (i thread-max)
    (when (and (= (aref *thr-host* i) 0) (= (aref *thr-state* i) thread-ready))
      (when (>= (host-sched-start i) 0)
        (setf (aref *thr-host* i) 1))))
  (os-units-dispatch)
  (dotimes (u unit-max)
    (when (and (= (aref *unit-host* u) 0) (os-unit-ready-p u))
      (when (>= (host-sched-start (unit-who u)) 0)
        (setf (aref *unit-host* u) 1)))))

(defun sched-host-unit (u)
  "the life of the host thread of unit U: a turn of its code whenever it is
   ready and the run goes on, the lock let go during the code"
  (declare (type (unsigned-byte 32) u))
  (host-sched-lock)
  (loop
    (cond
      ((/= *sched-stop* sched-stop-running)
       (setf (aref *unit-parked* u) 1)
       (host-sched-signal thread-max)
       (host-sched-wait (unit-who u) 0)
       (setf (aref *unit-parked* u) 0))
      ((= *sched-world-stop* 1) (host-sched-wait (unit-who u) 0))
      ((not (os-unit-ready-p u))
       (host-sched-wait (unit-who u) (os-unit-recheck u)))
      (t
       (os-unit-begin u)
       (setf (aref *unit-running* u) 1)
       (let ((q *sched-quantum*))
         (declare (type (unsigned-byte 64) q))
         (setq *sched-unlocked* (+ *sched-unlocked* 1))
         (host-sched-unlock)
         (let ((n (os-unit-run u q)))
           (declare (type (unsigned-byte 64) n))
           (host-sched-lock)
           (sched-host-relocked)
           (setf (aref *unit-running* u) 0)
           (setq *sched-ran* (wrap 64 (+ *sched-ran* n)))
           (os-unit-end u n)
           ;; a stopping loop waits for the units' turns to end
           (unless (= *sched-stop* sched-stop-running) (host-sched-signal thread-max))))))))

(defun sched-host-relocked ()
  "a host thread back from its code holds the lock again (a safe point): one fewer runs unlocked, and
   a thread that waits to run alone hears of it"
  (setq *sched-unlocked* (- *sched-unlocked* 1))
  (when (= *sched-world-stop* 1) (host-sched-signal *sched-world-who*))
  nil)

(defun sched-stop-world ()
  "the calling host thread, in its code (guest code or a unit's, the lock let go), runs alone until
   sched-resume-world: every other one stops at its next safe point (the end of its run or of the
   unit's turn) and none starts again; another thread's stop first ends. The deterministic mode has
   one thread: nothing to do"
  (when (sched-host-mode-p)
    (let ((me (host-sched-self)))
      (declare (type (unsigned-byte 32) me))
      (host-sched-lock)
      ;; at a safe point itself while it waits: counted out, so that another stop can finish
      (sched-host-relocked)
      (loop (when (= *sched-world-stop* 0) (return)) (host-sched-wait me 0))
      (setq *sched-world-stop* 1 *sched-world-who* me)
      (loop (when (= *sched-unlocked* 0) (return)) (host-sched-wait me 0))
      (host-sched-unlock)))
  nil)

(defun sched-resume-world ()
  "the end of the caller's sched-stop-world: the others go on"
  (when (sched-host-mode-p)
    (host-sched-lock)
    (setq *sched-world-stop* 0 *sched-unlocked* (+ *sched-unlocked* 1))
    (host-sched-broadcast)
    (host-sched-unlock))
  nil)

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
        ((or (= state thread-waiting) (/= *sched-stop* sched-stop-running) (= *sched-world-stop* 1))
         (host-sched-wait slot 0))
        (t
         (when (= (aref *thr-fresh* slot) 1)
           (setf (aref *thr-fresh* slot) 0)
           (os-setup slot))
         (setq *sched-unlocked* (+ *sched-unlocked* 1))
         (host-sched-unlock)
         (let ((n (sched-host-run slot)))
           (host-sched-lock)
           (sched-host-relocked)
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
  (if (> slot thread-max)
      (sched-host-unit (- slot thread-max 1))
      (sched-host-thread slot))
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
    ;; asked for between runs, the dump waits for a turn that follows a wait: by then the units the run's start
    ;; woke run again
    (when (= *sched-dump* 2)
      (setq *sched-dump* 0)
      (os-stall-dump))
    (when (= *sched-dump* 1) (setq *sched-dump* 2))
    (let ((now (clock-now)) (next (sched-next-deadline)))
      (declare (type (unsigned-byte 64) now next))
      (cond
        ((or (sched-ready-p) (os-busy-p))
         (host-sched-wait thread-max (if (> next now) (min sched-host-tick (- next now)) 1)))
        ((/= next no-deadline)
         (host-sched-wait thread-max (if (> next now) (min sched-host-tick (- next now)) 1)))
        ((sched-waiting-p) (setq *sched-stop* sched-stop-deadlock))
        (t (setq *sched-stop* sched-stop-exit)))))
  ;; every unit's thread waits for the next run before this one returns:
  ;; what changes the machine after it (a test, a save state) is alone
  (dotimes (u unit-max)
    (when (= (aref *unit-host* u) 1) (host-sched-signal (unit-who u))))
  (loop
    (unless (dotimes (u unit-max nil)
              (when (and (= (aref *unit-host* u) 1) (= (aref *unit-parked* u) 0)) (return t)))
      (return))
    (host-sched-wait thread-max sched-host-tick))
  (host-sched-unlock))
