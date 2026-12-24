;;;; dev.lisp - Neo Geo hardware unit tests: memory map, backup RAM lock, palette banks, shadow mode, LSPC2 VRAM/IRQs, Z80 latch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.neogeo)

(defparameter *fails* 0)
(defun check (label got want)
  (unless (= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~X, want ~X~%" label got want)))

(defun load-minimal-prom ()
  (setq *prom-size* #x400 *bios-size* 0 *srom-size* 0 *crom-size* 0 *mrom-size* 0)
  (dotimes (i #x400) (mem-write 8 (+ +prom+ i) 0))
  (mem-write 32 (+ +prom+ 0) #x0010F000 :be)  ; SSP
  (mem-write 32 (+ +prom+ 4) #x00000100 :be)) ; PC

(load-minimal-prom)
(neogeo-power-on)

;; 1. Work RAM and mirrors (100000h..1FFFFFh)
(ng-write16 #x100010 #xA55A)
(check "wram read" (ng-read16 #x100010) #xA55A)
(check "wram mirror" (ng-read16 #x110010) #xA55A)

;; 2. Backup RAM (D00000h) lock/unlock via 3A000Dh / 3A001Dh
(ng-write16 #xD00000 #x1111)                 ; locked: ignored
(check "sram locked ignores write" (ng-read16 #xD00000) 0)
(ng-write8 #x3A001D 0)                       ; REG_SRAMUNLOCK
(ng-write16 #xD00000 #xCAFE)
(check "sram unlocked writes" (ng-read16 #xD00000) #xCAFE)
(ng-write8 #x3A000D 0)                       ; REG_SRAMLOCK
(ng-write16 #xD00000 #xDEAD)                 ; locked again
(check "sram relocked preserves" (ng-read16 #xD00000) #xCAFE)

;; 3. Palette RAM dual banks (3A000Fh / 3A001Fh) and shadow mode (3A0011h / 3A0001h)
(ng-write16 #x400002 #x4F00)                 ; bank 0 colour 1 = full red (R=31, dark=0 -> FF0000h)
(check "pal bank 0 red" (neo-colour-rgb (ng-read16 #x400002)) #xFF0000)
(ng-write8 #x3A000F 0)                       ; REG_PALBANK1
(check "pal bank 1 starts zero" (ng-read16 #x400002) 0)
(ng-write16 #x400002 #x20F0)                 ; bank 1 colour 1 = full green (00FF00h)
(check "pal bank 1 green" (neo-colour-rgb (ng-read16 #x400002)) #x00FF00)
(ng-write8 #x3A0011 0)                       ; REG_SHADOW
(check "shadow dims green" (neo-colour-rgb (ng-read16 #x400002)) #x007D00)
(ng-write8 #x3A0001 0)                       ; REG_NOSHADOW
(ng-write8 #x3A001F 0)                       ; REG_PALBANK0
(check "pal bank 0 preserved" (ng-read16 #x400002) #x4F00)

;; 4. Watchdog kick and controller / DIP / MVS vs AES status
(ng-write8 #x300001 0)
(check "watchdog kick counted" *watchdog-kicks* 1)
(check "dipsw default FF" (ng-read8 #x300001) #xFF)
(check "status_b MVS bit 7 set" (logand (ng-read8 #x380000) #x80) #x80)
(setq *aes-mode* 1)
(check "status_b AES bit 7 clear" (logand (ng-read8 #x380000) #x80) 0)
(setq *aes-mode* 0)
(pad-set 0 #x0111)                           ; Up (bit 0), A (bit 4), Start (bit 8)
(check "p1cnt active-low" (ng-read8 #x300000) #xEE)
(check "p1 start active-low" (logand (ng-read8 #x380000) 1) 0)

;; 5. LSPC2 VRAM auto-increment and VBlank IRQ generation + ack
(ng-write16 #x3C0004 2)                      ; REG_VRAMMOD = +2
(ng-write16 #x3C0000 #x7002)                 ; REG_VRAMADDR = 7002h
(ng-write16 #x3C0002 #x1234)
(ng-write16 #x3C0002 #x5678)
(ng-write16 #x3C0000 #x7002)
(check "vram word 7002" (ng-read16 #x3C0002) #x1234)
(ng-write16 #x3C0000 #x7004)
(check "vram word 7004" (ng-read16 #x3C0002) #x5678)

;; Advance 224 scanlines to reach VBlank (level 1 IRQ)
(ng-cycles (* 224 +line-clocks+))
(check "vblank line 224" *vline* 224)
(check "vblank irq level 1" (m68k-irq *cpu*) 1)
(ng-write16 #x3C000C 4)                      ; REG_IRQACK bit 2 (VBlank)
(check "vblank irq cleared" (m68k-irq *cpu*) 0)

;; 6. Z80 sound command/NMI round-trip
;; Z80 ROM: 0000: F3 (DI), 31 F0 FF (LD SP, FFF0), 76 (HALT), 18 FD (JR -3)
;;          0066: DB 00 (IN A,(0)), C6 10 (ADD A,10h), D3 0C (OUT (0Ch),A), ED 45 (RETN)
(setq *mrom-size* #x100)
(dotimes (i #x100) (mem-write 8 (+ +mrom+ i) 0))
(let ((main '(#xF3 #x31 #xF0 #xFF #x76 #x18 #xFD))
      (nmi  '(#xDB #x00 #xC6 #x10 #xD3 #x0C #xED #x45)))
  (dotimes (i (length main)) (mem-write 8 (+ +mrom+ i) (nth i main)))
  (dotimes (i (length nmi)) (mem-write 8 (+ +mrom+ #x66 i) (nth i nmi))))
(z80-power-on)
(setq *now* 0)
(ng-cycles 300)
(ng-write8 #x320000 #x25)                    ; send sound command 25h -> Z80 NMI
(ng-cycles 600)
(check "z80 sound reply" (ng-read8 #x320000) #x35)
;; a read of ports 08h to 0Bh takes the window's bank from the port address's high byte; past its end the ROM begins again
(let ((size *mrom-size*) (a0 (+ +mrom+ #x5000)) (a1 (+ +mrom+ #x6000)))
  (setq *mrom-size* #x8000)
  (mem-write 8 a0 #x51)
  (mem-write 8 a1 #x62)
  (isa.z80::z80-io-read8 #x0509)
  (check "z80 bank of E000h" (isa.z80::z80-bus-read8 #xE000) #x51)
  (isa.z80::z80-io-read8 #x070A)
  (check "z80 bank past the ROM's end" (isa.z80::z80-bus-read8 #xC000) #x62)
  (setq *mrom-size* 0)
  (check "z80 without a ROM halts" (isa.z80::z80-bus-read8 #xC000) #x76)
  (setq *mrom-size* size))

;; 7. A peek shows what a read gives where the read changes nothing: the memory card, the inputs, the sound's last answer
(ng-write16 #x800006 #x0077)
(check "peek of the memory card" (ng-peek16 #x800006) #xFF77)
(setq *p1-cnt* #xE1 *dipsw* #xD2 *p2-cnt* #xE3)
(check "peek of p1cnt and the switches" (ng-peek16 #x300000) #xE1D2)
(check "peek of the sound's answer" (ng-peek16 #x320000) #x35FF)
(check "peek of p2cnt" (ng-peek16 #x340000) #xE3FF)
(check "peek of status_b" (ng-peek16 #x380000) (ng-read16 #x380000))
(check "peek where nothing answers" (ng-peek16 #xE00000) 0)

;; 7. the YM2610 through the Z80's ports: one FM operator heard at the period that its registers and the 8 MHz give
(defun ym (reg val) (z80-io-write8 4 reg) (z80-io-write8 5 val))
(defun heard-rising (frames)
  "advance by FRAMES frames at 48 kHz -> how many times the left side came up through zero, and frames not zero"
  (setq lib::*got* nil)
  (let ((up 0) (loud 0) (low nil))
    (setq *now* (+ *now* (floor (* frames 24000000) 48000)))
    (z80-catch-up)
    (dolist (f (reverse lib::*got*))
      (let ((l (car f)))
        (unless (= (logand l #x7FFFFFFF) 0) (setq loud (+ loud 1)))
        (cond ((logbitp 31 l) (setq low t))
              ((and low (/= l 0)) (setq up (+ up 1) low nil)))))
    (values up loud)))
(setq *mrom-size* 0 *now* 0)
(z80-power-on)
(neogeo-audio-power-on)
(ym #x31 #x01) (ym #x41 0) (ym #x45 #x7F) (ym #x49 #x7F) (ym #x4D #x7F)   ; one operator alone, MUL 1
(ym #x51 #x1F) (ym #x61 0) (ym #x71 0) (ym #x81 #x0F)
(ym #xA5 #x22) (ym #xA1 #x6A)                ; block 4, F-number 26Ah: 618 * 2^3 * (8000000/144) / 2^20 = 261.9 Hz
(ym #xB1 #x07) (ym #xB5 #xC0)
(ym #x28 #xF1)
(multiple-value-bind (up loud) (heard-rising 48000)
  (check "ym2610 tone period (261.9 Hz over a second)" (if (<= 260 up 263) 1 0) 1)
  (check "ym2610 tone heard" (if (> loud 40000) 1 0) 1))
(ym #x41 #x7F)
(heard-rising 4800)
(multiple-value-bind (up loud) (heard-rising 4800)
  (declare (ignore up))
  (check "ym2610 silent at volume 0" loud 0))

;; 7. the YM2610 through the Z80's ports: one FM operator heard at the period that its registers and the 8 MHz give
(defun ym (reg val) (z80-io-write8 4 reg) (z80-io-write8 5 val))
(defun heard-rising (frames)
  "advance by FRAMES frames at 48 kHz -> how many times the left side came up through zero, and frames not zero"
  (setq lib::*got* nil)
  (let ((up 0) (loud 0) (low nil))
    (setq *now* (+ *now* (floor (* frames 24000000) 48000)))
    (z80-catch-up)
    (dolist (f (reverse lib::*got*))
      (let ((l (car f)))
        (unless (= (logand l #x7FFFFFFF) 0) (setq loud (+ loud 1)))
        (cond ((logbitp 31 l) (setq low t))
              ((and low (/= l 0)) (setq up (+ up 1) low nil)))))
    (values up loud)))
(setq *mrom-size* 0 *now* 0)
(z80-power-on)
(neogeo-audio-power-on)
(ym #x31 #x01) (ym #x41 0) (ym #x45 #x7F) (ym #x49 #x7F) (ym #x4D #x7F)   ; one operator alone, MUL 1
(ym #x51 #x1F) (ym #x61 0) (ym #x71 0) (ym #x81 #x0F)
(ym #xA5 #x22) (ym #xA1 #x6A)                ; block 4, F-number 26Ah: 618 * 2^3 * (8000000/144) / 2^20 = 261.9 Hz
(ym #xB1 #x07) (ym #xB5 #xC0)
(ym #x28 #xF1)
(multiple-value-bind (up loud) (heard-rising 48000)
  (check "ym2610 tone period (261.9 Hz over a second)" (if (<= 260 up 263) 1 0) 1)
  (check "ym2610 tone heard" (if (> loud 40000) 1 0) 1))
(ym #x41 #x7F)
(heard-rising 4800)
(multiple-value-bind (up loud) (heard-rising 4800)
  (declare (ignore up))
  (check "ym2610 silent at volume 0" loud 0))

(format t "neogeo_dev: ~D failures~%" *fails*)
