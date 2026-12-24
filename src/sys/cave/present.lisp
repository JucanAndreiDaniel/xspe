;;;; present.lisp - CAVE 320x240 picture hashing and presenter hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cave)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun cave-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  (declare (type u32 x y))
  (cave-pixel x y))

(define-picture-hash cave-frame-hash (cave-size) (x y) (screen-pixel x y))

(declaim (notinline cave-show))
(defun cave-show () nil)

(defun cave-frame ()
  (cave-video-render)
  (picture-frame-end *frames* 1 cave-show *hash-every* cave-frame-hash (cave-size))
  nil)

(defun cave-line-event ()
  (cave-audio-advance +line-clocks+)
  (setq *vline* (+ *vline* 1))
  (when (= *vline* 240)
    (setf (m68k-irq *cpu*) 1))
  (when (>= *vline* +lines-per-frame+)
    (setq *vline* 0
          *frames* (wrap 64 (+ *frames* 1))
          *frame-done* 1)
    (cave-frame))
  (sched-in +ev-line+ +line-clocks+)
  nil)
