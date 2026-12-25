;;;; pl031.lisp - ARM PrimeCell PL031 Real Time Clock (RTC).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [PL031] (ARM PrimeCell Real Time Clock (PL031) Technical Reference
;;;; Manual, ARM DDI 0224B, Chapter 3):
;;;;   000h          RTCDR      (RO) 32-bit current RTC data value (seconds)
;;;;   004h          RTCMR      (RW) 32-bit alarm match value
;;;;   008h          RTCLR      (RW) 32-bit load value (write sets counter; read returns last written)
;;;;   00Ch          RTCCR      (RW) bit 0 = RTC enable
;;;;   010h          RTCIMSC    (RW) bit 0 = interrupt mask set/clear
;;;;   014h          RTCRIS     (RO) bit 0 = raw alarm interrupt status
;;;;   018h          RTCMIS     (RO) bit 0 = masked alarm interrupt status (RIS & IMSC)
;;;;   01Ch          RTCICR     (WO) bit 0 = write 1 clears alarm interrupt
;;;;   FE0h..FECh    PERIPHID   (RO) 31h, 10h, 04h, 00h
;;;;   FF0h..FFCh    PCELLID    (RO) 0Dh, F0h, 05h, B1h
;;;;
;;;; Time is purely virtual (1 Hz seconds via PL031-TICK or PL031-ADVANCE).
;;;; RTCCR resets to 1 (enabled) so guests such as Linux rtc-pl031 can read
;;;; RTCDR immediately without writing RTCCR *(unverified: ARM DDI 0224B
;;;; resets RTCCR bit 0 to 0; QEMU's pl031 runs enabled from reset)*.

(in-package :dev.timer.pl031)

(defstruct (pl031 (:include dev) (:conc-name pl031-))
  (now 0 :type u64)                      ; virtual seconds elapsed
  (offset 0 :type u32)                   ; modulo-2^32 offset added to NOW
  (held 0 :type u32)                     ; frozen counter while RTCCR bit 0 = 0
  (mr 0 :type u32)                       ; RTCMR match value
  (lr 0 :type u32)                       ; RTCLR last written load value
  (cr 1 :type u32)                       ; RTCCR bit 0 enable
  (imsc 0 :type u32)                     ; RTCIMSC bit 0 interrupt mask
  (ris 0 :type u32))                     ; RTCRIS bit 0 raw interrupt status

(defun pl031-counter (r)
  "Current 32-bit RTCDR value."
  (declare (type pl031 r))
  (if (logbitp 0 (pl031-cr r))
      (wrap 32 (+ (wrap 32 (pl031-now r)) (pl031-offset r)))
      (pl031-held r)))

(defun pl031-update (r)
  (declare (type pl031 r))
  (setf (dev-irq r) (logand (pl031-ris r) (pl031-imsc r) 1))
  nil)

(defun pl031-write-lr (r written mask)
  (declare (type pl031 r) (type u32 written mask))
  (let ((val (dev-merge (pl031-lr r) written mask)))
    (declare (type u32 val))
    (setf (pl031-lr r) val
          (pl031-held r) val
          (pl031-offset r) (wrap 32 (- val (wrap 32 (pl031-now r))))))
  nil)

(defun pl031-write-cr (r written mask)
  (declare (type pl031 r) (type u32 written mask))
  (when (logbitp 0 mask)
    (let ((was (logbitp 0 (pl031-cr r)))
          (en (logbitp 0 written)))
      (when (and was (not en))
        (setf (pl031-held r) (pl031-counter r)))
      (when (and (not was) en)
        (setf (pl031-offset r) (wrap 32 (- (pl031-held r) (wrap 32 (pl031-now r))))))
      (setf (pl031-cr r) (if en 1 0))))
  nil)

(defdevice pl031 :size #x1000 :width 32 :order :le :lanes t :state (pl031 r :declared t))

(defdevreg pl031 dr        #x000 :access :ro :read (pl031-counter r) :moves t)
(defdevreg pl031 mr        #x004 :place (pl031-mr r) :reset 0)
(defdevreg pl031 lr        #x008 :keep 0 :read (pl031-lr r) :write ((pl031-write-lr r written mask)))
(defdevreg pl031 cr        #x00C :keep 0 :read (pl031-cr r) :write ((pl031-write-cr r written mask)))
(defdevreg pl031 imsc      #x010 :place (pl031-imsc r) :reset 0 :keep 1 :write ((pl031-update r)))
(defdevreg pl031 ris       #x014 :access :ro :read (pl031-ris r))
(defdevreg pl031 mis       #x018 :access :ro :read (logand (pl031-ris r) (pl031-imsc r) 1))
(defdevreg pl031 icr       #x01C :access :wo :keep 0
  :write ((when (logbitp 0 written) (setf (pl031-ris r) 0) (pl031-update r))))
;; PrimeCell Identification Registers ([PL031] Table 3-1)
(defdevreg pl031 periph-id0 #xFE0 :access :ro :read #x31)
(defdevreg pl031 periph-id1 #xFE4 :access :ro :read #x10)
(defdevreg pl031 periph-id2 #xFE8 :access :ro :read #x04)
(defdevreg pl031 periph-id3 #xFEC :access :ro :read #x00)
(defdevreg pl031 pcell-id0  #xFF0 :access :ro :read #x0D)
(defdevreg pl031 pcell-id1  #xFF4 :access :ro :read #xF0)
(defdevreg pl031 pcell-id2  #xFF8 :access :ro :read #x05)
(defdevreg pl031 pcell-id3  #xFFC :access :ro :read #xB1)

(define-device-access pl031)

(defun pl031-reset (r)
  (declare (type pl031 r))
  (dev-reset r)
  (pl031-registers-reset r)
  (setf (pl031-now r) 0
        (pl031-offset r) 0
        (pl031-held r) 0
        (pl031-lr r) 0
        (pl031-cr r) 1
        (pl031-ris r) 0)
  nil)

(defun pl031-set-epoch (r seconds)
  "Set initial virtual epoch in SECONDS (updates offset so RTCDR reads SECONDS)."
  (declare (type pl031 r) (type u32 seconds))
  (setf (pl031-held r) seconds
        (pl031-offset r) (wrap 32 (- seconds (wrap 32 (pl031-now r)))))
  nil)

(defun pl031-tick (r delta)
  "Advance virtual time by DELTA seconds and check alarm match."
  (declare (type pl031 r) (type u64 delta))
  (when (> delta 0)
    (let ((en (logbitp 0 (pl031-cr r)))
          (old (pl031-counter r)))
      (declare (type u32 old))
      (setf (pl031-now r) (wrap 64 (+ (pl031-now r) delta)))
      (when en
        (let* ((d32 (wrap 32 (- (pl031-mr r) old)))
               (dist (if (= d32 0) #x100000000 d32)))
          (declare (type u32 d32) (type u64 dist))
          (when (>= delta dist)
            (setf (pl031-ris r) 1)
            (pl031-update r))))))
  nil)

(defun pl031-advance (r now)
  "Advance virtual time to absolute NOW seconds (if monotonic)."
  (declare (type pl031 r) (type u64 now))
  (when (> now (pl031-now r))
    (pl031-tick r (- now (pl031-now r))))
  nil)

(defun pl031-irq-p (r)
  (declare (type pl031 r))
  (/= (dev-irq r) 0))
