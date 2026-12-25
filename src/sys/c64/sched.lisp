;;;; sched.lisp - the C64's PAL clock, memory layout constants and shared state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; PAL 6569 VIC-II timing: 985,248 Hz CPU clock, 63 cycles per raster line,
;;;; 312 raster lines per frame (19,656 cycles/frame, ~50.125 Hz).
;;;; Visible frame with borders: 384 x 272 (320 x 200 active display centred
;;;; at x = 32..351, y = 36..235, corresponding to VIC raster lines 51..250).

(in-package :sys.c64)

(defconstant +cpu-hz+ 985248)
(defconstant +cycles-per-line+ 63)
(defconstant +lines-per-frame+ 312)
(defconstant +screen-w+ 384)
(defconstant +screen-h+ 272)
(defconstant +border-x+ 32)
(defconstant +border-y+ 36)
(defconstant +first-vis-line+ 15)       ; raster lines 15..286 -> y = 0..271 (active 51..250 -> y = 36..235)

;; Guest flat-memory layout (all well below stage-base 60000000h)
(defconstant +ram+     #x00000000)      ; 64 KiB Main RAM
(defconstant +cram+    #x00010000)      ; 1 KiB Color RAM (4-bit nibbles)
(defconstant +basic+   #x00011000)      ; 8 KiB BASIC ROM
(defconstant +kernal+  #x00013000)      ; 8 KiB KERNAL ROM
(defconstant +chargen+ #x00015000)      ; 4 KiB Character ROM
(defconstant +screen+  #x00020000)      ; 384 x 272 x 4 bytes (#x00RRGGBB)

(declaim (type m6502 *cpu*))
(defvar *cpu* (make-m6502))

(declaim (type u64 *cycles* *insns* *frames* *frame-limit* *insn-limit*)
         (type u32 *basic-size* *kernal-size* *chargen-size*)
         (type u16 *raster-line* *prg-entry*)
         (type u8 *line-cycle* *c64-stop* *frame-done*))

(defparameter *cycles* 0)
(defparameter *insns* 0)
(defparameter *frames* 0)
(defparameter *frame-limit* 0)
(defparameter *insn-limit* 0)
(defparameter *basic-size* 0)
(defparameter *kernal-size* 0)
(defparameter *chargen-size* 0)
(defparameter *raster-line* 0)
(defparameter *line-cycle* 0)
(defparameter *prg-entry* #x0801)
(defparameter *c64-stop* 0)
(defparameter *frame-done* 0)

(defun c64-clock-usec ()
  "machine time in microseconds (~985,248 Hz)"
  (floor (* *cycles* 1000000) +cpu-hz+))

(declaim (notinline c64-frame))
(defun c64-frame () nil)
