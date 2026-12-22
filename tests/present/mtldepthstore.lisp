;;;; mtldepthstore.lisp - live Apple GPU test: a pass's depth and stencil outlive the pass (mtl-emit-begin-rendering).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

;;; A scene may end its render pass and begin it again (a texture prepared, a surface read back): the second pass
;;; loads what the first left, so the first must store its depth. A D32F target is cleared to 0.25 with a colour
;;; target, the pass ended, and the depth image copied out: 0.25's bits, #x3E800000, at each texel.

(in-package :present)

(declaim (type core:gfx *mtl-depth-gfx*))
(defvar *mtl-depth-gfx* (make-gfx))

(define-entry main "main" ()
  (when (< (the s32 (present-open 64 64 2)) 0)
    (host-write-string "FAIL: present-open") (host-newline)
    (return-from main 1))
  (let* ((p *present*) (g *mtl-depth-gfx*) (color (mtl-value MTLPixelFormatRGBA8Unorm))
         (dfmt (mtl-value MTLPixelFormatDepth32Float)) (bad 0))
    (declare (type u32 bad))
    (setf (gfx-ref g color-target count) 1
          (gfx-ref g pass width) 64 (gfx-ref g pass height) 64
          (gfx-ref g attachment 0 address) #x20000000 (gfx-ref g color-target 0 format) color
          (gfx-ref g depth-attachment address) #x20100000 (gfx-ref g depth-target format) dfmt
          (gfx-ref g clear aspects) 3 (gfx-ref g clear attachment) 0
          (gfx-ref g clear write-mask) #xF (gfx-ref g clear stencil-mask) #xFF
          (gfx-ref g clear a) 1.0 (gfx-ref g clear depth) 0.25
          (gfx-ref g clear width) 64 (gfx-ref g clear height) 64)
    (present-clear p g)
    (present-end-pass p)
    (let* ((image (present-target p #x20100000 64 64 dfmt)) (at (present-align p)))
      (declare (type u32 image at))
      (when (/= (host-mtlp-read-image image 64 64 at 4) 0)
        (host-write-string "FAIL: the depth image is not read") (host-newline)
        (return-from main 1))
      (host-mtlp-wait)
      (dotimes (i 4096)
        (unless (= (host-mtlp-get (+ at (* i 4)) 4) #x3E800000) (setq bad (+ bad 1))))
      (host-write-string "depth=#x") (host-write-hex (host-mtlp-get at 4) 8)
      (host-write-string " texels not 0.25: ") (host-write-udec bad) (host-newline))
    (present-close)
    (unless (= bad 0)
      (host-write-string "FAIL: the pass did not store its depth") (host-newline)
      (return-from main 1)))
  0)
