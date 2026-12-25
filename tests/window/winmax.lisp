;;;; winmax.lisp - maximised/tiled window state and mode-following (src/lib/window.lisp), evaluated and lowered.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checks WIN-EV-MAXIMISE / WIN-MAXIMISED transitions, WIN-WANT-FIT suppression while maximised,
;;;; WINDOW-FOLLOW-STEP suppression while maximised, automatic deferred-mode apply in WINDOW-EVENTS-STEP
;;;; on un-maximise (with WIN-OPEN), preserving a user drag across maximise/un-maximise both with and
;;;; without an intervening mode change, and ignoring another window's WIN-EV-MAXIMISE.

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

(defun wx-events ()
  "drain events with WIN-OPEN and a 1920x1080 display so WINDOW-EVENTS-STEP exercises auto-apply"
  (window-events-step win-open 1920 1080))

(define-entry main "main" ()
  (let ((fails 0))
    (declare (type u32 fails))
    (host-win-inject win-ev-resize (wx-pack 256 240) 5000000000001)
    (host-win-pump)
    (window-follow-init 1)
    (setq fails (+ fails (wx-say "initial mode asks 960x720"
                                 (wx-step-apply 256 240 4 3 1920 1080) (wx-pack 960 720))))
    (host-win-pump)
    (wx-events)

    ;; 1. Maximise: flag set, mode changes and direct want-fit must not shrink window
    (host-win-inject win-ev-maximise 1 5000000000002)
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000003)
    (host-win-pump)
    (wx-events)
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

    ;; 2. Un-maximise: WINDOW-EVENTS-STEP auto-applies deferred 1280x720 without a manual wx-step-apply
    (host-win-inject win-ev-maximise 0 5000000000004)
    (host-win-inject win-ev-resize (wx-pack 960 720) 5000000000005)
    (host-win-pump)
    (wx-events)
    (host-win-pump)
    (wx-events)
    (setq fails (+ fails (wx-say "maximised flag cleared"
                                 (logand (host-win-get 0 win-flags) win-maximised) 0)))
    (setq fails (+ fails (wx-say "un-maximise auto-applied 1280x720 via window-events"
                                 (host-win-get 0 win-size) (wx-pack 1280 720))))

    ;; 3. Maximise and un-maximise with no intermediate mode change: still not falsely user-pulled
    (host-win-inject win-ev-maximise 1 5000000000006)
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000007)
    (host-win-pump)
    (wx-events)
    (host-win-inject win-ev-maximise 0 5000000000008)
    (host-win-inject win-ev-resize (wx-pack 1200 675) 5000000000009)
    (host-win-pump)
    (wx-events)
    (setq fails (+ fails (wx-say "no-mode-change maximise cycle keeps following 960x540"
                                 (wx-step-apply 960 540 16 9 1920 1080) (wx-pack 960 540))))
    (host-win-pump)
    (wx-events)

    ;; 4. User drag -> NO intervening mode change -> maximise -> un-maximise keeps dragged size
    (host-win-inject win-ev-resize (wx-pack 1024 576) 5000000000010)
    (host-win-pump)
    (host-win-inject win-ev-maximise 1 5000000000011)
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000012)
    (host-win-pump)
    (wx-events)
    (host-win-inject win-ev-maximise 0 5000000000013)
    (host-win-inject win-ev-resize (wx-pack 1024 576) 5000000000014)
    (host-win-pump)
    (wx-events)
    (host-win-pump)
    (setq fails (+ fails (wx-say "drag without mode change stays 1024x576 after un-maximise"
                                 (host-win-get 0 win-size) (wx-pack 1024 576))))
    (setq fails (+ fails (wx-say "dragged window still holds same-shape mode after un-maximise"
                                 (wx-step-apply 1280 720 16 9 1920 1080) 0)))

    ;; 5. Dragged window maximised, same-shape mode arrives while maximised -> un-maximise keeps drag
    (host-win-inject win-ev-maximise 1 5000000000015)
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000016)
    (host-win-pump)
    (wx-events)
    (setq fails (+ fails (wx-say "same-shape mode while maximised suppressed"
                                 (wx-step-apply 960 540 16 9 1920 1080) 0)))
    (host-win-inject win-ev-maximise 0 5000000000017)
    (host-win-inject win-ev-resize (wx-pack 1024 576) 5000000000018)
    (host-win-pump)
    (wx-events)
    (host-win-pump)
    (setq fails (+ fails (wx-say "dragged window kept 1024x576 across deferred same-shape mode"
                                 (host-win-get 0 win-size) (wx-pack 1024 576))))

    ;; 6. New-shape mode on dragged floating window resizes again
    (setq fails (+ fails (wx-say "new-shape mode resizes dragged window to 960x720"
                                 (wx-step-apply 256 240 4 3 1920 1080) (wx-pack 960 720))))
    (host-win-pump)
    (wx-events)

    ;; 7. Maximising window 1 (when present) does not mark window 0 maximised
    (when (> (host-win-get 0 win-get-windows) 1)
      (host-win-inject (logior win-ev-maximise (ash 1 8)) 1 5000000000019)
      (host-win-pump)
      (wx-events))
    (setq fails (+ fails (wx-say "window 1 maximise does not touch window 0 mode-maxed"
                                 *win-mode-maxed* 0)))
    (setq fails (+ fails (wx-say "window 0 still follows mode to 640x480"
                                 (wx-step-apply 640 480 4 3 1920 1080) (wx-pack 640 480))))
    (host-win-pump)
    (wx-events)

    ;; 8. EV_RESIZE before EV_MAXIMISE in the same batch (e.g. Cocoa/X11/SDL3) must not latch user-pulled
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000020)
    (host-win-inject win-ev-maximise 1 5000000000021)
    (host-win-pump)
    (wx-events)
    (host-win-inject win-ev-resize (wx-pack 640 480) 5000000000022)
    (host-win-inject win-ev-maximise 0 5000000000023)
    (host-win-pump)
    (wx-events)
    (setq fails (+ fails (wx-say "resize-before-maximise batch keeps following 960x720"
                                 (wx-step-apply 256 240 4 3 1920 1080) (wx-pack 960 720))))
    (host-win-pump)
    (wx-events)

    ;; 9. EV_RESIZE before EV_MODE BORDERLESS in the same batch must not latch user-pulled
    (host-win-inject win-ev-resize (wx-pack 1920 1080) 5000000000024)
    (host-win-inject win-ev-mode win-borderless 5000000000025)
    (host-win-pump)
    (wx-events)
    (host-win-inject win-ev-mode win-windowed 5000000000026)
    (host-win-inject win-ev-resize (wx-pack 960 720) 5000000000027)
    (host-win-pump)
    (wx-events)
    (setq fails (+ fails (wx-say "resize-before-mode batch keeps following 640x480"
                                 (wx-step-apply 640 480 4 3 1920 1080) (wx-pack 640 480))))
    (host-win-pump)
    (wx-events)

    ;; 10. Console mode change while maximised BEFORE window-events drains EV_MAXIMISE 1 keeps deferred mode
    (host-win-inject win-ev-maximise 1 5000000000028)
    (host-win-inject win-ev-resize (wx-pack 1920 1036) 5000000000029)
    (host-win-pump)
    (setq fails (+ fails (wx-say "mode before draining maximise event suppressed"
                                 (wx-step-apply 1280 720 16 9 1920 1080) 0)))
    (wx-events)
    (host-win-inject win-ev-maximise 0 5000000000030)
    (host-win-inject win-ev-resize (wx-pack 640 480) 5000000000031)
    (host-win-pump)
    (wx-events)
    (host-win-pump)
    (setq fails (+ fails (wx-say "deferred mode before maximise drain auto-applied 1280x720"
                                 (host-win-get 0 win-size) (wx-pack 1280 720))))
    (if (= fails 0) 0 1)))
