;;;; picture.lisp - the picture of the HuC6270 VDC and HuC6260 VCE (256x240).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One scrolling 8x8 4-bpp planar background map (32/64/128 x 32/64 BAT in 64 KiB VRAM) and 64 SATB sprites
;;;; (16/32 x 16/32/64, sprite 0 highest priority) over 512 VCE colours (0..255 BG, 256..511 sprites; overscan
;;;; backdrop is colour 256 when BG is off and colour 0 when BG is on).

(in-package :isa.huc6270)

(deflayers picture
  "the HuC6270 VDC and HuC6260 VCE: one 8x8 4-bpp planar background map and 64 SATB sprites, 512 colours"
  (:size 256 240)
  (:memory vram 32768 16)
  (:chip satb 256 16)
  (:chip r 32 16)
  (:colours 512)
  (:let (cr (r 5))
        (bg-on (logbitp 7 cr))
        (sp-on (logbitp 6 cr)))
  (:cells bgtile vram (8 8) 4
    (+ (* 256 cell) (* 128 (ash plane -1)) (* 16 row) (* 8 (logand plane 1)) (- 7 column)))
  (:cells sptile vram (16 16) 4
    (+ (* 1024 cell) (* 256 plane) (* 16 row) (- 15 column)))
  (:backdrop (if bg-on 0 256))
  (:layer bg
    (:when bg-on)
    (:let (mwr (r 9))
          (mw (case (bit-field mwr 4 2) (0 32) (1 64) (t 128)))
          (mh (if (logbitp 6 mwr) 64 32)))
    (:at (logand (+ x (r 7)) (- (* mw 8) 1))
         (logand (+ y (r 8)) (- (* mh 8) 1)))
    (:let (bat (vram (+ (ash px -3) (* (ash py -3) mw))))
          (pal (bit-field bat 12 4))
          (tile (bit-field bat 0 12)))
    (:cell bgtile tile)
    (:colour (logand (+ (* pal 16) dot) #xFF))
    (:rank 2))
  (:sprites sprite (n 64)
    (:when sp-on)
    (:let (sy-raw (logand (satb (* n 4)) #x3FF))
          (sx-raw (logand (satb (+ (* n 4) 1)) #x3FF))
          (pat    (satb (+ (* n 4) 2)))
          (attr   (satb (+ (* n 4) 3)))
          (sy     (- sy-raw 64))
          (sx     (- sx-raw 32))
          (cw     (if (logbitp 8 attr) 32 16))
          (ch     (case (bit-field attr 12 2) (0 16) (1 32) (t 64)))
          (pal    (logand attr #xF)))
    (:size cw ch)
    (:row (- y sy))
    (:left sx)
    (:cell sptile (+ (bit-field pat 1 10) (ash column -4) (* (ash row -4) 2))
           :flip-x (logbitp 11 attr) :flip-y (logbitp 15 attr))
    (:colour (logand (+ 256 (* pal 16) dot) #x1FF))
    (:rank 1)))
