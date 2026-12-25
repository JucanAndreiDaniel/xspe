;;;; show.lisp - Varvara through the presenter: the Screen's picture shown.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded by the binary only (XSPE_MACHINE_MAIN), after the presenter. The
;;;; picture of the two layers (screen.lisp) becomes a picture of the
;;;; screen's size (src/lib/picture.lisp), each pixel its palette's colour.

(in-package :sys.varvara)

(declaim (type u32 *vv-told-size*))
(defparameter *vv-told-size* 0)

(defun vv-video-mode ()
  "tell the presenter the screen's square-pixel size when it changes"
  (let* ((s (vv-size)) (w (ldb (byte 16 0) s)) (h (ldb (byte 16 16) s)))
    (declare (type u32 s w h))
    (when (and (> w 0) (> h 0) (/= s *vv-told-size*))
      (setq *vv-told-size* s)
      (present:present-video-mode w h w h)))
  nil)

(define-picture-show vv-show-pixels (vv-size) (x y) (vv-pixel x y))

(defun vv-show ()
  (vv-video-mode)
  (vv-show-pixels)
  nil)
