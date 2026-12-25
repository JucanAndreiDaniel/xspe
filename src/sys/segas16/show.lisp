;;;; show.lisp - Sega System 16B screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.segas16)

;; the picture of src/isa/s16bvid/picture.lisp, run by the graphics chip on what each line saw (video.lisp)
(define-picture-show s16-show (s16-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::s16bvid-picture-nodes :rows s16-vid-rows)
