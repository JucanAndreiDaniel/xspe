;;;; picture.lisp - the 224x256 portrait picture of the Galaxian-class arcade board.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Four layers in order: scrolled 17-bit LFSR starfield, 28-column scrolled 8x8
;;;; 2-bpp tilemap, 8 16x16 2-bpp sprites (higher index in front), and 8 1x3
;;;; bullets/shells (higher index in front). Colour table (128 entries):
;;;;   0..31  BBGGGRRR colour PROM
;;;;   32..95 64-colour LFSR starfield palette
;;;;   96     black backdrop
;;;;   97     white bullet (slots 0..6)
;;;;   98     yellow shell (slot 7)

(in-package :isa.galvid)

(deflayers picture
  "Galaxian-class arcade board picture: starfield, column-scrolled tiles, 8 sprites and 8 bullets"
  (:size 224 256)
  (:memory vram 1024 8)
  (:memory objram 256 8)
  (:memory tilechr 4096 8)
  (:memory sprchr 4096 8)
  (:memory stars 65536 8)
  (:chip reg 2 8)
  (:colours 128)
  (:cells tile tilechr (8 8) 2
    (+ (* 128 cell) (* 64 plane) (* 8 row) (- 7 column)))
  (:cells spr sprchr (16 16) 2
    (+ (* 512 cell) (* 256 plane) (* 16 row) (* 8 (ash column -3)) (- 7 (logand column 7))))
  (:backdrop 96)
  (:layer starfield
    (:when (= (reg 0) 1))
    (:at x (logand (- y (reg 1)) #xFF))
    (:let (s (stars (logior (ash py 8) px))))
    (:shows (/= s 0))
    (:colour (+ 32 (logand (- s 1) 63)))
    (:rank 4))
  (:layer tiles
    (:let (tx (ash x -3))
          (vcol (+ tx 2))
          (scry (objram (* vcol 2)))
          (pal (logand (objram (+ (* vcol 2) 1)) 7))
          (wy (logand (+ y scry) #xFF)))
    (:at x wy)
    (:let (code (vram (+ (* (ash py -3) 32) vcol))))
    (:cell tile code)
    (:shows (/= dot 0))
    (:colour (logior (ash pal 2) dot))
    (:rank 3))
  (:sprites sprite (n 8 :last)
    (:let (off (+ #x40 (* n 4)))
          (sy (objram off))
          (b1 (objram (+ off 1)))
          (b2 (objram (+ off 2)))
          (sx (objram (+ off 3))))
    (:skip (or (= sy 0) (>= sy 248) (>= sx 224)))
    (:size 16 16)
    (:row (- y sy))
    (:most 8)
    (:left sx)
    (:cell spr (logand b1 #x3F) :flip-x (logbitp 6 b1) :flip-y (logbitp 7 b1))
    (:shows (/= dot 0))
    (:colour (logior (ash (logand b2 7) 2) dot))
    (:rank 2))
  (:sprites bullet (n 8 :last)
    (:let (off (+ #x60 (* n 4)))
          (my (objram (+ off 1)))
          (mx (objram (+ off 3))))
    (:skip (or (= my 0) (>= my 253) (>= mx 224)))
    (:size 1 3)
    (:row (- y my))
    (:most 8)
    (:left mx)
    (:dot 1)
    (:shows t)
    (:colour (if (= n 7) 98 97))
    (:rank 1)))
