;;;; show.lisp - Odyssey 2 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.odyssey2)

;; the picture of src/isa/i8244/picture.lisp, run by the graphics chip on what each line saw (vdc.lisp)
(define-picture-show o2-show (o2-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF) :nodes core::i8244-picture-nodes :rows o2-pic-rows)
