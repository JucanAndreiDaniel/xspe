;;;; passplan.lisp - declarative core:passplan host derivation helper and frame DAG for the DS 3D engine (src/core/passplan.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Describes the DS 3D rendering engine's frame passes (rear-plane / clear-image, opaque polygons,
;;;; shadow volumes, translucent polygons, combined post-frame edge-marking + depth-table fog pass,
;;;; and 2D BG0 scanout) as a canonical core:gfx pass-op DAG so core:passplan-solve and
;;;; core:passplan-verify can plan domain placement (CPU pixel loops vs GPU core:grv compute/raster),
;;;; pass merging, dead-code elimination, transfers, and minimal cache barriers.
;;;;
;;;; Pure declaration/helper file: src/files.cmake loads isa/ndsgx before core/gpuslot + gen/gpuslots,
;;;; so this file intentionally does NOT register a host or bake a runtime PP-RT-TABLE at load time.
;;;; Callers loaded after gpuslots (machine/presenter files or tests) call GX-REGISTER-PASS-HOST,
;;;; which derives host costs from core:*gpu-slots* via core:passplan-host-from-slots (zero hardcoded
;;;; magic launch/per-item constants), and then emit DEFINE-PASSPLAN-RT-TABLE as needed.

(in-package :isa.ndsgx)

(defconstant +gx-frame-pixels+ (* 256 192)
  "Pixels in one 256x192 DS 3D picture.")
(defconstant +gx-poly-pixels+ 128
  "Default per-polygon pixel work estimate when callers supply polygon counts without exact pixel coverage,
   keeping draw :items in the same pixel work-item units as whole-picture passes and passplan-host-from-slots.")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *gx-default-slots* '((0 :host :sw :memory :shared))
    "Fallback single-slot descriptor used when core:*gpu-slots* is unbound or empty (standalone ISA / CPU-only builds).")

  (defun gx-register-pass-host (&key (host :ndsgx) (slots nil slots-p))
    "Register passplan host HOST by deriving engine, transfer, pass, and barrier costs from SLOTS
     (defaulting to core:*gpu-slots* when bound and non-empty, else *GX-DEFAULT-SLOTS*) via
     core:passplan-host-from-slots."
    (let* ((active (cond (slots-p slots)
                         ((and (boundp 'core::*gpu-slots*) (symbol-value 'core::*gpu-slots*))
                          (symbol-value 'core::*gpu-slots*))
                         (t *gx-default-slots*))))
      (passplan-host-from-slots host :slots active)))

  (defun gx-frame-pass-ops (disp3dcnt &key (opaque 0) (translucent 0) (shadows 0)
                                           opaque-pixels translucent-pixels shadow-pixels
                                           (textured t) (present t))
    "Build the canonical core:passplan op DAG for one 256x192 DS 3D frame from latched DISP3DCNT
     and polygon/pixel counts (rear-plane/clear-image, opaque/shadow/translucent draws, combined
     edge+fog end pass matching pass-assemble-end, and optional 2D BG0 scanout flip)."
    (let ((ops nil)
          (id 1)
          (rear-img (logbitp 14 disp3dcnt))
          (edge-on  (logbitp 5 disp3dcnt))
          (fog-on   (logbitp 7 disp3dcnt))
          (tex-on   (and textured (logbitp 0 disp3dcnt)))
          (frame-bytes (* +gx-frame-pixels+ 4)))
      (flet ((emit (op) (push op ops) (incf id)))
        ;; 1. Rear plane (CLEAR_COLOR/CLEAR_DEPTH) or clear image (texture slots 2-3 -> col/dep/att)
        (if rear-img
            (emit (gfx->pass-op 'dispatch :id id
                                :textures '(:gx-tex-clear)
                                :dst '(:gx-color :gx-depth :gx-attr)
                                :full-overwrite t :items +gx-frame-pixels+ :bytes frame-bytes
                                :label "gx-rear-image"))
            (emit (gfx->pass-op 'clear :id id
                                :targets '(:gx-color :gx-attr) :depth :gx-depth
                                :full-overwrite t :items +gx-frame-pixels+ :bytes frame-bytes
                                :label "gx-rear-clear")))
        ;; 2. Opaque polygon rasterization (DEFISA px -> core:grv)
        (when (> opaque 0)
          (emit (gfx->pass-op 'draw :id id
                              :targets '(:gx-color :gx-attr) :depth :gx-depth
                              :textures (when tex-on '(:gx-tex :gx-pal))
                              :buffers '(:gx-toon)
                              :items (or opaque-pixels (* opaque +gx-poly-pixels+))
                              :bytes frame-bytes
                              :label "gx-opaque-polys")))
        ;; 3. Shadow volume masks & draws (read-modify-write stencil bit in gx-attr; POLYGON_ATTR
        ;;    mode 3 modulates when textured and never reads TOON_TABLE)
        (when (> shadows 0)
          (emit (gfx->pass-op 'draw :id id
                              :targets '(:gx-color :gx-attr) :depth :gx-depth
                              :textures (when tex-on '(:gx-tex :gx-pal))
                              :programmable-blend t
                              :items (or shadow-pixels (* shadows +gx-poly-pixels+))
                              :bytes frame-bytes
                              :label "gx-shadow-polys")))
        ;; 4. Translucent polygon rasterization: always sets :programmable-blend t because the DS
        ;;    per-polygon-ID translucent layer test reads and updates gx-attr even when DISP3DCNT bit 3
        ;;    alpha blending is disabled.
        (when (> translucent 0)
          (emit (gfx->pass-op 'draw :id id
                              :targets '(:gx-color :gx-attr) :depth :gx-depth
                              :textures (when tex-on '(:gx-tex :gx-pal))
                              :buffers '(:gx-toon)
                              :programmable-blend t
                              :items (or translucent-pixels (* translucent +gx-poly-pixels+))
                              :bytes frame-bytes
                              :label "gx-translucent-polys")))
        ;; 5. Combined post-frame pass (matches pass-assemble-end in pass.lisp: load -> [edge] ->
        ;;    [density -> fog] -> store in a single whole-picture pass without intermediate colour store)
        (when (or edge-on fog-on)
          (let ((end-src (list :gx-depth :gx-attr)))
            (when edge-on (setq end-src (append end-src '(:gx-edge-tbl))))
            (when fog-on  (setq end-src (append end-src '(:gx-fog-tbl))))
            (emit (gfx->pass-op 'dispatch :id id
                                :src end-src
                                :buffers '(:gx-color)
                                :items +gx-frame-pixels+ :bytes frame-bytes
                                :label "gx-pass-end"))))
        ;; 6. Scanout sink to 2D Engine A BG0
        (when present
          (emit (gfx->pass-op 'flip :id id :src :gx-color :bytes frame-bytes :label "gx-bg0-scanout"))))
      (nreverse ops)))

  (defun gx-plan-frame (disp3dcnt &key (host :cpu) (opaque 0) (translucent 0) (shadows 0)
                                       opaque-pixels translucent-pixels shadow-pixels
                                       (textured t) (present t))
    "Solve the DS 3D frame pass DAG on HOST via core:passplan-solve -> (values plan ops)."
    (let* ((ops (gx-frame-pass-ops disp3dcnt :opaque opaque :translucent translucent :shadows shadows
                                   :opaque-pixels opaque-pixels :translucent-pixels translucent-pixels
                                   :shadow-pixels shadow-pixels :textured textured :present present))
           (plan (passplan-solve host ops :live-outs '(:gx-color) :transient '(:gx-depth :gx-attr))))
      (values plan ops))))
