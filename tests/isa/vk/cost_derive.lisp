;;;; cost_derive.lisp - model-derived & calibrated Vulkan command/pass-host costs (src/isa/vk/cost.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies:
;;;;   1. VK-COST-HOOK-FROM-MODEL derives command prices from measured DEFVKCOST fits
;;;;      (navi22, ad102, raphael) normalized to dynamic state, and degrades cleanly
;;;;      to nil on unmeasured models (generic-gpu).
;;;;   2. VK-REGISTER-CALIBRATED-PASS-HOST derives physical picosecond passplan hosts
;;;;      from DEFCOSTMODEL + DEFVKCOST + live probes, and PASSPLAN-SOLVE + PASSPLAN-VERIFY
;;;;      automatically pick CPU for tiny workloads and GPU for large workloads, with a
;;;;      strictly lower crossover on unified-memory raphael than discrete navi22.

(in-package :isa.vk)

(setq *print-pretty* nil)

;; 1. Measured DEFVKCOST command hook on navi22, ad102, raphael, and unmeasured generic-gpu
(assert (null (vk-cost-hook-from-model 'isa.spirv::generic-gpu)))
(dolist (m '(isa.spirv::navi22 isa.spirv::ad102 isa.spirv::raphael))
  (let ((*vk-cost-hook* (vk-cost-hook-from-model m)))
    (assert (functionp *vk-cost-hook*))
    (let ((vp (vk-cost "vkCmdSetViewport"))
          (pipe (vk-cost "vkCmdBindPipeline"))
          (beg (vk-cost "vkCmdBeginRendering"))
          (create (vk-cost "vkCreateGraphicsPipelines")))
      (assert (= vp 1))
      (assert (>= pipe 1))
      (assert (>= beg 1))
      ;; Unmeasured vkCreateGraphicsPipelines preserves *vk-cost-classes* fallback
      (assert (= create 100000))
      (format t "hook ~(~A~): viewport=~D pipeline=~D begin-render=~D create=~D~%"
              m vp pipe beg create))))

;; 2. Calibrated passplan hosts: discrete navi22 vs unified-memory raphael vs live probes
(vk-register-calibrated-pass-host :cal-navi22
  :gpu-model 'isa.spirv::navi22 :cpu-model 'isa.x86::znver4 :cpu-mhz 5168 :memory :local)
(vk-register-calibrated-pass-host :cal-raphael
  :gpu-model 'isa.spirv::raphael :cpu-model 'isa.x86::znver4 :cpu-mhz 5168 :memory :shared)
(vk-register-calibrated-pass-host :cal-probe
  :gpu-model 'isa.spirv::generic-gpu :cpu-model 'core::generic-cpu
  :cpu-probe '(:ok t :cycle-fs 200000 :op-fs 200000 :item-fs 2000000)
  :gpu-probe '(:ok t :uma nil :launch-fs 45000000000 :op-fs 150 :copy-mbps 24000))

;; Verify discrete navi22 has explicit PCIe transfers & higher launch than unified-memory raphael
(let* ((h-n22 (core:passplan-host :cal-navi22))
       (h-rap (core:passplan-host :cal-raphael))
       (g-n22 (cdr (assoc :graphics (getf h-n22 :engines))))
       (g-rap (cdr (assoc :graphics (getf h-rap :engines)))))
  (assert (getf h-n22 :transfers))
  (assert (null (getf h-rap :transfers)))
  (assert (eq (getf g-n22 :memory) :device))
  (assert (eq (getf g-rap :memory) :host))
  ;; Measured navi22 submit+wait (~62.4 us) > raphael (~21.6 us)
  (assert (> (getf g-n22 :launch-cost) (getf g-rap :launch-cost)))
  (format t "pass-host navi22: launch-ps=~D xfer=~D | raphael: launch-ps=~D xfer=~D~%"
          (getf g-n22 :launch-cost) (length (getf h-n22 :transfers))
          (getf g-rap :launch-cost) (length (getf h-rap :transfers))))

;; Verify solver picks CPU for tiny draws and GPU for large draws, and verifies cleanly
(flet ((pick (host items bytes)
         (let* ((ops (list (core:gfx->pass-op 'draw :id 1 :targets '(:fb)
                                              :items items :bytes bytes :label "d")))
                (plan (core:passplan-solve host ops))
                (v (core:passplan-verify ops plan)))
           (assert (eq (car v) :ok))
           (getf (first (getf plan :placement)) :engine))))
  (let ((n22-tiny  (pick :cal-navi22  64     4096))
        (n22-mid   (pick :cal-navi22  60000  65536))
        (n22-big   (pick :cal-navi22  500000 65536))
        (rap-tiny  (pick :cal-raphael 64     4096))
        (rap-mid   (pick :cal-raphael 60000  65536))
        (rap-big   (pick :cal-raphael 500000 65536))
        (prb-tiny  (pick :cal-probe   64     4096))
        (prb-big   (pick :cal-probe   500000 65536)))
    (assert (eq n22-tiny :cpu))
    (assert (eq n22-big  :graphics))
    (assert (eq rap-tiny :cpu))
    (assert (eq rap-mid  :graphics))
    (assert (eq rap-big  :graphics))
    (assert (eq prb-tiny :cpu))
    (assert (eq prb-big  :graphics))
    ;; At 60k items + 64 KiB, unified-memory raphael already offloads while discrete navi22 stays on CPU
    (assert (eq n22-mid :cpu))
    (format t "picks navi22=~(~A/~A/~A~) raphael=~(~A/~A/~A~) probe=~(~A/~A~)~%"
            n22-tiny n22-mid n22-big rap-tiny rap-mid rap-big prb-tiny prb-big)))
