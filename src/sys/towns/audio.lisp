;;;; audio.lisp - FM Towns Marty sound: the RF5C68's eight PCM voices, 48 kHz stereo. The YM2612 (ports 04D8h-04DEh)
;;;; is not heard yet: a second line of :CHIPS when the chip is a module of its own.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.towns)

;; [MAME] src/mame/fujitsu/fmtowns.cpp:2654 gives the chip 16 MHz / 2 and marks the clock as not verified
(define-machine-sound towns-sound
  (:clock +cpu-hz+)
  (:chips (pcm rf5c68 :hz 8000000))
  (:frames 48000 :at pcm)
  (:full 32768))                ; eight voices at full volume reach 121440, which the chip holds at 16 bits

(declaim (type u64 *aud-ticks*))
(defparameter *aud-ticks* 0)    ; the CPU's time up to which the sound has been made

(defun towns-audio-catch-up ()
  "the sound up to *TICKS*, before a write that it would hear and at each frame's end"
  (when (> *ticks* *aud-ticks*)
    (towns-sound-advance (- *ticks* *aud-ticks*))
    (setq *aud-ticks* *ticks*))
  nil)

(defun towns-wave-write (off v)
  "V at OFF of the PCM's wave RAM window"
  (declare (type u32 off) (type u8 v))
  (towns-audio-catch-up)
  (rf5c68-mem-write off v)
  nil)

(defun towns-audio-power-on ()
  (setq *aud-ticks* 0)
  (towns-sound-power-on)
  nil)
