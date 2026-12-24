;;;; audio.lisp - Atari ST sound: the YM2149 on a quarter of the CPU's clock, 48 kHz.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MAME] src/mame/atari/atarist.cpp:1342 and 1353: the 68000 is clocked at Y2 / 4 and the YM2149 at Y2 / 16, 2.005 MHz,
;;;; Y2 being 32.084988 MHz. The chip is the AY-3-8910's description, whose envelope has 16 steps; the YM2149's own
;;;; 32 steps and its volume curve are not described (not verified against the chip).

(in-package :sys.st)

(define-machine-sound st-audio
  (:clock +cpu-hz+)
  (:chips (psg ay8910 :div 4))
  (:frames 48000 :at psg)
  (:full 8190))
