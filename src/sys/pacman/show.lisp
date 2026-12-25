;;;; show.lisp - Namco Z80 arcade board screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.pacman)

(define-picture-show pac-show (pac-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF) :nodes core::pacvid-picture-nodes :rows pac-pic-rows)
