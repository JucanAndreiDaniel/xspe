;;;; audio.lisp - Taito F2 sound: the YM2610 OPNB, clocked per scanline (three steps a line, about 47.2 kHz), stereo.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.taitof2)

;; [MAME] src/mame/taito/taito_f2.cpp:2801-2806: the board mixes the SSG at 0.75 and the FM and ADPCM at 1.0
(define-machine-sound tf2-audio
  (:clock :line)
  (:chips (opnb ym2610 :per 3)
          (ssg :level (floor (* 3 (ym2610-ssg)) 4)))
  (:frames :step :at opnb)
  (:full 32768)
  (:tick tf2-audio-line))
