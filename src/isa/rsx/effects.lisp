;;;; effects.lisp - declarative RSX method effects (state, memory, caches, queue) and derived order/invalidation/init solver.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Describes each RSX method (NV4097, NV406E, NV0039, NV3062, NV309E, NV308A, NV3089, GCM) by its
;;;; hardware effects in core's shared command-effect vocabulary (src/core/cmdplan.lisp):
;;;;
;;;;   - state   : hardware registers/groups read, written, or clobbered, plus neutral initial values;
;;;;   - memory  : memory domains read or written (:color-mem :depth-mem :vertex-mem :index-mem
;;;;               :texture-mem :fp-mem :host-mem :label-mem :report-mem :notify-mem);
;;;;   - caches  : read caches (:vertex-cache :tex-l2 :fp-cache) and write-back caches
;;;;               (:rop-color :rop-depth), priced from *RSX-BARRIER-SPECS* (RSX-NV47 in cost.lisp);
;;;;   - queue   : engine queue (:3d :channel :dma :2d :display), scoped batches (SET_BEGIN_END),
;;;;               and scope-forbidden waits/invalidations.
;;;;
;;;; Hardware and model facts captured here (src/isa/rsx/README.md, tests/lv2/, [PSL1GHT]):
;;;;   1. NV4097_SET_OBJECT and every NV4097_SET_CONTEXT_DMA_* (notifies, A, B, colour A..D, zeta,
;;;;      state, vertex A/B, semaphore, report, clip-id, cull-data) must be bound before 3D use;
;;;;      omitting CONTEXT_DMA_A/B with a fragment program hung real hardware [README.md].
;;;;   2. No wait, reference, or semaphore may stand between SET_BEGIN_END(>0) and SET_BEGIN_END(0):
;;;;      a console drew the triangle and never reached REF behind vertex 3 [README.md]; cache
;;;;      invalidations are likewise kept outside SET_BEGIN_END.
;;;;   3. A flip (GCM_FLIP_COMMAND / GCM_FLIP_HEAD) clobbers 3D state on console hardware, so the
;;;;      next draw must re-emit its required 3D context state.
;;;;   4. NV0039 / NV3089 reading a drawn surface flushes :rop-color (or :rop-depth when reading zeta)
;;;;      first (xspe model fix c99189e82; console probes sent WAIT_FOR_IDLE before copies).
;;;;   5. Patching fragment program memory (NV308A_COLOR) between 3D draws drains :3d (WAIT_FOR_IDLE)
;;;;      before writing :fp-mem and reloads :fp-cache (SET_SHADER_PROGRAM) after ([PSL1GHT]).
;;;;   6. Updating :vertex-mem or :texture-mem (or sampling a drawn colour/depth surface offset)
;;;;      flushes dirty ROPs and invalidates :vertex-cache / :tex-l2 using the single canonical
;;;;      *RSX-BARRIER-SPECS* table from cost.lisp and core's shared WEIGHTED-SET-COVER.
;;;;   7. Unmodelled RSX methods are refused by name by cmdplan rather than accepted silently.
;;;;
;;;; BY HAND (#3422): the method effect table below is written beside DEFMETHOD-RSX and RSX-REG-READS
;;;; rather than derived automatically from the method bodies. Wanted: derive register reads/writes
;;;; automatically from DEFMETHOD-RSX.

(in-package :isa.rsx)

(eval-when (:compile-toplevel :load-toplevel :execute)

  ;;; ---- State resource groups ------------------------------------------------------------------------

  (defparameter *rsx-dma-3d-resources*
    '(:dma-notifies :dma-a :dma-b :dma-color-a :dma-color-b :dma-color-c :dma-color-d
      :dma-zeta :dma-state :dma-vertex-a :dma-vertex-b :dma-semaphore :dma-report
      :dma-clip-id :dma-cull-data)
    "All 15 NV4097 DMA context handles required before 3D memory accesses [README.md, PS3GCMSYS].")

  (defparameter *rsx-3d-neutral-state-resources*
    '(:window-offset :window-clip :clip-depth :color-mask :color-mask-mrt
      :depth-test :depth-mask :stencil-test :blend-enable :alpha-test :logic-op-enable
      :cull-enable :front-face :dither :user-clip :shade-mode :zmin-max
      :vp-timeout :tex-coord-control :vertex-arrays)
    "3D state resources that have safe neutral hardware defaults on a fresh or post-flip context.")

  (defparameter *rsx-3d-draw-goal-resources*
    '(:surface-format :surface-pitch-a :surface-offset-a :surface-pitch-b :surface-pitch-c :surface-pitch-d
      :surface-zeta-offset :surface-pitch-z :surface-target :surface-clip-h :surface-clip-v
      :shader-window :viewport-h :viewport-v :viewport-offset :viewport-scale
      :scissor-h :scissor-v :vp-program :vp-start :vp-input-mask :vp-output-mask
      :fp-program :fp-control)
    "3D state resources that a draw reads (surface, viewport, scissor, VP, FP).")

  (defparameter *rsx-optional-raster-state-resources*
    '(:surface-offset-b :surface-offset-c :surface-offset-d :surface-control0
      :fp-packer :vertex-arrays-base :vertex-arrays-base-idx
      :render-enable :zpass-enable :zcull-stats-enable
      :depth-func :depth-bounds-enable :depth-bounds-min :depth-bounds-max
      :blend-sfactor :blend-dfactor :blend-eq :blend-color :blend-color2 :blend-enable-mrt
      :alpha-func :alpha-ref :logic-op :cull-face
      :stencil-func :stencil-ref :stencil-func-mask :stencil-mask
      :stencil-op-fail :stencil-op-zfail :stencil-op-zpass
      :two-sided-stencil :back-stencil-mask :back-stencil-func :back-stencil-ref
      :back-stencil-func-mask :back-stencil-op-fail :back-stencil-op-zfail :back-stencil-op-zpass
      :poly-offset-fill :poly-offset-point :poly-offset-line :poly-offset-scale :poly-offset-bias
      :msaa-control :poly-mode-front :poly-mode-back :line-width :line-stipple
      :line-stipple-pattern :point-size :restart-enable :restart-index :vtx-freq-div)
    "Optional 3D raster/depth/stencil/blend/surface/query state resources with neutral defaults; when written
     in a stage, draws read them so mid-stage changes stay strictly between draws.")

  (defparameter *rsx-3d-state-resources*
    (append (list :object-3d)
            *rsx-dma-3d-resources*
            *rsx-3d-neutral-state-resources*
            *rsx-3d-draw-goal-resources*
            *rsx-optional-raster-state-resources*
            '(:vp-load :vp-const-load :vp-consts :vtx-attr :vertex-arrays-offset :index-array
              :clear-color :clear-zstencil :clear-rect-h :clear-rect-v :batch-topology :report-counter
              :tex-0 :tex-1 :tex-2 :tex-3 :tex-4 :tex-5 :tex-6 :tex-7
              :tex-8 :tex-9 :tex-10 :tex-11 :tex-12 :tex-13 :tex-14 :tex-15
              :vtex-0 :vtex-1 :vtex-2 :vtex-3))
    "All 3D state resources clobbered by a display flip on real PS3 hardware [README.md].")

  (defparameter *rsx-draw-base-reads*
    (append (list :object-3d)
            *rsx-dma-3d-resources*
            *rsx-3d-neutral-state-resources*
            *rsx-3d-draw-goal-resources*)
    "Baseline state resources read by every 3D draw.")

  ;;; ---- Argument-dependent effect resolver -----------------------------------------------------------

  (defun rsx-immediate-attr-index (head idx)
    "Attribute index (0..15) targeted by an immediate SET_VERTEX_DATA*_M method."
    (let ((s (symbol-name head)) (i (or idx 0)))
      (cond ((or (string= s "NV4097_SET_VERTEX_DATA4F_M") (string= s "NV4097_SET_VERTEX_DATA3F_M"))
             (ash i -2))
            ((or (string= s "NV4097_SET_VERTEX_DATA2F_M") (string= s "NV4097_SET_VERTEX_DATA4S_M")
                 (string= s "NV4097_SET_VERTEX_DATA_SCALED4S_M"))
             (ash i -1))
            (t i))))

  (defun rsx-tex-unit-key (idx)
    (let ((u (logand (or idx 0) 15)))
      (case u (0 :tex-0) (1 :tex-1) (2 :tex-2) (3 :tex-3) (4 :tex-4) (5 :tex-5) (6 :tex-6) (7 :tex-7)
        (8 :tex-8) (9 :tex-9) (10 :tex-10) (11 :tex-11) (12 :tex-12) (13 :tex-13) (14 :tex-14) (15 :tex-15)
        (otherwise (intern (format nil "TEX-~D" u) :keyword)))))

  (defun rsx-vtex-unit-key (idx)
    (case (logand (or idx 0) 3)
      (0 :vtex-0) (1 :vtex-1) (2 :vtex-2) (otherwise :vtex-3)))

  (defun rsx-resolve-method-effect (isa item base)
    "Refine BASE effect plist for RSX methods whose semantics depend on their argument or element index."
    (declare (ignore isa))
    (let* ((head (cmd-item-head item))
           (idx (cmd-item-index item))
           (args (cmd-item-args item))
           (s (and head (symbol-name head))))
      (cond
        ((null s) base)
        ;; SET_BEGIN_END(prim != 0) opens :batch; SET_BEGIN_END(0) closes :batch
        ((string= s "NV4097_SET_BEGIN_END")
         (let ((v (or (first args) 0)))
           (if (and (integerp v) (= v 0))
               (let ((e (copy-list base)))
                 (setf (getf e :opens) nil (getf e :closes) :batch (getf e :writes) nil (getf e :role-rank) 80)
                 e)
               (let ((e (copy-list base)))
                 (setf (getf e :opens) :batch (getf e :closes) nil (getf e :writes) '(:batch-topology) (getf e :role-rank) 60)
                 e))))
        ;; Immediate vertex writes: attr 0 commits a vertex (reads :vtx-attr + draw state, writes :color-mem);
        ;; non-zero attributes write :vtx-attr and must precede the attr-0 commit of their vertex.
        ((and (> (length s) 22) (string= (subseq s 0 22) "NV4097_SET_VERTEX_DATA")
              (search "_M" s :start2 (- (length s) 2)))
         (let ((attr (rsx-immediate-attr-index head idx))
               (e (copy-list base)))
           (if (= attr 0)
               (setf (getf e :reads) *rsx-draw-base-reads*
                     (getf e :writes) '(:report-counter)
                     (getf e :mem-reads) '(:fp-mem)
                     (getf e :mem-writes) '(:color-mem)
                     (getf e :cache-reads) '(:fp-cache)
                     (getf e :cache-dirties) '(:rop-color)
                     (getf e :inside) :batch
                     (getf e :role-rank) 72)
               (setf (getf e :reads) '(:object-3d)
                     (getf e :writes) '(:vtx-attr)
                     (getf e :mem-reads) nil
                     (getf e :mem-writes) nil
                     (getf e :cache-reads) nil
                     (getf e :cache-dirties) nil
                     (getf e :inside) :batch
                     (getf e :role-rank) 68))
           e))
        ;; CLEAR_SURFACE: colour bits (4..7) read :clear-color & colour target A..D bindings, dirty :rop-color;
        ;; depth/stencil bits (0..1) read :clear-zstencil & zeta target bindings, dirty :rop-depth.
        ((string= s "NV4097_CLEAR_SURFACE")
         (let* ((mask (or (first args) #xF0))
                (has-c (and (integerp mask) (/= (logand mask #xF0) 0)))
                (has-z (and (integerp mask) (/= (logand mask #x03) 0)))
                (e (copy-list base))
                (reads (copy-list (getf e :reads)))
                (mw nil) (cd nil))
           (when has-c
             (dolist (r '(:clear-color
                          :dma-color-a :dma-color-b :dma-color-c :dma-color-d
                          :surface-pitch-a :surface-pitch-b :surface-pitch-c :surface-pitch-d
                          :surface-offset-a :surface-offset-b :surface-offset-c :surface-offset-d))
               (pushnew r reads))
             (pushnew :color-mem mw) (pushnew :rop-color cd))
           (when has-z
             (dolist (r '(:clear-zstencil :dma-zeta :surface-pitch-z :surface-zeta-offset))
               (pushnew r reads))
             (pushnew :depth-mem mw) (pushnew :rop-depth cd))
           (setf (getf e :reads) reads (getf e :mem-writes) mw (getf e :cache-dirties) cd)
           e))
        ;; Vertex texture unit registers write their per-unit resource (:vtex-0 .. :vtex-3)
        ((and (> (length s) 25) (string= (subseq s 0 25) "NV4097_SET_VERTEX_TEXTURE"))
         (let ((e (copy-list base)))
           (setf (getf e :writes) (list (rsx-vtex-unit-key idx)))
           e))
        ;; Fragment texture unit registers write their per-unit resource (:tex-0 .. :tex-15)
        ((and (> (length s) 18) (string= (subseq s 0 18) "NV4097_SET_TEXTURE"))
         (let ((e (copy-list base)))
           (setf (getf e :writes) (list (rsx-tex-unit-key idx)))
           e))
        (t base))))

  ;;; ---- Register :rsx command ISA, caches, and method effects ----------------------------------------

  (define-cmd-isa :rsx
    :resolve-op #'rsx-resolve-method-effect
    :doc "RSX (NV47/G71) FIFO command ISA: state, memory, cache, and queue/scope effects.")

  ;; Hardware caches and write-back buffers
  (define-cmd-cache :rsx :vertex-cache :memory (:vertex-mem :index-mem) :kind :read)
  (define-cmd-cache :rsx :tex-l2       :memory (:texture-mem)           :kind :read)
  (define-cmd-cache :rsx :fp-cache     :memory (:fp-mem)                :kind :read)
  (define-cmd-cache :rsx :rop-color    :memory (:color-mem)             :kind :write)
  (define-cmd-cache :rsx :rop-depth    :memory (:depth-mem)             :kind :write)

  (defun rsx-register-effect (name &rest props)
    "Validate NAME exists in *RSX-METHODS* and register its effects in core's :rsx command ISA.
     Every method outside the NV0039 :m2mf transfer scope forbids :m2mf so subchannel switches
     cannot split NV0039_OFFSET_IN..NV0039_BUFFER_NOTIFY on real NV47 hardware (#4676)."
    (rsx-find-method name)
    (let* ((opens (getf props :opens))
           (closes (getf props :closes))
           (inside (getf props :inside))
           (forbids (getf props :forbids))
           (forbids-list (if (listp forbids) forbids (list forbids))))
      (when (and (not (eq opens :m2mf))
                 (not (eq closes :m2mf))
                 (not (eq inside :m2mf))
                 (not (member :m2mf forbids-list)))
        (setq props (copy-list props))
        (setf (getf props :forbids) (append forbids-list '(:m2mf)))))
    (apply #'core::register-cmd-effect :rsx name props))

  ;; 0. Explicitly declared hardware no-ops (known to have no state/memory/cache effect)
  (dolist (m '(NV4097_NO_OPERATION NV4097_PIPE_NOP NV4097_PM_TRIGGER))
    (rsx-register-effect m :queue :3d :reads '(:object-3d) :cost 0 :no-effect t :role-rank 50))

  ;; 1. 3D Object & DMA context bindings (must precede all 3D memory/program/surface use)
  (rsx-register-effect 'NV4097_SET_OBJECT
    :queue :3d :writes '(:object-3d) :forbids '(:batch) :cost 1 :initial '(#x31337000) :role-rank 5)

  (dolist (entry '((NV4097_SET_CONTEXT_DMA_NOTIFIES  :dma-notifies  #x66604200)
                   (NV4097_SET_CONTEXT_DMA_A         :dma-a         #xFEED0000)
                   (NV4097_SET_CONTEXT_DMA_B         :dma-b         #xFEED0001)
                   (NV4097_SET_CONTEXT_DMA_COLOR_B   :dma-color-b   #xFEED0000)
                   (NV4097_SET_CONTEXT_DMA_STATE     :dma-state     0)
                   (NV4097_SET_CONTEXT_DMA_COLOR_A   :dma-color-a   #xFEED0000)
                   (NV4097_SET_CONTEXT_DMA_ZETA      :dma-zeta      #xFEED0000)
                   (NV4097_SET_CONTEXT_DMA_VERTEX_A  :dma-vertex-a  #xFEED0000)
                   (NV4097_SET_CONTEXT_DMA_VERTEX_B  :dma-vertex-b  #xFEED0001)
                   (NV4097_SET_CONTEXT_DMA_SEMAPHORE :dma-semaphore #x66606660)
                   (NV4097_SET_CONTEXT_DMA_REPORT    :dma-report    #x66626660)
                   (NV4097_SET_CONTEXT_DMA_CLIP_ID   :dma-clip-id   0)
                   (NV4097_SET_CONTEXT_DMA_CULL_DATA :dma-cull-data 0)
                   (NV4097_SET_CONTEXT_DMA_COLOR_C   :dma-color-c   #xFEED0000)
                   (NV4097_SET_CONTEXT_DMA_COLOR_D   :dma-color-d   #xFEED0000)))
    (destructuring-bind (m res init) entry
      (rsx-register-effect m
        :queue :3d :reads '(:object-3d) :writes (list res) :forbids '(:batch)
        :cost (rsx-method-cost m) :initial (list init) :role-rank 10)))

  ;; 2. Render-target surface registers (depend on object & DMA contexts)
  (dolist (entry '((NV4097_SET_SURFACE_FORMAT          (:object-3d)              (:surface-format)      nil)
                   (NV4097_SET_SURFACE_PITCH_A         (:object-3d)              (:surface-pitch-a)     nil)
                   (NV4097_SET_SURFACE_PITCH_B         (:object-3d)              (:surface-pitch-b)     (64))
                   (NV4097_SET_SURFACE_PITCH_C         (:object-3d)              (:surface-pitch-c)     (64))
                   (NV4097_SET_SURFACE_PITCH_D         (:object-3d)              (:surface-pitch-d)     (64))
                   (NV4097_SET_SURFACE_PITCH_Z         (:object-3d)              (:surface-pitch-z)     (64))
                   (NV4097_SET_SURFACE_COLOR_AOFFSET   (:object-3d :dma-color-a) (:surface-offset-a)    nil)
                   (NV4097_SET_SURFACE_COLOR_BOFFSET   (:object-3d :dma-color-b) (:surface-offset-b)    (0))
                   (NV4097_SET_SURFACE_COLOR_COFFSET   (:object-3d :dma-color-c) (:surface-offset-c)    (0))
                   (NV4097_SET_SURFACE_COLOR_DOFFSET   (:object-3d :dma-color-d) (:surface-offset-d)    (0))
                   (NV4097_SET_SURFACE_ZETA_OFFSET     (:object-3d :dma-zeta)    (:surface-zeta-offset) (0))
                   (NV4097_SET_SURFACE_COLOR_TARGET    (:object-3d)              (:surface-target)      (1))
                   (NV4097_SET_SURFACE_CLIP_HORIZONTAL (:object-3d)              (:surface-clip-h)      nil)
                   (NV4097_SET_SURFACE_CLIP_VERTICAL   (:object-3d)              (:surface-clip-v)      nil)
                   (NV4097_SET_SHADER_WINDOW           (:object-3d)              (:shader-window)       nil)
                   (NV4097_SET_CONTROL0                (:object-3d)              (:surface-control0)    (0))))
    (destructuring-bind (m rds wrs init) entry
      (if init
          (rsx-register-effect m :queue :3d :reads rds :writes wrs :forbids '(:batch)
                                 :cost (rsx-method-cost m) :initial init :role-rank 20)
          (rsx-register-effect m :queue :3d :reads rds :writes wrs :forbids '(:batch)
                                 :cost (rsx-method-cost m) :role-rank 20))))

  ;; 3. Viewport, scissor, window offset, clip, and window-clip rectangles
  (rsx-register-effect 'NV4097_SET_WINDOW_OFFSET
    :queue :3d :reads '(:object-3d) :writes '(:window-offset) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 22)
  (rsx-register-effect 'NV4097_SET_VIEWPORT_HORIZONTAL
    :queue :3d :reads '(:object-3d) :writes '(:viewport-h) :forbids '(:batch) :cost 1 :role-rank 24)
  (rsx-register-effect 'NV4097_SET_VIEWPORT_VERTICAL
    :queue :3d :reads '(:object-3d) :writes '(:viewport-v) :forbids '(:batch) :cost 1 :role-rank 24)
  (rsx-register-effect 'NV4097_SET_VIEWPORT_OFFSET
    :queue :3d :reads '(:object-3d) :writes '(:viewport-offset) :forbids '(:batch) :cost 1 :role-rank 24)
  (rsx-register-effect 'NV4097_SET_VIEWPORT_SCALE
    :queue :3d :reads '(:object-3d) :writes '(:viewport-scale) :forbids '(:batch) :cost 1 :role-rank 24)
  (rsx-register-effect 'NV4097_SET_SCISSOR_HORIZONTAL
    :queue :3d :reads '(:object-3d) :writes '(:scissor-h) :forbids '(:batch) :cost 1 :role-rank 24)
  (rsx-register-effect 'NV4097_SET_SCISSOR_VERTICAL
    :queue :3d :reads '(:object-3d) :writes '(:scissor-v) :forbids '(:batch) :cost 1 :role-rank 24)
  (rsx-register-effect 'NV4097_SET_CLIP_MIN
    :queue :3d :reads '(:object-3d) :writes '(:clip-depth) :forbids '(:batch) :cost 1
    :initial-items '((NV4097_SET_CLIP_MIN 0.0) (NV4097_SET_CLIP_MAX 1.0)) :role-rank 24)
  (rsx-register-effect 'NV4097_SET_CLIP_MAX
    :queue :3d :reads '(:object-3d) :writes '(:clip-depth) :forbids '(:batch) :cost 1 :role-rank 24)
  (rsx-register-effect 'NV4097_SET_WINDOW_CLIP_HORIZONTAL
    :queue :3d :reads '(:object-3d) :writes '(:window-clip) :forbids '(:batch) :cost 1
    :initial-items (loop for i below 8
                         append (list (list (list 'NV4097_SET_WINDOW_CLIP_HORIZONTAL i) (ash 4095 16))
                                      (list (list 'NV4097_SET_WINDOW_CLIP_VERTICAL i) (ash 4095 16))))
    :role-rank 26)
  (rsx-register-effect 'NV4097_SET_WINDOW_CLIP_VERTICAL
    :queue :3d :reads '(:object-3d) :writes '(:window-clip) :forbids '(:batch) :cost 1 :role-rank 26)

  ;; 4. Fixed-function raster, depth, stencil, blend, alpha, logic-op, colour mask (distinct register keys + defaults)
  (dolist (entry '((NV4097_SET_COLOR_MASK                  :color-mask            #x01010101)
                   (NV4097_SET_COLOR_MASK_MRT              :color-mask-mrt        0)
                   (NV4097_SET_DEPTH_TEST_ENABLE           :depth-test            0)
                   (NV4097_SET_DEPTH_MASK                  :depth-mask            0)
                   (NV4097_SET_DEPTH_FUNC                  :depth-func            #x201)
                   (NV4097_SET_DEPTH_BOUNDS_TEST_ENABLE    :depth-bounds-enable   0)
                   (NV4097_SET_DEPTH_BOUNDS_MIN            :depth-bounds-min      0)
                   (NV4097_SET_DEPTH_BOUNDS_MAX            :depth-bounds-max      #x3F800000)
                   (NV4097_SET_STENCIL_TEST_ENABLE         :stencil-test          0)
                   (NV4097_SET_STENCIL_FUNC                :stencil-func          #x207)
                   (NV4097_SET_STENCIL_FUNC_REF            :stencil-ref           0)
                   (NV4097_SET_STENCIL_FUNC_MASK           :stencil-func-mask     #xFF)
                   (NV4097_SET_STENCIL_MASK                :stencil-mask          #xFF)
                   (NV4097_SET_STENCIL_OP_FAIL             :stencil-op-fail       #x1E00)
                   (NV4097_SET_STENCIL_OP_ZFAIL            :stencil-op-zfail      #x1E00)
                   (NV4097_SET_STENCIL_OP_ZPASS            :stencil-op-zpass      #x1E00)
                   (NV4097_SET_TWO_SIDED_STENCIL_TEST_ENABLE :two-sided-stencil   0)
                   (NV4097_SET_BACK_STENCIL_MASK           :back-stencil-mask     #xFF)
                   (NV4097_SET_BACK_STENCIL_FUNC           :back-stencil-func     #x207)
                   (NV4097_SET_BACK_STENCIL_FUNC_REF       :back-stencil-ref      0)
                   (NV4097_SET_BACK_STENCIL_FUNC_MASK      :back-stencil-func-mask #xFF)
                   (NV4097_SET_BACK_STENCIL_OP_FAIL        :back-stencil-op-fail  #x1E00)
                   (NV4097_SET_BACK_STENCIL_OP_ZFAIL       :back-stencil-op-zfail #x1E00)
                   (NV4097_SET_BACK_STENCIL_OP_ZPASS       :back-stencil-op-zpass #x1E00)
                   (NV4097_SET_POLY_OFFSET_FILL_ENABLE     :poly-offset-fill      0)
                   (NV4097_SET_POLY_OFFSET_POINT_ENABLE    :poly-offset-point     0)
                   (NV4097_SET_POLY_OFFSET_LINE_ENABLE     :poly-offset-line      0)
                   (NV4097_SET_POLYGON_OFFSET_SCALE_FACTOR :poly-offset-scale     0)
                   (NV4097_SET_POLYGON_OFFSET_BIAS         :poly-offset-bias      0)
                   (NV4097_SET_BLEND_ENABLE                :blend-enable          0)
                   (NV4097_SET_BLEND_ENABLE_MRT            :blend-enable-mrt      0)
                   (NV4097_SET_BLEND_FUNC_SFACTOR          :blend-sfactor         #x00010001)
                   (NV4097_SET_BLEND_FUNC_DFACTOR          :blend-dfactor         0)
                   (NV4097_SET_BLEND_EQUATION              :blend-eq              #x80068006)
                   (NV4097_SET_BLEND_COLOR                 :blend-color           0)
                   (NV4097_SET_BLEND_COLOR2                :blend-color2          0)
                   (NV4097_SET_ALPHA_TEST_ENABLE           :alpha-test            0)
                   (NV4097_SET_ALPHA_FUNC                  :alpha-func            #x207)
                   (NV4097_SET_ALPHA_REF                   :alpha-ref             0)
                   (NV4097_SET_LOGIC_OP_ENABLE             :logic-op-enable       0)
                   (NV4097_SET_LOGIC_OP                    :logic-op              #x1503)
                   (NV4097_SET_CULL_FACE_ENABLE            :cull-enable           0)
                   (NV4097_SET_CULL_FACE                   :cull-face             #x405)
                   (NV4097_SET_FRONT_FACE                  :front-face            #x901)
                   (NV4097_SET_DITHER_ENABLE               :dither                0)
                   (NV4097_SET_USER_CLIP_PLANE_CONTROL     :user-clip             0)
                   (NV4097_SET_SHADE_MODE                  :shade-mode            #x1D01)
                   (NV4097_SET_ZMIN_MAX_CONTROL            :zmin-max              #x10)
                   (NV4097_SET_TRANSFORM_TIMEOUT           :vp-timeout            #x0020FFFF)
                   (NV4097_SET_TEX_COORD_CONTROL           :tex-coord-control     0)
                   (NV4097_SET_ANTI_ALIASING_CONTROL       :msaa-control          #xFFFF0000)
                   (NV4097_SET_FRONT_POLYGON_MODE          :poly-mode-front       #x1B02)
                   (NV4097_SET_BACK_POLYGON_MODE           :poly-mode-back        #x1B02)
                   (NV4097_SET_LINE_WIDTH                  :line-width            #x8)
                   (NV4097_SET_LINE_STIPPLE                :line-stipple          0)
                   (NV4097_SET_LINE_STIPPLE_PATTERN        :line-stipple-pattern  #xFFFF)
                   (NV4097_SET_POINT_SIZE                  :point-size            #x3F800000)
                   (NV4097_SET_RESTART_INDEX_ENABLE        :restart-enable        0)
                   (NV4097_SET_RESTART_INDEX               :restart-index         #xFFFFFFFF)
                   (NV4097_SET_FREQUENCY_DIVIDER_OPERATION :vtx-freq-div          0)))
    (destructuring-bind (m res init) entry
      (rsx-register-effect m
        :queue :3d :reads '(:object-3d) :writes (list res) :forbids '(:batch)
        :cost (rsx-method-cost m)
        :initial-items (if (eq m 'NV4097_SET_TEX_COORD_CONTROL)
                           (list (list (list m 0) init))
                           (list (list m init)))
        :role-rank 30)))

  ;; 5. Vertex and fragment programs and constants (explicit cursor dependencies!)
  (rsx-register-effect 'NV4097_SET_TRANSFORM_PROGRAM_LOAD
    :queue :3d :reads '(:object-3d) :writes '(:vp-load) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 34)
  (rsx-register-effect 'NV4097_SET_TRANSFORM_PROGRAM_START
    :queue :3d :reads '(:object-3d) :writes '(:vp-start) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 34)
  (rsx-register-effect 'NV4097_SET_TRANSFORM_PROGRAM
    :queue :3d :reads '(:object-3d :vp-load) :writes '(:vp-load :vp-program) :forbids '(:batch) :cost 8 :role-rank 36)
  (rsx-register-effect 'NV4097_SET_TRANSFORM_CONSTANT_LOAD
    :queue :3d :reads '(:object-3d) :writes '(:vp-const-load) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 34)
  (rsx-register-effect 'NV4097_SET_TRANSFORM_CONSTANT
    :queue :3d :reads '(:object-3d :vp-const-load) :writes '(:vp-const-load :vp-consts) :forbids '(:batch) :cost 2 :role-rank 36)
  (rsx-register-effect 'NV4097_SET_VERTEX_ATTRIB_INPUT_MASK
    :queue :3d :reads '(:object-3d) :writes '(:vp-input-mask) :forbids '(:batch) :cost 1 :role-rank 38)
  (rsx-register-effect 'NV4097_SET_VERTEX_ATTRIB_OUTPUT_MASK
    :queue :3d :reads '(:object-3d) :writes '(:vp-output-mask) :forbids '(:batch) :cost 1 :role-rank 38)

  (rsx-register-effect 'NV4097_SET_SHADER_PROGRAM
    :queue :3d :reads '(:object-3d :dma-a :dma-b) :writes '(:fp-program)
    :cache-invalidates '(:fp-cache) :forbids '(:batch)
    :cost (rsx-method-cost 'NV4097_SET_SHADER_PROGRAM)
    :barrier-args '(:rsx-reload-fp) :barrier-p t :role-rank 40)
  (rsx-register-effect 'NV4097_SET_SHADER_CONTROL
    :queue :3d :reads '(:object-3d :fp-program) :writes '(:fp-control) :forbids '(:batch) :cost 1 :role-rank 42)
  (rsx-register-effect 'NV4097_SET_SHADER_PACKER
    :queue :3d :reads '(:object-3d) :writes '(:fp-packer) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 42)

  ;; 6. Vertex arrays, index arrays, fragment textures, and vertex textures
  (rsx-register-effect 'NV4097_SET_VERTEX_DATA_ARRAY_FORMAT
    :queue :3d :reads '(:object-3d) :writes '(:vertex-arrays) :forbids '(:batch) :cost 1
    :initial-items (loop for i below 16 collect (list (list 'NV4097_SET_VERTEX_DATA_ARRAY_FORMAT i) 2))
    :role-rank 44)
  (rsx-register-effect 'NV4097_SET_VERTEX_DATA_ARRAY_OFFSET
    :queue :3d :reads '(:object-3d :dma-vertex-a :dma-vertex-b) :writes '(:vertex-arrays-offset)
    :forbids '(:batch) :cost 2 :role-rank 44)
  (rsx-register-effect 'NV4097_SET_VERTEX_DATA_BASE_OFFSET
    :queue :3d :reads '(:object-3d) :writes '(:vertex-arrays-base) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 44)
  (rsx-register-effect 'NV4097_SET_VERTEX_DATA_BASE_INDEX
    :queue :3d :reads '(:object-3d) :writes '(:vertex-arrays-base-idx) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 44)
  (rsx-register-effect 'NV4097_SET_INDEX_ARRAY_ADDRESS
    :queue :3d :reads '(:object-3d :dma-a :dma-b) :writes '(:index-array) :forbids '(:batch) :cost 2 :role-rank 44)
  (rsx-register-effect 'NV4097_SET_INDEX_ARRAY_DMA
    :queue :3d :reads '(:object-3d :dma-a :dma-b) :writes '(:index-array) :forbids '(:batch) :cost 2 :role-rank 44)

  (dolist (m '(NV4097_SET_TEXTURE_OFFSET NV4097_SET_TEXTURE_FORMAT NV4097_SET_TEXTURE_ADDRESS
               NV4097_SET_TEXTURE_CONTROL0 NV4097_SET_TEXTURE_CONTROL1 NV4097_SET_TEXTURE_FILTER
               NV4097_SET_TEXTURE_IMAGE_RECT NV4097_SET_TEXTURE_BORDER_COLOR
               NV4097_SET_TEXTURE_CONTROL2 NV4097_SET_TEXTURE_CONTROL3))
    (rsx-register-effect m
      :queue :3d :reads '(:object-3d :dma-a :dma-b) :writes '(:tex-0) :forbids '(:batch)
      :cost (rsx-method-cost m) :role-rank 46))

  (dolist (m '(NV4097_SET_VERTEX_TEXTURE_OFFSET NV4097_SET_VERTEX_TEXTURE_FORMAT
               NV4097_SET_VERTEX_TEXTURE_ADDRESS NV4097_SET_VERTEX_TEXTURE_CONTROL0
               NV4097_SET_VERTEX_TEXTURE_CONTROL3 NV4097_SET_VERTEX_TEXTURE_FILTER
               NV4097_SET_VERTEX_TEXTURE_IMAGE_RECT NV4097_SET_VERTEX_TEXTURE_BORDER_COLOR))
    (rsx-register-effect m
      :queue :3d :reads '(:object-3d :dma-a :dma-b) :writes '(:vtex-0) :forbids '(:batch)
      :cost (rsx-method-cost m) :role-rank 46))

  ;; 7. Cache invalidations, pipeline flushes, and barriers (single canonical table *RSX-BARRIER-SPECS* in cost.lisp!)
  (dolist (b *rsx-barrier-specs*)
    (let ((m (getf b :method)))
      (unless (eq m 'NV0039_BUFFER_NOTIFY)
        (rsx-register-effect m
          :queue :3d
          :reads (or (getf b :reads) '(:object-3d))
          :mem-writes (getf b :mem-writes)
          :cache-flushes (getf b :cache-flushes)
          :cache-invalidates (getf b :cache-invalidates)
          :drains (getf b :drains)
          :forbids '(:batch :m2mf)
          :cost (rsx-clock-cost (getf b :cost-class))
          :barrier-args (or (getf b :barrier-args) '(0))
          :barrier-p (and (getf b :barrier-p) t)
          :post-op (and (getf b :post-op) t)
          :role-rank (or (getf b :role-rank) 52)))))

  (rsx-register-effect 'NV4097_INVALIDATE_VERTEX_FILE
    :queue :3d :reads '(:object-3d) :cache-invalidates '(:vertex-cache) :forbids '(:batch)
    :cost (rsx-clock-cost :vtx-inv 40) :barrier-args '(0) :barrier-p nil :role-rank 52)
  (rsx-register-effect 'NV4097_INVALIDATE_ZCULL
    :queue :3d :reads '(:object-3d) :forbids '(:batch)
    :cost (rsx-clock-cost :zcull-inv 80) :barrier-p nil :role-rank 52)

  ;; Reports & notifies
  (rsx-register-effect 'NV4097_NOTIFY
    :queue :3d :reads '(:object-3d :dma-notifies) :mem-writes '(:notify-mem)
    :forbids '(:batch) :post-op t :cost 2 :role-rank 84)
  (rsx-register-effect 'NV4097_CLEAR_REPORT_VALUE
    :queue :3d :reads '(:object-3d) :writes '(:report-counter) :forbids '(:batch) :cost 1 :role-rank 48)
  (rsx-register-effect 'NV4097_SET_ZPASS_PIXEL_COUNT_ENABLE
    :queue :3d :reads '(:object-3d) :writes '(:zpass-enable) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 30)
  (rsx-register-effect 'NV4097_SET_ZCULL_STATS_ENABLE
    :queue :3d :reads '(:object-3d) :writes '(:zcull-stats-enable) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 30)
  (rsx-register-effect 'NV4097_GET_REPORT
    :queue :3d :reads '(:object-3d :dma-report :report-counter) :mem-writes '(:report-mem)
    :forbids '(:batch) :post-op t :cost 4 :role-rank 84)
  (rsx-register-effect 'NV4097_SET_RENDER_ENABLE
    :queue :3d :reads '(:object-3d :dma-report) :writes '(:render-enable) :mem-reads '(:report-mem)
    :forbids '(:batch) :cost 2 :initial '(#x01000000) :role-rank 32)

  ;; 8. Clears, draws, and immediate vertex methods
  (rsx-register-effect 'NV4097_SET_COLOR_CLEAR_VALUE
    :queue :3d :reads '(:object-3d) :writes '(:clear-color) :forbids '(:batch) :cost 1 :role-rank 48)
  (rsx-register-effect 'NV4097_SET_ZSTENCIL_CLEAR_VALUE
    :queue :3d :reads '(:object-3d) :writes '(:clear-zstencil) :forbids '(:batch) :cost 1 :role-rank 48)
  (rsx-register-effect 'NV4097_SET_CLEAR_RECT_HORIZONTAL
    :queue :3d :reads '(:object-3d) :writes '(:clear-rect-h) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 48)
  (rsx-register-effect 'NV4097_SET_CLEAR_RECT_VERTICAL
    :queue :3d :reads '(:object-3d) :writes '(:clear-rect-v) :forbids '(:batch) :cost 1 :initial '(0) :role-rank 48)
  (rsx-register-effect 'NV4097_CLEAR_SURFACE
    :queue :3d
    ;; Real NV47/RSX clips clears by scissor and surface clip alone; 0x1D98/0x1D9C do not exist on NV40/NV47
    ;; (envytools nv30-40_3d.xml, [PSL1GHT], #4676). Legacy clear-rect writes are bound dynamically when present.
    :reads '(:object-3d :surface-format :surface-target
             :surface-clip-h :surface-clip-v :scissor-h :scissor-v)
    :mem-writes '(:color-mem) :cache-dirties '(:rop-color)
    :forbids '(:batch) :cost 4 :role-rank 56)

  (rsx-register-effect 'NV4097_SET_BEGIN_END
    :queue :3d :reads '(:object-3d) :writes '(:batch-topology) :opens :batch :cost 1 :role-rank 60)

  (rsx-register-effect 'NV4097_DRAW_ARRAYS
    :queue :3d
    :reads (append *rsx-draw-base-reads* '(:vertex-arrays-offset))
    :writes '(:report-counter)
    :mem-reads '(:vertex-mem :fp-mem) :mem-writes '(:color-mem)
    :cache-reads '(:vertex-cache :fp-cache) :cache-dirties '(:rop-color)
    :inside :batch :cost 4 :role-rank 70)

  (rsx-register-effect 'NV4097_DRAW_INDEX_ARRAY
    :queue :3d
    :reads (append *rsx-draw-base-reads* '(:vertex-arrays-offset :index-array))
    :writes '(:report-counter)
    :mem-reads '(:vertex-mem :index-mem :fp-mem) :mem-writes '(:color-mem)
    :cache-reads '(:vertex-cache :fp-cache) :cache-dirties '(:rop-color)
    :inside :batch :cost 4 :role-rank 70)

  (dolist (m '(NV4097_SET_VERTEX_DATA1F_M NV4097_SET_VERTEX_DATA2F_M NV4097_SET_VERTEX_DATA3F_M
               NV4097_SET_VERTEX_DATA4F_M NV4097_SET_VERTEX_DATA2S_M NV4097_SET_VERTEX_DATA4S_M
               NV4097_SET_VERTEX_DATA_SCALED4S_M NV4097_SET_VERTEX_DATA4UB_M))
    (rsx-register-effect m :queue :3d :reads '(:object-3d) :inside :batch :cost 1 :role-rank 70))

  (rsx-register-effect 'NV4097_INLINE_ARRAY
    :queue :3d :reads *rsx-draw-base-reads* :writes '(:report-counter)
    :mem-reads '(:fp-mem) :mem-writes '(:color-mem)
    :cache-reads '(:fp-cache) :cache-dirties '(:rop-color) :inside :batch :cost 2 :role-rank 70)
  (rsx-register-effect 'NV4097_ARRAY_ELEMENT16
    :queue :3d :reads (append *rsx-draw-base-reads* '(:vertex-arrays-offset))
    :writes '(:report-counter)
    :mem-reads '(:vertex-mem :fp-mem) :mem-writes '(:color-mem)
    :cache-reads '(:vertex-cache :fp-cache) :cache-dirties '(:rop-color) :inside :batch :cost 2 :role-rank 70)
  (rsx-register-effect 'NV4097_ARRAY_ELEMENT32
    :queue :3d :reads (append *rsx-draw-base-reads* '(:vertex-arrays-offset))
    :writes '(:report-counter)
    :mem-reads '(:vertex-mem :fp-mem) :mem-writes '(:color-mem)
    :cache-reads '(:vertex-cache :fp-cache) :cache-dirties '(:rop-color) :inside :batch :cost 2 :role-rank 70)

  ;; 9. NV0039 memory-to-memory DMA engine
  ;; NV0039_OFFSET_IN..NV0039_BUFFER_NOTIFY form an unbroken :m2mf scope on subchannel 1; switching to a
  ;; subchannel-0 NV4097 barrier (WAIT_FOR_IDLE) inside :m2mf faults real NV47 hardware with 12F4=0109 (#4676).
  (rsx-register-effect 'NV0039_SET_OBJECT
    :queue :dma :writes '(:object-0039) :forbids '(:batch :m2mf) :cost 1 :initial '(#x31337303) :role-rank 6)
  (rsx-register-effect 'NV0039_SET_CONTEXT_DMA_NOTIFIES
    :queue :dma :reads '(:object-0039) :writes '(:dma-0039-notifies) :forbids '(:batch :m2mf) :cost 2
    :initial '(#x66604200) :role-rank 12)
  (rsx-register-effect 'NV0039_SET_CONTEXT_DMA_BUFFER_IN
    :queue :dma :reads '(:object-0039) :writes '(:dma-0039-in) :forbids '(:batch :m2mf) :cost 2 :role-rank 12)
  (rsx-register-effect 'NV0039_SET_CONTEXT_DMA_BUFFER_OUT
    :queue :dma :reads '(:object-0039) :writes '(:dma-0039-out) :forbids '(:batch :m2mf) :cost 2 :role-rank 12)
  (rsx-register-effect 'NV0039_OFFSET_IN
    :queue :dma :reads '(:object-0039 :dma-0039-in :dma-0039-out) :writes '(:dma-0039-off-in)
    :opens :m2mf :forbids '(:batch) :cost 1 :role-rank 50)
  (dolist (m '(NV0039_OFFSET_OUT NV0039_PITCH_IN NV0039_PITCH_OUT
               NV0039_LINE_LENGTH_IN NV0039_LINE_COUNT NV0039_FORMAT))
    (rsx-register-effect m
      :queue :dma :reads '(:object-0039 :dma-0039-in :dma-0039-out) :writes '(:dma-0039-cfg)
      :inside :m2mf :forbids '(:batch) :cost 1 :role-rank 52))
  (rsx-register-effect 'NV0039_BUFFER_NOTIFY
    :queue :dma :reads '(:object-0039 :dma-0039-notifies :dma-0039-in :dma-0039-out :dma-0039-off-in)
    :mem-reads '(:color-mem) :mem-writes '(:host-mem)
    :closes :m2mf :forbids '(:batch) :cost 3 :role-rank 58)

  ;; 10. NV3062 / NV309E / NV308A / NV3089 2D surface & CPU-to-VRAM upload / blit engines
  (rsx-register-effect 'NV3062_SET_OBJECT
    :queue :2d :writes '(:object-3062) :forbids '(:batch) :cost 1 :initial '(#x313371C3) :role-rank 6)
  (rsx-register-effect 'NV309E_SET_OBJECT
    :queue :2d :writes '(:object-309e) :forbids '(:batch) :cost 1 :initial '(#x31337A73) :role-rank 6)
  (rsx-register-effect 'NV308A_SET_OBJECT
    :queue :2d :writes '(:object-308a) :forbids '(:batch) :cost 1 :initial '(#x31337808) :role-rank 6)
  (rsx-register-effect 'NV3089_SET_OBJECT
    :queue :2d :writes '(:object-3089) :forbids '(:batch) :cost 1 :initial '(#x313371C4) :role-rank 6)
  (dolist (m '(NV3062_SET_CONTEXT_DMA_NOTIFIES NV3062_SET_CONTEXT_DMA_IMAGE_SOURCE
               NV3062_SET_OFFSET_SOURCE NV3062_SET_CONTEXT_DMA_IMAGE_DESTIN NV3062_SET_OFFSET_DESTIN
               NV3062_SET_COLOR_FORMAT NV3062_SET_PITCH NV309E_SET_CONTEXT_DMA_NOTIFIES
               NV309E_SET_CONTEXT_DMA_IMAGE NV309E_SET_FORMAT NV309E_SET_OFFSET))
    (rsx-register-effect m :queue :2d :writes '(:surf-2d-dst) :forbids '(:batch) :cost 1 :role-rank 46))
  (dolist (m '(NV308A_SET_CONTEXT_DMA_NOTIFIES NV308A_POINT NV308A_SIZE_OUT NV308A_SIZE_IN
               NV308A_SET_COLOR_FORMAT NV308A_SET_OPERATION NV308A_SET_CONTEXT_SURFACE))
    (rsx-register-effect m :queue :2d :writes '(:cpu-img-cfg) :forbids '(:batch) :cost 1 :role-rank 48))
  (rsx-register-effect 'NV308A_COLOR
    :queue :2d :reads '(:surf-2d-dst :cpu-img-cfg) :mem-writes '(:fp-mem)
    :forbids '(:batch) :cost 3 :role-rank 58)
  (dolist (m '(NV3089_SET_CONTEXT_DMA_NOTIFIES NV3089_SET_CONTEXT_DMA_IMAGE NV3089_SET_CONTEXT_SURFACE
               NV3089_SET_COLOR_FORMAT NV3089_SET_OPERATION NV3089_CLIP_POINT NV3089_CLIP_SIZE
               NV3089_IMAGE_OUT_POINT NV3089_IMAGE_OUT_SIZE NV3089_DS_DX NV3089_DT_DY
               NV3089_IMAGE_IN_SIZE NV3089_IMAGE_IN_FORMAT NV3089_IMAGE_IN_OFFSET))
    (rsx-register-effect m :queue :2d :writes '(:blit-2d-cfg) :forbids '(:batch) :cost 1 :role-rank 48))
  (rsx-register-effect 'NV3089_IMAGE_IN
    :queue :2d :reads '(:surf-2d-dst :blit-2d-cfg) :mem-reads '(:color-mem) :mem-writes '(:texture-mem)
    :forbids '(:batch) :cost 3 :role-rank 58)

  ;; 11. NV406E channel sync & GCM display flips (flips clobber 3D state on PS3 hardware!)
  (rsx-register-effect 'NV406E_SET_CONTEXT_DMA_SEMAPHORE
    :queue :channel :writes '(:sem-406e-dma) :forbids '(:batch) :cost 2 :role-rank 12)
  (rsx-register-effect 'NV406E_SEMAPHORE_OFFSET
    :queue :channel :writes '(:sem-406e-offset) :forbids '(:batch) :cost 1 :role-rank 48)
  (rsx-register-effect 'NV406E_SEMAPHORE_ACQUIRE
    :queue :channel :reads '(:sem-406e-dma :sem-406e-offset) :mem-reads '(:label-mem)
    :drains '(:display :channel) :forbids '(:batch) :barrier-p nil :cost 26 :role-rank 88)
  (rsx-register-effect 'NV406E_SEMAPHORE_RELEASE
    :queue :channel :reads '(:sem-406e-dma :sem-406e-offset) :mem-writes '(:label-mem)
    :forbids '(:batch) :post-op t :cost 26 :role-rank 88)
  (rsx-register-effect 'NV406E_SET_REFERENCE
    :queue :channel :mem-writes '(:label-mem) :forbids '(:batch) :post-op t :cost 26 :role-rank 90)
  (rsx-register-effect 'NV4097_SET_SEMAPHORE_OFFSET
    :queue :3d :reads '(:object-3d) :writes '(:sem-4097-offset) :forbids '(:batch) :cost 1 :role-rank 48)

  (dolist (m '(GCM_FLIP_COMMAND GCM_FLIP_HEAD))
    (rsx-register-effect m
      :queue :display :mem-reads '(:color-mem) :forbids '(:batch)
      :clobbers *rsx-3d-state-resources* :cost 50 :role-rank 95))

  ;;; ---- RSX solver helpers over core's cmdplan -------------------------------------------------------

  (defun rsx-method-effects (name)
    "Declared effect specification for RSX method NAME (cmd-effect-spec in :rsx), plus body writes/reg-reads."
    (let ((spec (cmd-effect-of :rsx name))
          (m (rsx-find-method name)))
      (list :name (rmi-name m)
            :spec spec
            :gfx-writes (rmi-writes m)
            :reg-reads (rmi-reg-reads m))))

  (defun rsx-expand-packed-item (item)
    "Expand an incrementing multi-argument RSX-ASSEMBLE item (e.g. (NV4097_SET_CONTEXT_DMA_A v0 v1 ...))
     into individual per-method items so the effect solver can inspect and order each register write.
     Leaves single-word items, arrayed multi-word writes (like SET_TRANSFORM_PROGRAM), :ni, :external-write,
     and tagged ops intact."
    (if (or (cmd-tagged-p item) (not (consp item)) (keywordp (car item)))
        (list item)
        (let* ((head (cmd-item-head item))
               (idx (cmd-item-index item))
               (args (cmd-item-args item))
               (m (rsx-find-method head nil)))
          (if (or (null m) (<= (length args) 1) (> (rmi-count m) 1))
              (list item)
              (let ((base (+ (rmi-base m) (* (or idx 0) (rmi-stride m))))
                    (out nil))
                (loop for a in args for k from 0 do
                  (let ((at (+ base (* 4 k))))
                    (multiple-value-bind (m2 i2) (rsx-method-at at)
                      (push (if (and m2 (> (rmi-count m2) 1))
                                (list (list (rmi-name m2) i2) a)
                                (list (if m2 (rmi-name m2) at) a))
                            out))))
                (nreverse out))))))

  (defun rsx-expand-items (items)
    (loop for it in items append (rsx-expand-packed-item it)))

  (defun rsx-fill-fp-reloads (items initial-fp)
    "Replace any synthesized (NV4097_SET_SHADER_PROGRAM :rsx-reload-fp) with the last bound FP word."
    (let ((fp initial-fp) (out nil))
      (dolist (it items (values (nreverse out) fp))
        (let ((head (cmd-item-head it)) (args (cmd-item-args it)))
          (cond
            ((and head (string= (symbol-name head) "NV4097_SET_SHADER_PROGRAM")
                  (eq (first args) :rsx-reload-fp))
             (unless fp
               (error "rsx-plan: cannot reload fragment program cache without a prior NV4097_SET_SHADER_PROGRAM"))
             (push (list 'NV4097_SET_SHADER_PROGRAM fp) out))
            ((and head (string= (symbol-name head) "NV4097_SET_SHADER_PROGRAM"))
             (setq fp (first args))
             (push it out))
            (t (push it out)))))))

  (defun rsx-nv0039-domains (dma-in dma-out)
    "Derive NV0039_BUFFER_NOTIFY memory read/write domains from DMA handles (#xFEED0000 local, #xFEED0001 main).
     -> (values mem-reads mem-writes) or (values nil nil) when unknown."
    (let ((in-local (eql dma-in #xFEED0000))
          (in-main  (eql dma-in #xFEED0001))
          (out-local (eql dma-out #xFEED0000))
          (out-main  (eql dma-out #xFEED0001)))
      (cond
        ((and in-local out-main)  (values '(:color-mem) '(:host-mem)))
        ((and in-main out-local)  (values '(:host-mem) '(:color-mem :depth-mem :texture-mem :vertex-mem :fp-mem)))
        ((and in-local out-local) (values '(:color-mem :texture-mem) '(:color-mem :depth-mem :texture-mem :vertex-mem :fp-mem)))
        ((and in-main out-main)   (values '(:host-mem) '(:host-mem)))
        (t (values nil nil)))))

  (defun rsx-draw-item-p (item)
    "T when ITEM commits a 3D draw."
    (let* ((h (cmd-item-head item))
           (nm (and h (symbol-name h))))
      (and nm
           (or (string= nm "NV4097_DRAW_ARRAYS")
               (string= nm "NV4097_DRAW_INDEX_ARRAY")
               (string= nm "NV4097_INLINE_ARRAY")
               (string= nm "NV4097_ARRAY_ELEMENT16")
               (string= nm "NV4097_ARRAY_ELEMENT32")
               (and (> (length nm) 22)
                    (string= (subseq nm 0 22) "NV4097_SET_VERTEX_DATA")
                    (search "_M" nm :start2 (- (length nm) 2))
                    (= (rsx-immediate-attr-index h (cmd-item-index item)) 0))))))

  (defun rsx-make-rng (range off-w sz-w)
    "Attach the missing-word hints OFF-W and SZ-W recorded when RANGE was bound."
    (list :rng range off-w sz-w))

  (defun rsx-rng-range (x)
    "Extract the raw (base . size-or-nil) / :unknown byte range from an :RNG entry or bare range."
    (if (and (consp x) (eq (car x) :rng)) (second x) x))

  (defun rsx-rng-off-word (x fallback)
    "Extract the offset-word hint from an :RNG entry, or FALLBACK."
    (if (and (consp x) (eq (car x) :rng)) (third x) fallback))

  (defun rsx-rng-sz-word (x fallback)
    "Extract the size-word hint from an :RNG entry, or FALLBACK."
    (if (and (consp x) (eq (car x) :rng)) (fourth x) fallback))

  (defun rsx-range-overlap-state (a b)
    "Classify byte-range overlap between A and B as :overlap, :disjoint, or :unknown.
     Each may be an :RNG entry, (base . size-or-nil), a bare integer base, or :unknown.
     Returns :unknown when the lower-base range has no known byte size (cannot disprove overlap)."
    (let* ((ra (rsx-rng-range a))
           (rb (rsx-rng-range b))
           (a-base (if (consp ra) (car ra) ra))
           (a-sz   (if (consp ra) (cdr ra) nil))
           (b-base (if (consp rb) (car rb) rb))
           (b-sz   (if (consp rb) (cdr rb) nil)))
      (cond
        ((or (not (integerp a-base)) (not (integerp b-base))) :unknown)
        ((= a-base b-base) :overlap)
        ((< a-base b-base)
         (if (and (integerp a-sz) (> a-sz 0))
             (if (< b-base (+ a-base a-sz)) :overlap :disjoint)
             :unknown))
        (t
         (if (and (integerp b-sz) (> b-sz 0))
             (if (< a-base (+ b-base b-sz)) :overlap :disjoint)
             :unknown)))))

  (defun rsx-range-overlaps-p (a b)
    "T when byte ranges A and B are proven to overlap."
    (eq (rsx-range-overlap-state a b) :overlap))

  (defun rsx-range-may-overlap-p (a b)
    "T when byte ranges A and B cannot be proven disjoint (:overlap or :unknown)."
    (not (eq (rsx-range-overlap-state a b) :disjoint)))

  (defun rsx-range-unknown-facts (a-res a-rng a-off-w a-sz-w b-res b-rng b-off-w b-sz-w)
    "When (RSX-RANGE-OVERLAP-STATE A-RNG B-RNG) is :UNKNOWN, return a list of (resource missing-word)
     pairs naming each missing offset or size word that prevented proving disjointness.
     Prefers the missing-word hints captured inside :RNG entries when those entries were recorded."
    (let* ((ra (rsx-rng-range a-rng))
           (rb (rsx-rng-range b-rng))
           (a-ow (rsx-rng-off-word a-rng a-off-w))
           (a-sw (rsx-rng-sz-word a-rng a-sz-w))
           (b-ow (rsx-rng-off-word b-rng b-off-w))
           (b-sw (rsx-rng-sz-word b-rng b-sz-w))
           (a-base (if (consp ra) (car ra) ra))
           (a-sz   (if (consp ra) (cdr ra) nil))
           (b-base (if (consp rb) (car rb) rb))
           (b-sz   (if (consp rb) (cdr rb) nil))
           (out nil))
      (unless (integerp a-base) (push (list a-res a-ow) out))
      (unless (integerp b-base) (push (list b-res b-ow) out))
      (when (and (integerp a-base) (integerp b-base))
        (cond
          ((and (< a-base b-base) (not (and (integerp a-sz) (> a-sz 0))))
           (push (list a-res a-sw) out))
          ((and (< b-base a-base) (not (and (integerp b-sz) (> b-sz 0))))
           (push (list b-res b-sw) out))))
      (nreverse out)))

  (defun rsx-color-slot-words (surf-target slot surf-clip-v)
    "Return (values offset-word size-word) for colour target SLOT (0..3) given SURF-TARGET and SURF-CLIP-V."
    (let ((off-w (if (not (integerp surf-target))
                     'NV4097_SET_SURFACE_COLOR_TARGET
                     (case slot
                       (0 'NV4097_SET_SURFACE_COLOR_AOFFSET)
                       (1 'NV4097_SET_SURFACE_COLOR_BOFFSET)
                       (2 'NV4097_SET_SURFACE_COLOR_COFFSET)
                       (3 'NV4097_SET_SURFACE_COLOR_DOFFSET)
                       (otherwise 'NV4097_SET_SURFACE_COLOR_AOFFSET))))
          (sz-w (if (null surf-clip-v)
                    'NV4097_SET_SURFACE_CLIP_VERTICAL
                    (case slot
                      (0 'NV4097_SET_SURFACE_PITCH_A)
                      (1 'NV4097_SET_SURFACE_PITCH_B)
                      (2 'NV4097_SET_SURFACE_PITCH_C)
                      (3 'NV4097_SET_SURFACE_PITCH_D)
                      (otherwise 'NV4097_SET_SURFACE_PITCH_A)))))
      (values off-w sz-w)))

  (defun rsx-tex-missing-words (tu)
    "Return (values offset-word size-word) for texture unit keyword TU (:tex-N or :vtex-N)."
    (if (and (symbolp tu) (>= (length (symbol-name tu)) 4)
             (string= (subseq (symbol-name tu) 0 4) "VTEX"))
        (values 'NV4097_SET_VERTEX_TEXTURE_OFFSET 'NV4097_SET_VERTEX_TEXTURE_IMAGE_RECT)
        (values 'NV4097_SET_TEXTURE_OFFSET 'NV4097_SET_TEXTURE_IMAGE_RECT)))

  (defun rsx-nv0039-byte-span (pitch line-len line-cnt)
    "Conservative byte span of an NV0039 DMA transfer from PITCH, LINE_LENGTH_IN, and LINE_COUNT, or NIL."
    (when (and (integerp line-len) (> line-len 0) (integerp line-cnt) (> line-cnt 0))
      (if (= line-cnt 1)
          line-len
          (when (and (integerp pitch) (> pitch 0))
            (+ (* pitch (- line-cnt 1)) line-len)))))

  (defun rsx-texture-byte-span (rect ctrl3 fmt)
    "Conservative byte size of a fragment or vertex texture from IMAGE_RECT, CONTROL3, and FORMAT
     (deriving block dimensions from core's *TEXFMT-CODES*), or NIL when dimensions are unknown."
    (let* ((w (and (integerp rect) (max 1 (ldb (byte 16 16) rect))))
           (h (and (integerp rect) (max 1 (ldb (byte 16 0) rect))))
           (pitch (and (integerp ctrl3) (ldb (byte 20 0) ctrl3)))
           (depth (if (integerp ctrl3) (max 1 (ldb (byte 12 20) ctrl3)) 1))
           (fbyte (and (integerp fmt) (ldb (byte 8 8) fmt)))
           (fcode (and fbyte (rsx-texture-format-code fbyte)))
           (tf (and fcode (> fcode 0) (gethash fcode core::*texfmt-codes*)))
           (blk (and tf (core::tf-block tf)))
           (bw (if blk (first blk) 1))
           (bh (if blk (second blk) 1))
           (bpb (if blk (third blk) 4))
           (dxt-packed (and fcode (<= #x10086 fcode #x10088) (not (logbitp 5 fbyte))))
           (dim (if (integerp fmt) (ldb (byte 4 4) fmt) 2))
           (cube (and (integerp fmt) (logbitp 2 fmt)))
           (levels (if (integerp fmt) (max 1 (ldb (byte 16 16) fmt)) 1))
           (eff-h (if (and h (= dim 1)) 1 h))
           (slice (cond
                    ((and pitch (> pitch 0) eff-h (not dxt-packed))
                     (* pitch eff-h))
                    ((and w eff-h)
                     (* (ceiling w bw) (ceiling eff-h bh) bpb))
                    (t nil))))
      (when slice
        (* slice (if (= dim 3) depth 1) (if cube 6 1) (if (> levels 1) 2 1)))))

  (defun rsx-surface-byte-span (pitch clip-v)
    "Byte span of a colour or depth surface from PITCH and SET_SURFACE_CLIP_VERTICAL, or NIL."
    (when (and (integerp pitch) (> pitch 0) (integerp clip-v))
      (let* ((y (logand clip-v #xFFFF))
             (h (ash clip-v -16))
             (rows (+ y h)))
        (when (> rows 0) (* pitch rows)))))

  (defun rsx-active-color-entries (surf-target surf-color surf-pitches surf-clip-v)
    "List of :RNG entries for currently active colour render targets (A..D), each recording the
     slot's exact missing offset and size words."
    (let ((tgt (or surf-target 1)))
      (if (not (integerp tgt))
          (multiple-value-bind (off-w sz-w) (rsx-color-slot-words tgt 0 surf-clip-v)
            (list (rsx-make-rng :unknown off-w sz-w)))
          (let ((slots (cond ((= tgt 0) nil)
                             ((= tgt 1) '(0))
                             ((= tgt 2) '(1))
                             ((= tgt #x13) '(0 1))
                             ((= tgt #x17) '(0 1 2))
                             ((= tgt #x1F) '(0 1 2 3))
                             (t '(0))))
                (out nil))
            (dolist (s slots (nreverse out))
              (let ((off (cdr (assoc s surf-color)))
                    (pitch (cdr (assoc s surf-pitches))))
                (multiple-value-bind (off-w sz-w) (rsx-color-slot-words tgt s surf-clip-v)
                  (push (rsx-make-rng
                         (if (integerp off) (cons off (rsx-surface-byte-span pitch surf-clip-v)) :unknown)
                         off-w sz-w)
                        out))))))))

  (defun rsx-depth-entry (surf-zeta surf-pitch-z surf-clip-v)
    "Depth surface :RNG entry recording the missing depth offset/size words."
    (rsx-make-rng
     (if (integerp surf-zeta)
         (cons surf-zeta (rsx-surface-byte-span surf-pitch-z surf-clip-v))
         :unknown)
     'NV4097_SET_SURFACE_ZETA_OFFSET
     (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_Z)))

  (defparameter *rsx-write-only-state-resources*
    '(:batch-topology :dma-0039-cfg
      :object-3062 :object-309e :object-308a :object-3089)
    "RSX state resources written by methods whose consumer is implicit or optional.")

  (defun rsx-check-effect-completeness ()
    "Verify every state resource written by a registered :rsx method is read by at least one registered
     method, read dynamically (draws via *RSX-OPTIONAL-RASTER-STATE-RESOURCES* / texture / vertex-texture /
     VP constants / immediate attributes; CLEAR_SURFACE via :clear-color / :clear-zstencil), or explicitly
     listed in *RSX-WRITE-ONLY-STATE-RESOURCES*. Returns NIL when complete, or a list of unread state keywords."
    (let ((written (make-hash-table :test #'equal))
          (read (make-hash-table :test #'equal)))
      (dolist (spec (cmd-effects-of :rsx))
        (dolist (w (core::ces-writes spec)) (setf (gethash w written) t))
        (dolist (r (core::ces-reads spec)) (setf (gethash r read) t)))
      (dolist (r (append *rsx-optional-raster-state-resources*
                         *rsx-write-only-state-resources*
                         '(:clear-color :clear-zstencil :clear-rect-h :clear-rect-v :vp-consts :vtx-attr
                           :tex-0 :tex-1 :tex-2 :tex-3 :tex-4 :tex-5 :tex-6 :tex-7
                           :tex-8 :tex-9 :tex-10 :tex-11 :tex-12 :tex-13 :tex-14 :tex-15
                           :vtex-0 :vtex-1 :vtex-2 :vtex-3)))
        (setf (gethash r read) t))
      (let ((unread nil))
        (maphash (lambda (w _) (declare (ignore _))
                   (unless (gethash w read) (push w unread)))
                 written)
        (sort unread #'string< :key #'symbol-name))))

  (defun rsx-annotate-stage-draws (items ctx &key (verify-p nil) (insert-barriers t))
    "Sequential per-item RSX effect annotation over ITEMS starting from CTX's persisted props.
     Tracks per-position NV0039 DMA handles/offsets, depth-test/depth-mask, blend-enable, active fragment
     and vertex texture units/offsets/spans, VP constants, bound colour (A..D) and depth surface offsets/spans,
     dirty ROP state, and render-to-texture aliasing.
     When VERIFY-P is true, performs zero scrambled lookahead and attaches :verify-error on refusal cases
     instead of raising, so RSX-VERIFY-ORDER judges the exact same annotated stream as RSX-PLAN-ORDER."
    (let* ((isa (cmd-isa :rsx))
           (props (copy-list (core::cmd-ctx-props ctx)))
           (tex-units (copy-list (getf props :tex-units)))
           (tex-offsets (mapcar (lambda (p) (cons (car p) (cdr p))) (getf props :tex-offsets)))
           (tex-rects (mapcar (lambda (p) (cons (car p) (cdr p))) (getf props :tex-rects)))
           (tex-ctrl3 (mapcar (lambda (p) (cons (car p) (cdr p))) (getf props :tex-ctrl3)))
           (tex-formats (mapcar (lambda (p) (cons (car p) (cdr p))) (getf props :tex-formats)))
           (has-vp-c (or (getf props :vp-consts-active)
                         (member :vp-consts (cmd-ctx-known ctx))))
           (depth-test (or (getf props :depth-test-state) :unset))
           (depth-mask (or (getf props :depth-mask-state) :unset))
           (stencil-test (or (getf props :stencil-test-state) :unset))
           (two-sided-stencil (getf props :two-sided-stencil-active))
           (stencil-mask (or (getf props :stencil-mask-state) :unset))
           (back-stencil-mask (or (getf props :back-stencil-mask-state) :unset))
           (has-blend (getf props :blend-active))
           (dma-in (getf props :dma-0039-in-val))
           (dma-out (getf props :dma-0039-out-val))
           (nv0039-off-in (getf props :nv0039-off-in))
           (nv0039-off-out (getf props :nv0039-off-out))
           (nv0039-pitch-in (getf props :nv0039-pitch-in))
           (nv0039-pitch-out (getf props :nv0039-pitch-out))
           (nv0039-line-len (getf props :nv0039-line-len))
           (nv0039-line-cnt (getf props :nv0039-line-cnt))
           (surf-target (or (getf props :surf-target) 1))
           (surf-color (mapcar (lambda (p) (cons (car p) (cdr p))) (getf props :surf-color)))
           (surf-zeta (getf props :surf-zeta))
           (surf-pitches (mapcar (lambda (p) (cons (car p) (cdr p))) (getf props :surf-pitches)))
           (surf-pitch-z (getf props :surf-pitch-z))
           (surf-clip-v (getf props :surf-clip-v))
           (drawn-color (copy-list (getf props :drawn-color)))
           (drawn-depth (copy-list (getf props :drawn-depth)))
           (dirty-color (copy-list (getf props :dirty-color)))
           (dirty-depth (copy-list (getf props :dirty-depth)))
           (stage-dirty-color (copy-list (getf props :dirty-color)))
           (stage-dirty-depth (copy-list (getf props :dirty-depth)))
           (rt-tex-stale (copy-list (getf props :rt-tex-stale)))
           (main-tex-stale (copy-list (getf props :main-tex-stale)))
           ;; Stage-local only: what an earlier stage sampled cannot be reordered after this stage.
           (sampled-tex nil)
           (copied-in-local (copy-list (getf props :copied-in-local)))
           (assumptions nil)
           (vtx-attr-seen nil)
           ;; Stage-level counts ONLY for single-op scrambled fallback (planner mode) & optional raster reads
           (n-notify 0) (n-dma-in 0) (n-dma-out 0) (only-dma-in nil) (only-dma-out nil)
           (n-off-in 0) (only-off-in nil)
           (n-draws 0) (only-vtx-attr nil) (only-surf-a nil) (n-surf-a 0)
           (stage-opt-reads nil)
           (stage-clear-rect-reads nil)
           (pre-draw-tex-units nil)
           (mid-tex-units nil)
           (mid-vtex-units nil)
           (seen-draw-prescan nil)
           (out nil))
      (dolist (it items)
        (unless (and (consp it) (eq (car it) :external-write))
          (let* ((h (cmd-item-head it))
                 (nm (and h (not (keywordp h)) (symbol-name h)))
                 (a (cmd-item-args it))
                 (idx (cmd-item-index it)))
            (when nm
              (when (rsx-draw-item-p it) (incf n-draws) (setq seen-draw-prescan t))
              (cond
                ((string= nm "NV0039_BUFFER_NOTIFY") (incf n-notify))
                ((string= nm "NV0039_SET_CONTEXT_DMA_BUFFER_IN")
                 (incf n-dma-in) (when (integerp (first a)) (setq only-dma-in (first a))))
                ((string= nm "NV0039_SET_CONTEXT_DMA_BUFFER_OUT")
                 (incf n-dma-out) (when (integerp (first a)) (setq only-dma-out (first a))))
                ((string= nm "NV0039_OFFSET_IN")
                 (incf n-off-in) (when (integerp (first a)) (setq only-off-in (first a))))
                ((string= nm "NV4097_SET_SURFACE_COLOR_AOFFSET")
                 (incf n-surf-a) (when (integerp (first a)) (setq only-surf-a (first a))))
                ((and (not verify-p) (string= nm "NV4097_SET_CLEAR_RECT_HORIZONTAL"))
                 (pushnew :clear-rect-h stage-clear-rect-reads))
                ((and (not verify-p) (string= nm "NV4097_SET_CLEAR_RECT_VERTICAL"))
                 (pushnew :clear-rect-v stage-clear-rect-reads))
                ((and (not verify-p) (search "SET_VERTEX_TEXTURE_" nm))
                 (let* ((u (logand (or idx 0) 3))
                        (uk (rsx-vtex-unit-key u)))
                   (pushnew uk stage-opt-reads)
                   (if seen-draw-prescan
                       (unless (or (member uk tex-units) (member uk pre-draw-tex-units))
                         (pushnew u mid-vtex-units))
                       (pushnew uk pre-draw-tex-units))))
                ((and (not verify-p) (search "SET_TEXTURE_" nm))
                 (let* ((u (logand (or idx 0) 15))
                        (uk (rsx-tex-unit-key u)))
                   (pushnew uk stage-opt-reads)
                   (if seen-draw-prescan
                       (unless (or (member uk tex-units) (member uk pre-draw-tex-units))
                         (pushnew u mid-tex-units))
                       (pushnew uk pre-draw-tex-units))))
                ((and (> (length nm) 22)
                      (string= (subseq nm 0 22) "NV4097_SET_VERTEX_DATA")
                      (search "_M" nm :start2 (- (length nm) 2))
                      (/= (rsx-immediate-attr-index h idx) 0))
                 (setq only-vtx-attr t)))
              ;; In planner mode, any optional raster state written in-stage is read by draws so mid-stage edits never hoist
              (when (not verify-p)
                (let ((spec (and (not (keywordp h)) (cmd-effect-of :rsx h))))
                  (when spec
                    (dolist (w (core::ces-writes spec))
                      (when (member w *rsx-optional-raster-state-resources*)
                        (pushnew w stage-opt-reads))))))))))
      ;; If a fragment or vertex texture unit is bound AFTER an earlier draw in a multi-draw stage, emit
      ;; neutral disable before the first draw so mid-stage texture binds never hoist before draw 1.
      (when (and (not verify-p) (> n-draws 1) mid-tex-units)
        (dolist (u (nreverse mid-tex-units))
          (push (list (list 'NV4097_SET_TEXTURE_CONTROL0 u) 0) out)))
      (when (and (not verify-p) (> n-draws 1) mid-vtex-units)
        (dolist (u (nreverse mid-vtex-units))
          (push (list (list 'NV4097_SET_VERTEX_TEXTURE_CONTROL0 u) 0) out)))
      ;; Single sequential forward walk over ITEMS
      (dolist (it items)
        (if (and (consp it) (eq (car it) :external-write))
            (push it out)
            (let* ((h (cmd-item-head it))
                   (nm (and h (not (keywordp h)) (symbol-name h)))
                   (a (cmd-item-args it))
                   (idx (cmd-item-index it)))
              ;; Update sequential tracking for state/setup commands before checking ops
              (when nm
                (cond
                  ((string= nm "NV0039_SET_CONTEXT_DMA_BUFFER_IN")
                   (setq dma-in (if (integerp (first a)) (first a) :unknown)))
                  ((string= nm "NV0039_SET_CONTEXT_DMA_BUFFER_OUT")
                   (setq dma-out (if (integerp (first a)) (first a) :unknown)))
                  ((string= nm "NV0039_OFFSET_IN")
                   (setq nv0039-off-in (if (integerp (first a)) (first a) :unknown)))
                  ((string= nm "NV0039_OFFSET_OUT")
                   (setq nv0039-off-out (if (integerp (first a)) (first a) :unknown)))
                  ((string= nm "NV0039_PITCH_IN")
                   (setq nv0039-pitch-in (if (integerp (first a)) (first a) nil)))
                  ((string= nm "NV0039_PITCH_OUT")
                   (setq nv0039-pitch-out (if (integerp (first a)) (first a) nil)))
                  ((string= nm "NV0039_LINE_LENGTH_IN")
                   (setq nv0039-line-len (if (integerp (first a)) (first a) nil)))
                  ((string= nm "NV0039_LINE_COUNT")
                   (setq nv0039-line-cnt (if (integerp (first a)) (first a) nil)))
                  ((string= nm "NV4097_SET_DEPTH_TEST_ENABLE")
                   (setq depth-test (if (and (integerp (first a)) (= (first a) 0)) :off :on)))
                  ((string= nm "NV4097_SET_DEPTH_MASK")
                   (setq depth-mask (if (and (integerp (first a)) (= (first a) 0)) :off :on)))
                  ((string= nm "NV4097_SET_STENCIL_TEST_ENABLE")
                   (setq stencil-test (if (and (integerp (first a)) (= (first a) 0)) :off :on)))
                  ((string= nm "NV4097_SET_TWO_SIDED_STENCIL_TEST_ENABLE")
                   (setq two-sided-stencil (not (and (integerp (first a)) (= (first a) 0)))))
                  ((string= nm "NV4097_SET_STENCIL_MASK")
                   (setq stencil-mask (if (and (integerp (first a)) (= (logand (first a) #xFF) 0)) :off :on)))
                  ((string= nm "NV4097_SET_BACK_STENCIL_MASK")
                   (setq back-stencil-mask (if (and (integerp (first a)) (= (logand (first a) #xFF) 0)) :off :on)))
                  ((string= nm "NV4097_SET_BLEND_ENABLE")
                   (setq has-blend (not (and (integerp (first a)) (= (first a) 0)))))
                  ((string= nm "NV4097_SET_TRANSFORM_CONSTANT")
                   (setq has-vp-c t))
                  ((string= nm "NV4097_SET_SURFACE_COLOR_TARGET")
                   (setq surf-target (if (integerp (first a)) (first a) :unknown)))
                  ((string= nm "NV4097_SET_SURFACE_PITCH_A")
                   (let ((v (if (integerp (first a)) (first a) nil)))
                     (setq surf-pitches (cons (cons 0 v) (remove 0 surf-pitches :key #'car)))))
                  ((string= nm "NV4097_SET_SURFACE_PITCH_B")
                   (let ((v (if (integerp (first a)) (first a) nil)))
                     (setq surf-pitches (cons (cons 1 v) (remove 1 surf-pitches :key #'car)))))
                  ((string= nm "NV4097_SET_SURFACE_PITCH_C")
                   (let ((v (if (integerp (first a)) (first a) nil)))
                     (setq surf-pitches (cons (cons 2 v) (remove 2 surf-pitches :key #'car)))))
                  ((string= nm "NV4097_SET_SURFACE_PITCH_D")
                   (let ((v (if (integerp (first a)) (first a) nil)))
                     (setq surf-pitches (cons (cons 3 v) (remove 3 surf-pitches :key #'car)))))
                  ((string= nm "NV4097_SET_SURFACE_PITCH_Z")
                   (setq surf-pitch-z (if (integerp (first a)) (first a) nil)))
                  ((string= nm "NV4097_SET_SURFACE_CLIP_VERTICAL")
                   (setq surf-clip-v (if (integerp (first a)) (first a) nil)))
                  ((string= nm "NV4097_SET_SURFACE_COLOR_AOFFSET")
                   (let ((v (if (integerp (first a)) (first a) :unknown)))
                     (setq surf-color (cons (cons 0 v) (remove 0 surf-color :key #'car)))))
                  ((string= nm "NV4097_SET_SURFACE_COLOR_BOFFSET")
                   (let ((v (if (integerp (first a)) (first a) :unknown)))
                     (setq surf-color (cons (cons 1 v) (remove 1 surf-color :key #'car)))))
                  ((string= nm "NV4097_SET_SURFACE_COLOR_COFFSET")
                   (let ((v (if (integerp (first a)) (first a) :unknown)))
                     (setq surf-color (cons (cons 2 v) (remove 2 surf-color :key #'car)))))
                  ((string= nm "NV4097_SET_SURFACE_COLOR_DOFFSET")
                   (let ((v (if (integerp (first a)) (first a) :unknown)))
                     (setq surf-color (cons (cons 3 v) (remove 3 surf-color :key #'car)))))
                  ((string= nm "NV4097_SET_SURFACE_ZETA_OFFSET")
                   (setq surf-zeta (if (integerp (first a)) (first a) :unknown)))
                  ((or (string= nm "NV4097_SET_TEXTURE_OFFSET")
                       (string= nm "NV4097_SET_VERTEX_TEXTURE_OFFSET"))
                   (let ((uk (if (search "VERTEX_TEXTURE" nm)
                                 (rsx-vtex-unit-key (or idx 0))
                                 (rsx-tex-unit-key (or idx 0))))
                         (v (if (integerp (first a)) (first a) :unknown)))
                     (pushnew uk tex-units)
                     (setq tex-offsets (cons (cons uk v) (remove uk tex-offsets :key #'car)))))
                  ((or (string= nm "NV4097_SET_TEXTURE_CONTROL0")
                       (string= nm "NV4097_SET_VERTEX_TEXTURE_CONTROL0"))
                   (let ((uk (if (search "VERTEX_TEXTURE" nm)
                                 (rsx-vtex-unit-key (or idx 0))
                                 (rsx-tex-unit-key (or idx 0)))))
                     (if (and (integerp (first a)) (= (logand (first a) #x80000000) 0))
                         (setq tex-units (remove uk tex-units))
                         (pushnew uk tex-units))))
                  ((or (string= nm "NV4097_SET_TEXTURE_IMAGE_RECT")
                       (string= nm "NV4097_SET_VERTEX_TEXTURE_IMAGE_RECT"))
                   (let ((uk (if (search "VERTEX_TEXTURE" nm)
                                 (rsx-vtex-unit-key (or idx 0))
                                 (rsx-tex-unit-key (or idx 0))))
                         (v (if (integerp (first a)) (first a) nil)))
                     (pushnew uk tex-units)
                     (setq tex-rects (cons (cons uk v) (remove uk tex-rects :key #'car)))))
                  ((or (string= nm "NV4097_SET_TEXTURE_CONTROL3")
                       (string= nm "NV4097_SET_VERTEX_TEXTURE_CONTROL3"))
                   (let ((uk (if (search "VERTEX_TEXTURE" nm)
                                 (rsx-vtex-unit-key (or idx 0))
                                 (rsx-tex-unit-key (or idx 0))))
                         (v (if (integerp (first a)) (first a) nil)))
                     (pushnew uk tex-units)
                     (setq tex-ctrl3 (cons (cons uk v) (remove uk tex-ctrl3 :key #'car)))))
                  ((or (string= nm "NV4097_SET_TEXTURE_FORMAT")
                       (string= nm "NV4097_SET_VERTEX_TEXTURE_FORMAT"))
                   (let ((uk (if (search "VERTEX_TEXTURE" nm)
                                 (rsx-vtex-unit-key (or idx 0))
                                 (rsx-tex-unit-key (or idx 0))))
                         (v (if (integerp (first a)) (first a) nil)))
                     (pushnew uk tex-units)
                     (setq tex-formats (cons (cons uk v) (remove uk tex-formats :key #'car)))))
                  ((search "SET_VERTEX_TEXTURE_" nm)
                   (pushnew (rsx-vtex-unit-key (or idx 0)) tex-units))
                  ((search "SET_TEXTURE_" nm)
                   (pushnew (rsx-tex-unit-key (or idx 0)) tex-units))
                  ((and (> (length nm) 22)
                        (string= (subseq nm 0 22) "NV4097_SET_VERTEX_DATA")
                        (search "_M" nm :start2 (- (length nm) 2))
                        (/= (rsx-immediate-attr-index h idx) 0))
                   (setq vtx-attr-seen t))
                  ((or (string= nm "NV4097_WAIT_FOR_IDLE")
                       (string= nm "NV4097_BACK_END_WRITE_SEMAPHORE_RELEASE"))
                   ;; In planner mode, leave copied-in-local intact so a later clear/draw still observes copy WAR,
                   ;; and leave stage-dirty-color/depth intact so a caller's own wait cannot move after an aliasing clear.
                   ;; In verify mode (settled order), NV4097_WAIT_FOR_IDLE drains :dma so copied-in-local clears
                   ;; (not BACK_END_WRITE_SEMAPHORE_RELEASE, which does not drain :dma).
                   (setq dirty-color nil dirty-depth nil)
                   (when (and verify-p (string= nm "NV4097_WAIT_FOR_IDLE"))
                     (setq copied-in-local nil)))
                  ((string= nm "NV4097_ZCULL_SYNC")
                   (setq dirty-depth nil))
                  ((string= nm "NV4097_INVALIDATE_L2")
                   ;; Invalidating L2 clears main-memory copy staleness and already-flushed targets;
                   ;; surfaces still sitting in dirty ROP write caches remain stale until flushed and invalidated.
                   (setq rt-tex-stale
                         (remove-if-not (lambda (e)
                                          (or (member e dirty-color :test #'equal)
                                              (member e dirty-depth :test #'equal)))
                                        rt-tex-stale)
                         main-tex-stale nil))
                  ((member nm '("GCM_FLIP_COMMAND" "GCM_FLIP_HEAD") :test #'string=)
                   ;; A flip clobbers 3D register state, NOT dirty depth/L2 caches or in-flight DMA.
                   ;; In planner mode with barrier insertion, a dirty colour cache causes cmdplan to emit
                   ;; WAIT_FOR_IDLE before the flip (which flushes ROP caches, leaving copied-in-local and :tex-l2 stale).
                   (when (and (not verify-p) insert-barriers dirty-color)
                     (setq dirty-color nil dirty-depth nil
                           stage-dirty-color nil stage-dirty-depth nil))
                   (setq tex-units nil tex-offsets nil tex-rects nil tex-ctrl3 nil tex-formats nil
                         has-vp-c nil depth-test :unset depth-mask :unset
                         stencil-test :unset two-sided-stencil nil
                         stencil-mask :unset back-stencil-mask :unset has-blend nil
                         surf-target 1 surf-color nil surf-zeta nil surf-pitches nil surf-pitch-z nil surf-clip-v nil))))
              ;; Annotate active ops (NV0039_BUFFER_NOTIFY, CLEAR_SURFACE, draws) at their exact position
              (cond
                ((and nm (not (cmd-tagged-p it)) (string= nm "NV0039_BUFFER_NOTIFY"))
                 (let* ((cur-in (or dma-in (and (not verify-p) (= n-notify 1) (= n-dma-in 1) only-dma-in)))
                        (cur-out (or dma-out (and (not verify-p) (= n-notify 1) (= n-dma-out 1) only-dma-out)))
                        (cur-off-in (or nv0039-off-in (and (not verify-p) (= n-notify 1) (= n-off-in 1) only-off-in))))
                   (multiple-value-bind (mr mw) (rsx-nv0039-domains cur-in cur-out)
                     (cond
                       ((and (null mr) (null mw))
                        (if verify-p
                            (push (cmd-tagged it :verify-error (list :unknown-nv0039-dma cur-in cur-out)) out)
                            (cmdplan-refuse "rsx-plan: untagged NV0039_BUFFER_NOTIFY with unknown DMA handles (in=~S out=~S); bind NV0039_SET_CONTEXT_DMA_BUFFER_IN/OUT or tag with cmd-tagged"
                                            cur-in cur-out)))
                       (t
                        ;; Check local GDDR3 source against both currently bound and previously drawn colour/depth surfaces.
                        ;; Everything except :disjoint is treated conservatively as overlapping; keep :color-mem whenever
                        ;; colour aliasing cannot be disproved so copies from a surface that is both colour and zeta read both.
                        (let* ((mr2 (copy-list mr))
                               (in-span (rsx-nv0039-byte-span nv0039-pitch-in nv0039-line-len nv0039-line-cnt))
                               (in-sz-w (cond ((null nv0039-line-len) 'NV0039_LINE_LENGTH_IN)
                                              ((null nv0039-line-cnt) 'NV0039_LINE_COUNT)
                                              (t 'NV0039_PITCH_IN)))
                               (in-range (rsx-make-rng (if (integerp cur-off-in) (cons cur-off-in in-span) :unknown)
                                                       'NV0039_OFFSET_IN in-sz-w))
                               (c-off-w (if (integerp surf-target) 'NV4097_SET_SURFACE_COLOR_AOFFSET 'NV4097_SET_SURFACE_COLOR_TARGET))
                               (c-sz-w (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_A))
                               (z-sz-w (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_Z))
                               (active-cs (and surf-color (rsx-active-color-entries surf-target surf-color surf-pitches surf-clip-v)))
                               (all-cs (or drawn-color active-cs))
                               (ze (and surf-zeta (rsx-depth-entry surf-zeta surf-pitch-z surf-clip-v)))
                               (all-ds (or drawn-depth
                                           (and ze (member :rop-depth (cmd-ctx-dirty ctx)) (list ze)))))
                          (when (eql cur-out #xFEED0000)
                            (unless (integerp nv0039-off-out)
                              (pushnew '(:nv0039-out NV0039_OFFSET_OUT) assumptions :test #'equal))
                            (unless (rsx-nv0039-byte-span nv0039-pitch-out nv0039-line-len nv0039-line-cnt)
                              (pushnew (list :nv0039-out (cond ((null nv0039-line-len) 'NV0039_LINE_LENGTH_IN)
                                                               ((null nv0039-line-cnt) 'NV0039_LINE_COUNT)
                                                               (t 'NV0039_PITCH_OUT)))
                                       assumptions :test #'equal)))
                          (when (eql cur-out #xFEED0001)
                            ;; NV47 texture L2 caches texels fetched from main XDR as well as local GDDR3
                            ;; ([PSL1GHT], [RPCS3]): track main-memory copy targets so sampling them requires
                            ;; INVALIDATE_L2.
                            (let* ((out-span (rsx-nv0039-byte-span nv0039-pitch-out nv0039-line-len nv0039-line-cnt))
                                   (out-sz-w (cond ((null nv0039-line-len) 'NV0039_LINE_LENGTH_IN)
                                                   ((null nv0039-line-cnt) 'NV0039_LINE_COUNT)
                                                   (t 'NV0039_PITCH_OUT)))
                                   (out-range (rsx-make-rng (if (integerp nv0039-off-out) (cons nv0039-off-out out-span) :unknown)
                                                            'NV0039_OFFSET_OUT out-sz-w)))
                              (pushnew out-range main-tex-stale :test #'equal)))
                          (when (eql cur-in #xFEED0000)
                            (let ((hits-c (some (lambda (e) (rsx-range-may-overlap-p in-range e)) all-cs))
                                  (hits-d (some (lambda (e) (rsx-range-may-overlap-p in-range e)) all-ds)))
                              (dolist (e all-cs)
                                (when (eq (rsx-range-overlap-state in-range e) :unknown)
                                  (dolist (f (rsx-range-unknown-facts :nv0039-in in-range 'NV0039_OFFSET_IN in-sz-w
                                                                      :surface-color e c-off-w c-sz-w))
                                    (pushnew f assumptions :test #'equal))))
                              (dolist (e all-ds)
                                (when (eq (rsx-range-overlap-state in-range e) :unknown)
                                  (dolist (f (rsx-range-unknown-facts :nv0039-in in-range 'NV0039_OFFSET_IN in-sz-w
                                                                      :surface-zeta e 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w))
                                    (pushnew f assumptions :test #'equal))))
                              (when hits-d
                                (pushnew :depth-mem mr2)
                                (when (and all-cs (not hits-c))
                                  (setq mr2 (remove :color-mem mr2))))
                              ;; Exclude :texture-mem from copied-in-local so local-to-local copy WAR never stales :tex-l2
                              (pushnew (cons in-range (remove :texture-mem (copy-list mr2))) copied-in-local :test #'equal)))
                          (push (cmd-tagged it :mem-reads mr2 :mem-writes mw) out)))))))

                ((and nm (string= nm "NV4097_CLEAR_SURFACE"))
                 (let* ((mask (or (first a) #xF0))
                        (has-c (and (integerp mask) (/= (logand mask #xF0) 0)))
                        (has-z (and (integerp mask) (/= (logand mask #x03) 0)))
                        (ces (and has-c (rsx-active-color-entries surf-target surf-color surf-pitches surf-clip-v)))
                        (ze (and has-z (rsx-depth-entry surf-zeta surf-pitch-z surf-clip-v)))
                        (c-off-w (if (integerp surf-target) 'NV4097_SET_SURFACE_COLOR_AOFFSET 'NV4097_SET_SURFACE_COLOR_TARGET))
                        (c-sz-w (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_A))
                        (z-sz-w (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_Z))
                        (in-sz-w (cond ((null nv0039-line-len) 'NV0039_LINE_LENGTH_IN)
                                       ((null nv0039-line-cnt) 'NV0039_LINE_COUNT)
                                       (t 'NV0039_PITCH_IN)))
                        (chk-dirty-d (if verify-p dirty-depth stage-dirty-depth))
                        (chk-dirty-c (if verify-p dirty-color stage-dirty-color))
                        (alias-z-drawn (and ces drawn-depth
                                            (some (lambda (e) (some (lambda (d) (rsx-range-may-overlap-p e d)) drawn-depth)) ces)))
                        (alias-z-dirty (and ces chk-dirty-d
                                            (some (lambda (e) (some (lambda (d) (rsx-range-may-overlap-p e d)) chk-dirty-d)) ces)))
                        (alias-c-drawn (and ze drawn-color
                                            (some (lambda (c) (rsx-range-may-overlap-p ze c)) drawn-color)))
                        (alias-c-dirty (and ze chk-dirty-c
                                            (some (lambda (c) (rsx-range-may-overlap-p ze c)) chk-dirty-c)))
                        (alias-tex nil)
                        (alias-copy-mrs nil))
                   (dolist (st sampled-tex)
                     (let ((tu (car st)) (trng (cdr st)))
                       (multiple-value-bind (toff-w tsz-w) (rsx-tex-missing-words tu)
                         (dolist (e ces)
                           (when (rsx-range-may-overlap-p e trng)
                             (setq alias-tex t)
                             (when (eq (rsx-range-overlap-state e trng) :unknown)
                               (dolist (f (rsx-range-unknown-facts :surface-color e c-off-w c-sz-w tu trng toff-w tsz-w))
                                 (pushnew f assumptions :test #'equal)))))
                         (when (and ze (rsx-range-may-overlap-p ze trng))
                           (setq alias-tex t)
                           (when (eq (rsx-range-overlap-state ze trng) :unknown)
                             (dolist (f (rsx-range-unknown-facts :surface-zeta ze 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w tu trng toff-w tsz-w))
                               (pushnew f assumptions :test #'equal)))))))
                   (dolist (cp copied-in-local)
                     (let ((crng (car cp)))
                       (when (or (and ces (some (lambda (e) (rsx-range-may-overlap-p e crng)) ces))
                                 (and ze (rsx-range-may-overlap-p ze crng)))
                         (dolist (e ces)
                           (when (eq (rsx-range-overlap-state e crng) :unknown)
                             (dolist (f (rsx-range-unknown-facts :surface-color e c-off-w c-sz-w :nv0039-in crng 'NV0039_OFFSET_IN in-sz-w))
                               (pushnew f assumptions :test #'equal))))
                         (when (and ze (eq (rsx-range-overlap-state ze crng) :unknown))
                           (dolist (f (rsx-range-unknown-facts :surface-zeta ze 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w :nv0039-in crng 'NV0039_OFFSET_IN in-sz-w))
                             (pushnew f assumptions :test #'equal)))
                         (dolist (d (cdr cp)) (pushnew d alias-copy-mrs)))))
                   (dolist (e ces)
                     (dolist (d drawn-depth)
                       (when (eq (rsx-range-overlap-state e d) :unknown)
                         (dolist (f (rsx-range-unknown-facts :surface-color e c-off-w c-sz-w :surface-zeta d 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w))
                           (pushnew f assumptions :test #'equal)))))
                   (when ze
                     (dolist (c drawn-color)
                       (when (eq (rsx-range-overlap-state ze c) :unknown)
                         (dolist (f (rsx-range-unknown-facts :surface-zeta ze 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w :surface-color c c-off-w c-sz-w))
                           (pushnew f assumptions :test #'equal)))))
                   (if (and (not (cmd-tagged-p it))
                            (or alias-z-drawn alias-c-drawn alias-tex alias-copy-mrs stage-clear-rect-reads))
                       (let* ((eff (core::cmd-resolve-item isa it :errorp (not verify-p)))
                              (rds (copy-list (getf eff :reads)))
                              (mr (copy-list (getf eff :mem-reads)))
                              (mw (copy-list (getf eff :mem-writes))))
                         (dolist (r stage-clear-rect-reads) (pushnew r rds))
                         (when alias-z-drawn (pushnew :depth-mem mw))
                         (when alias-z-dirty (pushnew :depth-mem mr))
                         (when alias-c-drawn (pushnew :color-mem mw))
                         (when alias-c-dirty (pushnew :color-mem mr))
                         (when alias-tex (pushnew :sampled-mem mw))
                         (dolist (d alias-copy-mrs) (pushnew d mw))
                         (push (cmd-tagged it :reads rds :mem-reads mr :mem-writes mw) out))
                       (push it out))
                   (when (and (not verify-p) insert-barriers)
                     (when alias-z-dirty (setq dirty-depth nil stage-dirty-depth nil))
                     (when alias-c-dirty (setq dirty-color nil stage-dirty-color nil)))
                   (when ces
                     (dolist (e ces)
                       (pushnew e drawn-color :test #'equal)
                       (pushnew e dirty-color :test #'equal)
                       (pushnew e stage-dirty-color :test #'equal)
                       (pushnew e rt-tex-stale :test #'equal)))
                   (when ze
                     (pushnew ze drawn-depth :test #'equal)
                     (pushnew ze dirty-depth :test #'equal)
                     (pushnew ze stage-dirty-depth :test #'equal)
                     (pushnew ze rt-tex-stale :test #'equal))))

                ((and nm (not (cmd-tagged-p it)) (rsx-draw-item-p it))
                 (let* ((eff (core::cmd-resolve-item isa it :errorp (not verify-p)))
                        (rds (copy-list (getf eff :reads)))
                        (mr (copy-list (getf eff :mem-reads)))
                        (mw (copy-list (getf eff :mem-writes)))
                        (cr (copy-list (getf eff :cache-reads)))
                        (cd (copy-list (getf eff :cache-dirties)))
                        (cu nil)
                        (tex-hits-dirty-color nil)
                        (tex-hits-dirty-depth nil)
                        (color-aliases-depth nil)
                        (force-stale nil)
                        (ver-err nil)
                        (depth-reads (eq depth-test :on))
                        (depth-writes (or (and (eq depth-test :on) (not (eq depth-mask :off)))
                                          (and (eq depth-mask :on) (not (eq depth-test :off)))))
                        (stencil-reads (eq stencil-test :on))
                        (stencil-writes (and (eq stencil-test :on)
                                             (or (not (eq stencil-mask :off))
                                                 (and two-sided-stencil (not (eq back-stencil-mask :off))))))
                        (zeta-reads (or depth-reads stencil-reads))
                        (zeta-writes (or depth-writes stencil-writes))
                        (use-vtx-attr (or vtx-attr-seen (and (not verify-p) (= n-draws 1) only-vtx-attr)))
                        ;; Scrambled single-draw fallback for colour surface offset
                        (eff-surf-color (if (and (null surf-color) (not verify-p) (= n-draws 1) (= n-surf-a 1) only-surf-a)
                                            (list (cons 0 only-surf-a))
                                            surf-color)))
                   (dolist (tu tex-units) (pushnew tu rds))
                   (when tex-units (pushnew :texture-mem mr) (pushnew :sampled-mem mr) (pushnew :tex-l2 cr))
                   ;; Render-to-texture byte-range overlap check against previously drawn colour (A..D) & depth targets.
                   ;; Everything except :disjoint is treated conservatively (flush + INVALIDATE_L2, refused only in-batch),
                   ;; and each missing offset or size word is recorded once in :assumptions.
                   (let ((c-off-w (if (integerp surf-target) 'NV4097_SET_SURFACE_COLOR_AOFFSET 'NV4097_SET_SURFACE_COLOR_TARGET))
                         (c-sz-w (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_A))
                         (z-sz-w (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_Z))
                         (out-sz-w (cond ((null nv0039-line-len) 'NV0039_LINE_LENGTH_IN)
                                         ((null nv0039-line-cnt) 'NV0039_LINE_COUNT)
                                         (t 'NV0039_PITCH_OUT)))
                         (chk-dirty-c (if verify-p dirty-color stage-dirty-color))
                         (chk-dirty-d (if verify-p dirty-depth stage-dirty-depth)))
                     (when tex-units
                       (dolist (tu tex-units)
                         (multiple-value-bind (toff-w tsz-w) (rsx-tex-missing-words tu)
                           (let* ((t-off (cdr (assoc tu tex-offsets)))
                                  (t-fmt (cdr (assoc tu tex-formats)))
                                  (t-loc (and (integerp t-fmt) (ldb (byte 2 0) t-fmt)))
                                  (t-sz (and (integerp t-off)
                                             (rsx-texture-byte-span (cdr (assoc tu tex-rects))
                                                                    (cdr (assoc tu tex-ctrl3))
                                                                    t-fmt)))
                                  (t-range (rsx-make-rng (if (integerp t-off) (cons t-off t-sz) :unknown)
                                                         toff-w tsz-w)))
                             (when (eql t-loc 2)
                               (pushnew :host-mem mr))
                             (unless (eql t-loc 2)
                               (pushnew (cons tu t-range) sampled-tex :test #'equal)
                               (when (or drawn-color drawn-depth)
                                 (dolist (e drawn-color)
                                   (when (eq (rsx-range-overlap-state t-range e) :unknown)
                                     (dolist (f (rsx-range-unknown-facts tu t-range toff-w tsz-w :surface-color e c-off-w c-sz-w))
                                       (pushnew f assumptions :test #'equal))))
                                 (dolist (e drawn-depth)
                                   (when (eq (rsx-range-overlap-state t-range e) :unknown)
                                     (dolist (f (rsx-range-unknown-facts tu t-range toff-w tsz-w :surface-zeta e 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w))
                                       (pushnew f assumptions :test #'equal))))
                                 (when (some (lambda (e) (rsx-range-may-overlap-p t-range e)) drawn-color)
                                   (pushnew :color-mem mr))
                                 (when (some (lambda (e) (rsx-range-may-overlap-p t-range e)) chk-dirty-c)
                                   (setq tex-hits-dirty-color t))
                                 (when (some (lambda (e) (rsx-range-may-overlap-p t-range e)) drawn-depth)
                                   (pushnew :depth-mem mr))
                                 (when (some (lambda (e) (rsx-range-may-overlap-p t-range e)) chk-dirty-d)
                                   (setq tex-hits-dirty-depth t))
                                 (when (some (lambda (e) (rsx-range-may-overlap-p t-range e)) rt-tex-stale)
                                   (pushnew :tex-l2 force-stale))))
                             (when (and (not (eql t-loc 1)) main-tex-stale)
                               (dolist (e main-tex-stale)
                                 (when (eq (rsx-range-overlap-state t-range e) :unknown)
                                   (dolist (f (rsx-range-unknown-facts tu t-range toff-w tsz-w :nv0039-out e 'NV0039_OFFSET_OUT out-sz-w))
                                     (pushnew f assumptions :test #'equal))))
                               (when (some (lambda (e) (rsx-range-may-overlap-p t-range e)) main-tex-stale)
                                 (pushnew :tex-l2 force-stale)
                                 (pushnew :host-mem mr)))))))
                     ;; In planner mode with barrier insertion, an aliasing draw will get flush (+ INVALIDATE_L2 when stale)
                     ;; before it; surfaces still sitting in unflushed ROP write caches remain stale until flushed & invalidated.
                     (when (and (not verify-p) insert-barriers)
                       (when tex-hits-dirty-color
                         (setq dirty-color nil stage-dirty-color nil))
                       (when tex-hits-dirty-depth
                         (setq dirty-depth nil stage-dirty-depth nil))
                       (when force-stale
                         (setq rt-tex-stale
                               (remove-if-not (lambda (e)
                                                (or (member e dirty-color :test #'equal)
                                                    (member e dirty-depth :test #'equal)))
                                              rt-tex-stale)
                               main-tex-stale nil))))
                   (when has-vp-c (pushnew :vp-consts rds))
                   (when (or depth-reads depth-writes) (pushnew :depth-func rds))
                   (when zeta-reads
                     (pushnew :depth-mem mr))
                   (when zeta-writes
                     (pushnew :depth-mem mr)
                     (pushnew :depth-mem mw) (pushnew :rop-depth cd))
                   (when has-blend
                     (pushnew :blend-sfactor rds) (pushnew :blend-dfactor rds) (pushnew :blend-eq rds))
                   (dolist (er stage-opt-reads) (pushnew er rds))
                   (when (and use-vtx-attr (search "SET_VERTEX_DATA" nm))
                     (pushnew :vtx-attr rds))
                   ;; Cross-kind colour/depth aliasing & sampled-texture WAR:
                   ;; everything except :disjoint is treated conservatively as overlapping.
                   ;; Drawn ranges preserve WAW/RAW ordering; only STILL-DIRTY ranges force a ROP write-cache flush
                   ;; (avoiding false :dirty-cache-read on a second draw word after a pre-BEGIN flush).
                   (let* ((ces (rsx-active-color-entries surf-target eff-surf-color surf-pitches surf-clip-v))
                          (ze (and (or zeta-reads zeta-writes) (rsx-depth-entry surf-zeta surf-pitch-z surf-clip-v)))
                          (c-off-w (if (integerp surf-target) 'NV4097_SET_SURFACE_COLOR_AOFFSET 'NV4097_SET_SURFACE_COLOR_TARGET))
                          (c-sz-w (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_A))
                          (z-sz-w (if (null surf-clip-v) 'NV4097_SET_SURFACE_CLIP_VERTICAL 'NV4097_SET_SURFACE_PITCH_Z))
                          (in-sz-w (cond ((null nv0039-line-len) 'NV0039_LINE_LENGTH_IN)
                                         ((null nv0039-line-cnt) 'NV0039_LINE_COUNT)
                                         (t 'NV0039_PITCH_IN)))
                          (chk-dirty-d (if verify-p dirty-depth stage-dirty-depth))
                          (chk-dirty-c (if verify-p dirty-color stage-dirty-color))
                          (c-hits-d-drawn (and ces drawn-depth
                                               (some (lambda (e) (some (lambda (d) (rsx-range-may-overlap-p e d)) drawn-depth)) ces)))
                          (c-hits-d-dirty (and ces chk-dirty-d
                                               (some (lambda (e) (some (lambda (d) (rsx-range-may-overlap-p e d)) chk-dirty-d)) ces)))
                          (z-hits-c-drawn (and ze drawn-color
                                               (some (lambda (c) (rsx-range-may-overlap-p ze c)) drawn-color)))
                          (z-hits-c-dirty (and ze chk-dirty-c
                                               (some (lambda (c) (rsx-range-may-overlap-p ze c)) chk-dirty-c))))
                     (when c-hits-d-drawn
                       (dolist (e ces)
                         (dolist (d drawn-depth)
                           (when (eq (rsx-range-overlap-state e d) :unknown)
                             (dolist (f (rsx-range-unknown-facts :surface-color e c-off-w c-sz-w :surface-zeta d 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w))
                               (pushnew f assumptions :test #'equal)))))
                       (pushnew :depth-mem mw))
                     (when c-hits-d-dirty
                       (setq color-aliases-depth t)
                       (pushnew :depth-mem mr))
                     (when z-hits-c-drawn
                       (dolist (c drawn-color)
                         (when (eq (rsx-range-overlap-state ze c) :unknown)
                           (dolist (f (rsx-range-unknown-facts :surface-zeta ze 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w :surface-color c c-off-w c-sz-w))
                             (pushnew f assumptions :test #'equal))))
                       (pushnew :color-mem mw))
                     (when z-hits-c-dirty
                       (pushnew :color-mem mr))
                     ;; Writing to a surface previously sampled as a texture preserves WAR order (:sampled-mem, uncached)
                     (dolist (st sampled-tex)
                       (let ((tu (car st)) (trng (cdr st)))
                         (multiple-value-bind (toff-w tsz-w) (rsx-tex-missing-words tu)
                           (dolist (e ces)
                             (when (rsx-range-may-overlap-p e trng)
                               (pushnew :sampled-mem mw)
                               (when (eq (rsx-range-overlap-state e trng) :unknown)
                                 (dolist (f (rsx-range-unknown-facts :surface-color e c-off-w c-sz-w tu trng toff-w tsz-w))
                                   (pushnew f assumptions :test #'equal)))))
                           (when (and zeta-writes ze (rsx-range-may-overlap-p ze trng))
                             (pushnew :sampled-mem mw)
                             (when (eq (rsx-range-overlap-state ze trng) :unknown)
                               (dolist (f (rsx-range-unknown-facts :surface-zeta ze 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w tu trng toff-w tsz-w))
                                 (pushnew f assumptions :test #'equal)))))))
                     ;; Writing to a surface previously copied out of local GDDR3 preserves cross-queue WAR order
                     (dolist (cp copied-in-local)
                       (let ((crng (car cp)))
                         (when (or (and ces (some (lambda (e) (rsx-range-may-overlap-p e crng)) ces))
                                   (and zeta-writes ze (rsx-range-may-overlap-p ze crng)))
                           (dolist (e ces)
                             (when (eq (rsx-range-overlap-state e crng) :unknown)
                               (dolist (f (rsx-range-unknown-facts :surface-color e c-off-w c-sz-w :nv0039-in crng 'NV0039_OFFSET_IN in-sz-w))
                                 (pushnew f assumptions :test #'equal))))
                           (when (and zeta-writes ze (eq (rsx-range-overlap-state ze crng) :unknown))
                             (dolist (f (rsx-range-unknown-facts :surface-zeta ze 'NV4097_SET_SURFACE_ZETA_OFFSET z-sz-w :nv0039-in crng 'NV0039_OFFSET_IN in-sz-w))
                               (pushnew f assumptions :test #'equal)))
                           (dolist (d (cdr cp)) (pushnew d mw)))))
                     ;; The depth/stencil ROP accesses :depth-mem coherently through :rop-depth itself,
                     ;; so consecutive depth-tested/depth-masked draws need no ZCULL_SYNC unless this draw
                     ;; also accesses a still-dirty depth buffer outside :rop-depth (as a texture or colour target).
                     ;; Likewise, an RTT read that only overlaps already-flushed drawn surfaces needs no extra ROP flush.
                     (when (and (member :depth-mem mr) (not tex-hits-dirty-depth) (not color-aliases-depth))
                       (pushnew :rop-depth cu))
                     (when (and (member :color-mem mr) (not tex-hits-dirty-color) (not z-hits-c-dirty))
                       (pushnew :rop-color cu))
                     ;; Planner-mode flush prediction: a dirty cross-kind alias forces a ROP flush before this draw.
                     (when (and (not verify-p) insert-barriers)
                       (when c-hits-d-dirty (setq dirty-depth nil stage-dirty-depth nil))
                       (when z-hits-c-dirty (setq dirty-color nil stage-dirty-color nil)))
                     ;; Record surfaces written by this draw for subsequent render-to-texture & alias checks
                     (dolist (e ces)
                       (pushnew e drawn-color :test #'equal)
                       (pushnew e dirty-color :test #'equal)
                       (pushnew e stage-dirty-color :test #'equal)
                       (pushnew e rt-tex-stale :test #'equal))
                     (when zeta-writes
                       (pushnew ze drawn-depth :test #'equal)
                       (pushnew ze dirty-depth :test #'equal)
                       (pushnew ze stage-dirty-depth :test #'equal)
                       (pushnew ze rt-tex-stale :test #'equal)))
                   (let ((args (list :reads rds :mem-reads mr :mem-writes mw
                                     :cache-reads cr :cache-dirties cd :cache-uses cu)))
                     (when force-stale (setq args (append args (list :force-stale force-stale))))
                     (when ver-err (setq args (append args (list :verify-error ver-err))))
                     (push (apply #'cmd-tagged it args) out))))

                (t (push it out))))))
      (setf (getf props :dma-0039-in-val) dma-in
            (getf props :dma-0039-out-val) dma-out
            (getf props :nv0039-off-in) nv0039-off-in
            (getf props :nv0039-off-out) nv0039-off-out
            (getf props :nv0039-pitch-in) nv0039-pitch-in
            (getf props :nv0039-pitch-out) nv0039-pitch-out
            (getf props :nv0039-line-len) nv0039-line-len
            (getf props :nv0039-line-cnt) nv0039-line-cnt
            (getf props :tex-units) tex-units
            (getf props :tex-offsets) tex-offsets
            (getf props :tex-rects) tex-rects
            (getf props :tex-ctrl3) tex-ctrl3
            (getf props :tex-formats) tex-formats
            (getf props :vp-consts-active) has-vp-c
            (getf props :depth-test-state) depth-test
            (getf props :depth-mask-state) depth-mask
            (getf props :stencil-test-state) stencil-test
            (getf props :two-sided-stencil-active) two-sided-stencil
            (getf props :stencil-mask-state) stencil-mask
            (getf props :back-stencil-mask-state) back-stencil-mask
            (getf props :blend-active) has-blend
            (getf props :surf-target) surf-target
            (getf props :surf-color) surf-color
            (getf props :surf-zeta) surf-zeta
            (getf props :surf-pitches) surf-pitches
            (getf props :surf-pitch-z) surf-pitch-z
            (getf props :surf-clip-v) surf-clip-v
            (getf props :drawn-color) drawn-color
            (getf props :drawn-depth) drawn-depth
            (getf props :dirty-color) dirty-color
            (getf props :dirty-depth) dirty-depth
            (getf props :rt-tex-stale) rt-tex-stale
            (getf props :main-tex-stale) main-tex-stale
            (getf props :copied-in-local) copied-in-local
            (getf props :assumptions) (nreverse assumptions))
      (values (nreverse out) props)))

  (defun rsx-initial-state-plan (wanted-items &key context)
    "Derive the missing initial-state RSX methods required before WANTED-ITEMS on CONTEXT."
    (cmdplan-initial-state :rsx (rsx-expand-items wanted-items) :context context))

  (defun rsx-plan-order (items &key context (complete-context nil) (insert-barriers t) allow-barrier last-fp)
    "Solve a valid RSX command order, missing context first state, and minimum-cost cache
     invalidations/flushes for ITEMS from declared RSX method effects.
     Independently verifies the emitted stream with RSX-VERIFY-ORDER when INSERT-BARRIERS is true.
     -> (values ordered-items final-context report)"
    (let ((ctx (if context (copy-cmd-context context) (make-cmd-context))))
      (multiple-value-bind (exp ann-props)
          (rsx-annotate-stage-draws (rsx-expand-items items) ctx :verify-p nil :insert-barriers insert-barriers)
        (let* ((assumptions (getf ann-props :assumptions))
               (inner-tag (gensym "RSX-PLAN"))
               (solve-res
                (catch inner-tag
                  (let ((*cmdplan-refuse-tag* inner-tag))
                    (multiple-value-bind (ordered final-ctx rep)
                        (cmdplan-solve :rsx exp :context ctx :complete-context complete-context
                                       :insert-barriers insert-barriers :allow-barrier allow-barrier)
                      (list :ok ordered final-ctx rep))))))
          (unless (and (consp solve-res) (eq (car solve-res) :ok))
            (let ((msg (if (consp solve-res) (second solve-res) "rsx-plan: refused")))
              (if assumptions
                  (cmdplan-refuse "~A (missing ~S)" msg assumptions)
                  (cmdplan-refuse "~A" msg))))
          (let ((ordered (second solve-res))
                (final-ctx (third solve-res))
                (rep (fourth solve-res)))
            (multiple-value-bind (filled fp-out) (rsx-fill-fp-reloads ordered last-fp)
              (when (and insert-barriers (notany #'cmd-tagged-p items))
                (let ((ver (rsx-verify-order filled :context ctx
                                             :check-known complete-context
                                             :ignore-unknown (getf rep :missing))))
                  (unless (eq (car ver) :ok)
                    (if assumptions
                        (cmdplan-refuse "rsx-plan: planned list failed verifier: ~S (missing ~S)"
                                        (second ver) assumptions)
                        (cmdplan-refuse "rsx-plan: planned list failed verifier: ~S" (second ver))))))
              ;; Derive persisted props directly from the final emitted command stream (including barriers & synth)
              (multiple-value-bind (_a next-props)
                  (rsx-annotate-stage-draws filled ctx :verify-p t :insert-barriers nil)
                (declare (ignore _a))
                (setf (core::cmd-ctx-props final-ctx) next-props)
                (values filled final-ctx
                        (append rep (list :last-fp fp-out)
                                (when assumptions (list :assumptions assumptions)))))))))))

  (defun rsx-plan-stages (stages &key context (complete-context nil) (insert-barriers t) allow-barrier last-fp)
    "Solve a multi-stage RSX command sequence (each stage a list of items, or (:external-write mem ...)),
     threading context state, post-flip re-initialization, fragment program reloads, and cache invalidations.
     -> (values all-items final-context stage-reports)"
    (let ((ctx (if context (copy-cmd-context context) (make-cmd-context)))
          (fp last-fp)
          (all nil)
          (reports nil))
      (dolist (st stages)
        (if (and (consp st) (eq (car st) :external-write))
            (progn
              (apply #'cmd-ctx-mark-mem-written :rsx ctx (cdr st))
              (push (list :external-write (cdr st)) reports))
            (multiple-value-bind (items next-ctx rep)
                (rsx-plan-order st :context ctx :complete-context complete-context
                                :insert-barriers insert-barriers :allow-barrier allow-barrier :last-fp fp)
              (setq all (append all items)
                    ctx next-ctx
                    fp (getf rep :last-fp))
              (push rep reports))))
      (values all ctx (nreverse reports))))

  (defun rsx-verify-order (items &key context (check-known t) (ignore-unknown nil))
    "Independently verify RSX command list ITEMS against the declared RSX method effect model,
     applying the same sequential RSX effect annotation used by RSX-PLAN-ORDER."
    (let ((ctx (if context (copy-cmd-context context) (make-cmd-context))))
      (multiple-value-bind (annotated _)
          (rsx-annotate-stage-draws (rsx-expand-items items) ctx :verify-p t :insert-barriers nil)
        (declare (ignore _))
        (cmdplan-verify :rsx annotated :context ctx :check-known check-known :ignore-unknown ignore-unknown)))))
