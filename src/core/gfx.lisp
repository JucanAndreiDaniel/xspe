;;;; gfx.lisp - the abstract graphics state: one vocabulary for RSX methods and Vulkan commands.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A GPU command stream, the RSX's (NV4097 methods) or Vulkan's (vkCmd*),
;;;; is described by its effect on one abstract graphics state: the fixed-
;;;; function configuration a draw sees, plus the bindings and the events
;;;; (draws, clears). Both sides spell an effect the same way, so ctil can
;;;; match an RSX state change against the Vulkan commands that make it and
;;;; pick the cheapest (cost.lisp): a dynamic-state command, or a pipeline
;;;; switch. It is in the core because guest (RSX) and host (Vulkan) share it.
;;;;
;;;;   (setf (gs depth test) 1)                 ; a field of a group
;;;;   (setf (gs viewport 0 min-depth) 0.0)     ; a field of element i of an indexed group
;;;;   (setf (gs viewport count) 1)             ; the element count of a counted group
;;;;   (gfx-ref state depth compare)            ; the same, on an explicit state
;;;;   (gfx-code compare-op less-or-equal)      ; a canonical enumerant: 3
;;;;
;;;; GS reads the variable GFX, which the bodies of DEFVK (and of the RSX
;;;; methods) bind to the state they change.
;;;;
;;;; Enumerations are canonical, not any API's: DEFGFXENUM numbers its names
;;;; from 0. Where Vulkan has the concept the names are Vulkan's (suffix of
;;;; the enumerant, hyphenated) in Vulkan's order, so Vulkan values map by
;;;; identity; concepts only the RSX has (quads, polygons) come after.
;;;; Formats (texture, vertex attribute, render target) are canonical format
;;;; codes (texfmt.lisp): a host format's is its VkFormat value, a guest
;;;; format's #x10000 and above; a host lowers a guest's to its own
;;;; (src/isa/vk/format.lisp). Floats are single-floats, booleans u1, objects
;;;; (buffers, views, pipelines, programs) u64 identities.
;;;;
;;;; Group options:
;;;;   :index n   n elements, (gs group i field)
;;;;   :count t   also (gs group count): how many elements are in use
;;;;   :binding t bound by commands (buffers, views, sets), never by a pipeline
;;;;   :event t   the last event of its kind and a serial number, not state
;;;;   :part p    the pipeline part that holds it: :vertex-input,
;;;;              :pre-rasterization, :fragment-shader, :fragment-output or
;;;;              :shaders (Vulkan's graphics pipeline library split)

(in-package :core)

(eval-when (:compile-toplevel :load-toplevel :execute)

  (defstruct (gfx-field (:conc-name gff-))
    group name     ; symbols: (gs group name)
    slot           ; the GFX struct slot: GROUP-NAME
    type           ; u1 u4 u8 u16 u32 u64 s32 f32 or (enum kind)
    index          ; the group's element count, or nil
    count          ; t for a group's count field
    binding event part default)

  ;; DEFGFXSTATE's expansion holds field descriptors as constants: a file
  ;; compiler (ECL's compile-file) needs to know how to save them. ctil never
  ;; compiles to files and has no CLOS.
  #-ctil
  (defmethod make-load-form ((f gfx-field) &optional env)
    (make-load-form-saving-slots f :environment env))

  (defvar *gfx-enums* nil "((kind name ...) ...): canonical enumerations, codes by position")
  (defvar *gfx-fields* nil "every gfx-field, in definition order")

  ;; kinds, groups and fields are matched by name: the RSX and Vulkan areas
  ;; spell them in their own packages
  (defun gfx-enum-names (kind)
    (or (cdr (assoc (symbol-name kind) *gfx-enums* :key #'symbol-name :test #'string=))
        (error "unknown graphics enumeration ~S" kind)))

  (defun gfx-enum-code (kind name)
    (or (position name (gfx-enum-names kind) :test #'string= :key #'symbol-name)
        (error "~S is not a ~S" name kind)))

  (defun gfx-sym (&rest parts)
    (intern (format nil "~{~A~^-~}" (mapcar (lambda (p) (if (symbolp p) (symbol-name p) p)) parts))
            :core))

  (defun gfx-find-field (group name)
    (or (find-if (lambda (f) (and (string= (symbol-name (gff-group f)) (symbol-name group))
                                  (string= (symbol-name (gff-name f)) (symbol-name name))))
                 *gfx-fields*)
        (error "the graphics state has no field ~A ~A" group name)))

  (defun gfx-lisp-type (type)
    (cond ((consp type) 'u8)
          ((eq type 'f32) 'single-float)
          (t type)))

  (defun gfx-slot-spec (f)
    (let* ((elt (gfx-lisp-type (gff-type f)))
           (init (or (gff-default f) (if (eq elt 'single-float) 0.0 0))))
      (if (and (gff-index f) (not (gff-count f)))
          `(,(gff-slot f) (make-array ,(gff-index f) :element-type ',elt :initial-element ,init)
            :type (simple-array ,elt (,(gff-index f))))
          `(,(gff-slot f) ,init :type ,elt)))))

(defmacro defgfxenum (kind &rest names)
  `(eval-when (:compile-toplevel :load-toplevel :execute)
     (setq *gfx-enums* (append (remove ',kind *gfx-enums* :key #'car) (list '(,kind ,@names))))
     ',kind))

(defmacro gfx-code (kind name)
  "the canonical code of enumerant NAME of KIND"
  (gfx-enum-code kind name))

;; (defgfxstate (group (options...) (field type [default]) ...) ...)
(defmacro defgfxstate (&rest groups)
  (let ((fields nil))
    (dolist (g groups)
      (destructuring-bind (group options &rest specs) g
        (let ((index (getf options :index)))
          (dolist (s specs)
            (push (make-gfx-field :group group :name (first s) :slot (gfx-sym group (first s))
                                  :type (second s) :index index :default (third s)
                                  :binding (getf options :binding) :event (getf options :event)
                                  :part (getf options :part))
                  fields))
          (when (getf options :count)
            (push (make-gfx-field :group group :name 'count :slot (gfx-sym group 'count) :type 'u8
                                  :index index :count t :binding (getf options :binding)
                                  :part (getf options :part))
                  fields)))))
    (setq fields (nreverse fields))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setq *gfx-fields* ',fields))
       (defstruct (gfx (:conc-name gfx-))
         ,@(mapcar #'gfx-slot-spec fields)))))

;; (gfx-ref state group field), (gfx-ref state group i field), (gfx-ref state group count)
(defmacro gfx-ref (state group &rest index-and-field)
  (let* ((field (car (last index-and-field)))
         (index (butlast index-and-field))
         (f (gfx-find-field group field)))
    (cond ((or (gff-count f) (null (gff-index f)))
           (when index (error "~A ~A is not indexed" group field))
           `(,(gfx-sym 'gfx (gff-slot f)) ,state))
          (t
           (unless index (error "~A ~A wants an element index" group field))
           `(aref (,(gfx-sym 'gfx (gff-slot f)) ,state) ,(car index))))))

(defmacro gs (group &rest index-and-field)
  "a field of the graphics state GFX: (gs depth test), (gs viewport i x), (gs viewport count)"
  `(gfx-ref gfx ,group ,@index-and-field))

;;; ---- the vocabulary --------------------------------------------------------------------------------

(defgfxenum topology
  point-list line-list line-strip triangle-list triangle-strip triangle-fan
  line-list-with-adjacency line-strip-with-adjacency triangle-list-with-adjacency
  triangle-strip-with-adjacency patch-list
  quad-list quad-strip polygon line-loop)               ; the RSX's, not Vulkan's
(defgfxenum cull-mode none front back front-and-back)  ; bit 0 front, bit 1 back
(defgfxenum front-face counter-clockwise clockwise)
(defgfxenum polygon-mode fill line point)
(defgfxenum provoking-vertex first-vertex last-vertex)
(defgfxenum compare-op never less equal less-or-equal greater not-equal greater-or-equal always)
(defgfxenum stencil-op keep zero replace increment-and-clamp decrement-and-clamp invert
  increment-and-wrap decrement-and-wrap)
(defgfxenum blend-factor zero one src-color one-minus-src-color dst-color one-minus-dst-color
  src-alpha one-minus-src-alpha dst-alpha one-minus-dst-alpha constant-color
  one-minus-constant-color constant-alpha one-minus-constant-alpha src-alpha-saturate
  src1-color one-minus-src1-color src1-alpha one-minus-src1-alpha)
(defgfxenum blend-op add subtract reverse-subtract min max
  add-signed reverse-add-signed reverse-subtract-signed) ; the RSX's: (x - 0.5) terms, see src/isa/rsx
(defgfxenum shade-model smooth flat)                    ; RSX; Vulkan: flat interpolation in the shader
(defgfxenum logic-op clear and and-reverse copy and-inverted no-op xor or nor equivalent invert
  or-reverse copy-inverted or-inverted nand set)
(defgfxenum index-type uint16 uint32 uint8)
(defgfxenum input-rate vertex instance)
(defgfxenum draw-kind direct indexed indirect indexed-indirect)
;; textures and samplers
(defgfxenum texture-kind none d2 d3 cube d2-shadow cube-shadow) ; 1D is d2 with height 1
(defgfxenum texture-layout linear morton)               ; texfmt.lisp
(defgfxenum component-swizzle identity zero one r g b a)
(defgfxenum address-mode repeat mirrored-repeat clamp-to-edge clamp-to-border mirror-clamp-to-edge
  clamp mirror-once-clamp-to-border mirror-once-clamp)   ; the RSX's (GL's CLAMP, mirror once)
(defgfxenum filter nearest linear convolution)          ; convolution: the RSX's quincunx/gaussian
(defgfxenum mipmap-mode nearest linear none)            ; none: level 0 only (RSX, GL's non-mip filters)

(defgfxstate
  ;; what is drawn
  (primitive (:part :vertex-input)
    (topology (enum topology)) (restart u1) (restart-index u32 #xFFFFFFFF) (patch-points u8))
  (program (:part :shaders)                             ; shader identities
    (vertex u64) (fragment u64))
  (vertex-binding (:index 16 :count t :part :vertex-input)
    (stride u32) (input-rate (enum input-rate)) (divisor u32 1))
  (vertex-attribute (:index 16 :part :vertex-input)     ; element i = shader location i
    (enable u1) (binding u8) (format u32) (offset u32))
  ;; where it lands
  (viewport (:index 16 :count t :part :pre-rasterization)
    (x f32) (y f32) (width f32) (height f32) (min-depth f32) (max-depth f32 1.0))
  (scissor (:index 16 :count t :part :pre-rasterization)
    (x s32) (y s32) (width u32) (height u32))
  (raster (:part :pre-rasterization)
    (discard u1) (depth-clamp u1) (depth-clip u1 1)
    (cull-mode (enum cull-mode)) (front-face (enum front-face))
    (polygon-mode-front (enum polygon-mode)) (polygon-mode-back (enum polygon-mode))
    (line-width f32 1.0) (provoking-vertex (enum provoking-vertex))
    (line-stipple u1) (line-stipple-factor u32 1) (line-stipple-pattern u16 #xFFFF)
    (shade-model (enum shade-model)) (point-size f32 1.0)) ; Vulkan: both in the shaders
  (depth-bias (:part :pre-rasterization)
    (enable u1) (constant f32) (clamp f32) (slope f32))
  ;; per-fragment tests
  (depth (:part :fragment-shader)
    (test u1) (write u1) (compare (enum compare-op)) (bounds-test u1) (bounds-min f32) (bounds-max f32 1.0))
  (stencil (:part :fragment-shader)
    (test u1))
  (alpha-test (:part :fragment-shader)                  ; RSX; Vulkan: a discard in the fragment shader
    (enable u1) (compare (enum compare-op) 7) (reference f32))
  (stencil-face (:index 2 :part :fragment-shader)      ; element 0 front, 1 back
    (fail-op (enum stencil-op)) (pass-op (enum stencil-op)) (depth-fail-op (enum stencil-op))
    (compare (enum compare-op)) (compare-mask u32 #xFF) (write-mask u32 #xFF) (reference u32))
  (multisample (:part :fragment-output)
    (samples u8 1) (sample-mask u32 #xFFFFFFFF) (alpha-to-coverage u1) (alpha-to-one u1))
  ;; colour output
  (blend (:index 8 :count t :part :fragment-output)    ; element i = colour attachment i
    (enable u1)
    (src-color (enum blend-factor) 1) (dst-color (enum blend-factor)) (color-op (enum blend-op))
    (src-alpha (enum blend-factor) 1) (dst-alpha (enum blend-factor)) (alpha-op (enum blend-op))
    (write-mask u4 #xF) (write-enable u1 1))             ; mask bits: 0 R, 1 G, 2 B, 3 A
  (blend-constant (:part :fragment-output)
    (r f32) (g f32) (b f32) (a f32))
  (logic-op (:part :fragment-output)
    (enable u1) (op (enum logic-op) 3))
  ;; render targets: formats belong to the pipeline, views and area to the pass.
  ;; ADDRESS fields are guest memory (an RSX surface or buffer lives at an
  ;; effective address; 0 for none); views and buffers are host identities.
  ;; A run-time cache relates the two.
  (color-target (:index 8 :count t :part :fragment-output)
    (format u32))
  (depth-target (:part :fragment-output)
    (format u32) (stencil-format u32))
  (attachment (:index 8 :binding t)
    (view u64) (address u64) (pitch u32))
  (depth-attachment (:binding t)
    (view u64) (stencil-view u64) (address u64) (pitch u32))
  (pass (:binding t)
    (active u1) (x s32) (y s32) (width u32) (height u32) (layers u32 1))
  ;; bindings
  (pipeline (:binding t)
    (handle u64))
  (vertex-buffer (:index 16 :binding t)                ; FREQUENCY and MODULO: the RSX's, vertex v
    (buffer u64) (offset u64) (size u64) (address u64)  ; reads element v / f (or v mod f with modulo)
    (frequency u32) (modulo u1))
  (index (:binding t)
    (buffer u64) (offset u64) (size u64) (type (enum index-type)) (address u64))
  (descriptor-set (:index 8 :binding t)
    (handle u64))
  ;; textures: element i is texture unit i (a guest's numbering; the RSX:
  ;; 0..15 fragment, 16..19 vertex). FORMAT is a format code, ADDRESS guest
  ;; memory; the swizzle selects, for each output R G B A, a channel of the
  ;; format (r g b a: the format's own channels) or a constant. CONTROL is
  ;; what the shader must do that no view can (src/present/README.md).
  (texture (:index 20 :binding t)
    (enable u1) (kind (enum texture-kind)) (format u32) (address u64) (layout (enum texture-layout))
    (pitch u32) (width u16) (height u16) (depth u16 1) (levels u8 1) (border u1)
    (swizzle-r (enum component-swizzle) 4) (swizzle-g (enum component-swizzle) 5)
    (swizzle-b (enum component-swizzle) 6) (swizzle-a (enum component-swizzle) 7)
    (srgb u4) (unnormalized u1) (control u16))
  (sampler (:index 20 :binding t)                       ; element i samples texture i
    (address-u (enum address-mode)) (address-v (enum address-mode)) (address-w (enum address-mode))
    (min-filter (enum filter)) (mag-filter (enum filter)) (mipmap-mode (enum mipmap-mode))
    (lod-bias f32) (min-lod f32) (max-lod f32 1000.0) (anisotropy f32 1.0)
    (compare-enable u1) (compare (enum compare-op))
    (border-r f32) (border-g f32) (border-b f32) (border-a f32))
  ;; events
  (draw (:event t)
    (serial u32) (kind (enum draw-kind)) (count u32) (instances u32) (first u32) (vertex-offset s32)
    (first-instance u32) (buffer u64) (offset u64) (draw-count u32) (stride u32))
  (clear (:event t)
    (serial u32) (aspects u4)                           ; bit 0 colour, 1 depth, 2 stencil
    (write-mask u4 #xF)                                 ; colour channels written (RSX), bits R G B A
    (attachment u8) (r f32) (g f32) (b f32) (a f32) (depth f32) (stencil u32)
    (x s32) (y s32) (width u32) (height u32))
  ;; ---- a 2D rasterizer drawing into its own frame buffer: the PS1's GPU
  ;; (src/isa/psxgpu, [PSXSPX] "GPU Rendering Attributes"). Added for it;
  ;; what the groups above have no field for. Its drawing area is scissor
  ;; 0 and its semi-transparency also sets blend 0; the rest is here. A
  ;; draw's vertices are moved by OFFSET; DITHER (a 4x4 matrix) applies to
  ;; shaded and modulated pixels; MASK-SET forces bit 15 of every pixel
  ;; written, MASK-CHECK keeps pixels whose bit 15 is set; SEMI-MODE is the
  ;; PS1's blend (0 B/2+F/2, 1 B+F, 2 B-F, 3 B+F/4); the texture page is
  ;; PAGE-X, PAGE-Y (frame buffer pixels) and DEPTH (0 4-bit CLUT, 1 8-bit
  ;; CLUT, 2 15-bit direct); a texture coordinate c becomes
  ;; (c AND NOT WINDOW-MASK) OR (WINDOW-OFFSET AND WINDOW-MASK), in texels.
  ;; Held by a presenter per draw, never by a pipeline (like a binding).
  (raster2d (:binding t)
    (offset-x s32) (offset-y s32) (dither u1) (mask-set u1) (mask-check u1) (semi-mode u8)
    (page-x u16) (page-y u16) (depth u8) (texture-disable u1) (draw-to-display u1)
    (window-mask-x u8) (window-mask-y u8) (window-offset-x u8) (window-offset-y u8)))

;;; ---- events ----------------------------------------------------------------------------------------

(defun gfx-draw (gfx kind count instances first vertex-offset first-instance)
  "A draw of COUNT vertices (or indices) and INSTANCES instances with the current state"
  (declare (type gfx gfx) (type u8 kind) (type u32 count instances first first-instance)
           (type s32 vertex-offset))
  (setf (gs draw kind) kind (gs draw count) count (gs draw instances) instances (gs draw first) first
        (gs draw vertex-offset) vertex-offset (gs draw first-instance) first-instance)
  (setf (gs draw serial) (wrap 32 (+ (gs draw serial) 1)))
  nil)

(defun gfx-draw-indirect (gfx kind buffer offset draw-count stride)
  "DRAW-COUNT draws whose parameters are read from BUFFER at OFFSET, STRIDE apart"
  (declare (type gfx gfx) (type u8 kind) (type u64 buffer offset) (type u32 draw-count stride))
  (setf (gs draw kind) kind (gs draw buffer) buffer (gs draw offset) offset
        (gs draw draw-count) draw-count (gs draw stride) stride)
  (setf (gs draw serial) (wrap 32 (+ (gs draw serial) 1)))
  nil)

(defun gfx-clear (gfx aspects attachment r g b a depth stencil x y width height)
  "A clear of ASPECTS of the rectangle: colour attachment ATTACHMENT to (r g b a), depth, stencil"
  (declare (type gfx gfx) (type u4 aspects) (type u8 attachment) (type single-float r g b a depth)
           (type u32 stencil width height) (type s32 x y))
  (setf (gs clear aspects) aspects (gs clear attachment) attachment
        (gs clear r) r (gs clear g) g (gs clear b) b (gs clear a) a
        (gs clear depth) depth (gs clear stencil) stencil
        (gs clear x) x (gs clear y) y (gs clear width) width (gs clear height) height)
  (setf (gs clear write-mask) #xF)
  (setf (gs clear serial) (wrap 32 (+ (gs clear serial) 1)))
  nil)

(defun gfx-clear-masked (gfx aspects attachment mask r g b a depth stencil x y width height)
  "GFX-CLEAR that writes only the colour channels in MASK (bits R G B A)"
  (declare (type gfx gfx) (type u4 aspects mask) (type u8 attachment) (type single-float r g b a depth)
           (type u32 stencil width height) (type s32 x y))
  (gfx-clear gfx aspects attachment r g b a depth stencil x y width height)
  (setf (gs clear write-mask) mask)
  nil)

;;; ---- for matchers ----------------------------------------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun gfx-collect-writes (body)
    "the (group field) pairs that BODY assigns with (setf (gs ...) ...), (incf (gs ...)) or
     (decf (gs ...)), in order of first appearance"
    (let ((out nil))
      (labels ((note (place)
                 (when (and (consp place) (eq (car place) 'gs))
                   (pushnew (list (second place) (car (last place))) out :test #'equal)))
               (walk (x)
                 (when (consp x)
                   (case (car x)
                     (setf (do ((places (cdr x) (cddr places))) ((null places)) (note (car places))))
                     ((incf decf) (note (second x))))
                   (mapc #'walk x))))
        (walk body))
      (nreverse out))))

;; the accessors DEFGFXSTATE made (gfx-<group>-<field>) are part of the vocabulary
(eval-when (:compile-toplevel :load-toplevel :execute)
  (export (mapcar (lambda (f) (gfx-sym 'gfx (gff-slot f))) *gfx-fields*) :core))
