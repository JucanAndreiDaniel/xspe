;;;; gpio.lisp - the cartridge's GPIO port at 080000C4h and the real-time clock some cartridges wire to it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; A port of [SCARLETNX-AGB] src/agb/board/gpio.c (GBATEK "GBA Cart I/O
;;;; Port (GPIO)", "GBA Cart Real-Time Clock (RTC)" *(unverified)*, as mGBA
;;;; answers the clock's protocol):
;;;;
;;;; - The port's registers, halfwords in each of the cartridge's windows:
;;;;   C4h the four pins' data, C6h their directions (1 the console drives
;;;;   it), C8h bit 0 the registers readable. Once a write reached the port a
;;;;   read there gives them (the pins, the directions, 1) while readable, 0
;;;;   while not; before, the ROM's bytes.
;;;; - The clock is there when the ROM carries the tag SIIRTC_V. Its pins: 0
;;;;   SCK, 1 SIO, 2 CS. CS low ends any transfer; with CS high a rising SCK
;;;;   takes the bit on SIO (a command byte, then a write's bytes, from bit
;;;;   0). A command byte's bits 0-3 are 6, bits 4-6 the command (0 reset, 2
;;;;   the date and time, 7 bytes; 4 the status register, 1 byte; 6 the
;;;;   time, 3 bytes), bit 7 a read. In a read each falling SCK puts the
;;;;   clock's next bit on SIO; outside one the clock holds SIO high. The date
;;;;   and time are latched at the command, in BCD: the year from 2000, the
;;;;   month, the day, the weekday (0 Sunday), the hour (24 hours with the
;;;;   status register's bit 6, which the clock starts with), the minute,
;;;;   the second.
;;;; - The clock's time is the host's in UTC (the platform gives no time
;;;;   zone), or with --deterministic 2026-01-01 00:00:00 and the guest's
;;;;   time since the boot, as the DS's clock is (src/sys/nds/arm7/pxi.lisp).
;;;;
;;;; Not described: a rumble cartridge's motor on pin 3 (its state kept, no
;;;; host rumble), the clock's alarm and its writes of the date.

(in-package :sys.gba)

(defhost host-time-usec ((clock u32)) u64 0)

(declaim (type u8 *gp-rtc* *gp-touched* *gp-readable* *gp-pins* *gp-dir* *gp-latch* *rtc-sck* *rtc-sio* *rtc-count*
               *rtc-bits* *rtc-command* *rtc-left* *rtc-active* *rtc-control*)
         (type (simple-array u8 (7)) *rtc-time*))
(defparameter *gp-rtc* 0)                ; the cartridge has the clock
(defparameter *gp-touched* 0)            ; a write reached the port: reads give its registers
(defparameter *gp-readable* 0)
(defparameter *gp-pins* 0)
(defparameter *gp-dir* 0)
(defparameter *gp-latch* 0)
(defparameter *rtc-sck* 1)
(defparameter *rtc-sio* 1)
(defparameter *rtc-count* 0)             ; the bits of the byte in transfer
(defparameter *rtc-bits* 0)
(defparameter *rtc-command* 0)
(defparameter *rtc-left* 0)              ; the transfer's bytes left
(defparameter *rtc-active* 0)
(defparameter *rtc-control* #x40)
(defparameter *rtc-time* (make-array 7 :element-type 'u8 :initial-element 0))

(defmacro rtc-cmd () `(logand (ash *rtc-command* -4) 7))
(defun rtc-bytes (cmd) (declare (type u8 cmd)) (case cmd (2 7) (4 1) (6 3) (t 0)))
(defun bcd8 (v) (declare (type u32 v)) (logior (ash (mod (floor v 10) 10) 4) (mod v 10)))

(defun rtc-latch ()
  "the date and time now into *RTC-TIME*, BCD"
  (let* ((secs (if (= *board-deterministic* 1)
                   (+ 1767225600 (floor *cycles* +cpu-hz+))
                   (floor (host-time-usec 1) 1000000)))
         (days (floor secs 86400)) (tod (mod secs 86400))
         ;; the civil date of DAYS since 1970-01-01 (H. Hinnant's days_from_civil, inverted)
         (z (+ days 719468)) (era (floor z 146097)) (doe (- z (* era 146097)))
         (yoe (floor (- doe (floor doe 1460) (- (floor doe 36524)) (floor doe 146096)) 365))
         (doy (- doe (- (+ (* 365 yoe) (floor yoe 4)) (floor yoe 100))))
         (mp (floor (+ (* 5 doy) 2) 153)) (d (+ (- doy (floor (+ (* 153 mp) 2) 5)) 1))
         (m (if (< mp 10) (+ mp 3) (- mp 9))) (y (+ yoe (* era 400) (if (<= m 2) 1 0)))
         (hour (floor tod 3600)))
    (declare (type u64 secs days tod z era doe yoe doy mp d m y hour))
    (setf (aref *rtc-time* 0) (bcd8 (mod y 100)) (aref *rtc-time* 1) (bcd8 m) (aref *rtc-time* 2) (bcd8 d)
          (aref *rtc-time* 3) (bcd8 (mod (+ days 4) 7))
          (aref *rtc-time* 4) (bcd8 (if (logbitp 6 *rtc-control*) hour (mod hour 12)))
          (aref *rtc-time* 5) (bcd8 (floor (mod tod 3600) 60)) (aref *rtc-time* 6) (bcd8 (mod tod 60))))
  nil)

(defun gp-drive (pins)
  "the pins the console leaves as inputs take what the cartridge drives"
  (declare (type u8 pins))
  (setq *gp-pins* (logior (logand *gp-pins* *gp-dir*) (logand pins (logxor *gp-dir* 15))))
  nil)

(defun rtc-next-byte ()
  (setq *rtc-count* 0 *rtc-left* (if (<= *rtc-left* 1) (rtc-bytes (rtc-cmd)) (- *rtc-left* 1)))
  nil)

(defun rtc-begin ()
  "the command byte in: one with the fixed code starts its transfer"
  (when (= (logand *rtc-bits* 15) 6)
    (setq *rtc-command* *rtc-bits* *rtc-left* (rtc-bytes (rtc-cmd)) *rtc-active* 1)
    (when (= (rtc-cmd) 0) (setq *rtc-control* 0))
    (when (or (= (rtc-cmd) 2) (= (rtc-cmd) 6)) (rtc-latch)))
  (setq *rtc-bits* 0 *rtc-count* 0)
  nil)

(defun rtc-give ()
  "the bit the clock puts on SIO in a read: the status register's, or the latched date's byte the transfer is at"
  (let ((byte (case (rtc-cmd)
                (4 *rtc-control*)
                ((2 6) (aref *rtc-time* (- 7 *rtc-left*)))
                (t #xFF))))
    (declare (type u8 byte))
    (bit-at byte *rtc-count*)))

(defun rtc-sample ()
  "SIO's bit into the byte in transfer while SCK is low"
  (when (= (logand *gp-pins* 1) 0)
    (setq *rtc-bits* (logior (logand *rtc-bits* (logxor (ash 1 *rtc-count*) #xFF)) (ash (bit-at *gp-pins* 1) *rtc-count*))))
  nil)

(defun rtc-pins ()
  "the clock sees the pins"
  (gp-drive (logand *gp-pins* 2))
  (if (= (logand *gp-pins* 4) 0)
      (progn (setq *rtc-count* 0 *rtc-left* 0 *rtc-active* 0 *rtc-command* 0 *rtc-sck* 1 *rtc-sio* 1)
             (gp-drive 2))
      (let ((rising (and (= *rtc-sck* 0) (= (logand *gp-pins* 1) 1))))
        (cond ((= *rtc-active* 0)
               (gp-drive 2)
               (rtc-sample)
               (when rising (setq *rtc-count* (+ *rtc-count* 1)) (when (= *rtc-count* 8) (rtc-begin))))
              ((= (bit-at *rtc-command* 7) 0)
               (gp-drive 2)
               (rtc-sample)
               (when rising
                 ;; SIO changing as SCK rises: the clock takes 0 for a data bit
                 (when (/= (bit-at *rtc-bits* *rtc-count*) (bit-at *gp-pins* 1))
                   (setq *rtc-bits* (logand *rtc-bits* (logxor (ash 1 *rtc-count*) #xFF))))
                 (setq *rtc-count* (+ *rtc-count* 1))
                 (when (= *rtc-count* 8)
                   (when (= (rtc-cmd) 4) (setq *rtc-control* *rtc-bits*))
                   (setq *rtc-bits* 0)
                   (rtc-next-byte))))
              (t (when (and (= *rtc-sck* 1) (= (logand *gp-pins* 1) 0))
                   (setq *rtc-sio* (rtc-give) *rtc-count* (+ *rtc-count* 1))
                   (when (= *rtc-count* 8) (rtc-next-byte)))
                 (gp-drive (ash *rtc-sio* 1))))
        (setq *rtc-sck* (logand *gp-pins* 1))))
  nil)

(defun gpio-write-p (a)
  "A (a halfword's, in a cartridge window) is one of the port's registers"
  (declare (type u32 a))
  (let ((o (logand a (- +rom-max+ 1))))
    (declare (type u32 o))
    (and (>= o #xC4) (<= o #xC8))))

;;; The port's registers. A cartridge without the clock keeps the pins and their directions (a rumble cartridge's
;;; motor) and its ROM is read as it is: its control register takes no write, so no read finds the port.
(defun gp-written ()
  "a cartridge with the clock: the port was written, the pins take what the console drives, the clock sees them"
  (unless (= *gp-rtc* 0)
    (setq *gp-touched* 1
          *gp-pins* (logior (logand *gp-pins* (logxor *gp-dir* 15)) (logand *gp-latch* *gp-dir*)))
    (rtc-pins))
  nil)

(defdevice gba-gpio :size #x2000000 :width 16)
(defdevreg gba-gpio data      #xC4 :place *gp-latch* :keep 15 :read *gp-pins* :write ((gp-written)))
(defdevreg gba-gpio direction #xC6 :place *gp-dir* :keep 15 :write ((gp-written)))
(defdevreg gba-gpio control   #xC8 :access :ro :read 1
  :write ((unless (= *gp-rtc* 0) (setq *gp-touched* 1 *gp-readable* (logand v 1)))))
(define-device-access gba-gpio :read gp-read :write gp-write)

(defun gpio-write (a v)
  "the port's register at A written with the halfword V"
  (declare (type u32 a v))
  (gp-write (logand a (- +rom-max+ 1)) (wrap 16 v))
  nil)

(defun gpio-view (o)
  "the byte at offset O (C4h-C9h) of a cartridge window once the port was written"
  (declare (type u32 o))
  (if (= *gp-readable* 0)
      0
      (logand (ash (gp-read o) (- (* 8 (logand o 1)))) #xFF)))

(defun gpio-reset ()
  "the port as the cartridge was inserted: the clock when the ROM carries its tag, in its 24-hour mode"
  (let ((end (if (> *rom-size* 8) (- *rom-size* 8) 0)) (i 0) (found 0))
    (declare (type u32 end i) (type u8 found))
    (loop while (and (= found 0) (< i end))
          do (when (and (= (mem-read 8 (+ +rom-base+ i) :le) 83) (bytes= (+ +rom-base+ i) "SIIRTC_V")) (setq found 1))
             (setq i (+ i 1)))
    (setq *gp-rtc* found))
  (setq *gp-touched* 0 *gp-readable* 0 *gp-pins* 0 *gp-dir* 0 *gp-latch* 0 *rtc-sck* 1 *rtc-sio* 1 *rtc-count* 0
        *rtc-bits* 0 *rtc-command* 0 *rtc-left* 0 *rtc-active* 0 *rtc-control* #x40)
  nil)
