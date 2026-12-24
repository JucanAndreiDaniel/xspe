;;;; audio.lisp - CAVE sound: one OKI MSM6295 ADPCM chip, mono.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; [MAME-ARCADE] (docs/refs.md) src/mame/atlus/cave.cpp, line 2917: the MSM6295's clock is 28 MHz / 28 = 1 MHz with pin 7
;;;; high (one sample each 132 clocks); MAME marks both the clock and pin 7 "not verified" on this board. Its second
;;;; chip's place is empty. The level (times 4, saturated) is ours.

(in-package :sys.cave)

(define-machine-sound cave-audio
  (:clock +master-hz+)
  (:chips (adpcm msm6295 :hz 1000000))
  (:frames 48000)
  (:mix :saturate (adpcm :shift 2))
  (:full 32768)
  (:power-on (msm-set-rom +adpcm+ *adpcm-size*)))
