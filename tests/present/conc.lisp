;;;; conc.lisp - verification of GPU presenter core:concplan wiring (src/present/conc.lisp + gputrack.lisp):
;;;;   1. Declarative pconc-solve & pconc-verify across desktop, heterogeneous mobile, 2-core,
;;;;      1-core, LV2 Cell PPE, DOS threadless, and --deterministic hosts
;;;;   2. Runtime pconc-mode-flags bit 64 (no-async-submit) and bit 128 (no-async-pso) decisions
;;;;      under desktop, --deterministic, 1-core, and high-handoff tables
;;;;   3. Adaptive EWMA syncpoint observation (pconc-observe-wait / pconc-spin-budget)
;;;;   4. Automatic gputrack-wait-for-fence -> gputrack-observe-wait -> pconc wiring
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

;; ---- Test host profiles -------------------------------------------------------------------------

(define-conc-host :pconc-desktop
  :clusters ((0 :cores 8 :smt 2 :clock-mhz 4800 :l3-kib 32768 :capacity 1024))
  :affinity t
  :handoff-ns 2700 :handoff-p99-ns 6500
  :kernel-wait-ns 1400 :mux-late-ns 25000 :mux-p99-ns 90000
  :fiber-switch-ns 25 :spin-turn-ns 12 :mwait-turn-ns 0
  :weak-cas-ns 15 :futex-wake-ns 1400 :oversub-penalty-ns 15000)

(define-conc-host :pconc-mobile
  :clusters ((0 :cores 4 :smt 1 :clock-mhz 1950 :l3-kib 2048 :capacity 384)
             (1 :cores 3 :smt 1 :clock-mhz 2600 :l3-kib 4096 :capacity 768)
             (2 :cores 1 :smt 1 :clock-mhz 3100 :l3-kib 8192 :capacity 1024))
  :affinity t
  :handoff-ns 18000 :handoff-p99-ns 120000
  :kernel-wait-ns 3500 :mux-late-ns 80000 :mux-p99-ns 400000
  :fiber-switch-ns 35 :spin-turn-ns 18 :mwait-turn-ns 0
  :weak-cas-ns 20 :futex-wake-ns 9000 :oversub-penalty-ns 50000)

(define-conc-host :pconc-dual
  :clusters ((0 :cores 2 :smt 1 :clock-mhz 3200 :l3-kib 4096 :capacity 1024))
  :affinity t
  :handoff-ns 3200 :handoff-p99-ns 9000
  :kernel-wait-ns 1800 :mux-late-ns 30000 :mux-p99-ns 100000
  :fiber-switch-ns 25 :spin-turn-ns 12 :mwait-turn-ns 0
  :weak-cas-ns 18 :futex-wake-ns 1800 :oversub-penalty-ns 25000)

(define-conc-host :pconc-single
  :clusters ((0 :cores 1 :smt 1 :clock-mhz 2400 :l3-kib 1024 :capacity 512))
  :affinity nil
  :handoff-ns 5000 :handoff-p99-ns 20000
  :kernel-wait-ns 2500 :mux-late-ns 40000 :mux-p99-ns 120000
  :fiber-switch-ns 25 :spin-turn-ns 15 :mwait-turn-ns 0
  :weak-cas-ns 20 :futex-wake-ns 2500 :oversub-penalty-ns 60000)

(define-conc-host :pconc-lv2
  :clusters ((0 :cores 1 :smt 2 :clock-mhz 3200 :l3-kib 0 :capacity 512))
  :affinity nil
  :handoff-ns 1000000000 :handoff-p99-ns 1000000000
  :kernel-wait-ns 0 :mux-late-ns 0 :mux-p99-ns 55000
  :fiber-switch-ns 12 :spin-turn-ns 16 :mwait-turn-ns 0
  :weak-cas-ns 20 :futex-wake-ns 1000000000 :oversub-penalty-ns 1000000000)

(define-conc-host :pconc-dos
  :clusters ((0 :cores 1 :smt 1 :clock-mhz 100 :l3-kib 256 :capacity 256))
  :affinity nil
  :handoff-ns 1000000000 :handoff-p99-ns 1000000000
  :kernel-wait-ns 0 :mux-late-ns 0 :mux-p99-ns 55000
  :fiber-switch-ns 120 :spin-turn-ns 40 :mwait-turn-ns 0
  :weak-cas-ns 25 :futex-wake-ns 1000000000 :oversub-penalty-ns 1000000000)

;; ---- Test suite ---------------------------------------------------------------------------------

(let ((failures 0))
  (labels
    ((check (label ok &optional detail)
       (unless ok
         (incf failures)
         (format t "FAIL ~A~@[ (~S)~]~%" label detail))))

    ;; 1. Compile-time concplan-solve & concplan-verify across all 6 hosts + --deterministic
    (dolist (host '(:pconc-desktop :pconc-mobile :pconc-dual :pconc-single :pconc-lv2 :pconc-dos))
      (let* ((plan (pconc:pconc-solve host))
             (ver  (pconc:pconc-verify host plan))
             (dplan (pconc:pconc-solve host :deterministic-p t))
             (dver  (pconc:pconc-verify host dplan :deterministic-p t)))
        (check (format nil "verify-~(~A~)" host) (equal ver '(:ok)) ver)
        (check (format nil "verify-det-~(~A~)" host) (equal dver '(:ok)) dver)
        (check (format nil "det-fiber-~(~A~)" host)
               (and (eq (getf dplan :execution) :fiber) (= (getf dplan :workers) 1)) dplan)))
    (let ((p-desk (pconc:pconc-solve :pconc-desktop))
          (p-lv2  (pconc:pconc-solve :pconc-lv2))
          (p-dos  (pconc:pconc-solve :pconc-dos))
          (p-mob  (pconc:pconc-solve :pconc-mobile)))
      (check "desk-threaded" (not (eq (getf p-desk :execution) :fiber)) p-desk)
      (check "lv2-fiber"     (and (eq (getf p-lv2 :execution) :fiber) (= (getf p-lv2 :workers) 1)) p-lv2)
      (check "dos-fiber"     (and (eq (getf p-dos :execution) :fiber) (= (getf p-dos :workers) 1)) p-dos)
      ;; Heterogeneous mobile cluster placement: :io-wait submit on efficiency cluster (0), compute on mid cluster (1)
      (let* ((pl (getf p-mob :placements))
             (cl-sub (getf (find pconc:+pconc-task-submit+ pl :key (lambda (x) (getf x :id))) :cluster))
             (cl-pso (getf (find pconc:+pconc-task-pso+ pl :key (lambda (x) (getf x :id))) :cluster)))
        (check "mob-submit-eff" (eql cl-sub 0) pl)
        (check "mob-pso-perf"   (eql cl-pso 1) pl)))
    (format t "concplan-solve-verify: ok~%")

    ;; 2. Runtime pconc-mode-flags & task decisions on :platform :unix WITHOUT :threads-host (explicit 4-core 'kit)
    (check "no-guest-threads-host" (not (build-has :threads-host)))
    (check "unix-host-threads"     (eq (pconc:pconc-host-threads-p) t))
    (pconc:pconc-init 0)
    (check "kit-populated-cores"   (= (ccrt-total-cores pconc:*pconc-table*) 4) (ccrt-total-cores pconc:*pconc-table*))
    (check "kit-populated-handoff" (= (ccrt-handoff-ns pconc:*pconc-table*) 2700) (ccrt-handoff-ns pconc:*pconc-table*))
    (check "desk4-submit-on"       (= (pconc:pconc-want-submit-thread-p) 1))
    (check "desk4-pso-on"          (= (pconc:pconc-want-pso-thread-p) 1))
    (check "desk4-sw-gt1"          (> (pconc:pconc-sw-workers) 1) (pconc:pconc-sw-workers))

    ;; Mode flags against registered 4-core 'kit host: normal clears 64 & 128; deterministic sets 32 | 64 | 128
    (let ((m-norm (pconc:pconc-mode-flags 2))
          (m-det  (pconc:pconc-mode-flags (logior 2 pconc:+present-mode-deterministic+))))
      (check "mode-norm-submit" (not (logtest m-norm pconc:+present-mode-no-async-submit+)) m-norm)
      (check "mode-norm-pso"    (not (logtest m-norm pconc:+present-mode-no-async-pso+)) m-norm)
      (check "mode-det-submit"  (logtest m-det pconc:+present-mode-no-async-submit+) m-det)
      (check "mode-det-pso"     (logtest m-det pconc:+present-mode-no-async-pso+) m-det)
      (check "mode-det-sw-1"    (= (pconc:pconc-sw-workers) 1)))

    ;; 1-core / high-oversubscription collapses submit, PSO, and SW raster to inline
    (pconc:pconc-init 0)
    (setf (ccrt-nclusters pconc:*pconc-table*) 1
          (ccrt-total-cores pconc:*pconc-table*) 1
          (ccrt-handoff-ns pconc:*pconc-table*) 1000000000
          (ccrt-oversub-penalty-ns pconc:*pconc-table*) 1000000000)
    (pconc:pconc-recompute)
    (check "1core-submit-off" (= (pconc:pconc-want-submit-thread-p) 0))
    (check "1core-pso-off"    (= (pconc:pconc-want-pso-thread-p) 0))
    (check "1core-sw-1"       (= (pconc:pconc-sw-workers) 1))

    ;; Runtime topology sorting: E-core probed before P-core + >8 cluster overflow preserves total-cores
    (pconc:pconc-init 0)
    (setf (ccrt-nclusters pconc:*pconc-table*) 0
          (ccrt-total-cores pconc:*pconc-table*) 0)
    (pconc:pconc-add-cluster pconc:*pconc-table* 0 4 1950 384)
    (pconc:pconc-add-cluster pconc:*pconc-table* 1 4 4800 1024)
    (pconc:pconc-recompute)
    (check "topo-pcore-first"  (= (aref (ccrt-cl-id pconc:*pconc-table*) 0) 1))
    (check "topo-ecore-second" (= (aref (ccrt-cl-id pconc:*pconc-table*) 1) 0))
    (check "topo-total-8"      (= (ccrt-total-cores pconc:*pconc-table*) 8))
    (check "topo-submit-ecore" (= pconc:*pconc-submit-cluster* 0))
    (check "topo-pso-pcore"    (= pconc:*pconc-pso-cluster* 1))
    (check "topo-sw-pcore"     (= pconc:*pconc-sw-cluster* 1))
    ;; Overflow past +cc-max-clusters+ (8): 10 clusters x 2 cores = 20 total cores, folded into slot 7
    (setf (ccrt-nclusters pconc:*pconc-table*) 0
          (ccrt-total-cores pconc:*pconc-table*) 0)
    (dotimes (ci 10)
      (pconc:pconc-add-cluster pconc:*pconc-table* ci 2 (+ 1000 (* ci 200)) 1024))
    (check "topo-ovf-ncl"   (= (ccrt-nclusters pconc:*pconc-table*) +cc-max-clusters+))
    (check "topo-ovf-total" (= (ccrt-total-cores pconc:*pconc-table*) 20))
    (check "topo-ovf-last"  (= (aref (ccrt-cl-cores pconc:*pconc-table*) (- +cc-max-clusters+ 1)) 6))
    (format t "runtime-mode-policy: ok~%")

    ;; 3. Adaptive EWMA wait observation & bounded spin budget
    (pconc:pconc-init 0)
    (setf (ccrt-total-cores pconc:*pconc-table*) 8
          (ccrt-handoff-ns pconc:*pconc-table*) 3000
          (ccrt-handoff-p99-ns pconc:*pconc-table*) 12000
          (ccrt-kernel-wait-ns pconc:*pconc-table*) 2500
          (ccrt-spin-turn-ns pconc:*pconc-table*) 12)
    (check "spin-before-samples" (= (pconc:pconc-spin-budget pconc:+pconc-sync-vk-wait+) 0))
    (dotimes (i 8) (pconc:pconc-observe-wait pconc:+pconc-sync-vk-wait+ 800))
    (let ((b-short (pconc:pconc-spin-budget pconc:+pconc-sync-vk-wait+)))
      (check "spin-short-pos" (and (> b-short 0) (<= b-short pconc:+pconc-max-spin-ns+)) b-short))
    (dotimes (i 12) (pconc:pconc-observe-wait pconc:+pconc-sync-dx12-wait+ 5000000))
    (check "long-wait-futex" (= (pconc:pconc-sync-mode pconc:+pconc-sync-dx12-wait+) +cc-sync-futex+))
    (check "long-wait-spin0" (= (pconc:pconc-spin-budget pconc:+pconc-sync-dx12-wait+) 0))
    ;; Hardware timed-wait (mwaitx / Zen): +cc-sync-timed-wait+ must still return positive bounded spin budget
    (setf (ccrt-mwait-turn-ns pconc:*pconc-table*) 40
          (ccrt-mwait-busy-permille pconc:*pconc-table*) 120)
    (dotimes (i 8) (pconc:pconc-observe-wait pconc:+pconc-sync-mtl-wait+ 1200))
    (let ((m-tw (pconc:pconc-sync-mode pconc:+pconc-sync-mtl-wait+))
          (b-tw (pconc:pconc-spin-budget pconc:+pconc-sync-mtl-wait+)))
      (check "mwait-picked"   (= m-tw +cc-sync-timed-wait+) m-tw)
      (check "mwait-spin-pos" (and (> b-tw 0) (<= b-tw pconc:+pconc-max-spin-ns+)) b-tw))
    (setf (ccrt-mwait-turn-ns pconc:*pconc-table*) 0
          (ccrt-mwait-busy-permille pconc:*pconc-table*) 1000)
    (setq pconc:*pconc-deterministic* 1)
    (check "det-spin-0"      (= (pconc:pconc-spin-budget pconc:+pconc-sync-vk-wait+) 0))
    (setq pconc:*pconc-deterministic* 0)
    (format t "adaptive-wait-ewma: ok~%")

    ;; 4. Automatic gputrack -> pconc wait observation hook
    (pconc:pconc-init 0)
    (let ((tr (gputrack:make-gputrack)))
      (gputrack:gputrack-init tr 0 (* 1024 1024) 2)
      (gputrack:gputrack-wait-for-fence tr 1)
      (gputrack:gputrack-wait-for-fence tr 2)
      (check "gputrack-waits-2"
             (= (aref pconc:*pconc-sync-waits* pconc:+pconc-sync-gputrack-wait+) 2)
             (aref pconc:*pconc-sync-waits* pconc:+pconc-sync-gputrack-wait+))
      (check "gputrack-samples-2"
             (= (aref (ccrs-samples pconc:*pconc-state*) pconc:+pconc-sync-gputrack-wait+) 2)
             (aref (ccrs-samples pconc:*pconc-state*) pconc:+pconc-sync-gputrack-wait+)))
    (format t "gputrack-hook: ok~%")

    (format t "present_conc failures: ~D~%" failures)))
