;;;; gpupresent.lisp - the D3D12 frame hooks on the shared presenter (a build whose GPU host has a Vulkan-style one)
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;

(in-package :os.xbox)

;;; ---- the D3D12 frame path's hooks (src/os/xbox/hle/xd3gfx.lisp, docs/xbox-gfx.md) ----------------------
;;; The HLE calls these; the presenter is the run layer's (src/run/machine.lisp opens it for every machine). With
;;; no presenter open they do nothing, so a --no-gpu run counts the clears and flips and shows nothing.

(defun xd3g-hook-clear (g)
  "the clear of the abstract state G recorded in the presenter's frame"
  (declare (type core:gfx g))
  (let ((p present:*present*))
    (when (and p (/= (present:pr-open p) 0))
      (present:present-clear p g)))
  nil)

(declaim (type u32 *xd3g-told-w* *xd3g-told-h*))
(defparameter *xd3g-told-w* 0)
(defparameter *xd3g-told-h* 0)

(defun xd3g-hook-show (gva width height format)
  "the picture of the render target at GVA shown; GVA 0 shows black. The result is 1 when a picture was shown, else 0"
  (declare (type u64 gva) (type u32 width height format))
  (let ((p present:*present*))
    (cond ((or (null p) (= (present:pr-open p) 0)) 0)
          ((= gva 0) (present:present-show-black) 0)
          (t (when (and (> width 0) (> height 0) (or (/= width *xd3g-told-w*) (/= height *xd3g-told-h*)))
               (setq *xd3g-told-w* width *xd3g-told-h* height)
               (present:present-video-mode width height width height))
             (let ((img (present:present-target p gva width height format)))
               (declare (type u32 img))
               (if (/= img 0)
                   (progn (present:present-frame-end p img) 1)
                   (progn (present:present-show-black) 0)))))))
