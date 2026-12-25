;;;; sched.lisp - CPS-1 clocks, guest flat-memory layout, dual CPUs and event scheduler.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Master clock: 20 MHz. The 68000 runs at 10 MHz (each 4-cycle bus access =
;;;; 8 master clocks), the Z80 at 4 MHz (5 master clocks/T-state), and CPS-A
;;;; scans 262 lines of 1280 master clocks (335,360 clocks/frame, ~59.64 Hz).

(in-package :sys.cps1)

(defconstant +master-hz+ 20000000)
(defconstant +bus-clocks+ 8)            ; 4 cycles of the 10 MHz 68000
(defconstant +z80-clocks+ 5)            ; 1 T-state of the 4 MHz Z80
(defconstant +line-clocks+ 1280)        ; 262 lines/frame -> 59.637 Hz
(defconstant +lines-per-frame+ 262)
(defconstant +screen-w+ 384)
(defconstant +screen-h+ 224)

;; Guest flat-memory layout (all well below stage-base 60000000h)
(defconstant +prom+    #x00000000)      ; up to 4 MiB 68000 Program ROM
(defconstant +prom-max+ #x00400000)
(defconstant +ram+     #x00400000)      ; 64 KiB 68000 Work RAM (FF0000h-FFFFFFh)
(defconstant +gfxram+  #x00420000)      ; 192 KiB CPS GFX RAM (900000h-92FFFFh)
(defconstant +zram+    #x00460000)      ; 2 KiB Z80 Sound RAM (D000h-D7FFh)
(defconstant +srom+    #x00480000)      ; up to 256 KiB Z80 Sound ROM
(defconstant +srom-max+ #x00040000)
(defconstant +adpcm+   #x004C0000)      ; up to 256 KiB OKI MSM6295 ADPCM ROM
(defconstant +adpcm-max+ #x00040000)
(defconstant +gfxrom+  #x00500000)      ; up to 4 MiB 4-bpp Tile/Sprite GFX ROM
(defconstant +gfxrom-max+ #x00400000)

(declaim (type m68k *cpu*) (type z80 *z80*))
(defvar *cpu* (make-m68k))
(defvar *z80* (make-z80))

(declaim (type u64 *insns* *z80-insns* *frames* *frame-limit* *insn-limit*)
         (type u32 *prom-size* *srom-size* *gfx-size* *gfx-gen* *adpcm-size*)
         (type u16 *vline*)
         (type u8 *cps-stop* *frame-done*))

(defparameter *insns* 0)
(defparameter *z80-insns* 0)
(defparameter *frames* 0)
(defparameter *frame-limit* 0)
(defparameter *insn-limit* 0)
(defparameter *prom-size* 0)
(defparameter *srom-size* 0)
(defparameter *gfx-size* 0)
(defparameter *gfx-gen* 0)
(defparameter *adpcm-size* 0)
(defparameter *vline* 0)
(defparameter *cps-stop* 0)
(defparameter *frame-done* 0)

(defconstant +ev-line+ 0)

(declaim (notinline cps-line-event cps1-frame))
(defun cps-line-event () nil)
(defun cps1-frame () nil)

(defun cps-dispatch-event (slot)
  (declare (type u8 slot) (ignore slot))
  (cps-line-event)
  nil)

(define-event-slots ev-count 1 cps-dispatch-event)

(defun cps1-clock-usec ()
  "machine time in microseconds (20 master clocks each)"
  (floor *now* 20))

(defun cps-cycles (n)
  "advance the 20 MHz master clock by N clocks and dispatch due scanline events"
  (declare (type u64 n))
  (setq *now* (+ *now* n))
  (when (>= *now* *next-event*) (run-events))
  nil)
