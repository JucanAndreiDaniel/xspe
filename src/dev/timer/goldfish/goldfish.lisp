;;;; goldfish.lisp - Android / QEMU Goldfish Real Time Clock (64-bit nanosecond RTC).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [GOLDFISH-RTC] (Android Goldfish virtual hardware RTC specification
;;;; and Linux drivers/rtc/rtc-goldfish.c):
;;;;   00h  TIME_LOW         (RW) read latches 64-bit ns clock's high word and returns bits 31:0;
;;;;                              write adjusts low 32 bits of clock time *(unverified)*
;;;;   04h  TIME_HIGH        (RW) read returns latched bits 63:32 from last TIME_LOW read;
;;;;                              write adjusts high 32 bits of clock time *(unverified)*
;;;;   08h  ALARM_LOW        (RW) bits 31:0 of 64-bit ns alarm; write arms the alarm
;;;;   0Ch  ALARM_HIGH       (RW) bits 63:32 of 64-bit ns alarm
;;;;   10h  IRQ_ENABLED      (RW) bit 0 enables alarm interrupt output
;;;;   14h  CLEAR_ALARM      (WO) any write disarms the active alarm
;;;;   18h  ALARM_STATUS     (RO) 1 while an alarm is armed, 0 otherwise *(unverified)*
;;;;   1Ch  CLEAR_INTERRUPT  (WO) any write clears the pending alarm interrupt
;;;;
;;;; Time is purely virtual nanoseconds advanced via GOLDFISH-RTC-TICK or
;;;; GOLDFISH-RTC-ADVANCE. When armed and current time >= alarm, the alarm
;;;; disarms and raises the pending interrupt flag.

(in-package :dev.timer.goldfish)

(defstruct (goldfish-rtc (:include dev) (:conc-name goldfish-rtc-))
  (now 0 :type u64)                      ; virtual nanoseconds elapsed
  (offset 0 :type u64)                   ; modulo-2^64 offset added to NOW
  (latch-high 0 :type u32)               ; high 32 bits captured on TIME_LOW read
  (alarm 0 :type u64)                    ; 64-bit alarm timestamp in ns
  (alarm-armed 0 :type u32)              ; 1 while alarm is armed
  (irq-enabled 0 :type u32)              ; bit 0 = IRQ_ENABLED
  (irq-pending 0 :type u32))             ; 1 while alarm interrupt is pending

(defun goldfish-rtc-time-ns (g)
  "Current 64-bit virtual nanosecond timestamp."
  (declare (type goldfish-rtc g))
  (wrap 64 (+ (goldfish-rtc-now g) (goldfish-rtc-offset g))))

(defun goldfish-rtc-update-irq (g)
  (declare (type goldfish-rtc g))
  (setf (dev-irq g) (logand (goldfish-rtc-irq-pending g) (goldfish-rtc-irq-enabled g) 1))
  nil)

(defun goldfish-rtc-check-alarm (g)
  "Fire alarm if armed and current time >= alarm timestamp."
  (declare (type goldfish-rtc g))
  (when (and (/= (goldfish-rtc-alarm-armed g) 0)
             (>= (goldfish-rtc-time-ns g) (goldfish-rtc-alarm g)))
    (setf (goldfish-rtc-alarm-armed g) 0
          (goldfish-rtc-irq-pending g) 1)
    (goldfish-rtc-update-irq g))
  nil)

(defun goldfish-rtc-read-time-low (g)
  "Latch bits 63:32 of current ns time into LATCH-HIGH and return bits 31:0."
  (declare (type goldfish-rtc g))
  (let ((t64 (goldfish-rtc-time-ns g)))
    (declare (type u64 t64))
    (setf (goldfish-rtc-latch-high g) (ldb (byte 32 32) t64))
    (ldb (byte 32 0) t64)))

(defun goldfish-rtc-write-time-low (g written mask)
  (declare (type goldfish-rtc g) (type u32 written mask))
  (let* ((t64 (goldfish-rtc-time-ns g))
         (lo (dev-merge (ldb (byte 32 0) t64) written mask))
         (hi (ldb (byte 32 32) t64))
         (target (logior (ash hi 32) lo)))
    (declare (type u64 t64 target) (type u32 lo hi))
    (setf (goldfish-rtc-offset g) (wrap 64 (- target (goldfish-rtc-now g))))
    (goldfish-rtc-check-alarm g))
  nil)

(defun goldfish-rtc-write-time-high (g written mask)
  (declare (type goldfish-rtc g) (type u32 written mask))
  (let* ((t64 (goldfish-rtc-time-ns g))
         (lo (ldb (byte 32 0) t64))
         (hi (dev-merge (ldb (byte 32 32) t64) written mask))
         (target (logior (ash hi 32) lo)))
    (declare (type u64 t64 target) (type u32 lo hi))
    (setf (goldfish-rtc-offset g) (wrap 64 (- target (goldfish-rtc-now g))))
    (goldfish-rtc-check-alarm g))
  nil)

(defun goldfish-rtc-write-alarm-low (g written mask)
  "Write ALARM_LOW and arm the alarm."
  (declare (type goldfish-rtc g) (type u32 written mask))
  (let* ((cur (goldfish-rtc-alarm g))
         (lo (dev-merge (ldb (byte 32 0) cur) written mask))
         (hi (ldb (byte 32 32) cur)))
    (declare (type u64 cur) (type u32 lo hi))
    (setf (goldfish-rtc-alarm g) (logior (ash hi 32) lo)
          (goldfish-rtc-alarm-armed g) 1)
    (goldfish-rtc-check-alarm g))
  nil)

(defun goldfish-rtc-write-alarm-high (g written mask)
  "Write ALARM_HIGH without arming until ALARM_LOW is written."
  (declare (type goldfish-rtc g) (type u32 written mask))
  (let* ((cur (goldfish-rtc-alarm g))
         (lo (ldb (byte 32 0) cur))
         (hi (dev-merge (ldb (byte 32 32) cur) written mask)))
    (declare (type u64 cur) (type u32 lo hi))
    (setf (goldfish-rtc-alarm g) (logior (ash hi 32) lo)))
  nil)

(defdevice goldfish-rtc :size #x1000 :width 32 :order :le :lanes t :state (goldfish-rtc g :declared t))

(defdevreg goldfish-rtc time-low        #x00 :keep 0 :moves t :read-acts t
  :read (goldfish-rtc-read-time-low g)
  :write ((goldfish-rtc-write-time-low g written mask)))
(defdevreg goldfish-rtc time-high       #x04 :keep 0
  :read (goldfish-rtc-latch-high g)
  :write ((goldfish-rtc-write-time-high g written mask)))
(defdevreg goldfish-rtc alarm-low       #x08 :keep 0
  :read (ldb (byte 32 0) (goldfish-rtc-alarm g))
  :write ((goldfish-rtc-write-alarm-low g written mask)))
(defdevreg goldfish-rtc alarm-high      #x0C :keep 0
  :read (ldb (byte 32 32) (goldfish-rtc-alarm g))
  :write ((goldfish-rtc-write-alarm-high g written mask)))
(defdevreg goldfish-rtc irq-enabled     #x10 :place (goldfish-rtc-irq-enabled g) :reset 0 :keep 1
  :write ((goldfish-rtc-update-irq g)))
(defdevreg goldfish-rtc clear-alarm     #x14 :access :wo :keep 0
  :write ((setf (goldfish-rtc-alarm-armed g) 0 (goldfish-rtc-alarm g) 0)))
(defdevreg goldfish-rtc alarm-status    #x18 :access :ro :read (goldfish-rtc-alarm-armed g))
(defdevreg goldfish-rtc clear-interrupt #x1C :access :wo :keep 0
  :write ((setf (goldfish-rtc-irq-pending g) 0) (goldfish-rtc-update-irq g)))

(define-device-access goldfish-rtc)

(defun goldfish-rtc-reset (g)
  (declare (type goldfish-rtc g))
  (dev-reset g)
  (goldfish-rtc-registers-reset g)
  (setf (goldfish-rtc-now g) 0
        (goldfish-rtc-offset g) 0
        (goldfish-rtc-latch-high g) 0
        (goldfish-rtc-alarm g) 0
        (goldfish-rtc-alarm-armed g) 0
        (goldfish-rtc-irq-pending g) 0)
  nil)

(defun goldfish-rtc-set-epoch (g ns)
  "Set initial virtual epoch in nanoseconds (updates offset so TIME reads NS)."
  (declare (type goldfish-rtc g) (type u64 ns))
  (setf (goldfish-rtc-offset g) (wrap 64 (- ns (goldfish-rtc-now g))))
  (goldfish-rtc-check-alarm g)
  nil)

(defun goldfish-rtc-tick (g delta-ns)
  "Advance virtual time by DELTA-NS nanoseconds and check alarm."
  (declare (type goldfish-rtc g) (type u64 delta-ns))
  (when (> delta-ns 0)
    (setf (goldfish-rtc-now g) (wrap 64 (+ (goldfish-rtc-now g) delta-ns)))
    (goldfish-rtc-check-alarm g))
  nil)

(defun goldfish-rtc-advance (g now-ns)
  "Advance virtual time to absolute NOW-NS nanoseconds (if monotonic)."
  (declare (type goldfish-rtc g) (type u64 now-ns))
  (when (> now-ns (goldfish-rtc-now g))
    (setf (goldfish-rtc-now g) now-ns)
    (goldfish-rtc-check-alarm g))
  nil)

(defun goldfish-rtc-irq-p (g)
  (declare (type goldfish-rtc g))
  (/= (dev-irq g) 0))
