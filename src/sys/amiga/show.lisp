;;;; show.lisp - Amiga 500 320x256 picture through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.amiga)

;; the picture of src/isa/denise/picture.lisp, run by the graphics chip on what each line saw (custom.lisp)
(define-picture-show amiga-show (amiga-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF) :nodes core::denise-picture-nodes :rows denise-rows)
