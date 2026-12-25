;;;; stream.lisp - live RSX FIFO command-stream bridge into core:stream-exec / core:streamplan.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Declarative RSX FIFO -> core:stream-exec bridge via CORE:DEFINE-GPU-STREAM-BRIDGE
;;;; (src/core/gfx/streambridge.lisp). Maps NV4097 3D draws/clears/backend-syncs,
;;;; NV406E channel semaphores, NV0039/NV3089/NV308A DMA & texture uploads, and
;;;; NV4097_WAIT_FOR_IDLE barriers into zero-allocation Data-Oriented batches.
;;;;
;;;; Queue mapping:
;;;;   Queue 0 (+RSX-Q-3D+)   NV4097 3D pipeline (clears, draws, backend semaphore releases)
;;;;   Queue 1 (+RSX-Q-SYNC+) NV406E channel host/sync queue (semaphore acquire & release)
;;;;   Queue 2 (+RSX-Q-DMA+)  NV0039 / NV3089 / NV308A async DMA & texture transcode/upload engine
;;;;
;;;; Memory space mapping:
;;;;   0  Main memory (XDR / host-visible, address < RSX-LOCAL-BASE)
;;;;   1  Local memory (GDDR3 / device VRAM, address >= RSX-LOCAL-BASE)

(in-package :isa.rsx)

(define-gpu-stream-bridge rsx-stream
  :ctx rsx-stream-ctx
  :conc rss-
  :handle (rsx rsx (rsx-stream rsx))
  :q-3d +rsx-q-3d+
  :q-dma +rsx-q-dma+
  :mem-of ((addr)
           "Return 1 for RSX local VRAM (>= local-base), 0 for XDR main memory."
           (if (and (/= addr 0) (>= addr (rsx-local-base rsx))) 1 0))
  :sync-ids
  ((rsx-stream-sync-id ((addr u32))
     "Map an RSX semaphore/label address into a monotonic syncpoint ID in 0..63."
     (let ((lbase (rsx-label-base rsx)))
       (declare (type u32 lbase))
       (if (and (/= lbase 0) (>= addr lbase) (< addr (+ lbase #x1000)))
           (logand (ash (- addr lbase) -4) 63)
           (logand (logxor (ash addr -4) (ash addr -12)) 63)))))
  :gfx-of (rsx-gfx rsx)
  :color-targets 4
  :ops
  ((:clear
     :args ((w u32) (h u32) (bpp u32))
     :bpp (if (> bpp 0) bpp 1)
     :wmask (rsx-stream-rt-write-mask rsx)
     :doc "Record an NV4097_CLEAR_SURFACE operation on the 3D queue.")
   (:draw
     :args ((vcount u32))
     :rmask (rsx-stream-draw-read-mask rsx)
     :wmask (rsx-stream-rt-write-mask rsx)
     :doc "Record an NV4097 3D draw on the 3D queue with texture/VB read masks and RT write masks.")
   (:xfer
     :kind :dma
     :args ((src u32) (dst u32) (bytes u64))
     :doc "Record an NV0039 memory-to-memory DMA transfer on the async DMA queue.")
   (:blit
     :kind :blit2d
     :args ((src u32) (dst u32) (w u32) (h u32) (bpp u32) (swizzled u32))
     :doc "Record an NV3089/NV308A 2D image blit or Morton-swizzled texture upload on the async DMA queue.")
   (:signal
     :args ((queue u32) (addr u32) (val u32))
     :sync-id (rsx-stream-sync-id rsx addr)
     :doc "Record a monotonic RSX semaphore release on QUEUE.")
   (:wait
     :args ((queue u32) (addr u32) (val u32))
     :sync-id (rsx-stream-sync-id rsx addr)
     :read-mask (rsx-stream-rt-write-mask rsx)
     :doc "Record a monotonic RSX semaphore acquire on QUEUE, guarding active render-target reads.")
   (:idle
     :args ()
     :doc "Record an NV4097_WAIT_FOR_IDLE wide-system pipeline stall barrier.")))
