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

;; the PSG's two places by address bits 1..0: the selected register's number (which reads that register back), then its
;; data. The odd ones are not the chip's
(defdevice st-ym :size 4 :width 8 :rest #xFF)
(defdevreg st-ym select 0 :read (ay-read-data) :write ((ay-write-addr v)))
(defdevreg st-ym data   2 :access :wo :write ((ay-write-data v)))
(define-device-access st-ym :read ym-read8 :write ym-write8)

;; the two ACIAs: a status that says that the transmit register is empty (bit 1), and the control written over it
(defdevice st-acia :size #x100 :width 8)
(defdevreg st-acia keyboard-status  0 :access :ro :read #x02)
(defdevreg st-acia keyboard-control 0 :access :wo :place *acia-kbd-ctrl*)
(defdevreg st-acia midi-status      4 :access :ro :read #x02)
(defdevreg st-acia midi-control     4 :access :wo :place *acia-midi-ctrl*)
(define-device-access st-acia :read acia-read8 :write acia-write8)
