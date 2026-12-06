;;;; show.lisp - the Atari 2600 through the presenter: the TIA's frame shown.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded by the binary only (XSPE_MACHINE_MAIN), after the presenter. The frame
;;;; the TIA drew (tia.lisp) becomes a picture of the window's size
;;;; (src/present/picture.lisp), blitted to the window or, offscreen, to the image
;;;; the device layer reads back and, with --dump-frames, writes as a PPM. Each
;;;; pixel is a palette entry (pal.lisp) as #xRRGGBBAA; the window shows the rows
;;;; the frame's own lines put in it, win-height rows (tia.lisp) (README.md, a
;;;; choice: no source gives the lines a television shows). A frame that ends
;;;; early leaves the rows below it as the last frame put them there.

(in-package :sys.a2600)

(defun a2600-show ()
  "show the TIA's frame at the window's size, or black when it is empty"
  (let* ((w +win-w+)
         (h (win-height)))
    (declare (type u32 w h))
    (if (or (= w 0) (= h 0) (/= (present:present-picture w h) 1))
        (present:present-show-black)
        (let ((i 0))
          (declare (type u32 i))
          (dotimes (y h)
            (declare (type u32 y))
            (dotimes (x w)
              (declare (type u32 x))
              ;; #xRRGGBBAA to R G B A bytes (#xAABBGGRR)
              (present:present-picture-put i (bswap 32 (aref *pix* (+ (* y w) x))))
              (setq i (+ i 1))))
          (present:present-show))))
  nil)
