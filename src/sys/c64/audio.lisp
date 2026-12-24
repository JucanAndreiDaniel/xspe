;;;; audio.lisp - C64 sound: the SID on the CPU's clock, 48 kHz.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MAME] src/mame/commodore/c64.cpp:2128 (the PAL machine): the SID's clock is 17.734472 MHz / 18, the CPU's.
;;;; :full is the peak of the three voices at full volume, the filter off (measured: -5738 to 5734); a resonance passes it.

(in-package :sys.c64)

(define-machine-sound c64-audio
  (:clock +cpu-hz+)
  (:chips (sid sid))
  (:frames 48000 :at sid)
  (:full 5738)
  (:tick c64-audio-tick))
