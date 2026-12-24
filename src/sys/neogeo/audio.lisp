;;;; audio.lisp - Neo Geo sound: the YM2610 on a third of the master clock, its FM, SSG and ADPCM, 48 kHz stereo.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.neogeo)

;; [MAME] src/mame/snk/neogeo.h:32-35 (master 24 MHz, Z80 a sixth of it, YM2610 a third: 8 MHz)
(define-machine-sound neogeo-audio
  (:clock +master-hz+)
  (:chips (opnb ym2610 :hz 8000000))
  (:frames 48000 :at opnb)
  ;; the FM's and ADPCM's 16 bits and the 4095 that the chip's three SSG channels add at full volume. The board mixes
  ;; the SSG at 0.84 and the rest at 0.98 (src/mame/snk/neogeo.cpp:1969-1972); the chip gives one sum, so not applied
  (:full 36863))
