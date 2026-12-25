;;;; show.lisp - Williams 6809 screen through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.williams)

(define-picture-show wms-show (wms-size) (x y) (logior (ash (screen-pixel x y) 8) #xFF) :nodes core::wmsvid-screen-nodes :rows wms-pic-rows)
