;;;; rtc.lisp - an MC146818 real-time clock: the time and date registers, registers A-D, the periodic and update interrupts, CMOS RAM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [MC146818] (the MC146818A datasheet) as a PC chipset has it
;;;; ([ICH9] 13.6, "Real Time Clock Registers" *unverified*): an index
;;;; register and a data register; bytes 00h-09h the time and date (seconds,
;;;; alarm seconds, minutes, alarm minutes, hours, alarm hours, day of week,
;;;; date, month, year), 0Ah-0Dh registers A to D, the rest of the 128 bytes
;;;; RAM, and a second bank of 128 bytes (indices 80h-FFh) behind its own
;;;; pair of ports. A PC's firmware keeps the century in byte 32h (not the
;;;; clock's: the machine's to keep).
;;;;
;;;; Time is the machine's: RTC-ADVANCE takes NOW in ticks of the 32.768
;;;; kHz time base since power-on, and the date is the epoch (RTC-SET-EPOCH,
;;;; seconds since 1970-01-01 00:00 UTC) plus NOW's seconds plus what the
;;;; program set. The calendar is [CIVIL]'s days_from_civil and
;;;; civil_from_days. Registers:
;;;;
;;;;   A  bit 7 UIP (never set: an update is instantaneous here), bits 6:4
;;;;      the divider, 3:0 the periodic rate (1 and 2 are 256 and 128 Hz,
;;;;      3-15 are 32768 >> (rate - 1) Hz)
;;;;   B  bit 7 SET (the time stops; the registers take writes), 6 PIE, 5 AIE,
;;;;      4 UIE, 3 SQWE, 2 DM (1 binary, 0 BCD), 1 24/12 (1 24-hour), 0 DSE
;;;;   C  bit 7 IRQF, 6 PF, 5 AF, 4 UF; read only, cleared by its read
;;;;   D  bit 7 VRT (always 1)
;;;;
;;;; The alarm and the 12-hour mode are refused by name; daylight saving is
;;;; ignored.

(in-package :dev.timer.rtc)

(defconstant +rtc-hz+ 32768)
(defconstant +rf-alarm+ 0)
(defconstant +rf-12h+ 1)

(defstruct (rtc (:include dev) (:conc-name rtc-))
  (ram (make-array 256 :element-type 'u8 :initial-element 0) :type (simple-array u8 (256)))
  (epoch 0 :type u64)          ; seconds since 1970 at NOW 0
  (offset 0 :type (signed-byte 64))   ; what the program set, in seconds from the running time
  (now 0 :type u64)            ; the last NOW given, 32.768 kHz ticks
  (held 0 :type u64)           ; the time when SET was raised, in seconds since 1970
  (pseen 0 :type u64)          ; periodic periods taken
  (useen 0 :type u64))         ; seconds taken (update-ended)

(defun rtc-reset (r)
  "the clock at power-on (CMOS RAM is battery backed: the machine fills it): register A 26h, B 02h (24-hour, BCD), D 80h"
  (declare (type rtc r))
  (setf (aref (rtc-ram r) #xA) #x26 (aref (rtc-ram r) #xB) #x02 (aref (rtc-ram r) #xC) 0 (aref (rtc-ram r) #xD) #x80
        (rtc-offset r) 0 (rtc-now r) 0 (rtc-pseen r) 0 (rtc-useen r) 0)
  nil)

(defun rtc-set-epoch (r seconds) (declare (type rtc r) (type u64 seconds)) (setf (rtc-epoch r) seconds) nil)
(defun rtc-cmos (r i) (declare (type rtc r) (type u32 i)) (aref (rtc-ram r) (logand i #xFF)))
(defun rtc-set-cmos (r i v) (declare (type rtc r) (type u32 i v)) (setf (aref (rtc-ram r) (logand i #xFF)) (wrap 8 v)) nil)

;;; ---- the calendar ([CIVIL]) ----------------------------------------------------------------------

(defun days-from-civil (y m d)
  "days from 1970-01-01 to Y-M-D (a year 1970 or later)"
  (declare (type u32 y m d))
  (let* ((yy (if (<= m 2) (- y 1) y)) (era (floor yy 400)) (yoe (- yy (* era 400)))
         (doy (+ (floor (+ (* 153 (if (> m 2) (- m 3) (+ m 9))) 2) 5) (- d 1)))
         (doe (+ (* yoe 365) (floor yoe 4) (- (floor yoe 100)) doy)))
    (declare (type u32 yy era yoe doy doe))
    (- (+ (* era 146097) doe) 719468)))

(defun civil (z)
  "the date of day Z since 1970-01-01 -> year * 65536 + month * 256 + day"
  (declare (type u64 z))
  (let* ((zz (+ z 719468)) (era (floor zz 146097)) (doe (- zz (* era 146097)))
         (yoe (floor (- (+ (- doe (floor doe 1460)) (floor doe 36524)) (floor doe 146096)) 365))
         (doy (- doe (- (+ (* 365 yoe) (floor yoe 4)) (floor yoe 100))))
         (mp (floor (+ (* 5 doy) 2) 153))
         (d (+ (- doy (floor (+ (* 153 mp) 2) 5)) 1))
         (m (if (< mp 10) (+ mp 3) (- mp 9)))
         (y (+ yoe (* era 400) (if (<= m 2) 1 0))))
    (declare (type u64 zz era doe yoe doy mp d m y))
    (+ (* y 65536) (* m 256) d)))

;;; ---- the registers -------------------------------------------------------------------------------

(defun clock (r)
  "the time that runs, in seconds since 1970, whether SET holds it or not"
  (declare (type rtc r))
  (wrap 64 (+ (rtc-epoch r) (floor (rtc-now r) +rtc-hz+) (rtc-offset r))))

(defun running (r)
  "the time now in seconds since 1970, as the program sees it"
  (declare (type rtc r))
  (if (logbitp 7 (aref (rtc-ram r) #xB)) (rtc-held r) (clock r)))

(defun enc (r v)
  "V in the data mode of register B: BCD or binary"
  (declare (type rtc r) (type u32 v))
  (if (logbitp 2 (aref (rtc-ram r) #xB)) v (+ (* 16 (floor v 10)) (mod v 10))))

(defun dec (r v)
  (declare (type rtc r) (type u32 v))
  (if (logbitp 2 (aref (rtc-ram r) #xB)) v (+ (* 10 (ash v -4)) (logand v 15))))

(defun time-field (r i)
  "time and date byte I (0, 2, 4, 6-9) of the time now, and the century (32h)"
  (declare (type rtc r) (type u32 i))
  (let* ((t0 (running r)) (days (floor t0 86400)) (s (mod t0 86400)) (ymd (civil days)) (y (ash ymd -16)))
    (declare (type u64 t0 days s ymd y))
    (enc r (case i
             (0 (mod s 60))
             (2 (mod (floor s 60) 60))
             (4 (floor s 3600))
             (6 (+ 1 (mod (+ days 4) 7)))
             (7 (logand ymd #xFF))
             (8 (logand (ash ymd -8) #xFF))
             (9 (mod y 100))
             (otherwise (floor y 100))))))

(defun set-field (r i v)
  "time and date byte I written V while SET holds the time: the held time changed by it"
  (declare (type rtc r) (type u32 i v))
  (let* ((t0 (rtc-held r)) (days (floor t0 86400)) (s (mod t0 86400)) (ymd (civil days))
         (y (ash ymd -16)) (mo (logand (ash ymd -8) #xFF)) (d (logand ymd #xFF))
         (hh (floor s 3600)) (mm (mod (floor s 60) 60)) (ss (mod s 60)) (n (dec r v)))
    (declare (type u64 t0 days s ymd y mo d hh mm ss n))
    (case i
      (0 (setq ss (min n 59)))
      (2 (setq mm (min n 59)))
      (4 (setq hh (min n 23)))
      (7 (setq d (max 1 (min n 31))))
      (8 (setq mo (max 1 (min n 12))))
      (9 (setq y (+ (* 100 (floor y 100)) (min n 99))))
      (#x32 (setq y (+ (* 100 n) (mod y 100))))
      (otherwise nil))
    (when (< y 1970) (setq y 1970))
    (setf (rtc-held r) (+ (* 86400 (days-from-civil y mo d)) (* 3600 hh) (* 60 mm) ss)))
  nil)

(defun period (r)
  "the periodic interrupt's period in 32.768 kHz ticks, 0 for none"
  (declare (type rtc r))
  (let ((rate (logand (aref (rtc-ram r) #xA) 15)))
    (declare (type u32 rate))
    (cond ((= rate 0) 0) ((<= rate 2) (ash 1 (+ rate 6))) (t (ash 1 (- rate 1))))))

(defun rtc-advance (r now)
  "the clock at NOW (32.768 kHz ticks since power-on): register C's flags set for the periods and seconds passed"
  (declare (type rtc r) (type u64 now))
  (when (> now (rtc-now r)) (setf (rtc-now r) now))
  (let ((p (period r)) (c (aref (rtc-ram r) #xC)) (b (aref (rtc-ram r) #xB)))
    (declare (type u32 p c b))
    (when (> p 0)
      (let ((k (floor now p)))
        (declare (type u64 k))
        (when (> k (rtc-pseen r)) (setf (rtc-pseen r) k c (logior c #x40)))))
    (let ((k (floor now +rtc-hz+)))
      (declare (type u64 k))
      (when (and (> k (rtc-useen r)) (not (logbitp 7 b))) (setf (rtc-useen r) k c (logior c #x10))))
    (when (/= (logand c (logand b #x70)) 0) (setq c (logior c #x80)))
    (setf (aref (rtc-ram r) #xC) c))
  nil)

(defun rtc-line (r)
  "IRQ8: IRQF"
  (declare (type rtc r))
  (if (logbitp 7 (aref (rtc-ram r) #xC)) 1 0))

(defun rtc-next-event (r)
  "the 32.768 kHz ticks to the next periodic or update interrupt it is enabled for, or #xFFFFFFFF"
  (declare (type rtc r))
  (let ((b (aref (rtc-ram r) #xB)) (p (period r)) (n #xFFFFFFFF) (now (rtc-now r)))
    (declare (type u32 b p n) (type u64 now))
    (when (and (logbitp 6 b) (> p 0)) (setq n (min n (- p (mod now p)))))
    (when (logbitp 4 b) (setq n (min n (- +rtc-hz+ (mod now +rtc-hz+)))))
    n))

;; an index of the 256 bytes of both banks; what has no name here is CMOS RAM (the alarm bytes' too)
(defdevice mc146818 :size #x100 :width 8 :state (rtc r :declared t)
  :rest (aref (rtc-ram r) off) :rest-write ((setf (aref (rtc-ram r) off) v)))
(defdevreg mc146818 time  (#x00 :count 3 :stride 2) :keep 0 :read (time-field r (* 2 i))
  :write ((when (logbitp 7 (aref (rtc-ram r) #xB)) (set-field r (* 2 i) v))))
(defdevreg mc146818 alarm (#x01 :count 3 :stride 2) :place (aref (rtc-ram r) (+ 1 (* 2 i))))
(defdevreg mc146818 date  (#x06 :count 4) :keep 0 :read (time-field r (+ 6 i))
  :write ((when (logbitp 7 (aref (rtc-ram r) #xB)) (set-field r (+ 6 i) v))))
(defdevreg mc146818 register-a #x0A :place (aref (rtc-ram r) #xA) :read (logand (aref (rtc-ram r) #xA) #x7F))   ; UIP: never
(defdevreg mc146818 register-b #x0B :place (aref (rtc-ram r) #xB)
  :write ((when (and (logbitp 7 v) (not (logbitp 7 old))) (setf (rtc-held r) (clock r)))
          (when (and (logbitp 7 old) (not (logbitp 7 v)))
            ;; the time set runs from now on
            (setf (rtc-offset r) (- (rtc-held r) (+ (rtc-epoch r) (floor (rtc-now r) +rtc-hz+)))))
          (when (logbitp 5 v) (dev-refuse r +rf-alarm+ "rtc: the alarm interrupt (register B " (hex v 2) ") is not described"))
          (unless (logbitp 1 v) (dev-refuse r +rf-12h+ "rtc: the 12-hour mode (register B " (hex v 2) ") is not described"))))
(defdevreg mc146818 register-c #x0C :access :ro :place (aref (rtc-ram r) #xC) :read-acts t
  :read (prog1 (aref (rtc-ram r) #xC) (setf (aref (rtc-ram r) #xC) 0)))
(defdevreg mc146818 register-d #x0D :access :ro :read #x80)                                           ; VRT
(defdevreg mc146818 century #x32 :place (aref (rtc-ram r) #x32) :read (time-field r #x32)
  :write ((when (logbitp 7 (aref (rtc-ram r) #xB)) (set-field r #x32 v))))
(define-device-access mc146818 :read rtc-read :write rtc-byte-write)

(defun rtc-write (r i v)
  "byte I (0-FFh) of the clock written V"
  (declare (type rtc r) (type u32 i v))
  (rtc-byte-write r i (logand v #xFF)))
