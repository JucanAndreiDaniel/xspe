;;;; show.lisp - Toaplan 1 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.toaplan1)

;; the picture of src/isa/tp1vid/picture.lisp, run by the graphics chip on what each line saw (video.lisp)
(define-picture-show tp1-show (tp1-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::tp1vid-picture-nodes :rows tp1-vid-rows)
