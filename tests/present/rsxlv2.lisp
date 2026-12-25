;;;; rsxlv2.lisp - XSPE_GPU=rsx on XSPE_PLATFORM=lv2 omits the 18 MiB software reference and falls back cleanly.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :present)

(defvar *g* (make-gfx))
(defparameter *bad* 0)

(defun check-lv2 (name ok)
  (unless ok
    (incf *bad*)
    (format t "FAIL ~A~%" name)))

(defun run-test ()
  (check-lv2 "no-ref-vram" (not (boundp 'present::*rsxr-ref-vram*)))
  (check-lv2 "no-ref-io"   (not (boundp 'present::*rsxr-ref-io*)))
  (check-lv2 "no-ref-exec" (not (fboundp 'present::rsxr-ref-exec)))
  (let ((c (present-sw-gpu-clear *g*)))
    (check-lv2 "clear-falls-back" (= c 0))
    (check-lv2 "not-inited-after-clear" (= *rsxr-inited* 0))
    (check-lv2 "not-hw-after-clear" (= *rsxr-hw* 0))
    (check-lv2 "refused-off-counted" (>= (aref *rsxr-refuse-n* +rsxr-r-off+) 1)))
  (let ((d (present-sw-gpu-draw *g*)))
    (check-lv2 "draw-falls-back" (= d 0))
    (check-lv2 "not-inited-after-draw" (= *rsxr-inited* 0))
    (check-lv2 "refused-off-incremented" (>= (aref *rsxr-refuse-n* +rsxr-r-off+) 2)))
  (check-lv2 "raster-open-refuses" (= (present-raster-open 1024 512) -1))
  (check-lv2 "raster-open-too-big" (= (present-raster-open 2048 512) -2))
  (check-lv2 "raster-draw-closed" (= (present-raster-draw *g*) 0))
  (check-lv2 "raster-show-closed" (= (present-raster-show 0 0 320 240 0) 1))
  (if (= *bad* 0)
      (format t "PASS~%")
      (format t "FAIL ~D~%" *bad*)))

(run-test)
