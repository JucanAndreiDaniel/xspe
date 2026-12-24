;;;; audio.lisp - Taito F2 sound: the YM2610 OPNB by the board's 24 MHz crystal over 3 (8 MHz: one sample each
;;;; 144 of its clocks, 55.6 kHz), stereo; frames at 48 kHz.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The chip's clock is [MAME] src/mame/taito/taito_f2.cpp:2801 (and the board's note at line 260).

(in-package :sys.taitof2)

;; [MAME] src/mame/taito/taito_f2.cpp:2801-2806: the board mixes the SSG at 0.75 and the FM and ADPCM at 1.0
(define-machine-sound tf2-audio
  (:clock +master-hz+)
  (:chips (opnb ym2610 :div 3)
          (ssg :level (floor (* 3 (ym2610-ssg)) 4)))
  (:frames 48000 :at opnb)
  (:full 32768))
