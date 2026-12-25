;;;; picture.lisp - the 224x256 portrait picture of the TKG4 arcade board.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 28 x 32 visible 8x8 2-bpp tiles (VRAM columns 2..29, banked palette PROM)
;;;; and 128 16x16 2-bpp sprites (higher index in front). Colour table has 512
;;;; entries: 0..255 are the RGB palette PROM, and 256 is the black backdrop.

(in-package :isa.dkvid)

(deflayers picture
  "TKG4 arcade board picture: 28x32 8x8 tilemap and 128 16x16 sprites, 256-entry RGB PROM"
  (:size 224 256)
  (:memory vram 1024 8)
  (:memory tilechr 4096 8)
  (:memory sprchr 8192 8)
  (:chip oam 512 8)
  (:chip reg 1 8)
  (:colours 512)
  (:cells tile tilechr (8 8) 2
    (+ (* 128 cell) (* 64 plane) (* 8 row) (- 7 column)))
  (:cells spr sprchr (16 16) 2
    (+ (* 512 cell) (* 256 plane) (* 16 row) (* 8 (ash column -3)) (- 7 (logand column 7))))
  (:backdrop 256)
  (:layer tiles
    (:at x y)
    (:let (tx (ash x -3))
          (ty (ash y -3))
          (code (vram (+ (* ty 32) (+ tx 2))))
          (pal-base (logand (+ (* (logand (reg 0) 3) 64) (* (logand (+ ty tx) 15) 4)) #xFC)))
    (:cell tile code)
    (:shows (/= dot 0))
    (:colour (logior pal-base dot))
    (:rank 2))
  (:sprites sprite (n 128 :last)
    (:let (off (* n 4))
          (sy (oam off))
          (b1 (oam (+ off 1)))
          (b2 (oam (+ off 2)))
          (sx (oam (+ off 3))))
    (:skip (or (= sy 0) (>= sy 240)))
    (:size 16 16)
    (:row (- y sy))
    (:most 128)
    (:left sx)
    (:cell spr (logand b1 #x7F) :flip-x (logbitp 7 b1) :flip-y (logbitp 7 b2))
    (:shows (/= dot 0))
    (:colour (logior (logand (ash (logand b2 #x3F) 2) #xFC) dot))
    (:rank 1)))
