;;;; show.lisp - the Neo Geo's screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.neogeo)

;; the picture of src/isa/lspc2/picture.lisp, run by the graphics chip on what each line saw (lspc.lisp)
(define-picture-show neogeo-show (neogeo-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::lspc2-picture-nodes :rows lspc-rows)
