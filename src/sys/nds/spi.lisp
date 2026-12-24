;;;; spi.lisp - the ARM7's SPI bus and its three devices: the power chip, the firmware's flash, the touch screen.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2016-2026 melonDS team
;;;; Copyright 2026 the ScarletNX contributors
;;;;
;;;; A port of [MELONDS] src/SPI.cpp (GPL-3.0-or-later), for an ARM7 that
;;;; runs its program (arm7cpu.lisp); the HLE ARM7 answers its services in
;;;; their place (arm7/pxi.lisp). SPICNT 040001C0h: bits 0-1 the clock (4,
;;;; 2, 1 MHz, 512 kHz), 7 busy, 8-9 the device (0 the power chip, 1 the
;;;; firmware, 2 the touch screen), 11 the chip select held after the byte,
;;;; 14 an interrupt (bit 23) when a byte is done, 15 on; SPIDATA 040001C2h
;;;; the byte sent, then the byte received. Turning the bus off, or a byte
;;;; without bit 11, releases the device. A byte takes 8 bits at the clock:
;;;; 8 x (8 << the clock's bits) bus cycles, which SPICNT's busy bit shows;
;;;; its interrupt is asked when it is written (GBATEK "DS Serial Peripheral
;;;; Interface Bus" *(unverified)*).
;;;;
;;;; - The power chip: a register's index byte (bit 7 a read), then its value;
;;;;   registers 0-4 with melonDS's write masks, register 4 40h at the reset;
;;;;   register 0's bit 6 turns the console off, which ends the run.
;;;; - The firmware's flash: the flash the boot makes (arm7/pxi.lisp's
;;;;   +FLASH-STORE+): 03h read from a 24-bit address, 05h the status
;;;;   register, 06h and 04h write enable and disable, 0Ah a page write (taken
;;;;   with writes enabled, which the chip select's release after it ends; what
;;;;   it writes from 3FA00h on is kept by save.lisp), 9Fh the JEDEC ID (20h
;;;;   40h 12h); another command answers FFh, said once.
;;;; - The touch screen: a control byte (bit 7) picks the channel, 1 Y, 5 X
;;;;   (the pointer's screen position x 16, as the firmware's calibration the
;;;;   boot writes maps it; in lle the sample that the calibration in the
;;;;   user's firmware maps to it; Y FFFh while nothing touches), 6 the microphone
;;;;   (silence, 800h), another FFFh; the next two bytes give the 12-bit
;;;;   result's high 7 bits, then its low 5 bits shifted left by 3; bit 3 of
;;;;   the control byte keeps 8 bits.

(in-package :sys.nds)

(defconstant +irq-spi+ 23)

(declaim (type u16 *spicnt*) (type u8 *spi-data* *spi-hold* *pm-index* *fw-cmd* *fw-status* *tsc-control*)
         (type u32 *spi-pos* *fw-addr* *tsc-result* *tsc-pos*) (type u64 *spi-busy-until*)
         (type (simple-array u8 (8)) *pm-regs*))
(defparameter *spicnt* 0)
(defparameter *spi-data* 0)              ; the byte the device answered
(defparameter *spi-hold* 0)              ; 1 while a device holds a command (its chip select)
(defparameter *spi-pos* 0)               ; the byte of the command, from 1
(defparameter *spi-busy-until* 0)        ; the ARM7's cycle a byte's transfer ends at
(defparameter *pm-index* 0)
(defparameter *pm-regs* (make-array 8 :element-type 'u8 :initial-element 0))
(defparameter *fw-cmd* 0)
(defparameter *fw-addr* 0)
(defparameter *fw-status* 0)
(defparameter *tsc-control* 0)
(defparameter *tsc-result* 0)
(defparameter *tsc-pos* 0)               ; the touch screen's byte since its control byte (kept past a release)

(defun spi-reset ()
  (setq *spicnt* 0 *spi-data* 0 *spi-hold* 0 *spi-pos* 0 *spi-busy-until* 0 *pm-index* 0 *fw-cmd* 0 *fw-addr* 0
        *fw-status* 0 *tsc-control* 0 *tsc-result* 0 *tsc-pos* 0)
  (dotimes (i 8) (setf (aref *pm-regs* i) 0))
  (setf (aref *pm-regs* 4) #x40)
  nil)

;; the power chip's registers, by the index byte's low 3 bits: melonDS's write masks, the other bits stay as they are
(defdevice nds-power-chip :size 8 :width 8)
(defdevreg nds-power-chip power0 0 :place (aref *pm-regs* 0) :fields ((writable 0 7) (kept 7 1 :ro))
  :write ((when (logbitp 6 v)
            ;; the run stops here: no vertical blank comes
            (saves-flush)
            (say 0 "nds: the ARM7 turned the power off (power chip register 0, bit 6): the run ends")
            (setq *board-stop* 2))))
(defdevreg nds-power-chip power1 1 :place (aref *pm-regs* 1) :access :ro)
(defdevreg nds-power-chip power2 2 :place (aref *pm-regs* 2) :fields ((writable 0) (kept 1 7 :ro)))
(defdevreg nds-power-chip power3 3 :place (aref *pm-regs* 3) :fields ((writable 0 2) (kept 2 6 :ro)))
(defdevreg nds-power-chip power4 4 :place (aref *pm-regs* 4) :fields ((writable 0 4) (kept 4 4 :ro)))
(defdevreg nds-power-chip power-rest (5 :count 3) :place (aref *pm-regs* (+ 5 i)) :access :ro)
(define-device-access nds-power-chip :read power-read :write power-write)

;; the power chip: the index byte, bit 7 a read, then the register's byte; the set's step is the SPI bus's *SPI-POS*
(defcommands pm-command
  :width 8 :word *pm-index* :step *spi-pos* :item v :answers u8
  :doc "the power chip's index byte")
(definsn pm-command pm-read "1---- reg:3"
  (:then ((power-read reg)) (:times t 0))
  0)
(definsn pm-command pm-set "0---- reg:3"
  (:then ((power-write reg v) *spi-data*) (:times t 0))
  0)
(define-commands pm-command :take pm-take)

(defun fw-put (at v)
  "a byte of a page write at guest AT"
  (declare (type u32 at) (type u8 v))
  (mem-write 8 at v)
  (cond ((>= (- at +flash-store+) +fw-kept-at+) (setq *fw-dirty* 1))
        ((once 58)
         (say 0 "nds: the firmware's flash is written below 3FA00h (at " (hex (- at +flash-store+) 5)
              "): that lasts for this run only")))
  nil)

;; the firmware's flash
(defmacro fw-address-byte ()
  '(progn (setq *fw-addr* (logior (ash (logand *fw-addr* #xFFFF) 8) v)) 0))
(defmacro fw-data-at () '(+ +flash-store+ (logand *fw-addr* (- +flash-size+ 1))))
(defmacro fw-not-described ()
  '(progn (when (once 5)
            (say 0 "nds: the firmware's flash takes command " (hex *fw-cmd* 2) ", not described: it answers FFh"))
    #xFF))

(defcommands fw-command
  :width 8 :word *fw-cmd* :step *spi-pos* :item v :answers u8
  :begin ((setq *fw-addr* 0))
  ;; the command's own byte answers 0
  :unknown ((if (= *spi-pos* 1) 0 (fw-not-described)))
  :doc "the firmware flash's commands")
;; after these two, another byte of the same select is not described
(definsn fw-command fw-write-disable "00000100"
  (:then (:times t (fw-not-described)))
  (setq *fw-status* (logand *fw-status* #xFD)) 0)
(definsn fw-command fw-write-enable "00000110"
  (:then (:times t (fw-not-described)))
  (setq *fw-status* (logior *fw-status* 2)) 0)
(definsn fw-command fw-read "00000011"
  (:then (:times 3 (fw-address-byte))
         (:times t (let ((b (mem-read 8 (fw-data-at)))) (setq *fw-addr* (+ *fw-addr* 1)) b)))
  0)
(definsn fw-command fw-page-write "00001010" (:doc "taken with writes enabled, which its end ends")
  (:then (:times 3 (fw-address-byte))
         (:times t (progn (when (logbitp 1 *fw-status*) (fw-put (fw-data-at) v)) (setq *fw-addr* (+ *fw-addr* 1)) v))
         (:end (setq *fw-status* (logand *fw-status* #xFD))))
  0)
(definsn fw-command fw-status-read "00000101"
  (:then (:times t *fw-status*))
  0)
(definsn fw-command fw-id "10011111"
  (:then #x20 #x40 #x12 (:times t 0))
  0)
(define-commands fw-command :take fw-take :release fw-end)

(defun settings-whole (s)
  "the copy of the user settings at S has the CRC its 72h says"
  (declare (type u32 s))
  (= (crc16 #xFFFF s #x70) (mem-read 16 (+ s #x72) :le)))

(defun calibrated (px k)
  "lle: the sample of pixel PX on axis K (0 X, 1 Y) that the calibration in the user's firmware maps back to it: its
   user settings (the flash's 20h, x 8; of two copies with a right CRC the newer by the count at 70h) hold two points
   at 58h, each a sample and a pixel counted from 1 (GBATEK \"DS Firmware User Settings\" *(unverified)*); with no
   whole copy, or no two points in it, PX x 16, said once"
  (declare (type u32 px k))
  (let* ((s0 (+ +flash-store+ (logand (* 8 (mem-read 16 (+ +flash-store+ #x20) :le)) (- +flash-size+ #x200))))
         (s1 (+ s0 #x100)) (ok0 (settings-whole s0)) (ok1 (settings-whole s1))
         (s (if (and ok1 (or (not ok0) (= (logand (+ (mem-read 8 (+ s0 #x70)) 1) #x7F) (mem-read 8 (+ s1 #x70))))) s1 s0))
         (adc1 (mem-read 16 (+ s #x58 (* 2 k)) :le)) (adc2 (mem-read 16 (+ s #x5E (* 2 k)) :le))
         (px1 (mem-read 8 (+ s #x5C k))) (px2 (mem-read 8 (+ s #x62 k))))
    (declare (type u32 s0 s1 s) (type s32 adc1 adc2 px1 px2))
    (if (or (not (or ok0 ok1)) (<= px2 px1) (<= adc2 adc1))
        (progn
          (when (once 57)
            (say 0 "nds: the firmware's user settings hold no touch calibration (no copy with a right CRC, or no two"
                 " points): a pixel's sample is 16 times its number"))
          (ash px 4))
        ;; the middle of the pixel
        (let ((v (+ adc1 (floor (* (+ (* 2 (- (+ px 1) px1)) 1) (- adc2 adc1)) (* 2 (- px2 px1))))))
          (declare (type s32 v))
          (max 0 (min v #xFFF))))))

(defmacro pen-sample (px k) `(build-case (:services (ash ,px 4)) (t (calibrated ,px ,k))))

;; the touch screen controller's channels, by the control byte's bits 4-6 (an offset each two bytes)
(defdevice nds-touch :size #x10 :width 16 :rest #xFFF)
(defdevreg nds-touch y    #x2 :access :ro :read (if (= *touching* 1) (pen-sample *touch-y* 1) #xFFF))
(defdevreg nds-touch x    #xA :access :ro :read (if (= *touching* 1) (pen-sample *touch-x* 0) 0))
(defdevreg nds-touch mic  #xC :access :ro :read #x800)
(define-device-access nds-touch :read touch-read)

;; the touch screen's control byte: bit 7 starts a conversion, at any byte; bits 4-6 the channel, 3 eight bits
(defcommands tsc-control
  :width 8
  :unknown ((setq *tsc-pos* (+ *tsc-pos* 1)))
  :doc "the touch screen's control byte")
(definsn tsc-control tsc-convert "1 channel:3 eight:1 ---"
  (setq *tsc-control* insn *tsc-pos* 1)
  (setq *tsc-result* (touch-read (ash channel 1)))
  (when (= eight 1) (setq *tsc-result* (logand *tsc-result* #xFF0))))
(define-commands tsc-control :run tsc-command)

(defun tsc-write (v)
  "a byte to the touch screen's controller"
  (declare (type u8 v))
  (setq *spi-data* (case *tsc-pos* (1 (logand (ash *tsc-result* -5) #x7F)) (2 (logand (ash *tsc-result* 3) #xFF)) (t 0)))
  (tsc-command v)
  nil)

(defun spi-release ()
  "the chip select goes up: the command ends, and what it does then is done"
  (fw-end)
  (setq *spi-hold* 0 *spi-pos* 0)
  nil)

(defun spicnt-read ()
  (logior (logand *spicnt* (lognot #x80)) (if (< *arm7-cycles* *spi-busy-until*) #x80 0)))

(defun spicnt-write (v)
  (declare (type u16 v))
  (when (and (logbitp 15 *spicnt*) (not (logbitp 15 v))) (spi-release))
  (setq *spicnt* (logand v #xCF03))
  nil)

(defun spidata-read () (if (and (logbitp 15 *spicnt*) (>= *arm7-cycles* *spi-busy-until*)) *spi-data* 0))

(defun spidata-write (v)
  "a byte to the device SPICNT names"
  (declare (type u8 v))
  (when (and (logbitp 15 *spicnt*) (>= *arm7-cycles* *spi-busy-until*))
    (let ((dev (ldb (byte 2 8) *spicnt*)))
      (unless (= *spi-hold* 1) (setq *spi-hold* 1 *spi-pos* 0))
      (case dev
        (0 (setq *spi-data* (pm-take v)))
        (1 (setq *spi-data* (fw-take v)))
        (t (if (= dev 2) (tsc-write v) (setq *spi-data* 0))
           (setq *spi-pos* (+ *spi-pos* 1))))
      (unless (logbitp 11 *spicnt*) (spi-release))
      (setq *spi-busy-until* (+ *arm7-cycles* (* 8 (ash 8 (logand *spicnt* 3)))))
      (when (logbitp 14 *spicnt*) (board-irq-raise-cpu 1 +irq-spi+))))
  nil)
