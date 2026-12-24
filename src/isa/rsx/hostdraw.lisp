;;;; hostdraw.lisp - declarative RSX host FIFO command builder, ordered at compile time by RSX-PLAN-ORDER (#3422).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Emits NV40/RSX FIFO command words into a caller-supplied u32 buffer for initialising the 3D class,
;;;; clearing colour/depth targets, drawing shaded/textured geometry, and copying surfaces back to main
;;;; memory. Both intra-emitter method order and cross-emitter barriers (ROP colour/depth flushes,
;;;; DMA WAR waits, texture L2 and vertex-cache invalidations) are derived at compile time by
;;;; RSX-PLAN-ORDER / RSX-PLAN-STAGES (src/isa/rsx/effects.lisp, powered by src/core/cmdplan.lisp)
;;;; from the declared RSX method effects and NV47 cache costs, then guarded at run time against
;;;; tracked surface and DMA ranges; no method order or barrier placement is written by hand.
;;;;
;;;; Every runtime emitter runs in the static subset (fixed-width integers and typed arrays, zero heap
;;;; allocation), checks buffer/program/surface limits before writing any word, and refuses cleanly on
;;;; out-of-range inputs so both host tests (isa.rsx + swraster) and the freestanding LV2 presenter
;;;; (XSPE_GPU=rsx) share the exact same command builder.

(in-package :isa.rsx)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(+rsx-hd-buf-cap+ +rsx-hd-max-va+ +rsx-hd-max-vp-words+ +rsx-hd-max-vp-consts+
            +rsx-hd-max-surf-w+ +rsx-hd-max-surf-h+
            +rsx-hd-err-none+ +rsx-hd-err-buf-overflow+ +rsx-hd-err-vp-words+
            +rsx-hd-err-vp-consts+ +rsx-hd-err-surf-dim+ +rsx-hd-err-va-index+
            *rsx-hd-error* *rsx-hd-refusals*
            *rsx-hd-surf-off* *rsx-hd-surf-pitch* *rsx-hd-surf-w* *rsx-hd-surf-h* *rsx-hd-surf-fmt*
            *rsx-hd-depth-off* *rsx-hd-depth-pitch* *rsx-hd-depth-fmt*
            *rsx-hd-vp-x* *rsx-hd-vp-y* *rsx-hd-vp-w* *rsx-hd-vp-h*
            *rsx-hd-vp-ox* *rsx-hd-vp-oy* *rsx-hd-vp-oz* *rsx-hd-vp-sx* *rsx-hd-vp-sy* *rsx-hd-vp-sz*
            *rsx-hd-sc-x* *rsx-hd-sc-y* *rsx-hd-sc-w* *rsx-hd-sc-h*
            *rsx-hd-color-mask* *rsx-hd-depth-en* *rsx-hd-depth-write* *rsx-hd-depth-func*
            *rsx-hd-blend-en* *rsx-hd-blend-sf* *rsx-hd-blend-df* *rsx-hd-blend-eq*
            *rsx-hd-shade-mode* *rsx-hd-cull-en* *rsx-hd-front-face*
            *rsx-hd-clear-color* *rsx-hd-clear-zstencil* *rsx-hd-clear-mask*
            *rsx-hd-tex-en* *rsx-hd-tex-off* *rsx-hd-tex-loc* *rsx-hd-tex-fmt*
            *rsx-hd-tex-w* *rsx-hd-tex-h* *rsx-hd-tex-pitch* *rsx-hd-tex-min* *rsx-hd-tex-mag*
            *rsx-hd-tex-wrap-s* *rsx-hd-tex-wrap-t* *rsx-hd-tex-levels* *rsx-hd-tex-border*
            *rsx-hd-tex-dirty* *rsx-hd-tex-remap*
            *rsx-hd-vp-words* *rsx-hd-vp-nwords* *rsx-hd-vp-start* *rsx-hd-vp-in-mask* *rsx-hd-vp-out-mask*
            *rsx-hd-vp-consts* *rsx-hd-vp-nconsts*
            *rsx-hd-fp-off* *rsx-hd-fp-loc* *rsx-hd-fp-control*
            *rsx-hd-va-en* *rsx-hd-va-off* *rsx-hd-va-fmt* *rsx-hd-va-dirty*
            *rsx-hd-topology* *rsx-hd-first* *rsx-hd-count*
            *rsx-hd-plans*
            rsx-hd-reset rsx-hd-reset-hw rsx-hd-set-viewport rsx-hd-set-scissor rsx-hd-set-va rsx-hd-set-tex-u
            rsx-hd-emit-init rsx-hd-emit-clear rsx-hd-emit-draw rsx-hd-emit-copy)
          :isa.rsx))

(defconstant +rsx-hd-buf-cap+ 4096)
(defconstant +rsx-hd-max-va+ 16)
(defconstant +rsx-hd-max-vp-words+ 2048)
(defconstant +rsx-hd-max-vp-consts+ 256)
(defconstant +rsx-hd-max-surf-w+ 4095)
(defconstant +rsx-hd-max-surf-h+ 4095)
(defconstant +rsx-hd-max-ranges+ 16)

(defconstant +rsx-hd-err-none+ 0)
(defconstant +rsx-hd-err-buf-overflow+ 1)
(defconstant +rsx-hd-err-vp-words+ 2)
(defconstant +rsx-hd-err-vp-consts+ 3)
(defconstant +rsx-hd-err-surf-dim+ 4)
(defconstant +rsx-hd-err-va-index+ 5)

;;; ---- Compile-time FIFO header, neutral-table & planned-emission macros ----------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *rsx-hd-plans* nil "alist of (name . planned-items) derived at compile time by RSX-PLAN-ORDER")

  (defparameter *rsx-hd-init-methods*
    '(NV4097_SET_OBJECT
      NV4097_SET_CONTEXT_DMA_NOTIFIES
      NV4097_SET_CONTEXT_DMA_A
      NV4097_SET_CONTEXT_DMA_B
      NV4097_SET_CONTEXT_DMA_COLOR_B
      NV4097_SET_CONTEXT_DMA_STATE
      NV4097_SET_CONTEXT_DMA_COLOR_A
      NV4097_SET_CONTEXT_DMA_ZETA
      NV4097_SET_CONTEXT_DMA_VERTEX_A
      NV4097_SET_CONTEXT_DMA_VERTEX_B
      NV4097_SET_CONTEXT_DMA_SEMAPHORE
      NV4097_SET_CONTEXT_DMA_REPORT
      NV4097_SET_CONTEXT_DMA_CLIP_ID
      NV4097_SET_CONTEXT_DMA_CULL_DATA
      NV4097_SET_CONTEXT_DMA_COLOR_C
      NV4097_SET_CONTEXT_DMA_COLOR_D
      NV4097_SET_SURFACE_COLOR_BOFFSET
      NV4097_SET_SURFACE_COLOR_COFFSET
      NV4097_SET_SURFACE_COLOR_DOFFSET
      NV4097_SET_SURFACE_PITCH_B
      NV4097_SET_SURFACE_PITCH_C
      NV4097_SET_SURFACE_PITCH_D
      NV4097_SET_WINDOW_OFFSET
      NV4097_SET_WINDOW_CLIP_HORIZONTAL
      NV4097_SET_ALPHA_TEST_ENABLE
      NV4097_SET_STENCIL_TEST_ENABLE
      NV4097_SET_LOGIC_OP_ENABLE
      NV4097_SET_DITHER_ENABLE
      NV4097_SET_USER_CLIP_PLANE_CONTROL
      NV4097_SET_ZMIN_MAX_CONTROL
      NV4097_SET_COLOR_MASK_MRT
      NV4097_SET_VERTEX_DATA_BASE_OFFSET
      NV4097_SET_VERTEX_DATA_BASE_INDEX
      NV4097_SET_TRANSFORM_TIMEOUT)
    "RSX methods emitted by RSX-HD-EMIT-INIT; neutral values come directly from :INITIAL in effects.lisp.")

  (defun rsx-hd-initial-items (method)
    "Return the neutral initial RSX item list for METHOD from the :RSX effect table in effects.lisp."
    (let ((spec (cmd-effect-of :rsx method)))
      (unless (and spec (core::ces-has-initial spec))
        (error "hostdraw: method ~S has no :initial in :rsx effect table" method))
      (or (core::ces-initial-items spec)
          (list (cons method (core::ces-initial spec))))))

  (defun rsx-hd-init-entries (buf pos local-dma main-dma)
    "Build RSX-HD-PLANNED entries for RSX-HD-EMIT-INIT by querying effects.lisp's :INITIAL table."
    (let ((gddr3 (rsx-dma-for-space :gddr3))
          (xdr (rsx-dma-for-space :xdr))
          (entries nil))
      (dolist (m *rsx-hd-init-methods*)
        (dolist (it (rsx-hd-initial-items m))
          (let* ((head (first it))
                 (args (rest it))
                 (sym (if (consp head) (first head) head))
                 (idx (if (consp head) (second head) 0))
                 (val (first args))
                 (runtime-val (cond ((eql val gddr3) local-dma)
                                    ((eql val xdr) main-dma)
                                    ((floatp val) (f32-bits val))
                                    (t (logand val #xFFFFFFFF)))))
            (unless (= (length args) 1)
              (error "hostdraw: expected 1-arg initial item for ~S, got ~S" m it))
            (push (list it `(rsx-hd-m1 ,buf ,pos ,sym ,runtime-val ,idx)) entries))))
      (nreverse entries)))

  (defun rsx-hd-init-word-count ()
    "Exact u32 word count emitted by RSX-HD-EMIT-INIT, derived from *RSX-HD-INIT-METHODS*."
    (let ((n 0))
      (dolist (m *rsx-hd-init-methods* n)
        (dolist (it (rsx-hd-initial-items m))
          (incf n (+ 1 (length (rest it))))))))

  (defun rsx-hd-common-target-entries (buf pos)
    "Shared surface, clip, shader-window, colour-mask, scissor, and viewport entries for :CLEAR and :DRAW."
    `(((NV4097_SET_SURFACE_FORMAT (rsx-word NV4097_SET_SURFACE_FORMAT :color 8 :depth 2 :type 1 :width 6 :height 6))
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SURFACE_FORMAT (rsx-hd-surface-format-word)))
      ((NV4097_SET_SURFACE_PITCH_A 256)
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SURFACE_PITCH_A *rsx-hd-surf-pitch*))
      ((NV4097_SET_SURFACE_COLOR_AOFFSET 0)
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SURFACE_COLOR_AOFFSET *rsx-hd-surf-off*))
      ((NV4097_SET_SURFACE_PITCH_Z 256)
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SURFACE_PITCH_Z *rsx-hd-depth-pitch*))
      ((NV4097_SET_SURFACE_ZETA_OFFSET #x10000)
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SURFACE_ZETA_OFFSET *rsx-hd-depth-off*))
      ((NV4097_SET_SURFACE_COLOR_TARGET 1)
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SURFACE_COLOR_TARGET 1))
      ((NV4097_SET_SURFACE_CLIP_HORIZONTAL (rsx-word NV4097_SET_SURFACE_CLIP_HORIZONTAL :x 0 :w 64))
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SURFACE_CLIP_HORIZONTAL
                  (rsx-word NV4097_SET_SURFACE_CLIP_HORIZONTAL :x 0 :w *rsx-hd-surf-w*)))
      ((NV4097_SET_SURFACE_CLIP_VERTICAL (rsx-word NV4097_SET_SURFACE_CLIP_VERTICAL :y 0 :h 64))
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SURFACE_CLIP_VERTICAL
                  (rsx-word NV4097_SET_SURFACE_CLIP_VERTICAL :y 0 :h *rsx-hd-surf-h*)))
      ((NV4097_SET_SHADER_WINDOW (rsx-word NV4097_SET_SHADER_WINDOW :height 64 :origin 1))
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SHADER_WINDOW
                  (rsx-word NV4097_SET_SHADER_WINDOW :height *rsx-hd-surf-h* :origin 1)))
      ((NV4097_SET_COLOR_MASK #x01010101)
       (rsx-hd-m1 ,buf ,pos NV4097_SET_COLOR_MASK *rsx-hd-color-mask*))
      ((NV4097_SET_SCISSOR_HORIZONTAL (rsx-word NV4097_SET_SCISSOR_HORIZONTAL :x 0 :w 64))
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SCISSOR_HORIZONTAL
                  (rsx-word NV4097_SET_SCISSOR_HORIZONTAL :x *rsx-hd-sc-x* :w *rsx-hd-sc-w*)))
      ((NV4097_SET_SCISSOR_VERTICAL (rsx-word NV4097_SET_SCISSOR_VERTICAL :y 0 :h 64))
       (rsx-hd-m1 ,buf ,pos NV4097_SET_SCISSOR_VERTICAL
                  (rsx-word NV4097_SET_SCISSOR_VERTICAL :y *rsx-hd-sc-y* :h *rsx-hd-sc-h*)))
      ((NV4097_SET_VIEWPORT_HORIZONTAL (rsx-word NV4097_SET_VIEWPORT_HORIZONTAL :x 0 :w 64))
       (rsx-hd-m1 ,buf ,pos NV4097_SET_VIEWPORT_HORIZONTAL
                  (rsx-word NV4097_SET_VIEWPORT_HORIZONTAL :x *rsx-hd-vp-x* :w *rsx-hd-vp-w*)))
      ((NV4097_SET_VIEWPORT_VERTICAL (rsx-word NV4097_SET_VIEWPORT_VERTICAL :y 0 :h 64))
       (rsx-hd-m1 ,buf ,pos NV4097_SET_VIEWPORT_VERTICAL
                  (rsx-word NV4097_SET_VIEWPORT_VERTICAL :y *rsx-hd-vp-y* :h *rsx-hd-vp-h*)))))

  (defun rsx-hd-expand-entries (entries)
    "Expand any (:SPLICE FORM) directives inside ENTRIES at compile time."
    (let ((out nil))
      (dolist (e entries (nreverse out))
        (if (and (consp e) (eq (car e) :splice))
            (dolist (se (eval (second e))) (push se out))
            (push e out)))))

  (defun rsx-hd-eval-spec (spec)
    "Evaluate compile-time argument forms inside a planned RSX method SPEC."
    (cons (first spec) (mapcar #'eval (rest spec))))

  (defun rsx-hd-spec-key (item)
    "Normalized matching key for a planned RSX item: (head-name index begin-nonzero-p)."
    (let* ((raw (if (core::cmd-tagged-p item) (core::cmd-tagged-item item) item))
           (head (first raw))
           (sym (if (consp head) (first head) head))
           (idx (if (consp head) (second head) 0))
           (args (rest raw))
           (bnz (if (string= (symbol-name sym) "NV4097_SET_BEGIN_END")
                    (if (and (integerp (first args)) (/= (first args) 0)) 1 0)
                    0)))
      (list (symbol-name sym) idx bnz)))

  (defun rsx-hd-emit-literal-item (buf pos item)
    "Generate static-subset code to emit a solver-synthesized barrier or literal item into BUF at POS."
    (let* ((raw (if (core::cmd-tagged-p item) (core::cmd-tagged-item item) item))
           (head (first raw))
           (args (rest raw))
           (off (rsx-item-address head))
           (cnt (length args)))
      `(progn
         (setf (aref ,buf ,pos) ,(rsx-header off cnt nil))
         (incf ,pos)
         ,@(loop for a in args
                 collect `(progn (setf (aref ,buf ,pos) ,(if (floatp a) (f32-bits a) (logand a #xFFFFFFFF)))
                                 (incf ,pos)))))))

(defmacro rsx-hd-dma (space)
  "Compile-time canonical DMA context handle for RSX memory SPACE."
  (rsx-dma-for-space space))

(defmacro rsx-hd-offset (method &optional (idx 0))
  "Compile-time byte offset of RSX method METHOD (element IDX) from DEFMETHOD-RSX."
  (rsx-item-address (if (= idx 0) method (list method idx))))

(defmacro rsx-hd-m1 (buf pos method val &optional (idx 0))
  "Emit a 1-argument RSX method packet into BUF at POS (resolved from DEFMETHOD-RSX at compile time)."
  (let ((off (rsx-item-address (if (= idx 0) method (list method idx)))))
    `(progn
       (setf (aref ,buf ,pos) ,(rsx-header off 1 nil)
             (aref ,buf (+ ,pos 1)) (wrap 32 ,val))
       (incf ,pos 2))))

(defmacro rsx-hd-m1-idx (buf pos method idx val)
  "Emit a 1-argument RSX method packet at runtime unit IDX using compile-time base and stride."
  (let* ((info (or (rsx-find-method method) (error "rsx-hd-m1-idx: unknown RSX method ~S" method)))
         (base (rmi-base info))
         (stride (rmi-stride info)))
    `(progn
       (setf (aref ,buf ,pos) (logior ,(ash 1 18) (+ ,base (* ,idx ,stride)))
             (aref ,buf (+ ,pos 1)) (wrap 32 ,val))
       (incf ,pos 2))))

(defmacro rsx-hd-mn (buf pos method idx &rest vals)
  "Emit an incrementing N-argument RSX method packet into BUF at POS."
  (let ((off (rsx-item-address (if (= idx 0) method (list method idx))))
        (n (length vals)))
    `(progn
       (setf (aref ,buf ,pos) ,(rsx-header off n nil))
       (incf ,pos)
       ,@(loop for v in vals
               collect `(progn (setf (aref ,buf ,pos) (wrap 32 ,v)) (incf ,pos))))))

(defmacro rsx-hd-planned (plan-name buf pos (&key pre-stages context complete-context (insert-barriers t)
                                                 barrier-guards)
                          &body raw-entries)
  "Derive the legal RSX method emission order at compile time via RSX-PLAN-ORDER.
   Optional PRE-STAGES establish the entry context (e.g. external memory writes, a prior draw, or
   a prior NV0039 copy) without emitting the pre-stages themselves. Each entry is (SPEC . RUNTIME-FORMS),
   or (:SPLICE FORM) to splice shared compile-time entries. Any barrier synthesized by the solver is
   emitted automatically at its exact solver-derived position; BARRIER-GUARDS entries have the shape
   (METHOD-NAME GUARD-FORM . POST-EMIT-FORMS), running POST-EMIT-FORMS only when the barrier fires."
  (let* ((entries (rsx-hd-expand-entries raw-entries))
         (specs (mapcar (lambda (e) (rsx-hd-eval-spec (first e))) entries))
         (eval-pre (mapcar (lambda (st)
                             (if (and (consp st) (eq (car st) :external-write))
                                 st
                                 (mapcar #'rsx-hd-eval-spec st)))
                           pre-stages))
         (ctx0 (if context (eval context) (make-cmd-context)))
         (ctx (if eval-pre
                  (multiple-value-bind (_o pre-ctx _r)
                      (rsx-plan-stages eval-pre :context ctx0 :complete-context nil :insert-barriers nil)
                    (declare (ignore _o _r))
                    pre-ctx)
                  ctx0)))
    (multiple-value-bind (ordered final-ctx rep)
        (rsx-plan-order specs :context ctx :complete-context complete-context :insert-barriers insert-barriers)
      (declare (ignore final-ctx rep))
      (setq *rsx-hd-plans* (cons (cons plan-name ordered) (remove plan-name *rsx-hd-plans* :key #'car)))
      (let ((table (make-hash-table :test #'equal))
            (forms nil))
        (loop for e in entries
              for sp in specs do
          (let ((k (rsx-hd-spec-key sp)))
            (when (gethash k table)
              (error "hostdraw ~S: duplicate spec key ~S" plan-name k))
            (setf (gethash k table) (rest e))))
        (dolist (it ordered)
          (let* ((key (rsx-hd-spec-key it))
                 (body (gethash key table)))
            (if body
                (progn
                  (remhash key table)
                  (dolist (f body) (push f forms)))
                ;; Synthesized barrier or initial-state method from the solver
                (let* ((mname (first key))
                       (gspec (assoc mname barrier-guards :test #'string=))
                       (guard (and gspec (second gspec)))
                       (after (and gspec (cddr gspec)))
                       (emit (rsx-hd-emit-literal-item buf pos it))
                       (full (if after `(progn ,emit ,@after) emit)))
                  (push (cond ((null gspec) full)
                              ((eq guard t) full)
                              (t `(when ,guard ,full)))
                        forms)))))
        (when (> (hash-table-count table) 0)
          (let ((left nil))
            (maphash (lambda (k v) (declare (ignore v)) (push k left)) table)
            (error "hostdraw ~S: unconsumed spec keys ~S" plan-name left)))
        `(progn ,@(nreverse forms))))))

(defmacro def-rsx-hd-state (reset-fn &body defs)
  "Declare flat u32 hostdraw state globals (declaim + defparameter) and RESET-FN from one table."
  `(progn
     (declaim (type u32 ,@(mapcar #'first defs)))
     ,@(loop for (var val . doc) in defs
             collect `(defparameter ,var ,val ,@doc))
     (defun ,reset-fn ()
       ,@(loop for (var val) in defs
               collect `(setq ,var ,val))
       nil)))

;;; ---- Flat runtime state block (zero heap allocation, C99-lowerable) -------------------------------

(def-rsx-hd-state rsx-hd-reset-scalars
  (*rsx-hd-surf-off* 0)
  (*rsx-hd-surf-pitch* 256)
  (*rsx-hd-surf-w* 64)
  (*rsx-hd-surf-h* 64)
  (*rsx-hd-surf-fmt* 8 "CELL_GCM_SURFACE_A8R8G8B8")
  (*rsx-hd-depth-off* #x10000)
  (*rsx-hd-depth-pitch* 256)
  (*rsx-hd-depth-fmt* 2 "CELL_GCM_SURFACE_Z24S8")

  (*rsx-hd-vp-x* 0)
  (*rsx-hd-vp-y* 0)
  (*rsx-hd-vp-w* 64)
  (*rsx-hd-vp-h* 64)
  (*rsx-hd-vp-ox* (f32-bits 32.0))
  (*rsx-hd-vp-oy* (f32-bits 32.0))
  (*rsx-hd-vp-oz* (f32-bits 0.5))
  (*rsx-hd-vp-sx* (f32-bits 32.0))
  (*rsx-hd-vp-sy* (f32-bits 32.0))
  (*rsx-hd-vp-sz* (f32-bits 0.5))
  (*rsx-hd-sc-x* 0)
  (*rsx-hd-sc-y* 0)
  (*rsx-hd-sc-w* 64)
  (*rsx-hd-sc-h* 64)

  (*rsx-hd-color-mask* #x01010101)
  (*rsx-hd-depth-en* 0)
  (*rsx-hd-depth-write* 0)
  (*rsx-hd-depth-func* (gfx->rsx compare-op (gfx-code compare-op less)))
  (*rsx-hd-blend-en* 0)
  (*rsx-hd-blend-sf*
    (rsx-word NV4097_SET_BLEND_FUNC_SFACTOR
              :rgb (gfx->rsx blend-factor (gfx-code blend-factor one))
              :alpha (gfx->rsx blend-factor (gfx-code blend-factor one))))
  (*rsx-hd-blend-df* 0)
  (*rsx-hd-blend-eq*
    (rsx-word NV4097_SET_BLEND_EQUATION
              :rgb (gfx->rsx blend-op (gfx-code blend-op add))
              :alpha (gfx->rsx blend-op (gfx-code blend-op add))))
  (*rsx-hd-shade-mode* (gfx->rsx shade-model (gfx-code shade-model smooth)))
  (*rsx-hd-cull-en* 0)
  (*rsx-hd-front-face* (gfx->rsx front-face (gfx-code front-face counter-clockwise)))

  (*rsx-hd-clear-color* #xFF000000)
  (*rsx-hd-clear-zstencil* #xFFFFFF00)
  (*rsx-hd-clear-mask* #xF3)

  (*rsx-hd-tex-en* 0)
  (*rsx-hd-tex-off* #x30000)
  (*rsx-hd-tex-loc* 1 "1 local VRAM, 2 main RAM")
  (*rsx-hd-tex-fmt* #xA5 "linear A8R8G8B8")
  (*rsx-hd-tex-w* 8)
  (*rsx-hd-tex-h* 8)
  (*rsx-hd-tex-pitch* 32)
  (*rsx-hd-tex-min* 1 "1 nearest, 2 linear")
  (*rsx-hd-tex-mag* 1 "1 nearest, 2 linear")
  (*rsx-hd-tex-wrap-s* (gfx->rsx address-mode (gfx-code address-mode clamp-to-edge)))
  (*rsx-hd-tex-wrap-t* (gfx->rsx address-mode (gfx-code address-mode clamp-to-edge)))
  (*rsx-hd-tex-levels* 1)
  (*rsx-hd-tex-border* 0)
  (*rsx-hd-tex-remap* (rsx-word NV4097_SET_TEXTURE_CONTROL1 :sources #xE4 :choices #xAA))

  (*rsx-hd-vp-nwords* 0)
  (*rsx-hd-vp-start* 0)
  (*rsx-hd-vp-in-mask* 1)
  (*rsx-hd-vp-out-mask* #x21)
  (*rsx-hd-vp-nconsts* 0)
  (*rsx-hd-fp-off* #x20000)
  (*rsx-hd-fp-loc* 1 "1 local VRAM, 2 main RAM")
  (*rsx-hd-fp-control* (rsx-word NV4097_SET_SHADER_CONTROL :registers 2 :bit-10 1 :whole 1))

  (*rsx-hd-topology* (gfx->rsx topology (gfx-code topology triangle-list)))
  (*rsx-hd-first* 0)
  (*rsx-hd-count* 0)
  (*rsx-hd-error* +rsx-hd-err-none+))

;; Cross-emitter hardware hazard trackers: survive RSX-HD-RESET so an in-flight copy, dirty ROP surface,
;; or stale cache is still drained/invalidated before the next draw or clear; reset via RSX-HD-RESET-HW.
(def-rsx-hd-state rsx-hd-reset-hw-scalars
  (*rsx-hd-tex-dirty* 0)
  (*rsx-hd-va-dirty* 0)
  (*rsx-hd-local-dma* (rsx-hd-dma :gddr3))
  (*rsx-hd-dma-pending* 0)
  (*rsx-hd-dc-n* 0)
  (*rsx-hd-dc-all* 0)
  (*rsx-hd-dd-n* 0)
  (*rsx-hd-dd-all* 0)
  (*rsx-hd-st-n* 0)
  (*rsx-hd-st-all* 0)
  (*rsx-hd-stm-n* 0)
  (*rsx-hd-stm-all* 0))

(declaim (type u32 *rsx-hd-refusals* *rsx-hd-err-logged*)
         (type (simple-array u32 (2048)) *rsx-hd-vp-words*)
         (type (simple-array u32 (256)) *rsx-hd-vp-consts*)
         (type (simple-array u8 (16)) *rsx-hd-va-en*)
         (type (simple-array u32 (16)) *rsx-hd-va-off* *rsx-hd-va-fmt*
               *rsx-hd-dc-off* *rsx-hd-dc-span*
               *rsx-hd-dd-off* *rsx-hd-dd-span*
               *rsx-hd-st-off* *rsx-hd-st-span*
               *rsx-hd-stm-off* *rsx-hd-stm-span*)
         (type (simple-array u8 (4)) *rsx-hd-tex-u-en*)
         (type (simple-array u32 (4)) *rsx-hd-tex-u-off* *rsx-hd-tex-u-loc* *rsx-hd-tex-u-fmt*
               *rsx-hd-tex-u-w* *rsx-hd-tex-u-h* *rsx-hd-tex-u-pitch* *rsx-hd-tex-u-min* *rsx-hd-tex-u-mag*
               *rsx-hd-tex-u-wrap-s* *rsx-hd-tex-u-wrap-t* *rsx-hd-tex-u-levels* *rsx-hd-tex-u-border*
               *rsx-hd-tex-u-remap*))

(defparameter *rsx-hd-refusals* 0)
(defparameter *rsx-hd-err-logged* 0)
(defvar *rsx-hd-vp-words* (make-array 2048 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-vp-consts* (make-array 256 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-va-en* (make-array 16 :element-type 'u8 :initial-element 0))
(defvar *rsx-hd-va-off* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-va-fmt* (make-array 16 :element-type 'u32 :initial-element 2))

(defvar *rsx-hd-tex-u-en* (make-array 4 :element-type 'u8 :initial-element 0))
(defvar *rsx-hd-tex-u-off* (make-array 4 :element-type 'u32 :initial-element #x30000))
(defvar *rsx-hd-tex-u-loc* (make-array 4 :element-type 'u32 :initial-element 1))
(defvar *rsx-hd-tex-u-fmt* (make-array 4 :element-type 'u32 :initial-element #xA5))
(defvar *rsx-hd-tex-u-w* (make-array 4 :element-type 'u32 :initial-element 8))
(defvar *rsx-hd-tex-u-h* (make-array 4 :element-type 'u32 :initial-element 8))
(defvar *rsx-hd-tex-u-pitch* (make-array 4 :element-type 'u32 :initial-element 32))
(defvar *rsx-hd-tex-u-min* (make-array 4 :element-type 'u32 :initial-element 1))
(defvar *rsx-hd-tex-u-mag* (make-array 4 :element-type 'u32 :initial-element 1))
(defvar *rsx-hd-tex-u-wrap-s* (make-array 4 :element-type 'u32 :initial-element 3))
(defvar *rsx-hd-tex-u-wrap-t* (make-array 4 :element-type 'u32 :initial-element 3))
(defvar *rsx-hd-tex-u-levels* (make-array 4 :element-type 'u32 :initial-element 1))
(defvar *rsx-hd-tex-u-border* (make-array 4 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-tex-u-remap* (make-array 4 :element-type 'u32
                                         :initial-element (rsx-word NV4097_SET_TEXTURE_CONTROL1 :sources #xE4 :choices #xAA)))

(defvar *rsx-hd-dc-off* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-dc-span* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-dd-off* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-dd-span* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-st-off* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-st-span* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-stm-off* (make-array 16 :element-type 'u32 :initial-element 0))
(defvar *rsx-hd-stm-span* (make-array 16 :element-type 'u32 :initial-element 0))

;;; ---- Runtime limit refusal & cross-emitter hazard tracking (static subset) ------------------------

(defun rsx-hd-refuse (code)
  "Record a limit refusal CODE, count it in *RSX-HD-REFUSALS*, and name it once on host output."
  (declare (type u32 code))
  (setq *rsx-hd-error* code)
  (incf *rsx-hd-refusals*)
  (let ((bit (ash 1 code)))
    (declare (type u32 bit))
    (when (= (logand *rsx-hd-err-logged* bit) 0)
      (setq *rsx-hd-err-logged* (logior *rsx-hd-err-logged* bit))
      (cond
        ((= code +rsx-hd-err-buf-overflow+)
         (host-write-string "rsx hostdraw: refused emit exceeding 4096-word buffer capacity"))
        ((= code +rsx-hd-err-vp-words+)
         (host-write-string "rsx hostdraw: refused vertex program exceeding 2048 words"))
        ((= code +rsx-hd-err-vp-consts+)
         (host-write-string "rsx hostdraw: refused vertex constants exceeding 256 words"))
        ((= code +rsx-hd-err-surf-dim+)
         (host-write-string "rsx hostdraw: refused surface dimension outside 1..4095"))
        ((= code +rsx-hd-err-va-index+)
         (host-write-string "rsx hostdraw: refused vertex attribute index outside 0..15"))
        (t
         (host-write-string "rsx hostdraw: refused invalid emitter state")))
      (host-newline)))
  nil)

(defun rsx-hd-surf-dims-valid-p ()
  "Non-zero when surface width and height fit 1..4095 (SET_SHADER_WINDOW height is 12-bit)."
  (if (and (>= *rsx-hd-surf-w* 1) (<= *rsx-hd-surf-w* +rsx-hd-max-surf-w+)
           (>= *rsx-hd-surf-h* 1) (<= *rsx-hd-surf-h* +rsx-hd-max-surf-h+))
      1 0))

(defun rsx-hd-spans-overlap-p (o1 s1 o2 s2)
  "Non-zero when byte ranges [O1, O1+S1) and [O2, O2+S2) overlap (u64 arithmetic, no u32 wrap)."
  (declare (type u32 o1 s1 o2 s2))
  (if (or (= s1 0) (= s2 0))
      0
      (let ((a0 o1) (as s1) (b0 o2) (bs s2))
        (declare (type u64 a0 as b0 bs))
        (if (and (< a0 (+ b0 bs)) (< b0 (+ a0 as))) 1 0))))

(defun rsx-hd-range-hits-p (offs spans n all off span)
  "Non-zero when [OFF, OFF+SPAN) overlaps any entry in OFFS/SPANS[0..N-1] (or ALL=1)."
  (declare (type (simple-array u32 (16)) offs spans)
           (type u32 n all off span))
  (if (= span 0)
      0
      (if (= all 1)
          1
          (let ((hit 0))
            (declare (type u32 hit))
            (dotimes (i n)
              (when (= (rsx-hd-spans-overlap-p off span (aref offs i) (aref spans i)) 1)
                (setq hit 1)))
            hit))))

(defmacro def-rsx-hd-range-adder (name offs spans n all)
  "Define a static-subset range-set insertion helper for OFFS/SPANS/N/ALL."
  `(defun ,name (off span)
     (declare (type u32 off span))
     (when (> span 0)
       (let ((found 0))
         (declare (type u32 found))
         (dotimes (i ,n)
           (when (and (= (aref ,offs i) off) (= (aref ,spans i) span))
             (setq found 1)))
         (when (= found 0)
           (if (< ,n +rsx-hd-max-ranges+)
               (progn (setf (aref ,offs ,n) off (aref ,spans ,n) span) (incf ,n))
               (setq ,all 1)))))
     nil))

(def-rsx-hd-range-adder rsx-hd-add-dc *rsx-hd-dc-off* *rsx-hd-dc-span* *rsx-hd-dc-n* *rsx-hd-dc-all*)
(def-rsx-hd-range-adder rsx-hd-add-dd *rsx-hd-dd-off* *rsx-hd-dd-span* *rsx-hd-dd-n* *rsx-hd-dd-all*)
(def-rsx-hd-range-adder rsx-hd-add-st *rsx-hd-st-off* *rsx-hd-st-span* *rsx-hd-st-n* *rsx-hd-st-all*)
(def-rsx-hd-range-adder rsx-hd-add-stm *rsx-hd-stm-off* *rsx-hd-stm-span* *rsx-hd-stm-n* *rsx-hd-stm-all*)

(defun rsx-hd-on-wait-idle ()
  "Record the effect of NV4097_WAIT_FOR_IDLE: drains DMA and flushes dirty ROP colour/depth caches."
  (setq *rsx-hd-dma-pending* 0
        *rsx-hd-dc-n* 0 *rsx-hd-dc-all* 0
        *rsx-hd-dd-n* 0 *rsx-hd-dd-all* 0)
  nil)

(defun rsx-hd-on-inv-l2 ()
  "Record the effect of NV4097_INVALIDATE_L2: clears *RSX-HD-TEX-DIRTY* and flushed stale ranges,
   retaining any render target still sitting in dirty ROP write caches (matching effects.lisp)."
  (setq *rsx-hd-tex-dirty* 0
        *rsx-hd-st-n* 0
        *rsx-hd-st-all* (logior *rsx-hd-dc-all* *rsx-hd-dd-all*)
        *rsx-hd-stm-n* 0
        *rsx-hd-stm-all* 0)
  (dotimes (i *rsx-hd-dc-n*)
    (rsx-hd-add-st (aref *rsx-hd-dc-off* i) (aref *rsx-hd-dc-span* i)))
  (dotimes (i *rsx-hd-dd-n*)
    (rsx-hd-add-st (aref *rsx-hd-dd-off* i) (aref *rsx-hd-dd-span* i)))
  nil)

(defun rsx-hd-mul-span (a b)
  "Saturating u32 product A * B (avoids u32 wrap to 0 on large pitches)."
  (declare (type u32 a b))
  (let ((aw a) (bw b))
    (declare (type u64 aw bw))
    (let ((p (* aw bw)))
      (declare (type u64 p))
      (if (> p #xFFFFFFFF) #xFFFFFFFF (wrap 32 p)))))

(defun rsx-hd-tex-span-u (u)
  "Conservative byte span of texture unit U (1..3)."
  (declare (type u32 u))
  (let* ((pitch (aref *rsx-hd-tex-u-pitch* u))
         (w (aref *rsx-hd-tex-u-w* u))
         (h (aref *rsx-hd-tex-u-h* u))
         (levels (aref *rsx-hd-tex-u-levels* u))
         (base (if (> pitch 0) (rsx-hd-mul-span pitch h) (rsx-hd-mul-span (rsx-hd-mul-span w h) 4)))
         (span (if (> levels 1) (rsx-hd-mul-span base 2) base)))
    (declare (type u32 pitch w h levels base span))
    span))

(defun rsx-hd-tex-span ()
  "Conservative byte span of texture unit 0, matching RSX-TEXTURE-BYTE-SPAN in effects.lisp."
  (let* ((base (if (> *rsx-hd-tex-pitch* 0)
                   (rsx-hd-mul-span *rsx-hd-tex-pitch* *rsx-hd-tex-h*)
                   (rsx-hd-mul-span (rsx-hd-mul-span *rsx-hd-tex-w* *rsx-hd-tex-h*) 4)))
         (span (if (> *rsx-hd-tex-levels* 1) (rsx-hd-mul-span base 2) base)))
    (declare (type u32 base span))
    span))

(defun rsx-hd-clear-needs-wait-p ()
  "Non-zero when RSX-HD-EMIT-CLEAR requires the planner-synthesized NV4097_WAIT_FOR_IDLE."
  (let* ((has-c (if (/= (logand *rsx-hd-clear-mask* #xF0) 0) 1 0))
         (has-z (if (/= (logand *rsx-hd-clear-mask* #x03) 0) 1 0))
         (c-span (rsx-hd-mul-span *rsx-hd-surf-pitch* *rsx-hd-surf-h*))
         (z-span (rsx-hd-mul-span *rsx-hd-depth-pitch* *rsx-hd-surf-h*)))
    (declare (type u32 has-c has-z c-span z-span))
    (if (or (and (or (= has-c 1) (= has-z 1)) (= *rsx-hd-dma-pending* 1))
            (and (= has-c 1)
                 (= (rsx-hd-range-hits-p *rsx-hd-dd-off* *rsx-hd-dd-span*
                                         *rsx-hd-dd-n* *rsx-hd-dd-all*
                                         *rsx-hd-surf-off* c-span) 1))
            (and (= has-z 1)
                 (= (rsx-hd-range-hits-p *rsx-hd-dc-off* *rsx-hd-dc-span*
                                         *rsx-hd-dc-n* *rsx-hd-dc-all*
                                         *rsx-hd-depth-off* z-span) 1)))
        1 0)))

(defun rsx-hd-draw-needs-wait-p ()
  "Non-zero when RSX-HD-EMIT-DRAW requires the planner-synthesized NV4097_WAIT_FOR_IDLE."
  (if (= *rsx-hd-count* 0)
      0
      (let* ((c-span (rsx-hd-mul-span *rsx-hd-surf-pitch* *rsx-hd-surf-h*))
             (z-span (rsx-hd-mul-span *rsx-hd-depth-pitch* *rsx-hd-surf-h*))
             (t-span (if (= *rsx-hd-tex-en* 1) (rsx-hd-tex-span) 0))
             (z-active (if (or (= *rsx-hd-depth-en* 1) (= *rsx-hd-depth-write* 1)) 1 0))
             (hit (if (or (= *rsx-hd-dma-pending* 1)
                          (= (rsx-hd-range-hits-p *rsx-hd-dd-off* *rsx-hd-dd-span*
                                                  *rsx-hd-dd-n* *rsx-hd-dd-all*
                                                  *rsx-hd-surf-off* c-span) 1)
                          (and (= z-active 1)
                               (= (rsx-hd-range-hits-p *rsx-hd-dc-off* *rsx-hd-dc-span*
                                                       *rsx-hd-dc-n* *rsx-hd-dc-all*
                                                       *rsx-hd-depth-off* z-span) 1))
                          (and (= *rsx-hd-tex-en* 1)
                               (or (= (rsx-hd-range-hits-p *rsx-hd-dc-off* *rsx-hd-dc-span*
                                                           *rsx-hd-dc-n* *rsx-hd-dc-all*
                                                           *rsx-hd-tex-off* t-span) 1)
                                   (= (rsx-hd-range-hits-p *rsx-hd-dd-off* *rsx-hd-dd-span*
                                                           *rsx-hd-dd-n* *rsx-hd-dd-all*
                                                           *rsx-hd-tex-off* t-span) 1))))
                      1 0)))
        (declare (type u32 c-span z-span t-span z-active hit))
        (loop for u from 1 to 3 do
          (when (= (aref *rsx-hd-tex-u-en* u) 1)
            (let ((uoff (aref *rsx-hd-tex-u-off* u))
                  (uspan (rsx-hd-tex-span-u u)))
              (declare (type u32 uoff uspan))
              (when (or (= (rsx-hd-range-hits-p *rsx-hd-dc-off* *rsx-hd-dc-span*
                                                *rsx-hd-dc-n* *rsx-hd-dc-all* uoff uspan) 1)
                        (= (rsx-hd-range-hits-p *rsx-hd-dd-off* *rsx-hd-dd-span*
                                                *rsx-hd-dd-n* *rsx-hd-dd-all* uoff uspan) 1))
                (setq hit 1)))))
        hit)))

(defun rsx-hd-draw-needs-l2-p ()
  "Non-zero when RSX-HD-EMIT-DRAW requires the planner-synthesized NV4097_INVALIDATE_L2."
  (let ((any-en (if (= *rsx-hd-tex-en* 1) 1 0))
        (stale-hit 0))
    (declare (type u32 any-en stale-hit))
    (when (and (= *rsx-hd-tex-en* 1) (> *rsx-hd-count* 0))
      (let ((span (rsx-hd-tex-span)))
        (declare (type u32 span))
        (when (or (and (/= *rsx-hd-tex-loc* 2)
                       (= (rsx-hd-range-hits-p *rsx-hd-st-off* *rsx-hd-st-span*
                                               *rsx-hd-st-n* *rsx-hd-st-all*
                                               *rsx-hd-tex-off* span) 1))
                  (and (/= *rsx-hd-tex-loc* 1)
                       (= (rsx-hd-range-hits-p *rsx-hd-stm-off* *rsx-hd-stm-span*
                                               *rsx-hd-stm-n* *rsx-hd-stm-all*
                                               *rsx-hd-tex-off* span) 1)))
          (setq stale-hit 1))))
    (loop for u from 1 to 3 do
      (when (= (aref *rsx-hd-tex-u-en* u) 1)
        (setq any-en 1)
        (when (> *rsx-hd-count* 0)
          (let ((uloc (aref *rsx-hd-tex-u-loc* u))
                (uoff (aref *rsx-hd-tex-u-off* u))
                (uspan (rsx-hd-tex-span-u u)))
            (declare (type u32 uloc uoff uspan))
            (when (or (and (/= uloc 2)
                           (= (rsx-hd-range-hits-p *rsx-hd-st-off* *rsx-hd-st-span*
                                                   *rsx-hd-st-n* *rsx-hd-st-all*
                                                   uoff uspan) 1))
                      (and (/= uloc 1)
                           (= (rsx-hd-range-hits-p *rsx-hd-stm-off* *rsx-hd-stm-span*
                                                   *rsx-hd-stm-n* *rsx-hd-stm-all*
                                                   uoff uspan) 1)))
              (setq stale-hit 1))))))
    (if (and (= any-en 1) (or (= *rsx-hd-tex-dirty* 1) (= stale-hit 1))) 1 0)))

(defun rsx-hd-draw-word-count (need-wait need-l2 need-vc)
  "Exact u32 word count emitted by RSX-HD-EMIT-DRAW for current state and barrier flags."
  (declare (type u32 need-wait need-l2 need-vc))
  (let* ((base 112) ; 35 fixed m1 (70) + 2 mn4 viewport (10) + 2 bulk16 VA (34) - 2 tex0-control0 accounted below = 112
         (tex-w (if (= *rsx-hd-tex-en* 1) 18 2))
         (tex-u-w 0)
         (vp-w (if (> *rsx-hd-vp-nwords* 0)
                   (+ 2 *rsx-hd-vp-nwords* (ash (+ *rsx-hd-vp-nwords* 31) -5))
                   0))
         (vc-chunks (if (> *rsx-hd-vp-nconsts* 0) (ash (+ *rsx-hd-vp-nconsts* 31) -5) 0))
         (vc-w (if (> vc-chunks 0)
                   (+ (* 2 vc-chunks) *rsx-hd-vp-nconsts* vc-chunks)
                   0))
         (da-w (if (> *rsx-hd-count* 0)
                   (* 2 (ash (+ *rsx-hd-count* 255) -8))
                   0))
         (bar-w (* 2 (+ need-wait need-l2 need-vc))))
    (declare (type u32 base tex-w tex-u-w vp-w vc-chunks vc-w da-w bar-w))
    (loop for u from 1 to 3 do
      (when (= (aref *rsx-hd-tex-u-en* u) 1)
        (incf tex-u-w 18)))
    (+ base tex-w tex-u-w vp-w vc-w da-w bar-w)))

;;; ---- State configuration helpers ------------------------------------------------------------------

(defun rsx-hd-reset ()
  "Reset per-call draw/clear parameters to neutral defaults without clearing cross-emitter hardware
   hazard trackers (in-flight DMA, dirty ROP targets, stale L2/vertex caches)."
  (rsx-hd-reset-scalars)
  (dotimes (i 16)
    (setf (aref *rsx-hd-va-en* i) 0 (aref *rsx-hd-va-off* i) 0 (aref *rsx-hd-va-fmt* i) 2))
  (dotimes (u 4)
    (setf (aref *rsx-hd-tex-u-en* u) 0))
  nil)

(defun rsx-hd-set-tex-u (u en loc off fmt remap w h pitch levels min mag wrap-s wrap-t border)
  "Configure texture unit U (0..3); unit 0 also updates the unit-0 scalar state."
  (declare (type u32 u en loc off fmt remap w h pitch levels min mag wrap-s wrap-t border))
  (when (< u 4)
    (setf (aref *rsx-hd-tex-u-en* u) (logand en 1)
          (aref *rsx-hd-tex-u-loc* u) loc (aref *rsx-hd-tex-u-off* u) off
          (aref *rsx-hd-tex-u-fmt* u) fmt (aref *rsx-hd-tex-u-remap* u) remap
          (aref *rsx-hd-tex-u-w* u) w (aref *rsx-hd-tex-u-h* u) h
          (aref *rsx-hd-tex-u-pitch* u) pitch (aref *rsx-hd-tex-u-levels* u) levels
          (aref *rsx-hd-tex-u-min* u) min (aref *rsx-hd-tex-u-mag* u) mag
          (aref *rsx-hd-tex-u-wrap-s* u) wrap-s (aref *rsx-hd-tex-u-wrap-t* u) wrap-t
          (aref *rsx-hd-tex-u-border* u) border)
    (when (= u 0)
      (setq *rsx-hd-tex-en* (logand en 1) *rsx-hd-tex-loc* loc *rsx-hd-tex-off* off
            *rsx-hd-tex-fmt* fmt *rsx-hd-tex-remap* remap *rsx-hd-tex-w* w *rsx-hd-tex-h* h
            *rsx-hd-tex-pitch* pitch *rsx-hd-tex-levels* levels *rsx-hd-tex-min* min
            *rsx-hd-tex-mag* mag *rsx-hd-tex-wrap-s* wrap-s *rsx-hd-tex-wrap-t* wrap-t
            *rsx-hd-tex-border* border)))
  nil)

(defun rsx-hd-reset-hw ()
  "Reset both draw/clear parameters and cross-emitter hardware hazard trackers for a fresh FIFO."
  (rsx-hd-reset)
  (rsx-hd-reset-hw-scalars)
  nil)

(defun rsx-hd-set-viewport (x y w h)
  "Configure viewport (X Y W H) for depth in [0, 1] with depth-negative-one (OpenGL/RSX clip)."
  (declare (type u32 x y w h))
  (let* ((hw (* 0.5 (float w 1.0)))
         (hh (* 0.5 (float h 1.0)))
         (ox (+ (float x 1.0) hw))
         (oy (+ (float y 1.0) hh)))
    (declare (type single-float hw hh ox oy))
    (setq *rsx-hd-vp-x* x *rsx-hd-vp-y* y *rsx-hd-vp-w* w *rsx-hd-vp-h* h
          *rsx-hd-vp-ox* (f32-bits ox) *rsx-hd-vp-oy* (f32-bits oy) *rsx-hd-vp-oz* (f32-bits 0.5)
          *rsx-hd-vp-sx* (f32-bits hw) *rsx-hd-vp-sy* (f32-bits hh) *rsx-hd-vp-sz* (f32-bits 0.5)))
  nil)

(defun rsx-hd-set-scissor (x y w h)
  (declare (type u32 x y w h))
  (setq *rsx-hd-sc-x* x *rsx-hd-sc-y* y *rsx-hd-sc-w* w *rsx-hd-sc-h* h)
  nil)

(defun rsx-hd-set-va (idx offset type size stride)
  "Enable vertex attribute array IDX at OFFSET (bit 31: 1 main RAM, 0 VRAM), TYPE/SIZE/STRIDE."
  (declare (type u32 idx offset type size stride))
  (if (>= idx +rsx-hd-max-va+)
      (rsx-hd-refuse +rsx-hd-err-va-index+)
      (setf (aref *rsx-hd-va-en* idx) 1
            (aref *rsx-hd-va-off* idx) offset
            (aref *rsx-hd-va-fmt* idx) (rsx-word NV4097_SET_VERTEX_DATA_ARRAY_FORMAT
                                                 :type type :size size :stride stride)))
  nil)

(defun rsx-hd-surface-format-word ()
  "NV4097_SET_SURFACE_FORMAT word for linear colour + depth target."
  (rsx-word NV4097_SET_SURFACE_FORMAT
            :color *rsx-hd-surf-fmt*
            :depth *rsx-hd-depth-fmt*
            :type 1 ; linear pitch surface
            :width (integer-length (if (> *rsx-hd-surf-w* 1) (- *rsx-hd-surf-w* 1) 0))
            :height (integer-length (if (> *rsx-hd-surf-h* 1) (- *rsx-hd-surf-h* 1) 0))))

;;; ---- Compile-time-planned FIFO emitters -----------------------------------------------------------

(defun rsx-hd-emit-init (buf pos local-dma main-dma)
  "Emit RSX 3D class binding, context DMAs, pitches B..D, and neutral 3D defaults queried from
   effects.lisp's :INITIAL table and ordered at compile time by RSX-PLAN-ORDER -> new POS."
  (declare (type (simple-array u32 (4096)) buf) (type u32 pos local-dma main-dma))
  (let ((needed #.(rsx-hd-init-word-count)))
    (declare (type u32 needed))
    (if (or (> pos +rsx-hd-buf-cap+) (> needed (- +rsx-hd-buf-cap+ pos)))
        (progn (rsx-hd-refuse +rsx-hd-err-buf-overflow+) pos)
        (progn
          (setq *rsx-hd-local-dma* local-dma)
          (rsx-hd-planned :init buf pos (:complete-context nil :insert-barriers nil)
            (:splice (rsx-hd-init-entries 'buf 'pos 'local-dma 'main-dma)))
          pos))))

(defun rsx-hd-emit-clear (buf pos)
  "Emit surface setup, planner-derived cross-emitter wait when needed, and CLEAR_SURFACE -> new POS."
  (declare (type (simple-array u32 (4096)) buf) (type u32 pos))
  (if (= (rsx-hd-surf-dims-valid-p) 0)
      (progn (rsx-hd-refuse +rsx-hd-err-surf-dim+) pos)
      (let* ((need-wait (rsx-hd-clear-needs-wait-p))
             (needed (+ 34 (* 2 need-wait))))
        (declare (type u32 need-wait needed))
        (if (or (> pos +rsx-hd-buf-cap+) (> needed (- +rsx-hd-buf-cap+ pos)))
            (progn (rsx-hd-refuse +rsx-hd-err-buf-overflow+) pos)
            (progn
              (rsx-hd-planned :clear buf pos
                  (:pre-stages (((NV4097_SET_OBJECT #x31337000)
                                 (NV4097_SET_SURFACE_PITCH_A 256)
                                 (NV4097_SET_SURFACE_COLOR_AOFFSET 0)
                                 (NV4097_SET_SURFACE_CLIP_VERTICAL
                                  (rsx-word NV4097_SET_SURFACE_CLIP_VERTICAL :y 0 :h 64))
                                 (NV4097_CLEAR_SURFACE #xF0)
                                 (NV0039_SET_OBJECT #x31337303)
                                 (NV0039_SET_CONTEXT_DMA_NOTIFIES #x66604200)
                                 (NV0039_SET_CONTEXT_DMA_BUFFER_IN (rsx-dma-for-space :gddr3))
                                 (NV0039_SET_CONTEXT_DMA_BUFFER_OUT (rsx-dma-for-space :xdr))
                                 (NV0039_OFFSET_IN 0 0 256 256 256 64
                                                   (rsx-word NV0039_FORMAT :in-stride 1 :out-stride 1))
                                 (NV0039_BUFFER_NOTIFY 0)))
                   :complete-context nil
                   :insert-barriers t
                   :barrier-guards (("NV4097_WAIT_FOR_IDLE" (= need-wait 1) (rsx-hd-on-wait-idle))))
                (:splice (rsx-hd-common-target-entries 'buf 'pos))
                ((NV4097_SET_COLOR_CLEAR_VALUE #xFF000000)
                 (rsx-hd-m1 buf pos NV4097_SET_COLOR_CLEAR_VALUE *rsx-hd-clear-color*))
                ((NV4097_SET_ZSTENCIL_CLEAR_VALUE #xFFFFFF00)
                 (rsx-hd-m1 buf pos NV4097_SET_ZSTENCIL_CLEAR_VALUE *rsx-hd-clear-zstencil*))
                ;; Real NV47/RSX clips CLEAR_SURFACE by scissor (0x08C0/0x08C4) and surface clip alone;
                ;; 0x1D98/0x1D9C do not exist in NV40/NV47 (envytools nv30-40_3d.xml, [PSL1GHT]) and fault PGRAPH (#4676).
                ((NV4097_CLEAR_SURFACE #xF3)
                 (rsx-hd-m1 buf pos NV4097_CLEAR_SURFACE *rsx-hd-clear-mask*)))
              (when (/= (logand *rsx-hd-clear-mask* #xF0) 0)
                (let ((c-span (rsx-hd-mul-span *rsx-hd-surf-pitch* *rsx-hd-surf-h*)))
                  (declare (type u32 c-span))
                  (rsx-hd-add-dc *rsx-hd-surf-off* c-span)
                  (rsx-hd-add-st *rsx-hd-surf-off* c-span)))
              (when (/= (logand *rsx-hd-clear-mask* #x03) 0)
                (let ((z-span (rsx-hd-mul-span *rsx-hd-depth-pitch* *rsx-hd-surf-h*)))
                  (declare (type u32 z-span))
                  (rsx-hd-add-dd *rsx-hd-depth-off* z-span)
                  (rsx-hd-add-st *rsx-hd-depth-off* z-span)))
              pos)))))

(defun rsx-hd-emit-vp-words (buf pos)
  "Emit *RSX-HD-VP-WORDS*[0..*RSX-HD-VP-NWORDS*-1] in 32-word NV4097_SET_TRANSFORM_PROGRAM chunks -> new POS."
  (declare (type (simple-array u32 (4096)) buf) (type u32 pos))
  (let ((from 0) (base (rsx-hd-offset NV4097_SET_TRANSFORM_PROGRAM 0)))
    (declare (type u32 from base))
    (loop while (< from *rsx-hd-vp-nwords*) do
      (let ((chunk (min 32 (- *rsx-hd-vp-nwords* from))))
        (declare (type u32 chunk))
        (setf (aref buf pos) (rsx-header base chunk nil))
        (incf pos)
        (dotimes (k chunk)
          (setf (aref buf pos) (aref *rsx-hd-vp-words* (+ from k)))
          (incf pos))
        (incf from chunk))))
  pos)

(defun rsx-hd-emit-vp-consts (buf pos)
  "Emit *RSX-HD-VP-CONSTS*[0..*RSX-HD-VP-NCONSTS*-1] in 32-word NV4097_SET_TRANSFORM_CONSTANT chunks,
   advancing NV4097_SET_TRANSFORM_CONSTANT_LOAD before each subsequent chunk -> new POS."
  (declare (type (simple-array u32 (4096)) buf) (type u32 pos))
  (let ((from 0) (base (rsx-hd-offset NV4097_SET_TRANSFORM_CONSTANT 0)))
    (declare (type u32 from base))
    (loop while (< from *rsx-hd-vp-nconsts*) do
      (when (> from 0)
        (rsx-hd-m1 buf pos NV4097_SET_TRANSFORM_CONSTANT_LOAD (ash from -2)))
      (let ((chunk (min 32 (- *rsx-hd-vp-nconsts* from))))
        (declare (type u32 chunk))
        (setf (aref buf pos) (rsx-header base chunk nil))
        (incf pos)
        (dotimes (k chunk)
          (setf (aref buf pos) (aref *rsx-hd-vp-consts* (+ from k)))
          (incf pos))
        (incf from chunk))))
  pos)

(defun rsx-hd-emit-draw (buf pos)
  "Emit a full 3D RSX draw (surface, viewport, scissor, depth/blend, texture 0, VP, FP, vertex arrays,
   synthesized cross-emitter flushes/invalidations when required, SET_BEGIN_END + DRAW_ARRAYS) ordered
   at compile time by RSX-PLAN-STAGES -> new POS."
  (declare (type (simple-array u32 (4096)) buf) (type u32 pos))
  (cond
    ((> *rsx-hd-vp-nwords* +rsx-hd-max-vp-words+)
     (rsx-hd-refuse +rsx-hd-err-vp-words+) pos)
    ((> *rsx-hd-vp-nconsts* +rsx-hd-max-vp-consts+)
     (rsx-hd-refuse +rsx-hd-err-vp-consts+) pos)
    ((= (rsx-hd-surf-dims-valid-p) 0)
     (rsx-hd-refuse +rsx-hd-err-surf-dim+) pos)
    ((> *rsx-hd-count* 524288)
     (rsx-hd-refuse +rsx-hd-err-buf-overflow+) pos)
    (t
     (let* ((need-wait (rsx-hd-draw-needs-wait-p))
            (need-l2 (rsx-hd-draw-needs-l2-p))
            (need-vc (if (= *rsx-hd-va-dirty* 1) 1 0))
            (needed (rsx-hd-draw-word-count need-wait need-l2 need-vc)))
       (declare (type u32 need-wait need-l2 need-vc needed))
       (if (or (> pos +rsx-hd-buf-cap+) (> needed (- +rsx-hd-buf-cap+ pos)))
           (progn (rsx-hd-refuse +rsx-hd-err-buf-overflow+) pos)
           (progn
             (rsx-hd-planned :draw buf pos
                 (:pre-stages (((NV4097_SET_OBJECT #x31337000)
                                (NV4097_SET_SURFACE_PITCH_A 256)
                                (NV4097_SET_SURFACE_COLOR_AOFFSET #x30000)
                                (NV4097_SET_SURFACE_PITCH_Z 256)
                                (NV4097_SET_SURFACE_ZETA_OFFSET 0)
                                (NV4097_SET_SURFACE_CLIP_VERTICAL
                                 (rsx-word NV4097_SET_SURFACE_CLIP_VERTICAL :y 0 :h 64))
                                (NV4097_CLEAR_SURFACE #xF3))
                               ((NV0039_SET_OBJECT #x31337303)
                                (NV0039_SET_CONTEXT_DMA_NOTIFIES #x66604200)
                                (NV0039_SET_CONTEXT_DMA_BUFFER_IN (rsx-dma-for-space :gddr3))
                                (NV0039_SET_CONTEXT_DMA_BUFFER_OUT (rsx-dma-for-space :xdr))
                                (NV0039_OFFSET_IN 0 0 256 256 256 64
                                                  (rsx-word NV0039_FORMAT :in-stride 1 :out-stride 1))
                                (NV0039_BUFFER_NOTIFY 0))
                               (:external-write :texture-mem :vertex-mem))
                  :complete-context nil
                  :insert-barriers t
                  :barrier-guards (("NV4097_WAIT_FOR_IDLE" (= need-wait 1) (rsx-hd-on-wait-idle))
                                   ("NV4097_INVALIDATE_L2" (= need-l2 1) (rsx-hd-on-inv-l2))
                                   ("NV4097_INVALIDATE_VERTEX_CACHE_FILE" (= need-vc 1)
                                    (setq *rsx-hd-va-dirty* 0))))
               (:splice (rsx-hd-common-target-entries 'buf 'pos))
               ;; Viewport transform & depth clip
               ((NV4097_SET_VIEWPORT_OFFSET (f32-bits 32.0))
                (rsx-hd-mn buf pos NV4097_SET_VIEWPORT_OFFSET 0 *rsx-hd-vp-ox* *rsx-hd-vp-oy* *rsx-hd-vp-oz* 0))
               ((NV4097_SET_VIEWPORT_SCALE (f32-bits 32.0))
                (rsx-hd-mn buf pos NV4097_SET_VIEWPORT_SCALE 0 *rsx-hd-vp-sx* *rsx-hd-vp-sy* *rsx-hd-vp-sz* 0))
               ((NV4097_SET_CLIP_MIN (f32-bits 0.0))
                (rsx-hd-m1 buf pos NV4097_SET_CLIP_MIN (f32-bits 0.0)))
               ((NV4097_SET_CLIP_MAX (f32-bits 1.0))
                (rsx-hd-m1 buf pos NV4097_SET_CLIP_MAX (f32-bits 1.0)))
               ;; Depth / blend / raster state
               ((NV4097_SET_DEPTH_TEST_ENABLE 1)
                (rsx-hd-m1 buf pos NV4097_SET_DEPTH_TEST_ENABLE *rsx-hd-depth-en*))
               ((NV4097_SET_DEPTH_MASK 1)
                (rsx-hd-m1 buf pos NV4097_SET_DEPTH_MASK *rsx-hd-depth-write*))
               ((NV4097_SET_DEPTH_FUNC (gfx->rsx compare-op (gfx-code compare-op less)))
                (rsx-hd-m1 buf pos NV4097_SET_DEPTH_FUNC *rsx-hd-depth-func*))
               ((NV4097_SET_BLEND_ENABLE 1)
                (rsx-hd-m1 buf pos NV4097_SET_BLEND_ENABLE *rsx-hd-blend-en*))
               ((NV4097_SET_BLEND_FUNC_SFACTOR
                 (rsx-word NV4097_SET_BLEND_FUNC_SFACTOR
                           :rgb (gfx->rsx blend-factor (gfx-code blend-factor one))
                           :alpha (gfx->rsx blend-factor (gfx-code blend-factor one))))
                (rsx-hd-m1 buf pos NV4097_SET_BLEND_FUNC_SFACTOR *rsx-hd-blend-sf*))
               ((NV4097_SET_BLEND_FUNC_DFACTOR 0)
                (rsx-hd-m1 buf pos NV4097_SET_BLEND_FUNC_DFACTOR *rsx-hd-blend-df*))
               ((NV4097_SET_BLEND_EQUATION
                 (rsx-word NV4097_SET_BLEND_EQUATION
                           :rgb (gfx->rsx blend-op (gfx-code blend-op add))
                           :alpha (gfx->rsx blend-op (gfx-code blend-op add))))
                (rsx-hd-m1 buf pos NV4097_SET_BLEND_EQUATION *rsx-hd-blend-eq*))
               ((NV4097_SET_SHADE_MODE (gfx->rsx shade-model (gfx-code shade-model smooth)))
                (rsx-hd-m1 buf pos NV4097_SET_SHADE_MODE *rsx-hd-shade-mode*))
               ((NV4097_SET_CULL_FACE_ENABLE 0)
                (rsx-hd-m1 buf pos NV4097_SET_CULL_FACE_ENABLE *rsx-hd-cull-en*))
               ((NV4097_SET_FRONT_FACE (gfx->rsx front-face (gfx-code front-face counter-clockwise)))
                (rsx-hd-m1 buf pos NV4097_SET_FRONT_FACE *rsx-hd-front-face*))
               ;; Texture unit 0 (disjoint offset in spec; emits enable=0 when *rsx-hd-tex-en* /= 1)
               (((NV4097_SET_TEXTURE_OFFSET 0) #x30000)
                (when (= *rsx-hd-tex-en* 1) (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_OFFSET *rsx-hd-tex-off* 0)))
               (((NV4097_SET_TEXTURE_FORMAT 0)
                 (rsx-word NV4097_SET_TEXTURE_FORMAT :location 1 :borderless 1 :dimension 2 :format #xA5 :levels 1))
                (when (= *rsx-hd-tex-en* 1)
                  (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_FORMAT
                             (rsx-word NV4097_SET_TEXTURE_FORMAT
                                       :location *rsx-hd-tex-loc* :borderless 1 :dimension 2
                                       :format *rsx-hd-tex-fmt* :levels *rsx-hd-tex-levels*)
                             0)))
               (((NV4097_SET_TEXTURE_CONTROL1 0) (rsx-word NV4097_SET_TEXTURE_CONTROL1 :sources #xE4 :choices #xAA))
                (when (= *rsx-hd-tex-en* 1) (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_CONTROL1 *rsx-hd-tex-remap* 0)))
               (((NV4097_SET_TEXTURE_IMAGE_RECT 0) (rsx-word NV4097_SET_TEXTURE_IMAGE_RECT :width 8 :height 8))
                (when (= *rsx-hd-tex-en* 1)
                  (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_IMAGE_RECT
                             (rsx-word NV4097_SET_TEXTURE_IMAGE_RECT :width *rsx-hd-tex-w* :height *rsx-hd-tex-h*)
                             0)))
               (((NV4097_SET_TEXTURE_CONTROL3 0) (rsx-word NV4097_SET_TEXTURE_CONTROL3 :depth 1 :pitch 32))
                (when (= *rsx-hd-tex-en* 1)
                  (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_CONTROL3
                             (rsx-word NV4097_SET_TEXTURE_CONTROL3 :depth 1 :pitch *rsx-hd-tex-pitch*)
                             0)))
               (((NV4097_SET_TEXTURE_CONTROL0 0) (rsx-word NV4097_SET_TEXTURE_CONTROL0 :enable 1))
                (if (= *rsx-hd-tex-en* 1)
                    (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_CONTROL0
                               (rsx-word NV4097_SET_TEXTURE_CONTROL0
                                         :enable 1
                                         :max-lod (if (> *rsx-hd-tex-levels* 1) (ash (- *rsx-hd-tex-levels* 1) 8) 0))
                               0)
                    (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_CONTROL0 0 0)))
               (((NV4097_SET_TEXTURE_FILTER 0) (rsx-word NV4097_SET_TEXTURE_FILTER :convolution 1 :min 1 :mag 1))
                (when (= *rsx-hd-tex-en* 1)
                  (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_FILTER
                             (rsx-word NV4097_SET_TEXTURE_FILTER :convolution 1 :min *rsx-hd-tex-min* :mag *rsx-hd-tex-mag*)
                             0)))
               (((NV4097_SET_TEXTURE_ADDRESS 0)
                 (rsx-word NV4097_SET_TEXTURE_ADDRESS
                           :wrap-s (gfx->rsx address-mode (gfx-code address-mode clamp-to-edge))
                           :wrap-t (gfx->rsx address-mode (gfx-code address-mode clamp-to-edge))
                           :wrap-r (gfx->rsx address-mode (gfx-code address-mode clamp-to-edge))))
                (when (= *rsx-hd-tex-en* 1)
                  (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_ADDRESS
                             (rsx-word NV4097_SET_TEXTURE_ADDRESS :wrap-s *rsx-hd-tex-wrap-s*
                                       :wrap-t *rsx-hd-tex-wrap-t* :wrap-r *rsx-hd-tex-wrap-s*)
                             0)))
               (((NV4097_SET_TEXTURE_BORDER_COLOR 0) 0)
                (when (= *rsx-hd-tex-en* 1) (rsx-hd-m1 buf pos NV4097_SET_TEXTURE_BORDER_COLOR *rsx-hd-tex-border* 0))
                (loop for u from 1 to 3 do
                  (when (= (aref *rsx-hd-tex-u-en* u) 1)
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_OFFSET u (aref *rsx-hd-tex-u-off* u))
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_FORMAT u
                                   (rsx-word NV4097_SET_TEXTURE_FORMAT
                                             :location (aref *rsx-hd-tex-u-loc* u) :borderless 1 :dimension 2
                                             :format (aref *rsx-hd-tex-u-fmt* u) :levels (aref *rsx-hd-tex-u-levels* u)))
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_CONTROL1 u (aref *rsx-hd-tex-u-remap* u))
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_IMAGE_RECT u
                                   (rsx-word NV4097_SET_TEXTURE_IMAGE_RECT
                                             :width (aref *rsx-hd-tex-u-w* u) :height (aref *rsx-hd-tex-u-h* u)))
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_CONTROL3 u
                                   (rsx-word NV4097_SET_TEXTURE_CONTROL3 :depth 1 :pitch (aref *rsx-hd-tex-u-pitch* u)))
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_CONTROL0 u
                                   (rsx-word NV4097_SET_TEXTURE_CONTROL0
                                             :enable 1
                                             :max-lod (if (> (aref *rsx-hd-tex-u-levels* u) 1)
                                                          (ash (- (aref *rsx-hd-tex-u-levels* u) 1) 8)
                                                          0)))
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_FILTER u
                                   (rsx-word NV4097_SET_TEXTURE_FILTER :convolution 1
                                             :min (aref *rsx-hd-tex-u-min* u) :mag (aref *rsx-hd-tex-u-mag* u)))
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_ADDRESS u
                                   (rsx-word NV4097_SET_TEXTURE_ADDRESS
                                             :wrap-s (aref *rsx-hd-tex-u-wrap-s* u)
                                             :wrap-t (aref *rsx-hd-tex-u-wrap-t* u)
                                             :wrap-r (aref *rsx-hd-tex-u-wrap-s* u)))
                    (rsx-hd-m1-idx buf pos NV4097_SET_TEXTURE_BORDER_COLOR u (aref *rsx-hd-tex-u-border* u)))))
               ;; Vertex program & constants
               ((NV4097_SET_TRANSFORM_PROGRAM_LOAD 0)
                (when (> *rsx-hd-vp-nwords* 0) (rsx-hd-m1 buf pos NV4097_SET_TRANSFORM_PROGRAM_LOAD *rsx-hd-vp-start*)))
               (((NV4097_SET_TRANSFORM_PROGRAM 0) 0)
                (when (> *rsx-hd-vp-nwords* 0) (setq pos (rsx-hd-emit-vp-words buf pos))))
               ((NV4097_SET_TRANSFORM_PROGRAM_START 0)
                (rsx-hd-m1 buf pos NV4097_SET_TRANSFORM_PROGRAM_START *rsx-hd-vp-start*))
               ((NV4097_SET_TRANSFORM_CONSTANT_LOAD 0)
                (when (> *rsx-hd-vp-nconsts* 0) (rsx-hd-m1 buf pos NV4097_SET_TRANSFORM_CONSTANT_LOAD 0)))
               (((NV4097_SET_TRANSFORM_CONSTANT 0) 0)
                (when (> *rsx-hd-vp-nconsts* 0) (setq pos (rsx-hd-emit-vp-consts buf pos))))
               ((NV4097_SET_VERTEX_ATTRIB_INPUT_MASK 1)
                (rsx-hd-m1 buf pos NV4097_SET_VERTEX_ATTRIB_INPUT_MASK *rsx-hd-vp-in-mask*))
               ((NV4097_SET_VERTEX_ATTRIB_OUTPUT_MASK #x21)
                (rsx-hd-m1 buf pos NV4097_SET_VERTEX_ATTRIB_OUTPUT_MASK *rsx-hd-vp-out-mask*))
               ;; Fragment program
               ((NV4097_SET_SHADER_PROGRAM 1)
                (rsx-hd-m1 buf pos NV4097_SET_SHADER_PROGRAM (logior (logand *rsx-hd-fp-off* #xFFFFFFFC) *rsx-hd-fp-loc*)))
               (((NV4097_SET_TEX_COORD_CONTROL 0) 0)
                (rsx-hd-m1 buf pos NV4097_SET_TEX_COORD_CONTROL 0 0))
               ((NV4097_SET_SHADER_CONTROL (rsx-word NV4097_SET_SHADER_CONTROL :registers 2 :bit-10 1 :whole 1))
                (rsx-hd-m1 buf pos NV4097_SET_SHADER_CONTROL *rsx-hd-fp-control*))
               ;; Vertex arrays (all 16 slots written in bulk: disabled slots carry format=2 / size=0)
               (((NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0) 0)
                (let ((base (rsx-hd-offset NV4097_SET_VERTEX_DATA_ARRAY_OFFSET 0)))
                  (declare (type u32 base))
                  (setf (aref buf pos) (rsx-header base 16 nil))
                  (incf pos)
                  (dotimes (i 16)
                    (setf (aref buf pos) (aref *rsx-hd-va-off* i))
                    (incf pos))))
               (((NV4097_SET_VERTEX_DATA_ARRAY_FORMAT 0) 0)
                (let ((base (rsx-hd-offset NV4097_SET_VERTEX_DATA_ARRAY_FORMAT 0)))
                  (declare (type u32 base))
                  (setf (aref buf pos) (rsx-header base 16 nil))
                  (incf pos)
                  (dotimes (i 16)
                    (setf (aref buf pos) (if (= (aref *rsx-hd-va-en* i) 1) (aref *rsx-hd-va-fmt* i) 2))
                    (incf pos))))
               ;; Draw bracket (chunks NV4097_DRAW_ARRAYS in <= 256-vertex packets)
               ((NV4097_SET_BEGIN_END (gfx->rsx topology (gfx-code topology triangle-list)))
                (rsx-hd-m1 buf pos NV4097_SET_BEGIN_END *rsx-hd-topology*))
               ((NV4097_DRAW_ARRAYS (rsx-word NV4097_DRAW_ARRAYS :first 0 :count 0))
                (let ((rem *rsx-hd-count*) (cur *rsx-hd-first*))
                  (declare (type u32 rem cur))
                  (loop while (> rem 0) do
                    (let ((chunk (min 256 rem)))
                      (declare (type u32 chunk))
                      (rsx-hd-m1 buf pos NV4097_DRAW_ARRAYS
                                 (rsx-word NV4097_DRAW_ARRAYS :first cur :count (- chunk 1)))
                      (incf cur chunk)
                      (decf rem chunk)))))
               ((NV4097_SET_BEGIN_END 0)
                (rsx-hd-m1 buf pos NV4097_SET_BEGIN_END 0)))
             (when (> *rsx-hd-count* 0)
               (let ((c-span (rsx-hd-mul-span *rsx-hd-surf-pitch* *rsx-hd-surf-h*)))
                 (declare (type u32 c-span))
                 (rsx-hd-add-dc *rsx-hd-surf-off* c-span)
                 (rsx-hd-add-st *rsx-hd-surf-off* c-span))
               (when (and (= *rsx-hd-depth-en* 1) (= *rsx-hd-depth-write* 1))
                 (let ((z-span (rsx-hd-mul-span *rsx-hd-depth-pitch* *rsx-hd-surf-h*)))
                   (declare (type u32 z-span))
                   (rsx-hd-add-dd *rsx-hd-depth-off* z-span)
                   (rsx-hd-add-st *rsx-hd-depth-off* z-span))))
             pos))))))

(defun rsx-hd-emit-copy (buf pos src-dma dst-dma src-off dst-off src-pitch dst-pitch line-bytes lines)
  "Emit a ROP-flushed NV0039 linear copy from VRAM/main to main/VRAM (ordered at compile time by
   RSX-PLAN-ORDER with ROP-color flush synthesized automatically) -> new POS."
  (declare (type (simple-array u32 (4096)) buf)
           (type u32 pos src-dma dst-dma src-off dst-off src-pitch dst-pitch line-bytes lines))
  (if (or (> pos +rsx-hd-buf-cap+) (> 20 (- +rsx-hd-buf-cap+ pos)))
      (progn (rsx-hd-refuse +rsx-hd-err-buf-overflow+) pos)
      (progn
        (rsx-hd-planned :copy buf pos
            (:pre-stages (((NV4097_SET_OBJECT #x31337000)
                           (NV4097_SET_BEGIN_END (gfx->rsx topology (gfx-code topology triangle-list)))
                           (NV4097_DRAW_ARRAYS (rsx-word NV4097_DRAW_ARRAYS :first 0 :count 0))
                           (NV4097_SET_BEGIN_END 0)))
             :complete-context nil
             :insert-barriers t
             :barrier-guards (("NV4097_WAIT_FOR_IDLE" t (rsx-hd-on-wait-idle))))
          ((NV0039_SET_OBJECT #x31337303)
           (rsx-hd-m1 buf pos NV0039_SET_OBJECT #x31337303))
          ;; Real NV04..NV47 M2MF always writes a 16-byte completion notifier on BUFFER_NOTIFY even for
          ;; value=0 (WRITE_ONLY; envytools docs/hw/graph/intro.rst, nouveau_bo0039.c, ps3vram.c, #4676).
          ((NV0039_SET_CONTEXT_DMA_NOTIFIES #x66604200)
           (rsx-hd-m1 buf pos NV0039_SET_CONTEXT_DMA_NOTIFIES #x66604200))
          ((NV0039_SET_CONTEXT_DMA_BUFFER_IN (rsx-dma-for-space :gddr3))
           (rsx-hd-m1 buf pos NV0039_SET_CONTEXT_DMA_BUFFER_IN src-dma))
          ((NV0039_SET_CONTEXT_DMA_BUFFER_OUT (rsx-dma-for-space :xdr))
           (rsx-hd-m1 buf pos NV0039_SET_CONTEXT_DMA_BUFFER_OUT dst-dma))
          ;; Emit OFFSET_IN..FORMAT then BUFFER_NOTIFY inside the unbroken :m2mf scope (the planner places
          ;; NV4097_WAIT_FOR_IDLE ahead of NV0039_OFFSET_IN because NV4097 barriers forbid :m2mf; #4676).
          ((NV0039_OFFSET_IN 0)
           (rsx-hd-mn buf pos NV0039_OFFSET_IN 0 src-off dst-off src-pitch dst-pitch line-bytes lines
                      (rsx-word NV0039_FORMAT :in-stride 1 :out-stride 1)))
          ((NV0039_BUFFER_NOTIFY 0)
           (rsx-hd-m1 buf pos NV0039_BUFFER_NOTIFY 0)))
        (setq *rsx-hd-dma-pending* 1)
        (let ((out-span (if (<= lines 1)
                            line-bytes
                            (let ((stride (rsx-hd-mul-span dst-pitch (- lines 1))))
                              (declare (type u32 stride))
                              (if (> line-bytes (- #xFFFFFFFF stride)) #xFFFFFFFF (+ stride line-bytes))))))
          (declare (type u32 out-span))
          (if (= dst-dma *rsx-hd-local-dma*)
              (rsx-hd-add-st dst-off out-span)
              (rsx-hd-add-stm dst-off out-span))
          (setq *rsx-hd-va-dirty* 1))
        pos)))
