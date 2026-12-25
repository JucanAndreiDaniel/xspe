;;;; stream.lisp - live RSX FIFO -> core:stream-exec / core:streamplan tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Assembles real RSX FIFO pushbuffers (NV4097 clears/draws/semaphores/wait-for-idle,
;;;; NV406E channel semaphores, NV0039 DMA transfers, GCM flips), executes them through
;;;; RSX-RUN, verifies live syncpoint elision, signal coalescing, bubble hoisting, and
;;;; CPU/GPU/Pair-Split multiplexing telemetry, and checks every resolved batch with
;;;; RSX-STREAM-VERIFY (independent core:streamplan-verify soundness proof).

(in-package :isa.rsx)

(defun rsxt-assert (cond msg &rest args)
  (unless cond
    (error "rsx_stream test failed: ~?" msg args)))

(defun rsxt-swap02 (v)
  "Pre-swap bytes 0 and 2 so NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE writes V."
  (logior (logand v #xFF00FF00) (ash (ldb (byte 8 0) v) 16) (ldb (byte 8 16) v)))

(defun rsxt-build-frame-fifo ()
  "Real RSX pushbuffer with 3D clear + draw, superseded backend signals, cross-queue
   + duplicate channel semaphore acquires, independent 512 KiB XDR->GDDR3 NV0039 DMA
   texture upload, and GCM flip."
  `(;; Render target: 256x256 A8R8G8B8 in local VRAM at #xC0000000
    (NV4097_SET_CONTEXT_DMA_COLOR_A #xFEED0000 #xFEED0000)
    (NV4097_SET_SURFACE_CLIP_HORIZONTAL ,(ash 256 16) ,(ash 256 16)
     #x148 1024 #x00000000 #x00100000)
    (NV4097_SET_SURFACE_PITCH_Z 1024)
    (NV4097_SET_SURFACE_COLOR_TARGET 1)
    (NV4097_SET_SCISSOR_HORIZONTAL ,(ash 256 16) ,(ash 256 16))
    (NV4097_SET_CLEAR_RECT_HORIZONTAL ,(ash 256 16) ,(ash 256 16))
    (NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00 #xFF102030)
    (NV4097_CLEAR_SURFACE #xF0)                                       ; cmd 0: clear RT0
    ;; Draw 128 triangles on 3D queue 0 writing RT0
    (NV4097_SET_BEGIN_END 5)
    (NV4097_DRAW_ARRAYS ,(logior 0 (ash 255 24)))
    (NV4097_SET_BEGIN_END 0)                                          ; cmd 1: draw RT0
    ;; Back-to-back superseded backend semaphore releases on label offset #x40 (sid 4)
    (NV4097_SET_CONTEXT_DMA_SEMAPHORE #x66606660)
    (NV4097_SET_SEMAPHORE_OFFSET #x40)
    (NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE ,(rsxt-swap02 1))        ; cmd 2: superseded -> coalesced!
    (NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE ,(rsxt-swap02 2))        ; cmd 3: live signal (val=2)
    ;; Channel queue 1 waits on label #x40 == 2 twice (second is monotonically dominated -> elided!)
    (NV406E_SET_CONTEXT_DMA_SEMAPHORE #x66606660 #x40)
    (NV406E_SEMAPHORE_ACQUIRE 2)                                      ; cmd 4: cross-queue wait -> kept!
    (NV406E_SEMAPHORE_ACQUIRE 2)                                      ; cmd 5: dominated wait -> elided!
    ;; Independent 512 KiB XDR->GDDR3 texture DMA upload (disjoint from RT0) -> HOISTED ahead of wait!
    (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001 #xFEED0000)          ; main -> local VRAM
    (NV0039_OFFSET_IN #x20000 #x400000 512 512 512 1024 #x101 0)      ; cmd 6: 512 KiB DMA (512 items)
    ;; Frame flip flushes stream batch through core:sx-plan-stream
    (GCM_FLIP_COMMAND 0)))

(defun rsxt-order-kinds (rsx)
  (let* ((sx (rss-sx (rsx-stream rsx)))
         (out nil))
    (dotimes (i (sxe-live-count sx) (nreverse out))
      (push (aref (sxe-cmd-kind sx) (aref (sxe-order sx) i)) out))))

;; ============================================================================
;; 1. Real RSX FIFO frame (cold CPU 50pm + warm GPU 450pm): elide + coalesce + hoist + pair-split
;; ============================================================================
(format t "=== 1. RSX FIFO frame (cold CPU + warm GPU) ===~%")
(let* ((r (new-rsx))
       (words (rsx-assemble #x1000 (rsxt-build-frame-fifo))))
  (rsx-stream-configure r 50 450 (* 64 1024 1024) 80000 1500)
  (load-commands #x1000 words)
  (set-put (+ #x1000 (* 4 (length words))))
  (rsx-run r 1000)
  (let* ((st (rsx-stream r))
         (sx (rss-sx st))
         (vr (rsx-stream-verify r))
         (kinds (rsxt-order-kinds r))
         (xfer-mode (aref (sxe-pick-mode sx) 6))
         (xfer-cpu (aref (sxe-pick-items-a sx) 6))
         (xfer-gpu (aref (sxe-pick-items-b sx) 6)))
    (rsxt-assert (eq (car vr) :ok) "frame 1 streamplan-verify failed: ~S" vr)
    (rsxt-assert (= (rss-batches st) 1) "expected 1 flushed batch, got ~D" (rss-batches st))
    (rsxt-assert (= (rss-elided-syncs st) 1) "expected 1 elided wait, got ~D" (rss-elided-syncs st))
    (rsxt-assert (= (rss-coalesced-syncs st) 1) "expected 1 coalesced signal, got ~D" (rss-coalesced-syncs st))
    (rsxt-assert (= (rss-hoisted-bubbles st) 1) "expected 1 hoisted DMA bubble, got ~D" (rss-hoisted-bubbles st))
    (rsxt-assert (< (position +sx-cmd-tex-transcode+ kinds) (position +sx-cmd-sync-wait+ kinds))
                 "NV0039 DMA upload must hoist ahead of NV406E semaphore wait: ~S" kinds)
    (rsxt-assert (= xfer-mode +sp-pick-split+) "512KiB DMA under cold CPU + warm GPU must pair-split, got ~D" xfer-mode)
    (rsxt-assert (= (+ xfer-cpu xfer-gpu) 512) "pair-split must conserve 512 KiB items")
    (rsxt-assert (> (rss-saved-cost-ns st) 0) "multiplexing must report positive cost savings")
    (format t "f1: batches=~D live=~D elided=~D coalesced=~D hoisted=~D~%"
            (rss-batches st) (sxe-live-count sx) (rss-elided-syncs st)
            (rss-coalesced-syncs st) (rss-hoisted-bubbles st))
    (format t "f1: kinds=~S xfer-mode=~D(~D+~D) saved>0=T~%"
            kinds xfer-mode xfer-cpu xfer-gpu)))

;; ============================================================================
;; 2. Mid-frame temperature shift (hot CPU 900pm + cool GPU 100pm) -> full GPU shove
;; ============================================================================
(format t "=== 2. RSX FIFO frame (hot CPU -> full GPU shove) ===~%")
(let* ((r (new-rsx))
       (words (rsx-assemble #x1000 (rsxt-build-frame-fifo))))
  (rsx-stream-configure r 900 100 (* 64 1024 1024) 80000 1500)
  (load-commands #x1000 words)
  (set-put (+ #x1000 (* 4 (length words))))
  (rsx-run r 1000)
  (let* ((st (rsx-stream r))
         (sx (rss-sx st))
         (vr (rsx-stream-verify r)))
    (rsxt-assert (eq (car vr) :ok) "frame 2 streamplan-verify failed: ~S" vr)
    (rsxt-assert (= (aref (sxe-pick-mode sx) 6) +sp-pick-gpu+)
                 "hot CPU must shove 512KiB NV0039 upload fully to GPU, got ~D" (aref (sxe-pick-mode sx) 6))
    (rsxt-assert (= (rss-split-dispatches st) 0) "expected 0 splits under hot CPU")
    (format t "f2: xfer-mode=~D gpu=~D split=~D~%"
            (aref (sxe-pick-mode sx) 6) (rss-gpu-dispatches st) (rss-split-dispatches st))))

;; ============================================================================
;; 3. Tight VRAM cap (256 KiB): 512 KiB NV0039 DMA pair-splits strictly within VRAM cap
;; ============================================================================
(format t "=== 3. RSX FIFO tight VRAM cap ===~%")
(let* ((r (new-rsx))
       (vram-cap (* 256 1024))
       (src `((NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001 #xFEED0000)
              (NV0039_OFFSET_IN #x20000 #x400000 512 512 512 1024 #x101 0) ; 512 KiB XDR->GDDR3
              (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001 #xFEED0001)
              (NV0039_OFFSET_IN #x40000 #x80000 256 256 256 256 #x101 0)))  ; 64 KiB XDR->XDR -> CPU!
       (words (rsx-assemble #x1000 src)))
  (rsx-stream-configure r 200 100 vram-cap 80000 1500)
  (load-commands #x1000 words)
  (set-put (+ #x1000 (* 4 (length words))))
  (rsx-run r 1000)
  (let* ((st (rsx-stream r))
         (sx (rss-sx st))
         (vr (rsx-stream-verify r)))
    (rsxt-assert (eq (car vr) :ok) "frame 3 streamplan-verify failed: ~S" vr)
    (rsxt-assert (= (aref (sxe-pick-mode sx) 0) +sp-pick-split+)
                 "512KiB upload with 256KiB VRAM must pair-split, got ~D" (aref (sxe-pick-mode sx) 0))
    (rsxt-assert (<= (sxe-stat-vram-used sx) vram-cap)
                 "VRAM used (~D) must not exceed 256 KiB cap" (sxe-stat-vram-used sx))
    (rsxt-assert (= (aref (sxe-pick-mode sx) 1) +sp-pick-cpu+)
                 "XDR->XDR copy must stay on CPU, got ~D" (aref (sxe-pick-mode sx) 1))
    (format t "f3: m0=~D(~D+~D) m1=~D vram-used=~D<=~D~%"
            (aref (sxe-pick-mode sx) 0)
            (aref (sxe-pick-items-a sx) 0) (aref (sxe-pick-items-b sx) 0)
            (aref (sxe-pick-mode sx) 1) (sxe-stat-vram-used sx) vram-cap)))

;; ============================================================================
;; 4. NV4097_WAIT_FOR_IDLE blocks hoisting across the wide-system barrier
;; ============================================================================
(format t "=== 4. RSX NV4097_WAIT_FOR_IDLE barrier ===~%")
(let* ((r (new-rsx))
       (src `((NV4097_SET_CONTEXT_DMA_COLOR_A #xFEED0000 #xFEED0000)
              (NV4097_SET_SURFACE_CLIP_HORIZONTAL ,(ash 128 16) ,(ash 128 16) #x148 512 0 #x100000)
              (NV4097_SET_SURFACE_COLOR_TARGET 1)
              (NV4097_SET_BEGIN_END 5)
              (NV4097_DRAW_ARRAYS ,(logior 0 (ash 63 24)))
              (NV4097_SET_BEGIN_END 0)
              (NV4097_SET_CONTEXT_DMA_SEMAPHORE #x66606660)
              (NV4097_SET_SEMAPHORE_OFFSET #x50)
              (NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE ,(rsxt-swap02 3))
              (NV406E_SET_CONTEXT_DMA_SEMAPHORE #x66606660 #x50)
              (NV406E_SEMAPHORE_ACQUIRE 3)
              (NV4097_WAIT_FOR_IDLE 0)
              (NV0039_SET_CONTEXT_DMA_BUFFER_IN #xFEED0001 #xFEED0000)
              (NV0039_OFFSET_IN #x20000 #x500000 128 128 128 64 #x101 0)))
       (words (rsx-assemble #x1000 src)))
  (rsx-stream-configure r 50 100 (* 64 1024 1024) 80000 1500)
  (load-commands #x1000 words)
  (set-put (+ #x1000 (* 4 (length words))))
  (rsx-run r 1000)
  (let* ((st (rsx-stream r))
         (vr (rsx-stream-verify r)))
    (rsxt-assert (eq (car vr) :ok) "frame 4 streamplan-verify failed: ~S" vr)
    (rsxt-assert (= (rss-hoisted-bubbles st) 0)
                 "nothing may hoist across NV4097_WAIT_FOR_IDLE, got ~D" (rss-hoisted-bubbles st))
    (format t "f4: hoisted=~D kinds=~S~%" (rss-hoisted-bubbles st) (rsxt-order-kinds r))))

;; Save-state layout guard: rsx-stream-ctx omits optional :rt-mask slot (22 slots, unchanged v3 size)
(rsxt-assert (not (fboundp 'rss-rt-mask))
             "rsx-stream-ctx must not define rss-rt-mask (preserves PS3 v3 save-state size)")

(format t "PASS rsx_stream~%")
