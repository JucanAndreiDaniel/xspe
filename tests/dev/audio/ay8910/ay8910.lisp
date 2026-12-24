;;;; ay8910.lisp - unit tests for shared AY-3-8910 / YM2149 PSG (src/dev/audio/ay8910).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.audio.ay8910)

(defparameter *fails* 0)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~8,'0X want ~8,'0X~%" name got want)))

(defun wr (r v) (ay-write-addr r) (ay-write-data v))
(defun rd (r) (ay-write-addr r) (ay-read-data))

(defun env-cycle (ep)
  "the steps between two returns to the top of the falling saw (shape 8) at period EP"
  (wr 11 (logand ep #xFF)) (wr 12 (ash ep -8)) (wr 13 #x08)
  (let ((n 0) (last 15) (first -1) (got -1))
    (loop while (and (< got 0) (< n 40000)) do
      (ay-step)
      (setq n (+ n 1))
      (when (and (= *ay-env-step* 15) (/= last 15))
        (if (< first 0) (setq first n) (setq got (- n first))))
      (setq last *ay-env-step*))
    got))

(defun run-tests ()
  (ay-reset)
  ;; Register masking & readback
  (wr 1 #xFF) (chk "r1-mask" (rd 1) #x0F)
  (wr 6 #xFF) (chk "r6-mask" (rd 6) #x1F)
  ;; Port A input pins vs output latch
  (wr 7 #x3E) ; Port A input (bit 6=0), Tone A enabled (bit 0=0)
  (ay-set-port-a #xA5)
  (chk "porta-in" (rd 14) #xA5)
  (wr 7 #x7E) ; Port A output (bit 6=1)
  (wr 14 #x5A)
  (chk "porta-out" (rd 14) #x5A)
  ;; Channel A square wave goes between 0 and its volume at period 2
  (wr 0 2) (wr 1 0) (wr 7 #x3E) (wr 8 #x0F)
  (let ((s0 (ay-sample)))
    (ay-step) (ay-step)
    (let ((s1 (ay-sample)))
      (chk "tone-low" (min s0 s1) 0)
      (chk "tone-amp" (max s0 s1) 2730)))
  ;; both out of the channel: the volume register is a DAC, from 0 up
  (wr 7 #x3F)
  (chk "dac-15" (ay-sample) 2730)
  (wr 8 #x00)
  (chk "dac-0" (ay-sample) 0)
  (wr 8 #x0D)
  (chk "dac-13" (ay-sample) (aref *ay-vol-tab* 13))
  (wr 7 #x3E)
  ;; Envelope decay shape 0 (15 -> 0 and hold)
  (wr 11 1) (wr 12 0) (wr 8 #x10) (wr 13 #x00)
  (dotimes (i 40) (ay-step))                    ; 16 levels of 2 steps
  (chk "env-zero" (ay-sample) 0)
  ;; the envelope's clock: 16 levels a cycle at clock / (256 EP), so a level lasts 2 EP steps of 8 clocks
  ;; ([MAME] src/devices/sound/ay8910.cpp:1119 and 1575-1576, the 16-level chip's factor 2; 0 is half of 1)
  (chk "env-ep5" (env-cycle 5) 160)             ; 16 * 2 * 5
  (chk "env-ep300" (env-cycle 300) 9600)
  (chk "env-ep0" (env-cycle 0) 16)
  (wr 11 #x40) (wr 12 #x9C) (wr 13 #x08)        ; EP 40000: a level lasts 80000 steps, past 16 bits
  (dotimes (i 79999) (ay-step))
  (chk "env-ep40000-before" *ay-env-step* 15)
  (ay-step)
  (chk "env-ep40000-level" *ay-env-step* 14)
  (format t "dev_ay8910: ~D failures~%" *fails*))

(run-tests)
