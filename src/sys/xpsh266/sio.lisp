;;;; sio.lisp - the board's Super I/O, a National PC87307: its configuration registers, its RTC with the three banks, its KBC, GPIO and power management.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The chip is the PC87307 *(the BIOS's accesses: index 07h through 2Eh,
;;;; logical devices 0-3, 7 and 8 as [PC87307] numbers them; its SID, C0h,
;;;; is not read)*. [PC87307] 2.1-2.4, Tables 2-2, 2-11 to 2-20:
;;;;
;;;;   2Eh, 2Fh     the index and data registers (the BADDR straps 11b: "PnP
;;;;                Motherboard, Wake in Config state. Index 002Eh")
;;;;   07h          the logical device number (LDN)     20h  SID, C0h
;;;;   21h-24h      SIOC1, SIOC2, the chip select index and data; 27h
;;;;   30h          a device's Activate (bit 0)         60h-63h  its bases
;;;;   70h, 71h     its IRQ and IRQ type                74h, 75h  its DMA
;;;;   F0h-FFh      its own configuration registers
;;;;
;;;; Each device's registers reset to the table's values; the CFG0 strap is 1
;;;; *(unverified: the board's)*: the FDC, the KBC and the RTC wake up
;;;; active. Each device answers at its base while it is active:
;;;;
;;;;   LDN 0  the KBC (src/dev/input/ps2, legacy.lisp's i8042) at 60h and 64h
;;;;   LDN 2  the RTC (src/dev/timer/rtc) at its base (70h) and base + 1: CRA's
;;;;          DV2-0 select the bank of indexes 40h-7Fh ([PC87307] Table 4-3:
;;;;          010b bank 0, 011b bank 1, 100b bank 2). Bank 0's are battery
;;;;          backed RAM (Table 4-7), bank 1 the century (48h) and the upper
;;;;          128 bytes through 50h and 53h (Table 4-8), bank 2 the APC's
;;;;          (Table 4-9: kept; the APC's power events are not described)
;;;;   LDN 7  the GPIO ports (8.1, Table 8-1): a data read gives an
;;;;          output's latch and an input's pin. The latches and pull-ups
;;;;          reset to FFh. An input with no wire reads 1, its pull-up's
;;;;          level. Port 1 bit 5 (GPIO15) drives SMI#: its fall raises an
;;;;          SMI *(unverified: the board's schematic is not at hand; Dell's
;;;;          BIOS copies its SMM handler, drives GPIO15 low and wants it
;;;;          high again, as the handler leaves it)*
;;;;   LDN 8  power management, an index and a data register at its base:
;;;;          FER1 and FER2 reset to FFh (9.2.3, 9.2.4), the others to 0;
;;;;          its registers kept *(a gap: FER1 and FER2 do not gate the
;;;;          devices)*
;;;;
;;;; The FDC (LDN 3), the parallel port (4) and the UARTs (5, 6) are not
;;;; described *(gaps: their ports read all ones, as with no device)*.
;;;; Indexes 0Eh-3Fh are shared by the banks and are dev.timer.rtc's RAM; the
;;;; upper 128 bytes are its RAM at 80h-FFh. dev.timer.rtc reads index 32h as the
;;;; century (QEMU's PC): the PC87307's 32h is RAM *(a gap: kept)*.

(in-package :sys.xpsh266)

(declaim (type (simple-array u8 (2304)) *sio-ldn*) (type (simple-array u8 (32)) *sio-glob*)
         (type (simple-array u8 (64)) *rtc-apc*) (type (simple-array u8 (256)) *pm-regs*)
         (type (simple-array u8 (16)) *gpio*)
         (type u32 *sio-index* *sio-ldn-sel* *rtc-uaddr* *rtc-century* *pm-index*))
(defparameter *sio-ldn* (make-array 2304 :element-type 'u8 :initial-element 0))   ; 9 devices x 256
(defparameter *sio-glob* (make-array 32 :element-type 'u8 :initial-element 0))    ; indexes 00h-1Fh shift: 20h-3Fh
(defparameter *rtc-apc* (make-array 64 :element-type 'u8 :initial-element 0))
(defparameter *pm-regs* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *gpio* (make-array 16 :element-type 'u8 :initial-element 0))
(defparameter *sio-index* 0)
(defparameter *sio-ldn-sel* 0)
(defparameter *rtc-uaddr* 0)
(defparameter *rtc-century* 0)
(defparameter *pm-index* 0)

(defun ldn-reg (d i) (declare (type u32 d i)) (aref *sio-ldn* (+ (* d 256) i)))
(defun ldn-set (d i v) (declare (type u32 d i v)) (setf (aref *sio-ldn* (+ (* d 256) i)) (logand v #xFF)) nil)

(defun ldn-active-p (d) (declare (type u32 d)) (logbitp 0 (ldn-reg d #x30)))
(defun ldn-base (d k)
  "device D's base K (0: 60h-61h, 1: 62h-63h)"
  (declare (type u32 d k))
  (logior (ash (ldn-reg d (+ #x60 (* 2 k))) 8) (ldn-reg d (+ #x61 (* 2 k)))))

(defun ldn-defaults (d act b0 b1 irq type dma0 dma1)
  (declare (type u32 d act b0 b1 irq type dma0 dma1))
  (ldn-set d #x30 act)
  (ldn-set d #x60 (ash b0 -8)) (ldn-set d #x61 (logand b0 #xFF))
  (ldn-set d #x62 (ash b1 -8)) (ldn-set d #x63 (logand b1 #xFF))
  (ldn-set d #x70 irq) (ldn-set d #x71 type) (ldn-set d #x74 dma0) (ldn-set d #x75 dma1)
  nil)

(defun sio-reset ()
  "the registers at a hard reset ([PC87307] Tables 2-11 to 2-20); the RTC's banks are battery backed and stay"
  (dotimes (k 2304) (setf (aref *sio-ldn* k) 0))
  (dotimes (k 32) (setf (aref *sio-glob* k) 0))
  (setf (aref *sio-glob* 0) #xC0 (aref *sio-glob* 1) #x04 (aref *sio-glob* 2) #x03)
  (ldn-defaults 0 1 #x60 #x64 1 2 4 4)          ; the KBC: active by CFG0
  (ldn-defaults 1 0 0 0 #x0C 2 4 4)             ; the mouse
  (ldn-defaults 2 1 #x70 0 8 0 4 4)             ; the RTC: active by CFG0
  (ldn-defaults 3 1 #x3F2 0 6 3 2 4)            ; the FDC: active by CFG0
  (ldn-defaults 4 0 #x278 0 7 0 4 4)            ; the parallel port
  (ldn-defaults 5 0 #x2F8 0 3 3 4 4)            ; UART2
  (ldn-defaults 6 0 #x3F8 0 4 3 4 4)            ; UART1
  (ldn-defaults 7 0 0 0 0 0 4 4)                ; GPIO
  (ldn-defaults 8 0 0 0 0 0 4 4)                ; power management
  (dotimes (k 256) (setf (aref *pm-regs* k) 0))
  (setf (aref *pm-regs* 0) #xFF (aref *pm-regs* 1) #xFF)
  ;; per port: data FFh, direction 00h (inputs), output type 00h, pull-up FFh (Table 8-1)
  (dotimes (k 16) (setf (aref *gpio* k) 0))
  (dotimes (k 2) (setf (aref *gpio* (* 4 k)) #xFF (aref *gpio* (+ 3 (* 4 k))) #xFF))
  (setq *gpio15* 1)
  (setq *sio-index* 0 *sio-ldn-sel* 0 *pm-index* 0)
  nil)

;; the configuration registers, by index; the read-only ones (SID, 27h, the DMA of the devices without one) keep theirs
(defun ldn-read (i) (declare (type u32 i)) (ldn-reg *sio-ldn-sel* i))
(defun ldn-write (i v) (declare (type u32 i v)) (ldn-set *sio-ldn-sel* i v))

(defun dma0-write (v)
  (declare (type u32 v))
  (unless (= (ldn-reg *sio-ldn-sel* #x74) 4) (ldn-set *sio-ldn-sel* #x74 v))
  nil)

(defun activate-write (v)
  (declare (type u32 v))
  (ldn-set *sio-ldn-sel* #x30 v)
  (when (= *sio-ldn-sel* 0) (pic-update))
  nil)

(defdevice sio-cfg :size 256 :width 8)
(defdevreg sio-cfg ldn #x07 :place *sio-ldn-sel*)
(defdevreg sio-cfg sid #x20 :access :ro :read (aref *sio-glob* 0))
(defdevreg sio-cfg sioc (#x21 :count 4) :place (aref *sio-glob* (+ i 1)))
(defdevreg sio-cfg shared (#x25 :count 11) :access :ro :read (aref *sio-glob* (+ i 5)))
;; 30h-FFh are the selected logical device's, 0-8
(defdevreg sio-cfg activate #x30 :when (< *sio-ldn-sel* 9) :keep 0 :read (ldn-read #x30) :write ((activate-write v)))
(defdevreg sio-cfg device-low (#x31 :count 67) :when (< *sio-ldn-sel* 9) :keep 0 :read (ldn-read (+ i #x31))
  :write ((ldn-write (+ i #x31) v)))
(defdevreg sio-cfg dma-0 #x74 :when (< *sio-ldn-sel* 9) :keep 0 :read (ldn-read #x74) :write ((dma0-write v)))
(defdevreg sio-cfg dma-1 #x75 :when (< *sio-ldn-sel* 9) :access :ro :read (ldn-read #x75))
(defdevreg sio-cfg device-high (#x76 :count 138) :when (< *sio-ldn-sel* 9) :keep 0 :read (ldn-read (+ i #x76))
  :write ((ldn-write (+ i #x76) v)))
(define-device-access sio-cfg :read sio-cfg-read :write sio-cfg-write)

;;; ---- the RTC and its banks ----------------------------------------------------------------------

(defun rtc-bank ()
  "the bank CRA's DV2-0 select ([PC87307] Table 4-3): 0, 1, 2, or 3 for the undefined test setting"
  (case (ldb (byte 3 4) (rtc-cmos *rtc* #xA)) (3 1) (4 2) (5 3) (otherwise 0)))

;; the RTC's indexes: 00h-3Fh the clock and dev.timer.rtc's RAM in every bank, 40h-7Fh what the bank says (0 where
;; bank 1 has nothing)
;; bank 1 from 40h: the century (48h) and the upper 128 bytes through an address (50h) and data (53h)
(defdevice sio-rtc-bank1 :size 64 :width 8)
(defdevreg sio-rtc-bank1 century #x08 :place *rtc-century*)
(defdevreg sio-rtc-bank1 upper-address #x10 :place *rtc-uaddr* :keep #x7F)
(defdevreg sio-rtc-bank1 upper-data #x13 :keep 0 :read-acts t :read (rtc-cmos *rtc* (logior #x80 *rtc-uaddr*))
  :write ((rtc-set-cmos *rtc* (logior #x80 *rtc-uaddr*) v)))
(define-device-access sio-rtc-bank1 :read sio-rtc-bank1-read :write sio-rtc-bank1-write)

(defdevice sio-rtc-index :size 128 :width 8)
(defdevreg sio-rtc-index clock (0 :count 64) :keep 0 :read-acts t :moves t :read (rtc-read *rtc* i)
  :write ((rtc-write *rtc* i v)))
(defdevreg sio-rtc-index battery (#x40 :count 64) :when (= (rtc-bank) 0) :keep 0 :read (rtc-cmos *rtc* (+ i #x40))
  :write ((rtc-set-cmos *rtc* (+ i #x40) v)))
(defdevreg sio-rtc-index bank-1 (#x40 :count 64) :when (= (rtc-bank) 1) :keep 0 :read-acts t :read (sio-rtc-bank1-read i)
  :write ((sio-rtc-bank1-write i v)))
;; bank 2, the APC's: kept; 42h is read only
(defdevreg sio-rtc-index apc (#x40 :count 64) :when (= (rtc-bank) 2) :keep 0 :read (aref *rtc-apc* i)
  :write ((unless (= i 2) (setf (aref *rtc-apc* i) v))))
(defdevreg sio-rtc-index test (#x40 :count 64) :when (= (rtc-bank) 3) :access :ro :read #xFF)
(define-device-access sio-rtc-index :read rtc-index-read :write rtc-index-write)

;; base and base + 1: the index (read/write on the PC87307) and the data
(defdevice sio-rtc-ports :size 2 :width 8)
(defdevreg sio-rtc-ports index 0 :place *rtc-index* :keep #x7F)
(defdevreg sio-rtc-ports data 1 :keep 0 :read-acts t :moves t :read (rtc-index-read *rtc-index*)
  :write ((rtc-index-write *rtc-index* v)))
(define-device-access sio-rtc-ports :read sio-rtc-ports-read :write sio-rtc-ports-write)

(defun rtc-port-read (port)
  "the RTC's index or data register"
  (declare (type u32 port))
  (rtc-advance *rtc* (rtc-now))
  (let ((v (sio-rtc-ports-read (if (= port (ldn-base 2 0)) 0 1))))
    (declare (type u32 v))
    (isa-line (ldn-reg 2 #x70) (rtc-line *rtc*))
    v))

(defun rtc-port-write (port v)
  (declare (type u32 port v))
  (sio-rtc-ports-write (if (= port (ldn-base 2 0)) 0 1) (logand v #xFF))
  (isa-line (ldn-reg 2 #x70) (rtc-line *rtc*))
  nil)

;;; ---- power management and the GPIO ports -----------------------------------------------------------

(defdevice sio-pm :size 2 :width 8)
(defdevreg sio-pm index 0 :place *pm-index*)
(defdevreg sio-pm data 1 :place (aref *pm-regs* *pm-index*))
(define-device-access sio-pm :read sio-pm-read :write sio-pm-write)

(declaim (type u32 *gpio15*))
(defparameter *gpio15* 1)                ; GPIO15's level, SMI# (1 high)

(defun gpio-pins (k)
  "port K's (0, 1) pins: an output's latch, an input's level; no input has a wire, so each reads its pull-up's 1"
  (declare (type u32 k))
  (let ((latch (aref *gpio* (* 4 k))) (dir (aref *gpio* (+ 1 (* 4 k)))))
    (declare (type u32 latch dir))
    (logand #xFF (logior (logand latch dir) (lognot dir)))))

(defun gpio15-sync ()
  "GPIO15 drives SMI#: a fall from high to low raises an SMI (*unverified*, the header)"
  (let ((now (ldb (byte 1 5) (gpio-pins 0))))
    (declare (type u32 now))
    (when (and (= *gpio15* 1) (= now 0)) (setq *smi-pending* 1))
    (setq *gpio15* now))
  nil)

;; a port's four registers, two ports (Table 8-1); a data read gives the pins
(defdevice sio-gpio :size 8 :width 8)
(defdevreg sio-gpio data (0 :count 2 :stride 4) :place (aref *gpio* (* 4 i)) :read (gpio-pins i) :write ((gpio15-sync)))
(defdevreg sio-gpio direction (1 :count 2 :stride 4) :place (aref *gpio* (+ 1 (* 4 i))) :write ((gpio15-sync)))
(defdevreg sio-gpio output-type (2 :count 2 :stride 4) :place (aref *gpio* (+ 2 (* 4 i))) :write ((gpio15-sync)))
(defdevreg sio-gpio pull-up (3 :count 2 :stride 4) :place (aref *gpio* (+ 3 (* 4 i))) :write ((gpio15-sync)))
(define-device-access sio-gpio :read sio-gpio-read :write sio-gpio-write)

;;; ---- the decode ----------------------------------------------------------------------------------

(defun sio-p (port)
  "PORT is the Super I/O's now: its configuration, the active KBC, RTC, GPIO and power management"
  (declare (type u32 port))
  (or (= port #x2E) (= port #x2F)
      (and (or (= port (ldn-base 0 0)) (= port (ldn-base 0 1))) (ldn-active-p 0))
      (and (ldn-active-p 2) (>= port (ldn-base 2 0)) (<= port (+ (ldn-base 2 0) 1)))
      (and (ldn-active-p 7) (/= (ldn-base 7 0) 0) (>= port (ldn-base 7 0)) (< port (+ (ldn-base 7 0) 4)))
      (and (ldn-active-p 7) (/= (ldn-base 7 1) 0) (>= port (ldn-base 7 1)) (< port (+ (ldn-base 7 1) 4)))
      (and (ldn-active-p 8) (/= (ldn-base 8 0) 0) (>= port (ldn-base 8 0)) (<= port (+ (ldn-base 8 0) 1)))))

;; where each of the chip's registers lies now; a port that SIO-P took reaches one of these
(defbusmap sio-bus (:bits 16 :sizes (8) :open #xFF)
  (config-index #x2E 1 :value *sio-index*)
  (config-data #x2F 1 :read (sio-cfg-read *sio-index*) :write (sio-cfg-write *sio-index* v))
  (kbc-data 0 #x10000 :window ((ldn-base 0 0) 1) :when (ldn-active-p 0) :read (i8042-read #x60) :write (i8042-write #x60 v))
  (kbc-command 0 #x10000 :window ((ldn-base 0 1) 1) :when (ldn-active-p 0) :read (i8042-read #x64) :write (i8042-write #x64 v))
  (rtc 0 #x10000 :window ((ldn-base 2 0) 2) :when (ldn-active-p 2) :read (rtc-port-read a) :write (rtc-port-write a v))
  (power 0 #x10000 :window ((ldn-base 8 0) 2) :when (and (ldn-active-p 8) (/= (ldn-base 8 0) 0))
    :read (sio-pm-read off) :write (sio-pm-write off v))
  (gpio-1 0 #x10000 :window ((ldn-base 7 0) 4) :when (and (ldn-active-p 7) (/= (ldn-base 7 0) 0))
    :read (sio-gpio-read off) :write (sio-gpio-write off v))
  (gpio-2 0 #x10000 :window ((ldn-base 7 1) 4) :when (and (ldn-active-p 7) (/= (ldn-base 7 1) 0))
    :read (sio-gpio-read (+ off 4)) :write (sio-gpio-write (+ off 4) v)))

(defun sio-read8 (port)
  (declare (type u32 port))
  (sio-bus-read8 port))

(defun sio-write8 (port v)
  (declare (type u32 port v))
  (sio-bus-write8 port (logand v #xFF))
  nil)
