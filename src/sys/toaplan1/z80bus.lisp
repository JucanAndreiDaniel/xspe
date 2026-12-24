;;;; z80bus.lisp - Toaplan 1 Z80 sound CPU: its ROM, the RAM shared with the 68000, and its I/O ports.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MAME-ARCADE] (docs/refs.md) src/mame/toaplan/toaplan1.cpp, lines 1072-1089, the board of the 68000 map at line 986
;;;; (facts only). 28 MHz / 8 = 3.5 MHz.
;;;;
;;;;   memory 0000h-7FFFh  Sound ROM (32 KiB)
;;;;          8000h-87FFh  2 KiB RAM shared with the 68000
;;;;   ports  00h  player 1 (R)            40h  DIP switches A (R)
;;;;          10h  player 2 (R)            50h  DIP switches B (R)
;;;;          20h  coins, start, test (R)  60h  YM3812 address (W) / status (R)
;;;;          30h  coin counters and       61h  YM3812 data (W)
;;;;               lockout (W, ignored)    70h  territory jumpers (R)
;;;;
;;;; The inputs are active high. Which game value the jumpers and DIP switches take is the game's: they read 0.
;;;; The YM3812's IRQ is the Z80's.

(in-package :sys.toaplan1)

(declaim (type u64 *z80-master*)
         (type u8 *in-p1* *in-p2* *in-sys* *dsw-a* *dsw-b* *jumpers*))
(defparameter *z80-master* 0 "the Z80's time, in sevenths of a master clock")
(defparameter *in-p1* 0)
(defparameter *in-p2* 0)
(defparameter *in-sys* 0)
(defparameter *dsw-a* 0)
(defparameter *dsw-b* 0)
(defparameter *jumpers* 0)

(defun z80-power-on ()
  (z80-reset *z80*)
  (setq *z80-master* 0 *z80-insns* 0 *in-p1* 0 *in-p2* 0 *in-sys* 0 *dsw-a* 0 *dsw-b* 0 *jumpers* 0)
  (dotimes (i #x0800) (mem-write 8 (+ +shram+ i) 0))
  nil)

(defun z80-catch-up ()
  (if (= *srom-size* 0)
      (setq *z80-master* (* *now* 7))
      (let ((cpu *z80*) (target (* *now* 7)))
        (declare (type z80 cpu) (type u64 target))
        (loop while (< *z80-master* target) do
          (setf (z80-irq cpu) (ym3812-irq-p))
          (let ((before (z80-cycles cpu)))
            (declare (type u64 before))
            (z80-step cpu)
            (setq *z80-insns* (wrap 64 (+ *z80-insns* 1))
                  *z80-master* (+ *z80-master* (* (max 4 (- (z80-cycles cpu) before)) +z80-sevenths+)))))))
  nil)

(defun tp1-sound-reset ()
  "the 68000's write of 0 at 1D0001h: the Z80 and the YM3812 reset"
  (z80-catch-up)
  (z80-reset *z80*)
  (ym3812-reset)
  nil)

(defun tp1-sound-reset-write (v)
  "the 68000's byte at 1D0001h: only a 0 resets ([MAME-ARCADE] toaplan1.cpp:957-961)"
  (declare (type u8 v))
  (when (= v 0) (tp1-sound-reset))
  nil)

(defun z80-srom-read (off)
  (declare (type u32 off))
  (if (> *srom-size* 0)
      (mem-read 8 (+ +srom+ (mod off *srom-size*)))
      #x76))

;;; ---- Z80 bus (redefining src/isa/z80/bus.lisp) -------------------------------------------------

(defbusmap isa.z80::z80-bus (:bits 16 :sizes (8) :open #xFF)
  (rom     #x0000 #x8000 :read (z80-srom-read off))
  (shared  #x8000 #x0800 :ram +shram+))

(defbusmap isa.z80::z80-io (:bits 8 :sizes (8) :open #xFF)
  (p1      #x00 1 :value *in-p1* :access :ro)
  (p2      #x10 1 :value *in-p2* :access :ro)
  (sys     #x20 1 :value *in-sys* :access :ro)
  (dsw-a   #x40 1 :value *dsw-a* :access :ro)
  (dsw-b   #x50 1 :value *dsw-b* :access :ro)
  (opl-adr #x60 1 :read (ym3812-read-status) :write (ym3812-write-addr v))
  (opl-dat #x61 1 :write (ym3812-write-data v) :after-write (setf (z80-irq *z80*) (ym3812-irq-p)))
  (jumpers #x70 1 :value *jumpers* :access :ro))
