;;;; video.lisp - Williams 6809 304x256 4-bpp bitmap, BBGGGRRR palette, and SC2 DMA blitter.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Video RAM layout: 152 columns (X = 0..303, 2 pixels/byte: high nibble = even X,
;;;; low nibble = odd X) x 256 rows (Y = 0..255), addressed column-major at
;;;; (x_byte << 8) | y in 0000h..97FFh.
;;;;
;;;; Palette RAM (C000h..C00Fh): 16 entries in Williams BBGGGRRR 8-bit DAC format.

(in-package :sys.williams)

(declaim (type (simple-array u8 (16)) *pal-raw*)
         (type (simple-array u32 (16)) *pal-rgb*)
         (type (simple-array u8 (8)) *blit-reg*))

(defparameter *pal-raw* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *pal-rgb* (make-array 16 :element-type 'u32 :initial-element 0))
(defparameter *blit-reg* (make-array 8 :element-type 'u8 :initial-element 0))

(defun wms-expand-3 (v)
  (declare (type u8 v))
  (logior (ash v 5) (ash v 2) (ash v -1)))

(defun wms-expand-2 (v)
  (declare (type u8 v))
  (logior (ash v 6) (ash v 4) (ash v 2) v))

(defun wms-pal-write (idx val)
  "write Williams BBGGGRRR palette entry IDX (0..15)"
  (declare (type u8 idx val))
  (let* ((i (logand idx #x0F))
         (r (wms-expand-3 (logand val 7)))
         (g (wms-expand-3 (logand (ash val -3) 7)))
         (b (wms-expand-2 (logand (ash val -6) 3)))
         (rgb (logior (ash r 16) (ash g 8) b)))
    (declare (type u8 i r g b) (type u32 rgb))
    (setf (aref *pal-raw* i) val
          (aref *pal-rgb* i) rgb))
  nil)

(defun wms-pal-rgb (idx)
  (declare (type u8 idx))
  (aref *pal-rgb* (logand idx #x0F)))

(defun wms-video-reset ()
  (dotimes (i 16)
    (setf (aref *pal-raw* i) 0 (aref *pal-rgb* i) 0))
  (dotimes (i 8)
    (setf (aref *blit-reg* i) 0))
  nil)

(defun wms-blit-store (place val)
  "the blitter stores VAL or the solid colour at PLACE of the RAM: one half-byte or both, by its control register"
  (declare (type u32 place) (type u8 val))
  (let* ((ctrl (aref *blit-reg* 0))
         (solid (aref *blit-reg* 1))
         (fg-only (logbitp 3 ctrl))
         (use-solid (logbitp 4 ctrl))
         (no-odd (logbitp 6 ctrl))
         (no-even (logbitp 7 ctrl))
         (src-hi (logand val #xF0))
         (src-lo (logand val #x0F))
         (out-hi (if use-solid (logand solid #xF0) src-hi))
         (out-lo (if use-solid (logand solid #x0F) src-lo))
         (cur (mem-read 8 place))
         (nhi (if (or no-even (and fg-only (= src-hi 0))) (logand cur #xF0) out-hi))
         (nlo (if (or no-odd  (and fg-only (= src-lo 0))) (logand cur #x0F) out-lo)))
    (declare (type u8 ctrl solid src-hi src-lo out-hi out-lo cur nhi nlo))
    (mem-write 8 place (logior nhi nlo)))
  nil)

(defun wms-blitter-run (ctrl)
  "execute Williams SC2 DMA blitter transfer triggered by write to CA00h"
  (declare (type u8 ctrl))
  (setf (aref *blit-reg* 0) ctrl)
  (setq *blit-count* (wrap 64 (+ *blit-count* 1)))
  (let* ((src0 (logior (ash (aref *blit-reg* 2) 8) (aref *blit-reg* 3)))
         (dst0 (logior (ash (aref *blit-reg* 4) 8) (aref *blit-reg* 5)))
         (w0 (aref *blit-reg* 6))
         (h0 (aref *blit-reg* 7))
         (w (if (= w0 0) 256 w0))
         (h (if (= h0 0) 256 h0))
         (src-s256 (logbitp 0 ctrl))
         (dst-s256 (logbitp 1 ctrl))
         (shift-p  (logbitp 5 ctrl)))
    (declare (type u8 w0 h0) (type u16 src0 dst0) (type u32 w h))
    (dotimes (y h)
      (let ((prev 0))
        (declare (type u8 prev))
        (dotimes (x w)
          (let* ((sa (wrap 16 (if src-s256
                                  (+ src0 (ash x 8) y)
                                  (+ src0 (* y w) x))))
                 (da (wrap 16 (if dst-s256
                                  (+ dst0 (ash x 8) y)
                                  (+ dst0 (* y w) x))))
                 (raw (wms-blit-read8 sa))
                 (v (if shift-p
                        (logior (ash (logand prev #x0F) 4) (ash raw -4))
                        raw)))
            (declare (type u16 sa da) (type u8 raw v))
            (setq prev raw)
            (wms-blit-write8 da v))))))
  nil)

(define-layer-rows wms-pic isa.wmsvid:screen
  (vram i (if (< i #x9800) (mem-read 8 (+ +ram+ i)) 0))
  (colours i (aref *pal-rgb* i)))

(defun wms-latch-picture ()
  "latch 304x256 4-bpp column-major frame for CPU and GPU presentation"
  (dotimes (y +screen-h+) (wms-pic-line y))
  nil)

(defun wms-pixel (x y)
  "24-bit RGB pixel at (X, Y) in 304x256 Williams framebuffer"
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (wms-pic-pixel x y)
      0))
