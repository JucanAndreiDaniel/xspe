;;;; picture.lisp - the 224x288 portrait picture of the Namco Z80 arcade board.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 28 x 36 8x8 2-bpp tiles in portrait strip/column VRAM (4000h-43FFh tiles,
;;;; 4400h-47FFh palettes) and 8 hardware 16x16 2-bpp sprites (sprite 0 in front)
;;;; through a 64x4 palette LUT into 256 resolved RGB colours.

(in-package :isa.pacvid)

(deflayers picture
  "Namco Z80 arcade board picture: 28x36 8x8 tilemap and 8 16x16 sprites, 256 colours"
  (:size 224 288)
  (:memory vram 1024 8)
  (:memory cram 1024 8)
  (:memory tilerom 4096 8)
  (:memory sprrom 4096 8)
  (:chip oam 16 8)
  (:chip pos 16 8)
  (:colours 256)
  ;; 2-bpp 8x8 tile: bottom half (row 4..7) in bytes 0..7, top half (row 0..3) in bytes 8..15,
  ;; columns right-to-left (7 - column), low nibble = plane 0, high nibble = plane 1.
  (:cells tile tilerom (8 8) 2
    (+ (* 128 cell) (* 64 (logxor (ash row -2) 1)) (* 8 (- 7 column)) (* 4 plane) (logand row 3)))
  ;; 2-bpp 16x16 sprite: left half (column 0..7) at +32 bytes, 4-row strips ordered (1 2 3 0).
  (:cells spr sprrom (16 16) 2
    (+ (* 512 cell) (* 256 (logxor (ash column -3) 1))
       (* 64 (logand (+ (ash row -2) 1) 3)) (* 8 (- 7 (logand column 7)))
       (* 4 plane) (logand row 3)))
  (:backdrop 0)
  (:layer tiles
    (:at x y)
    (:let (tx (ash x -3))
          (ty (ash y -3))
          (voff (if (< ty 2)
                    (logand (+ #x3C2 (- 27 tx) (* ty 32)) #x3FF)
                    (if (< ty 34)
                        (logand (+ #x040 (* (- 27 tx) 32) (- ty 2)) #x3FF)
                        (logand (+ #x002 (- 27 tx) (* (- ty 34) 32)) #x3FF))))
          (pal (logand (cram voff) #x3F)))
    (:cell tile (vram voff))
    (:shows t)
    (:colour (logand (+ (* pal 4) dot) #xFF))
    (:rank 2))
  (:sprites sprite (n 8)
    (:let (attr (oam (* n 2)))
          (pal (logand (oam (+ (* n 2) 1)) #x3F))
          (raw-x (pos (* n 2)))
          (raw-y (pos (+ (* n 2) 1))))
    (:skip (or (= raw-x 0) (= raw-y 0)))
    (:size 16 16)
    (:row (- y (- 272 raw-y)))
    (:most 8)
    (:left (- 240 raw-x))
    (:cell spr (ash attr -2) :flip-x (logbitp 1 attr) :flip-y (logbitp 0 attr))
    (:shows (/= dot 0))
    (:colour (logand (+ (* pal 4) dot) #xFF))
    (:rank 1)))
