;;;; via.lisp - Dual 6522 Versatile Interface Adapters (VIA1 at $50F00000 IPL 1, VIA2 at $50F02000 IPL 2).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Classic Macintosh 512-byte register stride (reg = (addr >> 9) & 15):
;;;;   0 ORB/IRB   1 ORA/IRA (VIA1 bit 4 = ROM overlay)   2 DDRB   3 DDRA
;;;;   4 T1C-L     5 T1C-H     6 T1L-L     7 T1L-H
;;;;   8 T2C-L     9 T2C-H    10 SR       11 ACR (bit 6 = T1 free-run)
;;;;  12 PCR      13 IFR      14 IER      15 ORA-NH
;;;;
;;;; IFR/IER bits:
;;;;   bit 6 = Timer 1    bit 5 = Timer 2    bit 1 = CA1 (VIA1: 60 Hz VBlank, VIA2: DAFB/NuBus slot IRQ)

(in-package :sys.mac)

(defconstant +via-orb+   0)
(defconstant +via-ora+   1)
(defconstant +via-ddrb+  2)
(defconstant +via-ddra+  3)
(defconstant +via-t1cl+  4)
(defconstant +via-t1ch+  5)
(defconstant +via-t1ll+  6)
(defconstant +via-t1lh+  7)
(defconstant +via-t2cl+  8)
(defconstant +via-t2ch+  9)
(defconstant +via-sr+    10)
(defconstant +via-acr+   11)
(defconstant +via-pcr+   12)
(defconstant +via-ifr+   13)
(defconstant +via-ier+   14)
(defconstant +via-oranh+ 15)

(defconstant +via-irq-ca1+ #x02)
(defconstant +via-irq-t2+  #x20)
(defconstant +via-irq-t1+  #x40)

;; Two VIAs stored flat: idx 0 = VIA1, idx 1 = VIA2 (16 registers each)
(declaim (type (simple-array u8 (32)) *via-regs*)
         (type (simple-array u16 (2)) *via-t1c* *via-t1l* *via-t2c* *via-t2l*)
         (type (simple-array u8 (2)) *via-t1-on* *via-t2-on*))

(defparameter *via-regs*  (make-array 32 :element-type 'u8 :initial-element 0))
(defparameter *via-t1c*   (make-array 2 :element-type 'u16 :initial-element #xFFFF))
(defparameter *via-t1l*   (make-array 2 :element-type 'u16 :initial-element #xFFFF))
(defparameter *via-t2c*   (make-array 2 :element-type 'u16 :initial-element #xFFFF))
(defparameter *via-t2l*   (make-array 2 :element-type 'u16 :initial-element #xFFFF))
(defparameter *via-t1-on* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *via-t2-on* (make-array 2 :element-type 'u8 :initial-element 0))

(defun via-reg (v r)
  (declare (type u8 v r))
  (aref *via-regs* (+ (* v 16) r)))

(defun set-via-reg (v r val)
  (declare (type u8 v r val))
  (setf (aref *via-regs* (+ (* v 16) r)) val)
  nil)

(defun via-irq-active-p (v)
  (declare (type u8 v))
  (/= (logand (via-reg v +via-ifr+) (via-reg v +via-ier+) #x7F) 0))

(defun q8-update-irq ()
  "recompute MC68040 IPL from VIA2 (IPL 2) and VIA1 (IPL 1)"
  (let ((lvl 0))
    (declare (type u8 lvl))
    (cond
      ((via-irq-active-p 1) (setq lvl 2))
      ((via-irq-active-p 0) (setq lvl 1)))
    (setf (m68k-irq *cpu*) lvl))
  nil)

(defun via-power-on ()
  (dotimes (i 32) (setf (aref *via-regs* i) 0))
  (dotimes (v 2)
    (setf (aref *via-t1c* v) #xFFFF
          (aref *via-t1l* v) #xFFFF
          (aref *via-t2c* v) #xFFFF
          (aref *via-t2l* v) #xFFFF
          (aref *via-t1-on* v) 0
          (aref *via-t2-on* v) 0))
  ;; VIA1 ORA bit 4 reflects ROM overlay state on power-on
  (set-via-reg 0 +via-ora+ (if (= *rom-overlay* 1) #x10 0))
  (setq *via-accum* 0)
  (q8-update-irq)
  nil)

(defun via-raise-ifr (v mask)
  (declare (type u8 v mask))
  (set-via-reg v +via-ifr+ (logior (via-reg v +via-ifr+) (logand mask #x7F)))
  (q8-update-irq)
  nil)

(defun via-tick (cpu-cycles)
  "advance VIA1/VIA2 timers (783.36 kHz -> 1 tick per 42 cycles of 33 MHz clock)"
  (declare (type u32 cpu-cycles))
  (let ((acc (+ *via-accum* cpu-cycles)))
    (declare (type u32 acc))
    (let ((ticks (floor acc 42)))
      (declare (type u32 ticks))
      (setq *via-accum* (- acc (* ticks 42)))
      (when (> ticks 0)
        (dotimes (v 2)
          ;; Timer 1
          (when (= (aref *via-t1-on* v) 1)
            (let ((c (aref *via-t1c* v)))
              (declare (type u16 c))
              (if (<= c ticks)
                  (progn
                    (via-raise-ifr v +via-irq-t1+)
                    (if (/= (logand (via-reg v +via-acr+) #x40) 0)
                        (setf (aref *via-t1c* v) (aref *via-t1l* v))
                        (setf (aref *via-t1c* v) #xFFFF
                              (aref *via-t1-on* v) 0)))
                  (setf (aref *via-t1c* v) (wrap 16 (- c ticks))))))
          ;; Timer 2 (one-shot)
          (when (= (aref *via-t2-on* v) 1)
            (let ((c (aref *via-t2c* v)))
              (declare (type u16 c))
              (if (<= c ticks)
                  (progn
                    (via-raise-ifr v +via-irq-t2+)
                    (setf (aref *via-t2c* v) #xFFFF
                          (aref *via-t2-on* v) 0))
                  (setf (aref *via-t2c* v) (wrap 16 (- c ticks))))))))))
  nil)

;;; Each register of both VIAs: offset 16 * VIA + reg, I the VIA.
(defun via-ack (v mask)
  "clear the flags MASK of VIA V"
  (declare (type u8 v mask))
  (set-via-reg v +via-ifr+ (logand (via-reg v +via-ifr+) (logxor mask #x7F)))
  (q8-update-irq)
  nil)

(defun via-overlay (v val)
  "VIA1 PA4 controls the ROM overlay at $00000000 when a ROM is present"
  (declare (type u8 v val))
  (when (= v 0)
    (setq *rom-overlay* (if (and (> *rom-size* 0) (/= (logand val #x10) 0)) 1 0)))
  nil)

(defdevice q8-via :size #x20 :width 8)
(defdevreg q8-via orb  (#x00 :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-orb+)))
(defdevreg q8-via ora  (#x01 :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-ora+))
  :write ((via-overlay i v)))
(defdevreg q8-via ddrb (#x02 :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-ddrb+)))
(defdevreg q8-via ddra (#x03 :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-ddra+)))
;; timers: the counter is read, the latch is written; the counter's low byte read acknowledges
(defdevreg q8-via t1cl (#x04 :count 2 :stride 16) :access :ro :read-acts t
  :read (progn (via-ack i +via-irq-t1+) (logand (aref *via-t1c* i) #xFF)))
(defdevreg q8-via t1cl-latch (#x04 :count 2 :stride 16) :access :wo :place (ldb (byte 8 0) (aref *via-t1l* i)))
(defdevreg q8-via t1ch (#x05 :count 2 :stride 16) :access :ro :place (ldb (byte 8 8) (aref *via-t1c* i)))
(defdevreg q8-via t1ch-load (#x05 :count 2 :stride 16) :access :wo :place (ldb (byte 8 8) (aref *via-t1l* i))
  :write ((setf (aref *via-t1c* i) (aref *via-t1l* i)
                (aref *via-t1-on* i) 1)
          (via-ack i +via-irq-t1+)))
(defdevreg q8-via t1ll (#x06 :count 2 :stride 16) :place (ldb (byte 8 0) (aref *via-t1l* i)))
(defdevreg q8-via t1lh (#x07 :count 2 :stride 16) :place (ldb (byte 8 8) (aref *via-t1l* i))
  :write ((via-ack i +via-irq-t1+)))
(defdevreg q8-via t2cl (#x08 :count 2 :stride 16) :access :ro :read-acts t
  :read (progn (via-ack i +via-irq-t2+) (logand (aref *via-t2c* i) #xFF)))
(defdevreg q8-via t2cl-latch (#x08 :count 2 :stride 16) :access :wo :place (ldb (byte 8 0) (aref *via-t2l* i)))
(defdevreg q8-via t2ch (#x09 :count 2 :stride 16) :access :ro :place (ldb (byte 8 8) (aref *via-t2c* i)))
(defdevreg q8-via t2ch-load (#x09 :count 2 :stride 16) :access :wo :place (ldb (byte 8 8) (aref *via-t2l* i))
  :write ((setf (aref *via-t2c* i) (aref *via-t2l* i)
                (aref *via-t2-on* i) 1)
          (via-ack i +via-irq-t2+)))
(defdevreg q8-via sr   (#x0A :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-sr+)))
(defdevreg q8-via acr  (#x0B :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-acr+)))
(defdevreg q8-via pcr  (#x0C :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-pcr+)))
;; IFR: bit 7 says that an enabled flag is up; a 1 written clears a flag
(defdevreg q8-via ifr  (#x0D :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-ifr+))
  :fields ((flags 0 7 :w1c))
  :read (let ((f (logand (via-reg i +via-ifr+) #x7F)))
          (declare (type u8 f))
          (if (via-irq-active-p i) (logior f #x80) f))
  :write ((set-via-reg i +via-ifr+ (logand (via-reg i +via-ifr+) #x7F))
          (q8-update-irq)))
;; IER: bit 7 written says whether the 1s set or clear the enables
(defdevreg q8-via ier  (#x0E :count 2 :stride 16) :place (aref *via-regs* (+ (* i 16) +via-ier+))
  :keep 0 :ones #x80
  :write ((set-via-reg i +via-ier+
                       (if (/= (logand v #x80) 0)
                           (logior (logand old #x7F) (logand v #x7F))
                           (logand old (logxor (logand v #x7F) #x7F))))
          (q8-update-irq)))
(defdevreg q8-via ora-nh (#x0F :count 2 :stride 16) :access :ro :read (via-reg i +via-ora+))
(defdevreg q8-via ora-nh-w (#x0F :count 2 :stride 16) :access :wo :place (aref *via-regs* (+ (* i 16) +via-ora+))
  :write ((via-overlay i v)))
(define-device-access q8-via :read q8-via-read :write q8-via-write)

(defun via-read8 (v reg)
  (declare (type u8 v reg))
  (if (< reg 16) (q8-via-read (+ (* v 16) reg)) 0))

(defun via-write8 (v reg val)
  (declare (type u8 v reg val))
  (when (< reg 16)
    (q8-via-write (+ (* v 16) reg) val))
  nil)
