;;;; picture.lisp - CAVE 1st-Gen 320x240 picture: one 64x64 scrolling tilemap and 256 16x16 sprites.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.cavevid)

(deflayers picture
  "CAVE 1st-Gen 320x240 picture: one scrolling 64x64 8x8 4-bpp tilemap and 256 16x16 4-bpp sprites"
  (:size 320 240)
  (:memory tmap 8192 16)
  (:memory tchr 65536 8)
  (:memory schr 65536 8)
  (:chip sprram 2048 16)
  (:chip r 2 16)
  (:colours 16384)
  (:cells tile tchr (8 8) 4 (+ (* 256 cell) (* 32 row) (* 8 (ash column -1)) (* 4 (- 1 (logand column 1))) plane))
  (:cells spr schr (16 16) 4 (+ (* 1024 cell) (* 64 row) (* 8 (ash column -1)) (* 4 (- 1 (logand column 1))) plane))
  (:backdrop 0)
  (:layer bg0
    (:at (logand (+ x (r 0)) #x1FF) (logand (+ y (r 1)) #x1FF))
    (:let (e (* (+ (* (ash py -3) 64) (ash px -3)) 2))
          (attr (tmap e))
          (code (logand (tmap (+ e 1)) #x7FF)))
    (:cell tile code)
    (:shows t)
    (:colour (logior (ash (logand attr #x3FF) 4) dot))
    (:rank 1))
  (:sprites sprite (n 256 :last)
    (:let (attr (sprram (* n 8)))
          (code (sprram (+ (* n 8) 1)))
          (sx   (logand (sprram (+ (* n 8) 2)) #x1FF))
          (sy   (logand (sprram (+ (* n 8) 3)) #x1FF)))
    (:skip (or (= code 0) (>= sx 320)))
    (:size 16 16)
    (:row (- y sy))
    (:left sx)
    (:cell spr (logand code #x1FF) :flip-x (logbitp 14 attr) :flip-y (logbitp 15 attr))
    (:colour (logior (ash (logand attr #x3FF) 4) dot))
    (:rank 0)))
