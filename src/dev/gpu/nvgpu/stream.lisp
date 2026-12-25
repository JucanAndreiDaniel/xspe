;;;; stream.lisp - live Maxwell/Ampere GPFIFO command-stream bridge into core:stream-exec / core:streamplan.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Declarative nvgpu (GM20B Maxwell & GA10F Ampere) GPFIFO -> core:stream-exec bridge
;;;; via CORE:DEFINE-GPU-STREAM-BRIDGE (src/core/gfx/streambridge.lisp). Connects
;;;; maxwell-run directly to the arch-neutral zero-allocation command-stream resolver.
;;;;
;;;; Queue mapping:
;;;;   Queue 0 (+MX-Q-3D+)   3D & Compute graphics pipeline (draws, clears, QMD launches, signals)
;;;;   Queue 1 (+MX-Q-SYNC+) GPFIFO puller syncpoint & semaphore wait queue
;;;;   Queue 2 (+MX-Q-DMA+)  Copy Engine DMA / I2M / 2D blit async transfer queue
;;;;
;;;; Syncpoint ID mapping (0..63, disjoint namespaces):
;;;;   0..31    host1x syncpoint IDs (mod 32)
;;;;   32..63   GPU VA memory semaphores (hashed into 32..63 so they never collide with host1x)
;;;;
;;;; Memory space mapping (via GMMU PTE kind):
;;;;   0        Pitch-linear staging / host-visible memory (+GMMU-KIND-PITCH+)
;;;;   1        Block-linear tiled GPU VRAM surface (/= +GMMU-KIND-PITCH+)

(in-package :dev.gpu.nvgpu)

(define-gpu-stream-bridge mx-stream
  :ctx mx-stream-ctx
  :conc mxs-
  :define-ctx t
  :queues ((+mx-q-3d+   0 "3D & Compute graphics queue.")
           (+mx-q-sync+ 1 "GPFIFO puller syncpoint & semaphore wait queue.")
           (+mx-q-dma+  2 "Copy Engine DMA / I2M / 2D blit async transfer queue."))
  :global *mx-stream*
  :q-3d +mx-q-3d+
  :q-dma +mx-q-dma+
  :mem-of ((gva)
           "Return 0 for pitch-linear staging memory (+GMMU-KIND-PITCH+), 1 for tiled/block-linear VRAM."
           (if (and (/= gva 0) (/= (gmmu-kind gva) +gmmu-kind-pitch+)) 1 0))
  :sync-ids
  ((mx-stream-sync-id-sp ((sp-id u32))
     "Map a host1x syncpoint ID into syncpoint slot 0..31."
     (logand sp-id 31))
   (mx-stream-sync-id-gva ((gva u64))
     "Map a GPU VA memory semaphore into syncpoint slot 32..63 (disjoint from host1x 0..31)."
     (logior 32 (wrap 32 (logand (logxor (ash gva -4) (ash gva -12)) 31)))))
  :ops
  ((:clear
     :args ((w u32) (h u32) (wmask u64))
     :bpp 4
     :wmask wmask
     :track-rt-mask t
     :doc "Record a 3D CLEAR_SURFACE operation on queue 0.")
   (:draw
     :args ((vcount u32) (rmask u64) (wmask u64))
     :rmask rmask
     :wmask wmask
     :track-rt-mask t
     :doc "Record a 3D draw on queue 0 with texture/VB read mask and RT write mask.")
   (:compute
     :args ((grid-items u64) (rmask u64) (wmask u64))
     :doc "Record a Compute QMD launch on queue 0.")
   (:dma
     :args ((src u64) (dst u64) (bytes u64) (swizzled u32))
     :swizzled-var swizzled
     :dst-mem-when-swizzled t
     :doc "Record a Copy Engine DMA copy (pitch or block-linear detile/swizzle) on async DMA queue 2.")
   (:i2m
     :args ((dst u64) (bytes u64) (is-blocklinear u32))
     :doc "Record an Inline-to-Memory (I2M) host->GPU texture/buffer upload on async DMA queue 2.")
   (:blit
     :kind :alias
     :args ((src u64) (dst u64) (bytes u64))
     :target (mx-stream-note-dma src dst bytes 1)
     :doc "Record a 2D engine blit on async DMA queue 2.")
   (:signal
     :args ((queue u32) (sid u32) (val u32))
     :sync-id sid
     :doc "Record a monotonic host1x syncpoint increment or memory semaphore release on QUEUE.")
   (:wait
     :args ((queue u32) (sid u32) (val u32))
     :sync-id sid
     :read-mask :rt-mask
     :doc "Record a monotonic host1x syncpoint wait or memory semaphore acquire on QUEUE.")))
