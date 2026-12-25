;;;; winmax.lisp - maximised/tiled window state and mode-following (src/lib/window.lisp), evaluated and lowered.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checks WIN-EV-MAXIMISE / WIN-MAXIMISED transitions, WIN-WANT-FIT suppression while maximised,
;;;; WINDOW-FOLLOW-STEP suppression while maximised, un-maximising without falsely tripping user-pulled,
;;;; and preserving an explicit user drag across maximise/un-maximise on same-shape modes.

(in-package :lib)

(defun wx-pack (w h)
  (declare (type u32 w h))
  (logior (ldb (byte 16 0) w) (ash (ldb (byte 16 0) h) 16)))

(defun wx-say (label got want)
  (declare (type string label) (type u32 got want))
  (host-write-string (if (= got want) "ok " "FAIL "))
  (host-write-string label)
  (unless (= got want)
    (host-write-string ": got ")
    (host-write-hex got 8)
    (host-write-string ", want ")
    (host-write-hex want 8))
  (host-newline)
  (if (= got want) 0 1))

(defun wx-step-apply (w h aw ah dw dh)
  (declare (type u32 w h aw ah dw dh))
  (let* ((flags (logior win-open (host-win-get 0 win-flags)))
         (sz (window-follow-step w h aw ah dw dh (host-win-get 0 win-size)
                                 (host-win-get 0 win-resizes) (host-win-get 0 win-mode) flags)))
    (declare (type u32 flags sz))
    (when (/= sz 0)
      (host-win-want 0 win-want-fit sz))
    sz))

(define-entry main "main" ()
  (let ((fails 0))
    (declare (type u32 fails))
    (host-win-inject win-ev-resize (wx-pack 256 240) 5000000000001)
    (host-win-pump)
    (window-follow-init 1)
    (setq fails (+ fails (wx-say "initial mode asks 960x720"
                                 (wx-step-apply 256 240 4 3 1920 1080) (wx-pack 960 720))))
    (host-win-pump)
    (window-events)

    ;; maximise: flag set, mode changes and direct want-fit must not shrink window
    (host-win-inject win-ev-maximise 1 5000000000002)
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000003)
    (host-win-pump)
    (window-events)
    (setq fails (+ fails (wx-say "maximised flag set"
                                 (logand (host-win-get 0 win-flags) win-maximised) win-maximised)))
    (setq fails (+ fails (wx-say "maximised suppresses same-shape mode"
                                 (wx-step-apply 640 480 4 3 1920 1080) 0)))
    (setq fails (+ fails (wx-say "maximised suppresses new-shape mode"
                                 (wx-step-apply 1280 720 16 9 1920 1080) 0)))
    (host-win-want 0 win-want-fit (wx-pack 320 240))
    (host-win-pump)
    (setq fails (+ fails (wx-say "want-fit ignored while maximised"
                                 (host-win-get 0 win-size) (wx-pack 1920 1036))))

    ;; un-maximise back to floating: latest mode (1280x720) applies, not misread as user drag
    (host-win-inject win-ev-maximise 0 5000000000004)
    (host-win-inject win-ev-resize (wx-pack 960 720) 5000000000005)
    (host-win-pump)
    (window-events)
    (setq fails (+ fails (wx-say "maximised flag cleared"
                                 (logand (host-win-get 0 win-flags) win-maximised) 0)))
    (setq fails (+ fails (wx-say "un-maximise applies latest mode 1280x720"
                                 (wx-step-apply 1280 720 16 9 1920 1080) (wx-pack 1280 720))))
    (host-win-pump)
    (setq fails (+ fails (wx-say "window resized to 1280x720"
                                 (host-win-get 0 win-size) (wx-pack 1280 720))))

    ;; maximise and un-maximise with no intermediate mode change: still not falsely user-pulled
    (host-win-inject win-ev-maximise 1 5000000000006)
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000007)
    (host-win-pump)
    (window-events)
    (host-win-inject win-ev-maximise 0 5000000000008)
    (host-win-inject win-ev-resize (wx-pack 1200 675) 5000000000009)
    (host-win-pump)
    (window-events)
    (setq fails (+ fails (wx-say "no-mode-change maximise cycle keeps following 960x540"
                                 (wx-step-apply 960 540 16 9 1920 1080) (wx-pack 960 540))))
    (host-win-pump)

    ;; user drag before maximise is preserved across maximise/un-maximise on same shape
    (host-win-inject win-ev-resize (wx-pack 1024 576) 5000000000010)
    (host-win-pump)
    (setq fails (+ fails (wx-say "user drag holds same-shape mode"
                                 (wx-step-apply 1280 720 16 9 1920 1080) 0)))
    (host-win-inject win-ev-maximise 1 5000000000011)
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000012)
    (host-win-pump)
    (window-events)
    (host-win-inject win-ev-maximise 0 5000000000013)
    (host-win-inject win-ev-resize (wx-pack 1024 576) 5000000000014)
    (host-win-pump)
    (window-events)
    (setq fails (+ fails (wx-say "user drag still holds after un-maximise"
                                 (wx-step-apply 1280 720 16 9 1920 1080) 0)))
    (setq fails (+ fails (wx-say "window stayed at dragged 1024x576"
                                 (host-win-get 0 win-size) (wx-pack 1024 576))))
    (if (= fails 0) 0 1)))
