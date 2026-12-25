;;;; present.lisp - the 3DO's 320x240 picture: hashing and the presenter's hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.threedo)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun td-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  "the screen's pixel at X, Y as #x00RRGGBB"
  (declare (type u32 x y))
  (vdl-rows-pixel x y))

(define-picture-hash td-frame-hash (td-size) (x y) (screen-pixel x y))

(declaim (notinline td-show))
(defun td-show ()
  "show the screen: nothing without a presenter"
  nil)

(defun td-frame ()
  "a frame ended: shown, hashed when asked"
  (picture-frame-end *frames* 1 td-show *hash-every* td-frame-hash (td-size))
  nil)
