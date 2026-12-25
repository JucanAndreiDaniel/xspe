;;;; pl190.lisp - ARM PrimeCell PL190 Vectored Interrupt Controller (VIC).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [PL190] (ARM PrimeCell Vectored Interrupt Controller (PL190)
;;;; Technical Reference Manual, ARM DDI 0181E, Chapter 3):
;;;;   000h          VICIRQSTATUS    (RO) enabled IRQ-selected active interrupts
;;;;   004h          VICFIQSTATUS    (RO) enabled FIQ-selected active interrupts
;;;;   008h          VICRAWINTR      (RO) raw hardware lines OR software interrupts
;;;;   00Ch          VICINTSELECT    (RW) 0 = IRQ, 1 = FIQ per line
;;;;   010h          VICINTENABLE    (RW) read = mask; write-1 sets enable bits
;;;;   014h          VICINTENCLEAR   (WO) write-1 clears enable bits
;;;;   018h          VICSOFTINT      (RW) read = soft; write-1 sets soft bits
;;;;   01Ch          VICSOFTINTCLEAR (WO) write-1 clears soft bits
;;;;   020h          VICPROTECTION   (RW) bit 0 restricts user-mode access
;;;;   030h          VICVECTADDR     (RW) read acknowledges & returns ISR addr; write signals EOI
;;;;   034h          VICDEFVECTADDR  (RW) default ISR addr for non-vectored IRQs
;;;;   100h..13Ch    VICVECTADDR0-15 (RW) vectored slot ISR addresses
;;;;   200h..23Ch    VICVECTCNTL0-15 (RW) bit 5 enable, bits 4:0 source 0..31
;;;;   FE0h..FECh    VICPERIPHID0-3  (RO) 90h, 11h, 04h, 00h
;;;;   FF0h..FFCh    VICPCELLID0-3   (RO) 0Dh, F0h, 05h, B1h
;;;;
;;;; Hardware priority masking ([PL190] Section 2.2.3): reading VICVECTADDR
;;;; locks the highest-priority active vectored slot (0 highest .. 15 lowest,
;;;; 16 non-vectored), masking equal/lower-priority IRQs until any write to
;;;; VICVECTADDR clears that active level. FIQ bypasses priority masking.
;;;; DEV-IRQ bit 0 = IRQ output, bit 1 = FIQ output.

(in-package :dev.irq.pl190)

(defconstant +pl190-sources+ 32)
(defconstant +pl190-slots+ 16)

(defstruct (pl190 (:include dev) (:conc-name pl190-))
  (level 0 :type u32)
  (soft 0 :type u32)
  (select 0 :type u32)
  (enable 0 :type u32)
  (protection 0 :type u32)
  (def-vect-addr 0 :type u32)
  (vect-addrs (make-array +pl190-slots+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (16)))
  (vect-cntls (make-array +pl190-slots+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (16)))
  (active-mask 0 :type u32))             ; bits 0..15 vectored slots, bit 16 non-vectored

(defun pl190-raw (v)
  (declare (type pl190 v))
  (logior (pl190-level v) (pl190-soft v)))

(defun pl190-fiq-status (v)
  (declare (type pl190 v))
  (logand (pl190-raw v) (pl190-enable v) (pl190-select v)))

(defun pl190-irq-raw-status (v)
  (declare (type pl190 v))
  (logand (pl190-raw v) (pl190-enable v) (wrap 32 (lognot (pl190-select v)))))

(defun pl190-active-prio (v)
  "Current highest active priority level (0..16), or 17 when no IRQ is in service."
  (declare (type pl190 v))
  (let ((am (pl190-active-mask v)))
    (declare (type u32 am))
    (if (= am 0) 17 (ctz 32 am))))

(defun pl190-pending-slot (v)
  "Highest-priority eligible IRQ slot (0..15 vectored, 16 non-vectored), or 17 if none."
  (declare (type pl190 v))
  (let ((irqs (pl190-irq-raw-status v))
        (cur-prio (pl190-active-prio v))
        (best 17))
    (declare (type u32 irqs cur-prio best))
    (when (/= irqs 0)
      (dotimes (s +pl190-slots+)
        (when (and (= best 17) (< s cur-prio))
          (let ((cntl (aref (pl190-vect-cntls v) s)))
            (declare (type u32 cntl))
            (when (and (logbitp 5 cntl) (logbitp (logand cntl 31) irqs))
              (setq best s)))))
      (when (and (= best 17) (= cur-prio 17))
        (setq best 16)))
    best))

(defun pl190-irq-status (v)
  "Masked IRQ status considering priority hardware (0 when masked by an active higher/equal IRQ)."
  (declare (type pl190 v))
  (if (< (pl190-pending-slot v) 17) (pl190-irq-raw-status v) 0))

(defun pl190-update (v)
  (declare (type pl190 v))
  (let ((irq (if (< (pl190-pending-slot v) 17) 1 0))
        (fiq (if (/= (pl190-fiq-status v) 0) 2 0)))
    (declare (type u32 irq fiq))
    (setf (dev-irq v) (logior irq fiq)))
  nil)

(defun pl190-ack-vect (v)
  "Read VICVECTADDR: update priority hardware and return vector address."
  (declare (type pl190 v))
  (let ((slot (pl190-pending-slot v)))
    (declare (type u32 slot))
    (cond ((< slot +pl190-slots+)
           (setf (pl190-active-mask v) (logior (pl190-active-mask v) (wrap 32 (ash 1 slot))))
           (pl190-update v)
           (aref (pl190-vect-addrs v) slot))
          ((= slot 16)
           (setf (pl190-active-mask v) (logior (pl190-active-mask v) (ash 1 16)))
           (pl190-update v)
           (pl190-def-vect-addr v))
          (t
           (pl190-def-vect-addr v)))))

(defun pl190-eoi-vect (v)
  "Write VICVECTADDR: clear highest-priority active level in priority hardware."
  (declare (type pl190 v))
  (let ((am (pl190-active-mask v)))
    (declare (type u32 am))
    (when (/= am 0)
      (setf (pl190-active-mask v) (logand am (wrap 32 (- am 1))))
      (pl190-update v)))
  nil)

(defdevice pl190 :size #x1000 :width 32 :order :le :lanes t :state (pl190 v :declared t))

(defdevreg pl190 irq-status     #x000 :access :ro :read (pl190-irq-status v))
(defdevreg pl190 fiq-status     #x004 :access :ro :read (pl190-fiq-status v))
(defdevreg pl190 raw-intr       #x008 :access :ro :read (pl190-raw v))
(defdevreg pl190 int-select     #x00C :place (pl190-select v) :reset 0 :write ((pl190-update v)))
(defdevreg pl190 int-enable     #x010 :place (pl190-enable v) :reset 0 :fields ((en 0 32 :w1s))
  :write ((pl190-update v)))
(defdevreg pl190 int-en-clear   #x014 :access :wo :keep 0
  :write ((setf (pl190-enable v) (logand (pl190-enable v) (wrap 32 (lognot written))))
          (pl190-update v)))
(defdevreg pl190 soft-int       #x018 :place (pl190-soft v) :reset 0 :fields ((sw 0 32 :w1s))
  :write ((pl190-update v)))
(defdevreg pl190 soft-int-clear #x01C :access :wo :keep 0
  :write ((setf (pl190-soft v) (logand (pl190-soft v) (wrap 32 (lognot written))))
          (pl190-update v)))
(defdevreg pl190 protection     #x020 :place (pl190-protection v) :reset 0 :keep 1)
(defdevreg pl190 vect-addr      #x030 :keep 0 :read (pl190-ack-vect v) :read-acts t
  :write ((pl190-eoi-vect v)))
(defdevreg pl190 def-vect-addr  #x034 :place (pl190-def-vect-addr v) :reset 0)
(defdevreg pl190 vect-addrs     (#x100 :count 16) :place (aref (pl190-vect-addrs v) i) :reset 0)
(defdevreg pl190 vect-cntls     (#x200 :count 16) :place (aref (pl190-vect-cntls v) i) :reset 0 :keep #x3F
  :write ((pl190-update v)))
;; PrimeCell Identification Registers ([PL190] Table 3-1)
(defdevreg pl190 periph-id0     #xFE0 :access :ro :read #x90)
(defdevreg pl190 periph-id1     #xFE4 :access :ro :read #x11)
(defdevreg pl190 periph-id2     #xFE8 :access :ro :read #x04)
(defdevreg pl190 periph-id3     #xFEC :access :ro :read #x00)
(defdevreg pl190 pcell-id0      #xFF0 :access :ro :read #x0D)
(defdevreg pl190 pcell-id1      #xFF4 :access :ro :read #xF0)
(defdevreg pl190 pcell-id2      #xFF8 :access :ro :read #x05)
(defdevreg pl190 pcell-id3      #xFFC :access :ro :read #xB1)

(define-device-access pl190)

(defun pl190-reset (v)
  (declare (type pl190 v))
  (dev-reset v)
  (pl190-registers-reset v)
  (setf (pl190-level v) 0
        (pl190-active-mask v) 0)
  nil)

(defun pl190-set-irq (v line level)
  "Drive hardware interrupt input LINE (0..31) to LEVEL (0 or 1)."
  (declare (type pl190 v) (type u32 line level))
  (when (< line +pl190-sources+)
    (let ((bit (wrap 32 (ash 1 line))))
      (declare (type u32 bit))
      (setf (pl190-level v)
            (if (/= level 0)
                (logior (pl190-level v) bit)
                (logand (pl190-level v) (wrap 32 (lognot bit)))))
      (pl190-update v)))
  nil)

(defun pl190-irq-p (v)
  (declare (type pl190 v))
  (logbitp 0 (dev-irq v)))

(defun pl190-fiq-p (v)
  (declare (type pl190 v))
  (logbitp 1 (dev-irq v)))
