;;;; video.lisp - Sega System 16B 320x224 dual-plane tilemap, hardware sprites & 15-bit palette.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.segas16)

(defun s16-tileram-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #xFFFE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +tileram+ a)) 8)
            (mem-read 8 (+ +tileram+ a 1)))))

(defun s16-sprram-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #x0FFE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +sprram+ a)) 8)
            (mem-read 8 (+ +sprram+ a 1)))))

(defun s16-palram-rd16 (off)
  (declare (type u32 off))
  (let ((a (logand off #x0FFE)))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +palram+ a)) 8)
            (mem-read 8 (+ +palram+ a 1)))))

(defun s16-init-default-gfx ()
  "initialize default 4-bpp 8x8 tiles (0=blank, 1..3=solid colours 1..3) and sprite patterns"
  (dotimes (i 256)
    (mem-write 8 (+ +tilerom+ i) 0)
    (mem-write 8 (+ +sprrom+ i) 0))
  ;; Tile 1 (32 bytes = 8x8 packed 4-bpp): colour 1 everywhere (11h)
  ;; Tile 2: colour 2 everywhere (22h); Tile 3: colour 3 everywhere (33h)
  (dotimes (i 32)
    (mem-write 8 (+ +tilerom+ 32 i) #x11)
    (mem-write 8 (+ +tilerom+ 64 i) #x22)
    (mem-write 8 (+ +tilerom+ 96 i) #x33))
  ;; Sprite ROM at offset 16..143: solid colour 1 (11h), offset 144..271: colour 2 (22h)
  (dotimes (i 128)
    (mem-write 8 (+ +sprrom+ 16 i) #x11)
    (mem-write 8 (+ +sprrom+ 144 i) #x22))
  (setq *tile-size* 128 *spr-size* 272)
  nil)

(defun s16-pal-rgb (pal-idx)
  "decode authentic System 16B 15-bit sBGR555 palette entry (R=12:3..0, G=13:7..4, B=14:11..8) to RGB24"
  (declare (type u16 pal-idx))
  (let* ((w (s16-palram-rd16 (* (logand pal-idx #x7FF) 2)))
         (r5 (logior (ash (logand w #x000F) 1) (if (logbitp 12 w) 1 0)))
         (g5 (logior (ash (logand (ash w -4) #x000F) 1) (if (logbitp 13 w) 1 0)))
         (b5 (logior (ash (logand (ash w -8) #x000F) 1) (if (logbitp 14 w) 1 0)))
         (r (logior (ash r5 3) (ash r5 -2)))
         (g (logior (ash g5 3) (ash g5 -2)))
         (b (logior (ash b5 3) (ash b5 -2))))
    (declare (type u16 w) (type u8 r5 g5 b5 r g b))
    (logior (ash (the u32 r) 16) (ash (the u32 g) 8) b)))

;; the picture is ISA.S16BVID:PICTURE (src/isa/s16bvid)
(define-layer-rows s16-vid isa.s16bvid:picture
  (tileram i (s16-tileram-rd16 (* i 2)))
  (tilerom i (if (< i *tile-size*) (mem-read 8 (+ +tilerom+ i)) 0))
  (sprrom i (if (< i *spr-size*) (mem-read 8 (+ +sprrom+ i)) 0))
  (sprram i (s16-sprram-rd16 (* i 2)))
  (colours i (s16-pal-rgb (logand i #x7FF))))

(defun s16-render-frame ()
  "composite BG tilemap, FG tilemap, and hardware sprites into the 320x224 picture"
  (dotimes (y +screen-h+) (s16-vid-line y))
  nil)

(defun s16-pixel (x y)
  (declare (type u32 x y))
  (if (or (>= x +screen-w+) (>= y +screen-h+))
      0
      (s16-vid-pixel x y)))
