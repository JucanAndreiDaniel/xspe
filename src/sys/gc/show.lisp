;;;; show.lisp - the GameCube through the presenter: the VI's picture shown.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded by the binary only (XSPE_MACHINE_MAIN), after the presenter. The
;;;; picture the VI scans out (present.lisp), or the display copy GX keeps on
;;;; the GPU whose lines it is, becomes a picture of its size
;;;; (src/present/picture.lisp), blitted to the window or, offscreen, to the
;;;; image the device layer reads back and, with --dump-frames, writes as a
;;;; PPM. A VI that shows nothing shows black.

(in-package :sys.gc)

;; src/lib/picture.lisp: the presenter's picture from the pixels, or black
;; (gpuvk.lisp overrides GC-SHOW to show a kept GX display copy when one matches;
;; gpugen.lisp calls GC-SHOW-MEMORY directly)
(define-picture-show gc-show-memory (xfb-picture-size) (x y) (xfb-pixel x y))

(defun run:machine-open ()
  ;; the Wii's SYSCONF sets IPL.AR = 1 (16:9 widescreen, src/sys/wii/ios_fs.lisp); the GameCube is 4:3
  (if (= +gc-wii+ 1)
      (present:present-video-mode 854 480 16 9)
      (present:present-video-mode 640 480 4 3))
  0)
