;;;; present.lisp - the Neo Geo's 320x224 picture: hashing and the presenter's hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.neogeo)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun neogeo-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  "the screen's pixel at X, Y as #x00RRGGBB"
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (lspc-pixel x y)
      0))

(define-picture-hash neogeo-frame-hash (neogeo-size) (x y) (screen-pixel x y))

(declaim (notinline neogeo-show))
(defun neogeo-show ()
  "show the screen: nothing without a presenter"
  nil)

(defun neogeo-frame ()
  "a frame ended: shown, hashed when asked"
  (picture-frame-end *frames* 1 neogeo-show *hash-every* neogeo-frame-hash (neogeo-size))
  nil)
