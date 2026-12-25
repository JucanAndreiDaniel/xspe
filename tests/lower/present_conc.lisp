;;;; present_conc.lisp - Lowered C99 test for GPU presenter core:concplan bridge
;;;; (src/present/conc.lisp + src/core/gfx/gputrack.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(defparameter *gt-test* (gputrack:make-gputrack))
(declaim (type gputrack:gputrack *gt-test*))

(defun check-u32 (label got expect)
  (declare (type string label) (type u32 got expect))
  (when (/= got expect)
    (host-write-string "FAIL ")
    (host-write-string label)
    (host-write-string ": got ")
    (host-write-udec got)
    (host-write-string " expect ")
    (host-write-udec expect)
    (host-newline)
    (return-from check-u32 1))
  0)

(define-entry main "main" ()
  (let ((fails 0))
    (declare (type u32 fails))

    ;; 1. Desktop 4-core policy on :platform :unix WITHOUT :threads-host (GC/PS1/PS2/GBA on PC)
    (setq fails (+ fails (check-u32 "no-guest-th" (if (build-has :threads-host) 1 0) 0)))
    (setq fails (+ fails (check-u32 "host-th" (if (pconc:pconc-host-threads-p) 1 0) 1)))
    (pconc:pconc-init 0)
    (setf (ccrt-nclusters pconc:*pconc-table*) 1
          (ccrt-total-cores pconc:*pconc-table*) 4
          (ccrt-handoff-ns pconc:*pconc-table*) 2700
          (ccrt-handoff-p99-ns pconc:*pconc-table*) 6500
          (ccrt-kernel-wait-ns pconc:*pconc-table*) 1400
          (ccrt-spin-turn-ns pconc:*pconc-table*) 12
          (ccrt-oversub-penalty-ns pconc:*pconc-table*) 15000)
    (pconc:pconc-recompute)
    (setq fails (+ fails (check-u32 "desk-submit" (pconc:pconc-want-submit-thread-p) 1)))
    (setq fails (+ fails (check-u32 "desk-pso" (pconc:pconc-want-pso-thread-p) 1)))
    (setq fails (+ fails (check-u32 "desk-sw-gt1" (if (> (pconc:pconc-sw-workers) 1) 1 0) 1)))

    ;; 2. Deterministic mode forces bits 64 & 128 and sw-workers = 1
    (let ((m (pconc:pconc-mode-flags (logior 2 pconc:+present-mode-deterministic+))))
      (declare (type u32 m))
      (setq fails (+ fails (check-u32 "det-no-submit" (if (logtest m pconc:+present-mode-no-async-submit+) 1 0) 1)))
      (setq fails (+ fails (check-u32 "det-no-pso" (if (logtest m pconc:+present-mode-no-async-pso+) 1 0) 1)))
      (setq fails (+ fails (check-u32 "det-sw-1" (pconc:pconc-sw-workers) 1))))

    ;; 3. Adaptive wait EWMA & bounded spin budget
    (pconc:pconc-init 0)
    (setf (ccrt-total-cores pconc:*pconc-table*) 8
          (ccrt-handoff-ns pconc:*pconc-table*) 3000
          (ccrt-handoff-p99-ns pconc:*pconc-table*) 12000
          (ccrt-kernel-wait-ns pconc:*pconc-table*) 2500
          (ccrt-spin-turn-ns pconc:*pconc-table*) 12)
    (dotimes (i 8) (pconc:pconc-observe-wait pconc:+pconc-sync-vk-wait+ 800))
    (let ((b (pconc:pconc-spin-budget pconc:+pconc-sync-vk-wait+)))
      (declare (type u64 b))
      (setq fails (+ fails (check-u32 "short-spin-ok" (if (and (> b 0) (<= b pconc:+pconc-max-spin-ns+)) 1 0) 1))))
    (dotimes (i 12) (pconc:pconc-observe-wait pconc:+pconc-sync-dx12-wait+ 5000000))
    (setq fails (+ fails (check-u32 "long-futex" (pconc:pconc-sync-mode pconc:+pconc-sync-dx12-wait+) +cc-sync-futex+)))
    (setq fails (+ fails (check-u32 "long-spin0" (if (= (pconc:pconc-spin-budget pconc:+pconc-sync-dx12-wait+) 0) 1 0) 1)))

    ;; 4. E-core-before-P-core probe order sorts fastest-first by capacity*clock
    (setf (ccrt-nclusters pconc:*pconc-table*) 0
          (ccrt-total-cores pconc:*pconc-table*) 0)
    (pconc:pconc-add-cluster pconc:*pconc-table* 0 4 1950 384)
    (pconc:pconc-add-cluster pconc:*pconc-table* 1 4 4800 1024)
    (pconc:pconc-recompute)
    (setq fails (+ fails (check-u32 "topo-pcore-0" (aref (ccrt-cl-id pconc:*pconc-table*) 0) 1)))
    (setq fails (+ fails (check-u32 "topo-ecore-1" (aref (ccrt-cl-id pconc:*pconc-table*) 1) 0)))
    (setq fails (+ fails (check-u32 "topo-submit-e" pconc:*pconc-submit-cluster* 0)))
    (setq fails (+ fails (check-u32 "topo-pso-p" pconc:*pconc-pso-cluster* 1)))

    ;; 5. gputrack fence wait automatically observes into pconc
    (gputrack:gputrack-init *gt-test* 0 (* 1024 1024) 2)
    (gputrack:gputrack-wait-for-fence *gt-test* 1)
    (gputrack:gputrack-wait-for-fence *gt-test* 2)
    (setq fails (+ fails (check-u32 "gt-waits" (wrap 32 (aref pconc:*pconc-sync-waits* pconc:+pconc-sync-gputrack-wait+)) 2)))

    (host-write-string "lower_present_conc failures: ")
    (host-write-udec fails)
    (host-newline)
    (if (= fails 0) 0 1)))
