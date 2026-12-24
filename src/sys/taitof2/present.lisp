;;;; present.lisp - Taito F2 320x224 picture hashing and presenter hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.taitof2)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun tf2-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  (declare (type u32 x y))
  (tf2-pixel x y))

(define-picture-hash tf2-frame-hash (tf2-size) (x y) (screen-pixel x y))

(declaim (notinline tf2-show))
(defun tf2-show () nil)

(defun tf2-frame ()
  (tf2-video-render)
  (picture-frame-end *frames* 1 tf2-show *hash-every* tf2-frame-hash (tf2-size))
  nil)

(defun tf2-line-event ()
  (z80-catch-up)
  (tf2-audio-advance +line-clocks+)
  (setq *vline* (+ *vline* 1))
  (when (= *vline* 224)
    (setf (m68k-irq *cpu*) 4))
  (when (>= *vline* +lines-per-frame+)
    (setq *vline* 0
          *frames* (wrap 64 (+ *frames* 1))
          *frame-done* 1)
    (tf2-frame))
  (sched-in +ev-line+ +line-clocks+)
  nil)
