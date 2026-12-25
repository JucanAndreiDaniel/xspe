;;;; show.lisp - CPS-1 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cps1)

;; the picture of src/isa/cps1ppu/picture.lisp, run by the graphics chip on what each line saw (ppu.lisp)
(define-picture-show cps1-show (cps1-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF)
  :nodes core::cps1ppu-picture-nodes :rows cps-ppu-rows)
