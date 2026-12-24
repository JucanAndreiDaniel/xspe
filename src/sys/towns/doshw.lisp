;;;; doshw.lisp - the FM Towns' side of its DOS services (src/os/townsos): their hooks on this IA-32 machine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.towns)

(defun towns-hw-phys-write (pa size v)
  (declare (type u32 pa v) (type u8 size))
  (phys-write pa size v)
  nil)

(defun towns-hw-read (a size)
  (declare (type u64 a) (type u8 size))
  (lin-read a size))

(defun towns-hw-putc (ch)
  (declare (type u8 ch))
  (when (< *console-len* 4096)
    (setf (aref *console-buf* *console-len*) ch)
    (setq *console-len* (+ *console-len* 1)))
  nil)

(defun towns-hw-exit (code)
  (declare (type u32 code))
  (setq *exit-code* code *towns-stop* 2)
  nil)

(defun towns-hw-count-int ()
  (setq *int-calls* (+ *int-calls* 1))
  nil)

(defun towns-hw-frames () *frames*)
(defun towns-hw-frame-hz () +frame-hz+)
(defun towns-hw-screen-width () *fb-w*)
(defun towns-hw-screen-height () *fb-h*)
(defun towns-hw-vram-base () +vram-base+)
(defun towns-hw-sprite-base () +sram-base+)

(defun towns-hw-present ()
  (setq *frames* (+ *frames* 1) *vblanks* (+ *vblanks* 1))
  (towns-present-frame)
  (wrap 32 *vblanks*))

(defun towns-hw-pads () (logior *pad1* (ash *pad2* 8)))
