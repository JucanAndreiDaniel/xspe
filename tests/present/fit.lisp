;;;; fit.lisp - a picture's place in the shown image for the console's mode (src/present/frame.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; PRESENT-FIT-RECT: the largest rectangle of the mode's aspect in the shown
;;;; image, centred, as x | y << 16 | w << 32 | h << 48; 0 (all of it) for no
;;;; aspect. PRESENT-VIDEO-MODE keeps the aspect and tells the device layer the
;;;; mode's size; PRESENT-PLACE gives the place to it only when it changes.

(in-package :present)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun place (r) (list (ldb (byte 16 0) r) (ldb (byte 16 16) r) (ldb (byte 16 32) r) (ldb (byte 16 48) r)))

(defun fit-main ()
  (check "4:3 in 1920x1080: pillars of 240" (place (present-fit-rect 1920 1080 4 3)) '(240 0 1440 1080))
  (check "16:9 in 1280x1024: bars of 152" (place (present-fit-rect 1280 1024 16 9)) '(0 152 1280 720))
  (check "16:9 in 1920x1080: all of it" (place (present-fit-rect 1920 1080 16 9)) '(0 0 1920 1080))
  (check "4:3 in 640x448: 597 wide, rounded" (place (present-fit-rect 640 448 4 3)) '(21 0 597 448))
  (check "a2600 NTSC 160:133 in 1280x720" (place (present-fit-rect 1280 720 160 133)) '(207 0 866 720))
  (check "a2600 PAL in 1280x720" (place (present-fit-rect 1280 720 (* 20 1475000) (* 33 709379))) '(186 0 907 720))
  (check "gba 240:160 in 1920x1080" (place (present-fit-rect 1920 1080 240 160)) '(150 0 1620 1080))
  (check "nds 256:384 in 1920x1080" (place (present-fit-rect 1920 1080 256 384)) '(600 0 720 1080))
  (check "ctr 400:480 in 1920x1080" (place (present-fit-rect 1920 1080 400 480)) '(510 0 900 1080))
  (check "psp 480:272 in 1920x1080" (place (present-fit-rect 1920 1080 480 272)) '(7 0 1906 1080))
  (check "no aspect, or no image: 0" (list (present-fit-rect 1920 1080 0 0) (present-fit-rect 0 0 4 3)) '(0 0))
  ;; the device layer told the mode, then the place once, at the next frame's end
  (let ((p *present*))
    (setq *present-trace* t)
    (present-reset p)
    (setf (pr-open p) 1)
    (setq *ref-surface-size* (+ 1920 (* 65536 1080)))
    (present-video-mode 640 480 4 3)
    (present-place p)
    (present-place p)
    (setq *present-trace* nil)
    (check "the mode's aspect kept" (list (pr-aspect-w p) (pr-aspect-h p)) '(4 3))
    (setf (pr-open p) 0))
  nil)

(fit-main)
