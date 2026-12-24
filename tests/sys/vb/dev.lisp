;;;; dev.lisp - Virtual Boy unit tests: WRAM/SRAM/ROM mirrors, VIP 3D BG/OBJ/scanout, VSU audio, Timer, Gamepad.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.vb)

(defparameter *fails* 0)
(defun check (label got want)
  (unless (= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~X, want ~X~%" label got want)))

(vb-reset)

;; 1. WRAM (05000000h mirror), Cart SRAM (06000000h), and ROM power-of-2 mirror (07000000h)
(vb-write32 #x05000100 #xCAFEBABE)
(check "wram mirror" (vb-read32 #x05010100) #xCAFEBABE)
(vb-write16 #x06000020 #xBEEF)
(check "sram mirror" (vb-read16 #x06010020) #xBEEF)
(mem-write 32 +rom+ #x11223344 :le)
(setq *rom-mask* #x7FF)
(check "rom mirror read" (vb-read32 #x07000800) #x11223344)

;; 2. V810 reset PC check
(check "v810 reset pc" (v810-pc *cpu*) #xFFFFFFF0)

;; 3. VIP: setup 2bpp Tile 1 (solid pixel color 3 in 8x8), BGMap0 cell 0 -> tile 1, World 31 Normal BG
;; Write CHR tile 1 at 00078010h..0007801Eh (all 2-bit pixels = 3 -> #xFFFF per row)
(dotimes (r 8) (vb-write16 (+ #x00078010 (* r 2)) #xFFFF))
;; GPLT0 = #xE4 (0->0, 1->1, 2->2, 3->3), XPCTRL = 2 (XP_EN), BRTA/B/C
(vb-write16 #x0005F860 #x00E4)
(vb-write16 #x0005F842 #x0002)
(vb-write16 #x0005F824 32)
(vb-write16 #x0005F826 64)
(vb-write16 #x0005F828 128)
;; BGMap0 entry (0,0) at DRAM offset 0 (PA 00020000h) = tile 1, pal 0
(vb-write16 #x00020000 #x0001)
;; World 31 at DRAM 1D800h + 31*32 = 3DBE0h (PA 0003DBE0h):
;; w0 = #xC000 (LON|RON, BGM=0, SCX=0, SCY=0, BGMap=0), gx=16, gp=2, gy=16, mx=0, mp=0, my=0, ww=15, wh=15
(vb-write16 #x0003DBE0 #xC000)
(vb-write16 #x0003DBE2 16)
(vb-write16 #x0003DBE4 2)
(vb-write16 #x0003DBE6 16)
(vb-write16 #x0003DBE8 0)
(vb-write16 #x0003DBEA 0)
(vb-write16 #x0003DBEC 0)
(vb-write16 #x0003DBEE 15)
(vb-write16 #x0003DBF0 15)
;; World 30 = END (bit 6 = #x40)
(vb-write16 #x0003DBC0 #x0040)
;; Render & scanout in anaglyph mode (*stereo-mode* = 1):
(setq *stereo-mode* 1)
(vip-frame-event)
;; Left eye draws tile 1 at x=14..21 (red); right eye draws tile 1 at x=18..25 (cyan) -> 18..21 white!
(check "vip left-eye red" (screen-pixel 15 18) #xFF0000)
(check "vip stereo overlap white" (screen-pixel 20 18) #xFFFFFF)
(check "vip right-eye cyan" (screen-pixel 24 18) #x00FFFF)

;; 4. VIP OBJ test: World 31 = OBJ (BGM=3 #xF000), SPT3 = 0, OAM[0] at 3E000h: jx=100, jp=0 (L|R #xC000), jy=50, jca=1
(vb-write16 #x0003DBE0 #xF000)
(vb-write16 #x0005F84E 0)                ; SPT3 = 0
(vb-write16 #x0005F868 #x00E4)           ; JPLT0 identity
(vb-write16 #x0003E000 100)              ; jx=100
(vb-write16 #x0003E002 #xC000)           ; jlron = L|R, jp=0
(vb-write16 #x0003E004 50)               ; jy=50
(vb-write16 #x0003E006 1)                ; char 1, pal 0
(vip-frame-event)
(check "vip obj white" (screen-pixel 102 52) #xFFFFFF)

;; 5. VSU 6-channel audio: load Wave 0 = all 63 (bright positive +31), enable ch0 L+R, step sample
(dotimes (i 32) (vb-write8 (+ #x01000000 (* i 4)) 63))
(vb-write8 #x01000404 #xFF)              ; S1LRV = L15/R15
(vb-write8 #x01000410 #xF0)              ; S1EV0 = init env 15
(vb-write8 #x01000418 0)                 ; S1RAM = wave 0
(vb-write8 #x01000400 #x80)              ; S1INT = enable
(vsu-sample-event)
(check "vsu sample count >= 1" (if (>= *vsu-samples* 1) 1 0) 1)
(check "vsu positive pcm L" (if (> *vsu-last-l* 0) 1 0) 1)
(check "vsu positive pcm R" (if (> *vsu-last-r* 0) 1 0) 1)

;; 5b. the noise, started through the bus: it goes both ways, its clock is 500 kHz / (2048 - frequency), and for each of
;;     the eight taps (counted from 1: 15 11 14 5 9 7 10 12) the register is what the feedback bit 7 xor tap xor 1 makes
(defun noise-start (tap freq)
  (vb-write8 #x01000554 (ash tap 4))       ; S6EV1
  (vb-write8 #x01000548 (logand freq #xFF)) (vb-write8 #x0100054C (ash freq -8))
  (vb-write8 #x01000540 #x80))             ; S6INT = enable
(defun noise-moves (samples)
  "how many of SAMPLES samples changed the shift register"
  (let ((n 0))
    (dotimes (i samples)
      (let ((before *vsu-lfsr*)) (vsu-sample-event) (unless (= before *vsu-lfsr*) (setq n (+ n 1)))))
    n))
(defun noise-wrong (tap)
  "the samples of 3000 whose register is not the one worked out here; at frequency 2037 a shift is 440 cycles"
  (let ((reg 1) (cycles 0) (wrong 0) (bit (- (nth tap '(15 11 14 5 9 7 10 12)) 1)))
    (noise-start tap 2037)
    (dotimes (i 3000)
      (vsu-sample-event)
      (setq cycles (+ cycles 453))
      (loop while (>= cycles 440) do
        (setq cycles (- cycles 440)
              reg (logior (logand (* reg 2) #x7FFF) (if (eq (logbitp 7 reg) (logbitp bit reg)) 1 0))))
      (unless (= reg *vsu-lfsr*) (setq wrong (+ wrong 1))))
    wrong))
(vb-write8 #x01000400 0)                 ; the wave is off
(vb-write8 #x01000544 #xF1) (vb-write8 #x01000550 #xF0) ; S6LRV = L15/R1, S6EV0 = 15
(noise-start 0 2037)
(let ((low 0) (high 0))
  (dotimes (i 100)
    (vsu-sample-event)
    (cond ((> *vsu-last-l* 0) (setq high (+ high 1))) ((< *vsu-last-l* 0) (setq low (+ low 1)))))
  (check "noise goes both ways" (if (and (> low 20) (> high 20) (= (+ low high) 100)) 1 0) 1)
  ;; the volume has five bits: 15 * 15 / 8 + 1 = 29 left, 15 * 1 / 8 + 1 = 2 right
  (check "noise L to R" (* 2 (abs *vsu-last-l*)) (* 29 (abs *vsu-last-r*))))
(noise-start 0 0)                        ; 81920 cycles a shift
(check "noise clock f=0" (noise-moves 4000) (floor (* 4000 453) (* 40 2048)))
(noise-start 0 1948)                     ; 4000 cycles a shift
(check "noise clock f=1948" (noise-moves 4000) (floor (* 4000 453) (* 40 100)))
(dotimes (tap 8) (check "noise register" (noise-wrong tap) 0))

;; 5c. what moves a started voice: each value after N samples of 453 cycles is the one that the times 0.96, 3.84 and
;;     15.36 ms (19200, 76800 and 307200 cycles) give
(defun voice-start (ch int ev0 ev1 freq)
  (let ((at (+ #x01000400 (* ch #x40))))
    (vb-write8 (+ at #x04) #xFF) (vb-write8 (+ at #x08) (logand freq #xFF)) (vb-write8 (+ at #x0C) (ash freq -8))
    (vb-write8 (+ at #x10) ev0) (vb-write8 (+ at #x14) ev1) (vb-write8 at int)))
(defun samples-wrong (n value want)
  "how many times of N samples (funcall VALUE) is not (funcall WANT CYCLES)"
  (let ((wrong 0))
    (dotimes (i n)
      (vsu-sample-event)
      (unless (= (funcall value) (funcall want (* 453 (+ i 1)))) (setq wrong (+ wrong 1))))
    wrong))
(vb-write8 #x01000540 0)
(dolist (ch '(0 3 5))
  (flet ((level () (aref *vsu-env* ch)))
    (voice-start ch #x80 #xF2 1 1024)      ; down from 15, a step in 3 * 15.36 ms, and it stays at 0
    (check "envelope down" (samples-wrong 36000 #'level (lambda (c) (max 0 (- 15 (floor c (* 3 307200)))))) 0)
    (voice-start ch #x80 #xD8 1 1024)      ; up from 13, a step in 15.36 ms, stays at 15
    (check "envelope up" (samples-wrong 4000 #'level (lambda (c) (min 15 (+ 13 (floor c 307200))))) 0)
    (voice-start ch #x80 #xD8 3 1024)      ; again and again
    (check "envelope repeated" (samples-wrong 14000 #'level (lambda (c) (logand (+ 13 (floor c 307200)) 15))) 0)
    (voice-start ch #x80 #xD8 2 1024)
    (check "envelope off" (samples-wrong 1000 #'level (lambda (c) (declare (ignore c)) 13)) 0)))
(voice-start 2 #x80 #xF0 0 #x123)
(vb-write8 #x01000488 #x45) (vb-write8 #x0100048C #x06)
(check "a frequency written to a voice that sounds" (aref *vsu-pitch* 2) #x645)
(dolist (ch '(1 4 5))                    ; the interval: 6 * 3.84 ms, or none
  (voice-start ch #xA5 #xF0 0 1024)
  (check "interval" (samples-wrong 1200 (lambda () (ash (aref *vsu-intl* ch) -7)) (lambda (c) (if (< c (* 6 76800)) 1 0))) 0)
  (voice-start ch #x85 #xF0 0 1024)
  (check "no interval" (samples-wrong 1200 (lambda () (ash (aref *vsu-intl* ch) -7)) (lambda (c) (declare (ignore c)) 1)) 0))
(defun sweep-wrong (sweep ev1 n steps period)
  "channel 4 against STEPS, its frequencies one after the other each PERIOD cycles, :off for silence"
  (vb-write8 #x0100051C sweep)
  (voice-start 4 #x80 #xF0 ev1 (first steps))
  (samples-wrong n (lambda () (if (logbitp 7 (aref *vsu-intl* 4)) (aref *vsu-pitch* 4) -1))
                 (lambda (c) (let ((f (nth (min (floor c period) (- (length steps) 1)) steps))) (if (eq f :off) -1 f)))))
(check "sweep up" (sweep-wrong #x1A #x40 400 '(1000 1250 1562 1952 :off) 19200) 0)
(check "sweep to the highest frequency" (sweep-wrong #x19 #x40 400 '(1365 2047 :off) 19200) 0)
(check "sweep down, slow, by 3" (sweep-wrong #xB3 #x40 5000 '(1000 875 766 671 588) (* 3 8 19200)) 0)
(check "sweep not enabled" (sweep-wrong #x1A 0 400 '(1000) 19200) 0)
(check "sweep of interval 0" (sweep-wrong #x0A #x40 400 '(1000) 19200) 0)
(dotimes (i 32) (vb-write8 (+ #x01000280 (* i 4)) (logand (* i 37) 255)))
(let ((table (loop for i below 32 for b = (logand (* i 37) 255) collect (+ 1000 (if (> b 127) (- b 256) b)))))
  (check "modulation once" (sweep-wrong #x20 #x50 3000 (cons 1000 table) (* 2 19200)) 0)
  (check "modulation again" (sweep-wrong #x10 #x70 3000 (append (list 1000) table table table) 19200) 0))

;; 6. Hardware Timer & IRQ level 1 + V810 interrupt vector FFFFFE10h
(vb-write8 #x02000018 2)                 ; TLR = 2
(vb-write8 #x0200001C 0)                 ; THR = 0
(vb-write8 #x02000020 #x09)              ; TCR = TENABLE | TIMZINT
(timer-event)
(timer-event)
(check "timer zero status" (logand (vb-read8 #x02000020) 2) 2)
(check "timer irq level 1 pending" (vb-pending-irq-level) 1)

;; 7. Gamepad SCR hardware latch + signature bit 1
(vb-write8 #x02000028 #x84)
(check "gamepad signature bit 1" (logand (vb-read8 #x02000010) 2) 2)

(format t "vb_dev: ~D failures~%" *fails*)
