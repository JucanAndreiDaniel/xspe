;;;; krnlhw.lisp - the Xbox 360's side of its kernel (src/os/x360krnl): its hooks on Xenon and the display.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.x360)

(defun x360-hw-exit (code)
  (declare (type u32 code))
  (setq *exit-code* code
        *x360-stop* 2)
  nil)

(defun x360-hw-delay ()
  (setq *now* (+ *now* 1000))
  nil)

(defun x360-hw-clock-usec () (x360-clock-usec))
(defun x360-hw-tb-hz () +tb-hz+)
(defun x360-hw-phys-size () +phys-size+)
(defun x360-hw-mode-width () *fb-w*)
(defun x360-hw-mode-height () *fb-h*)
(defun x360-hw-mode-format () *fb-fmt*)

(defun x360-hw-set-mode (w h stride fmt)
  (declare (type u32 w h stride fmt))
  (when (and (> w 0) (<= w 1920) (> h 0) (<= h 1080))
    (setq *fb-w* w
          *fb-h* h
          *fb-stride* (if (> stride 0) stride w)
          *fb-fmt* (if (<= fmt 1) fmt +fb-fmt-xrgb8888+)))
  nil)

(defun x360-hw-swap (fb)
  (declare (type u32 fb))
  (when (/= fb 0)
    (setq *fb-addr* fb
          *fb-enabled* 1))
  (setq *vd-swap-count* (+ *vd-swap-count* 1)
        *frames* (+ *frames* 1)
        *frame-done* 1)
  (x360-frame)
  nil)

(defun x360-hw-pad () *pad-buttons*)
