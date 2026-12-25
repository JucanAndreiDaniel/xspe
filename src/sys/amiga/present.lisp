;;;; present.lisp - Amiga 500 320x256 PAL picture hashing and presenter hook.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.amiga)

(declaim (type u64 *hash-every*))
(defparameter *hash-every* 0)

(defun amiga-size ()
  (+ +screen-w+ (ash +screen-h+ 16)))

(defun screen-pixel (x y)
  (declare (type u32 x y))
  (denise-pixel x y))

(define-picture-hash amiga-frame-hash (amiga-size) (x y) (screen-pixel x y))

(declaim (notinline amiga-show))
(defun amiga-show () nil)

(defun amiga-frame ()
  (picture-frame-end *frames* 1 amiga-show *hash-every* amiga-frame-hash (amiga-size))
  nil)
