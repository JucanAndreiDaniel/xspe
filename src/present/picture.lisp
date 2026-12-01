;;;; picture.lisp - pictures a machine makes itself: RGBA pixels uploaded and shown as the frame.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A machine whose display circuits read a frame buffer on the CPU (the
;;;; PS1's display area of VRAM, the GS's read circuits, an RSX display
;;;; buffer the CPU drew) shows the result through the presenter like any
;;;; frame: the pixels go into the upload buffer as R G B A bytes, are copied
;;;; into an image of the picture's size and shown (blitted to the window,
;;;; or offscreen to the image the device layer reads back and dumps):
;;;;
;;;;   (when (= (present-picture w h) 1)          ; a frame begun, the image ready
;;;;     (dotimes (i (* w h)) (present-picture-put i rgba))   ; #xAABBGGRR
;;;;     (present-show))
;;;;
;;;; or PRESENT-PICTURE-GUEST for pixels already in guest memory as bytes.

(in-package :present)

(defconstant +present-picture-format+ 37)    ; VK_FORMAT_R8G8B8A8_UNORM

(defun present-picture (width height)
  "begin a frame showing a WIDTH x HEIGHT picture -> 1, or 0 when the presenter is closed, the
   picture is empty or does not fit the upload buffer"
  (declare (type u32 width height))
  (let ((p *present*))
    (when (or (= (pr-open p) 0) (= width 0) (= height 0) (> (* 4 width height) (pr-upload-size p)))
      (return-from present-picture 0))
    (present-end-pass p)
    (when (or (= (pr-pic-image p) 0) (/= (pr-pic-width p) width) (/= (pr-pic-height p) height))
      (unless (= (pr-pic-image p) 0)
        (host-vkp-image-free (pr-pic-image p)))
      (setf (pr-pic-image p) (host-vkp-texture width height 1 1 1 +present-picture-format+ 0)
            (pr-pic-width p) width (pr-pic-height p) height))
    (when (= (pr-pic-image p) 0)
      (return-from present-picture 0))
    (present-frame p)
    (setf (pr-upload p) (* 4 width height))
    1))

(defmacro present-picture-put (i rgba)
  "pixel I of the picture (rows packed): R in the low byte, alpha in the top"
  `(host-vkp-put32 (* 4 ,i) ,rgba))

(defun present-picture-guest (ea)
  "the picture's pixels from guest memory at EA, R G B A bytes, rows packed"
  (declare (type u32 ea))
  (let ((p *present*))
    (host-vkp-put-guest 0 ea (* 4 (pr-pic-width p) (pr-pic-height p)) 0))
  nil)

(defun present-show ()
  "end the frame showing the picture"
  (let ((p *present*))
    (host-vkp-texture-copy (pr-pic-image p) 0 0 (pr-pic-width p) (pr-pic-height p) 1 0)
    (host-vkp-image-use (pr-pic-image p) 1)
    (present-frame-end p (pr-pic-image p)))
  nil)

(defun present-show-black ()
  "end a frame showing nothing (a display turned off)"
  (let ((p *present*))
    (when (= (pr-open p) 1)
      (present-end-pass p)
      (present-frame p)
      (present-frame-end p 0)))
  nil)

(defun present-shot (path)
  "the shown frame (offscreen) as a PPM file at PATH -> 0, or negative"
  (declare (type string path))
  (if (= (pr-open *present*) 1) (host-vkp-dump path) -1))
