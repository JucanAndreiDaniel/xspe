;;;; present.lisp - Toaplan 1 320x240 picture hashing and presenter hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.toaplan1)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun tp1-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  (declare (type u32 x y))
  (tp1-pixel x y))

(define-picture-hash tp1-frame-hash (tp1-size) (x y) (screen-pixel x y))

(declaim (notinline tp1-show))
(defun tp1-show () nil)

(defun tp1-frame ()
  (tp1-video-render)
  (picture-frame-end *frames* 1 tp1-show *hash-every* tp1-frame-hash (tp1-size))
  nil)

(defun tp1-line-event ()
  (z80-catch-up)
  (tp1-audio-advance +line-clocks+)
  (setq *vline* (+ *vline* 1))
  (when (= *vline* 240)
    (setf (m68k-irq *cpu*) 4))
  (when (>= *vline* +lines-per-frame+)
    (setq *vline* 0
          *frames* (wrap 64 (+ *frames* 1))
          *frame-done* 1)
    (tp1-frame))
  (sched-in +ev-line+ +line-clocks+)
  nil)
