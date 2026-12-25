;;;; unitstream.lisp - :STREAM units (DEFUNIT :body ...), CORE:CONCPLAN integration, and LV2 Cell PPE topology.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies:
;;;;   1. :STREAM DEFUNIT declaration, metadata accessors, and UNIT-CONC-TASKS / UNIT-CONC-SYNCS derivation.
;;;;   2. LV2 (Cell PPE 2-SMT, ppc64) hostisa profile registration via HOSTISA-REGISTER-CONC-HOST and
;;;;      CONCPLAN-SOLVE / CONCPLAN-VERIFY across desktop, LV2 2-SMT, 1-core, DOS, and --deterministic hosts.
;;;;   3. DEFINE-UNIT-STREAM + DEFINE-UNIT-RUNS execution with mocked host threads: in-order batching,
;;;;      ring wrap-around, :LEAVES delivery at syncpoint, UNITS-REST drain, and deterministic / 1-core /
;;;;      non-host inline fallback via SCHED-CONC-UNIT-WANT-THREAD-P.

(in-package :core)

(defun us-assert (cond msg &rest args)
  (unless cond
    (error "unitstream test failed: ~?" msg args)))

(defparameter *gfx-hash* 0)
(defparameter *gfx-count* 0)
(defparameter *gfx-irqs* 0)
(defparameter *gfx-self-syncs* 0)
(defparameter *trace* nil)
(defparameter *aud-sum* 0)
(defparameter *self* sched:thread-max)

(defunit gfx-stream
  :body gfx-item :items 16 :batch 4 :arity 2
  :role :compute :work-ns 120000 :switches 1
  :reads (vram) :writes (fb) :pass-op :gfx-raster
  :syncs ((vram-read :wait-ns 15000 :late-weight 3))
  :leaves ((gfx-irq :once () (progn (incf *gfx-irqs*) (push :irq *trace*)))))

(defunit aud-stream
  :body aud-item :items 8 :batch 4 :arity 1
  :role :io-wait :work-ns 60000 :switches 1
  :writes (pcm)
  :syncs ((frame-mix :wait-ns 8000 :late-weight 2)))

(sched:define-unit-stream gfx-stream)
(sched:define-unit-stream aud-stream)

(defun gfx-item (a0 a1)
  (declare (type (unsigned-byte 64) a0 a1))
  (cond
    ((= a1 #xDEAD)
     ;; Re-entrant self-sync from worker thread must be a safe no-op (no self-deadlock)
     (gfx-stream-sync)
     (units-rest)
     (incf *gfx-self-syncs*))
    ((= a1 #xBAD1)
     ;; Re-entrant self-push from worker thread must report an error and stop instead of deadlocking
     (gfx-stream-push 99 0))
    (t
     (setq *gfx-hash* (wrap 64 (+ (* *gfx-hash* 131) (logxor a0 (* a1 17)) 1))
           *gfx-count* (+ *gfx-count* 1))
     (when (= (logand a0 7) 7) (gfx-irq))))
  nil)

(defun aud-item (a0)
  (declare (type (unsigned-byte 64) a0))
  (setq *aud-sum* (wrap 64 (+ *aud-sum* a0)))
  nil)

(sched:define-unit-runs)

;; ---- 1. Unit metadata & concplan task/sync derivation ----
(us-assert (eq (unit-kind 'gfx-stream) :stream) "gfx-stream kind")
(us-assert (eq (unit-kind 'aud-stream) :stream) "aud-stream kind")
(us-assert (equal (units-stream) '(gfx-stream aud-stream)) "units-stream order")
(us-assert (equal (units-scheduled) '(gfx-stream aud-stream)) "units-scheduled order")
(us-assert (= (unit-role-code 'gfx-stream) +cc-role-compute+) "gfx-stream role code")
(us-assert (= (unit-role-code 'aud-stream) +cc-role-io-wait+) "aud-stream role code")
(us-assert (eq (unit-get 'gfx-stream :pass-op) :gfx-raster) "gfx-stream pass-op")
(us-assert (= (sched:os-unit-role 0) +cc-role-compute+) "os-unit-role 0")
(us-assert (= (sched:os-unit-role 1) +cc-role-io-wait+) "os-unit-role 1")
(us-assert (= (sched:sched-conc-unit-wait-kind 0) 16) "unit 0 wait kind must be disjoint from guest 1..15")
(us-assert (= (sched:sched-conc-unit-wait-kind 1) 17) "unit 1 wait kind must be disjoint from unit 0")
(us-assert (>= (sched:sched-conc-lock-slot 0) 32) "lock slots must start at +sched-conc-kinds-max+ (32)")

;; ---- 2. Hostisa LV2 Cell PPE 1c x 2-SMT + concplan-verify across hosts ----
(let ((desktop-clusters '((0 :cores 4 :smt 2 :clock-mhz 4000 :l3-kib 16384 :capacity 1024)))
      (two-core-clusters '((0 :cores 2 :smt 1 :clock-mhz 3200 :l3-kib 4096 :capacity 1024)))
      (one-core-clusters '((0 :cores 1 :smt 1 :clock-mhz 3200 :l3-kib 512 :capacity 1024))))
  (isel::hostisa-register-conc-host :us-desktop 'isel::unix
                                    :host-cpu 'isel::x86-64 :clusters desktop-clusters :affinity t)
  (isel::hostisa-register-conc-host :us-2core 'isel::unix
                                    :host-cpu 'isel::x86-64 :clusters two-core-clusters :affinity t)
  (isel::hostisa-register-conc-host :us-1core 'isel::unix
                                    :host-cpu 'isel::x86-64 :clusters one-core-clusters :affinity nil)
  (isel::hostisa-register-conc-host :us-dos 'isel::dos
                                    :host-cpu 'isel::x86-64 :clusters one-core-clusters :affinity nil)
  ;; LV2 inherits its fixed Cell PPE 1c x 2-SMT cluster and :affinity nil from src/hostisa/platform/lv2.lisp
  (isel::hostisa-register-conc-host :us-lv2 'isel::lv2 :host-cpu 'isel::ppc64))

(let* ((lv2h (concplan-host :us-lv2))
       (lv2cl (cdr (first (getf lv2h :clusters)))))
  (us-assert (= (getf lv2h :total-cores) 1) "lv2 exposes 1 physical PPE core (CTIL_ONE_THREAD)")
  (us-assert (= (getf lv2cl :smt) 2) "lv2 PPE is 2-way SMT")
  (us-assert (= (getf lv2cl :l3-kib) 0) "lv2 PPE has no L3 cache")
  (us-assert (null (getf lv2h :affinity)) "lv2 should have affinity=nil")
  (us-assert (= (getf lv2h :handoff-ns) 18000) "lv2 handoff-ns=18000")
  (us-assert (= (getf lv2h :kernel-wait-ns) 6000) "lv2 kernel-wait-ns=6000")
  (us-assert (= (getf lv2h :fiber-switch-ns) 12) "ppc64 fiber-switch-ns=12"))

(let* ((tasks (unit-conc-tasks))
       (syncs (unit-conc-syncs))
       (p-desk (concplan-solve :us-desktop tasks syncs))
       (p-2c   (concplan-solve :us-2core tasks syncs))
       (p-lv2  (concplan-solve :us-lv2 tasks syncs))
       (p-det  (concplan-solve :us-desktop tasks syncs :deterministic-p t))
       (p-1c   (concplan-solve :us-1core tasks syncs))
       (p-dos  (concplan-solve :us-dos tasks syncs)))
  (us-assert (= (length tasks) 3) "1 main + 2 stream tasks")
  (us-assert (= (length syncs) 2) "2 declared syncpoints")
  (us-assert (eq (car (concplan-verify :us-desktop tasks syncs p-desk)) :ok) "verify desktop")
  (us-assert (eq (car (concplan-verify :us-2core tasks syncs p-2c)) :ok) "verify 2-core")
  (us-assert (eq (car (concplan-verify :us-lv2 tasks syncs p-lv2)) :ok) "verify lv2")
  (us-assert (eq (car (concplan-verify :us-desktop tasks syncs p-det :deterministic-p t)) :ok) "verify det")
  (us-assert (eq (car (concplan-verify :us-1core tasks syncs p-1c)) :ok) "verify 1-core")
  (us-assert (eq (car (concplan-verify :us-dos tasks syncs p-dos)) :ok) "verify dos")
  (us-assert (not (eq (getf p-desk :execution) :fiber)) "desktop should run off-thread")
  (us-assert (and (eq (getf p-2c :execution) :hybrid) (<= (getf p-2c :workers) 2)) "2-core picks hybrid <=2w")
  (us-assert (eq (getf p-lv2 :execution) :fiber) "lv2 1 physical core stays :fiber under CTIL_ONE_THREAD")
  (us-assert (and (eq (getf p-det :execution) :fiber) (eq (getf p-det :lock) :none)) "det forces fiber+none")
  (us-assert (and (eq (getf p-1c :execution) :fiber) (eq (getf p-1c :lock) :none)) "1-core forces fiber+none")
  (us-assert (and (eq (getf p-dos :execution) :fiber) (eq (getf p-dos :lock) :none)) "dos forces fiber+none")
  (format t "concplan: desktop=~S 2core=~S(~Dw) lv2=~S det=~S 1core=~S dos=~S~%"
          (getf p-desk :execution) (getf p-2c :execution) (getf p-2c :workers)
          (getf p-lv2 :execution) (getf p-det :execution) (getf p-1c :execution) (getf p-dos :execution)))

;; ---- 3. Mocked host-thread runtime for :STREAM units ----
(declaim (notinline sched:host-sched-self sched::host-sched-start sched:host-sched-wait))
(defun sched:host-sched-self () *self*)
(defun sched::host-sched-start (who) (declare (ignore who)) 0)

(defun pump-one-batch ()
  (dotimes (u 2)
    (when (sched:os-unit-ready-p u)
      (sched:os-unit-begin u)
      (setq *self* (sched:unit-who u))
      (let ((n (sched:os-unit-run u 0)))
        (setq *self* sched:thread-max)
        (sched:os-unit-end u n))
      (return t))))

(defun sched:host-sched-wait (who usec)
  (declare (ignore usec))
  (unless (pump-one-batch)
    (error "~D waits for nobody" who)))

(defun reference-hash (n)
  (let ((h 0))
    (dotimes (i n h)
      (setq h (wrap 64 (+ (* h 131) (logxor i (* (+ i 3) 17)) 1))))))

(let ((expected (reference-hash 20)))
  ;; (3a) Multi-core host mode -> concplan enables worker threads
  (setq sched:*sched-host* 1)
  (sched:sched-conc-reset)
  (setq *gfx-hash* 0 *gfx-count* 0 *gfx-irqs* 0 *aud-sum* 0)
  (gfx-stream-stream-reset) (aud-stream-stream-reset)
  (gfx-stream-thread-start) (aud-stream-thread-start)
  (us-assert (= *gfx-stream-thread* 1) "multi-core gfx threaded")
  (us-assert (= *aud-stream-thread* 1) "multi-core aud threaded")
  (dotimes (i 20)
    (gfx-stream-push i (+ i 3))
    (aud-stream-push (+ i 1)))
  (gfx-stream-sync)
  (units-rest)
  (us-assert (= *gfx-hash* expected) "threaded gfx hash mismatch")
  (us-assert (= *gfx-count* 20) "threaded gfx count")
  (us-assert (= *gfx-stream-submitted* 20) "threaded gfx submitted")
  (us-assert (= *gfx-stream-completed* 20) "threaded gfx completed")
  (us-assert (= *gfx-stream-syncs* 1) "threaded gfx syncs")
  (us-assert (>= *gfx-irqs* 1) "threaded gfx :leaves delivered")
  (us-assert (= *aud-sum* 210) "threaded aud sum via units-rest")
  (format t "threaded: hash=~X count=~D irqs>=1=~A aud=~D~%" *gfx-hash* *gfx-count* (>= *gfx-irqs* 1) *aud-sum*)

  ;; (3a-2) Fast-worker vs slow-worker :LEAVES order determinism (never drained during push; only at sync)
  (flet ((run-speed (fast-p)
           (setq *gfx-hash* 0 *gfx-count* 0 *gfx-irqs* 0 *trace* nil)
           (gfx-stream-stream-reset)
           (dotimes (i 20)
             (gfx-stream-push i (+ i 3))
             (push (list :push i) *trace*)
             (when fast-p (pump-one-batch)))
           (us-assert (= *gfx-irqs* 0) "leaves must NOT fire during push (fast=~A)" fast-p)
           (gfx-stream-sync)
           (push :sync *trace*)
           (us-assert (= *gfx-irqs* 1) "leaves must fire once at sync (fast=~A)" fast-p)
           (reverse *trace*)))
    (let ((tr-fast (run-speed t))
          (tr-slow (run-speed nil)))
      (us-assert (equal tr-fast tr-slow) "fast vs slow worker guest effect trace must match")
      (format t "leaves-order: fast==slow=~A len=~D~%" (equal tr-fast tr-slow) (length tr-fast))))

  ;; (3a-3) Self-sync from inside :BODY on worker thread is a no-op (zero deadlock),
  ;;        and self-push from inside :BODY reports an error and stops with sched-stop-exception
  (setq *gfx-self-syncs* 0 sched:*sched-stop* sched:sched-stop-running)
  (gfx-stream-push 1 #xDEAD)
  (gfx-stream-sync)
  (us-assert (= *gfx-self-syncs* 1) "self-sync on worker thread must complete without deadlock")
  (us-assert (= sched:*sched-stop* sched:sched-stop-running) "self-sync leaves run healthy")
  (gfx-stream-push 2 #xBAD1)
  (gfx-stream-sync)
  (us-assert (= sched:*sched-stop* sched:sched-stop-exception) "self-push must stop with exception")
  (setq sched:*sched-stop* sched:sched-stop-running)
  (format t "reentrant: self-sync=~D self-push-stopped=T~%" *gfx-self-syncs*)

  ;; (3a-4) Parked worker (*sched-stop* /= sched-stop-running): sync drains queued items inline without deadlock
  (setq *gfx-hash* 0 *gfx-count* 0 *gfx-irqs* 0)
  (gfx-stream-stream-reset)
  (dotimes (i 5) (gfx-stream-push i (+ i 3)))
  (setq sched:*sched-stop* sched:sched-stop-exit)
  (dotimes (i 15) (gfx-stream-push (+ i 5) (+ i 8)))
  (gfx-stream-sync)
  (us-assert (= *gfx-hash* expected) "stopped-worker inline drain hash mismatch")
  (us-assert (= *gfx-count* 20) "stopped-worker inline drain count")
  (setq sched:*sched-stop* sched:sched-stop-running)
  (format t "stopped-drain: hash=~X count=~D~%" *gfx-hash* *gfx-count*)

  ;; (3b) --deterministic with host=1 -> concplan forces inline, AND sched-conc-reset preserves it
  (sched:sched-conc-set-deterministic 1)
  (sched:sched-conc-reset)
  (us-assert (= sched:*sched-conc-deterministic* 1) "sched-conc-reset must preserve deterministic flag")
  (setq *gfx-hash* 0 *gfx-count* 0 *gfx-irqs* 0)
  (gfx-stream-stream-reset)
  (gfx-stream-thread-start)
  (us-assert (= *gfx-stream-thread* 0) "deterministic must stay inline")
  (dotimes (i 20) (gfx-stream-push i (+ i 3)))
  (gfx-stream-sync)
  (us-assert (= *gfx-hash* expected) "deterministic gfx hash mismatch")
  (us-assert (= *gfx-stream-syncs* 0) "deterministic inline does zero sync waits")
  (format t "deterministic: thread=~D hash=~X syncs=~D~%" *gfx-stream-thread* *gfx-hash* *gfx-stream-syncs*)

  ;; (3c) 1-core host -> concplan forces inline (thread=0)
  (sched:sched-conc-set-deterministic 0)
  (sched:sched-conc-reset)
  (setf (ccrt-nclusters sched:*sched-conc-table*) 1
        (ccrt-total-cores sched:*sched-conc-table*) 1)
  (sched:sched-conc-set-cluster 0 0 1 3200 1 0)
  (setq *gfx-hash* 0 *gfx-count* 0 *gfx-irqs* 0)
  (gfx-stream-stream-reset)
  (gfx-stream-thread-start)
  (us-assert (= *gfx-stream-thread* 0) "1-core must stay inline")
  (dotimes (i 20) (gfx-stream-push i (+ i 3)))
  (gfx-stream-sync)
  (us-assert (= *gfx-hash* expected) "1-core gfx hash mismatch")
  (format t "one-core: thread=~D hash=~X~%" *gfx-stream-thread* *gfx-hash*)

  ;; (3d) Non-host mode (host=0) -> inline (thread=0)
  (setq sched:*sched-host* 0)
  (sched:sched-conc-reset)
  (setq *gfx-hash* 0 *gfx-count* 0)
  (gfx-stream-stream-reset)
  (gfx-stream-thread-start)
  (us-assert (= *gfx-stream-thread* 0) "non-host must stay inline")
  (dotimes (i 20) (gfx-stream-push i (+ i 3)))
  (gfx-stream-sync)
  (us-assert (= *gfx-hash* expected) "non-host gfx hash mismatch")
  (format t "non-host: thread=~D hash=~X~%" *gfx-stream-thread* *gfx-hash*))

(format t "core_unitstream: PASS~%")
