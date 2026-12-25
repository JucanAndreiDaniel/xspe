;;;; gpupres.lisp - the Direct3D 12 frame hooks on the shared presenter (a GPU host with a Vulkan-style presenter).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The bridge (src/os/win32/d3d) calls these, as the Xbox's does (src/sys/xsx/gpupresent.lisp); the presenter is
;;;; the run layer's (src/run/machine.lisp opens it for every machine). With no presenter open they do nothing, so a
;;;; --no-gpu run counts the clears and presents and shows nothing.

(in-package :os.win32)

(defun w3d-hook-clear (g)
  "the clear of the abstract state G recorded in the presenter's frame"
  (declare (type core:gfx g))
  (let ((p present:*present*))
    (when (and p (/= (present:pr-open p) 0))
      (present:present-clear p g)))
  nil)

(declaim (type u32 *w3d-told-w* *w3d-told-h*))
(defparameter *w3d-told-w* 0)
(defparameter *w3d-told-h* 0)

(defun w3d-hook-show (gva width height format)
  "the picture of the render target at GVA shown; GVA 0 shows black -> 1 when a picture was shown, else 0"
  (declare (type u64 gva) (type u32 width height format))
  (let ((p present:*present*))
    (cond ((or (null p) (= (present:pr-open p) 0)) 0)
          ((= gva 0) (present:present-show-black) 0)
          (t (when (and (> width 0) (> height 0) (or (/= width *w3d-told-w*) (/= height *w3d-told-h*)))
               (setq *w3d-told-w* width *w3d-told-h* height)
               (present:present-video-mode width height width height))
             (let ((img (present:present-target p gva width height format)))
               (declare (type u32 img))
               (if (/= img 0)
                   (progn (present:present-frame-end p img) 1)
                   (progn (present:present-show-black) 0)))))))
