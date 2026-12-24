;;;; mtlstategpu.lisp - live Apple GPU test: clears of depth or stencil alone, a stencil pass, a bias that ends.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

;;; Three pictures of 64x64 in one frame, each with targets of its own, read back after it:
;;; - a depth target cleared to 0.25, then the depth alone of its left half cleared to 0.75; and a depth target with no
;;;   colour beside it, cleared to 0.5;
;;; - a target of depth and stencil, both cleared, then the stencil alone of its left half cleared to 5, then a red
;;;   square over all of it where the stencil is 5: the left half is red, the right half stays black;
;;; - a square on the left half with a depth bias, then one on the right half without one, both at depth 0.5. One step
;;;   of a D32F's bias at 0.5 is 2^-24, so 2^20 steps put the left at 0.5625, and the right is 0.5 as it was drawn.

(in-package :present)

(declaim (type core:gfx *mtl-state-gfx*))
(defvar *mtl-state-gfx* (make-gfx))

(defun state-vertex (at x y r)
  "a vertex (X, Y, 0.5) of colour (R, 0, 0, 1) at AT of the upload buffer"
  (declare (type u32 at) (type single-float x y r))
  (host-mtlp-put32 at (f32-bits x)) (host-mtlp-put32 (+ at 4) (f32-bits y))
  (host-mtlp-put32 (+ at 8) (f32-bits 0.5)) (host-mtlp-put32 (+ at 12) (f32-bits 1.0))
  (host-mtlp-put32 (+ at 16) (f32-bits r)) (host-mtlp-put32 (+ at 20) 0)
  (host-mtlp-put32 (+ at 24) 0) (host-mtlp-put32 (+ at 28) (f32-bits 1.0))
  nil)

(defun state-square (p g x0 x1)
  "draw the square of X0 to X1, the target's whole height, in red with G's state"
  (declare (type present p) (type gfx g) (type single-float x0 x1))
  (present-frame p)
  (let ((at (present-align p)))
    (declare (type u32 at))
    (state-vertex at x0 -1.0 1.0) (state-vertex (+ at 32) x1 -1.0 1.0) (state-vertex (+ at 64) x1 1.0 1.0)
    (state-vertex (+ at 96) x0 -1.0 1.0) (state-vertex (+ at 128) x1 1.0 1.0) (state-vertex (+ at 160) x0 1.0 1.0)
    (setf (pr-upload p) (+ at 192)
          (gfx-ref g vertex-buffer 0 buffer) (+ (pr-upload-buffer p) at))
    (present-draw p g 6 1 0 0 0 0 0 0 0 0))
  nil)

(defun state-clear (p g aspects width depth stencil)
  "clear ASPECTS (1 colour, 2 depth, 4 stencil) of the left WIDTH columns of G's targets"
  (declare (type present p) (type gfx g) (type u32 aspects width stencil) (type single-float depth))
  (setf (gfx-ref g clear aspects) aspects (gfx-ref g clear attachment) 0
        (gfx-ref g clear write-mask) #xF (gfx-ref g clear stencil-mask) #xFF
        (gfx-ref g clear a) 1.0 (gfx-ref g clear depth) depth (gfx-ref g clear stencil) stencil
        (gfx-ref g clear width) width (gfx-ref g clear height) 64)
  (present-clear p g)
  nil)

(defun state-setup (g)
  "G for a 64x64 pass whose vertices are STATE-VERTEX's"
  (declare (type gfx g))
  (setf (gfx-ref g pass width) 64 (gfx-ref g pass height) 64
        (gfx-ref g color-target 0 format) (mtl-value MTLPixelFormatRGBA8Unorm)
        (gfx-ref g blend 0 write-enable) 1 (gfx-ref g blend 0 write-mask) #xF
        (gfx-ref g viewport count) 1 (gfx-ref g viewport 0 width) 64.0 (gfx-ref g viewport 0 height) 64.0
        (gfx-ref g viewport 0 max-depth) 1.0
        (gfx-ref g scissor count) 1 (gfx-ref g scissor 0 width) 64 (gfx-ref g scissor 0 height) 64
        (gfx-ref g primitive topology) (gfx-code topology triangle-list)
        (gfx-ref g raster cull-mode) (gfx-code cull-mode none)
        (gfx-ref g raster polygon-mode-front) (gfx-code polygon-mode fill)
        (gfx-ref g raster depth-clip) 1
        (gfx-ref g vertex-binding count) 1 (gfx-ref g vertex-binding 0 stride) 32
        (gfx-ref g vertex-binding 0 input-rate) (gfx-code input-rate vertex) (gfx-ref g vertex-binding 0 divisor) 1)
  (dotimes (i 2)
    (setf (gfx-ref g vertex-attribute i enable) 1 (gfx-ref g vertex-attribute i binding) 0
          (gfx-ref g vertex-attribute i format) (texfmt-code core::test-vtx-f32x4-le)
          (gfx-ref g vertex-attribute i offset) (* i 16)))
  nil)

(defun state-target (g colours color depth format)
  "G's targets: COLOURS colour targets (0 or 1) at COLOR, and the depth target of FORMAT at DEPTH"
  (declare (type gfx g) (type u32 colours color depth format))
  (setf (gfx-ref g color-target count) colours (gfx-ref g attachment 0 address) (if (= colours 0) 0 color)
        (gfx-ref g depth-attachment address) depth (gfx-ref g depth-target format) format)
  nil)

(defun state-say (p what address format left right)
  "read the 64x64 target at ADDRESS back, and print its texels (8,32) and (56,32) -> 0 when they are LEFT and RIGHT"
  (declare (type present p) (type string what) (type u32 address format left right))
  (let ((image (present-target p address 64 64 format)) (at 0) (l 0) (r 0))
    (declare (type u32 image at l r))
    (host-write-string what)
    (when (/= (host-mtlp-read-image image 64 64 at 4) 0)
      (host-write-string " FAIL: not read") (host-newline)
      (return-from state-say 1))
    (host-mtlp-wait)
    (setq l (host-mtlp-get (+ at (* 4 (+ (* 32 64) 8))) 4) r (host-mtlp-get (+ at (* 4 (+ (* 32 64) 56))) 4))
    (host-write-string " left=#x") (host-write-hex l 8)
    (host-write-string " right=#x") (host-write-hex r 8)
    (unless (and (= l left) (= r right)) (host-write-string " FAIL: not as drawn"))
    (host-newline)
    (if (and (= l left) (= r right)) 0 1)))

(define-entry main "main" ()
  (when (< (the s32 (present-open 64 64 2)) 0)
    (host-write-string "FAIL: present-open") (host-newline)
    (return-from main 1))
  (let* ((p *present*) (g *mtl-state-gfx*) (bad 0) (rgba (mtl-value MTLPixelFormatRGBA8Unorm))
         (r32u (mtl-value MTLPixelFormatR32Uint))
         (d32 (mtl-value MTLPixelFormatDepth32Float)) (d32s8 (mtl-value MTLPixelFormatDepth32Float_Stencil8)))
    (declare (type u32 bad))
    (state-setup g)
    ;; the depth alone, of a part and of a whole target
    (state-target g 1 #x20000000 #x20100000 d32)
    (state-clear p g 3 64 0.25 0)
    (state-clear p g 2 32 0.75 0)
    (state-target g 0 0 #x20200000 d32)
    (state-clear p g 2 64 0.5 0)
    ;; the stencil alone, then a draw that it cuts
    (state-target g 1 #x20300000 #x20400000 d32s8)
    (state-clear p g 7 64 1.0 0)
    (state-clear p g 4 32 1.0 5)
    (present-end-pass p) ; the draw's pass loads the stencil that this one stored
    (setf (gfx-ref g stencil test) 1)
    (dotimes (i 2)
      (setf (gfx-ref g stencil-face i compare) (gfx-code compare-op equal)
            (gfx-ref g stencil-face i fail-op) (gfx-code stencil-op keep)
            (gfx-ref g stencil-face i depth-fail-op) (gfx-code stencil-op keep)
            (gfx-ref g stencil-face i pass-op) (gfx-code stencil-op keep)
            (gfx-ref g stencil-face i compare-mask) #xFF (gfx-ref g stencil-face i reference) 5))
    (state-square p g -1.0 1.0)
    (setf (gfx-ref g stencil test) 0)
    ;; a depth bias, then none
    (state-target g 1 #x20500000 #x20600000 d32)
    (state-clear p g 3 64 1.0 0)
    (setf (gfx-ref g depth test) 1 (gfx-ref g depth write) 1 (gfx-ref g depth compare) (gfx-code compare-op always)
          (gfx-ref g depth-bias enable) 1 (gfx-ref g depth-bias constant) 1048576.0)
    (state-square p g -1.0 0.0)
    (setf (gfx-ref g depth-bias enable) 0)
    (state-square p g 0.0 1.0)
    ;; depth cleared alone mid-pass on an integer colour target pass (uses typed clear FS)
    (state-target g 1 #x20700000 #x20800000 d32)
    (setf (gfx-ref g color-target 0 format) r32u
          (gfx-ref g clear r) (bits-f32 7))
    (state-clear p g 3 64 0.25 0)
    (state-clear p g 2 32 0.75 0)
    (setf (gfx-ref g color-target 0 format) rgba
          (gfx-ref g clear r) 0.0)
    (present-flush p)
    (setq bad (+ (state-say p "depth cleared alone, the left half:" #x20100000 d32 #x3F400000 #x3E800000)
                 (state-say p "depth cleared alone, no colour target:" #x20200000 d32 #x3F000000 #x3F000000)
                 (state-say p "red where the stencil was cleared to 5:" #x20300000 rgba #xFF0000FF #xFF000000)
                 (state-say p "depth with a bias, then without:" #x20600000 d32 #x3F100000 #x3F000000)
                 (state-say p "depth cleared alone on integer colour pass:" #x20800000 d32 #x3F400000 #x3E800000)))
    (host-write-string "draws=") (host-write-udec (pr-draws p))
    (host-write-string " skipped=") (host-write-udec (pr-skipped p)) (host-newline)
    (present-close)
    (if (= bad 0) 0 1)))
