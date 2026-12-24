;;;; sched.lisp - CAVE 1st-Gen clocks (14 MHz 68000) and flat guest memory regions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.cave)

;; 28 MHz / 2 ([MAME-ARCADE] (docs/refs.md) src/mame/atlus/cave.cpp, line 2829)
(defconstant +master-hz+      14000000)
(defconstant +bus-clocks+            4) ; 4 cycles of 14 MHz 68000
(defconstant +line-clocks+         891) ; 262 lines/frame -> ~59.97 Hz
(defconstant +lines-per-frame+     262)
(defconstant +screen-w+            320)
(defconstant +screen-h+            240)

;; Flat guest memory regions
(defconstant +prom+   #x000000) ; 512 KiB 68000 Program ROM (the region has 1 MiB)
(defconstant +ram+    #x100000) ; 64 KiB 68000 Work RAM
(defconstant +palram+ #x110000) ; 64 KiB RGB555 Palette RAM
(defconstant +tmap+   #x120000) ; 32 KiB Layer 0 (64x64 x 4 B in its first 16 KiB)
(defconstant +sprram+ #x130000) ; 64 KiB Sprite RAM (256 sprites x 16 B in its first 4 KiB)
(defconstant +tchr+   #x140000) ; 64 KiB 4-bpp 8x8 Tile GFX ROM
(defconstant +schr+   #x150000) ; 64 KiB 4-bpp 16x16 Sprite GFX ROM
(defconstant +adpcm+  #x160000) ; 64 KiB OKI MSM6295 ADPCM Sample ROM

(declaim (type m68k *cpu*))
(defvar *cpu* (make-m68k))

(declaim (type u64 *insns* *frames* *frame-limit* *insn-limit*)
         (type u32 *prom-size* *tchr-size* *schr-size* *adpcm-size*)
         (type u16 *vline*)
         (type u8 *cave-stop* *frame-done*))

(defparameter *insns* 0)
(defparameter *frames* 0)
(defparameter *frame-limit* 0)
(defparameter *insn-limit* 0)
(defparameter *prom-size* 0)
(defparameter *tchr-size* 0)
(defparameter *schr-size* 0)
(defparameter *adpcm-size* 0)
(defparameter *vline* 0)
(defparameter *cave-stop* 0)
(defparameter *frame-done* 0)

(defconstant +ev-line+ 0)

(declaim (notinline cave-line-event cave-frame))
(defun cave-line-event () nil)
(defun cave-frame () nil)

(defun cave-dispatch-event (slot)
  (declare (type u8 slot) (ignore slot))
  (cave-line-event)
  nil)

(define-event-slots ev-count 1 cave-dispatch-event)

(defun cave-clock-usec ()
  (floor *now* 14))

(defun cave-cycles (n)
  (declare (type u64 n))
  (setq *now* (+ *now* n))
  (when (>= *now* *next-event*) (run-events))
  nil)
