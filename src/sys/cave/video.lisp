;;;; video.lisp - CAVE 320x240, one scrolling tilemap, 256 16x16 sprites & RGB555 palette.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cave)

(declaim (type (simple-array u16 (16)) *vid-regs*))
(defparameter *vid-regs* (make-array 16 :element-type 'u16 :initial-element 0))

(defun cave-video-reset ()
  (dotimes (i 16) (setf (aref *vid-regs* i) 0))
  (dotimes (i #x10000) (mem-write 8 (+ +palram+ i) 0))
  (dotimes (i #x8000) (mem-write 8 (+ +tmap+ i) 0))
  (dotimes (i #x10000) (mem-write 8 (+ +sprram+ i) 0))
  nil)

(defun cave-pal-rgb (idx)
  "convert 15-bit GRB555 big-endian palette entry IDX (0..16383) to 24-bit 00RRGGBB"
  (declare (type u16 idx))
  (let* ((off (* (logand idx #x3FFF) 2))
         (w (logior (ash (mem-read 8 (+ +palram+ off)) 8)
                    (mem-read 8 (+ +palram+ off 1))))
         (r (ash (logand (ash w -10) #x1F) 3))
         (g (ash (logand (ash w -5) #x1F) 3))
         (b (ash (logand w #x1F) 3)))
    (declare (type u32 off r g b) (type u16 w))
    (logior (ash (logior r (ash r -5)) 16)
            (ash (logior g (ash g -5)) 8)
            (logior b (ash b -5)))))

(defun cave-tmap-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #xFFFE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +tmap+ a)) 8)
            (mem-read 8 (+ +tmap+ a 1)))))

(defun cave-spr-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #x0FFE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +sprram+ a)) 8)
            (mem-read 8 (+ +sprram+ a 1)))))

;; the picture is ISA.CAVEVID:PICTURE (src/isa/cavevid)
(define-layer-rows cave-vid isa.cavevid:picture
  (tmap i (cave-tmap-rd16 (* i 2)))
  (tchr i (mem-read 8 (+ +tchr+ i)))
  (schr i (mem-read 8 (+ +schr+ i)))
  (sprram i (cave-spr-rd16 (* i 2)))
  (r i (aref *vid-regs* i))
  (colours i (cave-pal-rgb (logand i #x3FFF))))

(defun cave-video-render ()
  (dotimes (y +screen-h+) (cave-vid-line y))
  nil)

(defun cave-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (cave-vid-pixel x y)
      0))
