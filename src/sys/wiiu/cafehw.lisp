;;;; cafehw.lisp - the Wii U's side of Cafe OS (src/os/cafe): its hooks on Espresso and Latte.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.wiiu)

(defun cafe-hw-read8 (ea)
  (declare (type u32 ea))
  (wiiu-read8 (translate-ea ea 0)))

(defun cafe-hw-read32 (ea)
  (declare (type u32 ea))
  (wiiu-read32 (translate-ea ea 0)))

(defun cafe-hw-write32 (ea v)
  (declare (type u32 ea v))
  (wiiu-write32 (translate-ea ea 0) v)
  nil)

(defun cafe-hw-backing (addr)
  (declare (type u32 addr))
  (ram-backing-addr addr))

(defun cafe-hw-exit (code)
  (declare (type u32 code))
  (setq *exit-code* code *wiiu-stop* 2)
  nil)

(defun cafe-hw-fb (disp)
  (declare (type u32 disp))
  (if (= disp 0) *tv-fb-addr* *drc-fb-addr*))

(defun cafe-hw-fb-width (disp)
  (declare (type u32 disp))
  (if (= disp 0) *tv-fb-w* *drc-fb-w*))

(defun cafe-hw-fb-height (disp)
  (declare (type u32 disp))
  (if (= disp 0) *tv-fb-h* *drc-fb-h*))

(defun cafe-hw-fb-stride (disp)
  (declare (type u32 disp))
  (if (= disp 0) *tv-fb-stride* *drc-fb-stride*))

(defun cafe-hw-set-fb (disp addr)
  (declare (type u32 disp addr))
  (if (= disp 0) (setq *tv-fb-addr* addr) (setq *drc-fb-addr* addr))
  nil)

(defun cafe-hw-set-screen-buffer (disp addr)
  (declare (type u32 disp addr))
  (if (= disp 0)
      (setq *tv-fb-addr* addr *tv-fb-fmt* +tv-fmt-rgba8888+)
      (setq *drc-fb-addr* addr))
  nil)

(defun cafe-hw-set-tv-size (w h)
  (declare (type u32 w h))
  (setq *tv-fb-w* w *tv-fb-h* h *tv-fb-stride* w)
  nil)

(defun cafe-hw-set-tv-format (fmt)
  (declare (type u32 fmt))
  (setq *tv-fb-fmt* (if (= fmt 1) +tv-fmt-rgb565+ +tv-fmt-rgba8888+))
  nil)

(defun cafe-hw-set-enable (disp on)
  (declare (type u32 disp on))
  (if (= disp 0) (setq *tv-enabled* on) (setq *drc-enabled* on))
  nil)

(defun cafe-hw-flip ()
  (setq *gx2-swap-count* (+ *gx2-swap-count* 1)
        *gx2-flip-count* (+ *gx2-flip-count* 1)
        *frames* (+ *frames* 1)
        *frame-done* 1)
  (latte-raise-vsync)
  (wiiu-frame)
  nil)

(defun cafe-hw-vsync ()
  (latte-raise-vsync)
  nil)

(defun cafe-hw-swap-count () (wrap 32 *gx2-swap-count*))
(defun cafe-hw-flip-count () (wrap 32 *gx2-flip-count*))
(defun cafe-hw-vbl-count () *vbl-count*)
(defun cafe-hw-pad-hold () *vpad-hold*)
