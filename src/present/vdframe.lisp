;;;; vdframe.lisp - the presenter on a 3dfx Voodoo: pictures through the LFB, shown, shot.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (docs/plan.md, "Presenters"): picture, show and shot of one host. Wanted: one in vdhosts.lisp.
;;;;
;;;; A build with XSPE_GPU=voodoo (src/present/README.md, "On a Voodoo"). The card is set up as
;;;; the display once (VD-DISPLAY-USE: the card through PCI, or the reference Voodoo of
;;;; src/isa/voodoo/raster.lisp when there is none) and its buffers are shared so:
;;;;
;;;;   front   what is shown: a machine's picture, written by LFB writes ([SST1] 5.20, format 0:
;;;;           RGB 565), at twice its size when it fits twice in 640 x 480; swapped only when a
;;;;           guest's pair shows its drawing (present-show-drawn)
;;;;   back    a guest GPU's drawing on the card: the Voodoo2 fixed-function presenter (vdgfx.lisp),
;;;;           or a rasterizer's memory (vdraster.lisp: the PS1's VRAM)
;;;;
;;;; so a picture never overwrites what a guest's pair keeps on the card. A register the
;;;; presenter changes for a while (lfbMode, and fastfill's state) is written back with the
;;;; value its user last wrote (VD-RESTORE). With no card, each picture is read back from the
;;;; reference's front buffer through the LFB and given to the platform's screen (vdhosts.lisp:
;;;; a window, or offscreen for --shot and --dump-frames): what a card would show, 16 bits a
;;;; pixel. The frame hashes are the machines' own (their pixels), not the card's.
;;;;
;;;;   (present-open w h mode)       -> 0, or negative (the screen's: -5 a display and no window)
;;;;   (present-picture w h)         -> 1: then PRESENT-PICTURE-PUT each pixel, PRESENT-SHOW
;;;;   (present-show-black)          the front buffer cleared: the plan of the gfx CLEAR op
;;;;   (present-show-drawn w h)      the back buffer a guest's pair drew swapped in, shown
;;;;   (present-shot path)           the front buffer as a PPM -> 0, or negative

(in-package :present)

(declaim (type u8 *vp-open* *vp-card* *vp-screen*)
         (type u32 *vp-pic-w* *vp-pic-h* *vp-shown-w* *vp-shown-h* *vp-frames* *vp-scale*)
         (type u64 *vp-lfb-words* *vp-reads*))
(defparameter *vp-open* 0)
(defparameter *vp-card* 0)                 ; 1 the card, 0 the reference
(defparameter *vp-screen* 0)               ; 1 the platform's screen is open
(defparameter *vp-pic-w* 0)
(defparameter *vp-pic-h* 0)
(defparameter *vp-shown-w* 0)              ; the front buffer's part shown last
(defparameter *vp-shown-h* 0)
(defparameter *vp-frames* 0)
(defparameter *vp-scale* 1)
(defparameter *vp-lfb-words* 0)            ; LFB writes (32 or 16 bits) of pictures and uploads
(defparameter *vp-reads* 0)                ; LFB reads of the screen's read-back

;; the picture a machine puts, #xAABBGGRR, rows packed: at most 1024 x 1024
(defconstant +vp-pic-max+ 1048576)
(declaim (type (simple-array u32 (1048576)) *vp-pic*))
(defvar *vp-pic* (make-array 1048576 :element-type 'u32 :initial-element 0))

(defmacro vp-out (name v)
  "register NAME (a constant) written through the display's VD-OUT"
  `(vd-out (vd-reg-address ,name) (wrap 32 ,v)))

(defmacro vp-command (op &rest values)
  "the byte address of the instruction that makes gfx operation OP with VALUES: VD-OP-PLAN's
   cheapest (src/isa/voodoo/plan.lisp), decided when the presenter is built; a build whose
   model has none stops with the planner's reason"
  (let ((p (apply #'vd-op-plan op values)))
    (unless (getf p :command)
      (error "present (Voodoo): ~A" (getf p :refused)))
    (second (vd-find-register* (string (getf p :command))))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun vd-find-register* (name)
    (isa.voodoo::vd-find-register (isa.voodoo::vd-build-table) name)))

(defmacro rgba-565 (c)
  "#xAABBGGRR as RGB 565"
  `(let ((c ,c))
     (declare (type u32 c))
     (logior (ash (ldb (byte 5 3) c) 11) (ash (ldb (byte 6 10) c) 5) (ldb (byte 5 19) c))))

(defmacro rgb565-rgba (v)
  "a 565 word as #xFFBBGGRR, each channel's high bits repeated below (VD-EXPAND565's)"
  `(let* ((v ,v) (r (ldb (byte 5 11) v)) (g (ldb (byte 6 5) v)) (b (ldb (byte 5 0) v)))
     (declare (type u32 v r g b))
     (logior #xFF000000 (ash (logior (ash b 3) (ash b -2)) 16) (ash (logior (ash g 2) (ash g -4)) 8)
             (logior (ash r 3) (ash r -2)))))

(defun present-open (width height mode)
  "the card (or the reference) as the display, and the platform's screen when there is no card:
   MODE 0 a window if there is a display, 1 a window, 2 offscreen -> 0, or negative"
  (declare (type u32 width height mode) (ignorable width height))
  (when (= *vp-open* 1)
    (return-from present-open 0))
  (setq *vp-card* (if (= (vd-display-use) 1) 1 0))
  ;; with a card the screen is offscreen, for shots only
  (let ((r (host-scr-open +vd-screen-w+ +vd-screen-h+ (if (= *vp-card* 1) 2 (logand mode 3)))))
    (declare (type s32 r))
    (when (and (/= r 0) (= *vp-card* 0))
      (return-from present-open r))
    (setq *vp-screen* (if (= r 0) 1 0)))
  (setq *vp-open* 1 *vp-frames* 0 *vp-shown-w* 0 *vp-shown-h* 0)
  (setf (pr-open *present*) 1 (pr-frames *present*) 0)
  (if (= *vp-card* 1)
      (host-write-string "present: on the Voodoo card (PCI): it drives the monitor")
      (host-write-string "present: no Voodoo card: the reference Voodoo draws in memory, its front buffer read back"))
  (host-newline)
  0)

(defun present-poll ()
  "1 once the window was asked to close"
  (if (= *vp-screen* 1) (if (= (host-scr-poll) 1) 1 0) 0))

(defun present-picture (width height)
  "begin a WIDTH x HEIGHT picture -> 1, or 0 when the presenter is closed or the picture is
   empty or larger than 1024 x 1024"
  (declare (type u32 width height))
  (if (or (= *vp-open* 0) (= width 0) (= height 0) (> width 1024) (> height 1024))
      0
      (progn (setq *vp-pic-w* width *vp-pic-h* height) 1)))

(defmacro present-picture-put (i rgba)
  "pixel I of the picture (rows packed): R in the low byte, alpha in the top"
  `(setf (aref *vp-pic* ,i) (wrap 32 ,rgba)))

(defun present-picture-guest (ea)
  "the picture's pixels from guest memory at EA, R G B A bytes, rows packed"
  (declare (type u32 ea))
  (dotimes (i (* *vp-pic-w* *vp-pic-h*))
    (setf (aref *vp-pic* i) (mem-read 32 (wrap 32 (+ ea (* 4 i))) :le)))
  nil)

(defun vp-scale-for (w h)
  (declare (type u32 w h))
  (if (and (<= (* 2 w) +vd-screen-w+) (<= (* 2 h) +vd-screen-h+)) 2 1))

(defun vp-screen-out (w h)
  "the front buffer's W x H pixels at the top left to the platform's screen (no card): LFB
   reads ([SST1] 5.20: lfbMode's read buffer 0, the front)"
  (declare (type u32 w h))
  (setq *vp-shown-w* (min w +vd-screen-w+) *vp-shown-h* (min h +vd-screen-h+))
  (when (= *vp-screen* 1)
    (when (= *vp-card* 1) (vd-idle))
    (vp-out "lfbMode" (vd-set-field lfbMode read-buffer 0 0))
    (host-scr-begin *vp-shown-w* *vp-shown-h*)
    (let ((i 0))
      (declare (type u32 i))
      (dotimes (y *vp-shown-h*)
        (let ((x 0))
          (declare (type u32 x))
          (loop
            (when (>= x *vp-shown-w*) (return))
            (let ((two (vd-lfb-in (+ +vd-lfb-base+ (ash y 11) (ash x 1)))))
              (declare (type u32 two))
              (host-scr-put i (rgb565-rgba (ldb (byte 16 0) two)))
              (when (< (+ x 1) *vp-shown-w*)
                (host-scr-put (+ i 1) (rgb565-rgba (ldb (byte 16 16) two))))
              (setq *vp-reads* (+ *vp-reads* 1)))
            (setq x (+ x 2) i (+ i 2)))
          (when (logbitp 0 *vp-shown-w*) (setq i (- i 1))))))
    (vd-restore "lfbMode")
    (host-scr-show *vp-shown-w* *vp-shown-h*))
  (setq *vp-frames* (+ *vp-frames* 1))
  (setf (pr-frames *present*) *vp-frames*)
  nil)

(defun present-show ()
  "the picture into the front buffer by LFB writes (RGB 565, at the scale), then to the screen"
  ;; DESIGN QUESTION (report): a picture is the display's scan-out, not a draw, so FULL shows it
  ;; too (the NDS, whose 3D engine has no description for the presenter, and a PS1 24-bit
  ;; display); FULL refusing pictures would leave those machines black
  (when (= *vp-open* 1)
    (let ((w *vp-pic-w*) (h *vp-pic-h*) (s (vp-scale-for *vp-pic-w* *vp-pic-h*)))
      (declare (type u32 w h s))
      (setq *vp-scale* s *vd-scale* s)
      (when (= *vp-card* 1) (vd-fifo-wait 1))
      ;; format 0 (RGB 565), the front buffer, the pipeline bypassed
      (vp-out "lfbMode" (vd-set-field lfbMode write-buffer 0 0))
      (dotimes (y h)
        (let ((x 0))
          (declare (type u32 x))
          (loop
            (when (>= x w) (return))
            (let ((at (+ (* y w) x)))
              (declare (type u32 at))
              (vd-display-put2 x y (rgba-565 (aref *vp-pic* at))
                               (if (< (+ x 1) w) (rgba-565 (aref *vp-pic* (+ at 1))) 0)))
            (setq *vp-lfb-words* (+ *vp-lfb-words* (* s s)))
            (setq x (+ x 2)))))
      (vd-restore "lfbMode")
      (vp-screen-out (* s w) (* s h))))
  nil)

(defun present-show-drawn (w h)
  "the back buffer, which a guest GPU's pair drew, shown: swapped in
   (swapbufferCMD), its W x H at the top left then to the screen. The buffers are named front
   and back relative to the swap ([SST1] 5.20, 5.24), so pictures keep going to the front"
  (declare (type u32 w h))
  (when (= *vp-open* 1)
    (vd-display-swap)
    (vp-screen-out w h))
  nil)

(defun vp-black (buffer w h)
  "W x H pixels of BUFFER (0 front, 1 back) black: the gfx CLEAR op's plan, fastfill; the
   registers it borrows written back"
  (declare (type u32 buffer w h))
  (when (= *vp-card* 1) (vd-fifo-wait 8))
  (vp-out "clipLeftRight" w)
  (vp-out "clipLowYHighY" h)
  (vp-out "color1" 0)
  (vp-out "fbzMode" (vd-set-field fbzMode rgb-write (vd-set-field fbzMode draw-buffer 0 buffer) 1))
  (vd-out (vp-command clear :aspects 1) 0)
  (vd-restore "fbzMode")
  (vd-restore "color1")
  (vd-restore "clipLeftRight")
  (vd-restore "clipLowYHighY")
  nil)

(defun present-show-black ()
  "the front buffer black (a display turned off), shown"
  (when (= *vp-open* 1)
    (vp-black 0 +vd-screen-w+ +vd-screen-h+)
    (vp-screen-out (if (= *vp-shown-w* 0) +vd-screen-w+ *vp-shown-w*)
                   (if (= *vp-shown-h* 0) +vd-screen-h+ *vp-shown-h*)))
  nil)

(defun present-shot (path)
  "the front buffer's shown part as a PPM file at PATH -> 0, or negative"
  (declare (type string path))
  (cond ((= *vp-open* 0) -1)
        ((= *vp-screen* 0) -2)
        (t
         ;; with a card the screen has not seen the pictures: read the front buffer now
         (when (= *vp-card* 1)
           (vp-screen-out (if (= *vp-shown-w* 0) +vd-screen-w+ *vp-shown-w*)
                          (if (= *vp-shown-h* 0) +vd-screen-h+ *vp-shown-h*)))
         (if (= (host-scr-dump path) 0) 0 -2))))

;; a guest GPU's pair's counts at the end of the run: a machine whose pair counts defines it again:
;; no direct calls
(declaim (notinline present-pair-summary))
(defun present-pair-summary ()
  "the counts of a guest GPU's pair with the card, said when the presenter closes; here none"
  nil)

(defun present-close ()
  "the summary; the monitor back to the VGA card; the screen closed"
  (when (= *vp-open* 1)
    (host-write-string "present: Voodoo: ") (host-write-udec *vp-frames*)
    (host-write-string " frames shown, ") (host-write-udec *vp-lfb-words*)
    (host-write-string " LFB writes of pictures, ") (host-write-udec *vp-reads*)
    (host-write-string " LFB reads to the screen")
    (host-newline)
    (vp-raster-summary)
    (present-pair-summary)
    (when (= *vp-card* 1) (vd-display-close))
    (when (= *vp-screen* 1) (host-scr-close))
    (setq *vp-open* 0 *vp-screen* 0)
    (setf (pr-open *present*) 0))
  nil)
