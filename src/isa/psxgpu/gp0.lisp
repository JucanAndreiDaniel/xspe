;;;; gp0.lisp - the GP0 commands: drawing, VRAM transfers, the drawing environment; the GP0 port.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "GPU Render Polygon Commands", "GPU Render Line Commands",
;;;; "GPU Render Rectangle Commands", "GPU Rendering Attributes", "GPU
;;;; Memory Transfer Commands", "GPU Other Commands". The environment
;;;; commands (E1h-E6h) are effects on the abstract graphics state; the
;;;; drawing commands rasterize at once into VRAM (raster.lisp), the
;;;; reference a presenter keeps to.

(in-package :isa.psxgpu)

;;; ---- the drawing environment -----------------------------------------------------------

(defun gpu-set-semi (gpu mode)
  "semi-transparency MODE (GP0(E1h) bits 5-6) as the raster2d mode and as
   blend 0: 0 B/2+F/2 (constant 0.5 both), 1 B+F, 2 B-F, 3 B+F/4 (constant 0.25)"
  (declare (type gpu gpu) (type u8 mode))
  (let ((gfx (gpu-gfx gpu)))
    (setf (gs raster2d semi-mode) mode)
    (setf (gs blend 0 src-color)
          (case mode (0 (gfx-code blend-factor constant-color)) (3 (gfx-code blend-factor constant-color))
                (t (gfx-code blend-factor one)))
          (gs blend 0 dst-color)
          (if (= mode 0) (gfx-code blend-factor one-minus-constant-color) (gfx-code blend-factor one))
          (gs blend 0 color-op)
          (if (= mode 2) (gfx-code blend-op reverse-subtract) (gfx-code blend-op add)))
    (setf (gs blend-constant r) (if (= mode 3) 0.25 0.5)
          (gs blend-constant g) (if (= mode 3) 0.25 0.5)
          (gs blend-constant b) (if (= mode 3) 0.25 0.5))
    nil))

(defun gpu-set-texpage (gpu v)
  "GP0(E1h) bits 0-8 (and a textured polygon's page): GPUSTAT 0-8, the page and the blend"
  (declare (type gpu gpu) (type u32 v))
  (let ((gfx (gpu-gfx gpu)))
    (setf (gpu-stat gpu) (logior (logand (gpu-stat gpu) #xFFFFFE00) (logand v #x1FF)))
    (setf (gs raster2d page-x) (ash (logand v 15) 6)
          (gs raster2d page-y) (ash (logand v #x10) 4)
          (gs raster2d depth) (logand (ash v -7) 3))
    (gpu-set-semi gpu (logand (ash v -5) 3))
    nil))

(defun gpu-set-area (gpu x1 y1 x2 y2)
  "the drawing area, inclusive, as scissor 0"
  (declare (type gpu gpu) (type u32 x1 y1 x2 y2))
  (let ((gfx (gpu-gfx gpu)))
    (setf (gs scissor count) 1
          (gs scissor 0 x) x1 (gs scissor 0 y) y1
          (gs scissor 0 width) (if (>= x2 x1) (+ (- x2 x1) 1) 0)
          (gs scissor 0 height) (if (>= y2 y1) (+ (- y2 y1) 1) 0))
    nil))

(defgp0 draw-mode "11100001 .......... flip:2 tbx2:1 dfe:1 dtd:1 tpf:2 abr:2 tby:1 tbx:4" ()
  (:doc "GP0(E1h) Draw Mode setting (aka \"TPage\"): page, semi-transparency, depth, dither, drawing to the display area, texture disable")
  (gpu-set-texpage cpu insn)
  (setf (gpu-stat cpu) (logior (logand (gpu-stat cpu) #xFFFF79FF) (ash dtd 9) (ash dfe 10) (ash tbx2 15)))
  (setf (gs raster2d dither) dtd (gs raster2d draw-to-display) dfe (gs raster2d texture-disable) tbx2))

(defgp0 texture-window "11100010 .... oy:5 ox:5 my:5 mx:5" ()
  (:doc "GP0(E2h) Texture Window setting: mask and offset in 8-pixel steps")
  (setf (gs raster2d window-mask-x) (wrap 8 (* mx 8)) (gs raster2d window-mask-y) (wrap 8 (* my 8))
        (gs raster2d window-offset-x) (wrap 8 (* ox 8)) (gs raster2d window-offset-y) (wrap 8 (* oy 8))))

(defgp0 area-top-left "11100011 ..... y:9 x:10" ()
  (:doc "GP0(E3h) Set Drawing Area top left (X1,Y1)")
  (setf (gpu-ax1 cpu) x (gpu-ay1 cpu) y)
  (gpu-set-area cpu x y (gpu-ax2 cpu) (gpu-ay2 cpu)))

(defgp0 area-bottom-right "11100100 ..... y:9 x:10" ()
  (:doc "GP0(E4h) Set Drawing Area bottom right (X2,Y2)")
  (setf (gpu-ax2 cpu) x (gpu-ay2 cpu) y)
  (gpu-set-area cpu (gpu-ax1 cpu) (gpu-ay1 cpu) x y))

(defgp0 offset "11100101 .. y:11 x:11" ()
  (:doc "GP0(E5h) Set Drawing Offset (X,Y), signed 11 bits")
  (setf (gs raster2d offset-x) (sext 11 x) (gs raster2d offset-y) (sext 11 y)))

(defgp0 mask-bit "11100110 ...................... pbc:1 pbw:1" ()
  (:doc "GP0(E6h) Mask Bit Setting: set mask while drawing, check mask before drawing (GPUSTAT 11, 12)")
  (setf (gpu-stat cpu) (logior (logand (gpu-stat cpu) #xFFFFE7FF) (ash pbw 11) (ash pbc 12)))
  (setf (gs raster2d mask-set) pbw (gs raster2d mask-check) pbc))

;;; ---- misc -------------------------------------------------------------------------------

(defgp0 clear-cache "00000001 ........................" ()
  (:doc "GP0(01h) Clear Cache (the texture cache: nothing to do here)")
  nil)

(defgp0 fill "00000010 color:24" (:words 3)
  (:doc "GP0(02h) Quick Rectangle Fill")
  (raster-fill cpu (ldb (byte 16 0) (word 1)) (ldb (byte 16 16) (word 1))
               (ldb (byte 16 0) (word 2)) (ldb (byte 16 16) (word 2)) color))

(defgp0 irq "00011111 ........................" ()
  (:doc "GP0(1Fh) Interrupt Request (IRQ1): GPUSTAT.24, until GP1(02h)")
  (setf (gpu-irq cpu) 1))

;;; ---- polygons ---------------------------------------------------------------------------

(defmacro vertex-xy (i w)
  "vertex I from word W: x bits 0-10 and y bits 16-26, signed, plus the offset"
  `(setf (aref *vx-x* ,i) (+ (sext 11 (ldb (byte 11 0) ,w)) (gs raster2d offset-x))
         (aref *vx-y* ,i) (+ (sext 11 (ldb (byte 11 16) ,w)) (gs raster2d offset-y))))

(defgp0 polygon "001 iip:1 vtx:1 tme:1 abe:1 tge:1 color:24"
    (:words (+ 1 (* (if (= vtx 1) 4 3) (+ 1 tme)) (* iip (if (= vtx 1) 3 2))))
  (:doc "GP0(20h-3Fh) Render Polygon: 3 or 4 vertices, flat or Gouraud, textured (raw or modulated), semi-transparent")
  (let* ((n (if (= vtx 1) 4 3))
         (stride (+ 1 iip tme))
         (texp (if (= tme 1) (ldb (byte 16 16) (word (+ 2 stride))) 0))
         (clut (if (= tme 1) (ldb (byte 16 16) (word 2)) 0)))
    (dotimes (i n)
      (let ((base (* i stride)))
        (setf (aref *vx-c* i) (if (and (= iip 1) (> i 0)) (logand (word base) #xFFFFFF) color))
        (vertex-xy i (word (+ base 1)))
        (when (= tme 1)
          (setf (aref *vx-u* i) (ldb (byte 8 0) (word (+ base 2)))
                (aref *vx-v* i) (ldb (byte 8 8) (word (+ base 2)))))))
    ;; "the Texpage attribute ... Same as GP0(E1h).Bit0-8" ([PSXSPX] "TPage Attribute")
    (when (= tme 1)
      (gpu-set-texpage cpu texp))
    (rctx-init cpu)
    (setf (rc-textured *rc*) tme (rc-raw *rc*) tge (rc-shaded *rc*) iip (rc-transp *rc*) abe)
    (when (and (= tme 1) (= tge 1) (= iip 0))
      (dotimes (i n) (setf (aref *vx-c* i) #x808080)))
    (setf (gs primitive topology) (gfx-code topology triangle-list))
    (raster-triangle cpu 0 1 2 texp clut)
    (when (= n 4)
      (raster-triangle cpu 1 2 3 texp clut))))

;;; ---- lines ------------------------------------------------------------------------------

(defgp0 line "010 iip:1 pll:1 . abe:1 . color:24"
    (:words (if (= pll 1) 2 (+ 3 iip)))
  (:doc "GP0(40h-5Fh) Render Line: a line, or the first segment's start of a polyline (gp0.lisp GP0-WRITE streams the rest)")
  (rctx-init cpu)
  (setf (rc-shaded *rc*) iip (rc-transp *rc*) abe)
  (setf (gs primitive topology) (if (= pll 1) (gfx-code topology line-strip) (gfx-code topology line-list)))
  (if (= pll 1)
      ;; the first vertex; the polyline's next words arrive in mode 1
      (setf (gpu-line-cmd cpu) insn (gpu-line-xy cpu) (word 1) (gpu-line-color cpu) color
            (gpu-line-have-color cpu) 0 (gpu-mode cpu) 1)
      (progn
        (setf (aref *vx-c* 0) color (aref *vx-c* 1) (if (= iip 1) (logand (word 2) #xFFFFFF) color))
        (vertex-xy 0 (word 1))
        (vertex-xy 1 (word (+ 2 iip)))
        (raster-line cpu 0 1))))

(defun gpu-polyline-word (cpu w)
  "word W of a polyline after its first vertex: a colour (Gouraud), a
   vertex (a segment from the last one), or the terminator 5xxx5xxxh, which
   [PSXSPX] says comes \"on the first word of the vertex (i.e. the color word
   if it's a gouraud shaded)\""
  (declare (type gpu cpu) (type u32 w))
  (let* ((gfx (gpu-gfx cpu)) (cmd (gpu-line-cmd cpu)) (iip (bit-at cmd 28)))
    (cond ((and (= (gpu-line-have-color cpu) 0) (= (logand w #xF000F000) #x50005000))
           (setf (gpu-mode cpu) 0))
          ((and (= iip 1) (= (gpu-line-have-color cpu) 0))
           (setf (gpu-line-color-next cpu) (logand w #xFFFFFF) (gpu-line-have-color cpu) 1))
          (t
           (rctx-init cpu)
           (setf (rc-shaded *rc*) iip (rc-transp *rc*) (bit-at cmd 25))
           (setf (aref *vx-c* 0) (gpu-line-color cpu)
                 (aref *vx-c* 1) (if (= iip 1) (gpu-line-color-next cpu) (gpu-line-color cpu)))
           (vertex-xy 0 (gpu-line-xy cpu))
           (vertex-xy 1 w)
           (raster-line cpu 0 1)
           (setf (gpu-line-xy cpu) w (gpu-line-have-color cpu) 0)
           (when (= iip 1)
             (setf (gpu-line-color cpu) (gpu-line-color-next cpu)))))
    nil))

;;; ---- rectangles -------------------------------------------------------------------------

(defgp0 rectangle "011 siz:2 tme:1 abe:1 tge:1 color:24"
    (:words (+ 2 tme (if (= siz 0) 1 0)))
  (:doc "GP0(60h-7Fh) Render Rectangle: variable size or 1x1, 8x8, 16x16; textured through GPUSTAT's page")
  (let* ((xy (word 1))
         (uvc (if (= tme 1) (word 2) 0))
         (wh (if (= siz 0) (word (+ 2 tme)) 0))
         (w (case siz (0 (ldb (byte 10 0) wh)) (1 1) (2 8) (t 16)))
         (h (case siz (0 (ldb (byte 9 16) wh)) (1 1) (2 8) (t 16))))
    (rctx-init cpu)
    (setf (rc-textured *rc*) tme (rc-raw *rc*) tge (rc-transp *rc*) abe)
    (setf (gs primitive topology) (gfx-code topology quad-list))
    (raster-rect cpu (sext 11 (ldb (byte 11 0) xy)) (sext 11 (ldb (byte 11 16) xy)) w h
                 (ldb (byte 8 0) uvc) (ldb (byte 8 8) uvc)
                 (if (and (= tme 1) (= tge 1)) #x808080 color)
                 (ldb (byte 16 16) uvc) (logand (gpu-stat cpu) #x1FF))))

;;; ---- VRAM transfers ---------------------------------------------------------------------

(defgp0 copy "100 ........ ........ ........ ....." (:words 4)
  (:doc "GP0(80h) Copy Rectangle (VRAM to VRAM)")
  (raster-copy cpu (ldb (byte 10 0) (word 1)) (ldb (byte 9 16) (word 1))
               (ldb (byte 10 0) (word 2)) (ldb (byte 9 16) (word 2))
               (ldb (byte 16 0) (word 3)) (ldb (byte 16 16) (word 3))))

(defgp0 upload "101 ........ ........ ........ ....." (:words 3)
  (:doc "GP0(A0h) Copy Rectangle (CPU to VRAM): the data words follow (mode 2)")
  (let ((w (+ (logand (- (ldb (byte 16 0) (word 2)) 1) #x3FF) 1))
        (h (+ (logand (- (ldb (byte 16 16) (word 2)) 1) #x1FF) 1)))
    (setf (gpu-xfer-x cpu) (ldb (byte 10 0) (word 1)) (gpu-xfer-y cpu) (ldb (byte 9 16) (word 1))
          (gpu-xfer-w cpu) w (gpu-xfer-h cpu) h (gpu-xfer-i cpu) 0 (gpu-xfer-n cpu) (* w h)
          (gpu-mode cpu) 2)))

(defgp0 download "110 ........ ........ ........ ....." (:words 3)
  (:doc "GP0(C0h) Copy Rectangle (VRAM to CPU): GPUREAD returns it (GPUSTAT.27)")
  (let ((w (+ (logand (- (ldb (byte 16 0) (word 2)) 1) #x3FF) 1))
        (h (+ (logand (- (ldb (byte 16 16) (word 2)) 1) #x1FF) 1)))
    (setf (gpu-rd-x cpu) (ldb (byte 10 0) (word 1)) (gpu-rd-y cpu) (ldb (byte 9 16) (word 1))
          (gpu-rd-w cpu) w (gpu-rd-h cpu) h (gpu-rd-i cpu) 0 (gpu-rd-n cpu) (* w h))))

(define-executor gp0-execute gp0 :illegal gp0-nop)
(define-gp0-words)
(define-gp0-names)

;;; ---- the port ---------------------------------------------------------------------------

(defun gpu-upload-pixel (gpu p)
  "the next pixel of a CPU-to-VRAM transfer; the mask bits apply"
  (declare (type gpu gpu) (type u16 p))
  (let* ((gfx (gpu-gfx gpu)) (i (gpu-xfer-i gpu)) (w (gpu-xfer-w gpu))
         (x (+ (gpu-xfer-x gpu) (mod i w))) (y (+ (gpu-xfer-y gpu) (floor i w))))
    (unless (and (= (gs raster2d mask-check) 1) (logbitp 15 (vram-ref gpu x y)))
      (vram-set gpu x y (logior p (if (= (gs raster2d mask-set) 1) #x8000 0))))
    (setf (gpu-xfer-i gpu) (+ i 1))
    nil))

(declaim (type u8 *gp0-trace*))
(defparameter *gp0-trace* 0)            ; 1: every command is printed (debugging)

(defun gp0-write (gpu w)
  "a word written to GP0 (1F801810h, or DMA channel 2)"
  (declare (type gpu gpu) (type u32 w))
  (case (gpu-mode gpu)
    (2 (gpu-upload-pixel gpu (ldb (byte 16 0) w))
       (when (< (gpu-xfer-i gpu) (gpu-xfer-n gpu))
         (gpu-upload-pixel gpu (ldb (byte 16 16) w)))
       (when (>= (gpu-xfer-i gpu) (gpu-xfer-n gpu))
         (setf (gpu-mode gpu) 0)))
    (1 (gpu-polyline-word gpu w))
    (t (let ((n (gpu-count gpu)))
         (when (= n 0)
           (setf (gpu-need gpu) (gp0-words w)))
         (setf (aref (gpu-fifo gpu) n) w (gpu-count gpu) (+ n 1))
         (when (>= (+ n 1) (gpu-need gpu))
           (setf (gpu-count gpu) 0)
           (when (= *gp0-trace* 1)
             (host-write-string "gp0:")
             (dotimes (i (+ n 1)) (host-write-string " ") (host-write-hex (aref (gpu-fifo gpu) i) 8))
             (host-newline))
           (gp0-execute gpu (aref (gpu-fifo gpu) 0))))))
  nil)

(defun gpu-read (gpu)
  "GPUREAD (1F801810h): two pixels of a VRAM-to-CPU transfer while one is
   on, else the latch (GP1(10h)'s answer, the last data read)"
  (declare (type gpu gpu))
  (when (< (gpu-rd-i gpu) (gpu-rd-n gpu))
    (let ((v 0))
      (declare (type u32 v))
      (dotimes (k 2)
        (let* ((i (gpu-rd-i gpu)) (w (gpu-rd-w gpu))
               (p (vram-ref gpu (+ (gpu-rd-x gpu) (mod i w)) (+ (gpu-rd-y gpu) (floor i w)))))
          (setq v (logior v (ash p (* 16 k))))
          (setf (gpu-rd-i gpu) (+ i 1))))
      (setf (gpu-latch gpu) v)))
  (gpu-latch gpu))
