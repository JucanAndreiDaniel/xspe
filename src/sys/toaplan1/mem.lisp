;;;; mem.lisp - Toaplan 1 68000 24-bit memory map, video/sound/JAMMA wiring.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; 68000 memory map:
;;;;   000000h-07FFFFh  512 KiB Program ROM
;;;;   080000h-08FFFFh   64 KiB Work RAM
;;;;   0C0000h-0C07FFh    2 KiB RGB555 Palette RAM (1024 entries)
;;;;   100000h-10FFFFh   64 KiB 4-layer Tilemap RAM
;;;;   140000h-1407FFh    2 KiB Sprite RAM (128 sprites)
;;;;   180000h-180FFFh    4 KiB The 2 KiB RAM shared with the Z80, on the odd (low) bytes
;;;;   1C0000h-1C001Fh   32 B   Scroll registers
;;;;   1D0001h                  Sound reset (W, a 0 only): the Z80 and the YM3812
;;;;
;;;; The shared RAM and the sound reset are the board's ([MAME-ARCADE], docs/refs.md, src/mame/toaplan/toaplan1.cpp,
;;;; lines 986-996); the inputs are on the Z80's ports (z80bus.lisp). Work RAM's size, the palette, tile and
;;;; sprite RAM and the scroll registers are NOT the board's: it has video controllers there, not written yet.

(in-package :sys.toaplan1)

;; Work RAM
(define-code-watch :base #x080000 :bytes #x10000 :views (0))

(defun tp1-mem-power-on ()
  (dotimes (i #x10000) (mem-write 8 (+ +ram+ i) 0))
  nil)

;; the scroll registers are words, their high byte at the even address.  A word drops A0 and is its two bytes, the even
;; one first.  The Z80 catches up with the 68000 before an access to the RAM that they share
(defbusmap tp1 (:bits 24 :sizes (8 16) :width 8 :order :be :aligned :even :peek (8) :open #xFF)
  (prom    #x000000 #x80000 :rom +prom+ :wraps *prom-size* :when (> *prom-size* 0))
  (no-prom #x000000 #x80000 :read 0)
  (ram     #x080000 #x10000 :ram +ram+ :after-write (code-line-check a))
  (palram  #x0C0000 #x00800 :ram +palram+)
  (tmap    #x100000 #x10000 :ram +tmap+)
  (sprram  #x140000 #x00800 :ram +sprram+)
  (shram   #x180000 #x01000 :lane (1 2) :ram +shram+ :before (z80-catch-up))
  (vid-hi  (:decode #xFFFFE1 #x1C0000) :value (ldb (byte 8 8) (aref *vid-regs* (ash off -1))))
  (vid-lo  (:decode #xFFFFE1 #x1C0001) :value (ldb (byte 8 0) (aref *vid-regs* (ash off -1))))
  (snd-rst #x1D0001 1 :write (tp1-sound-reset-write v)))

(defun tp1-peek16 (a)
  (declare (type u32 a))
  (tp1-read16 a))

;;; ---- 68000 Bus Callbacks (redefining src/isa/m68k/bus.lisp) ------------------------------------

(defun isa.m68k::m68k-bus-read8 (a)
  (declare (type u32 a))
  (let ((v (tp1-read8 a))) (tp1-cycles +bus-clocks+) v))

(defun isa.m68k::m68k-bus-read16 (a)
  (declare (type u32 a))
  (let ((v (tp1-read16 a))) (tp1-cycles +bus-clocks+) v))

(defun isa.m68k::m68k-bus-read32 (a)
  (declare (type u32 a))
  (let ((hi (isa.m68k::m68k-bus-read16 a))
        (lo (isa.m68k::m68k-bus-read16 (wrap 32 (+ a 2)))))
    (declare (type u16 hi lo))
    (logior (ash hi 16) lo)))

(defun isa.m68k::m68k-bus-write8 (a v)
  (declare (type u32 a) (type u8 v))
  (tp1-write8 a v) (tp1-cycles +bus-clocks+) nil)

(defun isa.m68k::m68k-bus-write16 (a v)
  (declare (type u32 a) (type u16 v))
  (tp1-write16 a v) (tp1-cycles +bus-clocks+) nil)

(defun isa.m68k::m68k-bus-write32 (a v)
  (declare (type u32 a v))
  (isa.m68k::m68k-bus-write16 a (ash v -16))
  (isa.m68k::m68k-bus-write16 (wrap 32 (+ a 2)) (logand v #xFFFF))
  nil)

(defun isa.m68k::m68k-bus-peek16 (a)
  (declare (type u32 a))
  (tp1-peek16 a))

(defun isa.m68k::m68k-bus-iack (level ivec)
  (declare (type u8 level) (type u16 ivec) (ignore ivec))
  (when (= level 4)
    (setf (m68k-irq *cpu*) 0))
  +ivec-autovector+)
