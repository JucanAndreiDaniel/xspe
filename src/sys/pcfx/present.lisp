;;;; present.lisp - NEC PC-FX 256x240 picture hashing and presenter hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.pcfx)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun pcfx-size ()
  (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (vce-pixel x y)
      0))

(define-picture-hash pcfx-frame-hash (pcfx-size) (x y) (screen-pixel x y))

(declaim (notinline pcfx-show))
(defun pcfx-show () nil)

(defun pcfx-frame ()
  (picture-frame-end *frames* 1 pcfx-show *hash-every* pcfx-frame-hash (pcfx-size))
  nil)
