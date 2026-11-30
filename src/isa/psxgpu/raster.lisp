;;;; raster.lisp - the reference rasterizer: PS1 polygons, lines, rectangles, fills and copies into VRAM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; What a GP0 drawing command does to VRAM, pixel by pixel, from [PSXSPX]
;;;; "GPU Render Polygon Commands", "... Line Commands", "... Rectangle
;;;; Commands", "GPU Rendering Attributes" and "GPU Memory Transfer
;;;; Commands". The drawing state is the abstract graphics state's (scissor
;;;; 0 is the drawing area, inclusive; the raster2d group the rest). The
;;;; rules:
;;;;
;;;;   - a triangle covers the pixels whose top-left corner is inside it,
;;;;     right and bottom edges excluded; nothing is drawn when its extent
;;;;     reaches 1024 pixels across or 512 down ("Polygons are displayed
;;;;     up to <excluding> their lower-right coordinates"); a quad is the
;;;;     triangles 1 2 3 and 2 3 4;
;;;;   - colours and texture coordinates are interpolated linearly over the
;;;;     triangle's plane in 20.12 fixed point from its first vertex,
;;;;     rounded by +0.5 (the arithmetic of [XPS1EMU]'s gpu_raster.c, so the
;;;;     two compare exactly: tests/isa/psxgpu); the hardware's own
;;;;     interpolator rounds differently in the last bit at places;
;;;;   - texels are fetched nearest, through the texture window
;;;;     ((c AND NOT mask) OR (offset AND mask), 8-pixel steps), from a 4-
;;;;     or 8-bit CLUT page or a 15-bit one; texel 0000h is not drawn;
;;;;     modulation is texel * colour / 128 per channel, saturated;
;;;;   - dithering ("GPUSTAT.9") adds the 4x4 matrix -4 +0 -3 +1 / +2 -2 +3
;;;;     -1 / -3 +1 -4 +0 / +3 -1 +2 -2 to the 8-bit channels of shaded or
;;;;     modulated polygon pixels and shaded line pixels before they become
;;;;     5 bits ("Dither enable ... affects ONLY polygons that do use
;;;;     gouraud shading or modulation"); rectangles are never dithered;
;;;;   - semi-transparency on 5-bit channels: B/2+F/2, B+F, B-F, B+F/4,
;;;;     clamped to 0..31; a textured pixel blends only when its texel has
;;;;     bit 15 set, and keeps that bit;
;;;;   - the mask bits: with mask-check, pixels whose bit 15 is set are not
;;;;     written; with mask-set every pixel written gets bit 15 ("GP0(E6h)");
;;;;   - lines include both end points (a DDA in 16.16 from the pixel
;;;;     centres, [XPS1EMU]'s), and are not drawn past 1023/511 either;
;;;;   - fills ignore the drawing area, offset and mask bits and wrap;
;;;;     copies honour the mask bits and wrap ("Wrapping").

(in-package :isa.psxgpu)

;;; ---- the per-primitive context --------------------------------------------------------------

(defstruct (rctx (:conc-name rc-))
  (textured 0 :type u8) (raw 0 :type u8) (shaded 0 :type u8) (transp 0 :type u8)
  (mode 0 :type u8) (dither 0 :type u8)
  (tpx 0 :type u16) (tpy 0 :type u16) (depth 0 :type u8) (clutx 0 :type u16) (cluty 0 :type u16)
  (twmx 0 :type u8) (twmy 0 :type u8) (twox 0 :type u8) (twoy 0 :type u8)
  (mask-or 0 :type u16) (mask-check 0 :type u8)
  (x1 0 :type s32) (y1 0 :type s32) (x2 0 :type s32) (y2 0 :type s32))

(declaim (type rctx *rc*))
(defvar *rc* (make-rctx))

;; a primitive's vertices: x y (with the offset), colour #xBBGGRR, u v
(declaim (type (simple-array (signed-byte 32) (4)) *vx-x* *vx-y*)
         (type (simple-array (unsigned-byte 32) (4)) *vx-c*)
         (type (simple-array (unsigned-byte 8) (4)) *vx-u* *vx-v*))
(defvar *vx-x* (make-array 4 :element-type '(signed-byte 32) :initial-element 0))
(defvar *vx-y* (make-array 4 :element-type '(signed-byte 32) :initial-element 0))
(defvar *vx-c* (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0))
(defvar *vx-u* (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0))
(defvar *vx-v* (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0))

(defun rctx-init (gpu)
  "the drawing state of GPU's abstract state into *RC*: area, window, mask, dither"
  (declare (type gpu gpu))
  (let ((rc *rc*) (gfx (gpu-gfx gpu)))
    (setf (rc-x1 rc) (gs scissor 0 x) (rc-y1 rc) (gs scissor 0 y)
          (rc-x2 rc) (- (+ (gs scissor 0 x) (gs scissor 0 width)) 1)
          (rc-y2 rc) (- (+ (gs scissor 0 y) (gs scissor 0 height)) 1)
          (rc-twmx rc) (gs raster2d window-mask-x) (rc-twmy rc) (gs raster2d window-mask-y)
          (rc-twox rc) (logand (gs raster2d window-offset-x) (gs raster2d window-mask-x))
          (rc-twoy rc) (logand (gs raster2d window-offset-y) (gs raster2d window-mask-y))
          (rc-mask-or rc) (if (= (gs raster2d mask-set) 1) #x8000 0)
          (rc-mask-check rc) (gs raster2d mask-check)
          (rc-dither rc) (gs raster2d dither)
          (rc-mode rc) (gs raster2d semi-mode)
          (rc-textured rc) 0 (rc-raw rc) 0 (rc-shaded rc) 0 (rc-transp rc) 0)
    nil))

(defun rctx-texpage (texp clut)
  "texture page TEXP (GP0(E1h) bits 0-8) and CLUT attribute CLUT into *RC*"
  (declare (type u32 texp clut))
  (let ((rc *rc*))
    (setf (rc-tpx rc) (ash (logand texp 15) 6)
          (rc-tpy rc) (ash (logand texp #x10) 4)
          (rc-depth rc) (logand (ash texp -7) 3)
          (rc-clutx rc) (ash (logand clut #x3F) 4)
          (rc-cluty rc) (logand (ash clut -6) #x1FF))
    nil))

;;; ---- pixels ------------------------------------------------------------------------------

(defun gpu-dither (x y)
  "the dither matrix at pixel (X, Y): -4..3 ([PSXSPX] \"Dithering\")"
  (declare (type s32 x y))
  (let ((k (if (logbitp 1 y) #x26374051 #x37265140)))
    (- (logand (ash k (- (logior (ash (logand y 1) 4) (ash (logand x 3) 2)))) 15) 4)))

(defmacro sat5 (v)
  "an 8-bit channel value (maybe out of range) as 5 bits, saturated"
  (let ((s (gensym "V")))
    `(let ((,s ,v)) (cond ((<= ,s 0) 0) ((>= ,s 255) 31) (t (ash ,s -3))))))

(defmacro clamp31 (v)
  (let ((s (gensym "V")))
    `(let ((,s ,v)) (cond ((< ,s 0) 0) ((> ,s 31) 31) (t ,s)))))

(defun gpu-blend (b f mode)
  "semi-transparency MODE of front pixel F over back pixel B, on their 5-bit
   channels: 0 B/2+F/2, 1 B+F, 2 B-F, 3 B+F/4; bit 15 of the result 0"
  (declare (type u16 b f) (type u8 mode))
  (let ((br (logand b 31)) (bg (logand (ash b -5) 31)) (bb (logand (ash b -10) 31))
        (fr (logand f 31)) (fg (logand (ash f -5) 31)) (fb (logand (ash f -10) 31)))
    (declare (type s32 br bg bb fr fg fb))
    (case mode
      (0 (setq fr (ash (+ br fr) -1) fg (ash (+ bg fg) -1) fb (ash (+ bb fb) -1)))
      (1 (setq fr (+ br fr) fg (+ bg fg) fb (+ bb fb)))
      (2 (setq fr (- br fr) fg (- bg fg) fb (- bb fb)))
      (t (setq fr (+ br (ash fr -2)) fg (+ bg (ash fg -2)) fb (+ bb (ash fb -2)))))
    (logior (clamp31 fr) (ash (clamp31 fg) 5) (ash (clamp31 fb) 10))))

(defun texel (gpu u v)
  "the texel at (U, V) of *RC*'s page, through the window and the CLUT"
  (declare (type gpu gpu) (type u32 u v))
  (let* ((rc *rc*)
         (uu (logand (logior (logand u (lognot (rc-twmx rc))) (rc-twox rc)) #xFF))
         (vv (logand (logior (logand v (lognot (rc-twmy rc))) (rc-twoy rc)) #xFF))
         (y (+ (rc-tpy rc) vv)))
    (case (rc-depth rc)
      (0 (let ((t4 (vram-ref gpu (+ (rc-tpx rc) (ash uu -2)) y)))
           (vram-ref gpu (+ (rc-clutx rc) (logand (ash t4 (- (ash (logand uu 3) 2))) 15)) (rc-cluty rc))))
      (1 (let ((t8 (vram-ref gpu (+ (rc-tpx rc) (ash uu -1)) y)))
           (vram-ref gpu (+ (rc-clutx rc) (logand (ash t8 (- (ash (logand uu 1) 3))) #xFF)) (rc-cluty rc))))
      (t (vram-ref gpu (+ (rc-tpx rc) uu) y)))))

(defun plot (gpu x y c u v dith)
  "one pixel at (X, Y), inside VRAM and the drawing area: flat or
   interpolated colour C (#xBBGGRR), texture coordinates U V, DITH 1 to dither"
  (declare (type gpu gpu) (type s32 x y) (type u32 c u v) (type u8 dith))
  (let* ((rc *rc*) (i (+ (logand x 1023) (* 1024 (logand y 511))))
         (dst (aref (gpu-vram gpu) i))
         (semi (rc-transp rc)) (bit15 0) (pr 0) (pg 0) (pb 0))
    (declare (type u16 bit15) (type u32 pr pg pb) (type u8 semi))
    (when (and (= (rc-mask-check rc) 1) (logbitp 15 dst))
      (return-from plot nil))
    (if (= (rc-textured rc) 1)
        (let ((tx (texel gpu u v)))
          (when (= tx 0) (return-from plot nil))
          (setq bit15 (logand tx #x8000)
                semi (if (and (= (rc-transp rc) 1) (/= bit15 0)) 1 0))
          (if (= (rc-raw rc) 1)
              (setq pr (logand tx 31) pg (logand (ash tx -5) 31) pb (logand (ash tx -10) 31))
              (let ((d (if (= dith 1) (gpu-dither x y) 0)))
                (setq pr (sat5 (+ (ash (* (logand tx 31) (logand c #xFF)) -4) d))
                      pg (sat5 (+ (ash (* (logand (ash tx -5) 31) (logand (ash c -8) #xFF)) -4) d))
                      pb (sat5 (+ (ash (* (logand (ash tx -10) 31) (logand (ash c -16) #xFF)) -4) d))))))
        (let ((d (if (= dith 1) (gpu-dither x y) 0)))
          (setq pr (sat5 (+ (logand c #xFF) d))
                pg (sat5 (+ (logand (ash c -8) #xFF) d))
                pb (sat5 (+ (logand (ash c -16) #xFF) d)))))
    (let ((f (logior pr (ash pg 5) (ash pb 10))))
      (when (= semi 1)
        (setq f (gpu-blend dst f (rc-mode rc))))
      (setf (aref (gpu-vram gpu) i) (logior f bit15 (rc-mask-or rc)))
      (setf (gpu-pixels gpu) (wrap 64 (+ (gpu-pixels gpu) 1))))
    nil))

;;; ---- triangles -----------------------------------------------------------------------------

(defun gradient (a b c area fa fb fc dir)
  "the 20.12 derivative of an attribute over the plane through vertices A
   B C (indices into *vx-...*) with values FA FB FC: DIR 0 d/dx, 1 d/dy"
  (declare (type u8 a b c dir) (type s64 area) (type s32 fa fb fc))
  (let ((d1 (- fb fa)) (d2 (- fc fa))
        (y1 (- (aref *vx-y* b) (aref *vx-y* a))) (y2 (- (aref *vx-y* c) (aref *vx-y* a)))
        (x1 (- (aref *vx-x* b) (aref *vx-x* a))) (x2 (- (aref *vx-x* c) (aref *vx-x* a))))
    (declare (type s64 d1 d2 y1 y2 x1 x2))
    (sext 32 (wrap 32 (truncate (* (if (= dir 0) (- (* d1 y2) (* d2 y1)) (- (* d2 x1) (* d1 x2))) 4096) area)))))

(defmacro chan (c n) `(logand (ash ,c ,(- n)) #xFF))

(defun raster-triangle (gpu i0 i1 i2 texp clut)
  "the triangle of vertices I0 I1 I2 (*vx-...*, offset added) with *RC*'s
   flags; TEXP and CLUT for a textured one"
  (declare (type gpu gpu) (type u8 i0 i1 i2) (type u32 texp clut))
  (let ((rc *rc*))
    (when (= (rc-textured rc) 1)
      (rctx-texpage texp clut))
    (let ((dither (if (and (= (rc-shaded rc) 0) (or (= (rc-textured rc) 0) (= (rc-raw rc) 1)))
                      0 (rc-dither rc)))
          (flat (aref *vx-c* i0))
          (area (- (* (- (aref *vx-x* i1) (aref *vx-x* i0)) (- (aref *vx-y* i2) (aref *vx-y* i0)))
                   (* (- (aref *vx-x* i2) (aref *vx-x* i0)) (- (aref *vx-y* i1) (aref *vx-y* i0)))))
          (top i0) (mid i1) (bot i2) (tmp 0)
          (r0 0) (r1 0) (r2 0) (g0 0) (g1 0) (g2 0) (b0 0) (b1 0) (b2 0)
          (drdx 0) (drdy 0) (dgdx 0) (dgdy 0) (dbdx 0) (dbdy 0) (dudx 0) (dudy 0) (dvdx 0) (dvdy 0))
      (declare (type u8 dither top mid bot tmp) (type s64 area)
               (type s32 r0 r1 r2 g0 g1 g2 b0 b1 b2 drdx drdy dgdx dgdy dbdx dbdy dudx dudy dvdx dvdy))
      (when (= area 0) (return-from raster-triangle nil))
      ;; sorted by y
      (when (< (aref *vx-y* mid) (aref *vx-y* top)) (setq tmp top top mid mid tmp))
      (when (< (aref *vx-y* bot) (aref *vx-y* top)) (setq tmp top top bot bot tmp))
      (when (< (aref *vx-y* bot) (aref *vx-y* mid)) (setq tmp mid mid bot bot tmp))
      (let ((xmin (min (aref *vx-x* i0) (aref *vx-x* i1) (aref *vx-x* i2)))
            (xmax (max (aref *vx-x* i0) (aref *vx-x* i1) (aref *vx-x* i2))))
        (when (or (>= (- xmax xmin) 1024) (>= (- (aref *vx-y* bot) (aref *vx-y* top)) 512))
          (return-from raster-triangle nil)))
      (if (= (rc-shaded rc) 1)
          (let ((c0 (aref *vx-c* i0)) (c1 (aref *vx-c* i1)) (c2 (aref *vx-c* i2)))
            (setq r0 (chan c0 0) r1 (chan c1 0) r2 (chan c2 0)
                  g0 (chan c0 8) g1 (chan c1 8) g2 (chan c2 8)
                  b0 (chan c0 16) b1 (chan c1 16) b2 (chan c2 16))
            (setq drdx (gradient i0 i1 i2 area r0 r1 r2 0) drdy (gradient i0 i1 i2 area r0 r1 r2 1)
                  dgdx (gradient i0 i1 i2 area g0 g1 g2 0) dgdy (gradient i0 i1 i2 area g0 g1 g2 1)
                  dbdx (gradient i0 i1 i2 area b0 b1 b2 0) dbdy (gradient i0 i1 i2 area b0 b1 b2 1)))
          (setq r0 (chan flat 0) g0 (chan flat 8) b0 (chan flat 16)))
      (when (= (rc-textured rc) 1)
        (let ((u0 (aref *vx-u* i0)) (u1 (aref *vx-u* i1)) (u2 (aref *vx-u* i2))
              (v0 (aref *vx-v* i0)) (v1 (aref *vx-v* i1)) (v2 (aref *vx-v* i2)))
          (setq dudx (gradient i0 i1 i2 area u0 u1 u2 0) dudy (gradient i0 i1 i2 area u0 u1 u2 1)
                dvdx (gradient i0 i1 i2 area v0 v1 v2 0) dvdy (gradient i0 i1 i2 area v0 v1 v2 1))))
      (when (= (aref *vx-y* bot) (aref *vx-y* top)) (return-from raster-triangle nil))
      (setf (gpu-draws gpu) (wrap 64 (+ (gpu-draws gpu) 1)))
      (let* ((tx (aref *vx-x* top)) (ty (aref *vx-y* top)) (mx (aref *vx-x* mid)) (my (aref *vx-y* mid))
             (bx (aref *vx-x* bot)) (by (aref *vx-y* bot))
             (long-dx (truncate (* (- bx tx) 65536) (- by ty)))
             (lx (* tx 65536))
             (long-left (> (- (* (- mx tx) (- by ty)) (* (- bx tx) (- my ty))) 0))
             (x0 (aref *vx-x* i0)) (y0 (aref *vx-y* i0))
             (tu (aref *vx-u* i0)) (tv (aref *vx-v* i0)))
        (declare (type s32 tx ty mx my bx by long-dx lx x0 y0))
        (dotimes (half 2)
          (let* ((sa (if (= half 0) top mid)) (sb (if (= half 0) mid bot))
                 (ya (aref *vx-y* sa)) (yb (aref *vx-y* sb)))
            (declare (type s32 ya yb))
            (unless (= ya yb)
              (let ((short-dx (truncate (* (- (aref *vx-x* sb) (aref *vx-x* sa)) 65536) (- yb ya)))
                    (sx (* (aref *vx-x* sa) 65536))
                    (y ya))
                (declare (type s32 short-dx sx y))
                (loop while (< y yb) do
                  (when (and (>= y (rc-y1 rc)) (<= y (rc-y2 rc)))
                    (let* ((xl (if long-left lx sx)) (xr (if long-left sx lx))
                           (x (ash (+ xl #xFFFF) -16)) (xe (ash (+ xr #xFFFF) -16)))
                      (declare (type s32 xl xr x xe))
                      (when (< x (rc-x1 rc)) (setq x (rc-x1 rc)))
                      (when (> xe (+ (rc-x2 rc) 1)) (setq xe (+ (rc-x2 rc) 1)))
                      (when (< x xe)
                        (let* ((dx (- x x0)) (dy (- y y0))
                               (cr (sext 32 (wrap 32 (+ (ash r0 12) (* drdx dx) (* drdy dy) 2048))))
                               (cg (sext 32 (wrap 32 (+ (ash g0 12) (* dgdx dx) (* dgdy dy) 2048))))
                               (cb (sext 32 (wrap 32 (+ (ash b0 12) (* dbdx dx) (* dbdy dy) 2048))))
                               (cu (sext 32 (wrap 32 (+ (ash tu 12) (* dudx dx) (* dudy dy) 2048))))
                               (cv (sext 32 (wrap 32 (+ (ash tv 12) (* dvdx dx) (* dvdy dy) 2048)))))
                          (declare (type s64 dx dy) (type s32 cr cg cb cu cv))
                          (loop while (< x xe) do
                            (let ((c flat))
                              (declare (type u32 c))
                              (when (= (rc-shaded rc) 1)
                                (let ((ir (max 0 (min 255 (ash cr -12))))
                                      (ig (max 0 (min 255 (ash cg -12))))
                                      (ib (max 0 (min 255 (ash cb -12)))))
                                  (setq c (logior ir (ash ig 8) (ash ib 16))))
                                (setq cr (sext 32 (wrap 32 (+ cr drdx))) cg (sext 32 (wrap 32 (+ cg dgdx)))
                                      cb (sext 32 (wrap 32 (+ cb dbdx)))))
                              (plot gpu x y c (wrap 32 (ash cu -12)) (wrap 32 (ash cv -12)) dither)
                              (setq cu (sext 32 (wrap 32 (+ cu dudx))) cv (sext 32 (wrap 32 (+ cv dvdx)))
                                    x (+ x 1))))))))
                  (setq y (+ y 1)
                        lx (sext 32 (wrap 32 (+ lx long-dx)))
                        sx (sext 32 (wrap 32 (+ sx short-dx)))))))))))
    nil))

;;; ---- rectangles ----------------------------------------------------------------------------

(defun sext11 (v)
  (declare (type s32 v))
  (sext 11 (wrap 11 v)))

(defun raster-rect (gpu x y w h u v c clut texp)
  "a rectangle at (X, Y) (offset not yet added) of W x H pixels, colour C,
   textured from (U, V) with CLUT through texture page TEXP (GPUSTAT's) when
   *RC* says so; never dithered"
  (declare (type gpu gpu) (type s32 x y) (type u32 w h u v c clut texp))
  (let* ((rc *rc*) (gfx (gpu-gfx gpu))
         (x0 (sext11 (+ x (gs raster2d offset-x)))) (y0 (sext11 (+ y (gs raster2d offset-y))))
         (cx0 (max x0 (rc-x1 rc))) (cy0 (max y0 (rc-y1 rc)))
         (cx1 (min (- (+ x0 w) 1) (rc-x2 rc))) (cy1 (min (- (+ y0 h) 1) (rc-y2 rc))))
    (declare (type s32 x0 y0 cx0 cy0 cx1 cy1))
    (when (= (rc-textured rc) 1)
      (rctx-texpage texp clut))
    (when (or (> cx0 cx1) (> cy0 cy1)) (return-from raster-rect nil))
    (setf (gpu-draws gpu) (wrap 64 (+ (gpu-draws gpu) 1)))
    (let ((yy cy0))
      (declare (type s32 yy))
      (loop while (<= yy cy1) do
        (let ((xx cx0))
          (declare (type s32 xx))
          (loop while (<= xx cx1) do
            (plot gpu xx yy c (wrap 32 (+ u (- xx x0))) (wrap 32 (+ v (- yy y0))) 0)
            (setq xx (+ xx 1))))
        (setq yy (+ yy 1))))
    nil))

;;; ---- lines ---------------------------------------------------------------------------------

(defun raster-line (gpu i0 i1)
  "the line from vertex I0 to I1 (*vx-...*, offset added), both ends drawn,
   with *RC*'s shading and semi-transparency"
  (declare (type gpu gpu) (type u8 i0 i1))
  (let* ((rc *rc*)
         (x0 (aref *vx-x* i0)) (y0 (aref *vx-y* i0)) (x1 (aref *vx-x* i1)) (y1 (aref *vx-y* i1))
         (dx (- x1 x0)) (dy (- y1 y0))
         (steps (max (abs dx) (abs dy)))
         (dither (if (= (rc-shaded rc) 1) (rc-dither rc) 0))
         (a (aref *vx-c* i0)) (b (if (= (rc-shaded rc) 1) (aref *vx-c* i1) a)))
    (declare (type s32 x0 y0 x1 y1 dx dy steps))
    (when (or (>= (abs dx) 1024) (>= (abs dy) 512)) (return-from raster-line nil))
    (setf (gpu-draws gpu) (wrap 64 (+ (gpu-draws gpu) 1)))
    (let* ((x (+ (* x0 65536) #x8000)) (y (+ (* y0 65536) #x8000))
           (sx (if (= steps 0) 0 (truncate (* dx 65536) steps)))
           (sy (if (= steps 0) 0 (truncate (* dy 65536) steps)))
           (cr (ash (chan a 0) 16)) (cg (ash (chan a 8) 16)) (cb (ash (chan a 16) 16))
           (sr (if (= steps 0) 0 (truncate (- (ash (chan b 0) 16) cr) steps)))
           (sg (if (= steps 0) 0 (truncate (- (ash (chan b 8) 16) cg) steps)))
           (sb (if (= steps 0) 0 (truncate (- (ash (chan b 16) 16) cb) steps)))
           (i 0))
      (declare (type s32 x y sx sy cr cg cb sr sg sb i))
      (loop while (<= i steps) do
        (let ((px (ash x -16)) (py (ash y -16)))
          (when (and (>= px (rc-x1 rc)) (<= px (rc-x2 rc)) (>= py (rc-y1 rc)) (<= py (rc-y2 rc)))
            (plot gpu px py (logior (ash cr -16) (ash (ash cg -16) 8) (ash (ash cb -16) 16)) 0 0 dither)))
        (setq x (+ x sx) y (+ y sy) cr (+ cr sr) cg (+ cg sg) cb (+ cb sb) i (+ i 1))))
    nil))

;;; ---- fills and copies ----------------------------------------------------------------------

(defun raster-fill (gpu x y w h c)
  "GP0(02h): the rectangle (X AND 3F0h, Y AND 1FFh) of ((W AND 3FFh) + 0Fh)
   AND NOT 0Fh by H AND 1FFh pixels in colour C (#xBBGGRR, 5 bits a
   channel kept, bit 15 0), wrapping; no drawing area, offset or mask"
  (declare (type gpu gpu) (type u32 x y w h c))
  (let ((x0 (logand x #x3F0)) (y0 (logand y #x1FF))
        (ww (logand (+ (logand w #x3FF) 15) #xFFF0)) (hh (logand h #x1FF))
        (p (logior (ash (chan c 0) -3) (ash (ash (chan c 8) -3) 5) (ash (ash (chan c 16) -3) 10))))
    (dotimes (j hh)
      (dotimes (i ww)
        (vram-set gpu (+ x0 i) (+ y0 j) p)))
    (setf (gpu-pixels gpu) (wrap 64 (+ (gpu-pixels gpu) (* ww hh))))
    nil))

(defun raster-copy (gpu sx sy dx dy w h)
  "GP0(80h): VRAM to VRAM, sizes 0 meaning the maximum, wrapping; the mask
   bits apply (\"Masking for COPY Commands parameters\")"
  (declare (type gpu gpu) (type u32 sx sy dx dy w h))
  (let* ((gfx (gpu-gfx gpu))
         (ww (+ (logand (- w 1) #x3FF) 1)) (hh (+ (logand (- h 1) #x1FF) 1))
         (mask-or (if (= (gs raster2d mask-set) 1) #x8000 0)) (check (gs raster2d mask-check)))
    (dotimes (j hh)
      (dotimes (i ww)
        (let ((p (vram-ref gpu (+ sx i) (+ sy j))))
          (unless (and (= check 1) (logbitp 15 (vram-ref gpu (+ dx i) (+ dy j))))
            (vram-set gpu (+ dx i) (+ dy j) (logior p mask-or))))))
    nil))
