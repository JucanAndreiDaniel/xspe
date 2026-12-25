;;;; ym2151.lisp - unit tests for shared Yamaha YM2151 OPM FM synth (src/dev/audio/ym2151).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.audio.ym2151)

(defparameter *fails* 0)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~8,'0X want ~8,'0X~%" name got want)))

(defun wr (r v) (ym2151-write-addr r) (ym2151-write-data v))

(defun decay (multiple note ks d1r samples)
  "one operator alone in its first decay: its peak in the last 256 of SAMPLES, in hundredths of that in the first 256"
  (ym2151-reset)
  (wr #x20 #xC7) (wr #x28 note) (wr #x40 multiple) (wr #x60 0) (wr #x80 (logior (ash ks 6) #x1F))
  (wr #xA0 d1r) (wr #xE0 #xFF) (wr #x08 #x08)
  (let ((first 0) (last 0))
    (dotimes (i samples)
      (ym2151-step)
      (when (< i 256) (setq first (max first (ym2151-sample-l))))
      (when (>= i (- samples 256)) (setq last (max last (ym2151-sample-l)))))
    (floor (* 100 last) first)))

(defun run-tests ()
  (ym2151-reset)
  ;; CT1/CT2 output pins in reg 1Bh
  (wr #x1B #xC0)
  (chk "ct-pins" (ym2151-ct-pins) 3)
  ;; Timer A overflow + IRQ + reset
  (wr #x10 #xFF) (wr #x11 #x02) ; latch = 1022 -> overflows in 2 samples
  (wr #x14 #x15)                ; load A + irq-en A + reset A
  (chk "ta-before" (ym2151-irq-p) 0)
  (ym2151-step) (ym2151-step)
  (chk "ta-irq" (ym2151-irq-p) 1)
  (chk "ta-status" (ym2151-read-status) 1)
  (wr #x14 #x10)                ; reset A flag, stop timer
  (chk "ta-cleared" (ym2151-irq-p) 0)
  ;; Channel 0 Algorithm 7 (all carriers), Left-only pan (bit 6), A4 note (KC=4Ah), MUL=1, TL=0, AR=31
  (wr #x20 #x47) ; L only, CON=7
  (wr #x28 #x4A) ; Oct 4, Note A
  (wr #x40 #x01) ; Ch0 M1 MUL=1
  (wr #x60 #x00) ; Ch0 M1 TL=0
  (wr #x80 #x1F) ; Ch0 M1 AR=31 (instant attack)
  (wr #xE0 #x0F) ; Ch0 M1 D1L=0, RR=15
  (wr #x08 #x08) ; Key-On Ch0 M1 (bit 3)
  (let ((nz-l 0) (nz-r 0))
    (dotimes (i 40)
      (ym2151-step)
      (when (/= (ym2151-sample-l) 0) (setq nz-l (+ nz-l 1)))
      (when (/= (ym2151-sample-r) 0) (setq nz-r (+ nz-r 1))))
    (chk "fm-left-nz" (if (> nz-l 10) 1 0) 1)
    (chk "fm-right-zero" nz-r 0))
  ;; the envelope by its registers: rate 28 lowers it by 64 of 1024 steps, half the wave, in 2048 clocks of three samples
  ;;    each, whether the rate is the register's alone (2 * 14) or 18 of it are the note's; the slowest rate takes 14 s
  ;;    for the same and has moved by a step or two here ([MAME] 3rdparty/ymfm/src/ymfm_fm.ipp:147-166). The 256 samples
  ;;    before the half begin at 62 of its 64 steps, so 50 or 51 by where the top of the wave falls
  (chk "decay-rate-28" (decay 8 #x1A 0 14 6144) 50)
  (chk "decay-key-18" (decay 1 #x4A 3 5 6144) 50)
  (chk "decay-slowest" (decay 8 #x1A 0 1 6144) 100)
  ;; FM modulation depth (-2: 256 -> quarter-cycle 64 of 256) and feedback base 9
  (ym2151-reset)
  (setf (aref *opm-phase* 0) 0 (aref *opm-eg* 0) 0
        (aref *opm-fb0* 0) 512 (aref *opm-fb1* 0) 512)
  (wr #x60 0) (wr #x68 #x7F) (wr #x70 #x7F) (wr #x78 #x7F)
  (wr #x20 #xFF)                        ; L+R, FB=7, ALG=7
  (chk "fm-mod-depth" (opm-fm-operator 0 0 256) 4096)
  (chk "fm-fb-depth" (opm-fm 0) 4096)
  (format t "dev_ym2151: ~D failures~%" *fails*))

(run-tests)
