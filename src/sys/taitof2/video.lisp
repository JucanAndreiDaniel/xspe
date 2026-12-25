;;;; video.lisp - Taito F2 TC0100SCN 320x224 tilemaps (BG0/BG1/FG0) & TC0200OBJ 16x16 sprites.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.taitof2)

(declaim (type (simple-array u16 (8)) *scn-ctrl*))
(defparameter *scn-ctrl* (make-array 8 :element-type 'u16 :initial-element 0))

(defun tf2-video-reset ()
  (dotimes (i 8) (setf (aref *scn-ctrl* i) 0))
  (dotimes (i #x2000) (mem-write 8 (+ +palram+ i) 0))
  (dotimes (i #x10000) (mem-write 8 (+ +scnram+ i) 0))
  (dotimes (i #x4000) (mem-write 8 (+ +objram+ i) 0))
  nil)

(defun tf2-pal-rgb (idx)
  "convert 15-bit RGB555 big-endian palette entry IDX (0..4095) to 24-bit 00RRGGBB"
  (declare (type u16 idx))
  (let* ((off (* (logand idx #xFFF) 2))
         (w (logior (ash (mem-read 8 (+ +palram+ off)) 8)
                    (mem-read 8 (+ +palram+ off 1))))
         (r (ash (logand (ash w -10) #x1F) 3))
         (g (ash (logand (ash w -5) #x1F) 3))
         (b (ash (logand w #x1F) 3)))
    (declare (type u32 off r g b) (type u16 w))
    (logior (ash (logior r (ash r -5)) 16)
            (ash (logior g (ash g -5)) 8)
            (logior b (ash b -5)))))

(defun tf2-scn-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #xFFFE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +scnram+ a)) 8)
            (mem-read 8 (+ +scnram+ a 1)))))

(defun tf2-obj-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #x3FFE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +objram+ a)) 8)
            (mem-read 8 (+ +objram+ a 1)))))

;; the picture is ISA.TF2VID:PICTURE (src/isa/tf2vid)
(define-layer-rows tf2-vid isa.tf2vid:picture
  (scnram i (tf2-scn-rd16 (* i 2)))
  (tchr i (mem-read 8 (+ +tchr+ i)))
  (schr i (mem-read 8 (+ +schr+ i)))
  (objram i (tf2-obj-rd16 (* i 2)))
  (ctrl i (aref *scn-ctrl* i))
  (colours i (tf2-pal-rgb (logand i #xFFF))))

(defun tf2-video-render ()
  (dotimes (y +screen-h+) (tf2-vid-line y))
  nil)

(defun tf2-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (tf2-vid-pixel x y)
      0))
