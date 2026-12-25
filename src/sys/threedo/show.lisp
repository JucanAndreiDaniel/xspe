;;;; show.lisp - the 3DO's 320x240 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.threedo)

(define-picture-show td-show (td-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::vdlvid-screen-nodes :rows vdl-rows)
