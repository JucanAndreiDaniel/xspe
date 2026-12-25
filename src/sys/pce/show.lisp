;;;; show.lisp - PC Engine 256x240 picture through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.pce)

;; the picture of src/isa/huc6270/picture.lisp, run by the graphics chip on what each line saw (vdc.lisp)
(define-picture-show pce-show (pce-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::huc6270-picture-nodes :rows vdc-rows)
