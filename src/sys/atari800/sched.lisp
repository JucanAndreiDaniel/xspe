;;;; sched.lisp - Atari 800 NTSC timing (1.7897725 MHz) and flat guest memory layout.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.atari800)

(defconstant +cpu-hz+ 1789773)
(defconstant +screen-w+ 320)
(defconstant +screen-h+ 192)
(defconstant +cycles-per-line+ 114)
(defconstant +lines-per-frame+ 262)

;; Flat guest memory regions:
;;   00000h..0FFFFh  64 KiB Addressable RAM (0000h..BFFFh + vectors when no OS ROM)
;;   10000h..127FFh  10 KiB OS ROM (D800h..FFFFh when --os loaded)
;;   14000h..17FFFh  16 KiB Cartridge ROM (8000h..BFFFh when cart loaded)
(defconstant +ram+      #x00000)
(defconstant +os-rom+   #x10000)
(defconstant +cart-rom+ #x14000)

(declaim (type m6502 *cpu*)
         (type pia *pia*)
         (type u64 *cycles* *insns* *frames* *frame-limit* *insn-limit*)
         (type u32 *scanline* *line-cycles* *os-size* *cart-size*)
         (type u16 *entry-addr*)
         (type u8 *a8-stop* *frame-done*))

(defparameter *cpu* (make-m6502))
(defparameter *pia* (make-pia))

(defparameter *cycles* 0)
(defparameter *insns* 0)
(defparameter *frames* 0)
(defparameter *frame-limit* 0)
(defparameter *insn-limit* 0)
(defparameter *scanline* 0)
(defparameter *line-cycles* 0)
(defparameter *os-size* 0)
(defparameter *cart-size* 0)
(defparameter *entry-addr* #x2000)
(defparameter *a8-stop* 0)
(defparameter *frame-done* 0)

(defun a8-clock-usec ()
  "virtual microseconds from 1.789773 MHz MOS 6502 cycles"
  (floor (* *cycles* 1000000) +cpu-hz+))
