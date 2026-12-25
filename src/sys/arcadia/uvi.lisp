;;;; uvi.lisp - Signetics 2637 UVI 128x208 8-colour tile, UDG and 4-sprite renderer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.arcadia)

(declaim (type (simple-array u32 (8)) *uvi-pal*)
         (type (simple-array u8 (256)) *uvi-font*))

;; Signetics 2637 8-colour RGB palette (inverted 3-bit BGR: 0=White .. 7=Black)
(defparameter *uvi-pal*
  (make-array 8 :element-type 'u32
              :initial-contents
              '(#xFFFFFF #xFFFF00 #x00FFFF #x00E000
                #xFF00FF #xE00000 #x0000E0 #x000000)))

;; Built-in 8x8 glyph subset (32 glyphs x 8 bytes: 0=blank, 1=solid, 2=checker, 3=frame,
;; 4=stripes, 5..14=digits 0..9, 15..31=letters & symbols)
(defparameter *uvi-font*
  (make-array 256 :element-type 'u8
              :initial-contents
              '(;; 0: blank
                #x00 #x00 #x00 #x00 #x00 #x00 #x00 #x00
                ;; 1: solid block
                #xFF #xFF #xFF #xFF #xFF #xFF #xFF #xFF
                ;; 2: checkerboard
                #xAA #x55 #xAA #x55 #xAA #x55 #xAA #x55
                ;; 3: box frame
                #xFF #x81 #x81 #x81 #x81 #x81 #x81 #xFF
                ;; 4: horizontal bars
                #xFF #x00 #xFF #x00 #xFF #x00 #xFF #x00
                ;; 5: '0'
                #x3C #x66 #x6E #x76 #x66 #x66 #x3C #x00
                ;; 6: '1'
                #x18 #x38 #x18 #x18 #x18 #x18 #x7E #x00
                ;; 7: '2'
                #x3C #x66 #x06 #x1C #x30 #x60 #x7E #x00
                ;; 8: '3'
                #x3C #x66 #x06 #x1C #x06 #x66 #x3C #x00
                ;; 9: '4'
                #x0C #x1C #x3C #x6C #x7E #x0C #x0C #x00
                ;; 10: '5'
                #x7E #x60 #x7C #x06 #x06 #x66 #x3C #x00
                ;; 11: '6'
                #x3C #x60 #x7C #x66 #x66 #x66 #x3C #x00
                ;; 12: '7'
                #x7E #x06 #x0C #x18 #x30 #x30 #x30 #x00
                ;; 13: '8'
                #x3C #x66 #x66 #x3C #x66 #x66 #x3C #x00
                ;; 14: '9'
                #x3C #x66 #x66 #x3E #x06 #x0C #x38 #x00
                ;; 15: 'A'
                #x18 #x3C #x66 #x7E #x66 #x66 #x66 #x00
                ;; 16: 'B'
                #x7C #x66 #x66 #x7C #x66 #x66 #x7C #x00
                ;; 17: 'C'
                #x3C #x66 #x60 #x60 #x60 #x66 #x3C #x00
                ;; 18: 'D'
                #x78 #x6C #x66 #x66 #x66 #x6C #x78 #x00
                ;; 19: 'E'
                #x7E #x60 #x60 #x7C #x60 #x60 #x7E #x00
                ;; 20: 'F'
                #x7E #x60 #x60 #x7C #x60 #x60 #x60 #x00
                ;; 21: diamond
                #x18 #x3C #x7E #xFF #xFF #x7E #x3C #x18
                ;; 22: cross
                #x18 #x18 #x18 #xFF #xFF #x18 #x18 #x18
                ;; 23: diagonal
                #x81 #x42 #x24 #x18 #x18 #x24 #x42 #x81
                ;; 24..31: geometric tiles
                #xF0 #xF0 #xF0 #xF0 #x0F #x0F #x0F #x0F
                #x0F #x0F #x0F #x0F #xF0 #xF0 #xF0 #xF0
                #xFF #xFF #x00 #x00 #x00 #x00 #xFF #xFF
                #xC3 #xC3 #xC3 #xC3 #xC3 #xC3 #xC3 #xC3
                #x3C #x7E #xFF #xFF #xFF #xFF #x7E #x3C
                #x18 #x3C #x7E #x18 #x18 #x18 #x18 #x00
                #x00 #x18 #x18 #x18 #x7E #x3C #x18 #x00
                #xFF #xC3 #xA5 #x99 #x99 #xA5 #xC3 #xFF)))

;; the picture is ISA.S2637:PICTURE (src/isa/s2637); bytes 000h..2FFh are UVI RAM, 300h..3FFh the internal font
(define-layer-rows uvi isa.s2637:picture
  (uvi i (if (< i #x300) (mem-read 8 (+ +uvi-ram+ i)) (aref *uvi-font* (- i #x300))))
  (r i (mem-read 8 (+ +uvi-ram+ (case i (0 #xF8) (1 #xF9) (t #xFD)))))
  (colours i (aref *uvi-pal* i) :still 0))

(defun arc-uvi-reset ()
  nil)

(defun uvi-tile-row (code row)
  "fetch 8-pixel bitmap row (0..7) for tile CODE: bit 6 set -> UDG 0..7 at 1980h-19BFh"
  (declare (type u8 code) (type u32 row))
  (if (/= (logand code #x40) 0)
      (mem-read 8 (+ +uvi-ram+ #x180 (ash (logand code 7) 3) (logand row 7)))
      (aref *uvi-font* (+ (ash (logand code #x1F) 3) (logand row 7)))))

(defun uvi-latch-collision ()
  "compute 4-sprite collision bits against non-background tiles/earlier sprites and latch 18FFh"
  (let* ((r-bg (mem-read 8 (+ +uvi-ram+ #xF8)))
         (r-fg (mem-read 8 (+ +uvi-ram+ #xF9)))
         (r-ctl (mem-read 8 (+ +uvi-ram+ #xFD)))
         (hi-res (/= (logand r-bg #x80) 0))
         (bg (logand r-bg 7))
         (fg (logand r-fg 7))
         (spr01 (logand (ash r-bg -3) 7))
         (spr23 (logand (ash r-fg -3) 7))
         (dbl-spr (/= (logand r-ctl 2) 0))
         (sh (if dbl-spr 16 8))
         (coll 0))
    (declare (type u8 r-bg r-fg r-ctl bg fg spr01 spr23 coll) (type u32 sh))
    (dotimes (s 4)
      (let ((sy (mem-read 8 (+ +uvi-ram+ #xF0 (ash s 1))))
            (sx (mem-read 8 (+ +uvi-ram+ #xF1 (ash s 1)))))
        (declare (type u32 sy sx))
        (when (and (< sy +screen-h+) (< sx +screen-w+))
          (dotimes (dy sh)
            (let ((yy (+ sy dy)))
              (declare (type u32 yy))
              (when (< yy +screen-h+)
                (let* ((gy (if dbl-spr (ash dy -1) dy))
                       (bits (mem-read 8 (+ +uvi-ram+ #x180 (ash s 3) gy))))
                  (declare (type u32 gy) (type u8 bits))
                  (when (/= bits 0)
                    (dotimes (dx 8)
                      (let ((xx (+ sx dx)))
                        (declare (type u32 xx))
                        (when (and (< xx +screen-w+) (logbitp (- 7 dx) bits))
                          (let* ((trow (if hi-res (ash yy -3) (ash yy -4)))
                                 (py (if hi-res (logand yy 7) (logand (ash yy -1) 7)))
                                 (base-off (if (< trow 13) (* trow 16) (+ #x200 (* (- trow 13) 16))))
                                 (code (mem-read 8 (+ +uvi-ram+ base-off (ash xx -3))))
                                 (tbits (uvi-tile-row code py))
                                 (under (if (logbitp (- 7 (logand xx 7)) tbits)
                                            (if (/= (logand code #x80) 0) (logand (ash code -4) 7) fg)
                                            bg)))
                            (declare (type u32 trow py base-off) (type u8 code tbits under))
                            (dotimes (e s)
                              (let ((ey (mem-read 8 (+ +uvi-ram+ #xF0 (ash e 1))))
                                    (ex (mem-read 8 (+ +uvi-ram+ #xF1 (ash e 1)))))
                                (declare (type u32 ey ex))
                                (when (and (< ey +screen-h+) (< ex +screen-w+)
                                           (>= yy ey) (< yy (+ ey sh))
                                           (>= xx ex) (< xx (+ ex 8)))
                                  (let* ((egy (if dbl-spr (ash (- yy ey) -1) (- yy ey)))
                                         (ebits (mem-read 8 (+ +uvi-ram+ #x180 (ash e 3) egy))))
                                    (declare (type u32 egy) (type u8 ebits))
                                    (when (logbitp (- 7 (- xx ex)) ebits)
                                      (setq under (if (< e 2) spr01 spr23)))))))
                            (when (/= under bg)
                              (setq coll (logior coll (ash 1 s))))))))))))))))
    (mem-write 8 (+ +uvi-ram+ #xFF)
               (logior (if (/= *vblank-flag* 0) #x80 0) (logand coll #x0F))))
  nil)

(defun arc-uvi-render ()
  "record 128x208 Signetics 2637 UVI frame (16x13/26 tile grid + 4 UDG sprites) and latch collisions"
  (dotimes (y +screen-h+) (uvi-line y))
  (uvi-latch-collision)
  nil)

(defun arc-uvi-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (uvi-pixel x y)
      0))
