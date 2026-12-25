;;;; video.lisp - Namco Z80 224x288 8x8 tilemap, 8 16x16 sprites and BBGGGRRR colour PROM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The picture is ISA.PACVID:PICTURE (src/isa/pacvid/picture.lisp), rendered
;;;; through LIB:DEFINE-LAYER-ROWS for both CPU evaluation and GPU rasterization.

(in-package :sys.pacman)

(declaim (type (simple-array u8 (32)) *col-prom*)
         (type (simple-array u8 (256)) *pal-prom*)
         (type (simple-array u8 (16)) *spr-pos*)
         (type u8 *flip-screen*))

(defparameter *col-prom* (make-array 32 :element-type 'u8 :initial-element 0))
(defparameter *pal-prom* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *spr-pos* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *flip-screen* 0)

;; Classic 32-entry BBGGGRRR colour PROM defaults (black, red, pink, cyan, orange, blue, yellow, white...)
(declaim (type (simple-array u8 (32)) *default-col-prom*))
(defparameter *default-col-prom*
  (make-array 32 :element-type 'u8
              :initial-contents '(#x00 #x07 #xD7 #xF0 #x27 #xC0 #x37 #xFF
                                  #x00 #x38 #x1F #xC7 #xE0 #x3F #xB7 #xDE
                                  #x00 #x05 #xA5 #xB0 #x1D #x80 #x2D #xAD
                                  #x00 #x28 #x15 #x85 #x90 #x2A #x6A #x55)))

(defun pac-init-default-gfx ()
  "initialize default BBGGGRRR colour PROM, 64x4 palette LUT and basic tile/sprite patterns"
  (dotimes (i 32)
    (setf (aref *col-prom* i) (aref *default-col-prom* i)))
  (dotimes (p 64)
    (let ((base (* p 4)))
      (declare (type u16 base))
      (setf (aref *pal-prom* base) 0
            (aref *pal-prom* (+ base 1)) (logand (+ (mod p 7) 1) #x1F)
            (aref *pal-prom* (+ base 2)) (logand (+ (mod (+ p 2) 7) 1) #x1F)
            (aref *pal-prom* (+ base 3)) (logand (+ (mod (+ p 4) 7) 1) #x1F))))
  ;; Tile 0 = blank; Tile 1 = solid colour 1; Tile 2 = solid colour 2; Tile 3 = checkerboard 3
  (dotimes (i 4096) (mem-write 8 (+ +tilerom+ i) 0))
  (dotimes (i 16)
    (mem-write 8 (+ +tilerom+ 16 i) #x0F)  ; tile 1: plane0 = 1 -> ci=1
    (mem-write 8 (+ +tilerom+ 32 i) #xF0)  ; tile 2: plane1 = 1 -> ci=2
    (mem-write 8 (+ +tilerom+ 48 i) #xFF)) ; tile 3: both planes -> ci=3
  ;; Sprite 0 = solid colour 1; Sprite 1 = solid colour 2; Sprite 2 = solid colour 3
  (dotimes (i 4096) (mem-write 8 (+ +sprrom+ i) 0))
  (dotimes (i 64)
    (mem-write 8 (+ +sprrom+ i) #x0F)
    (mem-write 8 (+ +sprrom+ 64 i) #xF0)
    (mem-write 8 (+ +sprrom+ 128 i) #xFF))
  nil)

(defun pac-color-rgb (col-idx)
  "decode 8-bit BBGGGRRR colour PROM entry to 24-bit 0xRRGGBB"
  (declare (type u8 col-idx))
  (let* ((raw (aref *col-prom* (logand col-idx #x1F)))
         (r (ash (* (logand raw 7) 255) -3))
         (g (ash (* (logand (ash raw -3) 7) 255) -3))
         (b (* (logand (ash raw -6) 3) 85)))
    (declare (type u8 raw) (type u32 r g b))
    (logior (ash (min r 255) 16) (ash (min g 255) 8) (min b 255))))

(defun pac-vram-offset (tx ty)
  "authentic Namco 28x36 portrait VRAM offset (000h..3FFh) for tile column TX (0..27), row TY (0..35)"
  (declare (type u16 tx ty))
  (cond
    ((< ty 2)
     (logand (+ #x3C2 (- 27 tx) (* ty 32)) #x3FF))
    ((< ty 34)
     (logand (+ #x040 (* (- 27 tx) 32) (- ty 2)) #x3FF))
    (t
     (logand (+ #x002 (- 27 tx) (* (- ty 34) 32)) #x3FF))))

(define-layer-rows pac-pic isa.pacvid:picture
  (vram i (mem-read 8 (+ +vram+ i)) :page 256)
  (cram i (mem-read 8 (+ +cram+ i)) :page 256)
  (tilerom i (mem-read 8 (+ +tilerom+ i)))
  (sprrom i (mem-read 8 (+ +sprrom+ i)))
  (oam i (mem-read 8 (+ +ram+ #x3F0 i)))
  (pos i (aref *spr-pos* i))
  (colours i (pac-color-rgb (aref *pal-prom* i))))

(defun pac-render-frame ()
  "latch 224x288 portrait frame at VBlank for CPU and GPU presentation"
  (dotimes (y +screen-h+) (pac-pic-line y))
  nil)

(defun pac-pixel (x y)
  (declare (type u32 x y))
  (if (or (>= x +screen-w+) (>= y +screen-h+))
      0
      (pac-pic-pixel x y)))
