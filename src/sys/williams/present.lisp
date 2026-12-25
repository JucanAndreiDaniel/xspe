;;;; present.lisp - Williams 6809 304x256 picture: hashing and presenter hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.williams)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun wms-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  (declare (type u32 x y))
  (wms-pixel x y))

(define-picture-hash wms-frame-hash (wms-size) (x y) (screen-pixel x y))

(declaim (notinline wms-show))
(defun wms-show () nil)

(defun wms-frame ()
  (wms-latch-picture)
  (picture-frame-end *frames* 1 wms-show *hash-every* wms-frame-hash (wms-size))
  nil)
