;;;; picasso.lisp - GCN 5.0 / Vega cost model picasso-rdna, AMD Radeon Vega 8 (GFX902 / Picasso APU).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Measured empirically on hardware (AMD Ryzen 5 3550H / Picasso Vega 8 iGPU, PCI 1002:15d8,
;;;; AMDGPU_FAMILY_RV = 142, GC 9.0, 8 CUs, wave64, 4 compute rings, IB align 32/32,
;;;; RT clock 25.000 MHz [40 ns/tick], 2048 MiB CPU-visible VRAM carveout, 6919 MiB GTT,
;;;; Linux 7.3.9) via direct bare-metal GFX9 PM4 compute/KMD probes
;;;; (etaniv71 docs/ryzen5-3550h/results/{igpu_pm4_bench,igpu_kmd_overhead}.txt).
;;;;
;;;; Key GFX902 silicon measurements captured in :props:
;;;;   - Compute-ring cs+wait trap: AMDGPU_HW_IP_COMPUTE NOP cs+wait is 1,938.66 us vs
;;;;     AMDGPU_HW_IP_GFX 82.90 us (23.4x slower!), while a persistent WAIT_REG_MEM -> WRITE_DATA
;;;;     doorbell RTT is only 6.08 us (min 4.26 us). Avoid per-submit compute cs+wait on gfx902.
;;;;   - ACQUIRE_MEM (6-dword GFX9 CP_COHER_CNTL): GL0/GL1_INV 1,832.5 ns, GL2_WB 3,405.6 ns,
;;;;     GL2_WB_INV 4,079.4 ns.
;;;;   - PKT3_DMA_DATA 1 MiB VRAM/GTT: 6.8 GB/s fill, 5.3 GB/s copy.
;;;;   - Wave64 noop dispatch: 666.9 ns/disp pipelined (N=256) vs 4,281.9 ns/disp flushed.
;;;;
;;;; The probes time packets, not opcodes. :rows are GCN's architectural issue rates (a wave64 VALU
;;;; operation takes four cycles, a quarter-rate one sixteen; unverified on this chip), not measurements.

(in-package :isa.rdna)

(defrdnacost picasso-rdna :unit :fadd
  :doc "AMD Radeon Vega 8 (Picasso, GFX902, PCI 1002:15d8, GCN 5.0 APU, 8 CUs, wave64): empirically measured GFX9 PM4 packet, cache invalidation, PKT3_DMA_DATA, wave64 dispatch, and Linux amdgpu KMD submit cost model including the compute-ring cs+wait trap (etaniv71 docs/ryzen5-3550h)"
  :props
  (:pci-id (#x1002 #x15d8)
   :amdgpu-family 142
   :gc-major 9 :gc-minor 0 :fusion t
   :cus 8 :warp 64 :compute-rings 4 :ib-align-bytes 32
   :rt-clock-khz 25000 :vram-carveout-mib 2048 :gtt-mib 6919
   :memory
   (:cpu-clflush-gtt-ns 120.2
    :cpu-clflush-vram-ns 150.3
    :cpu-clflush-uc-ns 120.2
    :igpu-write-flush-gtt-ns 6360.0
    :igpu-write-flush-vram-ns 6245.6
    :igpu-write-flush-uc-ns 6203.1
    :dram-trefi-ns 7800 :dram-trefi-measured-ns 7900)
   :pm4
   (:nop-1dw-ns 208.8
    :cs-partial-flush-ns 817.5
    :acquire-gl0-gl1-ns 1832.5
    :acquire-icache-gl0-gl1-ns 1832.5
    :write-data-1dw-ns 1750.6
    :copy-data-64b-ns 3741.2
    :acquire-gl2-wb-ns 3405.6
    :acquire-gl2-wb-inv-ns 4079.4
    :acquire-all-ns 4080.6
    :dispatch-shadow-gl0-ns 4281.9
    :dispatch-mec-floor-ns 666.9
    :dma-fill-4k-ns 27040 :dma-copy-4k-ns 7680
    :dma-fill-64k-ns 22080 :dma-copy-64k-ns 21280
    :dma-fill-1m-gbps 6.8 :dma-copy-1m-gbps 5.3
    :dma-gtt-fill-1m-gbps 6.8 :dma-gtt-copy-1m-gbps 5.3
    :doorbell-ack-ns 6080)
   :kmd
   (:drm-ioctl-us 4.26
    :info-timestamp-us 11.87
    :cs-ioctl-0bo-us 14.39
    :cs-ioctl-warm-us 17.74
    :gpu-ib-noop-us 23.36
    :warm-cs-wait-rtt-us 1979.94
    :warm-cs-spin-rtt-us 1956.47
    :cold-cs-ioctl-us 17.53
    :cold-cs-wait-rtt-us 933.64
    :gfx-ring-wait-rtt-us 82.90
    :compute-ring-wait-rtt-us 1938.66
    :prefer-gfx-ring t
    :prefer-doorbell-ring t
    :prefer-vm-always-valid t))
  :rows
  ((:s_add_u32 (:x 4.0 1.0 nil nil :iadd))
   (:s_sub_u32 (:x 4.0 1.0 nil nil :iadd))
   (:v_add_u32 (:x 4.0 1.0 nil nil :iadd))
   (:v_sub_u32 (:x 4.0 1.0 nil nil :iadd))
   (:v_fma_f32 (:x 4.0 1.0 nil nil :fadd))
   (:v_mul_lo_u32 (:x 16.0 4.0 nil nil :imul))
   (:v_rcp_f32 (:x 16.0 4.0 nil nil :trans))))
