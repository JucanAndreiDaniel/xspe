;;;; ym2610.lisp - standalone unit tests for Yamaha YM2610 OPNB (FM + SSG + ADPCM-A/B + Timers).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.audio.ym2610)

(defparameter *fails* 0)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~D want ~D~%" name got want)))

(defun ym2610-adpcma-read (addr)
  (declare (type u32 addr))
  (if (= (logand addr 1) 0) #x35 #xB2))

(defun ym2610-adpcmb-read (addr)
  (declare (type u32 addr))
  (if (= (logand addr 1) 0) #x57 #xC3))

(defun wr-a (r v) (ym2610-write 0 r) (ym2610-write 1 v))
(defun wr-b (r v) (ym2610-write 2 r) (ym2610-write 3 v))

(defun rises ()
  "how often the left side comes up through zero, or out of it, in 20000 samples"
  (let ((n 0) (low nil))
    (dotimes (i 20000)
      (ym2610-step)
      (let ((v (ym2610-sample-l)))
        (cond ((<= v 0) (setq low t))
              (low (setq n (+ n 1) low nil)))))
    n))

(defun fm-pitch (name hi lo want)
  (ym2610-reset)
  (wr-a #x31 #x01) (wr-a #x41 0) (wr-a #x45 #x7F) (wr-a #x49 #x7F) (wr-a #x4D #x7F) ; one operator alone, MUL 1
  (wr-a #x51 #x1F) (wr-a #x81 #x0F)
  (wr-a #xA5 hi) (wr-a #xA1 lo) (wr-a #xB1 #x07) (wr-a #xB5 #xC0)
  (wr-a #x28 #xF1)
  (let ((got (rises)))
    (chk name (if (<= (- want 1) got (+ want 1)) want got) want)))

(defun ssg-pitch (name period want)
  (ym2610-reset)
  (wr-a 0 (logand period #xFF)) (wr-a 1 (ash period -8)) (wr-a 7 #x3E) (wr-a 8 #x0F)
  (let ((got (rises)))
    (chk name (if (<= (- want 1) got (+ want 1)) want got) want)))

(defun run-tests ()
  (ym2610-reset)
  ;; 1. SSG register read/write & tone output (delegated to dev.audio.ay8910)
  (wr-a 0 #x10) ; Ch A fine period
  (wr-a 1 #x00)
  (wr-a 7 #x3E) ; Enable Ch A tone
  (wr-a 8 #x0F) ; Max volume
  (ym2610-write 0 0)
  (chk "ssg-rd" (ym2610-read 1) #x10)

  ;; 2. Timer A overflow -> status0 bit 0 & IRQ line
  (wr-a #x24 #xFF) ; latch = 1020
  (wr-a #x25 #x00)
  (wr-a #x27 #x15) ; Reset A, Enable A, Load A
  (dotimes (i 8) (ym2610-step))
  (chk "ta-stat" (logand (ym2610-read 0) 1) 1)
  (chk "ta-irq"  (ym2610-irq-p) 1)
  (wr-a #x27 #x10) ; Reset Timer A flag
  (chk "ta-clr"  (ym2610-irq-p) 0)

  ;; 3. FM Ch1 (Bank A offset 1) + ADPCM-A Ch0 + ADPCM-B stereo synthesis
  (wr-a #x31 #x01) ; MUL=1
  (wr-a #x41 #x00) ; TL=0
  (wr-a #x51 #x1F) ; AR=31 (instant attack)
  (wr-a #x4D #x00) ; C2 TL=0
  (wr-a #x5D #x1F) ; C2 AR=31
  (wr-a #xA5 #x22) ; Block 4, Fnum hi
  (wr-a #xA1 #x80) ; Fnum lo
  (wr-a #xB1 #x07) ; Algorithm 7 (all carriers)
  (wr-a #xB5 #xC0) ; L+R pan
  (wr-a #x28 #xF1) ; Key-On Ch1 all 4 slots

  ;; ADPCM-A Ch0: start=0, end=0 (256 bytes), L+R pan, max vol
  (wr-b #x08 #xDF)
  (wr-b #x10 #x00) (wr-b #x18 #x00)
  (wr-b #x20 #x00) (wr-b #x28 #x00)
  (wr-b #x00 #x01) ; Key-On Ch0

  ;; ADPCM-B: start=0, end=0, deltaN=8000h, L+R, vol=FFh, start
  (wr-a #x11 #xC0)
  (wr-a #x12 #x00) (wr-a #x13 #x00)
  (wr-a #x14 #x00) (wr-a #x15 #x00)
  (wr-a #x19 #x00) (wr-a #x1A #x80)
  (wr-a #x1B #xFF)
  (wr-a #x10 #x80)

  (let ((nz-l 0) (nz-r 0))
    (dotimes (i 2000)
      (ym2610-step)
      (when (/= (ym2610-sample-l) 0) (setq nz-l (+ nz-l 1)))
      (when (/= (ym2610-sample-r) 0) (setq nz-r (+ nz-r 1))))
    (chk "fm-l" (if (> nz-l 500) 1 0) 1)
    (chk "fm-r" (if (> nz-r 500) 1 0) 1))
  ;; Both ADPCM-A Ch0 and ADPCM-B should have reached their 256-byte end and set Status 1 flags
  (chk "aa-end" (logand (ym2610-read 2) #x01) 1)
  (chk "ab-end" (if (/= (logand (ym2610-read 2) #x80) 0) 1 0) 1)

  ;; 4. pitch: what the registers and the chip's clock M give, counted in samples of M / 144
  ;;    FM ([MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:357-383): a period of 2^21 / (F-number << block) samples
  (fm-pitch "fm block 4 fnum 26Ah" #x22 #x6A 94)        ; 20000 * (618 << 4) / 2^21 = 94.3
  (fm-pitch "fm block 3 fnum 400h" #x1C #x00 78)        ; 20000 * (1024 << 3) / 2^21 = 78.1
  ;;    SSG ([MAME] 3rdparty/ymfm/src/ymfm_ssg.cpp:131-144, ymfm_opn.cpp:1795): M / (64 TP) Hz
  (ssg-pitch "ssg TP 125" 125 360)                      ; 20000 * 144 / (64 * 125)
  (ssg-pitch "ssg TP 400" 400 112)                      ; 112.5

  ;; 5. ADPCM-A's accumulator has 12 bits and wraps ([MAME] 3rdparty/ymfm/src/ymfm_adpcm.cpp:204-207): six of the
  ;;    largest nibble add 30, 69, 165, 391, 926 and 2186
  (ym2610-reset)
  (dotimes (i 5) (opnb-adpcma-decode 0 7))
  (chk "aa-acc-5" (aref *opnb-aa-acc* 0) 1581)
  (opnb-adpcma-decode 0 7)
  (chk "aa-acc-wraps" (aref *opnb-aa-acc* 0) -329)      ; 3767 - 4096

  (format t "dev_ym2610: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "dev_ym2610 failed")))

(run-tests)
