;;;; pixel.lisp - the picture of the Atari ST Shifter: planar low/medium/high resolution scanout.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 640 x 400 output from 200 active scanlines, each latching 80 big-endian 16-bit DMA words
;;;; (160 bytes/line) into DMA[y*80..y*80+79]:
;;;;   mode 0: 320 x 200, 4 interleaved bitplanes (16 colours), doubled 2 x 2
;;;;   mode 1: 640 x 200, 2 interleaved bitplanes (4 colours), doubled 1 x 2
;;;;   mode 2: 640 x 400, 1 bitplane monochrome (2 rows of 40 words per active scanline),
;;;;           polarity from palette[0] bit 0 (r[1])
;;;; Colours 0..15 hold the 16 ST palette RGB entries; 16 is black and 17 is white for mono mode.

(in-package :isa.stshifter)

(deflayers picture
  "the picture of the Atari ST Shifter: 4-plane low, 2-plane medium and 1-plane monochrome modes"
  (:size 640 400)
  (:memory dma 16384 16)
  (:chip r 2 8)
  (:colours 32)
  (:let (mode (r 0))
        (inv (= (r 1) 1)))
  (:backdrop 16)
  (:layer low
    (:when (= mode 0))
    (:let (px (ash x -1))
          (grp (ash px -4))
          (bit (- 15 (logand px 15)))
          (base (+ (* (ash y -1) 80) (* grp 4)))
          (p0 (dma base))
          (p1 (dma (+ base 1)))
          (p2 (dma (+ base 2)))
          (p3 (dma (+ base 3))))
    (:shows t)
    (:colour (logior (logand (ash p0 (- bit)) 1)
                     (ash (logand (ash p1 (- bit)) 1) 1)
                     (ash (logand (ash p2 (- bit)) 1) 2)
                     (ash (logand (ash p3 (- bit)) 1) 3)))
    (:rank 1))
  (:layer med
    (:when (= mode 1))
    (:let (grp (ash x -4))
          (bit (- 15 (logand x 15)))
          (base (+ (* (ash y -1) 80) (* grp 2)))
          (p0 (dma base))
          (p1 (dma (+ base 1))))
    (:shows t)
    (:colour (logior (logand (ash p0 (- bit)) 1)
                     (ash (logand (ash p1 (- bit)) 1) 1)))
    (:rank 1))
  (:layer mono
    (:when (>= mode 2))
    (:let (grp (ash x -4))
          (bit (- 15 (logand x 15)))
          (w (dma (+ (* y 40) grp)))
          (on (logbitp bit w)))
    (:shows t)
    (:colour (if on (if inv 17 16) (if inv 16 17)))
    (:rank 1)))
