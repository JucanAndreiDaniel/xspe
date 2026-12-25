;;;; show.lisp - FM Towns 320x240 display picture through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.towns)

(define-picture-show towns-show (towns-size) (x y) (logior (ash (towns-screen-rgb x y) 8) #xFF)
  :nodes core::townsvid-picture-nodes :rows towns-pic-rows)
