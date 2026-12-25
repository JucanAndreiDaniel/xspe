;;;; video.lisp - Galaxian 224x256 portrait video: LFSR starfield, column-scroll tilemap, 8 sprites, 8 bullets.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The picture is ISA.GALVID:PICTURE (src/isa/galvid/picture.lisp), rendered
;;;; through LIB:DEFINE-LAYER-ROWS for both CPU evaluation and GPU rasterization.

(in-package :sys.galaxian)

(declaim (type (simple-array u8 (65536)) *gx-stars*)
         (type u64 *gx-stars-ready*))
(defvar *gx-stars* (make-array 65536 :element-type 'u8 :initial-element 0))
(defparameter *gx-stars-ready* 0)
(define-run-variables *gx-stars* *gx-stars-ready*)

(defun gx-stars-init ()
  "precompute the 252-star 17-bit LFSR table indexed by un-scrolled (y << 8) | x"
  (dotimes (i 65536) (setf (aref *gx-stars* i) 0))
  (let ((lfsr #x15A3B))
    (declare (type u32 lfsr))
    (dotimes (i 252)
      (let ((fb (logand (logxor (ash lfsr -16) (ash lfsr -13)) 1)))
        (declare (type u32 fb))
        (setq lfsr (logand (logior (ash lfsr 1) fb) #x1FFFF)))
      (let* ((sx (mod (logand lfsr #xFF) +screen-w+))
             (sy (logand (ash lfsr -8) #xFF))
             (ci (+ 1 (logand lfsr #x3F))))
        (declare (type u32 sx sy) (type u8 ci))
        (setf (aref *gx-stars* (logior (ash sy 8) sx)) ci))))
  (setq *gx-stars-ready* 1)
  nil)

(defun gx-pal-init ()
  "initialize default 32-entry BBGGGRRR colour PROM"
  (dotimes (i 32)
    (let ((v (case (logand i 3)
               (0 #x00)
               (1 #x07) ; red
               (2 #x38) ; green
               (t #xFF)))) ; white
      (mem-write 8 (+ +pal-prom+ i) v)))
  nil)

(defun gx-prom-rgb (idx)
  "decode BBGGGRRR PROM byte at IDX (0..31) into 24-bit 00RRGGBB"
  (declare (type u8 idx))
  (let* ((v (mem-read 8 (+ +pal-prom+ (logand idx #x1F))))
         (r3 (logand v 7))
         (g3 (logand (ash v -3) 7))
         (b2 (logand (ash v -6) 3))
         (r (logior (ash r3 5) (ash r3 2) (ash r3 -1)))
         (g (logior (ash g3 5) (ash g3 2) (ash g3 -1)))
         (b (logior (ash b2 6) (ash b2 4) (ash b2 2) b2)))
    (declare (type u8 v r3 g3 b2) (type u32 r g b))
    (logior (ash r 16) (ash g 8) b)))

(defun gx-colour-rgb (idx)
  "resolve Galaxian colour table entry IDX: 0..31 PROM, 32..95 star RGB, 96 black, 97 white bullet, 98 yellow shell"
  (declare (type u32 idx))
  (cond
    ((< idx 32) (gx-prom-rgb (logand idx #x1F)))
    ((< idx 96)
     (let* ((c (- idx 32))
            (r (* (+ (logand c 3) 1) 63))
            (g (* (+ (logand (ash c -2) 3) 1) 63))
            (b (* (+ (logand (ash c -4) 3) 1) 63)))
       (declare (type u32 c r g b))
       (logior (ash r 16) (ash g 8) b)))
    ((= idx 97) #xFFFFFF)
    ((= idx 98) #xFFFF00)
    (t 0)))

(defun gx-video-reset ()
  (when (= *gx-stars-ready* 0) (gx-stars-init))
  (setq *nmi-en* 0 *stars-on* 0 *star-scroll* 0 *flip-x* 0 *flip-y* 0)
  nil)

(define-layer-rows gx-pic isa.galvid:picture
  (vram i (mem-read 8 (+ +vram+ i)))
  (objram i (mem-read 8 (+ +objram+ i)))
  (tilechr i (mem-read 8 (+ +tile-chr+ i)))
  (sprchr i (mem-read 8 (+ +spr-chr+ i)))
  (stars i (aref *gx-stars* i) :still *gx-stars-ready*)
  (reg i (if (= i 0) *stars-on* *star-scroll*))
  (colours i (gx-colour-rgb i)))

(defun gx-video-render ()
  "latch 224x256 portrait frame for CPU and GPU presentation"
  (when (= *gx-stars-ready* 0) (gx-stars-init))
  (dotimes (y +screen-h+) (gx-pic-line y))
  nil)

(defun gx-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (gx-pic-pixel x y)
      0))
