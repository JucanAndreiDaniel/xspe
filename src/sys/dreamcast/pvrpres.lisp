;;;; pvrpres.lisp - Dreamcast PowerVR2 (CLX2) hardware Vulkan bridge over src/present/vkgfx.lisp.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Translates PowerVR2 Tile Accelerator triangle lists (Opaque, Punch-Through, Translucent),
;;;; texture formats (twiddled, linear, VQ, YUV422, PAL4, PAL8), TSP environment/blend/filter/wrap
;;;; modes, and 1/w depth testing into guest-agnostic present:present-vkgfx-* / envshade calls.

(in-package :present)

;; Re-expand PRESENT-PICK-DEPTH now that sys.dreamcast/pvr.lisp has registered PVR2-DF32 (#x1F200).
(define-present-depth-pick)

(defconstant +dc-color-fmt+ #x1F100)
(defconstant +dc-depth-fmt+ #x1F200)
(defconstant +dc-color-addr+ #xE0000000)
(defconstant +dc-depth-addr+ #xE1000000)
(defconstant +dc-vwords+ 24)
(defconstant +dc-max-verts+ 4092)

(declaim (type gfx *dc-gfx*)
         (type (simple-array u32 (98208)) *dc-verts*)
         (type (simple-array u32 (6144)) *dc-lut*)
         (type (simple-array u32 (896)) *dc-ptlut*)
         (type (simple-array u32 (129)) *dc-fog-vals*)
         (type (simple-array u32 (16384)) *dc-trans-idx*)
         (type (simple-array single-float (16384)) *dc-trans-z*)
         (type (simple-array u32 (8)) *dc-rtt-addr* *dc-rtt-img* *dc-rtt-w* *dc-rtt-h*)
         (type u32 *dc-vk-image* *dc-vk-draws* *dc-cur-target* *dc-rtt-next*)
         (type u8 *dc-vk-rendered* *dc-vk-need-clear*)
         (type single-float *dc-bg-r* *dc-bg-g* *dc-bg-b*))

(defparameter *dc-gfx* (make-gfx))
(defparameter *dc-verts* (make-array 98208 :element-type 'u32 :initial-element 0))
(defparameter *dc-lut* (make-array 6144 :element-type 'u32 :initial-element 0))
(defparameter *dc-ptlut* (make-array 896 :element-type 'u32 :initial-element 0))
(defparameter *dc-fog-vals* (make-array 129 :element-type 'u32 :initial-element 2047))
(defparameter *dc-trans-idx* (make-array 16384 :element-type 'u32 :initial-element 0))
(defparameter *dc-trans-z* (make-array 16384 :element-type 'single-float :initial-element 0.0))
(defparameter *dc-rtt-addr* (make-array 8 :element-type 'u32 :initial-element #xFFFFFFFF))
(defparameter *dc-rtt-img* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *dc-rtt-w* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *dc-rtt-h* (make-array 8 :element-type 'u32 :initial-element 0))
(defparameter *dc-vk-image* 0)
(defparameter *dc-vk-draws* 0)
(defparameter *dc-cur-target* +dc-color-addr+)
(defparameter *dc-rtt-next* 0)
(defparameter *dc-vk-rendered* 0)
(defparameter *dc-vk-need-clear* 0)
(defparameter *dc-bg-r* 0.0)
(defparameter *dc-bg-g* 0.0)
(defparameter *dc-bg-b* 0.0)

(defun dc-argb->abgr (c)
  "Convert PowerVR2 #xAARRGGBB to Vulkan RGBA8 little-endian #xAABBGGRR."
  (declare (type u32 c))
  (logior (logand c #xFF00FF00)
          (ash (ldb (byte 8 0) c) 16)
          (ldb (byte 8 16) c)))

(defun dc-tex-hash (tsp tcw tw th)
  "FNV-1a hash of a PowerVR2 texture's VRAM bytes (and palette entries for PAL4/PAL8)."
  (declare (type u32 tsp tcw tw th))
  (let* ((u-code (ldb (byte 3 3) tsp))
         (mip (ldb (byte 1 31) tcw))
         (vq (ldb (byte 1 30) tcw))
         (fmt (ldb (byte 3 27) tcw))
         (addr (ash (logand tcw #x1FFFFF) 3))
         (h #xCBF29CE484222325))
    (declare (type u32 u-code fmt addr) (type u8 mip vq) (type u64 h))
    (cond
      ((= vq 1)
       (let ((idx-base (+ addr 2048 (if (= mip 1) (sys.dreamcast::pvr-mip-offset u-code fmt 1) 0)))
             (idx-bytes (max 4 (ash (* tw th) -2))))
         (declare (type u32 idx-base idx-bytes))
         (dotimes (i 512)
           (setq h (present-mix h (mem-read 32 (+ sys.dreamcast::+vram+ (logand (+ addr (* i 4)) #x007FFFFC)) :le))))
         (let ((step (max 4 (ash idx-bytes -7))) (off 0))
           (declare (type u32 step off))
           (loop while (< off idx-bytes) do
             (setq h (present-mix h (mem-read 32 (+ sys.dreamcast::+vram+ (logand (+ idx-base off) #x007FFFFC)) :le))
                   off (+ off step))))))
      ((or (= fmt 5) (= fmt 6))
       (let* ((base (+ addr (if (= mip 1) (sys.dreamcast::pvr-mip-offset u-code fmt 0) 0)))
              (bytes (if (= fmt 5) (max 4 (ash (* tw th) -1)) (max 4 (* tw th))))
              (step (max 4 (ash bytes -7)))
              (off 0)
              (pbank (if (= fmt 5) (ash (ldb (byte 6 21) tcw) 4) (ash (ldb (byte 2 25) tcw) 8)))
              (pcnt (if (= fmt 5) 16 256)))
         (declare (type u32 base bytes step off pbank pcnt))
         (loop while (< off bytes) do
           (setq h (present-mix h (mem-read 32 (+ sys.dreamcast::+vram+ (logand (+ base off) #x007FFFFC)) :le))
                 off (+ off step)))
         (setq h (present-mix h (logand (aref sys.dreamcast::*pvr-regs* (ash #x108 -2)) 3)))
         (dotimes (i pcnt)
           (setq h (present-mix h (aref sys.dreamcast::*pvr-pal* (logand (+ pbank i) 1023)))))))
      (t
       (let* ((base (+ addr (if (= mip 1) (sys.dreamcast::pvr-mip-offset u-code fmt 0) 0)))
              (stride-en (if (and (= (ldb (byte 1 26) tcw) 1) (= (ldb (byte 1 25) tcw) 1)) 1 0))
              (row-w (if (= stride-en 1) (max tw (* (logand (aref sys.dreamcast::*pvr-regs* (ash #xE4 -2)) #x1F) 32)) tw))
              (bytes (max 4 (* row-w th 2)))
              (step (max 4 (ash bytes -7)))
              (off 0))
         (declare (type u32 base row-w bytes step off) (type u8 stride-en))
         (when (= stride-en 1) (setq h (present-mix h row-w)))
         (loop while (< off bytes) do
           (setq h (present-mix h (mem-read 32 (+ sys.dreamcast::+vram+ (logand (+ base off) #x007FFFFC)) :le))
                 off (+ off step))))))
    h))

(defun dc-mip-levels (tsp tcw tw th)
  "Number of Vulkan mipmap levels for PowerVR2 TSP/TCW (4..11 when mipmapped square, else 1)."
  (declare (type u32 tsp tcw tw th))
  (if (and (= (ldb (byte 1 31) tcw) 1) (= tw th) (>= tw 8))
      (+ (ldb (byte 3 3) tsp) 4)
      1))

(defun dc-tex-decode (p image tsp tcw tw th levels)
  "Decode PowerVR2 texture (all LEVELS mip levels) into RGBA8 Vulkan image IMAGE."
  (declare (type present p) (type u32 image tsp tcw tw th levels))
  (if (<= levels 1)
      (if (= (present-vkgfx-upload-rgba8-tex (p image tw th x y)
               (dc-argb->abgr (sys.dreamcast::pvr-texel-xy tsp tcw tw th x y)))
             1)
          (progn (setf (vgx-tex-decoded *vkgfx*) (wrap 32 (+ (vgx-tex-decoded *vkgfx*) 1))) 1)
          0)
      (let ((ok 1))
        (declare (type u8 ok))
        (dotimes (lvl levels)
          (when (= ok 1)
            (let ((ldim (max 1 (ash tw (- (the s32 lvl))))))
              (declare (type u32 ldim))
              (unless (present-with-image-upload (p at image lvl 0 ldim ldim (* 4 ldim ldim))
                        (dotimes (y ldim)
                          (dotimes (x ldim)
                            (host-vkp-put32 (+ at (* 4 (+ x (* y ldim))))
                                            (dc-argb->abgr (sys.dreamcast::pvr-texel-mip-xy tcw ldim x y))))))
                (setq ok 0)))))
        (host-vkp-image-use image 1)
        (when (= ok 1)
          (setf (vgx-tex-decoded *vkgfx*) (wrap 32 (+ (vgx-tex-decoded *vkgfx*) 1))))
        ok)))

;;; BY HAND (#4389): 8-slot guest-VRAM RTT lookup table for fixed-function GPU targets. Wanted: shared present RTT table.
(defun dc-rtt-lookup (vram-addr tw th)
  "Return live Vulkan RTT image handle if VRAM-ADDR was rendered to by STARTRENDER, else 0."
  (declare (type u32 vram-addr tw th))
  (let ((found 0))
    (declare (type u32 found))
    (dotimes (i 8)
      (when (and (= found 0)
                 (= (aref *dc-rtt-addr* i) vram-addr)
                 (/= (aref *dc-rtt-img* i) 0)
                 (= (aref *dc-rtt-w* i) tw)
                 (= (aref *dc-rtt-h* i) th))
        (setq found (aref *dc-rtt-img* i))))
    found))

(defun dc-rtt-record (vram-addr img w h)
  "Record a GPU-to-GPU PowerVR2 Render-To-Texture target at VRAM-ADDR."
  (declare (type u32 vram-addr img w h))
  (let ((slot #xFFFFFFFF))
    (declare (type u32 slot))
    (dotimes (i 8)
      (when (= (aref *dc-rtt-addr* i) vram-addr) (setq slot i)))
    (when (= slot #xFFFFFFFF)
      (setq slot (logand *dc-rtt-next* 7)
            *dc-rtt-next* (+ *dc-rtt-next* 1)))
    (setf (aref *dc-rtt-addr* slot) vram-addr
          (aref *dc-rtt-img* slot) img
          (aref *dc-rtt-w* slot) w
          (aref *dc-rtt-h* slot) h))
  nil)

(defun dc-tex-image (p tsp tcw tw th)
  "Ensure cached Vulkan RGBA8 texture image (with full mipmap chain when TCW[31]=1) -> image handle or 0."
  (declare (type present p) (type u32 tsp tcw tw th))
  (let* ((address (ash (logand tcw #x1FFFFF) 3))
         (rtt (dc-rtt-lookup address tw th)))
    (declare (type u32 address rtt))
    (when (/= rtt 0) (return-from dc-tex-image rtt))
    (let ((key (logior (logand tcw #xFFE00000) (ash (logand tsp #x3F) 15)))
          (levels (dc-mip-levels tsp tcw tw th))
          (pc (vgx-pc *vkgfx*)))
      (declare (type u64 key) (type u32 levels))
      (block dc-tex-out
        (pair-texture-ensure
          (pc p address key (+ (pr-frames p) 1) image sl
           :format (vk-value VK_FORMAT_R8G8B8A8_UNORM) :w tw :h th :levels levels
           :hash-form (dc-tex-hash tsp tcw tw th)
           :on-upload-hit (when (= (dc-tex-decode p image tsp tcw tw th levels) 0)
                            (setf (aref (pc-tex-hash pc) sl) 0))
           :on-upload-new (when (= (dc-tex-decode p image tsp tcw tw th levels) 0)
                            (setf (aref (pc-tex-address pc) sl) 0 (aref (pc-tex-key pc) sl) 0)
                            (return-from dc-tex-out 0))))))))

(defun dc-wrap-mode (clamp-bit flip-bit)
  (declare (type u8 clamp-bit flip-bit))
  (cond ((= clamp-bit 1) (gfx-code address-mode clamp-to-edge))
        ((= flip-bit 1) (gfx-code address-mode mirrored-repeat))
        (t (gfx-code address-mode repeat))))

(defun dc-sampler (p g tsp levels)
  (declare (type present p) (type gfx g) (type u32 tsp levels))
  (let* ((wu (dc-wrap-mode (ldb (byte 1 16) tsp) (ldb (byte 1 18) tsp)))
         (wv (dc-wrap-mode (ldb (byte 1 15) tsp) (ldb (byte 1 17) tsp)))
         (fmode (ldb (byte 2 13) tsp))
         (flt (if (= fmode 0) (gfx-code filter nearest) (gfx-code filter linear)))
         (dadj (ldb (byte 4 8) tsp))
         (bias (if (> levels 1) (* 0.25 (float (- (the s32 dadj) 4) 1.0)) 0.0)))
    (declare (type u8 wu wv fmode flt) (type u32 dadj) (type single-float bias))
    (present-set-sampler g 0 wu wv flt flt (if (> levels 1) (float (- levels 1) 1.0) 0.0))
    (setf (gfx-ref g sampler 0 mipmap-mode)
          (cond ((<= levels 1) (gfx-code mipmap-mode none))
                ((>= fmode 2) (gfx-code mipmap-mode linear))
                (t (gfx-code mipmap-mode nearest)))
          (gfx-ref g sampler 0 lod-bias) bias)
    (pair-sampler (vgx-pc *vkgfx*) p g 0)))

(defun dc-blend-factor (mode is-src)
  "Map PowerVR2 TSP blend factor 0..7 to canonical gfx blend-factor."
  (declare (type u8 mode is-src))
  (case mode
    (0 (gfx-code blend-factor zero))
    (1 (gfx-code blend-factor one))
    (2 (if (= is-src 1) (gfx-code blend-factor dst-color) (gfx-code blend-factor src-color)))
    (3 (if (= is-src 1) (gfx-code blend-factor one-minus-dst-color) (gfx-code blend-factor one-minus-src-color)))
    (4 (gfx-code blend-factor src-alpha))
    (5 (gfx-code blend-factor one-minus-src-alpha))
    (6 (gfx-code blend-factor dst-alpha))
    (t (gfx-code blend-factor one-minus-dst-alpha))))

(defun dc-fog-density-scale (dens)
  "Decode PowerVR2 FOG_DENSITY (mantissa[15:8]/128 * 2^exp_s8[7:0]) -> single-float scale."
  (declare (type u32 dens))
  (let* ((m (ldb (byte 8 8) dens))
         (e8 (ldb (byte 8 0) dens))
         (e (if (>= e8 128) (- (the s32 e8) 256) (the s32 e8)))
         (val (/ (float m 1.0) 128.0)))
    (declare (type u32 m e8) (type s32 e) (type single-float val))
    (cond ((= m 0) 0.0)
          ((> e 0) (dotimes (k (min e 30)) (setq val (* val 2.0))) val)
          ((< e 0) (dotimes (k (min (- e) 30)) (setq val (* val 0.5))) val)
          (t val))))

(defun dc-fog-table-sample (zfog)
  "Sample PowerVR2 logarithmic 128-entry FOG_TABLE at ZFOG (1.0..256.0) -> fog opacity 0..255."
  (declare (type single-float zfog))
  (cond
    ((<= zfog 1.0) (ldb (byte 8 8) (aref sys.dreamcast::*pvr-fog* 0)))
    ((>= zfog 256.0) (logand (aref sys.dreamcast::*pvr-fog* 127) #xFF))
    (t
     (let ((k 0) (v zfog))
       (declare (type u32 k) (type single-float v))
       (loop while (and (< k 7) (>= v 2.0)) do
         (setq v (* v 0.5) k (+ k 1)))
       (let* ((sub (min 15 (max 0 (truncate (* (- v 1.0) 16.0)))))
              (idx (min 127 (+ (* k 16) sub)))
              (w (aref sys.dreamcast::*pvr-fog* idx))
              (f0 (ldb (byte 8 8) w))
              (f1 (logand w #xFF))
              (frac (- (* (- v 1.0) 16.0) (float sub 1.0)))
              (interp (+ (float f0 1.0) (* (- (float f1 1.0) (float f0 1.0)) frac))))
         (declare (type u32 sub idx w f0 f1) (type single-float frac interp))
         (min 255 (max 0 (truncate interp))))))))

(defun dc-prepare-fog-lut (g)
  "Bake PowerVR2 FOG_TABLE / FOG_DENSITY / FOG_COL_RAM into core:gfx 128-entry fog-lut."
  (declare (type gfx g))
  (let* ((col (aref sys.dreamcast::*pvr-regs* (ash #xB4 -2)))
         (dens (aref sys.dreamcast::*pvr-regs* (ash #xBC -2)))
         (scale (dc-fog-density-scale dens))
         (vals *dc-fog-vals*))
    (declare (type u32 col dens) (type single-float scale))
    (setf (gfx-ref g fog r) (ldb (byte 8 16) col)
          (gfx-ref g fog g) (ldb (byte 8 8) col)
          (gfx-ref g fog b) (logand col #xFF)
          (gfx-ref g fog source) (gfx-code fog-source depth-lut)
          (gfx-ref g fog-depth flip) 0)
    (dotimes (i 129)
      (let* ((zndc (/ (float i 1.0) 128.0))
             (invw (if (>= i 128) 100000.0 (/ zndc (- 1.0 zndc))))
             (wdist (if (<= invw 0.000001) 1000000.0 (/ 1.0 invw)))
             (fa (if (> scale 0.0) (dc-fog-table-sample (* wdist scale)) 0))
             (k (floor (* (- 255 fa) 2047) 255)))
        (declare (type single-float zndc invw wdist) (type u32 fa k))
        (setf (aref vals i) k)))
    (dotimes (i 128)
      (let* ((v0 (aref vals i))
             (v1 (aref vals (+ i 1)))
             (d (max 0 (- (the s32 v1) (the s32 v0)))))
        (declare (type u32 v0 v1) (type s32 d))
        (setf (gfx-ref g fog-lut i value) (wrap 16 v0)
              (gfx-ref g fog-lut i delta) (the s16 d)))))
  nil)

(defun dc-configure-gfx (g w h list tex isp tsp off-en off-col pt-ref)
  "Populate core:gfx state G for one PowerVR2 draw batch."
  (declare (type gfx g) (type u32 w h isp tsp off-col pt-ref) (type u8 list tex off-en))
  (let* ((z-cmp (if (= isp 0) 6 (ldb (byte 3 29) isp)))
         (cull (ldb (byte 2 27) isp))
         (z-wr-dis (ldb (byte 1 26) isp))
         (src-m (ldb (byte 3 29) tsp))
         (dst-m (ldb (byte 3 26) tsp))
         (use-a (ldb (byte 1 20) tsp))
         (ign-ta (ldb (byte 1 19) tsp))
         (env (ldb (byte 2 6) tsp))
         (fog-ctrl (ldb (byte 2 22) tsp))
         (fog-dens (aref sys.dreamcast::*pvr-regs* (ash #xBC -2)))
         (fog-on (if (and (or (= fog-ctrl 0) (= fog-ctrl 3)) (/= (ldb (byte 8 8) fog-dens) 0)) 1 0))
         (has-off (if (and (= off-en 1) (/= (logand off-col #x00FFFFFF) 0)) 1 0)))
    (declare (type u8 z-cmp cull z-wr-dis src-m dst-m use-a ign-ta env fog-ctrl fog-on has-off)
             (type u32 fog-dens))
    (setf (gfx-ref g pass width) w
          (gfx-ref g pass height) h
          (gfx-ref g pass layers) 1
          (gfx-ref g color-target count) 1
          (gfx-ref g attachment 0 address) *dc-cur-target*
          (gfx-ref g color-target 0 format) +dc-color-fmt+
          (gfx-ref g depth-attachment address) +dc-depth-addr+
          (gfx-ref g depth-target format) +dc-depth-fmt+
          (gfx-ref g depth-target stencil-format) +dc-depth-fmt+
          (gfx-ref g viewport count) 1
          (gfx-ref g viewport 0 x) 0.0
          (gfx-ref g viewport 0 y) 0.0
          (gfx-ref g viewport 0 width) (float w 1.0)
          (gfx-ref g viewport 0 height) (float h 1.0)
          (gfx-ref g viewport 0 min-depth) 0.0
          (gfx-ref g viewport 0 max-depth) 1.0
          (gfx-ref g scissor count) 1
          (gfx-ref g scissor 0 x) 0
          (gfx-ref g scissor 0 y) 0
          (gfx-ref g scissor 0 width) w
          (gfx-ref g scissor 0 height) h
          (gfx-ref g primitive topology) (gfx-code topology triangle-list)
          (gfx-ref g raster polygon-mode-front) (gfx-code polygon-mode fill)
          (gfx-ref g raster cull-mode) (case cull
                                         (2 (gfx-code cull-mode back))
                                         (3 (gfx-code cull-mode front))
                                         (t (gfx-code cull-mode none)))
          (gfx-ref g raster front-face) (gfx-code front-face clockwise)
          (gfx-ref g raster depth-clip) 1
          (gfx-ref g raster depth-negative-one) 0
          (gfx-ref g multisample samples) 1
          (gfx-ref g multisample sample-mask) #xFFFFFFFF
          (gfx-ref g depth test) 1
          (gfx-ref g depth write) (if (or (= list 2) (= z-wr-dis 1)) 0 1)
          (gfx-ref g depth compare) z-cmp
          (gfx-ref g stencil test) 0
          (gfx-ref g blend count) 1
          (gfx-ref g blend 0 write-enable) 1
          (gfx-ref g blend 0 write-mask) 15
          (gfx-ref g blend 0 enable) (if (= list 2) 1 0)
          (gfx-ref g blend 0 color-op) (gfx-code blend-op add)
          (gfx-ref g blend 0 alpha-op) (gfx-code blend-op add)
          (gfx-ref g blend 0 src-color) (dc-blend-factor src-m 1)
          (gfx-ref g blend 0 dst-color) (dc-blend-factor dst-m 0)
          (gfx-ref g blend 0 src-alpha) (dc-blend-factor src-m 1)
          (gfx-ref g blend 0 dst-alpha) (dc-blend-factor dst-m 0)
          (gfx-ref g alpha-test enable) (if (= list 4) 1 0)
          (gfx-ref g alpha-test compare) 6
          (gfx-ref g alpha-test reference) (- (/ (float (max 1 pt-ref) 1.0) 255.0) 0.001)
          (gfx-ref g fog enable) fog-on
          (gfx-ref g lighting enable) 0
          (gfx-ref g proctex enable) 0
          (gfx-ref g texture 0 enable) tex
          (gfx-ref g texture 0 kind) (gfx-code texture-kind d2)
          (gfx-ref g texture 0 control) 0
          (gfx-ref g texture 1 enable) 0
          (gfx-ref g texture 2 enable) 0
          (gfx-ref g env-stage count) (if (= has-off 1) 2 1)
          (gfx-ref g env-stage 0 constant) #xFFFFFFFF
          (gfx-ref g env-stage 0 color-operand0) 0
          (gfx-ref g env-stage 0 color-operand1) 0
          (gfx-ref g env-stage 0 color-operand2) 0
          (gfx-ref g env-stage 0 alpha-operand0) 2
          (gfx-ref g env-stage 0 alpha-operand1) 2
          (gfx-ref g env-stage 0 alpha-operand2) 2
          (gfx-ref g env-stage 0 color-scale) 1
          (gfx-ref g env-stage 0 alpha-scale) 1
          (gfx-ref g env-stage 0 buffer-color) 0
          (gfx-ref g env-stage 0 buffer-alpha) 0)
    (if (= tex 0)
        (setf (gfx-ref g env-stage 0 color-op) 0
              (gfx-ref g env-stage 0 color-source0) 0
              (gfx-ref g env-stage 0 alpha-op) 0
              (gfx-ref g env-stage 0 alpha-source0) (if (= use-a 1) 0 8))
        (cond
          ((= env 0) ; Decal: RGB = TEX0, A = TEX0 (or 1 if ign-ta/!use-a)
           (setf (gfx-ref g env-stage 0 color-op) 0
                 (gfx-ref g env-stage 0 color-source0) 3
                 (gfx-ref g env-stage 0 alpha-op) 0
                 (gfx-ref g env-stage 0 alpha-source0) (if (or (= use-a 0) (= ign-ta 1)) 8 3)))
          ((= env 1) ; Modulate: RGB = TEX0 * COLOR, A = COLOR
           (setf (gfx-ref g env-stage 0 color-op) 1
                 (gfx-ref g env-stage 0 color-source0) 3
                 (gfx-ref g env-stage 0 color-source1) 0
                 (gfx-ref g env-stage 0 alpha-op) 0
                 (gfx-ref g env-stage 0 alpha-source0) (if (= use-a 1) 0 8)))
          ((= env 2) ; Decal Alpha: RGB = mix(COLOR, TEX0, TEX0.A), A = COLOR
           (if (= ign-ta 1)
               (setf (gfx-ref g env-stage 0 color-op) 0
                     (gfx-ref g env-stage 0 color-source0) 3)
               (setf (gfx-ref g env-stage 0 color-op) 4
                     (gfx-ref g env-stage 0 color-source0) 3
                     (gfx-ref g env-stage 0 color-source1) 0
                     (gfx-ref g env-stage 0 color-source2) 3
                     (gfx-ref g env-stage 0 color-operand2) 2))
           (setf (gfx-ref g env-stage 0 alpha-op) 0
                 (gfx-ref g env-stage 0 alpha-source0) (if (= use-a 1) 0 8)))
          (t ; Modulate Alpha: RGB = TEX0 * COLOR, A = TEX0 * COLOR
           (setf (gfx-ref g env-stage 0 color-op) 1
                 (gfx-ref g env-stage 0 color-source0) 3
                 (gfx-ref g env-stage 0 color-source1) 0
                 (gfx-ref g env-stage 0 alpha-op) (if (or (= use-a 0) (= ign-ta 1)) 0 1)
                 (gfx-ref g env-stage 0 alpha-source0) (if (= use-a 0) 8 (if (= ign-ta 1) 0 3))
                 (gfx-ref g env-stage 0 alpha-source1) 0))))
    (when (= has-off 1)
      (setf (gfx-ref g env-stage 1 constant) (dc-argb->abgr (logand off-col #x00FFFFFF))
            (gfx-ref g env-stage 1 color-op) 2
            (gfx-ref g env-stage 1 color-source0) 9
            (gfx-ref g env-stage 1 color-source1) 8
            (gfx-ref g env-stage 1 color-operand0) 0
            (gfx-ref g env-stage 1 color-operand1) 0
            (gfx-ref g env-stage 1 color-scale) 1
            (gfx-ref g env-stage 1 alpha-op) 0
            (gfx-ref g env-stage 1 alpha-source0) 9
            (gfx-ref g env-stage 1 alpha-operand0) 2
            (gfx-ref g env-stage 1 alpha-scale) 1
            (gfx-ref g env-stage 1 buffer-color) 0
            (gfx-ref g env-stage 1 buffer-alpha) 0)))
  nil)

(defun dc-pack-vertex (vidx x y z u v col off-col vfog-en w h)
  "Pack one PowerVR2 screen-space vertex into *DC-VERTS* at vertex slot VIDX (24 u32 words)."
  (declare (type u32 vidx col off-col w h) (type u8 vfog-en) (type single-float x y z u v))
  (let* ((at (* vidx +dc-vwords+))
         (inv-w (cond ((not (= z z)) 0.000001)
                      ((> z 100000.0) 100000.0)
                      ((< z 0.000001) 0.000001)
                      (t z)))
         (w-clip (/ 1.0 inv-w))
         (z-clip (/ 1.0 (+ inv-w 1.0)))
         (x-ndc (- (/ (* 2.0 x) (float w 1.0)) 1.0))
         (y-ndc (- (/ (* 2.0 y) (float h 1.0)) 1.0))
         (r (/ (float (ldb (byte 8 16) col) 1.0) 255.0))
         (g (/ (float (ldb (byte 8 8) col) 1.0) 255.0))
         (b (/ (float (ldb (byte 8 0) col) 1.0) 255.0))
         (a (/ (float (ldb (byte 8 24) col) 1.0) 255.0))
         (vb *dc-verts*))
    (declare (type u32 at) (type single-float inv-w w-clip z-clip x-ndc y-ndc r g b a))
    (when (= vfog-en 1)
      (let* ((fa (/ (float (ldb (byte 8 24) off-col) 1.0) 255.0))
             (fc (aref sys.dreamcast::*pvr-regs* (ash #xB8 -2)))
             (fr (/ (float (ldb (byte 8 16) fc) 1.0) 255.0))
             (fg (/ (float (ldb (byte 8 8) fc) 1.0) 255.0))
             (fb (/ (float (ldb (byte 8 0) fc) 1.0) 255.0))
             (k (- 1.0 fa)))
        (declare (type u32 fc) (type single-float fa fr fg fb k))
        (setq r (+ (* r k) (* fr fa))
              g (+ (* g k) (* fg fa))
              b (+ (* b k) (* fb fa)))))
    ;; loc 0: clip position (envshade multiplies y and z by -1, so z_ndc = z_clip / w_clip = inv-w / (inv-w + 1))
    (setf (aref vb at)       (f32-bits (* x-ndc w-clip))
          (aref vb (+ at 1)) (f32-bits (- (* y-ndc w-clip)))
          (aref vb (+ at 2)) (f32-bits (- z-clip))
          (aref vb (+ at 3)) (f32-bits w-clip)
          ;; loc 4 (quat, unused)
          (aref vb (+ at 4)) 0 (aref vb (+ at 5)) 0 (aref vb (+ at 6)) 0 (aref vb (+ at 7)) 0
          ;; loc 1: primary color RGBA
          (aref vb (+ at 8))  (f32-bits r)
          (aref vb (+ at 9))  (f32-bits g)
          (aref vb (+ at 10)) (f32-bits b)
          (aref vb (+ at 11)) (f32-bits a)
          ;; loc 2: tc01 (envshade samples (s, 1 - t), so store (u, 1 - v))
          (aref vb (+ at 12)) (f32-bits u)
          (aref vb (+ at 13)) (f32-bits (- 1.0 v))
          (aref vb (+ at 14)) 0 (aref vb (+ at 15)) 0
          ;; loc 6/5/3 (tcw, view, tc2, unused)
          (aref vb (+ at 16)) 0 (aref vb (+ at 17)) 0 (aref vb (+ at 18)) 0 (aref vb (+ at 19)) 0
          (aref vb (+ at 20)) 0 (aref vb (+ at 21)) 0 (aref vb (+ at 22)) 0 (aref vb (+ at 23)) 0))
  nil)

;;; BY HAND (#4389): Vulkan-only present-vkgfx state-batch draw bridge. Wanted: backend-neutral present-gfx + envshade across vk/dx12/mtl.
(defun dc-vk-flush-batch (vcount w h list tex isp tsp tcw off-en off-col pt-ref clip0 clip1)
  "Submit one batched PowerVR2 draw call of VCOUNT vertices through present-vkgfx-draw-vb."
  (declare (type u32 vcount w h isp tsp tcw off-col pt-ref clip0 clip1) (type u8 list tex off-en))
  (when (< vcount 3) (return-from dc-vk-flush-batch nil))
  (let* ((vx *vkgfx*) (g *dc-gfx*)
         (tw (ash 8 (ldb (byte 3 3) tsp)))
         (th (ash 8 (ldb (byte 3 0) tsp)))
         (sx (if (/= clip1 0) (min w (logand clip0 #xFFFF)) 0))
         (sy (if (/= clip1 0) (min h (ash clip0 -16)) 0))
         (sx1 (if (/= clip1 0) (min w (logand clip1 #xFFFF)) w))
         (sy1 (if (/= clip1 0) (min h (ash clip1 -16)) h))
         (sw (if (> sx1 sx) (- sx1 sx) 1))
         (sh (if (> sy1 sy) (- sy1 sy) 1)))
    (declare (type u32 tw th sx sy sx1 sy1 sw sh))
    (dc-configure-gfx g w h list tex isp tsp off-en off-col pt-ref)
    (setf (gfx-ref g scissor 0 x) sx
          (gfx-ref g scissor 0 y) sy
          (gfx-ref g scissor 0 width) sw
          (gfx-ref g scissor 0 height) sh)
    (present-vkgfx-draw-vb
      (vx g p pg :vp-limit 4096.0 :vp-flip nil
       :pre-pass-form
       (let ((im (present-target p *dc-cur-target* w h +dc-color-fmt+)))
         (declare (type u32 im))
         (if (= *dc-cur-target* +dc-color-addr+)
             (setq *dc-vk-image* im)
             (dc-rtt-record (logand *dc-cur-target* #x007FFFFF) im w h))
         (present-target p +dc-depth-addr+ w h +dc-depth-fmt+))
       :vs-handle (progn (when (= (vgx-vs-slot vx) 0) (setf (vgx-vs-slot vx) (present-vkgfx-env-module vx p g 0)))
                         (if (= (vgx-vs-slot vx) 0) 0 (pair-module-at (vgx-pc vx) (- (vgx-vs-slot vx) 1))))
       :fs-handle (let ((s (present-vkgfx-env-module vx p g 1)))
                    (if (= s 0) 0 (pair-module-at (vgx-pc vx) (- s 1))))
       :prepare-textures (let ((pc (vgx-pc vx)))
                           (setf (aref (pc-layouts pc) 0) (vk-value VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL))
                           (if (= tex 1)
                               (let ((im (dc-tex-image p tsp tcw tw th))
                                     (lvls (dc-mip-levels tsp tcw tw th)))
                                 (declare (type u32 im lvls))
                                 (setf (aref (pc-views pc) 0) (if (= im 0) (pair-dummy pc p 0) (pair-view pc p im lvls 0))
                                       (aref (pc-samplers pc) 0) (dc-sampler p g tsp lvls)))
                               (setf (aref (pc-views pc) 0) (pair-dummy pc p 0)
                                     (aref (pc-samplers pc) 0) (dc-sampler p g 0 1)))
                           (pair-ready-mask pc 1))
       :stage-data (present-env-stage-data p g *dc-lut* *dc-ptlut*)
       :vertex-offset-form (present-env-upload-vertices p *dc-verts* (* vcount +dc-vwords+))
       :clear-form (when (= *dc-vk-need-clear* 1)
                     (setq *dc-vk-need-clear* 0)
                     (present-clear-pass-rect p 1 0 *dc-bg-r* *dc-bg-g* *dc-bg-b* 1.0 0.0 0 0 0 w h)
                     (present-clear-pass-rect p 6 0 0.0 0.0 0.0 0.0 0.0 0 0 0 w h))
       :vertex-input-form (progn (present-env-vertex-input pg +dc-vwords+) 0)
       :patch-pipeline (setf (gfx-ref pg raster depth-negative-one) 0)
       :vp-x 0.0 :vp-y 0.0 :vp-w (float w 1.0) :vp-h (float h 1.0) :vp-min-d 0.0 :vp-max-d 1.0
       :sc-x sx :sc-y sy :sc-w sw :sc-h sh
       :count-form vcount
       :on-drawn (setq *dc-vk-draws* (+ *dc-vk-draws* 1)))))
  nil)

;;; BY HAND (#4389): back-to-front translucent triangle Shell sort. Wanted: shared present depth-sort helper.
(defun dc-sort-trans-list (ntris)
  "Collect translucent (list=2) triangle indices and sort back-to-front (ascending 1/w) -> count."
  (declare (type u32 ntris))
  (let ((cnt 0))
    (declare (type u32 cnt))
    (dotimes (ti ntris)
      (when (= (aref sys.dreamcast::*ta-tri-list* ti) 2)
        (let* ((base (* ti 3))
               (z (+ (aref sys.dreamcast::*ta-tri-z* base)
                     (aref sys.dreamcast::*ta-tri-z* (+ base 1))
                     (aref sys.dreamcast::*ta-tri-z* (+ base 2)))))
          (declare (type u32 base) (type single-float z))
          (setf (aref *dc-trans-idx* cnt) ti
                (aref *dc-trans-z* cnt) (if (= z z) z 0.0))
          (setq cnt (+ cnt 1)))))
    ;; Shell sort (in-place, fast for typical 100..4000 translucent triangles per frame)
    (let ((gap (ash cnt -1)))
      (declare (type u32 gap))
      (loop while (> gap 0) do
        (loop for i from gap below cnt do
          (let ((idx (aref *dc-trans-idx* i))
                (zv (aref *dc-trans-z* i))
                (j i))
            (declare (type u32 idx j) (type single-float zv))
            (loop while (and (>= j gap)
                             (let ((pz (aref *dc-trans-z* (- j gap))))
                               (declare (type single-float pz))
                               (or (> pz zv)
                                   (and (= pz zv) (> (aref *dc-trans-idx* (- j gap)) idx))))) do
              (setf (aref *dc-trans-idx* j) (aref *dc-trans-idx* (- j gap))
                    (aref *dc-trans-z* j) (aref *dc-trans-z* (- j gap))
                    j (- j gap)))
            (setf (aref *dc-trans-idx* j) idx
                  (aref *dc-trans-z* j) zv)))
        (setq gap (ash gap -1))))
    cnt))

(defun dc-vk-draw-list (list w h pt-ref)
  "Batch and submit all triangles in PowerVR2 list LIST to Vulkan (back-to-front sorted for list 2)."
  (declare (type u8 list) (type u32 w h pt-ref))
  (let* ((ntris sys.dreamcast::*ta-tri-count*)
         (sorted (if (= list 2) 1 0))
         (count (if (= sorted 1) (dc-sort-trans-list ntris) ntris))
         (b-vcount 0) (b-tex 0) (b-isp 0) (b-tsp 0) (b-tcw 0) (b-off 0) (b-ocol 0)
         (b-c0 0) (b-c1 0))
    (declare (type u32 ntris count b-vcount b-isp b-tsp b-tcw b-ocol b-c0 b-c1)
             (type u8 sorted b-tex b-off))
    (dotimes (si count)
      (let ((ti (if (= sorted 1) (aref *dc-trans-idx* si) si)))
        (declare (type u32 ti))
        (when (or (= sorted 1) (= (aref sys.dreamcast::*ta-tri-list* ti) list))
          (let* ((base (* ti 3))
                 (tex (aref sys.dreamcast::*ta-tri-tex* ti))
                 (isp (aref sys.dreamcast::*ta-tri-isp* ti))
                 (tsp (aref sys.dreamcast::*ta-tri-tsp* ti))
                 (tcw (aref sys.dreamcast::*ta-tri-tcw* ti))
                 (off (aref sys.dreamcast::*ta-tri-off* ti))
                 (ocol (if (= off 1) (aref sys.dreamcast::*ta-tri-o* base) 0))
                 (c0 (aref sys.dreamcast::*ta-tri-clip0* ti))
                 (c1 (aref sys.dreamcast::*ta-tri-clip1* ti)))
            (declare (type u32 base isp tsp tcw ocol c0 c1) (type u8 tex off))
            (when (and (> b-vcount 0)
                       (or (>= (+ b-vcount 3) +dc-max-verts+)
                           (/= tex b-tex) (/= isp b-isp) (/= tsp b-tsp)
                           (and (= tex 1) (/= tcw b-tcw))
                           (/= off b-off) (/= ocol b-ocol)
                           (/= c0 b-c0) (/= c1 b-c1)))
              (dc-vk-flush-batch b-vcount w h list b-tex b-isp b-tsp b-tcw b-off b-ocol pt-ref b-c0 b-c1)
              (setq b-vcount 0))
            (when (= b-vcount 0)
              (setq b-tex tex b-isp isp b-tsp tsp b-tcw tcw b-off off b-ocol ocol b-c0 c0 b-c1 c1))
            (let ((vfog-en (if (and (= off 1) (= (ldb (byte 2 22) tsp) 1)) 1 0)))
              (declare (type u8 vfog-en))
              (dotimes (k 3)
                (let ((vi (+ base k)))
                  (declare (type u32 vi))
                  (dc-pack-vertex (+ b-vcount k)
                                  (aref sys.dreamcast::*ta-tri-x* vi)
                                  (aref sys.dreamcast::*ta-tri-y* vi)
                                  (aref sys.dreamcast::*ta-tri-z* vi)
                                  (aref sys.dreamcast::*ta-tri-u* vi)
                                  (aref sys.dreamcast::*ta-tri-v* vi)
                                  (aref sys.dreamcast::*ta-tri-c* vi)
                                  (aref sys.dreamcast::*ta-tri-o* vi)
                                  vfog-en w h))))
            (setq b-vcount (+ b-vcount 3))))))
    (when (> b-vcount 0)
      (dc-vk-flush-batch b-vcount w h list b-tex b-isp b-tsp b-tcw b-off b-ocol pt-ref b-c0 b-c1)))
  nil)

(defun dc-vk-submit-modvol (vcount w h mode)
  "Submit PowerVR2 modifier-volume pass (MODE 0 = Z-fail stencil mark, 1 = cheap-shadow multiply + clear)."
  (declare (type u32 vcount w h) (type u8 mode))
  (when (< vcount 3) (return-from dc-vk-submit-modvol nil))
  (let ((vx *vkgfx*) (g *dc-gfx*))
    (dc-configure-gfx g w h 0 0 0 0 0 0 0)
    (setf (gfx-ref g fog enable) 0
          (gfx-ref g raster cull-mode) (gfx-code cull-mode none)
          (gfx-ref g stencil test) 1)
    (if (= mode 0)
        (setf (gfx-ref g blend 0 write-enable) 0
              (gfx-ref g blend 0 write-mask) 0
              (gfx-ref g depth test) 1
              (gfx-ref g depth write) 0
              (gfx-ref g depth compare) (gfx-code compare-op greater-or-equal)
              (gfx-ref g stencil-face 0 compare) (gfx-code compare-op always)
              (gfx-ref g stencil-face 0 fail-op) (gfx-code stencil-op keep)
              (gfx-ref g stencil-face 0 pass-op) (gfx-code stencil-op keep)
              (gfx-ref g stencil-face 0 depth-fail-op) (gfx-code stencil-op decrement-and-wrap)
              (gfx-ref g stencil-face 0 compare-mask) #xFF
              (gfx-ref g stencil-face 0 write-mask) #xFF
              (gfx-ref g stencil-face 0 reference) 0
              (gfx-ref g stencil-face 1 compare) (gfx-code compare-op always)
              (gfx-ref g stencil-face 1 fail-op) (gfx-code stencil-op keep)
              (gfx-ref g stencil-face 1 pass-op) (gfx-code stencil-op keep)
              (gfx-ref g stencil-face 1 depth-fail-op) (gfx-code stencil-op increment-and-wrap)
              (gfx-ref g stencil-face 1 compare-mask) #xFF
              (gfx-ref g stencil-face 1 write-mask) #xFF
              (gfx-ref g stencil-face 1 reference) 0)
        (setf (gfx-ref g blend 0 write-enable) 1
              (gfx-ref g blend 0 write-mask) 15
              (gfx-ref g blend 0 enable) 1
              (gfx-ref g blend 0 src-color) (gfx-code blend-factor zero)
              (gfx-ref g blend 0 dst-color) (gfx-code blend-factor src-color)
              (gfx-ref g blend 0 src-alpha) (gfx-code blend-factor zero)
              (gfx-ref g blend 0 dst-alpha) (gfx-code blend-factor one)
              (gfx-ref g depth test) 0
              (gfx-ref g depth write) 0
              (gfx-ref g stencil-face 0 compare) (gfx-code compare-op not-equal)
              (gfx-ref g stencil-face 0 fail-op) (gfx-code stencil-op zero)
              (gfx-ref g stencil-face 0 pass-op) (gfx-code stencil-op zero)
              (gfx-ref g stencil-face 0 depth-fail-op) (gfx-code stencil-op zero)
              (gfx-ref g stencil-face 0 compare-mask) #xFF
              (gfx-ref g stencil-face 0 write-mask) #xFF
              (gfx-ref g stencil-face 0 reference) 0
              (gfx-ref g stencil-face 1 compare) (gfx-code compare-op not-equal)
              (gfx-ref g stencil-face 1 fail-op) (gfx-code stencil-op zero)
              (gfx-ref g stencil-face 1 pass-op) (gfx-code stencil-op zero)
              (gfx-ref g stencil-face 1 depth-fail-op) (gfx-code stencil-op zero)
              (gfx-ref g stencil-face 1 compare-mask) #xFF
              (gfx-ref g stencil-face 1 write-mask) #xFF
              (gfx-ref g stencil-face 1 reference) 0))
    (present-vkgfx-draw-vb
      (vx g p pg :vp-limit 4096.0 :vp-flip nil
       :pre-pass-form
       (let ((im (present-target p *dc-cur-target* w h +dc-color-fmt+)))
         (declare (type u32 im))
         (if (= *dc-cur-target* +dc-color-addr+)
             (setq *dc-vk-image* im)
             (dc-rtt-record (logand *dc-cur-target* #x007FFFFF) im w h))
         (present-target p +dc-depth-addr+ w h +dc-depth-fmt+))
       :vs-handle (progn (when (= (vgx-vs-slot vx) 0) (setf (vgx-vs-slot vx) (present-vkgfx-env-module vx p g 0)))
                         (if (= (vgx-vs-slot vx) 0) 0 (pair-module-at (vgx-pc vx) (- (vgx-vs-slot vx) 1))))
       :fs-handle (let ((s (present-vkgfx-env-module vx p g 1)))
                    (if (= s 0) 0 (pair-module-at (vgx-pc vx) (- s 1))))
       :prepare-textures (let ((pc (vgx-pc vx)))
                           (setf (aref (pc-layouts pc) 0) (vk-value VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL)
                                 (aref (pc-views pc) 0) (pair-dummy pc p 0)
                                 (aref (pc-samplers pc) 0) (dc-sampler p g 0 1))
                           (pair-ready-mask pc 1))
       :stage-data (present-env-stage-data p g *dc-lut* *dc-ptlut*)
       :vertex-offset-form (present-env-upload-vertices p *dc-verts* (* vcount +dc-vwords+))
       :clear-form (when (= *dc-vk-need-clear* 1)
                     (setq *dc-vk-need-clear* 0)
                     (present-clear-pass-rect p 1 0 *dc-bg-r* *dc-bg-g* *dc-bg-b* 1.0 0.0 0 0 0 w h)
                     (present-clear-pass-rect p 6 0 0.0 0.0 0.0 0.0 0.0 0 0 0 w h))
       :vertex-input-form (progn (present-env-vertex-input pg +dc-vwords+) 0)
       :patch-pipeline (setf (gfx-ref pg raster depth-negative-one) 0)
       :vp-x 0.0 :vp-y 0.0 :vp-w (float w 1.0) :vp-h (float h 1.0) :vp-min-d 0.0 :vp-max-d 1.0
       :sc-x 0 :sc-y 0 :sc-w w :sc-h h
       :count-form vcount
       :on-drawn (setq *dc-vk-draws* (+ *dc-vk-draws* 1)))))
  nil)

(defun dc-vk-draw-modvol (list w h)
  "Apply PowerVR2 cheap-shadow modifier volumes (LIST 1 or 3) via Z-fail stencil + multiply quad."
  (declare (type u8 list) (type u32 w h))
  (let* ((sscale (aref sys.dreamcast::*pvr-regs* (ash #x74 -2)))
         (cheap-en (ldb (byte 1 8) sscale))
         (inten (logand sscale #xFF))
         (ntris sys.dreamcast::*ta-tri-count*)
         (vcount 0)
         (has-any 0))
    (declare (type u32 sscale inten ntris vcount) (type u8 cheap-en has-any))
    (when (= cheap-en 0) (return-from dc-vk-draw-modvol nil))
    (dotimes (ti ntris)
      (when (= (aref sys.dreamcast::*ta-tri-list* ti) list)
        (when (>= (+ vcount 3) +dc-max-verts+)
          (dc-vk-submit-modvol vcount w h 0)
          (setq vcount 0))
        (let ((base (* ti 3)))
          (declare (type u32 base))
          (dotimes (k 3)
            (let ((vi (+ base k)))
              (declare (type u32 vi))
              (dc-pack-vertex (+ vcount k)
                              (aref sys.dreamcast::*ta-tri-x* vi)
                              (aref sys.dreamcast::*ta-tri-y* vi)
                              (aref sys.dreamcast::*ta-tri-z* vi)
                              0.0 0.0 #xFFFFFFFF 0 0 w h))))
        (setq vcount (+ vcount 3) has-any 1)))
    (when (> vcount 0) (dc-vk-submit-modvol vcount w h 0))
    (when (= has-any 1)
      (let ((col (logior #xFF000000 (ash inten 16) (ash inten 8) inten))
            (fw (float w 1.0))
            (fh (float h 1.0)))
        (declare (type u32 col) (type single-float fw fh))
        (dc-pack-vertex 0 0.0 0.0 1.0 0.0 0.0 col 0 0 w h)
        (dc-pack-vertex 1 fw  0.0 1.0 0.0 0.0 col 0 0 w h)
        (dc-pack-vertex 2 fw  fh  1.0 0.0 0.0 col 0 0 w h)
        (dc-pack-vertex 3 0.0 0.0 1.0 0.0 0.0 col 0 0 w h)
        (dc-pack-vertex 4 fw  fh  1.0 0.0 0.0 col 0 0 w h)
        (dc-pack-vertex 5 0.0 fh  1.0 0.0 0.0 col 0 0 w h)
        (dc-vk-submit-modvol 6 w h 1))))
  nil)

(defun dc-vk-render-scene ()
  "Render all queued PowerVR2 triangles on Vulkan -> 1 if rendered on GPU, 0 to fall back to CPU."
  (when (= (pr-open *present*) 0) (return-from dc-vk-render-scene 0))
  (let* ((sw sys.dreamcast::*screen-w*)
         (sh sys.dreamcast::*screen-h*)
         (xclip (aref sys.dreamcast::*pvr-regs* (ash #x68 -2)))
         (yclip (aref sys.dreamcast::*pvr-regs* (ash #x6C -2)))
         (x0 (logand xclip #x7FF))
         (x1 (ldb (byte 11 16) xclip))
         (y0 (logand yclip #x3FF))
         (y1 (ldb (byte 10 16) yclip))
         (cw (if (> x1 x0) (+ (- x1 x0) 1) sw))
         (ch (if (> y1 y0) (+ (- y1 y0) 1) sh))
         (fbw (logand (aref sys.dreamcast::*pvr-regs* (ash #x60 -2)) #x007FFFFC))
         (fbr (logand (aref sys.dreamcast::*pvr-regs* (ash #x50 -2)) #x007FFFFC))
         (is-rtt (if (and (or (< cw 320) (< ch 240)) (/= fbw fbr)) 1 0))
         (w (if (= is-rtt 1) (min 1024 (max 8 cw)) sw))
         (h (if (= is-rtt 1) (min 1024 (max 8 ch)) sh))
         (bg (sys.dreamcast::pvr-bg-color))
         (pt-ref (logand (aref sys.dreamcast::*pvr-regs* (ash #x11C -2)) #xFF)))
    (declare (type u32 sw sh xclip yclip x0 x1 y0 y1 cw ch fbw fbr w h bg pt-ref) (type u8 is-rtt))
    (setq *dc-cur-target* (if (= is-rtt 1) (logior #xE2000000 fbw) +dc-color-addr+)
          *dc-bg-r* (/ (float (ldb (byte 8 16) bg) 1.0) 255.0)
          *dc-bg-g* (/ (float (ldb (byte 8 8) bg) 1.0) 255.0)
          *dc-bg-b* (/ (float (ldb (byte 8 0) bg) 1.0) 255.0)
          *dc-vk-need-clear* 1)
    (dc-prepare-fog-lut *dc-gfx*)
    (dc-vk-draw-list 0 w h pt-ref)
    (dc-vk-draw-list 4 w h pt-ref)
    (dc-vk-draw-modvol 1 w h)
    (dc-vk-draw-list 2 w h pt-ref)
    (dc-vk-draw-modvol 3 w h)
    (when (= is-rtt 0) (setq *dc-vk-rendered* 1)))
  1)

(defun sys.dreamcast::pvr-render-hook () (dc-vk-render-scene))
(defun sys.dreamcast::pvr-vk-active-p () *dc-vk-rendered*)
