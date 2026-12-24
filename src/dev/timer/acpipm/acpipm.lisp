;;;; acpipm.lisp - the ACPI fixed hardware of a PC's PM block: PM1 status, enable and control, the PM timer, GPE0, SMI_EN.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The registers are [ACPI] 6.5's fixed hardware (4.8.3: PM1 event and
;;;; control, the PM timer; 4.8.4.1: general-purpose events) at the offsets
;;;; of ICH9's PM I/O block ([ICH9] 13.8.3 *unverified*), which QEMU's q35
;;;; has too ([QEMU-Q35] runs: acpi-evt at PMBASE + 0, acpi-cnt + 4,
;;;; acpi-tmr + 8, gpe0 + 20h, acpi-smi + 30h):
;;;;
;;;;   00h PM1_STS (16): bit 0 TMR_STS (the timer's bit 23 changed), 8
;;;;       PWRBTN_STS, 15 WAK_STS; a 1 written clears
;;;;   02h PM1_EN (16): bit 0 TMR_EN, 8 PWRBTN_EN
;;;;   04h PM1_CNT (32): bit 0 SCI_EN, 12:10 SLP_TYP, 13 SLP_EN (write only:
;;;;       the sleep starts)
;;;;   08h PM1_TMR (32): the PM timer, 24 bits at 3.579545 MHz
;;;;   20h GPE0_STS (64), 28h GPE0_EN (64)
;;;;   30h SMI_EN (32), 34h SMI_STS (32): kept, no SMI is raised (SMM is
;;;;       not described)
;;;;
;;;; The SCI (ACPIPM-SCI) is asserted while an enabled status bit is set
;;;; and SCI_EN is set. The timer is the machine's time (ACPIPM-ADVANCE
;;;; takes NOW in 3.579545 MHz ticks).

(in-package :dev.timer.acpipm)

(defconstant +acpipm-hz+ 3579545)

(defstruct (acpipm (:include dev) (:conc-name acpipm-))
  (pm1 0 :type u32)             ; PM1_STS below, PM1_EN above
  (cnt 0 :type u32)
  (gsts 0 :type u64) (gen 0 :type u64)
  (smien 0 :type u32) (smists 0 :type u32)
  (now 0 :type u64)
  (sleep 0 :type u32))        ; SLP_TYP + 8 when SLP_EN was written, 0 none

(defdevice acpipm :size #x40 :order :le :lanes t :state (acpipm p :declared t))
(defdevreg acpipm pm1       #x00 :fields ((sts 0 16 :w1c) (en 16 16)))
;; SLP_EN (bit 13) is write only: it starts the sleep and is not kept
(defdevreg acpipm cnt       #x04 :keep #xFFFFDFFF
  :write ((when (logbitp 13 v) (setf (acpipm-sleep p) (+ 8 (ldb (byte 3 10) v))))))
(defdevreg acpipm tmr       #x08 :access :ro :read (acpipm-timer p) :moves t)
(defdevreg acpipm gsts-low  #x20 :place (ldb (byte 32 0) (acpipm-gsts p)) :reset 0 :fields ((status 0 32 :w1c)))
(defdevreg acpipm gsts-high #x24 :place (ldb (byte 32 32) (acpipm-gsts p)) :reset 0 :fields ((status 0 32 :w1c)))
(defdevreg acpipm gen-low   #x28 :place (ldb (byte 32 0) (acpipm-gen p)) :reset 0)
(defdevreg acpipm gen-high  #x2C :place (ldb (byte 32 32) (acpipm-gen p)) :reset 0)
(defdevreg acpipm smien     #x30)
(defdevreg acpipm smists    #x34 :fields ((status 0 32 :w1c)))
;; SIZE bytes (1, 2, 4) at offset OFF of the block: (ACPIPM-READ p off size), (ACPIPM-WRITE p off size v)
(define-device-access acpipm :read acpipm-read32 :write acpipm-write32 :reset acpipm-registers-reset
  :parts (acpipm-read acpipm-write))

(defun acpipm-reset (p)
  (declare (type acpipm p))
  (acpipm-registers-reset p)
  (setf (acpipm-sleep p) 0)
  nil)

(defun acpipm-timer (p) (declare (type acpipm p)) (logand (acpipm-now p) #xFFFFFF))

(defun acpipm-advance (p now)
  "the timer at NOW: TMR_STS set when its bit 23 changed"
  (declare (type acpipm p) (type u64 now))
  (when (> now (acpipm-now p))
    (when (/= (ash now -23) (ash (acpipm-now p) -23)) (set-devfield acpipm pm1 sts (logior (devfield acpipm pm1 sts) 1)))
    (setf (acpipm-now p) now))
  nil)

(defun acpipm-sci (p)
  (declare (type acpipm p))
  (if (and (logbitp 0 (acpipm-cnt p))
           (or (/= (logand (devfield acpipm pm1 sts) (devfield acpipm pm1 en)) 0) (/= (logand (acpipm-gsts p) (acpipm-gen p)) 0)))
      1 0))

(defun acpipm-take-sleep (p)
  "SLP_TYP + 8 when the program wrote SLP_EN since the last call, else 0"
  (declare (type acpipm p))
  (prog1 (acpipm-sleep p) (setf (acpipm-sleep p) 0)))
