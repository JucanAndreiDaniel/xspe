;;;; audio.lisp - Neo Geo sound: the YM2610 on a third of the master clock, its FM, SSG and ADPCM, 48 kHz stereo.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.neogeo)

;; [MAME] src/mame/snk/neogeo.h:32-35 (master 24 MHz, Z80 a sixth of it, YM2610 a third: 8 MHz)
(define-machine-sound neogeo-audio
  (:clock +master-hz+)
  (:chips (opnb ym2610 :hz 8000000))
  (:frames 48000 :at opnb)
  (:full 102354))              ; measured: 4 FM, 3 SSG, 6 ADPCM-A at its 12-bit top and ADPCM-B, all at full volume
