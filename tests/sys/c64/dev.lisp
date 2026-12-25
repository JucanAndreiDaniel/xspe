;;;; dev.lisp - C64 unit tests: 6510 $00/$01 PLA banking, CIA1/CIA2 timers & IRQ/NMI, VIC-II bank/text/bitmap modes, the SID.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.c64)

(defparameter *fails* 0)
(defun check (label got want)
  (unless (= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~X, want ~X~%" label got want)))

(setq *basic-size* #x2000 *kernal-size* #x2000 *chargen-size* 0)
(dotimes (i #x2000)
  (mem-write 8 (+ +basic+ i) #xBA)
  (mem-write 8 (+ +kernal+ i) #xEE))
(c64-power-on)

;; 1. PLA banking via 6510 port $00/$01 (LORAM=bit0, HIRAM=bit1, CHAREN=bit2)
;; Default: DDR=#x2F, POR=#x37 -> bits 2:0 = 7 (BASIC + KERNAL + I/O)
(check "pla default bits 7" (c64-pla-bits) 7)
(check "BASIC visible at A000" (c64-read8 #xA000) #xBA)
(check "KERNAL visible at E000" (c64-read8 #xE000) #xEE)
;; Writes to BASIC/KERNAL regions go through to underlying RAM
(c64-write8 #xA000 #x11)
(c64-write8 #xE000 #x22)
(check "BASIC still reads ROM" (c64-read8 #xA000) #xBA)
(check "KERNAL still reads ROM" (c64-read8 #xE000) #xEE)
;; Switch to $35 (LORAM=1, HIRAM=0, CHAREN=1): RAM at A000 and E000, I/O at D000
(setf (m6502-por *cpu*) #x35)
(check "RAM visible at A000 (35)" (c64-read8 #xA000) #x11)
(check "RAM visible at E000 (35)" (c64-read8 #xE000) #x22)
(c64-write8 #xD020 #x05)
(check "VIC border writable in I/O (35)" (logand (c64-read8 #xD020) #x0F) #x05)
;; Switch to $33 (CHAREN=0): Character ROM visible at D000
(setf (m6502-por *cpu*) #x33)
(check "CHARGEN visible at D008 ('A' row 0 = 18h)" (c64-read8 #xD008) #x18)
;; Switch to $34 (LORAM=0, HIRAM=0): all RAM even at D000
(setf (m6502-por *cpu*) #x34)
(c64-write8 #xD020 #x99)
(check "RAM visible at D020 (34)" (c64-read8 #xD020) #x99)
;; Restore I/O ($35) and confirm VIC $D020 was untouched
(setf (m6502-por *cpu*) #x35)
(check "VIC border preserved under RAM write" (logand (c64-read8 #xD020) #x0F) #x05)

;; 2. Color RAM ($D800-$DBFF) keeps low 4 bits, reads high nibble F
(c64-write8 #xD800 #x3A)
(check "color RAM nibble" (c64-read8 #xD800) #xFA)

;; 3. CIA1 Timer A -> IRQ and Timer B cascading Timer A underflows
(c64-write8 #xDC0D #x7F)                ; clear all CIA1 IRQ masks
(c64-read8 #xDC0D)                      ; clear pending flags
(c64-write8 #xDC04 4) (c64-write8 #xDC05 0) ; TA latch = 4
(c64-write8 #xDC06 1) (c64-write8 #xDC07 0) ; TB latch = 1
(c64-write8 #xDC0D #x82)                ; enable TB IRQ (bit 1)
(c64-write8 #xDC0F #x51)                ; TB: start, force load, count TA underflows (bits 6..5 = 10)
(c64-write8 #xDC0E #x11)                ; TA: start, force load
(dotimes (i 10) (cia-tick))
(check "cia1 cascade TB sets CPU IRQ" (m6502-irq *cpu*) 1)
(check "cia1 ICR reports TB+TA+IRQ" (logand (c64-read8 #xDC0D) #x83) #x83)
(check "cia1 ICR read clears CPU IRQ" (m6502-irq *cpu*) 0)

;; 4. CIA2 Timer A -> falling-edge NMI, and CIA2 PRA selects VIC-II 16 KiB bank
(c64-write8 #xDD0D #x7F)
(c64-read8 #xDD0D)
(setf (m6502-nmi *cpu*) 0)
(c64-write8 #xDD04 2) (c64-write8 #xDD05 0)
(c64-write8 #xDD0D #x81)                ; enable CIA2 TA NMI
(c64-write8 #xDD0E #x19)                ; one-shot, force load, start
(dotimes (i 4) (cia-tick))
(check "cia2 TA triggers NMI" (m6502-nmi *cpu*) 1)
(c64-read8 #xDD0D)
(c64-write8 #xDD00 #x02)                ; bits 1..0 = 10b -> bank 1 ($4000)
(check "vic bank 1 ($4000)" (cia-vic-bank) #x4000)
(c64-write8 #xDD00 #x03)                ; back to bank 0 ($0000)
(check "vic bank 0 ($0000)" (cia-vic-bank) #x0000)

;; 5. VIC-II Standard Bitmap Mode (BMM=1, MCM=0) rendering test
(c64-write8 #xD020 1)                   ; white border
(c64-write8 #xD011 #x3B)                ; BMM=1, DEN=1
(c64-write8 #xD016 #xC8)                ; MCM=0
(c64-write8 #xD018 #x18)                ; screen $0400, bitmap $2000
(mem-write 8 (+ +ram+ #x0400) #x26)     ; cell 0: fg=2 (red), bg=6 (blue)
(mem-write 8 (+ +ram+ #x2000) #xF0)     ; row 0: left 4 px fg, right 4 px bg
(loop for line from +first-vis-line+ to 51 do (vic-render-line line)) ; lines 15..51 -> vis-y = 0..36
(check "bitmap border pixel white" (screen-pixel 0 36) (aref *vic-pal* 1))
(check "bitmap fg pixel red" (screen-pixel 32 36) (aref *vic-pal* 2))
(check "bitmap bg pixel blue" (screen-pixel 36 36) (aref *vic-pal* 6))

;; 6. The SID through the CPU's bus: a sawtooth of 1024 cycles, its period counted in the frames that the host gets, the
;; same after a save and a load of the state in the middle of it, and silence at volume 0 (soundcatch.lisp keeps the frames)
(defun cycles (n) (dotimes (i n) (c64-tick-cycle)))
(defun caught-frames (n)
  "the frames of N cycles from an empty block on, as the bits of their left side"
  (sound-frames-restart)
  (setq lib::*got* nil)
  (cycles n)
  (mapcar #'car (reverse lib::*got*)))
(c64-power-on)
(setf (m6502-por *cpu*) #x35)
(loop for (a v) in '((#xD400 #x00) (#xD401 #x40)       ; 4000h a cycle: 1024 cycles a period, 962.1 Hz
                     (#xD405 #x00) (#xD406 #xF0)       ; attack 0, sustain 15
                     (#xD418 #x0F) (#xD404 #x21))      ; volume 15, sawtooth, gate
      do (isa.m6502::m6502-bus-write8 a v))
(cycles 3000)                           ; past the attack
(check "ENV3 of voice 1 alone" (c64-read8 #xD41C) 0)
(let* ((frames (caught-frames 100000))
       (rises (lib::sound-rises frames (lambda (bits) (logbitp 31 bits))))     ; from below 0
       (periods (- (length rises) 1))
       (span (- (car (last rises)) (first rises)))
       (want (floor (* periods 1024 48000) 985248)))    ; the frames that the clock gives, floored
  (check "frames caught" (length frames) 4864)
  (format t "sid: ~D periods in ~D frames, the clock gives ~D~%" periods span want)
  (check "the tone's period is the registers' and the clock's" (if (<= (abs (- span want)) 1) 1 0) 1))
(let* ((saved (lib::sound-state-save
               '(sys.c64::*sound-phase* dev.audio.sid:*sid-regs* dev.audio.sid:*sid-acc*
                 dev.audio.sid::*sid-lfsr* dev.audio.sid::*sid-wave* dev.audio.sid:*sid-env* dev.audio.sid::*sid-env-state*
                 dev.audio.sid::*sid-env-cnt* dev.audio.sid::*sid-env-exp* dev.audio.sid::*sid-prev-bit19*
                 dev.audio.sid::*sid-msb-rise* dev.audio.sid::*sid-vlp* dev.audio.sid::*sid-vbp* dev.audio.sid::*sid-vhp*
                 dev.audio.sid::*sid-out*)))
       (on (caught-frames 20000)))
  (dev.audio.sid:sid-reset)
  (lib::sound-state-load saved)
  (let ((again (caught-frames 20000)))
    (check "a tone after the load" (if (find-if-not #'zerop again) 1 0) 1)
    (check "the tone goes on from the state" (if (equal on again) 1 0) 1)))
(c64-write8 #xD418 0)
(check "volume 0 is silence" (count-if-not #'zerop (caught-frames 20000)) 0)
;; D418h volume samples with no voice on: 15 and 0 in turn each 1000 cycles are heard
(c64-power-on)
(setf (m6502-por *cpu*) #x35)
(sound-frames-restart)
(setq lib::*got* nil)
(dotimes (i 12)
  (c64-write8 #xD418 (if (evenp i) 15 0))
  (cycles 1000))
(let* ((ls (mapcar #'car lib::*got*))
       (nz (count-if-not #'zerop ls))
       (zr (count-if #'zerop ls)))
  (check "D418h volume samples heard" (if (and (> nz 100) (> zr 100)) 1 0) 1))

(format t "c64_dev: ~D failures~%" *fails*)
