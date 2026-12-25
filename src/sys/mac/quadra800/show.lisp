;;;; show.lisp - the Quadra 800's 640x480 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.mac)

(define-picture-show q8-show (q8-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::dafbvid-screen-nodes :rows dafb-rows)
