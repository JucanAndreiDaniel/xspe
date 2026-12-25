;;;; window.lisp - the abstract window state: the window's size, scale, mode, focus and close, its events with their stamps, and what the run wants of it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The window as the audio state is the sound and the HID state the input (docs/window.md). The build's
;;;; window host (XSPE_WINDOW_HOST, one a build: sdl3, x11_xcb, x11_xlib, win_raw, none; the aliases sdl,
;;;; x11, win) writes it in place; the run loop, the machines and the presenter read it with HOST-WIN-GET,
;;;; HOST-WIN-STAMP and the ring's readers, loads inline in the window resolute's header
;;;; (tools/ctil/resolute/window/window.h): no call. The one call is HOST-WIN-PUMP, which drains the window
;;;; system without waiting.
;;;;
;;;; The state: the flags (WIN-OPEN, WIN-FOCUS, WIN-MINIMISED, WIN-CLOSE, WIN-OFFSCREEN, the cursor's), the
;;;; logical size and the size in pixels (w | h << 16), the scale (pixels a logical unit, q16) and its DPI,
;;;; the display's refresh (mHz), the mode (windowed, full screen at the display's mode, borderless over
;;;; the display), the present mode in use (fifo, mailbox, immediate), and the count of resizes; the stamps
;;;; of the last close, resize and focus change in nanoseconds of the host's monotonic clock (the input
;;;; back end's clock too: HIDB-NOW).
;;;;
;;;; The ring: each change is an event (its kind, its argument, its stamp) in a ring of WIN-RING; HOST-WIN-GET
;;;; WIN-HEAD counts every event ever noted, and a reader keeps its own count (WINDOW-EVENTS: the run loop's).
;;;; An event that changes nothing (an X ConfigureNotify of a move, a second close) is not one.
;;;;
;;;; What the run wants: HOST-WIN-WANT stores the mode, the present mode, the cursor (hidden, captured: the
;;;; mouse's relative motion for the HID state) and a size to fit; HOST-WIN-TITLE the title, a character a
;;;; call. Stores, inline: the next pump applies them with the window system's calls, and the window system's
;;;; answer comes back as events (a full screen is a MODE and a RESIZE).
;;;;
;;;; The reference bodies here are the state of a window system that does at once what it is asked, on a
;;;; display of 1920 x 1080: the none back end's (window.c), whose transitions (WIN-NOTE) they are. A test
;;;; injects the window system's events (HOST-WIN-INJECT); tests/window/state.lisp runs the same script
;;;; evaluated and lowered with window.c, against one golden.

(in-package :lib)

(defconstant win-ring 64 "the ring's entries")

;; HOST-WIN-GET's WHAT
(defconstant win-flags 0)
(defconstant win-size 1)
(defconstant win-pixels 2)
(defconstant win-scale 3)
(defconstant win-dpi 4)
(defconstant win-refresh 5)
(defconstant win-mode 6)
(defconstant win-present 7)
(defconstant win-resizes 8)
(defconstant win-head 9)
(defconstant win-host 10)

;; the flags
(defconstant win-open 1)
(defconstant win-focus 2)
(defconstant win-minimised 4)
(defconstant win-close 8)
(defconstant win-offscreen 16)
(defconstant win-cursor-hidden 32)
(defconstant win-cursor-captured 64)
(defconstant win-maximised 128)

;; the modes, and the present modes
(defconstant win-windowed 0)
(defconstant win-fullscreen 1)
(defconstant win-borderless 2)
(defconstant win-fifo 0)
(defconstant win-mailbox 1)
(defconstant win-immediate 2)

;; the events' kinds; the argument: RESIZE the pixels w | h << 16, FOCUS, MINIMISE and MAXIMISE 0 or 1,
;; MODE the mode, SCALE q16, REFRESH mHz
(defconstant win-ev-resize 1)
(defconstant win-ev-close 2)
(defconstant win-ev-focus 3)
(defconstant win-ev-minimise 4)
(defconstant win-ev-mode 5)
(defconstant win-ev-scale 6)
(defconstant win-ev-refresh 7)
(defconstant win-ev-maximise 8)

;; HOST-WIN-WANT's WHAT; HOST-WIN-STAMP's
(defconstant win-want-mode 0)
(defconstant win-want-present 1)
(defconstant win-want-cursor 2)
(defconstant win-want-fit 3)
(defconstant win-stamp-close 0)
(defconstant win-stamp-resize 1)
(defconstant win-stamp-focus 2)
;; the last shown picture's vblank as the window system says it (X Present's CompleteNotify UST, ns) and its count
;; (MSC): the vsync stamp, where a back end has one (x11_raw, x11_xcb, x11_xlib with Present); the reference has none
(defconstant win-stamp-vsync 3)
(defconstant win-stamp-msc 4)

;; the back ends (HOST-WIN-GET WIN-HOST)
(defconstant win-host-none 0)
(defconstant win-host-sdl 1)
(defconstant win-host-x11 2)
(defconstant win-host-win 3)
(defconstant win-host-android 4)
(defconstant win-host-wayland 5)
(defconstant win-host-lv2 6)
(defconstant win-host-cocoa 7)
(defconstant win-host-kms 8)

;;; ---- the reference state: a window system that obeys at once, as window.c's none back end ----------
;;; Two windows (a multiplexing build's most, XSPE_WINDOW_MUX): each with its slot, the ring theirs together.

(defconstant win-get-windows 11 "HOST-WIN-GET: the build's windows (1, or the machine's screens with XSPE_WINDOW_MUX)")
(defconstant win-display 12 "HOST-WIN-GET: the display's usable area w | h << 16 (0 unknown)")
(defconstant win-screens 13 "HOST-WIN-GET: the machine's screens (CTIL_SCREENS)")

(defun ref-win-slot ()
  (let ((a (make-array 14 :initial-element 0)))
    (setf (aref a win-scale) 65536 (aref a win-dpi) 96 (aref a win-get-windows) 2 (aref a win-screens) 1)
    a))

(defvar *ref-wins* (vector (ref-win-slot) (ref-win-slot)) "Reference only: each window's HOST-WIN-GET values")
(defvar *ref-win-head* 0 "Reference only: the events noted")
(defvar *ref-win-stamps* (vector (make-array 3 :initial-element 0) (make-array 3 :initial-element 0))
  "Reference only: each window's HOST-WIN-STAMP values")
(defvar *ref-win-kind* (make-array 64 :initial-element 0) "Reference only: the ring")
(defvar *ref-win-arg* (make-array 64 :initial-element 0))
(defvar *ref-win-ns* (make-array 64 :initial-element 0))
(defvar *ref-win-want* (vector (make-array 4 :initial-element 0) (make-array 4 :initial-element 0))
  "Reference only: each window's wants")
(defvar *ref-win-want-serial* 0)
(defvar *ref-win-applied* 0)
(defvar *ref-win-injected* nil "Reference only: the events injected, the last first")
(defvar *ref-win-windowed* (vector 0 0) "Reference only: each window's windowed size, kept while full screen")
(defvar *ref-win-clock* 0 "Reference only: the clock's nanoseconds (a test moves it)")
(defvar *ref-win-titles* (vector "" "") "Reference only: the title each window took last")
(defvar *ref-win-title-chars* (vector nil nil))

(defun ref-win-reset ()
  "Reference only (tests): closed windows at scale 1, 96 DPI, the ring empty, nothing wanted"
  (setq *ref-wins* (vector (ref-win-slot) (ref-win-slot)) *ref-win-head* 0
        *ref-win-stamps* (vector (make-array 3 :initial-element 0) (make-array 3 :initial-element 0))
        *ref-win-want* (vector (make-array 4 :initial-element 0) (make-array 4 :initial-element 0))
        *ref-win-want-serial* 0 *ref-win-applied* 0 *ref-win-injected* nil *ref-win-windowed* (vector 0 0)
        *ref-win-titles* (vector "" "") *ref-win-title-chars* (vector nil nil))
  (dotimes (i 64) (setf (aref *ref-win-kind* i) 0 (aref *ref-win-arg* i) 0 (aref *ref-win-ns* i) 0))
  nil)

(defun ref-win-i (w) "a window's slot: W, or 0 past the two" (if (< w 2) w 0))

(defun ref-win-logical (pixels q16)
  "the logical size of PIXELS at the scale Q16, each side rounded to the nearest"
  (if (or (= q16 0) (= q16 65536))
      pixels
      (logior (ldb (byte 16 0) (floor (+ (* (ldb (byte 16 0) pixels) 65536) (floor q16 2)) q16))
              (ash (ldb (byte 16 0) (floor (+ (* (ldb (byte 16 16) pixels) 65536) (floor q16 2)) q16)) 16))))

(defun ref-win-flag (w flag on)
  (setf (aref w win-flags) (if on (logior (aref w win-flags) flag) (logand (aref w win-flags) (lognot flag)))))

(defun ref-win-note (i kind arg ns)
  "window.c's WIN-NOTE: the window system's event KIND with ARG at NS into window I's slot -> T when it changed
   it (a ring entry), NIL when it changed nothing"
  (let* ((i (ref-win-i i)) (w (aref *ref-wins* i)) (st (aref *ref-win-stamps* i)) (f (aref w win-flags)))
    (unless
        (cond
          ((= kind win-ev-resize)
           (unless (or (= arg (aref w win-pixels)) (= (ldb (byte 16 0) arg) 0) (= (ldb (byte 16 16) arg) 0))
             (setf (aref w win-pixels) arg (aref w win-size) (ref-win-logical arg (aref w win-scale))
                   (aref st win-stamp-resize) ns
                   (aref w win-resizes) (ldb (byte 32 0) (+ (aref w win-resizes) 1)))
             t))
          ((= kind win-ev-close)
           (when (= (logand f win-close) 0)
             (setf (aref st win-stamp-close) ns)
             (ref-win-flag w win-close t)
             t))
          ((= kind win-ev-focus)
           (unless (eq (= (logand f win-focus) 0) (= arg 0))
             (setf (aref st win-stamp-focus) ns)
             (ref-win-flag w win-focus (/= arg 0))
             t))
          ((= kind win-ev-minimise)
           (unless (eq (= (logand f win-minimised) 0) (= arg 0))
             (ref-win-flag w win-minimised (/= arg 0))
             t))
          ((= kind win-ev-maximise)
           (unless (eq (= (logand f win-maximised) 0) (= arg 0))
             (ref-win-flag w win-maximised (/= arg 0))
             t))
          ((= kind win-ev-mode)
           (unless (or (= arg (aref w win-mode)) (> arg win-borderless))
             (setf (aref w win-mode) arg)
             t))
          ((= kind win-ev-scale)
           (unless (or (= arg (aref w win-scale)) (= arg 0))
             (setf (aref w win-scale) arg (aref w win-dpi) (ash (+ (* arg 96) 32768) -16)
                   (aref w win-size) (ref-win-logical (aref w win-pixels) arg))
             t))
          ((= kind win-ev-refresh)
           (unless (= arg (aref w win-refresh))
             (setf (aref w win-refresh) arg)
             t)))
      (return-from ref-win-note nil))
    (let ((k (mod *ref-win-head* 64)))
      (setf (aref *ref-win-kind* k) (logior kind (ash i 8)) (aref *ref-win-arg* k) arg (aref *ref-win-ns* k) ns
            *ref-win-head* (ldb (byte 32 0) (+ *ref-win-head* 1))))
    t))

(defun ref-win-apply-wants (i ns)
  "window.c's none back end: window I's wants applied as a window system that obeys at once"
  (let ((w (aref *ref-wins* i)) (want (aref *ref-win-want* i)))
    (let ((m (aref want win-want-mode)) (fit (aref want win-want-fit)))
      (when (and (<= m win-borderless) (/= m (aref w win-mode)))
        (when (= (aref w win-mode) win-windowed)
          (setf (aref *ref-win-windowed* i) (aref w win-pixels)))
        (ref-win-note i win-ev-mode m ns)
        (ref-win-note i win-ev-resize (if (= m win-windowed) (aref *ref-win-windowed* i) (logior 1920 (ash 1080 16)))
                      ns))
      (when (and (/= fit 0) (= (aref w win-mode) win-windowed))
        (when (= (logand (aref w win-flags) win-maximised) 0)
          ;; a logical size: its pixels at the scale
          (let ((q (aref w win-scale)))
            (ref-win-note i win-ev-resize
                          (logior (ldb (byte 16 0) (ash (+ (* (ldb (byte 16 0) fit) q) 32768) -16))
                                  (ash (ldb (byte 16 0) (ash (+ (* (ldb (byte 16 16) fit) q) 32768) -16)) 16))
                          ns)))
        (setf (aref want win-want-fit) 0))
      (ref-win-flag w win-cursor-hidden (/= (logand (aref want win-want-cursor) 1) 0))
      (ref-win-flag w win-cursor-captured (/= (logand (aref want win-want-cursor) 2) 0))
      (when (<= (aref want win-want-present) win-immediate)
        (setf (aref w win-present) (aref want win-want-present))))
    nil))

;;; ---- the host interface ----------------------------------------------------------------------------

;; the window system's events now, without waiting: each noted (a change, a ring entry), the wants applied, the
;; titles given -> the events noted
(defhost host-win-pump () u32
  (let ((head *ref-win-head*))
    (dolist (e (reverse *ref-win-injected*))
      (ref-win-note (ldb (byte 8 8) (first e)) (ldb (byte 8 0) (first e)) (second e)
                    (if (= (third e) 0) *ref-win-clock* (third e))))
    (setq *ref-win-injected* nil)
    (unless (= *ref-win-want-serial* *ref-win-applied*)
      (setq *ref-win-applied* *ref-win-want-serial*)
      (dotimes (i 2) (ref-win-apply-wants i *ref-win-clock*)))
    (ldb (byte 32 0) (- *ref-win-head* head))))

;; a window system's event of KIND (its window in bits 8-15) with ARG at NS (0: the pump's now), noted at the next
;; pump: a test's, a script's. Every back end takes them
(defhost host-win-inject ((kind u32) (arg u32) (ns u64)) nil
  (push (list kind arg ns) *ref-win-injected*)
  nil)

;; window W's WHAT (WIN-FLAGS ... WIN-HOST, WIN-GET-WINDOWS, WIN-DISPLAY, WIN-SCREENS); WIN-HEAD is the windows' one
(defhost host-win-get ((w u32) (what u32)) u32
  (cond ((= what win-head) *ref-win-head*)
        ((< what 14) (aref (aref *ref-wins* (ref-win-i w)) what))
        (t 0)))

;; the stamp of window W's last close, resize or focus change, or its vsync stamp and MSC (WIN-STAMP-*),
;; nanoseconds; 0 for none (the reference's window system shows nothing: no vsync)
(defhost host-win-stamp ((w u32) (what u32)) u64
  (if (< what 3) (aref (aref *ref-win-stamps* (ref-win-i w)) what) 0))

;; the window host's monotonic clock now, nanoseconds: its stamps' clock
(defhost host-win-now () u64 *ref-win-clock*)

;; the ring's event number I (counted from the first noted): its kind (its window in bits 8-15), its argument, its
;; stamp
(defhost host-win-ring-kind ((i u32)) u32 (aref *ref-win-kind* (mod i 64)))
(defhost host-win-ring-arg ((i u32)) u32 (aref *ref-win-arg* (mod i 64)))
(defhost host-win-ring-ns ((i u32)) u64 (aref *ref-win-ns* (mod i 64)))
(storeless-hosts host-win-now host-win-get host-win-stamp host-win-ring-kind host-win-ring-arg host-win-ring-ns)

;; HOST-WIN-OPEN's flags (window.h's CTIL_WIN_OPEN_*): full screen, and a window whose pictures are scanout buffers
(defconstant win-open-fullscreen 1)
(defconstant win-open-scanout 16)

;; window W opened, WIDTH x HEIGHT (logical; a back end whose window is given, Android's, takes its own), with FLAGS
;; -> 0, or -1 said. The reference's window system opens none (the none back end's: window.c)
(defhost host-win-open ((w u32) (width u32) (height u32) (flags u32)) s32
  (host-write-string "window: the reference's window system opens no window (window ")
  (host-write-udec w) (host-write-string ")") (host-newline)
  -1)
(defhost host-win-close ((w u32)) nil nil)

;; HOST-WIN-SCANOUT-INFO's WHAT
(defconstant win-scanout-stride 0)
(defconstant win-scanout-offset 1)
(defconstant win-scanout-modifier 2)
(defconstant win-scanout-size 3)
;; a scanout buffer's layouts (DRM's modifiers): linear, and the Adreno's UBWC (DRM_FORMAT_MOD_QCOM_COMPRESSED)
(defconstant win-mod-linear 0)
(defconstant win-mod-qcom-compressed #x0500000000000001)

;; the scanout buffers a raw GPU writes and the window shows (window.h, win_scanout_get; docs/android.md, "Raw GPU
;; present"): buffer I (0 .. 2) of window W, WIDTH x HEIGHT in FOURCC (DRM's), laid out as MODIFIER asks -> its
;; dma-buf (the back end's), or -1 said; what the back end gave (the layout may differ: the writer follows it) by
;; HOST-WIN-SCANOUT-INFO. The reference's window system has none
(defhost host-win-scanout-get ((w u32) (i u32) (width u32) (height u32) (fourcc u32) (modifier u64)) s32
  (host-write-string "window: the reference's window system has no scanout buffers (buffer ")
  (host-write-udec i) (host-write-string ")") (host-newline)
  -1)
(defhost host-win-scanout-info ((w u32) (i u32) (what u32)) u64
  0)
;; buffer I shown once ACQUIRE-FENCE-FD (a sync file, -1 none; the back end's to close) signals -> the release fence
;; of the buffer shown before (the caller's to close), or -1; -2 when buffer I is not there (never taken, or gone with
;; the window's surface): the caller takes it again (HOST-WIN-SCANOUT-GET)
(defhost host-win-scanout-show ((w u32) (i u32) (acquire-fence-fd s32)) s32
  -1)
;; slot I's pending release fence (or -1 if already free / not deferred): the caller waits on and closes it before
;; writing buffer I again
(defhost host-win-scanout-release ((w u32) (i u32)) s32
  -1)

;; window W's WHAT (WIN-WANT-*) is VALUE from the next pump on
(defhost host-win-want ((w u32) (what u32) (value u32)) nil
  (let ((want (aref *ref-win-want* (ref-win-i w))))
    (when (and (< what 4) (/= (aref want what) value))
      (setf (aref want what) value)
      (setq *ref-win-want-serial* (ldb (byte 32 0) (+ *ref-win-want-serial* 1)))))
  nil)

;; window W's title, a character a call: 0 ends it, and the next pump gives it to the window
(defhost host-win-title ((w u32) (c u32)) nil
  (let ((i (ref-win-i w)))
    (if (= c 0)
        (setf (aref *ref-win-titles* i) (coerce (reverse (aref *ref-win-title-chars* i)) 'string)
              (aref *ref-win-title-chars* i) nil)
        (push (code-char c) (aref *ref-win-title-chars* i))))
  nil)

;;; ---- sizing a window that follows the console's output mode ----------------------------------------
;;; One rule above every presenter (src/present/winmode.lisp): a small mode opens in its display aspect,
;;; enlarged by the largest whole multiple of its lines up to about two thirds of the display's usable
;;; height (7/10, keeping 3x on a 1080-line display even with a taskbar); a mode that is large already
;;; stays at 1x or clamps to the largest of its shape that fits. Once the user has resized the window,
;;; a new mode of the same shape leaves its size alone. A maximised or tiled window keeps its compositor
;;; size until un-maximised, when the latest console mode is applied again.

(declaim (type u32 *win-mode-follow* *win-mode-aw* *win-mode-ah*
               *win-mode-asked-w* *win-mode-asked-h* *win-mode-resizes* *win-mode-pulled*
               *win-mode-w* *win-mode-h* *win-mode-asw* *win-mode-ash*
               *win-mode-maxed* *win-mode-deferred* *win-mode-full* *win-mode-ask-head*))
(defparameter *win-mode-follow* 0 "1 when host window 0 follows the console's video mode")
(defparameter *win-mode-aw* 0 "last video mode's aspect width (or the opened window's width)")
(defparameter *win-mode-ah* 0 "last video mode's aspect height (or the opened window's height)")
(defparameter *win-mode-asked-w* 0 "logical width last asked of window 0")
(defparameter *win-mode-asked-h* 0 "logical height last asked of window 0")
(defparameter *win-mode-resizes* 0 "window 0's resize count when the size was last asked")
(defparameter *win-mode-pulled* 0 "1 once the user has resized window 0 away from the asked size")
(defparameter *win-mode-w* 0 "latest console mode's width, remembered while maximised or tiled")
(defparameter *win-mode-h* 0 "latest console mode's height, remembered while maximised or tiled")
(defparameter *win-mode-asw* 0 "latest console mode's aspect width")
(defparameter *win-mode-ash* 0 "latest console mode's aspect height")
(defparameter *win-mode-maxed* 0 "1 while window 0 is or was maximised/tiled since the last floating fit")
(defparameter *win-mode-deferred* 0 "1 when a console mode arrived while window 0 was maximised or tiled")
(defparameter *win-mode-full* 0 "1 while window 0 is in full-screen or borderless mode as seen by WINDOW-EVENTS")
(defparameter *win-mode-ask-head* 0 "WIN-HEAD when *WIN-MODE-ASKED-W/H* was last set")

(defun window-aspect-width (h aw ah)
  "width for height H in aspect AW:AH, rounded to the nearest pixel (at least 1)"
  (declare (type u64 h aw ah))
  (let ((w (floor (+ (* h aw) (floor ah 2)) ah)))
    (declare (type u64 w))
    (if (> w 0) w 1)))

(defun window-mode-size (width height aspect-w aspect-h disp-w disp-h)
  "the logical window size w | h << 16 for a mode of WIDTH x HEIGHT and aspect ASPECT-W:ASPECT-H on a
   display of usable area DISP-W x DISP-H (0 unknown); 0 when WIDTH or HEIGHT is 0"
  (declare (type u32 width height aspect-w aspect-h disp-w disp-h))
  (when (or (= width 0) (= height 0))
    (return-from window-mode-size 0))
  (let* ((has-asp (and (> aspect-w 0) (> aspect-h 0)))
         (aw (if has-asp aspect-w width))
         (ah (if has-asp aspect-h height))
         (h0 height)
         (dw disp-w)
         (dh disp-h)
         (k 1))
    (declare (type u64 aw ah h0 dw dh k))
    (when (and (> dw 0) (> dh 0))
      (let ((target-h (floor (* dh 7) 10)))
        (declare (type u64 target-h))
        (when (> target-h h0)
          (setq k (floor target-h h0))
          (when (and (> k 1) (> (window-aspect-width (* k h0) aw ah) dw))
            (let* ((denom (* h0 aw))
                   (kw (if (> denom 0) (floor (* dw ah) denom) 1)))
              (declare (type u64 denom kw))
              (setq k (if (< kw k) kw k))
              (when (< k 1) (setq k 1))
              (when (and (> k 1) (> (window-aspect-width (* k h0) aw ah) dw))
                (setq k (- k 1))))))))
    (let* ((th (* k h0))
           (tw (window-aspect-width th aw ah)))
      (declare (type u64 th tw))
      (when (and (> dw 0) (> dh 0) (or (> tw dw) (> th dh)))
        (if (> (* dw ah) (* dh aw))
            (progn
              (setq th dh
                    tw (window-aspect-width dh aw ah))
              (when (> tw dw) (setq tw dw)))
            (progn
              (setq tw dw
                    th (floor (+ (* dw ah) (floor aw 2)) aw))
              (when (= th 0) (setq th 1))
              (when (> th dh) (setq th dh)))))
      (when (> tw 65535) (setq tw 65535))
      (when (> th 65535) (setq th 65535))
      (logior (ldb (byte 16 0) tw) (ash (ldb (byte 16 0) th) 16)))))

(defun window-follow-init (follow)
  "arm (FOLLOW 1) or disarm (0) mode-following on window 0 after the presenter opens"
  (declare (type u32 follow))
  (let* ((sz (host-win-get 0 win-size))
         (cw (ldb (byte 16 0) sz))
         (ch (ldb (byte 16 16) sz)))
    (declare (type u32 sz cw ch))
    (setq *win-mode-follow* (if (/= follow 0) 1 0)
          *win-mode-aw* cw
          *win-mode-ah* ch
          *win-mode-asked-w* cw
          *win-mode-asked-h* ch
          *win-mode-resizes* (host-win-get 0 win-resizes)
          *win-mode-pulled* 0
          *win-mode-w* 0
          *win-mode-h* 0
          *win-mode-asw* 0
          *win-mode-ash* 0
          *win-mode-maxed* (if (/= (logand (host-win-get 0 win-flags) win-maximised) 0) 1 0)
          *win-mode-deferred* 0
          *win-mode-full* (if (/= (host-win-get 0 win-mode) win-windowed) 1 0)
          *win-mode-ask-head* (host-win-get 0 win-head)))
  nil)

(defun window-follow-step (width height aspect-w aspect-h disp-w disp-h cur-size resizes wmode flags)
  "decide window 0's next logical size (w | h << 16, or 0 to leave it alone) for a mode change"
  (declare (type u32 width height aspect-w aspect-h disp-w disp-h cur-size resizes wmode flags))
  (when (or (= *win-mode-follow* 0) (= width 0) (= height 0))
    (return-from window-follow-step 0))
  (setq *win-mode-w* width
        *win-mode-h* height
        *win-mode-asw* aspect-w
        *win-mode-ash* aspect-h)
  (when (or (= (logand flags win-open) 0) (/= wmode win-windowed))
    (return-from window-follow-step 0))
  (when (/= (logand flags win-maximised) 0)
    (setq *win-mode-maxed* 1
          *win-mode-deferred* 1)
    (return-from window-follow-step 0))
  (let* ((was-maxed *win-mode-maxed*)
         (has-asp (and (> aspect-w 0) (> aspect-h 0)))
         (ew (if has-asp aspect-w width))
         (eh (if has-asp aspect-h height))
         (cw (ldb (byte 16 0) cur-size))
         (ch (ldb (byte 16 16) cur-size))
         (dw (if (>= cw *win-mode-asked-w*) (- cw *win-mode-asked-w*) (- *win-mode-asked-w* cw)))
         (dh (if (>= ch *win-mode-asked-h*) (- ch *win-mode-asked-h*) (- *win-mode-asked-h* ch))))
    (declare (type u32 was-maxed ew eh cw ch dw dh))
    (when (/= was-maxed 0)
      (setq *win-mode-maxed* 0
            *win-mode-deferred* 0))
    (when (and (= was-maxed 0) (= *win-mode-pulled* 0) (= (logand flags win-minimised) 0)
               (> cw 0) (> ch 0) (> *win-mode-asked-w* 0) (> *win-mode-asked-h* 0)
               (/= resizes *win-mode-resizes*) (or (> dw 1) (> dh 1)))
      (setq *win-mode-pulled* 1))
    (let* ((ew64 ew) (eh64 eh) (law *win-mode-aw*) (lah *win-mode-ah*)
           (same-shape (and (> law 0) (> lah 0) (= (* ew64 lah) (* eh64 law)))))
      (declare (type u64 ew64 eh64 law lah))
      (when (and (= *win-mode-pulled* 1) same-shape)
        (setq *win-mode-resizes* resizes)
        (return-from window-follow-step 0))
      (let* ((sz (window-mode-size width height ew eh disp-w disp-h))
             (tw (ldb (byte 16 0) sz))
             (th (ldb (byte 16 16) sz)))
        (declare (type u32 sz tw th))
        (setq *win-mode-aw* ew
              *win-mode-ah* eh
              *win-mode-pulled* 0
              *win-mode-asked-w* tw
              *win-mode-asked-h* th
              *win-mode-resizes* resizes
              *win-mode-ask-head* (host-win-get 0 win-head))
        (if (and (= tw cw) (= th ch)) 0 sz)))))

(defun window-video-mode (width height aspect-w aspect-h)
  "size window 0 for the console's output mode when it follows the mode and has one screen"
  (declare (type u32 width height aspect-w aspect-h))
  (when (and (= *win-mode-follow* 1) (= (host-win-get 0 win-screens) 1))
    (let* ((disp (host-win-get 0 win-display))
           (sz (window-follow-step width height aspect-w aspect-h
                                   (ldb (byte 16 0) disp) (ldb (byte 16 16) disp)
                                   (host-win-get 0 win-size) (host-win-get 0 win-resizes)
                                   (host-win-get 0 win-mode) (host-win-get 0 win-flags))))
      (declare (type u32 disp sz))
      (when (/= sz 0)
        (host-win-want 0 win-want-fit sz))))
  nil)

;;; ---- the run loop's reader -------------------------------------------------------------------------

(declaim (type u32 *win-seen* *win-lost*) (type u64 *win-close-ns* *win-resize-ns*))
(defparameter *win-seen* 0 "the ring's events the run loop has read")
(defparameter *win-lost* 0 "events the ring dropped before the run loop read them")
(defparameter *win-close-ns* 0 "the stamp of the close the run loop read, 0 for none")
(defparameter *win-resize-ns* 0 "the stamp of the last resize the run loop read")

(defun window-logical-from-px (px q16)
  "logical side for pixel dimension PX at scale Q16 (rounded to nearest)"
  (declare (type u32 px q16))
  (if (or (= q16 0) (= q16 65536))
      px
      (let ((p64 px) (q64 q16))
        (declare (type u64 p64 q64))
        (ldb (byte 16 0) (floor (+ (* p64 65536) (ash q64 -1)) q64)))))

(defun window-events-step (extra-flags disp-w disp-h)
  "drain the window's events since the last call, applying any mode deferred while window 0 was maximised
   using EXTRA-FLAGS (0 normally, WIN-OPEN in headless tests) and display DISP-W x DISP-H -> 1 on close"
  (declare (type u32 extra-flags disp-w disp-h))
  (let ((head (host-win-get 0 win-head)) (closed 0) (unmaxed 0)
        (pull-arg 0) (state-after-pull 0) (confirmed-pull 0))
    (declare (type u32 head closed unmaxed pull-arg state-after-pull confirmed-pull))
    (when (> (wrap 32 (- head *win-seen*)) win-ring)
      (setq *win-lost* (wrap 32 (+ *win-lost* (- head *win-seen* win-ring)))
            *win-seen* (wrap 32 (- head win-ring))))
    (loop while (/= *win-seen* head)
          do (let* ((raw (host-win-ring-kind *win-seen*))
                    (kind (ldb (byte 8 0) raw))
                    (win (ldb (byte 8 8) raw))
                    (arg (host-win-ring-arg *win-seen*))
                    (ns (host-win-ring-ns *win-seen*)))
               (declare (type u32 raw kind win arg) (type u64 ns))
               (cond ((= kind win-ev-close)
                      (setq closed 1 *win-close-ns* ns))
                     ((= kind win-ev-resize)
                      (setq *win-resize-ns* ns)
                      (when (= win 0)
                        (when (and (/= pull-arg 0) (/= state-after-pull 0) (/= arg pull-arg)
                                   (or (/= *win-mode-maxed* 0) (/= *win-mode-full* 0)))
                          ;; a distinct resize followed into maxed/full state, so the earlier floating resize was a real drag
                          (setq confirmed-pull 1))
                        (when (and (= *win-mode-follow* 1) (= *win-mode-pulled* 0)
                                   (= *win-mode-maxed* 0) (= *win-mode-full* 0) (= unmaxed 0)
                                   (= (logand (host-win-get 0 win-flags) win-minimised) 0)
                                   (> *win-mode-asked-w* 0) (> *win-mode-asked-h* 0)
                                   (< (wrap 32 (- *win-seen* *win-mode-ask-head*)) #x80000000))
                          (let* ((q (host-win-get 0 win-scale))
                                 (lw (window-logical-from-px (ldb (byte 16 0) arg) q))
                                 (lh (window-logical-from-px (ldb (byte 16 16) arg) q))
                                 (dw (if (>= lw *win-mode-asked-w*) (- lw *win-mode-asked-w*) (- *win-mode-asked-w* lw)))
                                 (dh (if (>= lh *win-mode-asked-h*) (- lh *win-mode-asked-h*) (- *win-mode-asked-h* lh))))
                            (declare (type u32 q lw lh dw dh))
                            (when (and (> lw 0) (> lh 0) (or (> dw 1) (> dh 1)))
                              (setq pull-arg arg state-after-pull 0)))))
                      (say 2 "run: the window is " (udec (ldb (byte 16 0) arg)) " x " (udec (ldb (byte 16 16) arg))
                           " pixels"))
                     ((and (= kind win-ev-mode) (= win 0))
                      (when (/= pull-arg 0) (setq state-after-pull 1))
                      (setq *win-mode-full* (if (/= arg win-windowed) 1 0)))
                     ((and (= kind win-ev-maximise) (= win 0))
                      (when (/= pull-arg 0) (setq state-after-pull 1))
                      (if (/= arg 0)
                          (setq *win-mode-maxed* 1 unmaxed 0)
                          (setq unmaxed 1)))))
             (setq *win-seen* (wrap 32 (+ *win-seen* 1))))
    (when (or (/= confirmed-pull 0) (and (/= pull-arg 0) (= state-after-pull 0)))
      (setq *win-mode-pulled* 1))
    (when (/= unmaxed 0)
      (if (and (= *win-mode-deferred* 1) (= *win-mode-follow* 1)
               (= (host-win-get 0 win-screens) 1) (> *win-mode-w* 0) (> *win-mode-h* 0))
          (let ((sz (window-follow-step *win-mode-w* *win-mode-h* *win-mode-asw* *win-mode-ash*
                                        disp-w disp-h (host-win-get 0 win-size)
                                        (host-win-get 0 win-resizes) (host-win-get 0 win-mode)
                                        (logior extra-flags (host-win-get 0 win-flags)))))
            (declare (type u32 sz))
            (when (/= sz 0)
              (host-win-want 0 win-want-fit sz)))
          (setq *win-mode-maxed* 0
                *win-mode-deferred* 0
                *win-mode-resizes* (host-win-get 0 win-resizes))))
    (kit-touch-poll)
    closed))

(defun window-events ()
  "the window's events since the last call, read in place from the ring, oldest first: a close's and a resize's
   stamps kept, a resize said at --log 2 -> 1 when a close was among them (any window's: a closed window ends
   the run, whichever of a multiplexing build's it is). The ring holds WIN-RING: more than
   that since the last call, and the oldest are counted lost"
  (let ((disp (host-win-get 0 win-display)))
    (declare (type u32 disp))
    (window-events-step 0 (ldb (byte 16 0) disp) (ldb (byte 16 16) disp))))

;;; ---- host settings of the window back ends ---------------------------------------------------------

(define-host-setting "WL_LEASE" "NAME"
  "the connector the Wayland compositor leases, by its name, such as DP-2 (default: the first one it offers); one not offered is refused with the names offered"
  :when :window-wayland-lease)
(define-host-setting "DRM_DEV" "FILE"
  "the DRM card driven (default /dev/dri/card0)"
  :when (:any :window-android-kms :window-linux-kms))
(define-host-setting "FB_DEV" "FILE"
  "the framebuffer (default /dev/graphics/fb0, else /dev/fb0)"
  :when :window-android-fbdev)
(define-host-setting "X11_ERRORS" "1"
  "say each error the X server sends, with its request and sequence (default: none said)"
  :when (:any :window-x11-raw :window-x11-raw-iouring))
(define-host-setting "SCREENS" "LAYOUT"
  "the two screens' layout: native, row (side by side) or column (default: the one that fits the display best)"
  :when (:machine :nds :ctr))
