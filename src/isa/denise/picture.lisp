;;;; picture.lisp - the picture of OCS Denise: 320x256, up to five bitplanes in 1 MiB Chip RAM, 32 colours.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each active PAL scanline carries the active bitplane count (r 0, 0..6; up to five planes index the 32-entry
;;;; colour table) and the five 20-bit Chip RAM bitplane pointers (r 1..5). With 0 planes the line shows colour 0.

(in-package :isa.denise)

(deflayers picture
  "the picture of OCS Denise: up to five bitplanes in 1 MiB Chip RAM and 32 colours"
  (:size 320 256)
  (:memory chip 1048576 8)
  (:chip r 6 32)
  (:colours 32)
  (:let (bpu (logand (r 0) 7))
        (p0 (logand (r 1) #xFFFFF))
        (p1 (logand (r 2) #xFFFFF))
        (p2 (logand (r 3) #xFFFFF))
        (p3 (logand (r 4) #xFFFFF))
        (p4 (logand (r 5) #xFFFFF)))
  (:backdrop 0)
  (:layer bpl1
    (:when (= bpu 1))
    (:let (bx (ash x -3)) (sh (- 7 (logand x 7)))
          (b0 (logand (ash (chip (+ p0 bx)) (- sh)) 1)))
    (:shows t) (:colour b0) (:rank 1))
  (:layer bpl2
    (:when (= bpu 2))
    (:let (bx (ash x -3)) (sh (- 7 (logand x 7)))
          (b0 (logand (ash (chip (+ p0 bx)) (- sh)) 1))
          (b1 (logand (ash (chip (+ p1 bx)) (- sh)) 1)))
    (:shows t) (:colour (logior b0 (ash b1 1))) (:rank 1))
  (:layer bpl3
    (:when (= bpu 3))
    (:let (bx (ash x -3)) (sh (- 7 (logand x 7)))
          (b0 (logand (ash (chip (+ p0 bx)) (- sh)) 1))
          (b1 (logand (ash (chip (+ p1 bx)) (- sh)) 1))
          (b2 (logand (ash (chip (+ p2 bx)) (- sh)) 1)))
    (:shows t) (:colour (logior b0 (ash b1 1) (ash b2 2))) (:rank 1))
  (:layer bpl4
    (:when (= bpu 4))
    (:let (bx (ash x -3)) (sh (- 7 (logand x 7)))
          (b0 (logand (ash (chip (+ p0 bx)) (- sh)) 1))
          (b1 (logand (ash (chip (+ p1 bx)) (- sh)) 1))
          (b2 (logand (ash (chip (+ p2 bx)) (- sh)) 1))
          (b3 (logand (ash (chip (+ p3 bx)) (- sh)) 1)))
    (:shows t) (:colour (logior b0 (ash b1 1) (ash b2 2) (ash b3 3))) (:rank 1))
  (:layer bpl5
    (:when (>= bpu 5))
    (:let (bx (ash x -3)) (sh (- 7 (logand x 7)))
          (b0 (logand (ash (chip (+ p0 bx)) (- sh)) 1))
          (b1 (logand (ash (chip (+ p1 bx)) (- sh)) 1))
          (b2 (logand (ash (chip (+ p2 bx)) (- sh)) 1))
          (b3 (logand (ash (chip (+ p3 bx)) (- sh)) 1))
          (b4 (logand (ash (chip (+ p4 bx)) (- sh)) 1)))
    (:shows t) (:colour (logior b0 (ash b1 1) (ash b2 2) (ash b3 3) (ash b4 4))) (:rank 1)))
