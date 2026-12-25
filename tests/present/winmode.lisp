;;;; winmode.lisp - PRESENT-VIDEO-MODE driving the shared window sizing rule (src/present/winmode.lisp, src/lib/window.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :present)

(defun wm-check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun wm-size (sz)
  (list (ldb (byte 16 0) sz) (ldb (byte 16 16) sz)))

(defun winmode-main ()
  (let ((p *present*))
    (lib:ref-win-reset)
    (present-reset p)
    (setf (pr-open p) 1)
    ;; stand-in 1920x1080 display, window opened at 256x240
    (let ((w0 (aref lib:*ref-wins* 0)))
      (setf (aref w0 lib:win-flags) lib:win-open
            (aref w0 lib:win-display) (logior 1920 (ash 1080 16))))
    (lib:host-win-inject lib:win-ev-resize (logior 256 (ash 240 16)) 5000000000001)
    (lib:host-win-pump)
    (lib:window-follow-init 1)
    ;; small 4:3 picture enlarges to 960x720 and records presenter aspect
    (present-video-mode 256 240 4 3)
    (lib:host-win-pump)
    (wm-check "presenter aspect recorded" (list (pr-aspect-w p) (pr-aspect-h p)) '(4 3))
    (wm-check "window enlarged to 960x720" (wm-size (lib:host-win-get 0 lib:win-size)) '(960 720))
    ;; user pulls window to 1200x900; same-shape mode leaves it alone
    (lib:host-win-inject lib:win-ev-resize (logior 1200 (ash 900 16)) 5000000000002)
    (lib:host-win-pump)
    (present-video-mode 640 480 4 3)
    (lib:host-win-pump)
    (wm-check "user size kept on same shape" (wm-size (lib:host-win-get 0 lib:win-size)) '(1200 900))
    ;; different shape resizes to 1280x720
    (present-video-mode 1280 720 16 9)
    (lib:host-win-pump)
    (wm-check "different shape resizes to 1280x720" (wm-size (lib:host-win-get 0 lib:win-size)) '(1280 720))
    ;; follow = 0 (--width/--height/--fullscreen/--headless/--deterministic) leaves window alone
    (lib:window-follow-init 0)
    (present-video-mode 256 240 4 3)
    (lib:host-win-pump)
    (wm-check "follow=0 keeps window size" (wm-size (lib:host-win-get 0 lib:win-size)) '(1280 720))
    ;; multi-screen (win-screens = 2) keeps its own layout
    (setf (aref (aref lib:*ref-wins* 0) lib:win-screens) 2)
    (lib:window-follow-init 1)
    (present-video-mode 256 384 256 384)
    (lib:host-win-pump)
    (wm-check "multi-screen leaves window alone" (wm-size (lib:host-win-get 0 lib:win-size)) '(1280 720))
    (setf (pr-open p) 0))
  nil)

(winmode-main)
