;;;; picture.lisp - the picture of the Signetics 2637 UVI: 128x208, 8 colours, 16x13/26 tiles, UDGs and 4 sprites.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Memory UVI (1024 bytes): 000h..2FFh is UVI RAM (rows 0..12 at 000h, sprite Y/X at 0F0h, UDGs 0..7 at 180h,
;;;; rows 13..25 at 200h); 300h..3FFh is the 32-glyph 8x8 internal font. Chip registers r 0..2 are 18F8h, 18F9h, 18FDh.

(in-package :isa.s2637)

(deflayers picture
  "the picture of the Signetics 2637 UVI: 128x208, 8 colours, tile/UDG grid and 4 sprites"
  (:size 128 208)
  (:memory uvi 1024 8)
  (:chip r 3 8)
  (:colours 8)
  (:let (hi-res (logbitp 7 (r 0)))
        (bg (logand (r 0) 7))
        (fg (logand (r 1) 7))
        (spr01 (logand (ash (r 0) -3) 7))
        (spr23 (logand (ash (r 1) -3) 7))
        (dbl-spr (logbitp 1 (r 2))))
  (:backdrop bg)
  (:layer tiles
    (:let (trow (if hi-res (ash y -3) (ash y -4)))
          (py (if hi-res (logand y 7) (logand (ash y -1) 7)))
          (base-off (if (< trow 13) (* trow 16) (+ #x200 (* (- trow 13) 16))))
          (code (uvi (+ base-off (ash x -3))))
          (bits (uvi (if (logbitp 6 code)
                         (+ #x180 (ash (logand code 7) 3) py)
                         (+ #x300 (ash (logand code #x1F) 3) py))))
          (c-fg (if (logbitp 7 code) (logand (ash code -4) 7) fg)))
    (:shows (logbitp (- 7 (logand x 7)) bits))
    (:colour c-fg)
    (:rank 2))
  (:sprites sprite (s 4 :last)
    (:let (sy (uvi (+ #xF0 (ash s 1))))
          (sx (uvi (+ #xF1 (ash s 1)))))
    (:skip (or (>= sy 208) (>= sx 128)))
    (:size 8 (if dbl-spr 16 8))
    (:row (- y sy))
    (:left sx)
    (:let (gy (if dbl-spr (ash row -1) row))
          (bits (uvi (+ #x180 (ash s 3) gy))))
    (:dot (if (logbitp (- 7 across) bits) 1 0))
    (:shows (= dot 1))
    (:colour (if (< s 2) spr01 spr23))
    (:rank 1)))
