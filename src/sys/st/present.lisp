;;;; present.lisp - the Atari ST's 640x400 picture: hashing and the presenter's hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.st)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun st-size () (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  "the screen's pixel at X, Y as #x00RRGGBB"
  (declare (type u32 x y))
  (shifter-pic-pixel x y))

(define-picture-hash st-frame-hash (st-size) (x y) (screen-pixel x y))

(declaim (notinline st-show))
(defun st-show ()
  "show the screen: nothing without a presenter"
  nil)

(defun st-frame ()
  "a frame ended: shown, hashed when asked"
  (picture-frame-end *frames* 1 st-show *hash-every* st-frame-hash (st-size))
  nil)
