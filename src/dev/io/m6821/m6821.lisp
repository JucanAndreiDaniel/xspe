;;;; m6821.lisp - Motorola MC6821 Peripheral Interface Adapter (PIA).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Multi-instance PIA chip used by Williams 6809 arcade boards (dual PIAs),
;;;; TRS-80 Color Computer (dual PIAs), Atari 800, and 6800/6809 arcade/pinball
;;;; systems.
;;;;
;;;; Registers (RS1:RS0 = 0..3):
;;;;   0  CRA bit 2 = 0 -> DDRA; bit 2 = 1 -> ORA/IRA (read clears CRA bits 7:6)
;;;;   1  CRA (bits 7:6 = IRQA1/IRQA2 read-only flags; bits 5:0 = control)
;;;;   2  CRB bit 2 = 0 -> DDRB; bit 2 = 1 -> ORB/IRB (read clears CRB bits 7:6)
;;;;   3  CRB (bits 7:6 = IRQB1/IRQB2 read-only flags; bits 5:0 = control)

(in-package :dev.io.m6821)

(defstruct (pia (:conc-name pia-))
  (ora 0 :type u8) (orb 0 :type u8)
  (ira #xFF :type u8) (irb #xFF :type u8)
  (ddra 0 :type u8) (ddrb 0 :type u8)
  (cra 0 :type u8) (crb 0 :type u8)
  (ca1 0 :type u8) (ca2 0 :type u8)
  (cb1 0 :type u8) (cb2 0 :type u8)
  (irqa 0 :type u8) (irqb 0 :type u8))

(defun pia-update-irqs (p)
  "recompute IRQA and IRQB lines from CRA/CRB status and enable bits"
  (declare (type pia p))
  (let* ((cra (pia-cra p))
         (crb (pia-crb p))
         (a1 (and (logbitp 7 cra) (logbitp 0 cra)))
         (a2 (and (logbitp 6 cra) (not (logbitp 5 cra)) (logbitp 3 cra)))
         (b1 (and (logbitp 7 crb) (logbitp 0 crb)))
         (b2 (and (logbitp 6 crb) (not (logbitp 5 crb)) (logbitp 3 crb))))
    (declare (type u8 cra crb))
    (setf (pia-irqa p) (if (or a1 a2) 1 0)
          (pia-irqb p) (if (or b1 b2) 1 0)))
  nil)

(defun pia-reset (p)
  "reset MC6821 PIA instance P to power-on state"
  (declare (type pia p))
  (setf (pia-ora p) 0 (pia-orb p) 0
        (pia-ira p) #xFF (pia-irb p) #xFF
        (pia-ddra p) 0 (pia-ddrb p) 0
        (pia-cra p) 0 (pia-crb p) 0
        (pia-ca1 p) 0 (pia-ca2 p) 0
        (pia-cb1 p) 0 (pia-cb2 p) 0
        (pia-irqa p) 0 (pia-irqb p) 0)
  nil)

(defun pia-set-in-a (p val)
  (declare (type pia p) (type u8 val))
  (setf (pia-ira p) val)
  nil)

(defun pia-set-in-b (p val)
  (declare (type pia p) (type u8 val))
  (setf (pia-irb p) val)
  nil)

(defun pia-out-a (p)
  "effective Port A pin levels"
  (declare (type pia p))
  (logior (logand (pia-ora p) (pia-ddra p))
          (logand (pia-ira p) (logxor #xFF (pia-ddra p)))))

(defun pia-out-b (p)
  "effective Port B pin levels"
  (declare (type pia p))
  (logior (logand (pia-orb p) (pia-ddrb p))
          (logand (pia-irb p) (logxor #xFF (pia-ddrb p)))))

(defun pia-ca2-out (p)
  "CA2 output level when CRA bits 5:4 = 11 (manual output mode), else 1"
  (declare (type pia p))
  (if (= (logand (pia-cra p) #x30) #x30)
      (if (logbitp 3 (pia-cra p)) 1 0)
      1))

(defun pia-cb2-out (p)
  "CB2 output level when CRB bits 5:4 = 11 (manual output mode), else 1"
  (declare (type pia p))
  (if (= (logand (pia-crb p) #x30) #x30)
      (if (logbitp 3 (pia-crb p)) 1 0)
      1))

(defun pia-irqa-p (p) (declare (type pia p)) (pia-irqa p))
(defun pia-irqb-p (p) (declare (type pia p)) (pia-irqb p))
(defun pia-irq-p (p)  (declare (type pia p)) (if (or (= (pia-irqa p) 1) (= (pia-irqb p) 1)) 1 0))

(defun pia-ca1-edge (p level)
  "drive CA1 to LEVEL (0/1); latches CRA bit 7 on active edge (CRA bit 1: 0=falling, 1=rising)"
  (declare (type pia p) (type u8 level))
  (let ((lvl (if (/= level 0) 1 0))
        (prev (pia-ca1 p))
        (rising (if (logbitp 1 (pia-cra p)) 1 0)))
    (declare (type u8 lvl prev rising))
    (setf (pia-ca1 p) lvl)
    (when (and (/= lvl prev) (= lvl rising))
      (setf (pia-cra p) (logior (pia-cra p) #x80))
      (pia-update-irqs p)))
  nil)

(defun pia-ca2-edge (p level)
  "drive CA2 to LEVEL (0/1); when input (CRA bit 5=0), latches CRA bit 6 on CRA bit 4 edge"
  (declare (type pia p) (type u8 level))
  (let ((lvl (if (/= level 0) 1 0))
        (prev (pia-ca2 p))
        (rising (if (logbitp 4 (pia-cra p)) 1 0)))
    (declare (type u8 lvl prev rising))
    (setf (pia-ca2 p) lvl)
    (when (and (not (logbitp 5 (pia-cra p))) (/= lvl prev) (= lvl rising))
      (setf (pia-cra p) (logior (pia-cra p) #x40))
      (pia-update-irqs p)))
  nil)

(defun pia-cb1-edge (p level)
  "drive CB1 to LEVEL (0/1); latches CRB bit 7 on active edge (CRB bit 1: 0=falling, 1=rising)"
  (declare (type pia p) (type u8 level))
  (let ((lvl (if (/= level 0) 1 0))
        (prev (pia-cb1 p))
        (rising (if (logbitp 1 (pia-crb p)) 1 0)))
    (declare (type u8 lvl prev rising))
    (setf (pia-cb1 p) lvl)
    (when (and (/= lvl prev) (= lvl rising))
      (setf (pia-crb p) (logior (pia-crb p) #x80))
      (pia-update-irqs p)))
  nil)

(defun pia-cb2-edge (p level)
  "drive CB2 to LEVEL (0/1); when input (CRB bit 5=0), latches CRB bit 6 on CRB bit 4 edge"
  (declare (type pia p) (type u8 level))
  (let ((lvl (if (/= level 0) 1 0))
        (prev (pia-cb2 p))
        (rising (if (logbitp 4 (pia-crb p)) 1 0)))
    (declare (type u8 lvl prev rising))
    (setf (pia-cb2 p) lvl)
    (when (and (not (logbitp 5 (pia-crb p))) (/= lvl prev) (= lvl rising))
      (setf (pia-crb p) (logior (pia-crb p) #x40))
      (pia-update-irqs p)))
  nil)

;; RS1:RS0. Offsets 0 and 2 are the output register while control bit 2 is set, else the direction; a read of the output
;; register clears its side's two interrupt flags (control bits 7:6, which a write keeps)
(defdevice m6821 :size 4 :width 8 :state (pia p :declared t))
(defdevreg m6821 ora  0 :when (logbitp 2 (pia-cra p)) :read-acts t
  :read (progn (setf (pia-cra p) (logand (pia-cra p) #x3F))
               (pia-update-irqs p)
               (pia-out-a p)))
(defdevreg m6821 ddra 0)
(defdevreg m6821 cra  1 :fields ((irq 6 2 :ro) (control 0 6)) :write ((pia-update-irqs p)))
(defdevreg m6821 orb  2 :when (logbitp 2 (pia-crb p)) :read-acts t
  :read (progn (setf (pia-crb p) (logand (pia-crb p) #x3F))
               (pia-update-irqs p)
               (pia-out-b p)))
(defdevreg m6821 ddrb 2)
(defdevreg m6821 crb  3 :fields ((irq 6 2 :ro) (control 0 6)) :write ((pia-update-irqs p)))
(define-device-access m6821 :read pia-read :write pia-write)
