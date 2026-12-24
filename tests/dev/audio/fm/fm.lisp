;;;; fm.lisp - unit tests for shared Yamaha FM synthesis core (src/dev/audio/fm).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.audio.fm)

(defparameter *fm-fail* 0)
(defun chk (name got want)
  (unless (= got want)
    (setq *fm-fail* (+ *fm-fail* 1))
    (format t "FAIL ~A: got ~D want ~D~%" name got want)))

(defun run-fm-tests ()
  ;; 1. Quarter-sine & exp64 table bounds + sine/atten evaluation
  (chk "qsin-0" (aref *fm-qsin* 0) 50)
  (chk "qsin-63" (aref *fm-qsin* 63) 4096)
  (chk "exp64-0" (aref *fm-exp64* 0) 4096)
  (chk "exp64-63" (aref *fm-exp64* 63) 2070)
  (chk "sin-peak-pos" (fm-sin-eval 63 0 1000) 4096)
  (chk "sin-peak-neg" (fm-sin-eval 191 0 1000) -4096)
  (chk "sin-mute" (fm-sin-eval 63 1000 1000) 0)
  (chk "sine-halfwave" (fm-sine 191 1) 0)
  (chk "atten-half" (fm-atten 4096 64 768) 2048)
  (chk "clamp-hi" (fm-clamp16 50000) 32767)
  (chk "clamp-lo" (fm-clamp16 -50000) -32768)
  (chk "mul-0" (fm-mul-inc 100 0) 50)
  (chk "mul-3" (fm-mul-inc 100 3) 300)
  ;; 2. the OPM's and OPN's envelope ([MAME] 3rdparty/ymfm/src/ymfm_fm.ipp:675-745). One law for all rates R: in 16384
  ;;    clocks the level moves by (4 + R mod 4) 2^(R / 4); 0 and 1 stay, 4..7 have only 4 and 6, 60..63 only 4
  (dotimes (r 64)
    (let* ((octave (floor r 4)) (n (ash 8 (- 11 (min 11 octave)))) (sum 0))
      (dotimes (i n) (setq sum (+ sum (fm-eg-inc r (+ i 1)))))
      (chk (list "rate" r) (* sum (floor 16384 n))
           (* (cond ((< r 2) 0) ((< r 6) 4) ((< r 8) 6) ((>= r 60) 4) (t (+ 4 (mod r 4)))) (ash 1 octave)))))
  (chk "rate-scale" (fm-eg-rate 12 16) 28)
  (chk "rate-zero-stays" (fm-eg-rate 0 31) 0)
  (chk "rate-top" (fm-eg-rate 62 31) 63)
  ;;    half the level is 64 of its 1024 steps; the slowest rate has a turn each 2048 clocks and moves at every other one
  (let ((eg 0) (st 3) (turns 0))
    (loop while (< eg 64)
          do (setq turns (+ turns 1))
             (let ((r (fm-eg-next eg st (logand (* turns 2048) #xFFFF) 31 0 1 0 0 0)))
               (setq eg (logand r #xFFFF) st (ash r -16))))
    (chk "slowest-half" turns 127)
    (chk "slowest-state" st 3))
  ;;    a clock of each state: the attack takes a sixteenth of what is left and hands over at 0, the decay at its sustain
  ;;    level, and a release is off at the end
  (dolist (c '(((1 959) 1023 1 24 0 0 0 0 0) ((2 0) 0 1 24 0 0 3 0 0) ((3 0) 0 1 24 0 0 0 0 0) ((1 1023) 1023 1 0 0 0 0 0 0)
               ((2 64) 63 2 31 24 0 3 0 0) ((3 97) 96 2 31 0 24 3 0 0) ((3 992) 992 2 31 24 0 15 0 0)
               ((0 1023) 1020 4 31 0 0 0 15 0)))
    (let ((r (apply #'fm-eg-next (second c) (third c) 2048 (rest (rest (rest c))))))
      (chk (list "clock state" (rest c)) (ash r -16) (first (first c)))
      (chk (list "clock level" (rest c)) (logand r #xFFFF) (second (first c)))))
  ;; 3. Timer A (10-bit) & Timer B (8-bit /16) overflow & IRQ
  (let ((tm (make-fm-timers)))
    (fm-timers-reset tm)
    (fm-timers-write-ta-hi tm #xFF)
    (fm-timers-write-ta-lo tm #x03) ; latch = 1023 -> overflows in 1 step
    (fm-timers-write-tb tm #xFF)    ; latch = 255 -> overflows in 16 steps
    (fm-timers-write-ctrl tm #x0F)  ; LoadA|LoadB|EnA|EnB
    (chk "tm-irq-0" (fm-timers-irq-p tm) 0)
    (chk "tm-step1" (fm-timers-step tm) 1)
    (chk "tm-irq-a" (fm-timers-irq-p tm) 1)
    (dotimes (i 15) (fm-timers-step tm))
    (chk "tm-step16" (fm-timers-status tm) 3)
    (chk "tm-rst-ab" (fm-timers-write-ctrl tm #x30) 0)
    (chk "tm-irq-clr" (fm-timers-irq-p tm) 0))
  (format t "dev_fm: ~D failures~%" *fm-fail*))

(run-fm-tests)
