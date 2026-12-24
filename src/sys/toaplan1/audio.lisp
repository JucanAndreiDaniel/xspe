;;;; audio.lisp - Toaplan 1 sound: one YM3812 (OPL2) at 28 MHz / 8 = 3.5 MHz, mono.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; [MAME-ARCADE] (docs/refs.md) src/mame/toaplan/toaplan1.cpp, from line 1893: the board's chips and their clocks.
;;;; Frames are taken at the chip's samples (48611 Hz), 48000 of them a second.

(in-package :sys.toaplan1)

(define-machine-sound tp1-audio
  (:clock +master-hz+)
  (:chips (opl ym3812 :hz 3500000))
  (:frames 48000 :at opl)
  (:full 32768))
