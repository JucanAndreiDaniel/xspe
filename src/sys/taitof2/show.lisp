;;;; show.lisp - Taito F2 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.taitof2)

;; the picture of src/isa/tf2vid/picture.lisp, run by the graphics chip on what each line saw (video.lisp)
(define-picture-show tf2-show (tf2-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::tf2vid-picture-nodes :rows tf2-vid-rows)
