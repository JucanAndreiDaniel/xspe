;;;; legacy.lisp - the PC's legacy devices on LPC: the 8259 pair and ELCR, the 8254 and port 61h, the RTC, port 80h, port 92h, APM, the UART, debugcon, fw_cfg's ports, CF9h.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each is a glue of the attach interface (attach.lisp) over a model of
;;;; src/dev, at the ports of QEMU's q35 ([QEMU-Q35] runs: info mtree -f's
;;;; I/O address space) and of the PC ([ICH9] 9.3, "I/O Map" *unverified*):
;;;;
;;;;   20h-21h, A0h-A1h  the master and slave 8259 (src/dev/irq/i8259); the
;;;;                     slave on the master's IR2
;;;;   4D0h-4D1h         ELCR: the inputs level triggered, a bit each
;;;;                     (IRQ 0, 1, 2, 8, 13 always edge)
;;;;   40h-43h           the 8254 (src/dev/timer/i8254): counter 0 on IRQ0,
;;;;                     counter 2's GATE and OUT on port 61h
;;;;   61h               NMI status and control: bit 0 counter 2's GATE, 1
;;;;                     the speaker's data, 4 the refresh toggle (it
;;;;                     changes each 15 us *unverified*), 5 counter 2's OUT
;;;;   70h-73h           the RTC (src/dev/timer/rtc): index (bit 7 masks NMI) and
;;;;                     data, the upper bank at 72h-73h; IRQ8
;;;;   80h               POST codes: kept, said at the end
;;;;   92h               bit 1 the A20 gate, bit 0 a write of 1 resets the CPU
;;;;   B2h-B3h           APM control (raises an SMI) and status
;;;;   3F8h-3FFh         COM1, a 16550 (src/dev/io/uart) on IRQ4, to the console
;;;;   402h              QEMU's debug console: each byte written to the
;;;;                     console; reads E9h ([QEMU-Q35]: isa-debugcon's
;;;;                     readback *unverified*)
;;;;   510h-511h, 514h-51Bh  fw_cfg (src/dev/misc/fwcfg, fwcfg.lisp)
;;;;   CF8h-CFFh         the PCI host's address and data (board.lisp), and
;;;;                     ICH9's Reset Control at CF9h: bit 2 written 1 resets
;;;;                     the machine
;;;;   0h-1Fh, 81h-8Fh, C0h-DFh  the 8237 DMA controllers: no transfer is
;;;;                     described; their registers read 0 and a write that
;;;;                     unmasks a channel is said once

(in-package :sys.q35)

(declaim (type i8259 *pic-m* *pic-s*) (type i8254 *pit*) (type rtc *rtc*) (type uart *uart*)
         (type u32 *smi-pending* *rtc-index* *rtc-index2* *portb* *post* *apm-c* *apm-s* *debugcon* *reset-req*))
(defparameter *pic-m* (make-i8259))
(defparameter *pic-s* (make-i8259 :slave-p 1))
(defparameter *pit* (make-i8254))
(defparameter *rtc* (make-rtc))
(defparameter *uart* (make-uart))
(defparameter *smi-pending* 0)        ; 1: an SMI waits for the next instruction boundary
(defparameter *rtc-index* 0)
(defparameter *rtc-index2* 0)
(defparameter *portb* 0)
(defparameter *post* 0)
(defparameter *apm-c* 0)
(defparameter *apm-s* 0)
(defparameter *debugcon* 0)          ; bytes written
(defparameter *reset-req* 0)         ; 1: the program asked for a reset (CF9h, port 92h): the CPU loop resets

(defun pit-now () (floor (* *ticks* +i8254-hz+) +cpu-hz+))
(defun rtc-now () (floor (* *ticks* +rtc-hz+) +cpu-hz+))

;;; ---- the 8259 pair --------------------------------------------------------------------------------

(define-q35-ports pic (#x20 #x21) (#xA0 #xA1))

(defun pic-port-read (port size)
  (declare (type u32 port size) (ignorable size))
  (let ((v (i8259-read (if (< port #x80) *pic-m* *pic-s*) (logand port 1))))
    (declare (type u32 v))
    (pic-update)
    v))

(defun pic-port-write (port size v)
  (declare (type u32 port size v) (ignorable size))
  (i8259-write (if (< port #x80) *pic-m* *pic-s*) (logand port 1) (logand v #xFF))
  (pic-update)
  nil)

(define-q35-ports elcr (#x4D0 #x4D1))

;; 4D0h and 4D1h: which lines of each 8259 are level triggered (IRQ0-2, 8 and 13 are always edge)
(defdevice elcr :size 2 :width 8)
(defdevreg elcr master 0 :place (i8259-level-mask *pic-m*) :keep #xF8)
(defdevreg elcr slave  1 :place (i8259-level-mask *pic-s*) :keep #xDE)
(define-device-access elcr :read elcr-read :write elcr-write)

(defun elcr-port-read (port size)
  (declare (type u32 port size))
  (ldb (byte (* 8 size) (* 8 (- port #x4D0))) (logior (elcr-read 0) (ash (elcr-read 1) 8))))

(defun elcr-port-write (port size v)
  (declare (type u32 port size v))
  (dotimes (k size)
    (let ((b (ldb (byte 8 (* 8 k)) v)) (p (+ port k)))
      (declare (type u32 b p))
      (when (or (= p #x4D0) (= p #x4D1)) (elcr-write (- p #x4D0) b))))
  nil)

;;; ---- the 8254 and port 61h ----------------------------------------------------------------------------

(define-q35-ports pit (#x40 #x43))

(defun pit-port-read (port size)
  (declare (type u32 port size) (ignorable size))
  (i8254-read *pit* (- port #x40) (pit-now)))

(defun pit-port-write (port size v)
  (declare (type u32 port size v) (ignorable size))
  (i8254-write *pit* (- port #x40) (logand v #xFF) (pit-now))
  nil)

(define-q35-ports portb (#x61 #x61))

;; 61h: bits 0 counter 2's GATE and 1 the speaker's data, kept with 2 and 3; 4 the refresh toggle, 5 counter 2's OUT
(defun portb-status ()
  (let ((refresh (logand (floor *ticks* (floor +cpu-hz+ 66666)) 1)))
    (declare (type u32 refresh))
    (logior (logand *portb* 3) (ash refresh 4) (ash (i8254-out *pit* 2 (pit-now)) 5))))

(defdevice portb-regs :size 1 :width 8)
(defdevreg portb-regs nmi-sc 0 :place *portb* :keep #x0F :read (portb-status) :moves t
  :write ((i8254-set-gate *pit* 2 (logand v 1) (pit-now))))
(define-device-access portb-regs :read portb-regs-read :write portb-regs-write)

(defun portb-port-read (port size) (declare (type u32 port size) (ignorable port size)) (portb-regs-read 0))
(defun portb-port-write (port size v)
  (declare (type u32 port size v) (ignorable port size))
  (portb-regs-write 0 (logand v #xFF))
  nil)

;;; ---- the RTC ---------------------------------------------------------------------------------------

(define-q35-ports rtc (#x70 #x73))

;; 70h and 72h the index of each bank, 71h and 73h its data
(defdevice rtc-ports :size 4 :width 8 :rest #xFF)
(defdevreg rtc-ports index 0 :access :wo :place *rtc-index* :keep #x7F)
(defdevreg rtc-ports data 1 :keep 0 :read-acts t :read (rtc-read *rtc* *rtc-index*)
  :write ((rtc-write *rtc* *rtc-index* v)))
(defdevreg rtc-ports index-2 2 :access :wo :place *rtc-index2* :keep #x7F)
(defdevreg rtc-ports data-2 3 :keep 0 :read-acts t :read (rtc-read *rtc* (logior #x80 *rtc-index2*))
  :write ((rtc-write *rtc* (logior #x80 *rtc-index2*) v)))
(define-device-access rtc-ports :read rtc-ports-read :write rtc-ports-write)

(defun rtc-port-read (port size)
  (declare (type u32 port size) (ignorable size))
  (rtc-advance *rtc* (rtc-now))
  (let ((v (rtc-ports-read port)))
    (declare (type u32 v))
    (isa-line 8 (rtc-line *rtc*))
    v))

(defun rtc-port-write (port size v)
  (declare (type u32 port size v) (ignorable size))
  (rtc-ports-write port (logand v #xFF))
  (isa-line 8 (rtc-line *rtc*))
  nil)

(defun cmos-fill ()
  "the CMOS bytes QEMU's PC fills for the firmware ([QEMU-Q35] runs *unverified*): 10h no floppy, 14h the
   equipment, 15h-16h base memory 640 KiB, 17h-18h and 30h-31h the KiB above 1 MiB (to 63 MiB), 34h-35h the 64 KiB
   above 16 MiB, 5Bh-5Dh the 64 KiB above 4 GiB, 5Fh the CPUs - 1, 32h the century; the boot order bytes
   (3Dh, 38h) for a hard disk then a CD"
  (let* ((kb (- (floor *ram-top* 1024) 1024)) (k1 (min kb #xFBC0))
         (m16 (if (> *ram-top* #x1000000) (floor (- *ram-top* #x1000000) #x10000) 0)))
    (declare (type u32 kb k1 m16))
    (rtc-set-cmos *rtc* #x10 0)
    (rtc-set-cmos *rtc* #x14 #x06)
    (rtc-set-cmos *rtc* #x15 #x80) (rtc-set-cmos *rtc* #x16 #x02)
    (rtc-set-cmos *rtc* #x17 (logand k1 #xFF)) (rtc-set-cmos *rtc* #x18 (ash k1 -8))
    (rtc-set-cmos *rtc* #x30 (logand k1 #xFF)) (rtc-set-cmos *rtc* #x31 (ash k1 -8))
    (rtc-set-cmos *rtc* #x34 (logand m16 #xFF)) (rtc-set-cmos *rtc* #x35 (ash m16 -8))
    (let ((h (ash (- *ram-high* #x100000000) -16)))
      (declare (type u64 h))
      (rtc-set-cmos *rtc* #x5B (ldb (byte 8 0) h)) (rtc-set-cmos *rtc* #x5C (ldb (byte 8 8) h))
      (rtc-set-cmos *rtc* #x5D (ldb (byte 8 16) h)))
    (rtc-set-cmos *rtc* #x5F 0)
    (rtc-set-cmos *rtc* #x32 #x20)
    (rtc-set-cmos *rtc* #x3D #x32) (rtc-set-cmos *rtc* #x38 #x00))
  nil)

;;; ---- port 80h, 92h, APM, F0h ------------------------------------------------------------------------

(define-q35-ports post (#x80 #x80))
(defdevice post-regs :size 1 :width 8)
(defdevreg post-regs code 0 :place *post*)
(define-device-access post-regs :read post-regs-read :write post-regs-write)

(defun post-port-read (port size) (declare (type u32 port size) (ignorable port size)) (post-regs-read 0))
(defun post-port-write (port size v)
  (declare (type u32 port size v) (ignorable port size))
  (post-regs-write 0 (logand v #xFF))
  nil)

;; 92h: bit 1 is the A20 gate as the map has it; bit 0 written 1 asks for a reset
(defun a20-gate (on)
  (let ((m (if (= on 1) #xFFFFFFFF #xFFEFFFFF)))
    (declare (type u32 m))
    (unless (= m *a20-mask*) (setq *a20-mask* m) (map-changed)))
  nil)

(defdevice port92-regs :size 1 :width 8)
(defdevreg port92-regs control-a 0 :keep 0 :read (if (= *a20-mask* #xFFFFFFFF) 2 0)
  :write ((a20-gate (logand (ash v -1) 1))
          (when (logbitp 0 v) (setq *reset-req* 1))))
(define-device-access port92-regs :read port92-regs-read :write port92-regs-write)

(define-q35-ports port92 (#x92 #x92))
(defun port92-port-read (port size) (declare (type u32 port size) (ignorable port size)) (port92-regs-read 0))
(defun port92-port-write (port size v)
  (declare (type u32 port size v) (ignorable port size))
  (port92-regs-write 0 (logand v #xFF))
  nil)

;; B2h: APM_CNT, an SMI when SMI_EN has GBL_SMI_EN (bit 0) and APMC_EN (bit 5), APM_STS (bit 5 of SMI_STS) set
;; ([ICH9] 13.8.3.11 *unverified*); B3h: APM_STS, kept
(defun apm-command ()
  (when (= (logand (acpipm-smien *pm*) #x21) #x21)
    (setf (acpipm-smists *pm*) (logior (acpipm-smists *pm*) #x20))
    (setq *smi-pending* 1))
  nil)

(defdevice apm-ports :size 2 :width 8)
(defdevreg apm-ports apm-cnt 0 :place *apm-c* :write ((apm-command)))
(defdevreg apm-ports apm-sts 1 :place *apm-s*)
(define-device-access apm-ports :read apm-ports-read :write apm-ports-write)

(define-q35-ports apm (#xB2 #xB3))
(defun apm-port-read (port size) (declare (type u32 port size) (ignorable size)) (apm-ports-read port))
(defun apm-port-write (port size v)
  (declare (type u32 port size v) (ignorable size))
  (apm-ports-write port (logand v #xFF))
  nil)

(define-q35-ports fpuerr (#xF0 #xF0))
(defun fpuerr-port-read (port size) (declare (type u32 port size) (ignorable port size)) #xFF)
(defun fpuerr-port-write (port size v) (declare (type u32 port size v) (ignorable port size v)) nil)

;;; ---- the 8237s: isa.lisp ------------------------------------------------------------------------

(define-q35-ports com1 (#x3F8 #x3FF))
(defun com1-port-read (port size)
  (declare (type u32 port size) (ignorable size))
  (prog1 (uart-read *uart* (- port #x3F8)) (isa-line 4 (uart-line *uart*))))
(defun com1-port-write (port size v)
  (declare (type u32 port size v) (ignorable size))
  (uart-write *uart* (- port #x3F8) (logand v #xFF))
  (let ((c (uart-take-sent *uart*)))
    (declare (type u32 c))
    (when (/= c 0) (host-write-char (- c 256))))
  (isa-line 4 (uart-line *uart*))
  nil)

(define-q35-ports debugcon (#x402 #x402))
(defun debugcon-port-read (port size) (declare (type u32 port size) (ignorable port size)) #xE9)
(defun debugcon-port-write (port size v)
  (declare (type u32 port size v) (ignorable port size))
  (setq *debugcon* (+ *debugcon* 1))
  (host-write-char (logand v #xFF))
  nil)

(defun legacy-reset ()
  (i8259-reset *pic-m*) (i8259-reset *pic-s*)
  (i8254-reset *pit*)
  (rtc-reset *rtc*) (rtc-set-epoch *rtc* 1767225600)   ; 2026-01-01 00:00 UTC: a fixed start, the run the same each time
  (cmos-fill)
  (uart-reset *uart*)
  (setq *smi-pending* 0 *rtc-index* 0 *rtc-index2* 0 *portb* 0 *post* 0 *apm-c* 0 *apm-s* 0 *reset-req* 0)
  nil)
