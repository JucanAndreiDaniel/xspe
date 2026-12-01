;;;; show.lisp - the PS2's picture through the presenter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded by the binary only (XSPE_MACHINE_MAIN), after the presenter: the
;;;; picture present.lisp made in staging memory, R G B A bytes, becomes a
;;;; picture of its size (src/present/picture.lisp), blitted to the window
;;;; or, offscreen, to the image the device layer reads back and, with
;;;; --dump-frames, writes as a PPM.

(in-package :sys.ps2)

(defun ps2-show ()
  "show the last picture"
  (when (= (present:present-picture *pic-w* *pic-h*) 1)
    (present:present-picture-guest *pic-buf*)
    (present:present-show))
  nil)
