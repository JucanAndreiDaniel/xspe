;;;; present.lisp - the C64's 384x272 picture: hashing and the presenter's hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.c64)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun c64-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  "the screen's pixel at X, Y as #x00RRGGBB"
  (declare (type u32 x y))
  (vic-pic-pixel x y))

(define-picture-hash c64-frame-hash (c64-size) (x y) (screen-pixel x y))

(declaim (notinline c64-show))
(defun c64-show ()
  "show the screen: nothing without a presenter"
  nil)

(defun c64-frame ()
  "a frame ended: shown, hashed when asked"
  (picture-frame-end *frames* 1 c64-show *hash-every* c64-frame-hash (c64-size))
  nil)
