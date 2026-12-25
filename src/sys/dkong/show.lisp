;;;; show.lisp - TKG4 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.dkong)

(define-picture-show dk-show (dk-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF) :nodes core::dkvid-picture-nodes :rows dk-pic-rows)
