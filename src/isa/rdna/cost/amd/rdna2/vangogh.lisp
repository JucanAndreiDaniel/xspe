;;;; vangogh.lisp - RDNA 2 cost model vangogh-rdna, Steam Deck APU (GFX1033 / Van Gogh, PCI 1002:1435).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Measured empirically on hardware (Steam Deck, AMD Custom APU 0932, Van Gogh, PCI 1002:1435,
;;;; AMDGPU_FAMILY_VGH = 144, GC 10.3 / RDNA 2, 8 CUs / 4 WGPs, wave32, 4 compute rings,
;;;; IB align 32/32, RT clock 100.000 MHz [10 ns/tick], 1024 MiB CPU-visible VRAM carveout,
;;;; 8192 MiB GTT, Linux 7.3.9-valve1-1-neptune-73) via etaniv71 docs/steamdeck/README.md.
;;;;
;;;; :pm4 and :kmd come from etaniv71's igpu_pm4_bench and igpu_kmd_overhead on the same Deck
;;;; (2026-12-22, on AC, idle desktop, governor powersave): the median of three runs, which agree within
;;;; 2 percent on each packet.
;;;;   - A NOP submit and wait costs the same on both rings (compute 36.41 us, GFX 35.53 us).
;;;;   - The cold submit (2 ms idle) has two modes: medians of 1,212, 114 and 121 us in the three runs. An
;;;;     earlier first submit took 2,558.9 us.
;;;;   - No doorbell cost: the WAIT_REG_MEM section of igpu_pm4_bench stops this chip's compute ring
;;;;     (illegal opcode, then a GPU reset), so rdna-kmd-submit-us answers nil for :doorbell.
;;;; :rows are ucas's vangogh class prices (cost/amd/rdna2/navi22.lisp has the same source).

(in-package :isa.rdna)

(defrdnacost vangogh-rdna :unit :fadd
  :doc "AMD Van Gogh (Steam Deck, GFX1033, PCI 1002:1435, RDNA 2 APU, 8 CUs / 4 WGPs, wave32): empirically measured PM4 packet, cache invalidation, PKT3_DMA_DATA, wave32 dispatch, Linux amdgpu submit and DRAM refresh costs (etaniv71 probes) with RDNA 2 opcode costs"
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
    :write-flush-uc-ns 706.1
    :nop-1dw-ns 21.6
    :cs-partial-flush-ns 119.8
    :acquire-gl0-gl1-ns 154.8
    :acquire-icache-gl0-gl1-ns 168.1
    :write-data-1dw-ns 215.9
    :copy-data-64b-ns 657.3
    :acquire-gl2-wb-ns 267.0
    :acquire-gl2-wb-inv-ns 277.2
    :acquire-all-ns 277.0
    :dispatch-shadow-gl0-ns 580.3
    :dispatch-mec-floor-ns 183.6
    :dma-fill-4k-ns 3760 :dma-copy-4k-ns 1640
    :dma-fill-64k-ns 4680 :dma-copy-64k-ns 4160
    :dma-fill-1m-gbps 29.8 :dma-copy-1m-gbps 30.4
    :dma-gtt-fill-1m-gbps 29.9 :dma-gtt-copy-1m-gbps 30.4)
   :kmd
   (:drm-ioctl-us 0.92
    :info-timestamp-us 2.81
    :cs-ioctl-0bo-us 7.96
    :cs-bo-chunk-setup-us 2.02
    :cs-per-bo-us 1.07
    :cs-ioctl-warm-us 9.62
    :gpu-ib-noop-us 1.64
    :warm-cs-wait-rtt-us 37.91
    :warm-cs-spin-rtt-us 21.72
    :cold-cs-ioctl-us 22.68
    :cold-cs-wait-rtt-us 121.42
    :gfx-ring-wait-rtt-us 35.53
    :compute-ring-wait-rtt-us 36.41
    :prefer-vm-always-valid t))
  :rows
  ((:s_add_u32 (:x 3.4 0.93 nil nil :iadd))
   (:s_sub_u32 (:x 3.4 0.93 nil nil :iadd))
   (:v_add_nc_u32 (:x 3.4 0.93 nil nil :iadd))
   (:v_sub_nc_u32 (:x 3.4 0.93 nil nil :iadd))
   (:v_fma_f32 (:x 5.0 1.0 nil nil :fadd))
   (:v_mul_lo_u32 (:x 8.0 3.94 nil nil :imul))
   (:v_rcp_f32 (:x 8.0 4.0 nil nil :trans))))
