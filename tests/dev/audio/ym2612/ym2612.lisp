;;;; ym2612.lisp - standalone Yamaha YM2612 (OPN2) unit test (src/dev/audio/ym2612).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :test.ym2612 (:use :cl :core :dev.audio.fm :dev.audio.ym2612))
(in-package :test.ym2612)

(defparameter *fails* 0)
(defun chk (name got want)
  (unless (= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~D want ~D~%" name got want)))

(defun wr1 (r v) (ym2612-write 0 r) (ym2612-write 1 v))
(defun wr2 (r v) (ym2612-write 2 r) (ym2612-write 3 v))

(defun run ()
  ;; 1. DAC on channel 6 (Part I regs 2Ah/2Bh)
  (ym2612-reset)
  (wr1 #x2B #x80) (wr1 #x2A #xC0)
  (ym2612-step)
  (chk "dac-l" (ym2612-sample-l) 4096)
  (chk "dac-r" (ym2612-sample-r) 4096)

  ;; 2. Part I & Part II channels, slot order, MUL=0 (0.5x), DT1 +/- detune, panning
  (ym2612-reset)
  (wr1 #xB0 #x07) (wr1 #xB4 #x80)       ; Ch0: Alg 7, Left only
  (wr1 #x30 #x01) (wr1 #x34 #x02) (wr1 #x38 #x03) (wr1 #x3C #x00)
  (wr1 #x40 #x00) (wr1 #x50 #x1F)
  (wr1 #xA4 #x22) (wr1 #xA0 #x00)       ; blk=4, fnum=512
  (chk "pinc-s1" (ym2612-phase-inc 0 0) 4096)
  (chk "pinc-s2" (ym2612-phase-inc 0 1) 12288)
  (chk "pinc-s3" (ym2612-phase-inc 0 2) 8192)
  (chk "pinc-s4" (ym2612-phase-inc 0 3) 2048)
  (wr1 #x30 #x31) (chk "pinc-dt-pos" (ym2612-phase-inc 0 0) 4104)
  (wr1 #x30 #x71) (chk "pinc-dt-neg" (ym2612-phase-inc 0 0) 4088)
  (wr1 #x30 #x01)
  (wr1 #x28 #x10)                       ; Key-on Ch0 S1
  (dotimes (i 8) (ym2612-step))
  (chk "pan-left-nz" (if (/= (ym2612-sample-l) 0) 1 0) 1)
  (chk "pan-right-z" (ym2612-sample-r) 0)

  ;; Part II Channel 3 (index 3) Right only
  (ym2612-reset)
  (wr2 #xB0 #x07) (wr2 #xB4 #x40)       ; Ch3: Alg 7, Right only
  (wr2 #x30 #x01) (wr2 #x40 #x00) (wr2 #x50 #x1F)
  (wr2 #xA4 #x22) (wr2 #xA0 #x00)
  (wr1 #x28 #x14)                       ; Key-on Ch3 (bit 2=1, low=0) S1
  (dotimes (i 8) (ym2612-step))
  (chk "part2-left-z" (ym2612-sample-l) 0)
  (chk "part2-right-nz" (if (/= (ym2612-sample-r) 0) 1 0) 1)

  ;; 3. Channel 3 special mode (per-operator frequencies A8h..AEh)
  (ym2612-reset)
  (wr1 #x27 #x40)
  (wr1 #x32 #x01) (wr1 #x3A #x01) (wr1 #x36 #x01) (wr1 #x3E #x01)
  (wr1 #xAD #x08) (wr1 #xA9 #x64)
  (wr1 #xAE #x08) (wr1 #xAA #xC8)
  (wr1 #xAC #x08) (wr1 #xA8 #xFA)
  (wr1 #xA6 #x08) (wr1 #xA2 #x32)
  (chk "ch3-s1" (ym2612-phase-inc 2 0) 100)
  (chk "ch3-s2" (ym2612-phase-inc 2 1) 200)
  (chk "ch3-s3" (ym2612-phase-inc 2 2) 250)
  (chk "ch3-s4" (ym2612-phase-inc 2 3) 50)

  ;; 4. Shared Timer A & Timer B overflow + IRQ + reset
  (ym2612-reset)
  (wr1 #x24 #xFF) (wr1 #x25 #x00)       ; Timer A latch=1020 -> 4 samples
  (wr1 #x26 #xFF)                       ; Timer B latch=255  -> 16 samples
  (wr1 #x27 #x0F)                       ; Load+Enable A & B
  (dotimes (i 3) (ym2612-step))
  (chk "ta-before" (ym2612-read 0) 0)
  (ym2612-step)
  (chk "ta-flag" (ym2612-read 0) 1)
  (chk "ta-irq" (ym2612-irq-p) 1)
  (dotimes (i 12) (ym2612-step))
  (chk "tb-flag" (ym2612-read 0) 3)
  (wr1 #x27 #x30)                       ; Reset A & B flags
  (chk "t-clr" (ym2612-read 0) 0)
  (chk "t-irq-clr" (ym2612-irq-p) 0)

  ;; 5. LFO AM/PM and SSG-EG alternate mode
  (ym2612-reset)
  (wr1 #x22 #x0F)
  (dotimes (i 40) (ym2612-step))
  (chk "lfo-cnt" *ym-lfo-cnt* 8)
  (chk "lfo-am-nz" (if (> (ym2612-lfo-am) 0) 1 0) 1)
  (chk "lfo-pm-nz" (if (/= (ym2612-lfo-pm-delta 1024 7) 0) 1 0) 1)

  (ym2612-reset)
  (wr1 #x50 #x1F) (wr1 #x60 #x1E) (wr1 #x80 #xFF) (wr1 #x90 #x0A)
  (wr1 #x28 #x10)
  (dotimes (i 80) (ym2612-step))
  (chk "ssg-alt" (aref *ym-ssg-inv* 0) 1)

  (format t "dev_ym2612: ~D failures~%" *fails*)
  (when (/= *fails* 0) (error "dev_ym2612 failed")))

(run)
