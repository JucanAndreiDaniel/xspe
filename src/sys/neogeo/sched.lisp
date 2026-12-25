;;;; sched.lisp - the Neo Geo's clocks, memory layout, CPUs and event scheduler.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Master clock: 24 MHz. The 68000 runs at 12 MHz (2 master clocks per
;;;; CPU cycle; each bus cycle is 4 CPU cycles = 8 master clocks), the Z80
;;;; at 4 MHz (6 master clocks per T-state), and LSPC2 scans 264 lines of
;;;; 384 pixel clocks at 6 MHz (1536 master clocks per line, ~59.1856 Hz).

(in-package :sys.neogeo)

(defconstant +master-hz+ 24000000)
(defconstant +bus-clocks+ 8)            ; 4 cycles of the 12 MHz 68000
(defconstant +z80-clocks+ 6)            ; 1 T-state of the 4 MHz Z80
(defconstant +line-clocks+ 1536)        ; 384 pixels at 6 MHz = 1536 master clocks
(defconstant +lines-per-frame+ 264)     ; 224 active + 40 blanking lines
(defconstant +screen-w+ 320)
(defconstant +screen-h+ 224)

;; Guest flat-memory layout (all below stage-base 60000000h)
(defconstant +prom+    #x00000000)      ; up to 8 MiB P-ROM
(defconstant +prom-max+ #x00800000)
(defconstant +bios+    #x00800000)      ; 128 KiB System BIOS
(defconstant +bios-max+ #x00020000)
(defconstant +ram+     #x00840000)      ; 64 KiB 68000 Work RAM
(defconstant +sram+    #x00860000)      ; 64 KiB MVS Backup RAM
(defconstant +memcard+ #x00880000)      ; 2 KiB Memory Card
(defconstant +palram+  #x00890000)      ; 16 KiB Palette RAM (2 x 8 KiB banks)
(defconstant +vram+    #x008A0000)      ; 68 KiB LSPC2 VRAM (8800h 16-bit words)
(defconstant +zram+    #x008C0000)      ; 2 KiB Z80 RAM
(defconstant +mrom+    #x008E0000)      ; up to 512 KiB Z80 M1 ROM
(defconstant +mrom-max+ #x00080000)
(defconstant +srom+    #x00A00000)      ; up to 512 KiB Fix S-ROM
(defconstant +srom-max+ #x00080000)
(defconstant +crom+    #x01000000)      ; up to 16 MiB Sprite C-ROM
(defconstant +crom-max+ #x01000000)
(defconstant +screen+  #x02000000)      ; 320 x 224 x 4 bytes (#x00RRGGBB)
(defconstant +adpcma+  #x03000000)      ; up to 16 MiB YM2610 ADPCM-A samples (.neo's V1)
(defconstant +adpcmb+  #x04000000)      ; up to 16 MiB YM2610 ADPCM-B samples (.neo's V2)
(defconstant +adpcm-max+ #x01000000)

(declaim (type m68k *cpu*) (type z80 *z80*))
(defvar *cpu* (make-m68k))
(defvar *z80* (make-z80))

(declaim (type u64 *insns* *z80-insns* *frames* *frame-limit* *insn-limit* *unmapped*)
         (type u32 *prom-size* *bios-size* *srom-size* *srom-gen* *crom-size* *mrom-size* *adpcma-size* *adpcmb-size* *watchdog-kicks*)
         (type u16 *vline*)
         (type u8 *ng-stop* *frame-done* *aes-mode*))

(defparameter *insns* 0)
(defparameter *z80-insns* 0)
(defparameter *frames* 0)
(defparameter *frame-limit* 0)
(defparameter *insn-limit* 0)
(defparameter *unmapped* 0)
(defparameter *prom-size* 0)
(defparameter *bios-size* 0)
(defparameter *srom-size* 0)
(defparameter *srom-gen* 0)
(defparameter *crom-size* 0)
(defparameter *mrom-size* 0)
(defparameter *adpcma-size* 0)
(defparameter *adpcmb-size* 0)
(defparameter *watchdog-kicks* 0)
(defparameter *vline* 0)
(defparameter *ng-stop* 0)
(defparameter *frame-done* 0)
(defparameter *aes-mode* 0)             ; 0 = MVS (arcade), 1 = AES (home)

;; Event slots: 0 = LSPC scanline, 1 = LSPC raster timer
(defconstant +ev-line+ 0)
(defconstant +ev-timer+ 1)

(declaim (notinline lspc-line-event lspc-timer-event neogeo-frame))
(defun lspc-line-event () nil)
(defun lspc-timer-event () nil)
(defun neogeo-frame () nil)

(defun ng-dispatch-event (slot)
  (declare (type u8 slot))
  (case slot
    (0 (lspc-line-event))
    (t (lspc-timer-event)))
  nil)

(define-event-slots ev-count 2 ng-dispatch-event)

(defun neogeo-clock-usec ()
  "machine time in microseconds (24 master clocks each)"
  (floor *now* 24))

(defun ng-cycles (n)
  "advance the master clock by N clocks and run any events due"
  (declare (type u64 n))
  (setq *now* (+ *now* n))
  (when (>= *now* *next-event*) (run-events))
  nil)
