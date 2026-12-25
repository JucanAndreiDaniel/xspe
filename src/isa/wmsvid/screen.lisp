;;;; screen.lisp - the 304x256 4-bpp column-major picture of the Williams 6809 arcade board.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 152 byte columns (X = 0..303, high nibble = even X, low nibble = odd X) by
;;;; 256 rows (Y = 0..255), addressed column-major at (x_byte << 8) | y, mapped
;;;; through a 16-entry BBGGGRRR palette.

(in-package :isa.wmsvid)

(deflayers screen
  "Williams 6809 arcade board picture: 304x256 4-bpp column-major bitmap, 16 colours"
  (:size 304 256)
  (:memory vram 65536 8)
  (:colours 16)
  (:backdrop 0)
  (:layer bitmap
    (:let (b (vram (logior (ash (ash x -1) 8) y)))
          (idx (if (= (logand x 1) 0) (ash b -4) (logand b #x0F))))
    (:shows t)
    (:colour idx)
    (:rank 1)))
