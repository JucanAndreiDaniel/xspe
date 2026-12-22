;;;; vangogh.lisp - RDNA 2 cost model vangogh-rdna, Steam Deck APU (GFX1033 / Van Gogh, PCI 1002:1435).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Measured empirically on hardware (Steam Deck, AMD Custom APU 0932, Van Gogh, PCI 1002:1435,
;;;; AMDGPU_FAMILY_VGH = 144, GC 10.3 / RDNA 2, 8 CUs / 4 WGPs, wave32, 4 compute rings,
;;;; IB align 32/32, RT clock 100.000 MHz [10 ns/tick], 1024 MiB CPU-visible VRAM carveout,
;;;; 8192 MiB GTT, Linux 7.3.9-valve1-1-neptune-73) via etaniv71 docs/steamdeck/README.md.
;;;;
;;;; igpu_pm4_bench and igpu_kmd_overhead have no capture on this chip, so the model holds no warm
;;;; submit, doorbell or dispatch cost, and rdna-kmd-submit-us answers nil for them. :rows are ucas's
;;;; vangogh class prices (cost/amd/rdna2/navi22.lisp has the same source).

(in-package :isa.rdna)

(defrdnacost vangogh-rdna :unit :fadd
  :doc "AMD Van Gogh (Steam Deck, GFX1033, PCI 1002:1435, RDNA 2 APU, 8 CUs / 4 WGPs, wave32): empirically measured PM4 write+flush and DRAM refresh properties (etaniv71 docs/steamdeck) with RDNA 2 opcode costs"
  :props
  (:ucas "vangogh"
   :pci-id (#x1002 #x1435)
   :amdgpu-family 144
   :gc-major 10 :gc-minor 3 :fusion t
   :cus 8 :wgps 4 :warp 32 :compute-rings 4 :ib-align-bytes 32
   :rt-clock-khz 100000 :vram-carveout-mib 1024 :gtt-mib 8192
   :memory
   (:cpu-clflush-gtt-ns 120.0
    :cpu-clflush-vram-ns 190.0
    :cpu-clflush-uc-ns 120.0
    :igpu-write-flush-gtt-ns 530.0
    :igpu-write-flush-vram-ns 498.1
    :igpu-write-flush-uc-ns 706.1
    :dram-trefi-ns 3900 :dram-trefi-measured-ns 3910)
   :pm4
   (:write-flush-gtt-ns 530.0
    :write-flush-vram-ns 498.1
    :write-flush-uc-ns 706.1)
   :kmd
   (:cold-cs-wait-rtt-us 2558.9
    :prefer-vm-always-valid t))
  :rows
  ((:s_add_u32 (:x 3.4 0.93 nil nil :iadd))
   (:s_sub_u32 (:x 3.4 0.93 nil nil :iadd))
   (:v_add_nc_u32 (:x 3.4 0.93 nil nil :iadd))
   (:v_sub_nc_u32 (:x 3.4 0.93 nil nil :iadd))
   (:v_fma_f32 (:x 5.0 1.0 nil nil :fadd))
   (:v_mul_lo_u32 (:x 8.0 3.94 nil nil :imul))
   (:v_rcp_f32 (:x 8.0 4.0 nil nil :trans))))
