;;;; video.lisp - Toaplan 1 320x240 4-layer scrolling tilemaps, 128 sprites & 1024-colour palette.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.toaplan1)

(declaim (type (simple-array u16 (16)) *vid-regs*)) ; scroll X/Y for 4 layers + control
(defparameter *vid-regs* (make-array 16 :element-type 'u16 :initial-element 0))

(defun tp1-video-reset ()
  (dotimes (i 16) (setf (aref *vid-regs* i) 0))
  (dotimes (i #x0800) (mem-write 8 (+ +palram+ i) 0))
  (dotimes (i #x10000) (mem-write 8 (+ +tmap+ i) 0))
  (dotimes (i #x0800) (mem-write 8 (+ +sprram+ i) 0))
  nil)

(defun tp1-pal-rgb (idx)
  "convert 15-bit RGB555 big-endian palette entry IDX (0..1023) to 24-bit 00RRGGBB"
  (declare (type u16 idx))
  (let* ((off (* (logand idx #x3FF) 2))
         (w (logior (ash (mem-read 8 (+ +palram+ off)) 8)
                    (mem-read 8 (+ +palram+ off 1))))
         (r (ash (logand (ash w -10) #x1F) 3))
         (g (ash (logand (ash w -5) #x1F) 3))
         (b (ash (logand w #x1F) 3)))
    (declare (type u32 off r g b) (type u16 w))
    (logior (ash (logior r (ash r -5)) 16)
            (ash (logior g (ash g -5)) 8)
            (logior b (ash b -5)))))

(defun tp1-tmap-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #xFFFE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +tmap+ a)) 8)
            (mem-read 8 (+ +tmap+ a 1)))))

(defun tp1-spr-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #x07FE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +sprram+ a)) 8)
            (mem-read 8 (+ +sprram+ a 1)))))

;; the picture is ISA.TP1VID:PICTURE (src/isa/tp1vid)
(define-layer-rows tp1-vid isa.tp1vid:picture
  (tmap i (tp1-tmap-rd16 (* i 2)))
  (tchr i (mem-read 8 (+ +tchr+ i)))
  (schr i (mem-read 8 (+ +schr+ i)))
  (sprram i (tp1-spr-rd16 (* i 2)))
  (r i (aref *vid-regs* i))
  (colours i (tp1-pal-rgb (logand i #x3FF))))

(defun tp1-video-render ()
  (dotimes (y +screen-h+) (tp1-vid-line y))
  nil)

(defun tp1-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (tp1-vid-pixel x y)
      0))
