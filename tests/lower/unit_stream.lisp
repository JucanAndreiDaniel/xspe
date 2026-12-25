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

(in-package :sched)

(declaim (type (unsigned-byte 64) *work-hash* *work-count* *work-leaves* *work-self-syncs* *work-chain*
                                  *work-sum* *work-want-n* *work-want-sum* *work-overlap* *work-worldbad*)
         (type (unsigned-byte 32) *work-in-body* *work-guests-done*)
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
               (setq *work-leaves* (+ *work-leaves* 1))
               (when (= *work-chain* 1)
                 (setq *work-chain* 0)
                 (work-push 50 1)
                 (work-sync))))))

(define-unit-stream work)

(defun work-item (a0 a1)
  (declare (type (unsigned-byte 64) a0 a1))
  (cond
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

;; Guest thread hooks for test 2d (4 concurrent guest host threads + world-stop + stop/resume)
(defun os-call-p (slot)
  (declare (type (unsigned-byte 32) slot))
  (and (< slot 4) (>= (aref *work-gi* slot) 600)))

(defun os-call (slot)
  (declare (type (unsigned-byte 32) slot))
  (setf (aref *thr-state* slot) thread-zombie)
  (setq *work-guests-done* (+ *work-guests-done* 1))
  (sched-lock-broadcast)
  0)

(defun os-step (slot max)
  (declare (type (unsigned-byte 32) slot) (type (unsigned-byte 64) max) (ignore max))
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

  ;; Confirm worker is cleanly parked before process exit
  (sched-lock-enter +sched-lc-loop+)
  (setq *sched-stop* sched-stop-exit)
  (sched-lock-broadcast)
  (loop while (= (aref *unit-parked* 0) 0) do
    (sched-lock-wait thread-max 1000 +sched-lc-loop+))
  (sched-lock-leave)

  (host-write-string "lower_unit_stream: PASS")
  (host-newline)
  nil)

#-ctil (main)
