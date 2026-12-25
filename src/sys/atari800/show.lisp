;;;; show.lisp - Atari 800 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.atari800)

;; the picture of src/isa/antic/picture.lisp, run by the graphics chip on what each line saw (antic.lisp)
(define-picture-show a8-show (a8-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF) :nodes core::antic-picture-nodes :rows antic-rows)
