;;;; cost_gfx9.lisp - verify empirical AMD GFX9 (Barcelo gfx90c, Picasso gfx902) and Steam Deck (Van Gogh gfx1033) cost models.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.rdna)

(defun c9-assert (cond fmt &rest args)
  (unless cond (apply #'error fmt args)))

;; Barcelo (gfx90c, Ryzen 7 5825U)
(c9-assert (= (rdna-cost-prop :amdgpu-family 'barcelo-rdna) 142) "barcelo family")
(c9-assert (= (rdna-cost-prop :cus 'barcelo-rdna) 8) "barcelo cus")
(c9-assert (= (rdna-cost-prop :warp 'barcelo-rdna) 64) "barcelo wave64")
(c9-assert (= (rdna-cost-prop :rt-clock-khz 'barcelo-rdna) 100000) "barcelo 100 MHz RT")
(let ((w-cs (rdna-kmd-submit-us 'barcelo-rdna :wait-mode :wait-cs))
      (w-sp (rdna-kmd-submit-us 'barcelo-rdna :wait-mode :spin))
      (w-db (rdna-kmd-submit-us 'barcelo-rdna :wait-mode :doorbell)))
  (c9-assert (< w-sp w-cs) "barcelo spin (~F) < wait-cs (~F)" w-sp w-cs)
  (c9-assert (< w-db w-cs) "barcelo doorbell (~F) < wait-cs (~F)" w-db w-cs)
  (format t "barcelo-rdna: wait-cs=~,2F us spin=~,2F us doorbell=~,2F us dma-fill=~,1F GB/s disp-floor=~,1F ns~%"
          w-cs w-sp w-db (rdna-pm4-ns :dma-fill-1m-gbps 'barcelo-rdna)
          (rdna-pm4-ns :dispatch-mec-floor-ns 'barcelo-rdna)))

;; Picasso (gfx902, Ryzen 5 3550H) — must capture the compute-ring cs+wait trap vs GFX ring & doorbell
(c9-assert (= (rdna-cost-prop :amdgpu-family 'picasso-rdna) 142) "picasso family")
(c9-assert (= (rdna-cost-prop :rt-clock-khz 'picasso-rdna) 25000) "picasso 25 MHz RT")
(let ((p-cs (rdna-kmd-submit-us 'picasso-rdna :wait-mode :wait-cs))
      (p-db (rdna-kmd-submit-us 'picasso-rdna :wait-mode :doorbell))
      (p-gfx (getf (rdna-cost-prop :kmd 'picasso-rdna) :gfx-ring-wait-rtt-us))
      (p-cmp (getf (rdna-cost-prop :kmd 'picasso-rdna) :compute-ring-wait-rtt-us)))
  (c9-assert (> p-cmp (* 20.0 p-gfx)) "picasso compute trap (~F) must be >20x gfx (~F)" p-cmp p-gfx)
  (c9-assert (< p-db 10.0) "picasso doorbell (~F) must be < 10 us" p-db)
  (c9-assert (getf (rdna-cost-prop :kmd 'picasso-rdna) :prefer-gfx-ring) "picasso prefers gfx/doorbell")
  (format t "picasso-rdna: wait-cs=~,2F us compute-nop=~,2F us gfx-nop=~,2F us doorbell=~,2F us dma-fill=~,1F GB/s~%"
          p-cs p-cmp p-gfx p-db (rdna-pm4-ns :dma-fill-1m-gbps 'picasso-rdna)))

;; Van Gogh (gfx1033, Steam Deck)
(c9-assert (= (rdna-cost-prop :amdgpu-family 'vangogh-rdna) 144) "vangogh family")
(c9-assert (= (rdna-cost-prop :cus 'vangogh-rdna) 8) "vangogh cus")
(c9-assert (= (rdna-cost-prop :warp 'vangogh-rdna) 32) "vangogh wave32")
(c9-assert (= (rdna-memory-prop :dram-trefi-ns 'vangogh-rdna) 3900) "vangogh 3.9 us tREFI")
;; an unmeasured term is nil, not the default of another chip
(c9-assert (null (rdna-kmd-submit-us 'vangogh-rdna :wait-mode :doorbell)) "vangogh doorbell is unmeasured")
(c9-assert (null (rdna-ib-amortized-ns 'vangogh-rdna 256 :sync-mode :naive)) "vangogh naive dispatch is unmeasured")
(c9-assert (null (rdna-kmd-submit-us 'barcelo-rdna :nbos 4)) "barcelo BO-list cost is unmeasured")
(format t "vangogh-rdna: write-flush gtt=~,1F ns vram=~,1F ns uc=~,1F ns trefi=~D ns~%"
        (rdna-pm4-ns :write-flush-gtt-ns 'vangogh-rdna)
        (rdna-pm4-ns :write-flush-vram-ns 'vangogh-rdna)
        (rdna-pm4-ns :write-flush-uc-ns 'vangogh-rdna)
        (rdna-memory-prop :dram-trefi-measured-ns 'vangogh-rdna))
(let ((v-cs (rdna-kmd-submit-us 'vangogh-rdna))
      (v-sp (rdna-kmd-submit-us 'vangogh-rdna :wait-mode :spin))
      (v-bo (rdna-kmd-submit-us 'vangogh-rdna :nbos 12)))
  (c9-assert (< v-sp v-cs v-bo) "vangogh spin (~F) < wait-cs (~F) < 12 BOs (~F)" v-sp v-cs v-bo)
  (format t "vangogh-rdna: wait-cs=~,2F us spin=~,2F us 12-bo=~,2F us dma-fill=~,1F GB/s disp-floor=~,1F ns ib256=~,1F ns~%"
          v-cs v-sp v-bo (rdna-pm4-ns :dma-fill-1m-gbps 'vangogh-rdna)
          (rdna-pm4-ns :dispatch-mec-floor-ns 'vangogh-rdna) (rdna-ib-amortized-ns 'vangogh-rdna 256)))

(format t "rdna_cost_gfx9: PASS~%")
