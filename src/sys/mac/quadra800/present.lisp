;;;; present.lisp - the Quadra 800's 640x480 picture: hashing and the presenter's hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.mac)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun q8-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  "the screen's pixel at X, Y as #x00RRGGBB"
  (declare (type u32 x y))
  (dafb-rows-pixel x y))

(define-picture-hash q8-frame-hash (q8-size) (x y) (screen-pixel x y))

(declaim (notinline q8-show))
(defun q8-show ()
  "show the screen: nothing without a presenter"
  nil)

(defun q8-frame ()
  "a frame ended: shown, hashed when asked"
  (picture-frame-end *frames* 1 q8-show *hash-every* q8-frame-hash (q8-size))
  nil)
