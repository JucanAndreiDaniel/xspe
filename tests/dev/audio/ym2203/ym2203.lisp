;;;; ym2203.lisp - standalone Yamaha YM2203 OPN (FM + SSG + Timers) unit test.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :test.ym2203 (:use :cl :core :dev.audio.ym2203))
(in-package :test.ym2203)

(defparameter *fails* 0)
(defun chk (name ok)
  (unless ok
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A~%" name)))

(defun wr (r v) (ym2203-write-addr r) (ym2203-write-data v))

(defun ssg-rises (period)
  "how often channel A's tone of PERIOD comes up in 20000 samples"
  (ym2203-reset)
  (wr 0 (logand period #xFF)) (wr 1 (ash period -8)) (wr 7 #x3E) (wr 8 #x0F)
  (let ((n 0) (low nil))
    (dotimes (i 20000)
      (ym2203-step)
      (if (<= (ym2203-sample) 0)
          (setq low t)
          (when low (setq n (+ n 1) low nil))))
    n))

(defun decay (multiple note ks d1r samples)
  "one operator alone in its first decay: its peak in the last 256 of SAMPLES, in hundredths of that in the first 256"
  (ym2203-reset)
  (wr #xB0 #x07) (wr #x30 multiple) (wr #x40 0) (wr #x50 (logior (ash ks 6) #x1F)) (wr #x60 d1r) (wr #x80 #xFF)
  (wr #xA4 note) (wr #xA0 #x6A) (wr #x28 #x10)
  (let ((first 0) (last 0))
    (dotimes (i samples)
      (ym2203-step)
      (when (< i 256) (setq first (max first (ym2203-sample))))
      (when (>= i (- samples 256)) (setq last (max last (ym2203-sample)))))
    (floor (* 100 last) first)))

(defun env-cycle (period)
  "the SSG's steps between two returns to the top of the falling saw (shape 8) at PERIOD"
  (ym2203-reset)
  (wr 11 (logand period #xFF)) (wr 12 (ash period -8)) (wr 13 #x08)
  (let ((n 0) (last 15) (first -1) (got -1))
    (loop while (and (< got 0) (< n 40000)) do
      (dev.audio.ym2203::opn-ssg-step)
      (setq n (+ n 1))
      (when (and (= dev.audio.ym2203::*opn-ssg-estep* 15) (/= last 15))
        (if (< first 0) (setq first n) (setq got (- n first))))
      (setq last dev.audio.ym2203::*opn-ssg-estep*))
    got))

(defun run ()
  (ym2203-reset)
  ;; 1. Integrated SSG register readback & Port A input
  (ym2203-set-port-a #xA5)
  (wr #x00 #x20) (wr #x01 #x00) ; SSG Ch A period = 32
  (wr #x07 #x3E)                ; enable Ch A tone, Port A/B input
  (wr #x08 #x0C)                ; Ch A volume = 12
  (ym2203-write-addr #x00) (chk "ssg-r0" (= (ym2203-read-data) #x20))
  (ym2203-write-addr #x0E) (chk "ssg-pa" (= (ym2203-read-data) #xA5))
  ;; 2. FM Channel 0: Alg 7 (all 4 ops carriers), fast attack, F-Num 600, Block 4
  (wr #xB0 #x07)
  (wr #x30 #x01) (wr #x34 #x02) (wr #x38 #x01) (wr #x3C #x01) ; MUL
  (wr #x40 #x08) (wr #x44 #x10) (wr #x48 #x10) (wr #x4C #x08) ; TL
  (wr #x50 #x1F) (wr #x54 #x1F) (wr #x58 #x1F) (wr #x5C #x1F) ; AR=31 (instant)
  (wr #x80 #x0F) (wr #x84 #x0F) (wr #x88 #x0F) (wr #x8C #x0F) ; RR=15
  (wr #xA4 #x22) (wr #xA0 #x58) ; Block=4, F-Num=0x258
  (wr #x28 #xF0)                ; Key On all 4 slots on Ch 0
  ;; 3. Timer A overflow + IRQ + reset flag
  (wr #x24 #xFF) (wr #x25 #x00) ; latch = 1020 -> overflows in 4 samples
  (wr #x27 #x15)                ; Load A + Enable A + Reset A
  (let ((min-s 32767) (max-s -32768) (nz 0))
    (dotimes (i 128)
      (ym2203-step)
      (let ((s (ym2203-sample)))
        (when (< s min-s) (setq min-s s))
        (when (> s max-s) (setq max-s s))
        (when (/= s 0) (setq nz (+ nz 1)))))
    (chk "audio-nz" (> nz 80))
    (chk "audio-bipolar" (and (< min-s -1000) (> max-s 1000))))
  (chk "timer-a-flag" (= (logand (ym2203-read-status) 1) 1))
  (chk "timer-a-irq"  (= (ym2203-irq-p) 1))
  (wr #x27 #x10) ; Reset Timer A flag
  (chk "timer-a-clr" (= (ym2203-irq-p) 0))
  ;; 3. the SSG's clock: a tone at M / (32 TP) Hz, a sample every 72 clocks of M ([MAME] 3rdparty/ymfm/src/
  ;;    ymfm_opn.cpp:452 and 914, ymfm_ssg.cpp:131-144)
  (chk "ssg-tp125" (<= 359 (ssg-rises 125) 361))        ; 20000 * 72 / (32 * 125) = 360
  (chk "ssg-tp400" (<= 112 (ssg-rises 400) 113))        ; 112.5
  ;; 4. the envelope, by the SSG's own steps: 16 levels a cycle at (M / 2) / (256 EP), so a level lasts 2 EP steps and
  ;;    EP 0 is EP 1 ([MAME] 3rdparty/ymfm/src/ymfm_ssg.cpp:158-165, its 32 levels of EP steps each)
  (chk "env-ep300" (= (env-cycle 300) 9600))            ; 16 * 2 * 300
  (chk "env-ep0" (= (env-cycle 0) 32))
  (wr 11 #x40) (wr 12 #x9C) (wr 13 #x08)                ; EP 40000: a level lasts 80000 steps, past 16 bits
  (dotimes (i 79999) (dev.audio.ym2203::opn-ssg-step))
  (chk "env-ep40000-before" (= dev.audio.ym2203::*opn-ssg-estep* 15))
  (dev.audio.ym2203::opn-ssg-step)
  (chk "env-ep40000-level" (= dev.audio.ym2203::*opn-ssg-estep* 14))
  ;; 5. the envelope by its registers: rate 28 lowers it by 64 of 1024 steps, half the wave, in 2048 clocks of three samples
  ;;    each, whether the rate is the register's alone (2 * 14) or 16 of it are the note's; the slowest rate takes 14 s
  ;;    for the same and has moved by a step or two here ([MAME] 3rdparty/ymfm/src/ymfm_fm.ipp:147-166). The 256 samples
  ;;    before the half begin at 62 of its 64 steps, so 50 or 51 by where the top of the wave falls
  (chk "decay-rate-28" (= (decay 8 #x0A 0 14 6144) 51))
  (chk "decay-key-16" (= (decay 1 #x22 3 6 6144) 51))
  (chk "decay-slowest" (= (decay 8 #x0A 0 1 6144) 100))
  ;; 6. FM modulation depth (-2: 256 -> quarter-cycle 64 of 256) and feedback base 9
  (ym2203-reset)
  (setf (aref dev.audio.ym2203::*opn-phase* 0) 0 (aref dev.audio.ym2203::*opn-eg* 0) 0
        (aref dev.audio.ym2203::*opn-fb0* 0) 512 (aref dev.audio.ym2203::*opn-fb1* 0) 512)
  (wr #x40 0) (wr #x44 #x7F) (wr #x48 #x7F) (wr #x4C #x7F)
  (wr #xB0 #x3F)                        ; FB=7, ALG=7
  (chk "fm-mod-depth" (= (dev.audio.ym2203::opn-fm-operator 0 0 256) 4096))
  (chk "fm-fb-depth" (= (dev.audio.ym2203::opn-fm 0) 4096))
  ;; 7. OPN DT1 detune via shared FM-OPN-PHASE-INC (fnum=512, blk=4 -> kc=16, dt[3,16]=8)
  (ym2203-reset)
  (wr #xA4 #x22) (wr #xA0 #x00)
  (wr #x30 #x01) (chk "dt-zero" (= (aref dev.audio.ym2203::*opn-pinc* 0) 4096))
  (wr #x30 #x31) (chk "dt-pos"  (= (aref dev.audio.ym2203::*opn-pinc* 0) 4104))
  (wr #x30 #x71) (chk "dt-neg"  (= (aref dev.audio.ym2203::*opn-pinc* 0) 4088))
  (format t "dev-ym2203: ~D failures~%" *fails*)
  (if (= *fails* 0) (format t "PASS~%") (format t "FAIL~%")))

(run)
