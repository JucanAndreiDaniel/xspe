;;;; stream.lisp - live Maxwell/Ampere GPFIFO -> core:stream-exec / core:streamplan tests.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Runs real GPFIFO pushbuffers through MAXWELL-RUN across both GM20B and GA10F models:
;;;;   - 3D CLEAR_SURFACE + DRAW_VERTEX_ARRAY
;;;;   - Superseded host1x SYNC_INFO increments -> signal coalescing
;;;;   - Cross-queue + duplicate puller SYNCPOINTB waits -> dominated wait elision
;;;;   - Independent 512 KiB pitch -> block-linear Copy Engine DMA upload -> bubble hoisting
;;;;     ahead of cross-queue syncpoint wait + CPU/GPU Pair-Split multiplexing
;;;;   - Mid-frame hot-CPU temperature shift -> dynamic flip to full GPU shove
;;;;   - Tight 256 KiB VRAM cap -> partial-VRAM pair-split + pitch->pitch CPU spill
;;;;   - Independent verification via MX-STREAM-VERIFY (core:streamplan-verify -> (:ok))

(in-package :dev.gpu.nvgpu)

(host-wmem-reserve 39)

(defun mxt-assert (cond msg &rest args)
  (unless cond
    (error "nvgpu_stream test failed: ~?" msg args)))

(defconstant +st-guest+ #x1000000000)
(defconstant +st-pb+    #x10000)
(defconstant +st-rt0+   #x40000)   ; 256x256 render target (tiled VRAM)
(defconstant +st-src+   #x100000)  ; 512 KiB pitch staging source
(defconstant +st-dst+   #x200000)  ; 512 KiB block-linear VRAM texture destination
(defconstant +st-src2+  #x300000)  ; 64 KiB pitch source 2
(defconstant +st-dst2+  #x340000)  ; 64 KiB pitch dest 2

(defvar *st-pb* +st-pb+)
(defvar *st-words* nil)

(defun st-gput (gva v) (wmem-write 32 (gmmu-translate gva) v))
(defun st-w (&rest ws) (setq *st-words* (append *st-words* ws)))
(defun st-h (mode sub m n) (pb-header mode sub m n))

(defun st-init-gpu ()
  (maxwell-reset)
  (setq *st-pb* +st-pb+ *st-words* nil)
  ;; Map 4 MiB of GPU VA space starting at 0x10000
  (gmmu-map #x10000 (+ +st-guest+ #x10000) #x400000 0)
  ;; Mark RT0 and texture destination pages as block-linear tiled VRAM (kind /= 0)
  (gmmu-set-kind +st-rt0+ #x40000 #xFE)
  (gmmu-set-kind +st-dst+ #x80000 #xFE))

(defun st-run (ch)
  (let ((va *st-pb*) (n (length *st-words*)))
    (loop for x in *st-words* for i from 0 do (st-gput (+ va (* 4 i)) x))
    (setq *st-pb* (+ *st-pb* (* 4 n)) *st-words* nil)
    (maxwell-submit-begin ch 1 0 +no-syncpt+ 0)
    (maxwell-submit-entry (logior va (ash n 42)))
    (maxwell-run 0)))

(defun st-bind-classes (ch)
  (st-w (st-h 1 0 0 1) +class-3d+
        (st-h 1 4 0 1) +class-dma+)
  (st-run ch))

(defun st-emit-frame (ch sp-id)
  "Emit a real multi-queue GPFIFO frame on channel CH using host1x syncpoint SP-ID:
   3D clear + draw -> superseded SYNC_INFO signals (1, 2) -> puller syncpoint waits (2, 1) ->
   independent 512 KiB pitch->block-linear Copy Engine DMA upload."
  ;; Configure RT0 at +st-rt0+ (256x256 A8R8G8B8 = 0xD5) and clear it (cmd 0)
  (st-w (st-h 1 0 (mxr :3d set-color-target-a 0) 6) 0 +st-rt0+ 256 256 #xD5 #x10)
  (st-w (st-h 1 0 (mxr :3d set-ct-select) 1) 1)
  (st-w (st-h 1 0 (mxr :3d clear-surface) 1) #x3C)                   ; cmd 0: clear RT0 RGBA
  ;; 3D draw of 256 vertices into RT0 (cmd 1)
  (st-w (st-h 1 0 (mxr :3d draw-vertex-array-begin-end-instance-first) 1)
        (logior 4 (ash 256 16)))                                      ; cmd 1: draw 256 verts
  ;; Back-to-back superseded host1x SYNC_INFO increments on SP-ID (ROP writes done, bit 20)
  (st-w (st-h 1 0 (mxr :3d increment-sync-point) 1) (logior sp-id (ash 1 20))) ; cmd 2: val 1 -> coalesced!
  (st-w (st-h 1 0 (mxr :3d increment-sync-point) 1) (logior sp-id (ash 1 20))) ; cmd 3: val 2 -> live signal!
  ;; Puller waits on host1x SP-ID >= 2 then dominated SP-ID >= 1
  (st-w (st-h 1 0 +p-syncpoint-a+ 2) 2 (ash sp-id 8))                ; cmd 4: cross-queue wait -> kept!
  (st-w (st-h 1 0 +p-syncpoint-a+ 2) 1 (ash sp-id 8))                ; cmd 5: dominated wait -> elided!
  ;; Independent 512 KiB pitch -> block-linear Copy Engine DMA upload (cmd 6) -> HOISTED + split!
  (st-w (st-h 1 4 (mxr :dma offset-in-upper) 8)
        0 +st-src+ 0 +st-dst+ 512 512 512 1024)
  (st-w (st-h 1 4 (mxr :dma launch-dma) 1) (logior #x180 (ash 1 9))) ; multi-line 512*1024 = 512 KiB
  (st-run ch))

(defun st-order-kinds ()
  (let* ((sx (mxs-sx *mx-stream*))
         (out nil))
    (dotimes (i (sxe-live-count sx) (nreverse out))
      (push (aref (sxe-cmd-kind sx) (aref (sxe-order sx) i)) out))))

;; ============================================================================
;; 1. Multi-queue GPFIFO frame (cold CPU 50pm + warm GPU 450pm)
;; ============================================================================
(format t "=== 1. nvgpu GPFIFO frame (cold CPU + warm GPU) ===~%")
(st-init-gpu)
(let ((ch (maxwell-channel-open)))
  (st-bind-classes ch)
  (mx-stream-configure 50 450 (* 64 1024 1024) 80000 1500)
  (st-emit-frame ch 10)
  (let* ((st *mx-stream*)
         (sx (mxs-sx st))
         (vr (mx-stream-verify))
         (kinds (st-order-kinds))
         (dma-mode (aref (sxe-pick-mode sx) 6))
         (dma-cpu  (aref (sxe-pick-items-a sx) 6))
         (dma-gpu  (aref (sxe-pick-items-b sx) 6)))
    (mxt-assert (eq (car vr) :ok) "frame 1 verify failed: ~S" vr)
    (mxt-assert (= (mxs-elided-syncs st) 1) "expected 1 elided wait, got ~D" (mxs-elided-syncs st))
    (mxt-assert (= (mxs-coalesced-syncs st) 1) "expected 1 coalesced signal, got ~D" (mxs-coalesced-syncs st))
    (mxt-assert (= (mxs-hoisted-bubbles st) 1) "expected 1 hoisted DMA bubble, got ~D" (mxs-hoisted-bubbles st))
    (mxt-assert (< (position +sx-cmd-tex-transcode+ kinds) (position +sx-cmd-sync-wait+ kinds))
                "Copy Engine DMA upload must hoist ahead of host1x syncpoint wait: ~S" kinds)
    (mxt-assert (= dma-mode +sp-pick-split+) "512KiB DMA under cold CPU + warm GPU must pair-split, got ~D" dma-mode)
    (mxt-assert (= (+ dma-cpu dma-gpu) 512) "pair-split must conserve 512 KiB items")
    (mxt-assert (> (mxs-saved-cost-ns st) 0) "multiplexing must report positive cost savings")
    (format t "f1: live=~D elided=~D coalesced=~D hoisted=~D~%"
            (sxe-live-count sx) (mxs-elided-syncs st) (mxs-coalesced-syncs st) (mxs-hoisted-bubbles st))
    (format t "f1: kinds=~S dma-mode=~D(~D+~D) saved>0=T~%"
            kinds dma-mode dma-cpu dma-gpu)))

;; ============================================================================
;; 2. Mid-frame hot-CPU shift (900pm CPU + 100pm GPU) -> full GPU shove
;; ============================================================================
(format t "=== 2. nvgpu GPFIFO frame (hot CPU -> full GPU shove) ===~%")
(st-init-gpu)
(let ((ch (maxwell-channel-open)))
  (st-bind-classes ch)
  (mx-stream-configure 900 100 (* 64 1024 1024) 80000 1500)
  (st-emit-frame ch 11)
  (let* ((st *mx-stream*)
         (sx (mxs-sx st))
         (vr (mx-stream-verify)))
    (mxt-assert (eq (car vr) :ok) "frame 2 verify failed: ~S" vr)
    (mxt-assert (= (aref (sxe-pick-mode sx) 6) +sp-pick-gpu+)
                "hot CPU must shove 512KiB DMA upload fully to GPU, got ~D" (aref (sxe-pick-mode sx) 6))
    (mxt-assert (= (mxs-split-dispatches st) 0) "expected 0 splits under hot CPU")
    (format t "f2: dma-mode=~D gpu=~D split=~D~%"
            (aref (sxe-pick-mode sx) 6) (mxs-gpu-dispatches st) (mxs-split-dispatches st))))

;; ============================================================================
;; 3. Tight 256 KiB VRAM cap -> 512 KiB pitch->BL pair-splits + 64 KiB pitch->pitch CPU
;; ============================================================================
(format t "=== 3. nvgpu GPFIFO tight VRAM cap ===~%")
(st-init-gpu)
(let ((ch (maxwell-channel-open))
      (vram-cap (* 256 1024)))
  (st-bind-classes ch)
  (mx-stream-configure 200 100 vram-cap 80000 1500)
  ;; 512 KiB pitch -> block-linear VRAM upload (cmd 0)
  (st-w (st-h 1 4 (mxr :dma offset-in-upper) 8) 0 +st-src+ 0 +st-dst+ 512 512 512 1024)
  (st-w (st-h 1 4 (mxr :dma launch-dma) 1) (logior #x180 (ash 1 9)))
  ;; 64 KiB pitch -> pitch host copy (cmd 1) -> stays on CPU!
  (st-w (st-h 1 4 (mxr :dma offset-in-upper) 8) 0 +st-src2+ 0 +st-dst2+ 256 256 256 256)
  (st-w (st-h 1 4 (mxr :dma launch-dma) 1) (logior #x180 (ash 1 9)))
  (st-run ch)
  (let* ((sx (mxs-sx *mx-stream*))
         (vr (mx-stream-verify)))
    (mxt-assert (eq (car vr) :ok) "frame 3 verify failed: ~S" vr)
    (mxt-assert (= (aref (sxe-pick-mode sx) 0) +sp-pick-split+)
                "512KiB upload with 256KiB VRAM must pair-split, got ~D" (aref (sxe-pick-mode sx) 0))
    (mxt-assert (<= (sxe-stat-vram-used sx) vram-cap)
                "VRAM used (~D) must not exceed 256 KiB cap" (sxe-stat-vram-used sx))
    (mxt-assert (= (aref (sxe-pick-mode sx) 1) +sp-pick-cpu+)
                "64KiB pitch->pitch copy must stay on CPU, got ~D" (aref (sxe-pick-mode sx) 1))
    (format t "f3: m0=~D(~D+~D) m1=~D vram-used=~D<=~D~%"
            (aref (sxe-pick-mode sx) 0)
            (aref (sxe-pick-items-a sx) 0) (aref (sxe-pick-items-b sx) 0)
            (aref (sxe-pick-mode sx) 1) (sxe-stat-vram-used sx) vram-cap)))

;; ============================================================================
;; 4. Overflow-free u64 KiB round-up boundary checks (1, 1024, 1025, u64 max)
;; ============================================================================
(mx-stream-reset)
(let ((sx (mxs-sx *mx-stream*)))
  (mx-stream-note-dma +st-src+ +st-dst+ 1 0)
  (mx-stream-note-dma +st-src+ +st-dst+ 1024 0)
  (mx-stream-note-dma +st-src+ +st-dst+ 1025 0)
  (mx-stream-note-dma +st-src+ +st-dst+ #xFFFFFFFFFFFFFFFF 0)
  (mxt-assert (= (aref (sxe-cmd-items sx) 0) 1) "1B -> 1 KiB, got ~D" (aref (sxe-cmd-items sx) 0))
  (mxt-assert (= (aref (sxe-cmd-items sx) 1) 1) "1024B -> 1 KiB, got ~D" (aref (sxe-cmd-items sx) 1))
  (mxt-assert (= (aref (sxe-cmd-items sx) 2) 2) "1025B -> 2 KiB, got ~D" (aref (sxe-cmd-items sx) 2))
  (mxt-assert (= (aref (sxe-cmd-items sx) 3) #x40000000000000)
              "u64 max -> 2^54 KiB without wrap, got ~D" (aref (sxe-cmd-items sx) 3)))

(format t "PASS nvgpu_stream~%")
