;;;; m6522.lisp - MOS 6522 Versatile Interface Adapter (VIA).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Multi-instance VIA chip used by BBC Micro (System VIA + User VIA),
;;;; Commodore VIC-20, Apple Macintosh, Acorn Electron/Atom, Vectrex, and
;;;; 6502 arcade boards.
;;;;
;;;; Registers (0h..Fh):
;;;;   0  ORB/IRB   Port B output/input (clears CB1/CB2 IFR flags)
;;;;   1  ORA/IRA   Port A output/input (clears CA1/CA2 IFR flags)
;;;;   2  DDRB      Port B data direction (1=output, 0=input)
;;;;   3  DDRA      Port A data direction (1=output, 0=input)
;;;;   4  T1C-L     Timer 1 counter low (read clears T1 IFR; write sets T1L-L)
;;;;   5  T1C-H     Timer 1 counter high (write loads T1C from T1L, starts T1, clears T1 IFR)
;;;;   6  T1L-L     Timer 1 latch low
;;;;   7  T1L-H     Timer 1 latch high (write clears T1 IFR)
;;;;   8  T2C-L     Timer 2 counter low (read clears T2 IFR; write sets T2L-L)
;;;;   9  T2C-H     Timer 2 counter high (write loads T2C, starts T2, clears T2 IFR)
;;;;   A  SR        Shift register (read/write clears SR IFR)
;;;;   B  ACR       Auxiliary control (bit 6 = T1 free-run, bit 5 = T2 pulse count)
;;;;   C  PCR       Peripheral control (CA1/CA2/CB1/CB2 edge selection)
;;;;   D  IFR       Interrupt flag register (bit 7 = summary IRQ; write 1 clears bits)
;;;;   E  IER       Interrupt enable register (bit 7 = 1 sets bits, 0 clears bits)
;;;;   F  ORA-NH    Port A output/input without CA1/CA2 handshake

(in-package :dev.io.m6522)

(defstruct (via (:conc-name via-))
  (ora 0 :type u8) (orb 0 :type u8)
  (ira #xFF :type u8) (irb #xFF :type u8)
  (ddra 0 :type u8) (ddrb 0 :type u8)
  (t1c #xFFFF :type u16) (t1l #xFFFF :type u16)
  (t2c #xFFFF :type u16) (t2l-lo #xFF :type u8)
  (t1-active 0 :type u8) (t2-active 0 :type u8)
  (sr 0 :type u8) (acr 0 :type u8) (pcr 0 :type u8)
  (ifr 0 :type u8) (ier 0 :type u8)
  (ca1 0 :type u8) (cb1 0 :type u8)
  (irq 0 :type u8))

(defun via-update-irq (v)
  "recompute VIA IRQ line from (IFR & IER & 7Fh)"
  (declare (type via v))
  (let ((act (if (/= (logand (via-ifr v) (via-ier v) #x7F) 0) 1 0)))
    (declare (type u8 act))
    (setf (via-irq v) act)
    act))

(defun via-reset (v)
  "reset MOS 6522 VIA instance V to power-on state"
  (declare (type via v))
  (setf (via-ora v) 0 (via-orb v) 0
        (via-ira v) #xFF (via-irb v) #xFF
        (via-ddra v) 0 (via-ddrb v) 0
        (via-t1c v) #xFFFF (via-t1l v) #xFFFF
        (via-t2c v) #xFFFF (via-t2l-lo v) #xFF
        (via-t1-active v) 0 (via-t2-active v) 0
        (via-sr v) 0 (via-acr v) 0 (via-pcr v) 0
        (via-ifr v) 0 (via-ier v) 0
        (via-ca1 v) 0 (via-cb1 v) 0
        (via-irq v) 0)
  nil)

(defun via-set-in-a (v val)
  (declare (type via v) (type u8 val))
  (setf (via-ira v) val)
  nil)

(defun via-set-in-b (v val)
  (declare (type via v) (type u8 val))
  (setf (via-irb v) val)
  nil)

(defun via-out-a (v)
  "effective Port A pin levels (output bits from ORA, input bits pulled high via IRA)"
  (declare (type via v))
  (logior (logand (via-ora v) (via-ddra v))
          (logand (via-ira v) (logxor #xFF (via-ddra v)))))

(defun via-out-b (v)
  "effective Port B pin levels"
  (declare (type via v))
  (logior (logand (via-orb v) (via-ddrb v))
          (logand (via-irb v) (logxor #xFF (via-ddrb v)))))

(defun via-irq-p (v)
  (declare (type via v))
  (via-irq v))

(defun via-ca1-edge (v level)
  "drive external CA1 pin to LEVEL (0/1); latches IFR bit 1 on matching PCR bit 0 edge"
  (declare (type via v) (type u8 level))
  (let ((lvl (if (/= level 0) 1 0))
        (prev (via-ca1 v))
        (rising (if (logbitp 0 (via-pcr v)) 1 0)))
    (declare (type u8 lvl prev rising))
    (setf (via-ca1 v) lvl)
    (when (and (/= lvl prev) (= lvl rising))
      (setf (via-ifr v) (logior (via-ifr v) #x02))
      (via-update-irq v)))
  nil)

(defun via-cb1-edge (v level)
  "drive external CB1 pin to LEVEL (0/1); latches IFR bit 4 on matching PCR bit 4 edge"
  (declare (type via v) (type u8 level))
  (let ((lvl (if (/= level 0) 1 0))
        (prev (via-cb1 v))
        (rising (if (logbitp 4 (via-pcr v)) 1 0)))
    (declare (type u8 lvl prev rising))
    (setf (via-cb1 v) lvl)
    (when (and (/= lvl prev) (= lvl rising))
      (setf (via-ifr v) (logior (via-ifr v) #x10))
      (via-update-irq v)))
  nil)

;;; ---- the registers ------------------------------------------------------------------------------
;; The interrupt flags that the accesses clear (IFR): CA2 0, CA1 1, shift 2, CB2 3, CB1 4, T2 5, T1 6.

(defun via-ack (via mask)
  "keep of IFR the flags of MASK, and recompute the line"
  (declare (type via via) (type u8 mask))
  (setf (via-ifr via) (logand (via-ifr via) mask))
  (via-update-irq via)
  nil)

(defdevice via :size 16 :width 8 :state (via via :declared t))
(defdevreg via orb 0 :reset 0 :read (progn (via-ack via #xE7) (via-out-b via)) :read-acts t
  :write ((via-ack via #xE7)))
(defdevreg via ora 1 :reset 0 :read (progn (via-ack via #xFC) (via-out-a via)) :read-acts t
  :write ((via-ack via #xFC)))
(defdevreg via ddrb 2 :reset 0)
(defdevreg via ddra 3 :reset 0)
(defdevreg via t1c-low  4 :access :ro :read (progn (via-ack via #xBF) (logand (via-t1c via) #xFF)) :read-acts t)
(defdevreg via t1l-low-4 4 :access :wo :place (ldb (byte 8 0) (via-t1l via)))
(defdevreg via t1c-high 5 :access :ro :read (logand (ash (via-t1c via) -8) #xFF))
(defdevreg via t1-start 5 :access :wo :place (ldb (byte 8 8) (via-t1l via))
  :write ((setf (via-t1c via) (via-t1l via) (via-t1-active via) 1)
          (via-ack via #xBF)))
(defdevreg via t1l-low  6 :reset #xFF :place (ldb (byte 8 0) (via-t1l via)))
(defdevreg via t1l-high 7 :reset #xFF :place (ldb (byte 8 8) (via-t1l via))
  :write ((via-ack via #xBF)))
(defdevreg via t2c-low  8 :access :ro :read (progn (via-ack via #xDF) (logand (via-t2c via) #xFF)) :read-acts t)
(defdevreg via t2l-low  8 :access :wo :reset #xFF :place (via-t2l-lo via))
(defdevreg via t2c-high 9 :access :ro :read (logand (ash (via-t2c via) -8) #xFF))
(defdevreg via t2-start 9 :access :wo :keep 0
  :write ((setf (via-t2c via) (logior (via-t2l-lo via) (ash v 8)) (via-t2-active via) 1)
          (via-ack via #xDF)))
(defdevreg via sr 10 :reset 0 :read (progn (via-ack via #xFB) (via-sr via)) :read-acts t
  :write ((via-ack via #xFB)))
(defdevreg via acr 11 :reset 0)
(defdevreg via pcr 12 :reset 0)
;; bit 7 reads 1 while the line is up; a 1 written clears a flag
(defdevreg via ifr 13 :keep 0
  :read (logior (logand (via-ifr via) #x7F) (if (= (via-irq via) 1) #x80 0))
  :write ((via-ack via (logxor #x7F (logand v #x7F)))))
;; a write with bit 7 sets the other bits that it has at 1, without it clears them
(defdevreg via ier 14 :keep 0
  :read (logior #x80 (logand (via-ier via) #x7F))
  :write ((setf (via-ier via) (if (logbitp 7 v)
                                  (logior (via-ier via) (logand v #x7F))
                                  (logand (via-ier via) (logxor #x7F (logand v #x7F)))))
          (via-update-irq via)))
;; port A without the CA1/CA2 handshake
(defdevreg via ora-nh 15 :place (via-ora via) :read (via-out-a via))
(define-device-access via)

(defun via-step (v cycles)
  "advance MOS 6522 Timer 1 and Timer 2 by CYCLES phi2 clocks"
  (declare (type via v) (type u32 cycles))
  ;; Timer 1 (counts continuously; reloads from T1L on underflow, raises IFR bit 6 when active)
  (let ((c1 (via-t1c v)))
    (declare (type u32 c1))
    (if (< c1 cycles)
        (let* ((rem (- cycles (+ c1 1)))
               (per (+ (via-t1l v) 1)))
          (declare (type u32 rem per))
          (when (= (via-t1-active v) 1)
            (setf (via-ifr v) (logior (via-ifr v) #x40))
            (unless (logbitp 6 (via-acr v))
              (setf (via-t1-active v) 0))
            (via-update-irq v))
          (setf (via-t1c v) (wrap 16 (- (- per 1) (mod rem per)))))
        (setf (via-t1c v) (wrap 16 (- c1 cycles)))))
  ;; Timer 2 (counts phi2 when ACR bit 5 = 0; one-shot IRQ on underflow)
  (unless (logbitp 5 (via-acr v))
    (let ((c2 (via-t2c v)))
      (declare (type u32 c2))
      (if (< c2 cycles)
          (progn
            (when (= (via-t2-active v) 1)
              (setf (via-ifr v) (logior (via-ifr v) #x20)
                    (via-t2-active v) 0)
              (via-update-irq v))
            (setf (via-t2c v) (wrap 16 (- (+ c2 #x10000) (logand cycles #xFFFF)))))
          (setf (via-t2c v) (wrap 16 (- c2 cycles))))))
  nil)
