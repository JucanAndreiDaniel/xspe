;;;; cia.lisp - MOS 6526 CIA1 ($DC00, IRQ) and CIA2 ($DD00, NMI and VIC-II bank select).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Each 6526 provides two 8-bit I/O ports (PRA/PRB + DDRA/DDRB), two
;;;; 16-bit count-down timers (Timer A and Timer B, supporting continuous,
;;;; one-shot, and Timer B counting Timer A underflows), and an Interrupt
;;;; Control Register (ICR: read returns and clears pending flags; write
;;;; sets or clears mask bits according to bit 7).
;;;;
;;;; CIA1 drives CPU IRQ and reads joystick port 2 on PRA / port 1 on PRB.
;;;; CIA2 drives CPU NMI (rising edge on active flag) and selects the
;;;; VIC-II's 16 KiB memory bank via PRA bits 1..0 (inverted).

(in-package :sys.c64)

(defstruct (cia (:conc-name cia-))
  (pra #xFF :type u8) (prb #xFF :type u8)
  (ddra 0 :type u8) (ddrb 0 :type u8)
  (ta #xFFFF :type u16) (ta-latch #xFFFF :type u16)
  (tb #xFFFF :type u16) (tb-latch #xFFFF :type u16)
  (tod0 0 :type u8) (tod1 0 :type u8) (tod2 0 :type u8) (tod3 0 :type u8)
  (sdr 0 :type u8)
  (icr-data 0 :type u8) (icr-mask 0 :type u8)
  (cra 0 :type u8) (crb 0 :type u8)
  (irq-out 0 :type u8))

(declaim (type cia *cia1* *cia2*) (type u8 *joy1* *joy2*))
(defvar *cia1* (make-cia))
(defvar *cia2* (make-cia))
(defparameter *joy1* #xFF)              ; active-low joystick port 1 (bits 0..4: U D L R Fire)
(defparameter *joy2* #xFF)              ; active-low joystick port 2

(declaim (notinline c64-update-irq))
(defun c64-update-irq () nil)

(defun c64-joy-set (port bits)
  "map abstract HID pad bits (0=Up 1=Down 2=Left 3=Right 4=Fire) to active-low C64 joystick port"
  (declare (type u8 port) (type u16 bits))
  (let ((v (logxor #xFF (logand bits #x1F))))
    (declare (type u8 v))
    (if (= port 0) (setq *joy2* v) (setq *joy1* v)))
  nil)

(defun cia-reset-one (c)
  (declare (type cia c))
  (cia1-registers-reset c)
  (setf (cia-ta c) #xFFFF (cia-tb c) #xFFFF
        (cia-icr-data c) 0 (cia-icr-mask c) 0 (cia-irq-out c) 0)
  nil)

(defun cia-power-on ()
  (cia-reset-one *cia1*)
  (cia-reset-one *cia2*)
  ;; CIA2 PRA bits 1..0 = 11b -> VIC bank 0 ($0000-$3FFF)
  (setf (cia-ddra *cia2*) #x3F (cia-pra *cia2*) #x03)
  (setq *joy1* #xFF *joy2* #xFF)
  nil)

(defun cia-vic-bank ()
  "VIC-II 16 KiB bank base address selected by CIA2 PRA bits 1..0 (inverted)"
  (let* ((c *cia2*)
         (eff (logior (logand (cia-pra c) (cia-ddra c))
                      (logand #xFF (wrap 8 (lognot (cia-ddra c)))))))
    (declare (type u8 eff))
    (* (logxor (logand eff 3) 3) #x4000)))

(defun cia-update-line (c is-nmi)
  (declare (type cia c) (type u8 is-nmi))
  (let ((active (if (/= (logand (cia-icr-data c) (cia-icr-mask c) #x1F) 0) 1 0))
        (prev (cia-irq-out c)))
    (declare (type u8 active prev))
    (setf (cia-irq-out c) active)
    (if (= is-nmi 1)
        (when (and (= active 1) (= prev 0))
          (setf (m6502-nmi *cpu*) 1))
        (c64-update-irq)))
  nil)

(defun cia-tick-one (c is-nmi)
  "advance one CPU clock cycle for CIA C"
  (declare (type cia c) (type u8 is-nmi))
  (let ((ta-under 0))
    (declare (type u8 ta-under))
    ;; Timer A: ticks on PHI2 when CRA bit 0 = 1 and bit 5 = 0
    (when (and (= (logand (cia-cra c) #x21) 1))
      (if (= (cia-ta c) 0)
          (progn
            (setq ta-under 1)
            (setf (cia-ta c) (cia-ta-latch c)
                  (cia-icr-data c) (logior (cia-icr-data c) 1))
            (when (logbitp 3 (cia-cra c))
              (setf (cia-cra c) (logandc2 (cia-cra c) 1)))
            (cia-update-line c is-nmi))
          (setf (cia-ta c) (- (cia-ta c) 1))))
    ;; Timer B: ticks on PHI2 (bits 6..5 = 00) or Timer A underflow (bits 6..5 = 10)
    (let ((crb (cia-crb c)))
      (declare (type u8 crb))
      (when (logbitp 0 crb)
        (let ((mode (logand (ash crb -5) 3)))
          (declare (type u8 mode))
          (when (or (= mode 0) (and (= mode 2) (= ta-under 1)))
            (if (= (cia-tb c) 0)
                (progn
                  (setf (cia-tb c) (cia-tb-latch c)
                        (cia-icr-data c) (logior (cia-icr-data c) 2))
                  (when (logbitp 3 crb)
                    (setf (cia-crb c) (logandc2 crb 1)))
                  (cia-update-line c is-nmi))
                (setf (cia-tb c) (- (cia-tb c) 1))))))))
  nil)

(defun cia-tick ()
  (cia-tick-one *cia1* 0)
  (cia-tick-one *cia2* 1)
  nil)

;;; ---- the registers ------------------------------------------------------------------------------

(defun cia-port (pr ddr in)
  "a port's pins: the bits that DDR drives from PR, the others from IN"
  (declare (type u8 pr ddr in))
  (logior (logand pr ddr) (logand in (wrap 8 (lognot ddr)))))

(defun cia-icr-take (c is-nmi)
  "the ICR as a read gives it, which clears its flags"
  (declare (type cia c) (type u8 is-nmi))
  (let ((v (logior (logand (cia-icr-data c) #x1F)
                   (if (= (cia-irq-out c) 1) #x80 0))))
    (declare (type u8 v))
    (setf (cia-icr-data c) 0)
    (cia-update-line c is-nmi)
    v))

(defun cia-icr-put (c v is-nmi)
  "bit 7 of V says whether its other bits are set in the mask or cleared from it"
  (declare (type cia c) (type u8 v is-nmi))
  (if (logbitp 7 v)
      (setf (cia-icr-mask c) (logior (cia-icr-mask c) (logand v #x1F)))
      (setf (cia-icr-mask c) (logandc2 (cia-icr-mask c) (logand v #x1F))))
  (cia-update-line c is-nmi)
  nil)

;; CIA1: the joysticks on its ports, its line the CPU's IRQ
(defdevice cia1 :size #x10 :width 8 :state (cia c :declared t))
(defdevreg cia1 pra 0 :reset #xFF :read (cia-port (cia-pra c) (cia-ddra c) *joy2*))
(defdevreg cia1 prb 1 :reset #xFF :read (cia-port (cia-prb c) (cia-ddrb c) *joy1*))
(defdevreg cia1 ddra 2 :reset 0)
(defdevreg cia1 ddrb 3 :reset 0)
(defdevreg cia1 ta-low        4 :access :ro :read (logand (cia-ta c) #xFF))
(defdevreg cia1 ta-latch-low  4 :access :wo :reset #xFF :place (ldb (byte 8 0) (cia-ta-latch c)))
(defdevreg cia1 ta-high       5 :access :ro :read (ash (cia-ta c) -8))
(defdevreg cia1 ta-latch-high 5 :access :wo :reset #xFF :place (ldb (byte 8 8) (cia-ta-latch c))
  :write ((unless (logbitp 0 (cia-cra c)) (setf (cia-ta c) (cia-ta-latch c)))))
(defdevreg cia1 tb-low        6 :access :ro :read (logand (cia-tb c) #xFF))
(defdevreg cia1 tb-latch-low  6 :access :wo :reset #xFF :place (ldb (byte 8 0) (cia-tb-latch c)))
(defdevreg cia1 tb-high       7 :access :ro :read (ash (cia-tb c) -8))
(defdevreg cia1 tb-latch-high 7 :access :wo :reset #xFF :place (ldb (byte 8 8) (cia-tb-latch c))
  :write ((unless (logbitp 0 (cia-crb c)) (setf (cia-tb c) (cia-tb-latch c)))))
(defdevreg cia1 tod0 8 :reset 0)
(defdevreg cia1 tod1 9 :reset 0)
(defdevreg cia1 tod2 10 :reset 0)
(defdevreg cia1 tod3 11 :reset 0)
(defdevreg cia1 sdr 12 :reset 0)
(defdevreg cia1 icr 13 :keep 0 :read (cia-icr-take c 0) :read-acts t :write ((cia-icr-put c v 0)))
;; bit 4 loads the timer from its latch and is not kept
(defdevreg cia1 cra 14 :reset 0 :keep #xEF :read (logand (cia-cra c) #xEF)
  :write ((when (logbitp 4 v) (setf (cia-ta c) (cia-ta-latch c)))))
(defdevreg cia1 crb 15 :reset 0 :keep #xEF :read (logand (cia-crb c) #xEF)
  :write ((when (logbitp 4 v) (setf (cia-tb c) (cia-tb-latch c)))))
(define-device-access cia1 :read cia1-read :write cia1-write)

;; CIA2: nothing on its ports' inputs, its line the CPU's NMI
(defdevice cia2 :size #x10 :width 8 :include cia1 :state (cia c :declared t))
(defdevreg cia2 pra 0 :replaces t :reset #xFF :read (cia-port (cia-pra c) (cia-ddra c) #xFF))
(defdevreg cia2 prb 1 :replaces t :reset #xFF :read (cia-port (cia-prb c) (cia-ddrb c) #xFF))
(defdevreg cia2 icr 13 :replaces t :keep 0 :read (cia-icr-take c 1) :read-acts t :write ((cia-icr-put c v 1)))
(define-device-access cia2 :read cia2-read :write cia2-write)

(defun cia-read (c reg is-cia2)
  (declare (type cia c) (type u8 reg is-cia2))
  (if (= is-cia2 0) (cia1-read c reg) (cia2-read c reg)))

(defun cia-write (c reg v is-cia2)
  (declare (type cia c) (type u8 reg v is-cia2))
  (if (= is-cia2 0) (cia1-write c reg v) (cia2-write c reg v))
  nil)
