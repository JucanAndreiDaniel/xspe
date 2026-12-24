;;;; mmio.lisp - virtio over MMIO: version 1 (legacy, page-based queues) and version 2 (1.0+), the register map.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A virtio device as a block of memory-mapped registers ([VIRTIO13] 4.2;
;;;; the offsets agree with [LNXVIRTIO]'s virtio_mmio.h), little-endian,
;;;; with one interrupt line (DEV-IRQ bit 0, up while InterruptStatus is not
;;;; 0, 4.2.3.4):
;;;;
;;;;   000h MagicValue 74726976h ("virt"); 004h Version, 1 or 2; 008h
;;;;   DeviceID; 00Ch VendorID (the device's subsystem vendor, 1AF4h unless
;;;;   the machine gives another); 010h DeviceFeatures, 014h its select; 020h
;;;;   DriverFeatures, 024h its select; 030h QueueSel; 034h QueueSizeMax;
;;;;   038h QueueSize; 050h QueueNotify; 060h InterruptStatus (bit 0 a used
;;;;   buffer, bit 1 a configuration change); 064h InterruptACK; 070h Status;
;;;;   100h on the configuration space.
;;;;   Version 1 only (4.2.4): 028h GuestPageSize, 03Ch QueueAlign, 040h
;;;;   QueuePFN (the queue's page; the legacy layout of 2.7.2 aligned to
;;;;   QueueAlign; 0 stops the queue). The configuration space is in the
;;;;   guest's order (2.5.3) and the device has only the legacy interface.
;;;;   Version 2 only (4.2.2): 044h QueueReady, 080h-0A4h the three areas'
;;;;   addresses, 0ACh SHMSel with 0B0h-0BCh the region's length and base
;;;;   (1.2+; a region the device lacks reads length and base all ones),
;;;;   0C0h QueueReset (1.2+, RING_RESET; it reads 0, the reset being done at
;;;;   once), 0FCh ConfigGeneration. QueueReady 0 stops the queue (4.2.2.2).
;;;;
;;;; The control registers take 32-bit accesses only (4.2.2.2): a write of
;;;; another width is refused, said once, and ignored; a read gives the whole
;;;; word whatever its lanes. The configuration space takes any.
;;;; ADMIN_VQ is not on MMIO (4.2.5). A shared memory region's base is the
;;;; machine's (VIO-MMIO-SHM-BASE).

(in-package :dev.bus.virtio)

(defconstant +vio-mmio-magic+ #x74726976)

(defun vio-mmio-init (d version)
  "device D (its type's NAME-SETUP done) as a virtio-mmio block of VERSION 1 (legacy) or 2; reset"
  (declare (type vio d) (type u32 version))
  (let ((v (if (= version 1) 1 2)))
    (declare (type u32 v))
    (unless (= v version)
      (vio-refuse d +rf-setup+ "virtio-mmio version " (udec version) " does not exist (1 or 2): version 2"))
    (when (and (= v 2) (< (vo-rev d) 10))
      (vio-refuse d +rf-legacy+ "the 0.9.5 draft has only virtio-mmio version 1: version 1")
      (setq v 1))
    (setf (vo-transport d) +vio-mmio+ (vo-kind d) v
          (vo-legacy d) (if (= v 1) 1 0) (vo-modern d) (if (= v 2) 1 0)))
  (dotimes (k (vo-nshm d)) (setf (aref (vo-shm-off d) k) #xFFFFFFFFFFFFFFFF))
  (vio-offer-transport d)
  (vio-reset d)
  nil)

(defun vio-mmio-set-vendor (d vendor)
  "the VendorID register's value"
  (declare (type vio d) (type u32 vendor))
  (setf (vo-svid d) vendor)
  nil)

(defun vio-mmio-shm-base (d k base)
  "shared memory region K is at guest physical address BASE (the machine's map)"
  (declare (type vio d) (type u32 k) (type u64 base))
  (when (< k (vo-nshm d)) (setf (aref (vo-shm-off d) k) base))
  nil)

(defun mmio-irq-update (d)
  (declare (type vio d))
  (setf (vo-irq d) (if (= (logand (vo-isr d) 3) 0) 0 1))
  (vio-signal d)
  nil)

(defun mmio-shm (d)
  "the region SHMSel selects, or +VIO-SHMS+"
  (declare (type vio d))
  (let ((k +vio-shms+))
    (declare (type u32 k))
    (dotimes (i (vo-nshm d)) (when (= (aref (vo-shm-id d) i) (vo-shmsel d)) (setq k i)))
    k))

(defun mmio-shm-word (d v k)
  "word K of the 64-bit V, a length or a base of the region SHMSel selects: all ones when there is none"
  (declare (type vio d) (type u64 v) (type u32 k))
  (cond ((>= (mmio-shm d) (vo-nshm d)) #xFFFFFFFF)
        ((= k 0) (wrap 32 v))
        (t (wrap 32 (ash v -32)))))

(defun rev-12-p (d)
  "a modern block of 1.2 or later: SHMSel's registers and QueueReset are there"
  (declare (type vio d))
  (and (= (vo-kind d) 2) (>= (vo-rev d) 12)))

(defdevice mmio :size #x1000 :width 32 :order :le :lanes :both :state (vio d :declared t))

(defdevreg mmio magic               #x000 :access :ro :read +vio-mmio-magic+)
(defdevreg mmio version             #x004 :access :ro :read (vo-kind d))
(defdevreg mmio device-id           #x008 :access :ro :read (vo-id d))
(defdevreg mmio vendor-id           #x00C :access :ro :read (vo-svid d))
(defdevreg mmio device-features     #x010 :access :ro :read (vio-feature-word d (vo-dfsel d) (vo-legacy d)))
(defdevreg mmio device-features-sel #x014 :access :wo :place (vo-dfsel d))
(defdevreg mmio driver-features     #x020 :access :wo :keep 0 :write ((vio-driver-features d (vo-gfsel d) v (vo-legacy d))))
(defdevreg mmio driver-features-sel #x024 :access :wo :place (vo-gfsel d))
(defdevreg mmio guest-page-size     #x028 :access :wo :when (= (vo-kind d) 1) :place (vo-page d))
(defdevreg mmio queue-sel           #x030 :access :wo :place (vo-qsel d))
(defdevreg mmio queue-num-max       #x034 :access :ro :when (queue-p d) :read (of-queue vo-q-max))
(defdevreg mmio queue-num           #x038 :access :wo :keep 0 :when (queue-p d)
  :write ((when (vio-queue-size-ok-p d (vo-qsel d) v) (setf (of-queue vo-q-size) v))))
(defdevreg mmio queue-align         #x03C :access :wo :when (and (= (vo-kind d) 1) (queue-p d)) :place (of-queue vo-q-align))
(defdevreg mmio queue-pfn           #x040 :when (and (= (vo-kind d) 1) (queue-p d)) :keep 0 :read (of-queue vo-q-pfn)
  :write ((vio-queue-legacy d (vo-qsel d) (wrap 64 (* v (vo-page d))) (of-queue vo-q-align))
          (setf (of-queue vo-q-pfn) v)))
(defdevreg mmio queue-ready         #x044 :when (and (= (vo-kind d) 2) (queue-p d)) :keep 0 :read (of-queue vo-q-on)
  :write ((cond ((= v 0) (setf (of-queue vo-q-on) 0))
                ((= (of-queue vo-q-on) 0) (vio-queue-enable d (vo-qsel d)))
                (t nil))))
(defdevreg mmio queue-notify        #x050 :access :wo :keep 0
  :write ((setf (vo-ev d) (vio-notified d (if (vio-has d +vio-f-notification-data+) v (logand v #xFFFF))))))
(defdevreg mmio interrupt-status    #x060 :access :ro :read (logand (vo-isr d) 3))
(defdevreg mmio interrupt-ack       #x064 :access :wo :keep 0
  :write ((setf (vo-isr d) (logand (vo-isr d) (wrap 32 (lognot v)))) (mmio-irq-update d)))
(defdevreg mmio status              #x070 :keep 0 :read (vo-status d) :write ((vio-status-write d v)))
(defdevreg mmio queue-desc-low      #x080 :access :wo :when (and (= (vo-kind d) 2) (queue-p d))
  :place (ldb (byte 32 0) (of-queue vo-q-desc)))
(defdevreg mmio queue-desc-high     #x084 :access :wo :when (and (= (vo-kind d) 2) (queue-p d))
  :place (ldb (byte 32 32) (of-queue vo-q-desc)))
(defdevreg mmio queue-driver-low    #x090 :access :wo :when (and (= (vo-kind d) 2) (queue-p d))
  :place (ldb (byte 32 0) (of-queue vo-q-drv)))
(defdevreg mmio queue-driver-high   #x094 :access :wo :when (and (= (vo-kind d) 2) (queue-p d))
  :place (ldb (byte 32 32) (of-queue vo-q-drv)))
(defdevreg mmio queue-device-low    #x0A0 :access :wo :when (and (= (vo-kind d) 2) (queue-p d))
  :place (ldb (byte 32 0) (of-queue vo-q-dev)))
(defdevreg mmio queue-device-high   #x0A4 :access :wo :when (and (= (vo-kind d) 2) (queue-p d))
  :place (ldb (byte 32 32) (of-queue vo-q-dev)))
(defdevreg mmio shm-sel             #x0AC :access :wo :place (vo-shmsel d))
(defdevreg mmio shm-len             (#x0B0 :count 2 :stride 4) :access :ro :when (rev-12-p d)
  :read (mmio-shm-word d (aref (vo-shm-len d) (min (mmio-shm d) (- +vio-shms+ 1))) i))
(defdevreg mmio shm-base            (#x0B8 :count 2 :stride 4) :access :ro :when (rev-12-p d)
  :read (mmio-shm-word d (aref (vo-shm-off d) (min (mmio-shm d) (- +vio-shms+ 1))) i))
(defdevreg mmio queue-reset         #x0C0 :access :wo :keep 0 :when (and (rev-12-p d) (queue-p d))
  :write ((when (= v 1) (setf (vo-ev d) (vio-queue-reset d (vo-qsel d))))))
(defdevreg mmio config-generation   #x0FC :access :ro :when (= (vo-kind d) 2) :read (vo-gen d))
(defdevreg mmio config              (#x100 :count 960 :stride 4) :read-acts t :keep 0
  :read (cfg-lanes-read d 0 (* 4 i) mask (vo-legacy d))
  :write ((setf (vo-ev d) (cfg-lanes-write d 0 (* 4 i) v mask (vo-legacy d)))))

(define-device-access mmio :read vio-mmio-read)

(defun vio-mmio-write (d off v mask)
  "the word at byte OFF of the block written V in lanes MASK -> the event. Only the configuration space takes a part of a word"
  (declare (type vio d) (type u32 off v mask))
  (if (and (< (logand off #xFFF) #x100) (/= mask #xFFFFFFFF))
      (vio-refuse d +rf-width+ "the driver wrote register " (hex (logand off #xFFC) 3) " of virtio-mmio with lanes " (hex mask 8)
                  " ([VIRTIO13] 4.2.2.2: 32-bit accesses only): ignored")
      (mmio-write d off v mask))
  (vio-take-event d))

(defun mmio-signal (d bit)
  "a notification: InterruptStatus bit BIT, the line up ([VIRTIO13] 4.2.3.4)"
  (declare (type vio d) (type u32 bit))
  (setf (vo-isr d) (logior (vo-isr d) bit))
  (mmio-irq-update d))

(defun mmio-transport-reset (d)
  "InterruptStatus cleared ([VIRTIO13] 4.2.2.1), every queue's PFN and ready bit cleared (virtio.lisp); GuestPageSize
   kept (a driver may write it before it resets the device)"
  (declare (type vio d))
  (setf (vo-isr d) 0)
  (mmio-irq-update d))
