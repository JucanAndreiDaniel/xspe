;;;; picture.lisp - the picture of ANTIC and GTIA: 320x192, 128 colours, Modes 2, D/E, F and blank lines.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each line carries the mode selected by the Display List (r 0: 0 blank, 1 Mode 2 text, 2 Mode D/E 2-bpp,
;;;; 3 Mode F 1-bpp), the 16-bit memory scan counter (r 1), the character row (r 2, 0..7), CHBASE (r 3), and
;;;; the 7-bit GTIA colour indices COLBK and COLPF0..COLPF2 (r 4..7).

(in-package :isa.antic)

(deflayers picture
  "the picture of ANTIC and GTIA: 320x192, 128 colours, Modes 2, D/E and F"
  (:size 320 192)
  (:memory ram 65536 8)
  (:chip r 8 16)
  (:colours 128)
  (:let (mode (logand (r 0) 3))
        (msc (r 1))
        (row (logand (r 2) 7))
        (chbase (r 3))
        (colbk (logand (r 4) 127))
        (colpf0 (logand (r 5) 127))
        (colpf1 (logand (r 6) 127))
        (colpf2 (logand (r 7) 127)))
  (:backdrop colbk)
  (:layer mode2
    (:when (= mode 1))
    (:let (ch (ram (+ msc (ash x -3))))
          (glyph (ram (+ chbase (ash (logand ch #x7F) 3) row)))
          (bit-val (logand (ash glyph (- (- 7 (logand x 7)))) 1))
          (inv-val (logand (ash ch -7) 1)))
    (:shows t) (:colour (if (= (logxor bit-val inv-val) 1) colpf1 colpf2)) (:rank 1))
  (:layer modee
    (:when (= mode 2))
    (:let (b (ram (+ msc (ash x -3))))
          (ci (logand (ash b (- (- 6 (logand x 6)))) 3)))
    (:shows t)
    (:colour (case ci (0 colbk) (1 colpf0) (2 colpf1) (t colpf2)))
    (:rank 1))
  (:layer modef
    (:when (= mode 3))
    (:let (b (ram (+ msc (ash x -3)))))
    (:shows t)
    (:colour (if (logbitp (- 7 (logand x 7)) b) colpf1 colpf2))
    (:rank 1)))
