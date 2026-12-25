;;;; show.lisp - Arcadia 2001 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.arcadia)

;; the picture of src/isa/s2637/picture.lisp, run by the graphics chip on what each line saw (uvi.lisp)
(define-picture-show arc-show (arc-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF) :nodes core::s2637-picture-nodes :rows uvi-rows)
