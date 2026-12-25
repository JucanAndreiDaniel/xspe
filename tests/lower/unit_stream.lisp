;;;; unit_stream.lisp - lowered C99 test for :STREAM units + CORE:CONCPLAN over real OS worker threads.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Exercises:
;;;;   1. Real multi-threaded :STREAM unit (ring capacity 32, batch 8, arity 2, :leaves :once) pushing 256
;;;;      items across wrap-around and full-ring backpressure, draining cleanly at WORK-SYNC, and observing
;;;;      wait durations into CORE:CONCPLAN EWMA (SCHED-CONC-UNIT-WAIT-KIND).
;;;;   2. UNITS-REST drain across a second burst of items.
;;;;   3. Deterministic override (SCHED-CONC-SET-DETERMINISTIC 1) resolving to inline execution (*WORK-THREAD* = 0).
;;;;   4. 1-core host topology resolving to inline execution (*WORK-THREAD* = 0) with identical rolling hash.
;;;;   5. Real-thread OS-CALL (holding sched_lock) pushing/syncing via WORK-PUSH-LOCKED / WORK-SYNC-LOCKED /
;;;;      WORK-THREAD-REST-LOCKED (single thread, 2 concurrent threads, and 1-core inline with SCHED-UNIT-LOCKED)
;;;;      under *SCHED-LOCK-CHECK* = 1 and *SCHED-LOCK-PROF* = 1 (Issue #5135).

(in-package :sched)

(declaim (type (unsigned-byte 64) *work-hash* *work-count* *work-leaves* *work-self-syncs* *work-chain*
                                  *work-sum* *work-want-n* *work-want-sum* *work-overlap* *work-worldbad*
                                  *us-cb-hits*)
         (type (unsigned-byte 32) *work-in-body* *work-guests-done* *us-os-mode* *us-os-done* *us-os-bad*
                                  *us-in-leaf* *us-ws-rounds* *us-ready* *us-alone* *us-seen* *us-back* *us-w-done*)
         (type (simple-array (unsigned-byte 8) (4)) *work-tags*)
         (type (simple-array (unsigned-byte 32) (4)) *work-gi*))
(defparameter *work-hash* 0)
(defparameter *work-count* 0)
(defparameter *work-leaves* 0)
(defparameter *work-self-syncs* 0)
(defparameter *work-chain* 0)
(defparameter *work-sum* 0)
(defparameter *work-want-n* 0)
(defparameter *work-want-sum* 0)
(defparameter *work-overlap* 0)
(defparameter *work-worldbad* 0)
(defparameter *work-in-body* 0)
(defparameter *work-guests-done* 0)
(defparameter *us-cb-hits* 0)
(defparameter *us-os-mode* 0)
(defparameter *us-os-done* 0)
(defparameter *us-os-bad* 0)
(defparameter *us-in-leaf* 0)
(defparameter *us-ws-rounds* 0)
(defparameter *us-ready* 0)
(defparameter *us-alone* 0)
(defparameter *us-seen* 0)
(defparameter *us-back* 0)
(defparameter *us-w-done* 0)

(defun us-spin (us)
  (declare (type (unsigned-byte 64) us))
  (let ((t0 (host-sched-usec)))
    (declare (type (unsigned-byte 64) t0))
    (loop (when (>= (- (host-sched-usec) t0) us) (return))))
  nil)

(defun us-get (what)
  "Read a shared test word under sched_lock (caller does not hold sched_lock)."
  (declare (type (unsigned-byte 32) what))
  (sched-lock-enter +sched-lc-loop+)
  (let ((r (case what
             (0 *us-ready*)
             (1 *us-alone*)
             (2 *sched-world-stop*)
             (3 (if (= *work-completed* 1) 1 0))
             (t 0))))
    (declare (type (unsigned-byte 32) r))
    (sched-lock-leave)
    r))

(defun us-look-alone ()
  "Spin 15 ms checking whether another thread entered its exclusive world-stop section while this leaf runs."
  (dotimes (k 150)
    (when (= (us-get 1) 1)
      (setq *us-seen* (+ *us-seen* 1))
      (return))
    (us-spin 100))
  nil)
(defparameter *work-tags* (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *work-gi* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))

(defunit work
  :body work-item :items 32 :batch 8 :arity 2
  :role :compute :work-ns 80000 :switches 1
  :reads (cmd) :writes (out)
  :syncs ((drain :wait-ns 12000 :late-weight 2))
  :leaves ((work-tag :last ((slot 4) val) (setf (aref *work-tags* slot) val))
           (work-flag :once ()
             (progn
               (setq *us-in-leaf* 1)
               (setq *work-leaves* (+ *work-leaves* 1))
               (when (or (= *us-os-mode* 5) (= *us-os-mode* 6) (= *us-os-mode* 7))
                 (us-look-alone))
               (cond
                 ((= *work-chain* 1)
                  (setq *work-chain* 0)
                  (work-push 50 1)
                  (work-sync))
                 ((= *work-chain* 2)
                  ;; Findings 1/2/3 stress: re-entrant push + sync AND chained leaf during concurrent sched-stop-world
                  (setq *work-chain* 0)
                  (us-spin 20)
                  (work-push 15 1)
                  (work-sync))
                 ((= *work-chain* 3)
                  ;; Deterministic Findings 1/2/3b: trigger sched-stop-world from inside :LEAVES while owning *work-taking*,
                  ;; wait until *sched-world-stop*=1, then push a leaf-triggering item + sync -> second leaf iteration!
                  (setq *work-chain* 0)
                  (sched-lock-enter +sched-lc-loop+)
                  (setq *us-ready* 1)
                  (sched-lock-leave)
                  (loop (when (= (us-get 2) 1) (return)) (us-spin 50))
                  (when (= (us-get 1) 1) (setq *us-seen* (+ *us-seen* 1)))
                  (work-push 15 1)
                  (work-sync)
                  (when (= (us-get 1) 1) (setq *us-seen* (+ *us-seen* 1))))
                 ((= *work-chain* 4)
                  ;; Phee v2 #1: :LEAVES owner pushes slow item + extra items and sleeps in WORK-SYNC on active-w
                  ;; while slot 15 calls sched-stop-world; sched-stop-world must broadcast to wake the sleeper.
                  (setq *work-chain* 0)
                  (work-push 255 1)
                  (dotimes (j 16) (work-push j 1))
                  (sched-lock-enter +sched-lc-loop+)
                  (setq *us-ready* 1)
                  (sched-lock-leave)
                  (work-sync)
                  (when (= (us-get 1) 1) (setq *us-seen* (+ *us-seen* 1)))))
               (setq *us-in-leaf* 0)))))

(define-unit-stream work)

(defun work-item (a0 a1)
  (declare (type (unsigned-byte 64) a0 a1))
  (cond
    ((= a1 666666)
     ;; Exercise SCHED-UNIT-LOCKED inside BODY (must never double-lock even in 1-core inline WORK-PUSH-LOCKED)
     ;; and assert mutual exclusion via *work-in-body* across concurrent inline callers
     (unless (= *work-in-body* 0) (setq *work-overlap* (+ *work-overlap* 1)))
     (setq *work-in-body* 1)
     (sched-unit-locked
       (setq *us-cb-hits* (+ *us-cb-hits* 1)))
     (setq *work-in-body* 0))
    ((= a1 999999)
     ;; Re-entrant self-sync / units-rest on the worker thread must be a safe no-op
     (work-sync)
     (units-rest)
     (setq *work-self-syncs* (+ *work-self-syncs* 1)))
    ((= a1 888888)
     ;; Ordered :last + :once leaf item with brief delay on early items so worker finishes part before stop
     (when (= a0 1)
       (let ((t0 (host-sched-usec)))
         (declare (type (unsigned-byte 64) t0))
         (loop (when (>= (- (host-sched-usec) t0) 200) (return)))))
     (setq *work-count* (+ *work-count* 1))
     (work-tag 0 (logand a0 #xFF))
     (work-flag))
    ((= a1 777777)
     ;; Multi-guest + world-stop + stop/resume mutual exclusion check
     (unless (= *work-in-body* 0) (setq *work-overlap* (+ *work-overlap* 1)))
     (setq *work-in-body* 1)
     (when (= (logand a0 63) 5)
       (let ((t0 (host-sched-usec)))
         (declare (type (unsigned-byte 64) t0))
         (loop (when (>= (- (host-sched-usec) t0) 15) (return)))))
     (setq *work-count* (+ *work-count* 1)
           *work-sum* (wrap 64 (+ *work-sum* (wrap 64 (* (+ a0 1) 7)))))
     (work-tag (logand a0 3) (+ 1 (logand a0 127)))
     (when (= (logand a0 15) 15) (work-flag))
     (setq *work-in-body* 0))
    (t
     ;; Brief deterministic delay on final burst item so WORK-SYNC observes a real wait sample
     (when (= a0 255)
       (let ((t0 (host-sched-usec)))
         (declare (type (unsigned-byte 64) t0))
         (loop (when (>= (- (host-sched-usec) t0) 2000) (return)))))
     (setq *work-hash* (wrap 64 (+ (wrap 64 (* *work-hash* 131)) (logxor a0 (wrap 64 (* a1 17))) 1))
           *work-count* (+ *work-count* 1))
     (when (= (logand a0 15) 15) (work-flag))))
  nil)

(define-unit-runs)

;; Guest thread hooks for test 2d (*us-os-mode* = 0) and test 5 (*us-os-mode* = 1..3, Issue #5135)
(defun os-call-p (slot)
  (declare (type (unsigned-byte 32) slot))
  (cond
    ((= *us-os-mode* 0)
     (and (< slot 4) (>= (aref *work-gi* slot) 600)))
    ((= *us-os-mode* 4)
     ;; Slot 14 runs os-call (locked caller), slot 15 runs os-step (unlocked world-stop driver) until done
     (or (= slot 14) (and (= slot 15) (>= *us-ws-rounds* 40))))
    ((or (= *us-os-mode* 5) (= *us-os-mode* 6) (= *us-os-mode* 7))
     ;; Deterministic world-stop vs locked/unlocked sync repros (Aogo's 4 cases + in-leaf world-stop)
     (if (= slot 14) (= *us-back* 1) (= *us-w-done* 1)))
    (t t)))

(defun os-call (slot)
  (declare (type (unsigned-byte 32) slot))
  (cond
    ((= *us-os-mode* 0)
     (setf (aref *thr-state* slot) thread-zombie)
     (setq *work-guests-done* (+ *work-guests-done* 1))
     (sched-lock-broadcast))
    ((= *us-os-mode* 1)
     ;; Real guest syscall holding sched_lock: push 64 items (> 32-slot ring -> backpressure wait),
     ;; sync with re-entrant leaf chain, then push 16 more and drain via WORK-THREAD-REST-LOCKED.
     (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
       (setq *us-os-bad* (+ *us-os-bad* 1)))
     (let ((i 0))
       (declare (type (unsigned-byte 64) i))
       (loop while (< i 64) do
         (work-push-locked i (+ i 3))
         (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
           (setq *us-os-bad* (+ *us-os-bad* 1)))
         (setq i (+ i 1))))
     (when (/= *work-leaves* 0)
       (setq *us-os-bad* (+ *us-os-bad* 1)))
     (setq *work-chain* 1)
     (work-sync-locked)
     (when (or (/= (host-sched-held) 1) (/= *thr-current* slot)
               (/= *work-count* 65) (/= *work-leaves* 1)
               (/= *work-taking* 0) (/= *work-in-flight* 0))
       (setq *us-os-bad* (+ *us-os-bad* 1)))
     (setq *work-hash* 0 *work-count* 0)
     (let ((i 0))
       (declare (type (unsigned-byte 64) i))
       (loop while (< i 16) do
         (work-push-locked i (+ i 3))
         (setq i (+ i 1))))
     (work-thread-rest-locked)
     (when (or (/= (host-sched-held) 1) (/= *thr-current* slot)
               (/= *work-count* 16) (/= *work-taking* 0) (/= *work-in-flight* 0))
       (setq *us-os-bad* (+ *us-os-bad* 1)))
     (setq *us-os-done* (+ *us-os-done* 1))
     (setf (aref *thr-state* slot) thread-free))
    ((= *us-os-mode* 2)
     ;; Two concurrent guest threads in OS-CALL pushing 48 items each and syncing under sched_lock.
     (let ((i 0))
       (declare (type (unsigned-byte 64) i))
       (loop while (< i 48) do
         (work-push-locked i 1)
         (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
           (setq *us-os-bad* (+ *us-os-bad* 1)))
         (setq i (+ i 1))))
     (work-sync-locked)
     (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
       (setq *us-os-bad* (+ *us-os-bad* 1)))
     (setq *us-os-done* (+ *us-os-done* 1))
     (setf (aref *thr-state* slot) thread-free))
    ((= *us-os-mode* 3)
     ;; 1-core inline host mode (*work-thread* = 0, *sched-host* = 1) inside OS-CALL:
     ;; WORK-PUSH-LOCKED must release sched_lock around WORK-ITEM so SCHED-UNIT-LOCKED never double-locks.
     (let ((i 0))
       (declare (type (unsigned-byte 64) i))
       (loop while (< i 16) do
         (work-push-locked i 666666)
         (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
           (setq *us-os-bad* (+ *us-os-bad* 1)))
         (setq i (+ i 1))))
     (work-sync-locked)
     (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
       (setq *us-os-bad* (+ *us-os-bad* 1)))
     (setq *us-os-done* (+ *us-os-done* 1))
     (setf (aref *thr-state* slot) thread-free))
    ((= *us-os-mode* 4)
     (cond
       ((= slot 14)
        ;; Locked syscall caller repeatedly pushing leaf-triggering batches + leaf chains + locked syncs
        ;; while slot 15 concurrently runs sched-stop-world (reproduces Findings 1/2/3 under TSan).
        (let ((r 0))
          (declare (type (unsigned-byte 32) r))
          (loop while (< r 40) do
            (let ((i 0))
              (declare (type (unsigned-byte 64) i))
              (loop while (< i 16) do
                (work-push-locked i 1)
                (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
                  (setq *us-os-bad* (+ *us-os-bad* 1)))
                (setq i (+ i 1))))
            (setq *work-chain* 2)
            (work-sync-locked)
            (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
              (setq *us-os-bad* (+ *us-os-bad* 1)))
            (setq r (+ r 1))))
        (setq *us-os-done* (+ *us-os-done* 1))
        (setf (aref *thr-state* slot) thread-free))
       (t
        (setq *us-os-done* (+ *us-os-done* 1))
        (setf (aref *thr-state* slot) thread-free))))
    ((and (or (= *us-os-mode* 5) (= *us-os-mode* 6) (= *us-os-mode* 7)) (= slot 14))
     ;; Modes 5 & 7: locked sync on entry to os-call (5: while world-stop is active; 7: world-stop triggered mid-leaf)
     (when (or (= *us-os-mode* 5) (= *us-os-mode* 7))
       (work-sync-locked)
       (when (or (/= (host-sched-held) 1) (/= *thr-current* slot))
         (setq *us-os-bad* (+ *us-os-bad* 1))))
     (setf (aref *thr-state* slot) thread-free))
    (t
     (setf (aref *thr-state* slot) thread-free)))
  0)

(defun os-step (slot max)
  (declare (type (unsigned-byte 32) slot) (type (unsigned-byte 64) max) (ignore max))
  (when (or (= *us-os-mode* 5) (= *us-os-mode* 6) (= *us-os-mode* 7))
    (if (= slot 14)
        (progn
          (work-push 1 888888)
          (loop (when (= (us-get 3) 1) (return)) (us-spin 50))
          (unless (= *us-os-mode* 7)
            (sched-lock-enter +sched-lc-loop+) (setq *us-ready* 1) (sched-lock-leave)
            (loop (when (= (us-get 2) 1) (return)) (us-spin 50)))
          (when (= *us-os-mode* 6) (work-sync))
          (setq *us-back* 1))
        (progn
          (loop (when (= (us-get 0) 1) (return)) (us-spin 50))
          (sched-stop-world)
          (sched-lock-enter +sched-lc-loop+) (setq *us-alone* 1) (sched-lock-leave)
          (us-spin 25000)
          (sched-lock-enter +sched-lc-loop+) (setq *us-alone* 0) (sched-lock-leave)
          (sched-resume-world)
          (setq *us-w-done* 1)))
    (return-from os-step 1))
  (when (= *us-os-mode* 4)
    ;; Slot 15: repeatedly stop the world while slot 14 runs WORK-PUSH-LOCKED / WORK-SYNC-LOCKED + :LEAVES chains
    (when (and (= slot 15) (< *us-ws-rounds* 40))
      (sched-stop-world)
      (unless (and (= *us-in-leaf* 0) (= *work-in-body* 0))
        (setq *work-worldbad* (+ *work-worldbad* 1)))
      (setq *us-ws-rounds* (+ *us-ws-rounds* 1))
      (sched-resume-world))
    (return-from os-step 1))
  (let ((i (aref *work-gi* slot))
        (n 0)
        (sum 0))
    (declare (type (unsigned-byte 64) i n sum))
    (let ((lim (min (+ i 5) 600)))
      (declare (type (unsigned-byte 64) lim))
      (loop while (< i lim) do
        (let ((val (+ (* i 4) slot)))
          (declare (type (unsigned-byte 64) val))
          (work-push val 777777)
          (setq n (+ n 1)
                sum (wrap 64 (+ sum (wrap 64 (* (+ val 1) 7))))))
        (when (= (mod i 7) slot) (work-sync))
        (when (and (= slot 3) (= (mod i 25) 0))
          (sched-stop-world)
          (units-rest)
          (unless (and (= *work-in-body* 0) (= *work-q-count* 0) (= *work-busy* 0))
            (setq *work-worldbad* (+ *work-worldbad* 1)))
          (sched-resume-world))
        (setq i (+ i 1))))
    (setf (aref *work-gi* slot) (wrap 32 i))
    (when (= i 600) (work-sync))
    (sched-lock-enter +sched-lc-loop+)
    (setq *work-want-n* (+ *work-want-n* n)
          *work-want-sum* (wrap 64 (+ *work-want-sum* sum)))
    (sched-lock-leave))
  1)

(defun us-wait-hosts-clear (first count)
  "Under sched_lock: wait until *thr-host*[first..first+count-1] are all 0."
  (declare (type (unsigned-byte 32) first count))
  (loop
    (let ((alive 0))
      (declare (type (unsigned-byte 32) alive))
      (dotimes (k count)
        (when (/= (aref *thr-host* (+ first k)) 0)
          (setq alive (+ alive 1))))
      (when (= alive 0) (return))
      (sched-lock-wait thread-max 500 +sched-lc-loop+)))
  nil)

(defun us-ref-hash (n)
  (declare (type (unsigned-byte 64) n))
  (let ((h 0) (i 0))
    (declare (type (unsigned-byte 64) h i))
    (loop while (< i n) do
      (setq h (wrap 64 (+ (wrap 64 (* h 131)) (logxor i (wrap 64 (* (+ i 3) 17))) 1))
            i (+ i 1)))
    h))

(defun us-fail (code)
  (declare (type (unsigned-byte 32) code))
  (host-write-string "FAIL ")
  (host-write-udec code)
  (host-newline)
  nil)

(defun us-check (ok code)
  (declare (type (unsigned-byte 32) code))
  (unless ok (us-fail code))
  nil)

(define-entry main "main" ()
  (sched-threads-reset)
  (sched-reset)

  ;; Ensure multi-core table (4 cores) so concplan selects threaded execution even on 1-core CI runners
  (setf (ccrt-nclusters *sched-conc-table*) 1
        (ccrt-total-cores *sched-conc-table*) 4)
  (sched-conc-set-cluster 0 0 4 4000 15 0)

  ;; 1. Multi-core real OS worker thread: 256 items across 32-slot ring (8x wrap-around)
  (setq *work-hash* 0 *work-count* 0 *work-leaves* 0 *work-self-syncs* 0)
  (work-stream-reset)
  (work-thread-start)
  (us-check (= *work-thread* 1) 101)
  (us-check (= (os-unit-role 0) +cc-role-compute+) 102)
  (let ((i 0))
    (declare (type (unsigned-byte 64) i))
    (loop while (< i 256) do
      (work-push i (+ i 3))
      (setq i (+ i 1))))
  ;; Even after 8x full-ring wrap-around, :LEAVES must NOT have drained during WORK-PUSH
  (us-check (= *work-leaves* 0) 110)
  (work-sync)
  (let ((ref256 (us-ref-hash 256)))
    (declare (type (unsigned-byte 64) ref256))
    (us-check (= *work-hash* ref256) 103)
    (us-check (= *work-count* 256) 104)
    (us-check (= *work-submitted* 256) 105)
    (us-check (= *work-completed* 256) 106)
    (us-check (= *work-syncs* 1) 107)
    (us-check (= *work-leaves* 1) 108)
    (us-check (= (sched-conc-unit-wait-kind 0) 16) 112)
    (us-check (> (aref (ccrs-samples *sched-conc-state*) (sched-conc-unit-wait-kind 0)) 0) 109))

  ;; 1b. Re-entrant self-sync from inside WORK-ITEM on the real OS worker thread (must not deadlock)
  (work-push 7 999999)
  (work-sync)
  (us-check (= *work-self-syncs* 1) 111)

  ;; 1c. Leaf pushing a follow-up item and calling WORK-SYNC on real OS threads (Issue #5124)
  (setq *work-count* 0 *work-leaves* 0 *work-chain* 1)
  (work-push 15 1)
  (work-sync)
  (us-check (= *work-count* 2) 113)
  (us-check (= *work-leaves* 1) 114)
  (us-check (= *work-taking* 0) 115)
  (us-check (= *work-in-flight* 0) 116)

  ;; 2. Second burst drained by UNITS-REST
  (setq *work-hash* 0 *work-count* 0)
  (let ((i 0))
    (declare (type (unsigned-byte 64) i))
    (loop while (< i 40) do
      (work-push i (+ i 3))
      (setq i (+ i 1))))
  (units-rest)
  (us-check (= *work-hash* (us-ref-hash 40)) 201)
  (us-check (= *work-count* 40) 202)
  (us-check (= *work-submitted* 299) 203)
  (us-check (= *work-completed* 299) 204)

  ;; 2b. Stopped/parked worker (*sched-stop* /= sched-stop-running): sync & enqueue drain inline with zero deadlock
  (sched-lock-enter +sched-lc-loop+)
  (setq *sched-stop* sched-stop-exit)
  (sched-lock-broadcast)
  (loop while (= (aref *unit-parked* 0) 0) do
    (sched-lock-wait thread-max 1000 +sched-lc-loop+))
  (sched-lock-leave)
  (setq *work-hash* 0 *work-count* 0)
  (let ((i 0))
    (declare (type (unsigned-byte 64) i))
    (loop while (< i 40) do
      (work-push i (+ i 3))
      (setq i (+ i 1))))
  (work-sync)
  (us-check (= *work-hash* (us-ref-hash 40)) 205)
  (us-check (= *work-count* 40) 206)

  ;; 2c. Partial worker completion + stop + direct WORK-SYNC preserves :last/:once order (Phee #2/#10)
  (setq *work-count* 0 *work-leaves* 0)
  (setf (aref *work-tags* 0) 0)
  (work-stream-reset)
  (sched-lock-enter +sched-lc-loop+)
  (setq *sched-stop* sched-stop-running)
  (sched-lock-broadcast)
  (sched-lock-leave)
  ;; Queue 24 items: first 16 tag=1 (slow enough for partial worker progress), final 8 tag=2
  (let ((i 0))
    (declare (type (unsigned-byte 64) i))
    (loop while (< i 16) do
      (work-push 1 888888)
      (setq i (+ i 1)))
    ;; Wait for worker to finish at least 1 batch (tag=1 in *work-tag-done*) before stopping
    (loop
      (let ((done 0))
        (declare (type (unsigned-byte 64) done))
        (sched-lock-enter +sched-lc-loop+)
        (setq done *work-completed*)
        (sched-lock-leave)
        (when (>= done 8) (return)))
      (let ((t0 (host-sched-usec)))
        (declare (type (unsigned-byte 64) t0))
        (loop (when (>= (- (host-sched-usec) t0) 100) (return)))))
    (setq i 0)
    (loop while (< i 8) do
      (work-push 2 888888)
      (setq i (+ i 1))))
  (sched-lock-enter +sched-lc-loop+)
  (setq *sched-stop* sched-stop-exit)
  (sched-lock-broadcast)
  (sched-lock-leave)
  ;; Direct WORK-SYNC must wait for active worker turn, drain remaining queued items inline in order,
  ;; and deliver :last=2 (never inverted to 1) and :once=1 (never double-fired)
  (work-sync)
  (us-check (= *work-count* 24) 207)
  (us-check (= (aref *work-tags* 0) 2) 208)
  (us-check (= *work-leaves* 1) 209)
  (us-check (= *work-taking* 0) 210)
  (us-check (= *work-in-flight* 0) 211)
  (us-check (= *work-busy* 0) 212)

  ;; 2d. 4 guest host threads + world-stop + continuous stop/resume: 0 overlapping bodies, 0 lost items
  (setq *work-count* 0 *work-sum* 0 *work-want-n* 0 *work-want-sum* 0
        *work-overlap* 0 *work-worldbad* 0 *work-in-body* 0 *work-guests-done* 0)
  (dotimes (s 4) (setf (aref *work-gi* s) 0))
  (work-stream-reset)
  (sched-host-set 1)
  (sched-lock-enter +sched-lc-loop+)
  (setq *sched-stop* sched-stop-running)
  (sched-lock-broadcast)
  (dotimes (s 4)
    (setf (aref *thr-state* s) thread-ready
          (aref *thr-prio* s) 10
          (aref *thr-mask* s) #xFF
          (aref *thr-core* s) 0
          (aref *thr-held-core* s) -1
          (aref *thr-deadline* s) no-deadline
          (aref *thr-fresh* s) 0
          (aref *thr-host* s) 1)
    (host-sched-start s))
  (sched-lock-leave)
  (let ((fin 0) (stop 0))
    (declare (type (unsigned-byte 32) fin stop))
    (loop while (< fin 4) do
      (let ((t0 (host-sched-usec))
            (dur (if (= stop 1) 50 200)))
        (declare (type (unsigned-byte 64) t0 dur))
        (loop (when (>= (- (host-sched-usec) t0) dur) (return))))
      (sched-lock-enter +sched-lc-loop+)
      (setq stop (- 1 stop))
      (setq *sched-stop* (if (= stop 1) sched-stop-exit sched-stop-running))
      (sched-lock-broadcast)
      (setq fin *work-guests-done*)
      (sched-lock-leave)))
  (sched-lock-enter +sched-lc-loop+)
  (setq *sched-stop* sched-stop-running)
  (sched-lock-broadcast)
  (sched-lock-leave)
  (work-sync)
  ;; Re-clear *sched-host* back to 0 for tests 3 & 4
  (sched-host-set 0)
  (us-check (= *work-overlap* 0) 220)
  (us-check (= *work-worldbad* 0) 221)
  (us-check (= *work-count* 2400) 222)
  (us-check (= *work-count* *work-want-n*) 223)
  (us-check (= *work-sum* *work-want-sum*) 224)
  (us-check (= *work-in-flight* 0) 225)
  (us-check (= *work-busy* 0) 226)

  ;; 3. Deterministic override with host=1 -> concplan selects inline, and sched-conc-reset preserves it
  (sched-conc-set-deterministic 1)
  (sched-conc-reset)
  (us-check (= *sched-conc-deterministic* 1) 308)
  (setq *work-hash* 0 *work-count* 0 *work-leaves* 0)
  (work-stream-reset)
  (work-thread-start)
  (us-check (= *work-thread* 0) 301)
  (let ((i 0))
    (declare (type (unsigned-byte 64) i))
    (loop while (< i 64) do
      (work-push i (+ i 3))
      (setq i (+ i 1))))
  (work-sync)
  (us-check (= *work-hash* (us-ref-hash 64)) 302)
  (us-check (= *work-count* 64) 303)
  (us-check (= *work-submitted* 64) 304)
  (us-check (= *work-completed* 64) 305)
  (us-check (= *work-syncs* 0) 306)
  (us-check (= *work-leaves* 4) 307)

  ;; 4. 1-core host -> concplan selects inline (0 worker overhead)
  (sched-conc-set-deterministic 0)
  (setf (ccrt-nclusters *sched-conc-table*) 1
        (ccrt-total-cores *sched-conc-table*) 1)
  (sched-conc-set-cluster 0 0 1 3200 1 0)
  (setq *work-hash* 0 *work-count* 0)
  (work-stream-reset)
  (work-thread-start)
  (us-check (= *work-thread* 0) 401)
  (let ((i 0))
    (declare (type (unsigned-byte 64) i))
    (loop while (< i 64) do
      (work-push i (+ i 3))
      (setq i (+ i 1))))
  (work-sync)
  (us-check (= *work-hash* (us-ref-hash 64)) 402)
  (us-check (= *work-count* 64) 403)

  ;; 5. Real-thread OS-CALL (holding sched_lock) with lock-check & lock-prof enabled (Issue #5135):
  ;;    park worker and ensure test 2d's guest threads (0..3) exited before toggling lock-check/prof.
  (sched-lock-enter +sched-lc-loop+)
  (us-wait-hosts-clear 0 4)
  (setq *sched-stop* sched-stop-exit)
  (sched-lock-broadcast)
  (loop while (= (aref *unit-parked* 0) 0) do
    (sched-lock-wait thread-max 1000 +sched-lc-loop+))
  (sched-lock-leave)
  (sched-host-set 1)
  (sched-lock-check-set 1)
  (sched-lock-prof-reset)
  (sched-lock-prof-set 1)

  ;; 5a. Multi-core threaded worker + real guest thread in OS-CALL using WORK-PUSH-LOCKED / WORK-SYNC-LOCKED
  (setf (ccrt-nclusters *sched-conc-table*) 1
        (ccrt-total-cores *sched-conc-table*) 4)
  (sched-conc-set-cluster 0 0 4 4000 15 0)
  (setq *work-hash* 0 *work-count* 0 *work-leaves* 0 *work-chain* 0
        *us-os-mode* 1 *us-os-done* 0 *us-os-bad* 0)
  (work-stream-reset)
  (work-thread-start)
  (us-check (= *work-thread* 1) 501)
  (sched-lock-enter +sched-lc-loop+)
  (setf (aref *thr-state* 10) thread-ready
        (aref *thr-prio* 10) 10
        (aref *thr-mask* 10) #xFF
        (aref *thr-held-core* 10) -1
        (aref *thr-deadline* 10) no-deadline
        (aref *thr-fresh* 10) 0
        (aref *thr-host* 10) 0)
  (sched-spawn-arm)
  (sched-host-spawn)
  (us-wait-hosts-clear 10 1)
  (sched-lock-leave)
  (us-check (= *us-os-done* 1) 502)
  (us-check (= *us-os-bad* 0) 503)
  (us-check (= *work-hash* (us-ref-hash 16)) 504)
  (us-check (= *work-count* 16) 505)

  ;; 5b. Two concurrent guest threads in OS-CALL pushing & syncing via WORK-PUSH-LOCKED / WORK-SYNC-LOCKED
  (setq *work-hash* 0 *work-count* 0 *work-leaves* 0 *work-chain* 0
        *us-os-mode* 2 *us-os-done* 0 *us-os-bad* 0)
  (work-stream-reset)
  (sched-lock-enter +sched-lc-loop+)
  (dotimes (k 2)
    (let ((s (+ 11 k)))
      (declare (type (unsigned-byte 32) s))
      (setf (aref *thr-state* s) thread-ready
            (aref *thr-prio* s) 10
            (aref *thr-mask* s) #xFF
            (aref *thr-held-core* s) -1
            (aref *thr-deadline* s) no-deadline
            (aref *thr-fresh* s) 0
            (aref *thr-host* s) 0)))
  (sched-spawn-arm)
  (sched-host-spawn)
  (us-wait-hosts-clear 11 2)
  (sched-lock-leave)
  (us-check (= *us-os-done* 2) 506)
  (us-check (= *us-os-bad* 0) 507)
  (us-check (= *work-count* 96) 508)
  (us-check (= *work-taking* 0) 509)
  (us-check (= *work-in-flight* 0) 510)

  ;; 5c. Deterministic world-stop vs :LEAVES / leaf-chain repros (6 turns):
  ;;     turn 0: unlocked sync during world-stop (control)
  ;;     turn 1: locked sync entering os-call during active world-stop (Finding 3a)
  ;;     turn 2: unlocked sync + leaf push/sync during world-stop (Findings 1 & 2)
  ;;     turn 3: locked sync + leaf push/sync entering os-call during world-stop (Findings 1, 2, 3a)
  ;;     turn 4: locked sync where world-stop starts mid-leaf before push(15,1)+sync+2nd leaf (Findings 1, 2, 3b)
  ;;     turn 5: :LEAVES owner sleeping in WORK-SYNC on active-w woken by sched-stop-world broadcast (v2 #1)
  (dotimes (turn 6)
    (setq *work-hash* 0 *work-count* 0 *work-leaves* 0
          *work-chain* (cond ((< turn 2) 0) ((< turn 4) 1) ((= turn 4) 3) (t 4))
          *us-os-mode* (cond ((>= turn 4) 7) ((= (logand turn 1) 0) 6) (t 5))
          *us-ready* 0 *us-alone* 0 *us-seen* 0 *us-back* 0 *us-w-done* 0 *us-os-bad* 0)
    (work-stream-reset)
    (sched-lock-enter +sched-lc-loop+)
    (dotimes (k 2)
      (let ((s (+ 14 k)))
        (declare (type (unsigned-byte 32) s))
        (setf (aref *thr-state* s) thread-ready
              (aref *thr-prio* s) 10
              (aref *thr-mask* s) #xFF
              (aref *thr-held-core* s) -1
              (aref *thr-deadline* s) no-deadline
              (aref *thr-fresh* s) 0
              (aref *thr-host* s) 0)))
    (sched-spawn-arm)
    (sched-host-spawn)
    (let ((t0 (host-sched-usec)))
      (declare (type (unsigned-byte 64) t0))
      (loop
        (when (and (= (aref *thr-host* 14) 0) (= (aref *thr-host* 15) 0)) (return))
        (when (> (- (host-sched-usec) t0) 3000000)
          (us-fail (+ 530 turn))
          (setq *us-ready* (aref core::*unsourced-end* core::*unsourced-at*)))
        (sched-lock-wait thread-max 500 +sched-lc-loop+)))
    (sched-lock-leave)
    (us-check (= *us-seen* 0) (+ 540 turn))
    (us-check (= *us-os-bad* 0) (+ 550 turn))
    (us-check (= *work-leaves* (if (>= turn 4) 2 1)) (+ 560 turn))
    (us-check (= *work-taking* 0) (+ 570 turn))
    (us-check (= *work-in-flight* 0) (+ 580 turn)))

  ;; 5d. Locked-caller WORK-PUSH-LOCKED / WORK-SYNC-LOCKED + chained :LEAVES vs concurrent sched-stop-world stress
  ;;     (direct real-thread TSan stress for world-stop safety in NAME-ENQUEUE / NAME-WAIT / NAME-DRAIN-INLINE)
  (setq *work-hash* 0 *work-count* 0 *work-leaves* 0 *work-chain* 0 *work-worldbad* 0
        *us-in-leaf* 0 *us-ws-rounds* 0 *us-os-mode* 4 *us-os-done* 0 *us-os-bad* 0)
  (work-stream-reset)
  (sched-lock-enter +sched-lc-loop+)
  (dotimes (k 2)
    (let ((s (+ 14 k)))
      (declare (type (unsigned-byte 32) s))
      (setf (aref *thr-state* s) thread-ready
            (aref *thr-prio* s) 10
            (aref *thr-mask* s) #xFF
            (aref *thr-held-core* s) -1
            (aref *thr-deadline* s) no-deadline
            (aref *thr-fresh* s) 0
            (aref *thr-host* s) 0)))
  (sched-spawn-arm)
  (sched-host-spawn)
  (us-wait-hosts-clear 14 2)
  (sched-lock-leave)
  (us-check (= *us-os-done* 2) 520)
  (us-check (= *us-os-bad* 0) 521)
  (us-check (= *work-worldbad* 0) 522)
  (us-check (= *us-ws-rounds* 40) 523)
  (us-check (= *work-taking* 0) 524)
  (us-check (= *work-in-flight* 0) 525)
  (us-check (= *work-count* 680) 526)
  (us-check (>= *work-leaves* 80) 527)

  ;; 5e. Two concurrent guest threads in 1-core inline host mode (*work-thread* = 0, *sched-host* = 1) inside
  ;;     OS-CALL contending on *WORK-BUSY* with SCHED-UNIT-LOCKED in BODY
  (setf (ccrt-nclusters *sched-conc-table*) 1
        (ccrt-total-cores *sched-conc-table*) 1)
  (sched-conc-set-cluster 0 0 1 3200 1 0)
  (setq *work-hash* 0 *work-count* 0 *us-cb-hits* 0 *work-overlap* 0 *work-in-body* 0
        *us-os-mode* 3 *us-os-done* 0 *us-os-bad* 0)
  (work-stream-reset)
  (work-thread-start)
  (us-check (= *work-thread* 0) 511)
  (sched-lock-enter +sched-lc-loop+)
  (dotimes (k 2)
    (let ((s (+ 16 k)))
      (declare (type (unsigned-byte 32) s))
      (setf (aref *thr-state* s) thread-ready
            (aref *thr-prio* s) 10
            (aref *thr-mask* s) #xFF
            (aref *thr-held-core* s) -1
            (aref *thr-deadline* s) no-deadline
            (aref *thr-fresh* s) 0
            (aref *thr-host* s) 0)))
  (sched-spawn-arm)
  (sched-host-spawn)
  (us-wait-hosts-clear 16 2)
  (sched-lock-leave)
  (us-check (= *us-os-done* 2) 512)
  (us-check (= *us-os-bad* 0) 513)
  (us-check (= *work-overlap* 0) 514)
  (us-check (= *us-cb-hits* 32) 515)

  ;; Confirm worker is cleanly parked before disabling lock-check/prof and exiting
  (sched-lock-enter +sched-lc-loop+)
  (setq *sched-stop* sched-stop-exit)
  (sched-lock-broadcast)
  (loop while (= (aref *unit-parked* 0) 0) do
    (sched-lock-wait thread-max 1000 +sched-lc-loop+))
  (sched-lock-leave)
  (sched-lock-prof-set 0)
  (sched-lock-check-set 0)
  (sched-host-set 0)

  (host-write-string "lower_unit_stream: PASS")
  (host-newline)
  nil)

#-ctil (main)
