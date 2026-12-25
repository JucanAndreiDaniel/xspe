;;;; pcframe.lisp - the presenter on a PICA200: pictures to the platform's screen, shown, shot.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (docs/plan.md, "Presenters"): picture, show and shot of one host. Wanted: one in vdhosts.lisp.
;;;;
;;;; A build with XSPE_GPU=pica. The PICA is opened once (host.lisp's HOST-PICA-OPEN: a 3DS's
;;;; GPU through the GSP, or none, and then the reference PICA200 of src/isa/pica/raster.lisp
;;;; draws in the presenter's memory, pcraster.lisp). A machine's picture is given to the
;;;; platform's screen (vdhosts.lisp: a window, or offscreen for --shot and --dump-frames) by the
;;;; CPU. NOT DESCRIBED YET (a gap, named in the report): on a 3DS a picture would be copied into
;;;; a colour buffer and given to the screen by the display transfer (HOST-PICA-DISPLAY); here no
;;;; screen of the 3DS exists to check it on.
;;;;
;;;;   (present-open w h mode)       -> 0, or negative (the screen's: -5 a display and no window)
;;;;   (present-picture w h)         -> 1: then PRESENT-PICTURE-PUT each pixel, PRESENT-SHOW
;;;;   (present-show-black)          the screen black
;;;;   (present-shot path)           the last picture as a PPM -> 0, or negative

(in-package :present)

(declaim (type u8 *pc-open* *pc-gpu* *pc-screen*)
         (type u32 *pc-pic-w* *pc-pic-h* *pc-shown-w* *pc-shown-h* *pc-frames*))
(defparameter *pc-open* 0)
(defparameter *pc-gpu* 0)                  ; 1 a PICA through the platform, 0 the reference
(defparameter *pc-screen* 0)
(defparameter *pc-pic-w* 0)
(defparameter *pc-pic-h* 0)
(defparameter *pc-shown-w* 0)
(defparameter *pc-shown-h* 0)
(defparameter *pc-frames* 0)

;; what the run layer reads (*PRESENT*'s open and frames) and the title's functions: vdhosts.lisp's,
;; shared with the Voodoo's and the SGX's presenters

(defconstant +pc-screen-w+ 1024)
(defconstant +pc-screen-h+ 512)
(declaim (type (simple-array u32 (1048576)) *pc-pic*))
(defvar *pc-pic* (make-array 1048576 :element-type 'u32 :initial-element 0))

(defun present-open (width height mode)
  "the PICA (or the reference) and the platform's screen: MODE 0 a window if there is a display, 1 a
   window, 2 offscreen -> 0, or negative"
  (declare (type u32 width height mode) (ignorable width height))
  (when (= *pc-open* 1)
    (return-from present-open 0))
  (setq *pc-gpu* (if (= (host-pica-open) 0) 1 0))
  (let ((r (host-scr-open +pc-screen-w+ +pc-screen-h+ (logand mode 3))))
    (declare (type s32 r))
    (when (/= r 0)
      (return-from present-open r))
    (setq *pc-screen* 1))
  (setq *pc-open* 1 *pc-frames* 0 *pc-shown-w* 0 *pc-shown-h* 0)
  (setf (pr-open *present*) 1 (pr-frames *present*) 0)
  (if (= *pc-gpu* 1)
      (host-write-string "present: on the PICA200 (the GSP)")
      (host-write-string "present: no PICA200: the reference PICA200 draws in memory"))
  (host-newline)
  0)

(defun present-poll ()
  "1 once the window was asked to close"
  (if (= *pc-screen* 1) (if (= (host-scr-poll) 1) 1 0) 0))

(defun present-picture (width height)
  "begin a WIDTH x HEIGHT picture -> 1, or 0 when the presenter is closed or the picture is empty or
   larger than 1024 x 1024"
  (declare (type u32 width height))
  (if (or (= *pc-open* 0) (= width 0) (= height 0) (> width 1024) (> height 1024))
      0
      (progn (setq *pc-pic-w* width *pc-pic-h* height) 1)))

(defmacro present-picture-put (i rgba)
  "pixel I of the picture (rows packed): R in the low byte, alpha in the top"
  `(setf (aref *pc-pic* ,i) (wrap 32 ,rgba)))

(defun present-picture-guest (ea)
  "the picture's pixels from guest memory at EA, R G B A bytes, rows packed"
  (declare (type u32 ea))
  (dotimes (i (* *pc-pic-w* *pc-pic-h*))
    (setf (aref *pc-pic* i) (mem-read 32 (wrap 32 (+ ea (* 4 i))) :le)))
  nil)

(defun pc-screen-out (w h)
  "the screen's W x H pixels shown (HOST-SCR-PUT gave them)"
  (declare (type u32 w h))
  (setq *pc-shown-w* w *pc-shown-h* h)
  (host-scr-show w h)
  (setq *pc-frames* (+ *pc-frames* 1))
  (setf (pr-frames *present*) *pc-frames*)
  nil)

(defun present-show ()
  "the picture to the screen"
  (when (= *pc-open* 1)
    (let ((w (min *pc-pic-w* +pc-screen-w+)) (h (min *pc-pic-h* +pc-screen-h+)))
      (declare (type u32 w h))
      (host-scr-begin w h)
      (dotimes (y h)
        (dotimes (x w)
          (host-scr-put (+ (* y w) x) (aref *pc-pic* (+ (* y *pc-pic-w*) x)))))
      (pc-screen-out w h)))
  nil)

(defun present-show-black ()
  "the screen black (a display turned off), shown"
  (when (= *pc-open* 1)
    (let ((w (if (= *pc-shown-w* 0) 640 *pc-shown-w*)) (h (if (= *pc-shown-h* 0) 480 *pc-shown-h*)))
      (declare (type u32 w h))
      (host-scr-begin w h)
      (dotimes (i (* w h)) (host-scr-put i #xFF000000))
      (pc-screen-out w h)))
  nil)

(defun present-shot (path)
  "the last picture shown as a PPM file at PATH -> 0, or negative"
  (declare (type string path))
  (cond ((= *pc-open* 0) -1)
        ((= *pc-screen* 0) -2)
        (t (if (= (host-scr-dump path) 0) 0 -2))))

(defun present-close ()
  "the summary; the screen and the PICA closed"
  (when (= *pc-open* 1)
    (host-write-string "present: PICA200: ") (host-write-udec *pc-frames*) (host-write-string " frames shown")
    (host-newline)
    (pc-raster-summary)
    (when (= *pc-gpu* 1) (host-pica-close))
    (when (= *pc-screen* 1) (host-scr-close))
    (setq *pc-open* 0 *pc-screen* 0)
    (setf (pr-open *present*) 0))
  nil)
