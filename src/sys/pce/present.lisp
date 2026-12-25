;;;; present.lisp - PC Engine 256x240 picture hashing and presenter hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.pce)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun pce-size ()
  (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (vdc-pixel x y)
      0))

(define-picture-hash pce-frame-hash (pce-size) (x y) (screen-pixel x y))

(declaim (notinline pce-show))
(defun pce-show () nil)

(defun pce-frame ()
  (picture-frame-end *frames* 1 pce-show *hash-every* pce-frame-hash (pce-size))
  nil)
