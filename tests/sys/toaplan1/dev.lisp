;;;; dev.lisp - Toaplan 1 hardware unit tests: 4-layer tilemap, sprites, palette; the Z80 bus and the YM3812.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.toaplan1)

(defparameter *fails* 0)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~X want ~X~%" name got want)))

(defun run-tests ()
  (setq *audio-on* 0)
  (tp1-power-on)
  ;; 1. Palette RAM (1024 RGB555 entries): BG color 1 = Red, Sprite color 512+2 = Green
  (tp1-write16 #x0C0002 #x7C00)
  (tp1-write16 #x0C0404 #x03E0)
  ;; 2. Tile #1 (color 1) in BG0 (0,0) and Sprite #1 (color 2) at (32,16)
  (dotimes (i 32) (mem-write 8 (+ +tchr+ 32 i) #x11))
  (dotimes (i 128) (mem-write 8 (+ +schr+ 128 i) #x22))
  (tp1-write16 #x100000 #x0000) (tp1-write16 #x100002 #x0001)
  (tp1-write16 #x140000 #x0001) (tp1-write16 #x140002 #x0000)
  (tp1-write16 #x140004 #x0020) (tp1-write16 #x140006 #x0010)
  (tp1-video-render)
  (chk "tile-red" (tp1-pixel 2 2) #xFF0000)
  (chk "spr-grn"  (tp1-pixel 36 20) #x00FF00)
  (chk "bg-blk"   (tp1-pixel 200 100) #x000000)

  ;; 3. The RAM shared with the Z80, on the low bytes only
  (tp1-write8 #x180001 #x5A)
  (tp1-write8 #x180000 #x11)
  (chk "shram" (tp1-read16 #x180000) #xFF5A)
  (chk "shram z80" (isa.z80::z80-bus-read8 #x8000) #x5A)
  (isa.z80::z80-bus-write8 #x87FF #xA5)
  (chk "shram end" (tp1-read8 #x180FFF) #xA5)

  ;; 4. The Z80's ports: inputs, and the YM3812 at 60h and 61h
  (setq *in-p1* 1 *in-p2* 2 *in-sys* 3 *dsw-a* 4 *dsw-b* 5 *jumpers* 6)
  (chk "ports" (logior (ash (isa.z80::z80-io-read8 #x00) 20) (ash (isa.z80::z80-io-read8 #x10) 16)
                       (ash (isa.z80::z80-io-read8 #x20) 12) (ash (isa.z80::z80-io-read8 #x40) 8)
                       (ash (isa.z80::z80-io-read8 #x50) 4) (isa.z80::z80-io-read8 #x70))
       #x123456)
  (dolist (w '((#x20 #x21) (#x23 #x21) (#x40 #x10) (#x43 #x00) (#x60 #xF0) (#x63 #xF0) (#x80 #x0F) (#x83 #x0F)
               (#xA0 #x98) (#xB0 #x31)))
    (isa.z80::z80-io-write8 #x60 (first w))
    (isa.z80::z80-io-write8 #x61 (second w)))
  (let ((last 0) (changes 0))
    (dotimes (i 200)
      (tp1-audio-advance +line-clocks+)
      (let ((v (ym3812-out)))
        (when (/= v last) (setq changes (+ changes 1) last v))))
    (chk "audio-nz" (if (> *audio-nonzero* 0) 1 0) 1)
    (chk "tone moves" (if (> changes 20) 1 0) 1))

  ;; 5. Timer 1 raises the IRQ (FFh: one step, every 4 samples); the sound reset (a 0 only) takes it and the tone away
  (isa.z80::z80-io-write8 #x60 #x02) (isa.z80::z80-io-write8 #x61 #xFF)
  (isa.z80::z80-io-write8 #x60 #x04) (isa.z80::z80-io-write8 #x61 #x01)
  (tp1-audio-advance +line-clocks+)
  (tp1-audio-advance +line-clocks+)
  (chk "irq" (ym3812-irq-p) 1)
  (chk "status" (isa.z80::z80-io-read8 #x60) #xC6)
  (tp1-write8 #x1D0001 1)
  (chk "no reset by 1" (ym3812-irq-p) 1)
  (tp1-write8 #x1D0001 0)
  (chk "reset irq" (ym3812-irq-p) 0)
  (tp1-audio-advance +line-clocks+)
  (chk "reset tone" (logand (ym3812-out) #xFFFFFFFF) 0)

  (format t "toaplan1_dev: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "toaplan1_dev failed")))

(run-tests)
