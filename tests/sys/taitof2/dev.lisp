;;;; dev.lisp - Taito F2 unit tests: RGB555 palette, TC0100SCN, TC0200OBJ & YM2610 OPNB.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.taitof2)

(defparameter *fails* 0)

(defun chk (name got want)
  (when (/= got want)
    (setq *fails* (+ *fails* 1))
    (format t "FAIL ~A: got ~8,'0X want ~8,'0X~%" name got want)))

;; the YM2610 through the Z80's ports: one FM operator heard at the period that its registers and the board's 8 MHz give
(defun ym (reg val) (isa.z80::z80-bus-write8 #xE000 reg) (isa.z80::z80-bus-write8 #xE001 val))
(defun heard-rising (lines)
  "go on by LINES scanlines -> how many frames came, and how many times the left side came up through zero"
  (setq lib::*got* nil)
  (dotimes (i lines)
    (setq *now* (+ *now* +line-clocks+) *vline* 0)
    (tf2-line-event))
  (let ((frames 0) (up 0) (low nil))
    (dolist (f (reverse lib::*got*))
      (let ((l (car f)))
        (setq frames (+ frames 1))
        (cond ((logbitp 31 l) (setq low t))
              ((and low (/= l 0)) (setq up (+ up 1) low nil)))))
    (values frames up)))

(defun ym-clock ()
  (tf2-power-on)
  (ym #x31 #x01) (ym #x41 0) (ym #x45 #x7F) (ym #x49 #x7F) (ym #x4D #x7F)   ; one operator alone, MUL 1
  (ym #x51 #x1F) (ym #x61 0) (ym #x71 0) (ym #x81 #x0F)
  (ym #xA5 #x22) (ym #xA1 #x6A)             ; block 4, F-number 26Ah: 618 * 2^3 * (8000000/144) / 2^20 = 261.9 Hz
  (ym #xB1 #x07) (ym #xB5 #xC0)
  (ym #x28 #xF1)
  ;; 7864 lines of 1526 clocks of 24 MHz are half a second: 24000 frames of 48 kHz, in whole blocks, and 131 periods
  (multiple-value-bind (frames up) (heard-rising 7864)
    (chk "ym2610 frames in half a second" (if (<= 23744 frames 24000) 1 0) 1)
    (chk "ym2610 tone period (261.9 Hz over half a second)" (if (<= 128 up 132) 1 0) 1)))

(defun run-tests ()
  (tf2-power-on)
  ;; Palette: 1=Red (7C00h), 2=Green (03E0h)
  (tf2-write16 #x200002 #x7C00)
  (tf2-write16 #x200004 #x03E0)
  ;; Tile #1: all pixels color 1 (11h per byte, 32 bytes)
  (dotimes (i 32) (mem-write 8 (+ +tchr+ 32 i) #x11))
  ;; Sprite #1: all pixels color 2 (22h per byte, 128 bytes)
  (dotimes (i 128) (mem-write 8 (+ +schr+ 128 i) #x22))
  ;; Place tile #1 at BG0 (0,0)
  (tf2-write16 #x300000 0)
  (tf2-write16 #x300002 1)
  ;; Place OBJ 0 at (32,16), code 1
  (tf2-write16 #x400000 1)
  (tf2-write16 #x400002 0)
  (tf2-write16 #x400004 32)
  (tf2-write16 #x400006 16)
  (tf2-video-render)
  (chk "tile-red"   (tf2-pixel 2 2) #xFF0000)
  (chk "spr-green"  (tf2-pixel 36 20) #x00FF00)
  (chk "bg-black"   (tf2-pixel 200 100) #x000000)
  ;; YM2610 SSG accessible via Z80 bus E000h/E001h
  (isa.z80::z80-bus-write8 #xE000 0)
  (isa.z80::z80-bus-write8 #xE001 #x24)
  (isa.z80::z80-bus-write8 #xE000 0)
  (chk "opnb-ssg" (isa.z80::z80-bus-read8 #xE001) #x24)
  (ym-clock)
  (format t "taitof2_dev: ~D failures~%" *fails*))

(run-tests)
