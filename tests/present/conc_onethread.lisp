;;;; conc_onethread.lisp - verify CTIL_ONE_THREAD (:platform :lv2) presenter concplan zero-cost inline folding.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(let ((failures 0))
  (labels ((check (label ok &optional detail)
             (unless ok
               (incf failures)
               (format t "FAIL ~A~@[ (~S)~]~%" label detail))))
    (check "lv2-no-host-threads" (null (pconc:pconc-host-threads-p)))
    ;; pconc-mode-flags & pconc-sync-mode constant-fold without calling pconc-init on CTIL_ONE_THREAD hosts
    (let ((m (pconc:pconc-mode-flags 2)))
      (check "lv2-no-rt-init"     (= pconc:*pconc-initialized* 0))
      (check "lv2-mode-no-submit" (logtest m pconc:+present-mode-no-async-submit+) m)
      (check "lv2-mode-no-pso"    (logtest m pconc:+present-mode-no-async-pso+) m))
    (check "lv2-sync-mode-futex" (= (pconc:pconc-sync-mode pconc:+pconc-sync-vk-wait+) +cc-sync-futex+))
    (pconc:pconc-init 0)
    (setf (ccrt-nclusters pconc:*pconc-table*) 1
          (ccrt-total-cores pconc:*pconc-table*) 4
          (ccrt-handoff-ns pconc:*pconc-table*) 2700)
    (pconc:pconc-recompute)
    (check "lv2-submit-0" (= (pconc:pconc-want-submit-thread-p) 0))
    (check "lv2-pso-0"    (= (pconc:pconc-want-pso-thread-p) 0))
    (check "lv2-sw-1"     (= (pconc:pconc-sw-workers) 1))
    (check "lv2-obs-futex" (= (pconc:pconc-observe-wait pconc:+pconc-sync-vk-wait+ 800) +cc-sync-futex+))
    (check "lv2-spin-0"    (= (pconc:pconc-spin-budget pconc:+pconc-sync-vk-wait+) 0))
    (let ((tr (gputrack:make-gputrack)))
      (gputrack:gputrack-init tr 0 (* 1024 1024) 2)
      (gputrack:gputrack-wait-for-fence tr 1)
      (check "lv2-gt-noop" (= (aref pconc:*pconc-sync-waits* pconc:+pconc-sync-gputrack-wait+) 0)))
    (format t "present_conc_onethread failures: ~D~%" failures)))
