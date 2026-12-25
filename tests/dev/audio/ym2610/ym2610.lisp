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

(defun rises (sample)
  "how often SAMPLE comes up through zero, or out of it, in 20000 samples"
  (let ((n 0) (low nil))
    (dotimes (i 20000)
      (ym2610-step)
      (let ((v (funcall sample)))
        (cond ((<= v 0) (setq low t))
              (low (setq n (+ n 1) low nil)))))
    n))

(defun peaks ()
  "the highest and the lowest left level in 3000 samples, FM at full volume on its four channels and ADPCM-A on its six"
  (let ((hi 0) (lo 0))
    (dotimes (i 3000)
      (ym2610-step)
      (setq hi (max hi (ym2610-sample-l)) lo (min lo (ym2610-sample-l))))
    (values hi lo)))

(defun full-volume ()
  (ym2610-reset)
  (dolist (bank '(0 1))
    (dotimes (c 2)
      (let ((ch (+ c 1)))
        (dotimes (s 4)
          (let ((w (if (= bank 0) #'wr-a #'wr-b)))
            (funcall w (+ #x30 (* 4 s) ch) 1) (funcall w (+ #x40 (* 4 s) ch) 0) (funcall w (+ #x50 (* 4 s) ch) #x1F)
            (funcall w (+ #x60 (* 4 s) ch) 0) (funcall w (+ #x70 (* 4 s) ch) 0) (funcall w (+ #x80 (* 4 s) ch) #x0F)))
        (let ((w (if (= bank 0) #'wr-a #'wr-b)))
          (funcall w (+ #xA4 ch) #x22) (funcall w (+ #xA0 ch) #x6A) (funcall w (+ #xB0 ch) #x07)
          (funcall w (+ #xB4 ch) #xC0)))))
  (wr-a #x28 #xF1) (wr-a #x28 #xF2) (wr-a #x28 #xF5) (wr-a #x28 #xF6)
  (wr-b #x01 #x3F)
  (dotimes (ch 6) (wr-b (+ 8 ch) #xDF) (wr-b (+ #x20 ch) #xFF))
  (wr-b #x00 #x3F)
  nil)

(defun fm-pitch (name hi lo want)
  (ym2610-reset)
  (wr-a #x31 #x01) (wr-a #x41 0) (wr-a #x45 #x7F) (wr-a #x49 #x7F) (wr-a #x4D #x7F) ; one operator alone, MUL 1
  (wr-a #x51 #x1F) (wr-a #x81 #x0F)
  (wr-a #xA5 hi) (wr-a #xA1 lo) (wr-a #xB1 #x07) (wr-a #xB5 #xC0)
  (wr-a #x28 #xF1)
  (let ((got (rises #'ym2610-sample-l)))
    (chk name (if (<= (- want 1) got (+ want 1)) want got) want)))

(defun decay (multiple note ks d1r samples)
  "one operator alone in its first decay: its peak in the last 256 of SAMPLES, in hundredths of that in the first 256"
  (ym2610-reset)
  (wr-a #xB1 #x07) (wr-a #xB5 #xC0) (wr-a #x31 multiple) (wr-a #x41 0) (wr-a #x51 (logior (ash ks 6) #x1F))
  (wr-a #x61 d1r) (wr-a #x81 #xFF) (wr-a #xA5 note) (wr-a #xA1 #x6A) (wr-a #x28 #x11)
  (let ((first 0) (last 0))
    (dotimes (i samples)
      (ym2610-step)
      (when (< i 256) (setq first (max first (ym2610-sample-l))))
      (when (>= i (- samples 256)) (setq last (max last (ym2610-sample-l)))))
    (floor (* 100 last) first)))

(defun ssg-pitch (name period want)
  (ym2610-reset)
  (wr-a 0 (logand period #xFF)) (wr-a 1 (ash period -8)) (wr-a 7 #x3E) (wr-a 8 #x0F)
  (let ((got (rises #'ym2610-ssg)))
    (chk name (if (<= (- want 1) got (+ want 1)) want got) want)))

;; 8. ADPCM-A: the first nibble of 35h is 14 of 2047, at full level 14 * 16 * 15 / 32 = 105, its low bits cut; each value
;;    stays for the three samples until the next, and a step of either level is 0.75 dB ([MAME]
;;    3rdparty/ymfm/src/ymfm_adpcm.cpp:225-239)
(defun heard (n)
  "the left level N samples on"
  (dotimes (i n) (ym2610-step))
  (ym2610-sample-l))

(defun first-a (total level)
  (ym2610-reset)
  (wr-b #x01 total) (wr-b #x08 (logior #xC0 level)) (wr-b #x00 #x01)
  (heard 3))

(defun adpcm-a-levels ()
  (chk "aa-full" (first-a 63 31) 104)
  (chk "aa-held" (heard 1) 104)
  (chk "aa-held-2" (heard 1) 104)
  (chk "aa-next" (if (= (heard 1) 104) 1 0) 0)
  (chk "aa-total-8-down" (first-a 55 31) 52)
  (chk "aa-level-8-down" (first-a 63 23) 52)
  (chk "aa-off" (first-a 0 31) 0)
  (first-a 63 31)
  (wr-b #x00 #x81)                      ; a key off is heard at the channels' next clock
  (chk "aa-key-off-held" (heard 2) 104)
  (chk "aa-key-off" (heard 1) 0))

;; 9. ADPCM-B at delta N 8000h: a nibble every second sample, and between two the value half way; at full volume
;;    255 / 512 of it
(defun adpcm-b-line ()
  (ym2610-reset)
  (wr-a #x11 #xC0) (wr-a #x14 #x10) (wr-a #x19 #x00) (wr-a #x1A #x80) (wr-a #x1B #xFF) (wr-a #x10 #x80)
  (chk "ab-first" (heard 4) 0)          ; 174 decoded, the value before it heard
  (chk "ab-half" (heard 1) 43)
  (chk "ab-value" (heard 1) 86)         ; 552 decoded
  (chk "ab-half-2" (heard 1) 180)
  ;; after its end it holds what it last gave
  (ym2610-reset)
  (wr-a #x11 #xC0) (wr-a #x19 #xFF) (wr-a #x1A #xFF) (wr-a #x1B #xFF) (wr-a #x10 #x80)
  (let ((v (heard 600)))
    (chk "ab-end-flag" (logand (ym2610-read 2) #x80) #x80)
    (chk "ab-holds-level" (if (= v 0) 1 0) 0)
    (chk "ab-holds" (heard 100) v)
    (wr-a #x1C #x80)
    (chk "ab-flag-cleared" (logand (ym2610-read 2) #x80) 0)))

;; 10. register 1Ch hides a flag that it names, and clears it; one raised while hidden is read once 1Ch lets it through
(defun end-flags ()
  (ym2610-reset)
  (wr-a #x1C #x01)
  (wr-b #x00 #x01)
  (heard 1600)                          ; 256 bytes, two nibbles each, three samples a nibble
  (chk "flag-hidden" (ym2610-read 2) 0)
  (wr-a #x1C #x00)
  (chk "flag-shown" (ym2610-read 2) 1)
  (wr-a #x1C #x01)
  (wr-a #x1C #x00)
  (chk "flag-cleared" (ym2610-read 2) 0))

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
  (dotimes (i 5) (adpcm-decode opnb-a 7 (aref *opnb-aa-acc* 0) (aref *opnb-aa-step* 0)))
  (chk "aa-acc-5" (aref *opnb-aa-acc* 0) 1581)
  (adpcm-decode opnb-a 7 (aref *opnb-aa-acc* 0) (aref *opnb-aa-step* 0))
  (chk "aa-acc-wraps" (aref *opnb-aa-acc* 0) -329)      ; 3767 - 4096

  ;; 6. detune and key code ([MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:299-350, ymfm_fm.ipp:179-197): F-number 26Ah
  ;;    in block 4 has key code 16, where DT1 3 adds 8 to the increment 4944 and DT1 7 takes 8 off
  (ym2610-reset)
  (wr-a #xA5 #x22) (wr-a #x31 #x01) (wr-a #x35 #x31) (wr-a #x39 #x71) (wr-a #xA1 #x6A)
  (chk "pinc-dt0" (aref *opnb-pinc* 0) 4944)
  (chk "pinc-dt3" (aref *opnb-pinc* 2) 4952)          ; registers go slot 1, 3, 2, 4
  (chk "pinc-dt7" (aref *opnb-pinc* 1) 4936)
  ;;    key code 16 adds 2 to a rate at KS 0 and 16 at KS 3
  (chk "ksr-ks0" (dev.audio.ym2610::opnb-ksr 0 0) 2)
  (wr-a #x51 #xC0)
  (chk "ksr-ks3" (dev.audio.ym2610::opnb-ksr 0 0) 16)

  ;; 7. the FM and ADPCM sum is held within 16 bits ([MAME] 3rdparty/ymfm/src/ymfm_opn.cpp:2188-2191), and the SSG
  ;;    is an output of its own, the three channels at full volume 32760 (ymfm_opn.cpp:488-500 gives 32764)
  (full-volume)
  (multiple-value-bind (hi lo) (peaks)
    (chk "clamp-hi" hi 32767)
    (chk "clamp-lo" lo -32768))
  (ym2610-reset)
  (wr-a 7 #x3F) (wr-a 8 15) (wr-a 9 15) (wr-a 10 15)    ; the three SSG channels held at their level
  (dotimes (i 8) (ym2610-step))
  (chk "ssg-full" (ym2610-ssg) 32760)
  (chk "ssg-not-in-fm" (ym2610-sample-l) 0)

  ;; 8. the envelope by its registers: rate 28 lowers it by 64 of 1024 steps, half the wave, in 2048 clocks of three samples
  ;;    each, whether the rate is the register's alone (2 * 14) or 16 of it are the note's; the slowest rate takes 14 s
  ;;    for the same and has moved by a step or two here ([MAME] 3rdparty/ymfm/src/ymfm_fm.ipp:147-166). The 256 samples
  ;;    before the half begin at 62 of its 64 steps, so 50 or 51 by where the top of the wave falls
  (chk "decay-rate-28" (decay 8 #x0A 0 14 6144) 51)
  (chk "decay-key-16" (decay 1 #x22 3 6 6144) 51)
  (chk "decay-slowest" (decay 8 #x0A 0 1 6144) 100)
  (adpcm-a-levels)
  (adpcm-b-line)
  (end-flags)
  (ym2610-reset)
  (ym2610-write 0 #xFF)
  (chk "id" (ym2610-read 1) 1)          ; FFh: which chip it is

  ;; 11. FM modulation depth (-2: 256 -> quarter-cycle 64 of 256, 4 cycles at full 4096),
  ;;     self-feedback depth (base 9 + shift -2), and OPN algorithms 1, 2, 3, 4, 6 routing
  ;;     ([MAME] 3rdparty/ymfm/src/ymfm_fm.ipp:945, 1023-1030)
  (ym2610-reset)
  (setf (aref *opnb-phase* 0) 0 (aref *opnb-eg* 0) 0
        (aref *opnb-fb0* 0) 512 (aref *opnb-fb1* 0) 512)
  (wr-a #x41 0) (wr-a #x45 #x7F) (wr-a #x49 #x7F) (wr-a #x4D #x7F)
  (wr-a #xB1 #x3F)                      ; FB=7, ALG=7
  (chk "fm-mod-zero" (opnb-fm-operator 0 0 0) 50)
  (chk "fm-mod-depth" (opnb-fm-operator 0 0 256) 4096)
  (chk "fm-fb-depth" (opnb-fm 0) 4096)
  (labels ((run-alg (alg m0 m1 m2 m3 t0 t1 t2 t3)
             (ym2610-reset)
             ;; OPN slot register offsets: slot0=+0 (#x31/#x41/#x51), slot1=+8 (#x39/#x49/#x59),
             ;; slot2=+4 (#x35/#x45/#x55), slot3=+12 (#x3D/#x4D/#x5D)
             (wr-a #x31 m0) (wr-a #x39 m1) (wr-a #x35 m2) (wr-a #x3D m3)
             (wr-a #x41 t0) (wr-a #x49 t1) (wr-a #x45 t2) (wr-a #x4D t3)
             (wr-a #x51 #x1F) (wr-a #x59 #x1F) (wr-a #x55 #x1F) (wr-a #x5D #x1F)
             (wr-a #x81 #x0F) (wr-a #x89 #x0F) (wr-a #x85 #x0F) (wr-a #x8D #x0F)
             (wr-a #xA5 #x22) (wr-a #xA1 #x6A) (wr-a #xB1 alg) (wr-a #xB5 #xC0)
             (wr-a #x28 #xF1)
             (let ((acc 0))
               (dotimes (i 64)
                 (ym2610-step)
                 (setq acc (+ acc (* (ym2610-sample-l) (+ i 1)))))
               acc)))
    ;; Alg 1: (O0 + O1) -> O2 -> O3, so swapping O0 and O1 is symmetric (fb=0)
    (chk "alg1-sym" (run-alg 1 1 2 1 1 0 0 0 0) (run-alg 1 2 1 1 1 0 0 0 0))
    ;; Alg 2: (O0 + (O1 -> O2)) -> O3, so O1 modulates O2 even with O0 silent
    (chk "alg2-op1" (if (/= (run-alg 2 1 1 1 1 127 0 0 0) (run-alg 2 1 1 1 1 127 127 0 0)) 1 0) 1)
    ;; Alg 3: ((O0 -> O1) + O2) -> O3, so O1 modulates O3 even with O0 and O2 silent
    (chk "alg3-op1" (if (/= (run-alg 3 1 1 1 1 127 0 127 0) (run-alg 3 1 1 1 1 127 127 127 0)) 1 0) 1)
    ;; Alg 4: (O0 -> O1) + (O2 -> O3), so O0 modulates carrier O1
    (chk "alg4-op0" (if (/= (run-alg 4 1 1 1 1 0 0 127 127) (run-alg 4 1 1 1 1 127 0 127 127)) 1 0) 1)
    ;; Alg 6: (O0 -> O1) + O2 + O3, so O0 modulates carrier O1
    (chk "alg6-op0" (if (/= (run-alg 6 1 1 1 1 0 0 127 127) (run-alg 6 1 1 1 1 127 0 127 127)) 1 0) 1))

  (format t "dev_ym2610: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "dev_ym2610 failed")))

(run-tests)
