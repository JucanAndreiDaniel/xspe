;;;; raster.lisp - immediate primitives of the abstract state drawn exactly on Vulkan: compute shaders over a rasterizer's memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A GPU that draws into a memory of its own, its frame buffer and its
;;;; textures in one (the PS1's VRAM), says each primitive in the abstract
;;;; state (src/core/gfx.lisp: immediate vertices, the rasterization RULES,
;;;; texture 0 and sampler 0, the combine equation, the mask bit, dithering,
;;;; scissor 0, colour target 0). The presenter keeps that memory as an
;;;; R16_UINT image (the device layer's raster memory) and draws each
;;;; primitive with a compute shader over the pixels it may cover, every
;;;; pixel computed as the rules say, integer for integer: so the image
;;;; equals the GPU's reference rasterizer's memory, which tests compare
;;;; (tests/present/raster.lisp, and a machine's check mode). Fixed-function
;;;; Vulkan rasterization cannot be exact here: pixel centres, its own edge
;;;; and interpolation arithmetic, no 5-bit blending on stored channels.
;;;;
;;;;   (present-raster-open 1024 512)      ; the memory, the shaders
;;;;   (present-raster-draw gfx)           ; the primitive the state holds -> 1 drawn, 0 not
;;;;   (present-raster-upload x y w h)     ; after PRESENT-RASTER-PUT16s: memory the GPU wrote otherwise
;;;;   (present-raster-show x y w h 24bit) ; the display area as the frame shown
;;;;
;;;; The rules drawn: psx-spans (the PS1's, src/isa/psxgpu/raster.lisp, whose
;;;; per-primitive set-up PRESENT-RASTER-TRIANGLE repeats: the gradients, the
;;;; DDA slopes) into an a1b5g5r5 target, linear, pitch 2048, at address 0,
;;;; texels of index4, index8 or a1b5g5r5 in the same memory. Other rules
;;;; and targets are counted as skipped (the GS's: TODO).
;;;;
;;;; Order. One dispatch per triangle, rectangle or line, a barrier after
;;;; each: a primitive covers a pixel once, so the result does not depend on
;;;; the order of the invocations; the primitives are applied in order.

(in-package :present)

;;; ---- the parameters of a dispatch ----------------------------------------------------------------
;;; 32-bit words at an offset of the upload buffer (binding 1); a dispatch's
;;; block is +RASTER-PARAM-BYTES+ apart from the next.

(define-sx-params
  :kind :ox :oy :w :h :x1 :y1 :x2 :y2 :flags :mask-or :ca :cb :cd :fix :flat
  :tpx :tpy :depth :clutx :cluty :umask :ufix :vmask :vfix (25 :dither) (41 :x0) :y0 :r0 :g0 :b0
  :drdx :drdy :dgdx :dgdy :dbdx :dbdy :u0 :v0 :dudx :dudy :dvdx :dvdy :tx :ty :ldx :mx :my :sdx0 :sdx1 :by
  :left :mask-pass)
(define-sx-params (41 :lx) :ly :lsx :lsy :lr :lg :lb :lsr :lsg :lsb)

(defconstant +raster-param-bytes+ 512)
;; every block fits its stride (and the device layer's range, 1024 bytes)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (unless (< (* 4 (reduce #'max (mapcar #'cdr *sx-param-names*))) 512)
    (error "the raster parameters do not fit +RASTER-PARAM-BYTES+")))

;; FLAGS bits
(defconstant +rf-textured+ 1)
(defconstant +rf-raw+ 2)
(defconstant +rf-shaded+ 4)
(defconstant +rf-combine+ 8)
(defconstant +rf-select+ 16)
(defconstant +rf-dither+ 32)
(defconstant +rf-mask-test+ 64)
(defconstant +rf-24bit+ 128)

;;; ---- the shaders ---------------------------------------------------------------------------------

;; an 8-bit channel value, maybe out of range, as 5 bits, saturated
(define-sx sat5 (v) (if (<= v 0) 0 (if (>= v 255) 31 (ash v -3))))
;; a combine operand of channel values B (destination) and F (source): 0 source, 1 destination, 2 zero
(define-sx combine-term (sel b f) (if (= sel 0) f (if (= sel 1) b 0)))
;; one 5-bit channel of the combine equation ((A - B) * FIX >> 7) + D, clamped
(define-sx combine-chan (b f)
  (clamp (+ (ash (* (- (combine-term (param :ca) b f) (combine-term (param :cb) b f)) (param :fix)) -7)
            (combine-term (param :cd) b f))
         0 31))

(defun raster-texel (u v)
  "the texel at texel coordinates U V (ids): through the window (region-repeat), from a 4-bit or
   8-bit index page and its CLUT, or a 15-bit page -> its id"
  (declare (type u32 u v))
  (let* ((uu (sx (logand (logior (logand u (param :umask)) (param :ufix)) 255)))
         (vv (sx (logand (logior (logand v (param :vmask)) (param :vfix)) 255)))
         (ty (sx (+ (param :tpy) vv)))
         (depth (sx (param :depth)))
         (t4 (sx (mem (+ (param :tpx) (ash uu -2)) ty)))
         (t8 (sx (mem (+ (param :tpx) (ash uu -1)) ty)))
         (index (sx (if (= depth 0)
                        (logand (shr t4 (shl (logand uu 3) 2)) 15)
                        (logand (shr t8 (shl (logand uu 1) 3)) 255))))
         (clut (sx (mem (+ (param :clutx) index) (param :cluty)))))
    (sx (if (>= depth 2) (mem (+ (param :tpx) uu) ty) clut))))

(defun raster-color (c tx d textured)
  "the 15-bit colour: texel TX raw or modulated by colour C (texel * colour / 128), or C;
   dithered by D before narrowing (5 bits a channel)"
  (declare (type u32 c tx d textured))
  (let* ((raw (sx (/= (logand (param :flags) 2) 0)))
         (cr (sx (logand c 255))) (cg (sx (logand (ash c -8) 255))) (cb (sx (logand (ash c -16) 255)))
         (tr (sx (logand tx 31))) (tg (sx (logand (ash tx -5) 31))) (tb (sx (logand (ash tx -10) 31)))
         (pr (sx (if textured (if raw tr (sat5 (+ (ash (* tr cr) -4) d))) (sat5 (+ cr d)))))
         (pg (sx (if textured (if raw tg (sat5 (+ (ash (* tg cg) -4) d))) (sat5 (+ cg d)))))
         (pb (sx (if textured (if raw tb (sat5 (+ (ash (* tb cb) -4) d))) (sat5 (+ cb d))))))
    (sx (logior pr (ash pg 5) (ash pb 10)))))

(defun raster-blend (dst f)
  "the combine equation on the 5-bit channels of destination DST and source F"
  (declare (type u32 dst f))
  (let ((br (sx (logand dst 31))) (bg (sx (logand (ash dst -5) 31))) (bb (sx (logand (ash dst -10) 31)))
        (fr (sx (logand f 31))) (fg (sx (logand (ash f -5) 31))) (fb (sx (logand (ash f -10) 31))))
    (sx (logior (combine-chan br fr) (ash (combine-chan bg fg) 5) (ash (combine-chan bb fb) 10)))))

(defun raster-plot (x y c u v dith cover)
  "the pixel pipeline at pixel (X, Y): colour C (#xBBGGRR), texel coordinates U V, DITH (an i32:
   dither), COVER (a bool: the primitive covers the pixel); as src/isa/psxgpu/raster.lisp's PLOT"
  (declare (type u32 x y c u v dith cover))
  (let* ((flags (sx (param :flags)))
         (textured (sx (/= (logand flags 1) 0)))
         (dst (sx (mem x y)))
         (tx (sx (if textured (raster-texel u v) 0)))
         (bit15 (sx (logand tx 32768)))
         (semi (sx (and (/= (logand flags 8) 0) (or (= (logand flags 16) 0) (/= bit15 0)))))
         (d (sx (if (/= dith 0) (param (+ 25 (logior (logand x 3) (ash (logand y 3) 2)))) 0)))
         (f (raster-color c tx d textured))
         (out (sx (logior (if semi (raster-blend dst f) f) bit15 (param :mask-or))))
         (write (sx (and cover
                         (not (and (/= (logand flags 64) 0) (/= (logand (ash dst -15) 1) (param :mask-pass))))
                         (not (and textured (= tx 0)))))))
    (let ((merge (sx-when-begin write)))
      (sx-mem-write (sx (logand x 1023)) (sx (logand y 511)) out)
      (sx-when-end merge)))
  nil)

(defun raster-triangle-shader ()
  "a triangle: the pixels of rows TY..BY-1 between the long edge and a short one, spans from
   16.16 DDA positions; colour and texel coordinates in 20.12 from vertex X0 Y0"
  (sx-begin)
  (let* ((gx (sx-gid 0)) (gy (sx-gid 1))
         (x (sx (+ (param :ox) gx))) (y (sx (+ (param :oy) gy)))
         (lx (sx (+ (* (param :tx) 65536) (* (param :ldx) (- y (param :ty))))))
         (sx0 (sx (if (< y (param :my))
                      (+ (* (param :tx) 65536) (* (param :sdx0) (- y (param :ty))))
                      (+ (* (param :mx) 65536) (* (param :sdx1) (- y (param :my)))))))
         (left (sx (/= (param :left) 0)))
         (xs (sx (max (ash (+ (if left lx sx0) 65535) -16) (param :x1))))
         (xe (sx (min (ash (+ (if left sx0 lx) 65535) -16) (+ (param :x2) 1))))
         (cover (sx (and (< gx (param :w)) (< gy (param :h)) (>= y (param :ty)) (< y (param :by))
                         (>= y (param :y1)) (<= y (param :y2)) (>= x xs) (< x xe))))
         (dx (sx (- x (param :x0)))) (dy (sx (- y (param :y0))))
         (ir (sx (clamp (ash (+ (* (param :r0) 4096) (* (param :drdx) dx) (* (param :drdy) dy) 2048) -12) 0 255)))
         (ig (sx (clamp (ash (+ (* (param :g0) 4096) (* (param :dgdx) dx) (* (param :dgdy) dy) 2048) -12) 0 255)))
         (ib (sx (clamp (ash (+ (* (param :b0) 4096) (* (param :dbdx) dx) (* (param :dbdy) dy) 2048) -12) 0 255)))
         (c (sx (if (/= (logand (param :flags) 4) 0) (logior ir (ash ig 8) (ash ib 16)) (param :flat))))
         (u (sx (ash (+ (* (param :u0) 4096) (* (param :dudx) dx) (* (param :dudy) dy) 2048) -12)))
         (v (sx (ash (+ (* (param :v0) 4096) (* (param :dvdx) dx) (* (param :dvdy) dy) 2048) -12))))
    (raster-plot x y c u v (sx (logand (param :flags) 32)) cover))
  (sx-end))

(defun raster-rectangle-shader ()
  "a rectangle: every pixel of OX OY W H, texel coordinates from U0 V0 at X0 Y0, never dithered"
  (sx-begin)
  (let* ((gx (sx-gid 0)) (gy (sx-gid 1))
         (x (sx (+ (param :ox) gx))) (y (sx (+ (param :oy) gy))))
    (raster-plot x y (sx (param :flat)) (sx (+ (param :u0) (- x (param :x0)))) (sx (+ (param :v0) (- y (param :y0))))
                 (sx 0) (sx (and (< gx (param :w)) (< gy (param :h))))))
  (sx-end))

(defun raster-line-shader ()
  "a line: step i of W, at 16.16 LX + i LSX, LY + i LSY, colour 16.16 LR + i LSR ..., in the drawing area"
  (sx-begin)
  (let* ((i (sx-gid 0)) (gy (sx-gid 1))
         (x (sx (ash (+ (param :lx) (* (param :lsx) i)) -16)))
         (y (sx (ash (+ (param :ly) (* (param :lsy) i)) -16)))
         (c (sx (logior (ash (+ (param :lr) (* (param :lsr) i)) -16)
                        (ash (ash (+ (param :lg) (* (param :lsg) i)) -16) 8)
                        (ash (ash (+ (param :lb) (* (param :lsb) i)) -16) 16)))))
    (raster-plot x y c (sx 0) (sx 0) (sx (logand (param :flags) 32))
                 (sx (and (< i (param :w)) (= gy 0) (>= x (param :x1)) (<= x (param :x2))
                          (>= y (param :y1)) (<= y (param :y2))))))
  (sx-end))

(defun raster-show-shader ()
  "the display area at OX OY, W x H pixels, into the output picture: 15-bit pixels (5 bits a
   channel, shifted up 3), or 24-bit ones packed 3 bytes a pixel (FLAGS bit 7)"
  (sx-begin)
  (let* ((x (sx-gid 0)) (y (sx-gid 1))
         (sy (sx (+ (param :oy) y)))
         (h (sx (mem (+ (param :ox) x) sy)))
         (byte (sx (* 3 x)))
         (w0 (sx (mem (+ (param :ox) (ash byte -1)) sy)))
         (w1 (sx (mem (+ (param :ox) (ash byte -1) 1) sy)))
         (odd (sx (/= (logand byte 1) 0)))
         (wide (sx (/= (logand (param :flags) 128) 0)))
         (r (sx (if wide (if odd (ash w0 -8) (logand w0 255)) (ash (logand h 31) 3))))
         (g (sx (if wide (if odd (logand w1 255) (ash w0 -8)) (ash (logand (ash h -5) 31) 3))))
         (b (sx (if wide (if odd (ash w1 -8) (logand w1 255)) (ash (logand (ash h -10) 31) 3))))
         (merge (sx-when-begin (sx (and (< x (param :w)) (< y (param :h)))))))
    (sx-out-write x y r g b)
    (sx-when-end merge))
  (sx-end))

;;; ---- opening ---------------------------------------------------------------------------------

(defstruct (raster (:conc-name rs-))
  (open 0 :type u8)
  (triangle 0 :type u64) (rectangle 0 :type u64) (line 0 :type u64) (show 0 :type u64)  ; pipelines
  (draws 0 :type u64) (skipped 0 :type u64) (dispatches 0 :type u64))

(declaim (type raster *raster*))
(defvar *raster* (make-raster))

(defun raster-pipeline (kind)
  "the compute pipeline of shader KIND (0 triangle, 1 rectangle, 2 line, 3 show) -> its handle, 0 on failure"
  (declare (type u8 kind))
  (let ((m *present-spv*) (words *present-spv-words*) (a *present-arena*) (p *present*))
    (case kind (0 (raster-triangle-shader)) (1 (raster-rectangle-shader)) (2 (raster-line-shader))
      (t (raster-show-shader)))
    (let ((n (isa.spirv:spv-finish m words #x00010000)))
      (if (= n 0)
          0
          (let ((code (vk-alloc a "uint32_t" n)))
            (if (= (vka-overflow a) 1)
                (progn (vka-reset a) 0)
                (progn
                  (dotimes (i n)
                    (vk-set a "uint32_t" (vk-elt "uint32_t" code i) (aref words i)))
                  (let ((module (vk-emit-shader-module a (pr-device p) code (* 4 n))))
                    (vka-reset a)
                    (if (= module 0) 0 (host-vkp-raster-pipeline module))))))))))

(defun present-raster-open (width height)
  "the rasterizer's memory, WIDTH x HEIGHT halfwords, and the shaders -> 0, or negative"
  (declare (type u32 width height))
  (let ((r *raster*))
    (cond ((= (pr-open *present*) 0) -1)
          ((= (rs-open r) 1) 0)
          ((/= (host-vkp-raster-open width height) 0) -2)
          (t
           (setq *sx-mem-w* width *sx-mem-h* height)
           (setf (rs-triangle r) (raster-pipeline 0) (rs-rectangle r) (raster-pipeline 1)
                 (rs-line r) (raster-pipeline 2) (rs-show r) (raster-pipeline 3))
           (if (or (= (rs-triangle r) 0) (= (rs-rectangle r) 0) (= (rs-line r) 0) (= (rs-show r) 0))
               -3
               (progn (setf (rs-open r) 1) 0))))))

;;; ---- the parameters ------------------------------------------------------------------------------

(defmacro rp (base name value)
  "parameter NAME of the block at BASE"
  `(host-vkp-put32 (+ ,base ,(* 4 (or (cdr (assoc name *sx-param-names*)) (error "no parameter ~S" name))))
                   (wrap 32 ,value)))

(defun raster-block ()
  "the next parameter block in the upload buffer -> its offset; the frame is flushed first when full"
  (let ((p *present*))
    (present-frame p)
    (when (> (+ (pr-upload p) (* 2 +raster-param-bytes+)) (pr-upload-size p))
      (present-flush p)
      (present-frame p))
    (let ((at (logand (+ (pr-upload p) (- +raster-param-bytes+ 1)) (lognot (- +raster-param-bytes+ 1)))))
      (setf (pr-upload p) (+ at +raster-param-bytes+))
      at)))

(defun raster-common (g at)
  "the parameters every primitive has, from the state G: drawing area, flags, combine, mask bit,
   texture page, CLUT, window, dither matrix -> 1, or 0 when the presenter cannot draw them"
  (declare (type gfx g) (type u32 at))
  (let ((tex (gfx-ref g texture 0 enable))
        (format (gfx-ref g texture 0 format))
        (page (ash (gfx-ref g texture 0 address) -1)) (clut (ash (gfx-ref g texture 0 clut-address) -1)))
    (unless (and (= (gfx-ref g raster rules) (gfx-code raster-rules psx-spans))
                 (= (gfx-ref g color-target 0 format) (texfmt-code a1b5g5r5))
                 (= (gfx-ref g attachment 0 address) 0) (= (gfx-ref g attachment 0 pitch) 2048)
                 (or (= (gfx-ref g combine enable) 0) (= (gfx-ref g combine c) (gfx-code combine-alpha fixed)))
                 (or (= tex 0) (= (gfx-ref g texture 0 pitch) 2048)))
      (return-from raster-common 0))
    (rp at :x1 (gfx-ref g scissor 0 x)) (rp at :y1 (gfx-ref g scissor 0 y))
    (rp at :x2 (- (+ (gfx-ref g scissor 0 x) (gfx-ref g scissor 0 width)) 1))
    (rp at :y2 (- (+ (gfx-ref g scissor 0 y) (gfx-ref g scissor 0 height)) 1))
    (rp at :flags (logior (if (= tex 1) +rf-textured+ 0)
                          (if (= (gfx-ref g texture 0 function) (gfx-code texture-function decal)) +rf-raw+ 0)
                          (if (= (gfx-ref g raster shade-model) (gfx-code shade-model smooth)) +rf-shaded+ 0)
                          (if (= (gfx-ref g combine enable) 1) +rf-combine+ 0)
                          (if (= (gfx-ref g combine select) (gfx-code combine-select all)) 0 +rf-select+)
                          (if (= (gfx-ref g raster dither) 1) +rf-dither+ 0)
                          (if (= (gfx-ref g mask-bit test) 1) +rf-mask-test+ 0)))
    (rp at :mask-or (if (= (gfx-ref g mask-bit force) 1) #x8000 0))
    (rp at :mask-pass (gfx-ref g mask-bit pass))
    (rp at :ca (gfx-ref g combine a)) (rp at :cb (gfx-ref g combine b)) (rp at :cd (gfx-ref g combine d))
    (rp at :fix (gfx-ref g combine fixed))
    (rp at :tpx (logand page 1023)) (rp at :tpy (logand (ash page -10) 511))
    (rp at :clutx (logand clut 1023)) (rp at :cluty (logand (ash clut -10) 511))
    (rp at :depth (cond ((= format (texfmt-code index4)) 0) ((= format (texfmt-code index8)) 1) (t 2)))
    (if (= (gfx-ref g sampler 0 address-u) (gfx-code address-mode region-repeat))
        (progn (rp at :umask (gfx-ref g sampler 0 region-u0)) (rp at :ufix (gfx-ref g sampler 0 region-u1)))
        (progn (rp at :umask 255) (rp at :ufix 0)))
    (if (= (gfx-ref g sampler 0 address-v) (gfx-code address-mode region-repeat))
        (progn (rp at :vmask (gfx-ref g sampler 0 region-v0)) (rp at :vfix (gfx-ref g sampler 0 region-v1)))
        (progn (rp at :vmask 255) (rp at :vfix 0)))
    (dotimes (k 16)
      (host-vkp-put32 (+ at (* 4 (+ (sx-param-index :dither) k))) (wrap 32 (gfx-ref g dither-matrix k value))))
    1))

(defun raster-dispatch (pipeline at w h)
  "PIPELINE over W x H invocations with the block at AT"
  (declare (type u64 pipeline) (type u32 at w h))
  (let ((r *raster*))
    (rp at :w w) (rp at :h h)
    (host-vkp-raster-dispatch pipeline at (floor (+ w 7) 8) (floor (+ h 7) 8))
    (setf (rs-dispatches r) (+ (rs-dispatches r) 1)))
  nil)

;;; ---- the primitives (psx-spans) --------------------------------------------------------------------

(defmacro vx (g i field) `(gfx-ref ,g immediate ,i ,field))
(defmacro chan8 (c n) `(logand (ash ,c ,(- n)) #xFF))

(defun raster-gradient (g a b c area fa fb fc dir)
  "the 20.12 derivative of an attribute over the plane through vertices A B C with values FA FB
   FC: DIR 0 d/dx, 1 d/dy (src/isa/psxgpu/raster.lisp's GRADIENT)"
  (declare (type gfx g) (type u8 a b c dir) (type s64 area) (type s32 fa fb fc))
  (let ((d1 (- fb fa)) (d2 (- fc fa))
        (y1 (- (vx g b y) (vx g a y))) (y2 (- (vx g c y) (vx g a y)))
        (x1 (- (vx g b x) (vx g a x))) (x2 (- (vx g c x) (vx g a x))))
    (declare (type s64 d1 d2 y1 y2 x1 x2))
    (sext 32 (wrap 32 (truncate (* (if (= dir 0) (- (* d1 y2) (* d2 y1)) (- (* d2 x1) (* d1 x2))) 4096) area)))))

(defun present-raster-triangle (g i0 i1 i2)
  "the triangle of immediate vertices I0 I1 I2 of the state G -> 1 drawn, 0 nothing to draw"
  (declare (type gfx g) (type u8 i0 i1 i2))
  (let* ((area (- (* (- (vx g i1 x) (vx g i0 x)) (- (vx g i2 y) (vx g i0 y)))
                  (* (- (vx g i2 x) (vx g i0 x)) (- (vx g i1 y) (vx g i0 y)))))
         (top i0) (mid i1) (bot i2) (tmp 0))
    (declare (type s64 area) (type u8 top mid bot tmp))
    (when (= area 0) (return-from present-raster-triangle 0))
    (when (< (vx g mid y) (vx g top y)) (setq tmp top top mid mid tmp))
    (when (< (vx g bot y) (vx g top y)) (setq tmp top top bot bot tmp))
    (when (< (vx g bot y) (vx g mid y)) (setq tmp mid mid bot bot tmp))
    (let ((xmin (min (vx g i0 x) (vx g i1 x) (vx g i2 x))) (xmax (max (vx g i0 x) (vx g i1 x) (vx g i2 x)))
          (ty (vx g top y)) (my (vx g mid y)) (by (vx g bot y)))
      (declare (type s32 xmin xmax ty my by))
      (when (or (>= (- xmax xmin) 1024) (>= (- by ty) 512) (= by ty))
        (return-from present-raster-triangle 0))
      (let ((at (raster-block)))
        (when (= (raster-common g at) 0)
          (return-from present-raster-triangle 0))
        (let ((c0 (vx g i0 color)) (c1 (vx g i1 color)) (c2 (vx g i2 color))
              (u0 (vx g i0 u)) (u1 (vx g i1 u)) (u2 (vx g i2 u)) (v0 (vx g i0 v)) (v1 (vx g i1 v)) (v2 (vx g i2 v))
              (tx (vx g top x)) (mx (vx g mid x)) (bx (vx g bot x))
              (x1 (max xmin (gfx-ref g scissor 0 x)))
              (y1 (max ty (gfx-ref g scissor 0 y)))
              (x2 (min xmax (- (+ (gfx-ref g scissor 0 x) (gfx-ref g scissor 0 width)) 1)))
              (y2 (min (- by 1) (- (+ (gfx-ref g scissor 0 y) (gfx-ref g scissor 0 height)) 1))))
          (declare (type s32 tx mx bx x1 y1 x2 y2))
          (when (or (> x1 x2) (> y1 y2))
            (return-from present-raster-triangle 0))
          (rp at :ox x1) (rp at :oy y1)
          (rp at :flat c0) (rp at :x0 (vx g i0 x)) (rp at :y0 (vx g i0 y))
          (rp at :r0 (chan8 c0 0)) (rp at :g0 (chan8 c0 8)) (rp at :b0 (chan8 c0 16))
          (rp at :drdx (raster-gradient g i0 i1 i2 area (chan8 c0 0) (chan8 c1 0) (chan8 c2 0) 0))
          (rp at :drdy (raster-gradient g i0 i1 i2 area (chan8 c0 0) (chan8 c1 0) (chan8 c2 0) 1))
          (rp at :dgdx (raster-gradient g i0 i1 i2 area (chan8 c0 8) (chan8 c1 8) (chan8 c2 8) 0))
          (rp at :dgdy (raster-gradient g i0 i1 i2 area (chan8 c0 8) (chan8 c1 8) (chan8 c2 8) 1))
          (rp at :dbdx (raster-gradient g i0 i1 i2 area (chan8 c0 16) (chan8 c1 16) (chan8 c2 16) 0))
          (rp at :dbdy (raster-gradient g i0 i1 i2 area (chan8 c0 16) (chan8 c1 16) (chan8 c2 16) 1))
          (rp at :u0 u0) (rp at :v0 v0)
          (rp at :dudx (raster-gradient g i0 i1 i2 area u0 u1 u2 0))
          (rp at :dudy (raster-gradient g i0 i1 i2 area u0 u1 u2 1))
          (rp at :dvdx (raster-gradient g i0 i1 i2 area v0 v1 v2 0))
          (rp at :dvdy (raster-gradient g i0 i1 i2 area v0 v1 v2 1))
          (rp at :tx tx) (rp at :ty ty) (rp at :mx mx) (rp at :my my) (rp at :by by)
          (rp at :ldx (truncate (* (- bx tx) 65536) (- by ty)))
          (rp at :sdx0 (if (= my ty) 0 (truncate (* (- mx tx) 65536) (- my ty))))
          (rp at :sdx1 (if (= by my) 0 (truncate (* (- bx mx) 65536) (- by my))))
          (rp at :left (if (> (- (* (- mx tx) (- by ty)) (* (- bx tx) (- my ty))) 0) 1 0))
          (raster-dispatch (rs-triangle *raster*) at (+ (- x2 x1) 1) (+ (- y2 y1) 1))
          1)))))

(defun present-raster-rectangle (g)
  "the rectangle of immediate vertices 0 (top left, texel coordinates there) and 1 (bottom right,
   excluded) -> 1 drawn, 0 nothing to draw"
  (declare (type gfx g))
  (let ((x0 (vx g 0 x)) (y0 (vx g 0 y)))
    (declare (type s32 x0 y0))
    (let ((cx0 (max x0 (gfx-ref g scissor 0 x))) (cy0 (max y0 (gfx-ref g scissor 0 y)))
          (cx1 (min (- (vx g 1 x) 1) (- (+ (gfx-ref g scissor 0 x) (gfx-ref g scissor 0 width)) 1)))
          (cy1 (min (- (vx g 1 y) 1) (- (+ (gfx-ref g scissor 0 y) (gfx-ref g scissor 0 height)) 1))))
      (declare (type s32 cx0 cy0 cx1 cy1))
      (when (or (> cx0 cx1) (> cy0 cy1))
        (return-from present-raster-rectangle 0))
      (let ((at (raster-block)))
        (when (= (raster-common g at) 0)
          (return-from present-raster-rectangle 0))
        (rp at :ox cx0) (rp at :oy cy0) (rp at :flat (vx g 0 color))
        (rp at :x0 x0) (rp at :y0 y0) (rp at :u0 (vx g 0 u)) (rp at :v0 (vx g 0 v))
        (raster-dispatch (rs-rectangle *raster*) at (+ (- cx1 cx0) 1) (+ (- cy1 cy0) 1))
        1))))

(defun present-raster-line (g)
  "the line from immediate vertex 0 to 1, both ends -> 1 drawn, 0 nothing to draw"
  (declare (type gfx g))
  (let* ((x0 (vx g 0 x)) (y0 (vx g 0 y)) (dx (- (vx g 1 x) x0)) (dy (- (vx g 1 y) y0))
         (steps (max (abs dx) (abs dy)))
         (a (vx g 0 color))
         (b (if (= (gfx-ref g raster shade-model) (gfx-code shade-model smooth)) (vx g 1 color) a)))
    (declare (type s32 x0 y0 dx dy steps))
    (when (or (>= (abs dx) 1024) (>= (abs dy) 512))
      (return-from present-raster-line 0))
    (let ((at (raster-block)))
      (when (= (raster-common g at) 0)
        (return-from present-raster-line 0))
      (rp at :lx (+ (* x0 65536) #x8000)) (rp at :ly (+ (* y0 65536) #x8000))
      (rp at :lsx (if (= steps 0) 0 (truncate (* dx 65536) steps)))
      (rp at :lsy (if (= steps 0) 0 (truncate (* dy 65536) steps)))
      (rp at :lr (ash (chan8 a 0) 16)) (rp at :lg (ash (chan8 a 8) 16)) (rp at :lb (ash (chan8 a 16) 16))
      (rp at :lsr (if (= steps 0) 0 (truncate (- (ash (chan8 b 0) 16) (ash (chan8 a 0) 16)) steps)))
      (rp at :lsg (if (= steps 0) 0 (truncate (- (ash (chan8 b 8) 16) (ash (chan8 a 8) 16)) steps)))
      (rp at :lsb (if (= steps 0) 0 (truncate (- (ash (chan8 b 16) 16) (ash (chan8 a 16) 16)) steps)))
      (raster-dispatch (rs-line *raster*) at (+ steps 1) 1)
      1)))

(defun present-raster-draw (g)
  "the draw the state G holds (its immediate vertices, PRIMITIVE TOPOLOGY) -> 1 drawn, 0 skipped"
  (declare (type gfx g))
  (let ((r *raster*) (topology (gfx-ref g primitive topology)) (n (gfx-ref g immediate count)) (done 0))
    (when (= (rs-open r) 0)
      (return-from present-raster-draw 0))
    (cond ((and (= topology (gfx-code topology triangle-list)) (>= n 3))
           (setq done (present-raster-triangle g 0 1 2)))
          ((and (= topology (gfx-code topology triangle-strip)) (>= n 3))
           (setq done (present-raster-triangle g 0 1 2))
           (when (>= n 4)
             (setq done (logior done (present-raster-triangle g 1 2 3)))))
          ((and (= topology (gfx-code topology line-list)) (>= n 2))
           (setq done (present-raster-line g)))
          ((and (= topology (gfx-code topology rectangle-list)) (>= n 2))
           (setq done (present-raster-rectangle g))))
    (if (= done 1)
        (setf (rs-draws r) (+ (rs-draws r) 1))
        (setf (rs-skipped r) (+ (rs-skipped r) 1)))
    done))

;;; ---- memory the GPU wrote otherwise; showing ------------------------------------------------------

(defun present-raster-upload-begin (w h)
  "room for W x H halfwords in the upload buffer -> the offset to PUT16 them at (rows packed)"
  (declare (type u32 w h))
  (let ((p *present*))
    (present-frame p)
    (when (> (+ (pr-upload p) (* 2 w h) 16) (pr-upload-size p))
      (present-flush p)
      (present-frame p))
    (let ((at (logand (+ (pr-upload p) 15) (lognot 15))))
      (setf (pr-upload p) (+ at (* 2 w h)))
      at)))

(defun present-raster-upload (x y w h at)
  "the halfwords put at AT into the memory's rectangle (X, Y, W, H)"
  (declare (type u32 x y w h at))
  (when (= (rs-open *raster*) 1)
    (host-vkp-raster-upload x y w h at))
  nil)

(defun present-raster-show (x y w h wide)
  "show the memory's display area (X, Y, W x H pixels; WIDE 1: 24-bit) as the frame"
  (declare (type u32 x y w h wide))
  (let ((r *raster*) (p *present*))
    (when (= (rs-open r) 1)
      (let ((image (host-vkp-raster-output w h)))
        (if (= image 0)
            (present-frame-end p 0)
            (let ((at (raster-block)))
              (rp at :ox x) (rp at :oy y) (rp at :flags (if (= wide 1) +rf-24bit+ 0))
              (raster-dispatch (rs-show r) at w h)
              (present-frame-end p image))))))
  nil)

(defun present-raster-read (x y w h)
  "the memory's rectangle into the write-back buffer, rows packed, and wait for it -> 0, or -1;
   then (host-vkp-get (* 2 i) 2) is halfword i"
  (declare (type u32 x y w h))
  (if (or (= (rs-open *raster*) 0) (/= (host-vkp-raster-read x y w h 0) 0))
      -1
      (progn
        (present-flush *present*)
        (host-vkp-wait)
        0)))
