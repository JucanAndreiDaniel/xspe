;;;; dev.lisp - Atari ST hardware unit tests: bus errors, Shifter modes, MFP timers/IRQs, YM2149, PRG relocation.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.st)

(defun test-st-dev ()
  (setq *ram-size* #x00100000 *rom-size* 0)
  (st-power-on 1)

  ;; 1. Palette conversion (9-bit 0RRR0GGG0BBB -> 24-bit RGB)
  (say 0 "pal white " (hex (shifter-rgb #x0777) 6)
       " red " (hex (shifter-rgb #x0700) 6)
       " grn " (hex (shifter-rgb #x0070) 6)
       " blu " (hex (shifter-rgb #x0007) 6)
       " mid " (hex (shifter-rgb #x0421) 6))

  ;; 2. Shifter low/med/high planar decoding
  (st-write8 #xFF8201 #x02)
  (st-write8 #xFF8203 #x00)
  (st-write16 #xFF8240 #x0007)          ; colour 0: blue
  (st-write16 #xFF8242 #x0770)          ; colour 1: yellow
  (st-write16 #xFF8244 #x0070)          ; colour 2: green
  (st-write16 #xFF8246 #x0700)          ; colour 3: red
  (st-write16 #xFF825E #x0777)          ; colour 15: white

  ;; Low-res (mode 0, 4 planes): px0 = idx 15, px1 = idx 1, px2 = idx 2, px3 = idx 0
  (st-write8 #xFF8260 0)
  (st-write16 #x020000 #xC000)          ; plane 0: bits 15,14
  (st-write16 #x020002 #xA000)          ; plane 1: bits 15,13
  (st-write16 #x020004 #x8000)          ; plane 2: bit 15
  (st-write16 #x020006 #x8000)          ; plane 3: bit 15
  (shifter-render-line +first-active-line+)
  (say 0 "low p0 " (hex (screen-pixel 0 0) 6)
       " p1 " (hex (screen-pixel 2 0) 6)
       " p2 " (hex (screen-pixel 4 0) 6)
       " p3 " (hex (screen-pixel 6 0) 6))

  ;; Medium-res (mode 1, 2 planes): px0 = idx 3, px1 = idx 1, px2 = idx 2, px3 = idx 0
  (st-write8 #xFF8260 1)
  (st-write16 #x020000 #xC000)          ; plane 0: bits 15,14
  (st-write16 #x020002 #xA000)          ; plane 1: bits 15,13
  (shifter-render-line +first-active-line+)
  (say 0 "med p0 " (hex (screen-pixel 0 0) 6)
       " p1 " (hex (screen-pixel 1 0) 6)
       " p2 " (hex (screen-pixel 2 0) 6)
       " p3 " (hex (screen-pixel 3 0) 6))

  ;; High-res monochrome (mode 2, 1 plane): polarity bit 0 of palette 0
  (st-write16 #xFF8240 #x0000)          ; normal: 0=white, 1=black
  (st-write8 #xFF8260 2)
  (st-write16 #x020000 #x8000)          ; bit 15 set
  (shifter-render-line +first-active-line+)
  (say 0 "hi norm " (hex (screen-pixel 0 0) 6) " " (hex (screen-pixel 1 0) 6)
       " gpip " (hex (st-read8 #xFFFA01) 2))

  ;; 3. YM2149 PSG register select and R/W
  (st-write8 #xFF8800 7)                ; mixer register
  (st-write8 #xFF8802 #x38)
  (st-write8 #xFF8800 8)                ; channel A volume
  (st-write8 #xFF8802 #x0F)
  (st-write8 #xFF8800 7)
  (let ((r7 (st-read8 #xFF8800)))
    (declare (type u8 r7))
    (st-write8 #xFF8800 8)
    (say 0 "ym r7 " (hex r7 2) " r8 " (hex (st-read8 #xFF8800) 2)))

  ;; 4. MC68901 MFP Timer A delay mode & Timer B event-count mode + vectored IACK
  (st-write8 #xFFFA17 #x40)             ; VR = $40 (auto-EOI)
  (st-write8 #xFFFA07 #x21)             ; IERA = Timer A (bit 5) + Timer B (bit 0)
  (st-write8 #xFFFA13 #x21)             ; IMRA = Timer A + Timer B
  (st-write8 #xFFFA19 0)                ; stop Timer A
  (st-write8 #xFFFA1F 2)                ; TADR = 2
  (st-write8 #xFFFA19 1)                ; Timer A delay /4
  (st-write8 #xFFFA1B 0)                ; stop Timer B
  (st-write8 #xFFFA21 3)                ; TBDR = 3
  (st-write8 #xFFFA1B 8)                ; Timer B event-count
  ;; 3 pulses fire Timer B (channel 8 -> vector $48)
  (mfp-timer-b-pulse)
  (mfp-timer-b-pulse)
  (let ((before (m68k-irq *cpu*)))
    (declare (type u8 before))
    (mfp-timer-b-pulse)
    (let* ((ipl (m68k-irq *cpu*))
           (vec (m68k-bus-iack 6 +ivec-autovector+)))
      (declare (type u8 ipl) (type u16 vec))
      (say 0 "mfp tb before " (udec before) " ipl " (udec ipl) " vec " (hex vec 2)
           " after " (udec (m68k-irq *cpu*)))))
  ;; Advance enough CPU cycles for Timer A (2 * 4 = 8 MFP ticks ~= 27 CPU cycles -> use 40 cycles)
  (mfp-tick 40)
  (let* ((ipl (m68k-irq *cpu*))
         (vec (m68k-bus-iack 6 +ivec-autovector+)))
    (declare (type u8 ipl) (type u16 vec))
    (say 0 "mfp ta ipl " (udec ipl) " vec " (hex vec 2)))

  ;; 5. Unmapped address raises 68000 Bus Error (vector 2) cleanly
  (setq *bus-errors* 0)
  ;; Put Bus Error handler at $002000: MOVE.L #$BEEF0002, ($0800).W; ADD.W #14, A7; RTE (or just set D0 and halt/loop)
  ;; Simpler: execute a single 68000 instruction reading $00200000 (above 1 MiB RAM) and check vector 2 jump!
  (st-power-on 1)
  (st-ram-write32 #x0008 #x00002000)    ; vector 2 (Bus Error) -> $002000
  ;; At $001000: MOVE.B ($00200000).L, D0 -> 1039 0020 0000
  (st-write16 #x001000 #x1039)
  (st-write16 #x001002 #x0020)
  (st-write16 #x001004 #x0000)
  (setf (m68k-pc *cpu*) #x001000 (m68k-npc *cpu*) #x001000)
  (st-step *cpu*)
  (say 0 "berr count " (udec *bus-errors*) " pc " (hex (m68k-pc *cpu*) 6)
       " faddr " (hex (m68k-faddr *cpu*) 6))

  ;; 6. GEMDOS .PRG relocation check
  (let ((buf (stage-alloc 44)))
    (dotimes (i 44) (mem-write 8 (+ buf i) 0))
    ;; Header: magic $601A, tsize 4, dsize 4, bsize 4, ssize 0, absflag 0
    (mem-write 8 (+ buf 0) #x60) (mem-write 8 (+ buf 1) #x1A)
    (mem-write 8 (+ buf 5) 4)           ; tsize = 4
    (mem-write 8 (+ buf 9) 4)           ; dsize = 4
    (mem-write 8 (+ buf 13) 4)          ; bsize = 4
    ;; TEXT: 4E71 4E71
    (mem-write 8 (+ buf 28) #x4E) (mem-write 8 (+ buf 29) #x71)
    (mem-write 8 (+ buf 30) #x4E) (mem-write 8 (+ buf 31) #x71)
    ;; DATA: longword $00000002 (relocated -> $010102)
    (mem-write 8 (+ buf 35) #x02)
    ;; Reloc table at offset 36: first = 4, end = 0
    (mem-write 8 (+ buf 39) 4)
    (mem-write 8 (+ buf 40) 0)
    (let ((rc (prg-load-bytes buf 41)))
      (declare (type s32 rc))
      (say 0 "prg rc " (udec rc) " entry " (hex *prg-entry* 6)
           " reloc " (hex (st-ram-read32 #x010104) 6)
           " bp_tbase " (hex (st-ram-read32 #x010008) 6))))
  (test-st-sound))

;; 7. The YM2149 through the CPU's bus: a square of 2048 cycles, its period counted in the frames that the host gets, the
;; same after a save and a load of the state in the middle of it, and silence at volume 0 (soundcatch.lisp keeps the frames)
(defun caught-frames (n)
  "the frames of N CPU cycles from an empty block on, as the bits of their left side"
  (sound-frames-restart)
  (setq lib::*got* nil)
  (dotimes (i (floor n 64)) (st-cycles 64))
  (mapcar #'car (reverse lib::*got*)))

(defun heard (frames) (if (find-if-not #'zerop frames) 1 0))

(defun test-st-sound ()
  (st-power-on 1)
  (say 0 "ym port a " (hex (progn (m68k-bus-write8 #xFF8800 14) (st-read8 #xFF8800)) 2))
  ;; the chip is on the upper half of the bus: a word or a long write is one byte to each of its places, an odd address none
  (m68k-bus-write16 #xFF8800 #x0B12) (m68k-bus-write16 #xFF8802 #x3456)
  (say 0 "ym by words r11 " (hex (st-read16 #xFF8800) 4))
  (m68k-bus-write32 #xFF8800 #x0C007800)
  (say 0 "ym by a long r12 " (hex (st-read16 #xFF8800) 4))
  (m68k-bus-write8 #xFF8801 11) (m68k-bus-write8 #xFF8803 #x55)
  (say 0 "ym by odd bytes r12 " (hex (st-read8 #xFF8800) 2) " odd " (hex (st-read8 #xFF8801) 2))
  (loop for (r v) in '((0 #x20) (1 0) (7 #x3E) (8 #x0F))   ; 32 x 64 cycles a period, 3.9 kHz; tone A alone, volume 15
        do (m68k-bus-write8 #xFF8800 r)
           (m68k-bus-write8 #xFF8802 v))
  (let* ((frames (caught-frames 100032))
         (rises (lib::sound-rises frames (lambda (bits) (zerop (logand bits #x7FFFFFFF)))))     ; from 0
         (periods (- (length rises) 1))
         (span (- (car (last rises)) (first rises)))
         (want (floor (* periods 2048 48000) 8021247)))
    (format t "ym: ~D periods in ~D frames of ~D, the clock gives ~D: ~A~%"
            periods span (length frames) want (if (<= (abs (- span want)) 1) "right" "wrong")))
  (let* ((saved (lib::sound-state-save
                 '(sys.st::*sound-phase* sys.st::*psg-clocks* dev.audio.ay8910:*ay-regs* dev.audio.ay8910::*ay-cnt*
                   dev.audio.ay8910::*ay-out* dev.audio.ay8910::*ay-noise-cnt* dev.audio.ay8910::*ay-noise-out*
                   dev.audio.ay8910::*ay-noise-lfsr* dev.audio.ay8910::*ay-env-cnt* dev.audio.ay8910::*ay-env-step*
                   dev.audio.ay8910::*ay-env-holding*)))
         (on (caught-frames 50048)))
    (dev.audio.ay8910:ay-reset)
    (lib::sound-state-load saved)
    (let ((again (caught-frames 50048)))
      (format t "ym: after the load heard ~D, the same ~A~%" (heard again) (if (equal on again) "yes" "no"))))
  (m68k-bus-write8 #xFF8800 8)
  (m68k-bus-write8 #xFF8802 0)
  (format t "ym: volume 0 heard ~D~%" (heard (caught-frames 50048))))

#+ctil (test-st-dev)
