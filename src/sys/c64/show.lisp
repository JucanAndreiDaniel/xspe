;;;; show.lisp - the C64's 384x272 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.c64)

(define-picture-show c64-show (c64-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::vic2-picture-nodes :rows vic-pic-rows)
