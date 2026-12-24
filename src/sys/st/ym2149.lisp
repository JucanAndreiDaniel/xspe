;;;; ym2149.lisp - the YM2149's two places on the bus and MC6850 ACIA stubs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; YM2149 PSG ($FF8800-$FF88FF, decoded by address bits 1..0; the chip is src/dev/audio/ay8910):
;;;;   offset 0 write: select register (0..15)
;;;;   offset 0 read:  read selected register
;;;;   offset 2 write: write selected register
;;;;   odd offsets are not the chip's, which is on the upper half of the bus [MAME src/mame/atari/atarist.cpp:816-817]: a
;;;;   word or a long write gives it the upper byte of each word
;;;;
;;;; MC6850 ACIA ($FFFC00-$FFFC07):
;;;;   $FFFC00 keyboard ACIA control/status (bit 1 = TDRE ready)
;;;;   $FFFC02 keyboard ACIA data
;;;;   $FFFC04 MIDI ACIA control/status (bit 1 = TDRE ready)
;;;;   $FFFC06 MIDI ACIA data

(in-package :sys.st)

(declaim (type u8 *acia-kbd-ctrl* *acia-midi-ctrl*))

(defparameter *acia-kbd-ctrl* 0)
(defparameter *acia-midi-ctrl* 0)

(defun ym-power-on ()
  (setq *acia-kbd-ctrl* 0 *acia-midi-ctrl* 0)
  (st-audio-power-on)
  ;; Port A's latch: floppy drive select lines deselected (bits 2..0 = 111)
  (ay-write-addr 14)
  (ay-write-data #x07)
  (ay-write-addr 0)
  nil)

(defun ym-read8 (off)
  (declare (type u8 off))
  (if (= (logand off 3) 0)
      (ay-read-data)
      #xFF))

(defun ym-write8 (off v)
  (declare (type u8 off v))
  (case (logand off 3)
    (0 (ay-write-addr v))
    (2 (ay-write-data v)))
  nil)

(defun acia-read8 (off)
  (declare (type u8 off))
  (case off
    (0 #x02)                            ; keyboard ACIA status: TX data register empty
    (4 #x02)                            ; MIDI ACIA status: TX data register empty
    (t 0)))

(defun acia-write8 (off v)
  (declare (type u8 off v))
  (case off
    (0 (setq *acia-kbd-ctrl* v))
    (4 (setq *acia-midi-ctrl* v)))
  nil)
