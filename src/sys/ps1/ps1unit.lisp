;;;; ps1unit.lisp - PS1 GPU and SPU :STREAM units planned by CORE:CONCPLAN (src/core/sched/unit.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Declares two :STREAM units for the PlayStation:
;;;;   1. PS1-GPU (:role :compute): asynchronous GP0 command/data rasterization stream (4096-word DOD ring,
;;;;      64-word batch) active only when software rasterizing (*PS1-GPU-APART* = 1, i.e. *VK-RASTER* = 0;
;;;;      hardware presenters keep GPU commands on the main/presenter thread).
;;;;   2. PS1-SPU (:role :io-wait): asynchronous 24-voice ADPCM/reverb mixing stream (64-item DOD ring,
;;;;      4-item batch) for non-IRQ9 SPU batches; IRQ9-armed periods drain synchronously for cycle-exact IRQ9.
;;;;
;;;; CORE:CONCPLAN selects inline execution (zero worker overhead) on single-core, threadless, LV2
;;;; (CTIL_ONE_THREAD), and --deterministic runs, and spawns pinned worker threads on multi-core hosts.

(in-package :sys.ps1)

(declaim (type u8 *ps1-gpu-apart*))
(defparameter *ps1-gpu-apart* 1
  "1: PS1-GPU may run on its own worker thread (software raster); 0: presenter rasterizer active (*VK-RASTER* = 1)")
(define-run-variables *ps1-gpu-apart*)

(declaim (notinline ps1-gpu-step ps1-spu-step))

(defunit ps1-gpu
  :body ps1-gpu-step :items 4096 :batch 64 :arity 2
  :apart (= *ps1-gpu-apart* 1)
  :role :compute :work-ns 120000 :switches 1
  :reads (ram) :writes (vram) :pass-op :gfx-raster
  :syncs ((vram-read :wait-ns 15000 :late-weight 3)
          (vblank-show :wait-ns 20000 :late-weight 2)))

(defunit ps1-spu
  :body ps1-spu-step :items 64 :batch 4 :arity 1
  :role :io-wait :work-ns 80000 :switches 1
  :reads (spu-ram) :writes (pcm)
  :syncs ((spu-reg :wait-ns 10000 :late-weight 2)
          (spu-dma :wait-ns 12000 :late-weight 2)))

(sched:define-unit-stream ps1-gpu)
(sched:define-unit-stream ps1-spu)
