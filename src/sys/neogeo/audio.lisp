;;;; audio.lisp - Neo Geo sound: the YM2610 on a third of the master clock, its FM, SSG and ADPCM, 48 kHz stereo.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.neogeo)

;; [MAME] src/mame/snk/neogeo.h:32-35 (master 24 MHz, Z80 a sixth of it, YM2610 a third: 8 MHz)
;; The board mixes the SSG at 0.84 and the FM and ADPCM at 0.98 (src/mame/snk/neogeo.cpp:1969-1972): 6/7 for the SSG,
;; and a full scale of 32768 / 0.98. What goes past it is clipped there too
(define-machine-sound neogeo-audio
  (:clock +master-hz+)
  (:chips (opnb ym2610 :hz 8000000)
          (ssg :level (floor (* 6 (ym2610-ssg)) 7)))
  (:frames 48000 :at opnb)
  (:full 33437))
