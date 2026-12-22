;;;; barcelo.lisp - GCN 5.1 / Vega cost model barcelo-rdna, AMD Radeon Vega 8 (GFX90C / Barcelo APU).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Measured empirically on hardware (AMD Ryzen 7 5825U / Barcelo Vega 8 iGPU, PCI 1002:15e7,
;;;; AMDGPU_FAMILY_RV = 142, GC 9.0, 8 CUs, wave64, 4 compute rings, IB align 32/32,
;;;; RT clock 100.000 MHz [10 ns/tick], 4096 MiB CPU-visible VRAM carveout, 60195 MiB GTT,
;;;; Linux 6.18.52) via direct bare-metal GFX9 PM4 compute/KMD probes
;;;; (etaniv71 docs/ryzen7-5825u/results/{igpu_pm4_bench,igpu_kmd_overhead}.txt).
;;;;
;;;; Key GFX90C silicon measurements captured in :props:
;;;;   - Compute vs GFX ring NOP cs+wait are equal (36.11 us vs 36.74 us; no Picasso compute trap).
;;;;   - Warm compute submit+wait RTT: 35.27 us (spin: 18.65 us); cold (2 ms idle): 311.28 us.
;;;;   - ACQUIRE_MEM (6-dword GFX9 CP_COHER_CNTL): GL0/GL1_INV 167.3 ns, GL2_WB 340.8 ns,
;;;;     GL2_WB_INV 400.8 ns.
;;;;   - PKT3_DMA_DATA 1 MiB VRAM: 45.4 GB/s fill, 19.8 GB/s copy (GTT: 38.3 / 13.0 GB/s).
;;;;   - Wave64 noop dispatch: 65.9 ns/disp pipelined (N=256) vs 440.8 ns/disp flushed.
;;;;   - WAIT_REG_MEM -> WRITE_DATA doorbell RTT: p50 33.94 us (min 32.41 us).
;;;;
;;;; The probes time packets, not opcodes. :rows are GCN's architectural issue rates (a wave64 VALU
;;;; operation takes four cycles, a quarter-rate one sixteen; unverified on this chip), not measurements.

(in-package :isa.rdna)

(defrdnacost barcelo-rdna :unit :fadd
  :doc "AMD Radeon Vega 8 (Barcelo, GFX90C, PCI 1002:15e7, GCN 5.1 APU, 8 CUs, wave64): empirically measured GFX9 PM4 packet, cache invalidation, PKT3_DMA_DATA, wave64 dispatch, and Linux amdgpu KMD submit cost model (etaniv71 docs/ryzen7-5825u)"
  :props
  (:pci-id (#x1002 #x15e7)
   :amdgpu-family 142
   :gc-major 9 :gc-minor 0 :fusion t
   :cus 8 :warp 64 :compute-rings 4 :ib-align-bytes 32
   :rt-clock-khz 100000 :vram-carveout-mib 4096 :gtt-mib 60195
   :memory
   (:cpu-clflush-gtt-ns 110.2
    :cpu-clflush-vram-ns 140.3
    :cpu-clflush-uc-ns 120.2
    :igpu-write-flush-gtt-ns 3330.5
    :igpu-write-flush-vram-ns 2840.9
    :igpu-write-flush-uc-ns 2389.7
    :dram-trefi-ns 7800 :dram-trefi-measured-ns 7780)
   :pm4
   (:nop-1dw-ns 60.0
    :cs-partial-flush-ns 58.8
    :acquire-gl0-gl1-ns 167.3
    :acquire-icache-gl0-gl1-ns 166.7
    :write-data-1dw-ns 149.5
    :copy-data-64b-ns 425.2
    :acquire-gl2-wb-ns 340.8
    :acquire-gl2-wb-inv-ns 400.8
    :acquire-all-ns 400.9
    :dispatch-shadow-gl0-ns 440.8
    :dispatch-mec-floor-ns 65.9
    :dma-fill-4k-ns 1800 :dma-copy-4k-ns 1040
    :dma-fill-64k-ns 2560 :dma-copy-64k-ns 4040
    :dma-fill-1m-gbps 45.4 :dma-copy-1m-gbps 19.8
    :dma-gtt-fill-1m-gbps 38.3 :dma-gtt-copy-1m-gbps 13.0
    :doorbell-ack-ns 33940)
   :kmd
   (:drm-ioctl-us 4.19
    :info-timestamp-us 5.66
    :cs-ioctl-0bo-us 16.62
    :cs-ioctl-warm-us 9.22
    :gpu-ib-noop-us 0.80
    :warm-cs-wait-rtt-us 35.27
    :warm-cs-spin-rtt-us 18.65
    :cold-cs-ioctl-us 18.23
    :cold-cs-wait-rtt-us 311.28
    :gfx-ring-wait-rtt-us 36.74
    :compute-ring-wait-rtt-us 36.11
    :prefer-vm-always-valid t))
  :rows
  ((:s_add_u32 (:x 4.0 1.0 nil nil :iadd))
   (:s_sub_u32 (:x 4.0 1.0 nil nil :iadd))
   (:v_add_u32 (:x 4.0 1.0 nil nil :iadd))
   (:v_sub_u32 (:x 4.0 1.0 nil nil :iadd))
   (:v_fma_f32 (:x 4.0 1.0 nil nil :fadd))
   (:v_mul_lo_u32 (:x 16.0 4.0 nil nil :imul))
   (:v_rcp_f32 (:x 16.0 4.0 nil nil :trans))))
