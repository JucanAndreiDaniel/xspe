;;;; sched.lisp - Toaplan 1 clocks (20 MHz master / 10 MHz 68000 / 3.5 MHz Z80) and memory map.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.toaplan1)

(defconstant +master-hz+      20000000)
(defconstant +bus-clocks+            8) ; 4 cycles of 10 MHz 68000 = 8 master clocks
(defconstant +z80-sevenths+         40) ; a clock of the 3.5 MHz Z80 is 40/7 master clocks
(defconstant +line-clocks+        1270) ; 262 lines/frame -> ~60.1 Hz
(defconstant +lines-per-frame+     262)
(defconstant +screen-w+            320)
(defconstant +screen-h+            240)

;; Flat guest memory regions
(defconstant +prom+   #x000000) ; 512 KiB 68000 Program ROM
(defconstant +ram+    #x080000) ;  64 KiB 68000 Work RAM
(defconstant +palram+ #x090000) ;   2 KiB RGB555 Palette RAM (1024 x u16)
(defconstant +tmap+   #x0A0000) ;  64 KiB 4 x 16 KiB Tilemap Layers (64x64 x 4 B)
(defconstant +sprram+ #x0B0000) ;   2 KiB Sprite RAM (128 sprites x 8 B)
(defconstant +shram+  #x0C0000) ;   2 KiB RAM shared by the 68000 and the Z80
(defconstant +srom+   #x0D0000) ;  64 KiB Z80 Sound ROM
(defconstant +tchr+   #x0E0000) ;  64 KiB 4-bpp 8x8 Tile GFX ROM
(defconstant +schr+   #x0F0000) ;  64 KiB 4-bpp 16x16 Sprite GFX ROM

(declaim (type m68k *cpu*) (type z80 *z80*))
(defvar *cpu* (make-m68k))
(defvar *z80* (make-z80))

(declaim (type u64 *insns* *z80-insns* *frames* *frame-limit* *insn-limit*)
         (type u32 *prom-size* *srom-size* *tchr-size* *schr-size*)
         (type u16 *vline*)
         (type u8 *tp1-stop* *frame-done*))

(defparameter *insns* 0)
(defparameter *z80-insns* 0)
(defparameter *frames* 0)
(defparameter *frame-limit* 0)
(defparameter *insn-limit* 0)
(defparameter *prom-size* 0)
(defparameter *srom-size* 0)
(defparameter *tchr-size* 0)
(defparameter *schr-size* 0)
(defparameter *vline* 0)
(defparameter *tp1-stop* 0)
(defparameter *frame-done* 0)

(defconstant +ev-line+ 0)

(declaim (notinline tp1-line-event tp1-frame))
(defun tp1-line-event () nil)
(defun tp1-frame () nil)

(defun tp1-dispatch-event (slot)
  (declare (type u8 slot) (ignore slot))
  (tp1-line-event)
  nil)

(define-event-slots ev-count 1 tp1-dispatch-event)

(defun tp1-clock-usec ()
  (floor *now* 20))

(defun tp1-cycles (n)
  (declare (type u64 n))
  (setq *now* (+ *now* n))
  (when (>= *now* *next-event*) (run-events))
  nil)
