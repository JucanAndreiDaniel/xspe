;;;; pci.lisp - virtio over PCI: the legacy I/O BAR (0.9.5), the vendor capabilities (1.0+), MSI-X and INTx.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A virtio device as a PCI function ([VIRTIO13] 4.1, [VIRTIO095] 2), over
;;;; src/dev/bus/pci's type 0 header (cfg.lisp) and interrupts (irq.lisp).
;;;; Three kinds (VIO-PCI-INIT):
;;;;
;;;;   * +VIO-PCI-LEGACY+, a device of the 0.9.5 draft: vendor 1AF4h, its
;;;;     type's transitional device ID (0x1000 to 0x103F), revision 0, the
;;;;     subsystem ID its type's ID ([VIRTIO095] 2.1); the legacy header in
;;;;     I/O BAR 0 and no virtio capability.
;;;;   * +VIO-PCI-TRANSITIONAL+: the same IDs ([VIRTIO13] 4.1.2.3), BAR 0 as
;;;;     above, and the capabilities of a modern device.
;;;;   * +VIO-PCI-MODERN+: device ID 1040h + the type's ID, revision 1,
;;;;     subsystem ID 40h + the type's ID (4.1.2.1: "0x40 or higher"; the
;;;;     value is this description's choice), no I/O BAR.
;;;;
;;;; The legacy header ([VIRTIO13] 4.1.4.10, [VIRTIO095] 2.2.2, the offsets
;;;; of [LNXVIRTIO]'s virtio_pci.h): 0 device features 0:31, 4 driver
;;;; features 0:31, 8 the queue's address / 4096, 12 the queue's size (its
;;;; maximum: no negotiation), 14 queue select, 16 queue notify, 18 device
;;;; status, 19 ISR status (read clears it); with MSI-X enabled 20 the
;;;; configuration vector and 22 the queue's vector; then the device's
;;;; configuration space in the guest's order, at 24 with MSI-X enabled, else
;;;; at 20. The queue's layout is the legacy one with an alignment of 4096
;;;; (4.1.5.1.3.1); address 0 stops the queue *(the 0.9.5 draft says
;;;; nothing; this is MMIO's rule, [VIRTIO13] 4.2.4, read for PCI)*. The I/O
;;;; BAR is the power of 2 that holds 24 bytes and the space (32 at least).
;;;;
;;;; The modern layout, in 64-bit memory BAR 4 of 16 KiB *(the places are
;;;; this description's; [VIRTIO13] 4.1.4 lets the device choose)*: the
;;;; common configuration at 0 (4.1.4.3: 38h bytes in 1.0 and 1.1,
;;;; queue_notify_data and queue_reset to 3Ch in 1.2, admin_queue_index
;;;; and admin_queue_num to 40h in 1.3), the ISR at 1000h, the device's
;;;; configuration at 2000h, the notifications at 3000h with a
;;;; notify_off_multiplier of 4 and queue_notify_off the queue's index
;;;; (4.1.4.4: a power of 2 that is a multiple of 4, as NOTIFICATION_DATA
;;;; needs). Their capabilities ([VIRTIO13] 4.1.4, cap_vndr 09h) follow the
;;;; MSI-X capability at 40h: COMMON_CFG, NOTIFY_CFG, ISR_CFG, DEVICE_CFG
;;;; (when the type has a space), PCI_CFG (4.1.4.9: its bar, offset and
;;;; length written by the driver, its data a window of 1, 2 or 4 bytes
;;;; into BAR 0 or 4), SHARED_MEMORY_CFG for each region (1.2+, 4.1.4.7: a
;;;; virtio_pci_cap64 into 64-bit BAR 2, the regions one after the other at
;;;; 4 KiB multiples), VENDOR_CFG when the device has a vendor ID for it
;;;; (1.3, 4.1.4.8).
;;;;
;;;; MSI-X: the table at BAR 1 offset 0 and the PBA at 800h, one vector for
;;;; each queue and one for the configuration, 32 at most (src/dev/bus/pci).
;;;; config_msix_vector and queue_msix_vector map events to vectors
;;;; (4.1.5.1.2); a vector past the table reads back NO_VECTOR (the mapping
;;;; failed). A used buffer notification: with MSI-X enabled the queue's
;;;; vector's message unless NO_VECTOR; else ISR bit 0 and INTA#
;;;; (4.1.5.3). A configuration change: ISR bit 1 always (4.1.4.5.1), and the
;;;; configuration vector's message with MSI-X enabled, else INTA#
;;;; (4.1.5.4). INTA# is the OR of the ISR's bits, STS.IS too (4.1.4.5.1).
;;;;
;;;; The machine decodes the function's BARs (PCI-CFG-BAR-BASE) and calls
;;;; VIO-PCI-READ and VIO-PCI-WRITE with the BAR's number and the offset;
;;;; the configuration space through VIO-PCI-CFG-READ and VIO-PCI-CFG-WRITE.
;;;; Accesses are aligned words with byte lanes, as src/dev/dev's; a read's
;;;; lanes matter for the ISR, which only a read of its byte clears.

(in-package :dev.bus.virtio)

(defconstant +vio-pci-legacy+ 0)
(defconstant +vio-pci-transitional+ 1)
(defconstant +vio-pci-modern+ 2)

(defconstant +pci-cap-msix+ #x40)
(defconstant +pci-caps+ #x4C)
(defconstant +bar-modern-size+ #x4000)
(defconstant +reg-isr+ #x1000)
(defconstant +reg-device+ #x2000)
(defconstant +reg-notify+ #x3000)
(defconstant +notify-mult+ 4)

;;; ---- the configuration space --------------------------------------------------------------

(defun pci-common-len (d)
  "the common configuration's length by revision ([VIRTIO13] 4.1.4.3)"
  (declare (type vio d))
  (cond ((>= (vo-rev d) 13) #x40) ((>= (vo-rev d) 12) #x3C) (t #x38)))

(defun put-cap (d at prev len type bar off size)
  "a virtio capability of LEN bytes at AT: TYPE, BAR, OFF, SIZE; linked from the capability at PREV (0: none)"
  (declare (type vio d) (type u32 at prev len type bar off size))
  (let ((c (vo-pcfg d)))
    (declare (type pci-cfg c))
    (pci-cfg-set c at (logior 9 (ash len 16) (ash type 24)) 0)
    (pci-cfg-set c (+ at 4) bar 0)
    (pci-cfg-set c (+ at 8) off 0)
    (pci-cfg-set c (+ at 12) size 0)
    (unless (= prev 0)
      (pci-cfg-set c prev (logior (logand (pci-cfg-word c (ash prev -2)) #xFFFF00FF) (ash at 8)) 0)))
  nil)

(defun pci-build (d)
  "the function's configuration header, BARs and capabilities"
  (declare (type vio d))
  (let* ((c (vo-pcfg d)) (kind (vo-kind d)) (id (vo-id d))
         (modern-only (= kind +vio-pci-modern+))
         (p +pci-caps+) (prev 0))
    (declare (type pci-cfg c) (type u32 kind id p prev))
    (pci-cfg-init c #x1AF4 (if modern-only (+ #x1040 id) (vo-tid d)) (if modern-only 1 0) (vo-pclass d)
                  (if (= (vo-legacy d) 1) #x407 #x406))
    (pci-cfg-subsystem c (vo-svid d) (if modern-only (if (= (vo-sid d) 0) (+ #x40 id) (vo-sid d)) id))
    (pci-cfg-pin c 1)
    (when (= (vo-legacy d) 1) (pci-cfg-bar c 0 +pci-bar-io+ (vo-iosize d)))
    (pci-cfg-bar c 1 +pci-bar-mem32+ #x1000)
    (pci-irq-setup (vo-pirq d) (vo-nvec d) 1 #x801 0)
    (pci-irq-reset (vo-pirq d))
    (pci-cfg-cap c +pci-cap-msix+)
    (setf (vo-cap-first d) 0 (vo-cap-pcicfg d) 0)
    (when (= (vo-modern d) 1)
      (pci-cfg-bar c 4 +pci-bar-mem64+ +bar-modern-size+)
      (setf (vo-cap-first d) p)
      (put-cap d p prev 16 1 4 0 (pci-common-len d))
      (setq prev p p (+ p 16))
      (put-cap d p prev 20 2 4 +reg-notify+ (max 4 (* +notify-mult+ (vo-nq d))))
      (pci-cfg-set c (+ p 16) +notify-mult+ 0)
      (setq prev p p (+ p 20))
      (put-cap d p prev 16 3 4 +reg-isr+ 4)
      (setq prev p p (+ p 16))
      (when (> (vo-cfg-size d) 0)
        (put-cap d p prev 16 4 4 +reg-device+ (vo-cfg-size d))
        (setq prev p p (+ p 16)))
      ;; PCI_CFG: bar (byte 4), offset and length written by the driver, its data the window
      (put-cap d p prev 20 5 0 0 0)
      (pci-cfg-set c (+ p 4) 0 #xFF)
      (pci-cfg-set c (+ p 8) 0 #xFFFFFFFF)
      (pci-cfg-set c (+ p 12) 0 #xFFFFFFFF)
      (setf (vo-cap-pcicfg d) p)
      (setq prev p p (+ p 20))
      (when (and (>= (vo-rev d) 12) (> (vo-nshm d) 0))
        (let ((off 0))
          (declare (type u64 off))
          (dotimes (k (vo-nshm d))
            (setf (aref (vo-shm-off d) k) off)
            (put-cap d p prev 24 8 2 (wrap 32 off) (wrap 32 (aref (vo-shm-len d) k)))
            (pci-cfg-set c (+ p 4) (logior 2 (ash (logand (aref (vo-shm-id d) k) #xFF) 8)) 0)
            (pci-cfg-set c (+ p 16) (wrap 32 (ash off -32)) 0)
            (pci-cfg-set c (+ p 20) (wrap 32 (ash (aref (vo-shm-len d) k) -32)) 0)
            (setq prev p p (+ p 24)
                  off (wrap 64 (logand (+ off (aref (vo-shm-len d) k) #xFFF) (lognot #xFFF)))))
          (let ((size #x1000))
            (declare (type u64 size))
            (loop while (< size off) do (setq size (wrap 64 (ash size 1))))
            (pci-cfg-bar c 2 +pci-bar-mem64+ size))))
      (when (and (>= (vo-rev d) 13) (/= (vo-vendor-cap d) 0))
        (pci-cfg-set c p (logior 9 (ash 8 16) (ash 9 24)) 0)
        (pci-cfg-set c (+ p 4) (logand (vo-vendor-cap d) #xFFFF) 0)
        (pci-cfg-set c prev (logior (logand (pci-cfg-word c (ash prev -2)) #xFFFF00FF) (ash p 8)) 0))))
  nil)

(defun vio-pci-init (d kind)
  "device D (its type's NAME-SETUP done) as a PCI function of KIND: +VIO-PCI-LEGACY+, +VIO-PCI-TRANSITIONAL+ or
   +VIO-PCI-MODERN+; reset"
  (declare (type vio d) (type u32 kind))
  (let ((k kind))
    (declare (type u32 k))
    (when (and (/= k +vio-pci-modern+) (= (vo-tid d) 0))
      (vio-refuse d +rf-legacy+ "its type has no transitional PCI device ID ([VIRTIO13] 4.1.2.1): no legacy"
                  " interface, a modern device")
      (setq k +vio-pci-modern+))
    (when (and (/= k +vio-pci-legacy+) (< (vo-rev d) 10))
      (vio-refuse d +rf-legacy+ "the 0.9.5 draft has no modern interface: a legacy device")
      (setq k +vio-pci-legacy+))
    (setf (vo-transport d) +vio-pci+ (vo-kind d) k
          (vo-legacy d) (if (= k +vio-pci-modern+) 0 1)
          (vo-modern d) (if (= k +vio-pci-legacy+) 0 1)
          (vo-nvec d) (min 32 (+ (vo-nq d) 1))))
  (let ((size 32))
    (declare (type u32 size))
    (loop while (< size (+ 24 (vo-cfg-size d))) do (setq size (ash size 1)))
    (setf (vo-iosize d) size))
  (vio-offer-transport d)
  (setf (vo-pcicfg-data d) 0)
  (pci-build d)
  (vio-reset d)
  nil)

(defun vio-pci-set-vendor-cap (d vendor)
  "a VENDOR_CFG capability of VENDOR (1.3+, not 1AF4h: [VIRTIO13] 4.1.4.8.1); call before VIO-PCI-INIT"
  (declare (type vio d) (type u32 vendor))
  (if (= vendor #x1AF4)
      (vio-refuse d +rf-setup+ "a VENDOR_CFG capability may not have vendor ID 1AF4h: none")
      (setf (vo-vendor-cap d) (logand vendor #xFFFF)))
  nil)

(defun vio-pci-cfg (d) "the function's configuration header (src/dev/bus/pci)" (declare (type vio d)) (vo-pcfg d))
(defun vio-pci-irq (d) "its interrupts (src/dev/bus/pci)" (declare (type vio d)) (vo-pirq d))

(defun vio-pci-set-source (d rid)
  "the function's requester ID: bus << 8 | device << 3 | function"
  (declare (type vio d) (type u32 rid))
  (pci-irq-set-source (vo-pirq d) rid))

(defun vio-pci-shm-offset (d k)
  "shared memory region K's offset in BAR 2"
  (declare (type vio d) (type u32 k))
  (if (< k (vo-nshm d)) (aref (vo-shm-off d) k) 0))

;;; ---- interrupts --------------------------------------------------------------------------

(defun pci-irq-update (d)
  "INTA# from the ISR while MSI-X is off; STS.IS; the machine told"
  (declare (type vio d))
  (let ((q (vo-pirq d)))
    (declare (type pci-irq q))
    (unless (pci-irq-msix-enabled-p q)
      (pci-irq-levels q (if (= (logand (vo-isr d) 3) 0) 0 1)))
    (pci-cfg-int-status (vo-pcfg d) (pci-irq-status q)))
  (vio-signal d)
  nil)

(defun vio-pci-signal (d vec bit)
  "a notification: BIT 1 a used buffer (on vector VEC), 2 a configuration change ([VIRTIO13] 4.1.5.3, 4.1.5.4)"
  (declare (type vio d) (type u32 vec bit))
  (if (pci-irq-msix-enabled-p (vo-pirq d))
      (progn (when (= bit 2) (setf (vo-isr d) (logior (vo-isr d) 2)))
             (unless (= vec +vio-no-vector+) (pci-irq-pulse (vo-pirq d) vec)))
      (setf (vo-isr d) (logior (vo-isr d) bit)))
  (pci-irq-update d))

(defun isr-take (d mask)
  "the ISR's byte read: its bits, cleared, INTA# down ([VIRTIO13] 4.1.4.5)"
  (declare (type vio d) (type u32 mask))
  (let ((v (logand (vo-isr d) #xFF)))
    (declare (type u32 v))
    (unless (= mask 0)
      (setf (vo-isr d) 0)
      (pci-irq-update d))
    v))

(defun pci-vector (d v)
  "an MSI-X vector the driver maps an event to: past the table, NO_VECTOR (the mapping failed, 4.1.5.1.2.1)"
  (declare (type vio d) (type u32 v))
  (if (or (= v +vio-no-vector+) (< v (vo-nvec d)))
      v
      (progn (vio-refuse d +rf-vector+ "the driver mapped an event to MSI-X vector " (udec v) ", past the "
                         (udec (vo-nvec d)) " of the table: NO_VECTOR")
             +vio-no-vector+)))

;;; ---- what the registers of the transports share ------------------------------------------------

(defun queue-p (d) "queue_select names a queue that the device has" (declare (type vio d)) (< (vo-qsel d) (vo-nq d)))

(defmacro of-queue (slot)
  "the selected queue's element of SLOT"
  `(aref (,slot d) (vo-qsel d)))

(defmacro half (old low v mask)
  "the 16-bit register OLD, at bit LOW of its word, after a write of V in lanes MASK"
  `(dev-merge ,old (ldb (byte 16 ,low) ,v) (ldb (byte 16 ,low) ,mask)))

(defun driver-word (d)
  "the word of the driver's features that driver_feature_select names"
  (declare (type vio d))
  (if (< (vo-gfsel d) +vio-fwords+) (aref (vo-drv d) (vo-gfsel d)) 0))

(defun cfg-lanes-read (d base o mask legacy)
  "the configuration space's bytes in the lanes MASK of the word at O, the space starting at BASE"
  (declare (type vio d) (type u32 base o mask legacy))
  (let ((v 0) (touched 0))
    (declare (type u32 v touched))
    (dotimes (k 4)
      (when (and (/= (logand mask (ash #xFF (* 8 k))) 0) (>= (+ o k) base))
        (when (= touched 0) (vio-cfg-touch d) (setq touched 1))
        (setq v (logior v (ash (vio-cfg-read8 d (- (+ o k) base) legacy) (* 8 k))))))
    v))

(defun cfg-lanes-write (d base o v mask legacy)
  "-> +VIO-EV-CONFIG+ when a byte was kept"
  (declare (type vio d) (type u32 base o v mask legacy))
  (let ((n 0))
    (declare (type u32 n))
    (dotimes (k 4)
      (when (and (/= (logand mask (ash #xFF (* 8 k))) 0) (>= (+ o k) base))
        (setq n (+ n (vio-cfg-write8 d (- (+ o k) base) (logand (ash v (- (* 8 k))) #xFF) legacy)))))
    (if (> n 0) +vio-ev-config+ +vio-ev-none+)))

;;; ---- the modern registers (BAR 4) ----------------------------------------------------------------
;;; A write's event is left in VO-EV, as a status write's (VIO-TAKE-EVENT)

(defdevice modern :size #x4000 :width 32 :order :le :lanes :both :state (vio d :declared t))

(defdevreg modern device-feature-select #x00 :place (vo-dfsel d))
(defdevreg modern device-feature #x04 :access :ro :read (vio-feature-word d (vo-dfsel d) 0))
(defdevreg modern driver-feature-select #x08 :place (vo-gfsel d))
(defdevreg modern driver-feature #x0C :keep 0 :read (driver-word d)
  :write ((vio-driver-features d (vo-gfsel d) (dev-merge (driver-word d) v mask) 0)))
;; config_msix_vector, num_queues
(defdevreg modern config-vector #x10 :keep 0 :read (logior (vo-cfg-vec d) (ash (vo-nq d) 16))
  :write ((when (logtest mask #xFFFF) (setf (vo-cfg-vec d) (pci-vector d (half (vo-cfg-vec d) 0 v mask))))))
;; device_status, config_generation, queue_select. A reset by the status leaves the queue written beside it
(defdevreg modern status #x14 :keep 0 :read (logior (vo-status d) (ash (logand (vo-gen d) #xFF) 8) (ash (vo-qsel d) 16))
  :write ((let ((queue (half (vo-qsel d) 16 v mask)))
            (declare (type u32 queue))
            (when (logtest mask #xFF) (vio-status-write d (logand v #xFF)))
            (when (logtest mask #xFFFF0000) (setf (vo-qsel d) queue)))))
;; queue_size, queue_msix_vector
(defdevreg modern queue-size #x18 :when (queue-p d) :keep 0 :read (logior (of-queue vo-q-size) (ash (of-queue vo-q-vec) 16))
  :write ((when (and (logtest mask #xFFFF) (vio-queue-size-ok-p d (vo-qsel d) (half (of-queue vo-q-size) 0 v mask)))
            (setf (of-queue vo-q-size) (half (of-queue vo-q-size) 0 v mask)))
          (when (logtest mask #xFFFF0000) (setf (of-queue vo-q-vec) (pci-vector d (half (of-queue vo-q-vec) 16 v mask))))))
(defdevreg modern no-queue-size #x18 :access :ro :read (ash +vio-no-vector+ 16))
;; queue_enable, queue_notify_off (the index)
(defdevreg modern queue-enable #x1C :when (queue-p d) :keep 0 :read (logior (of-queue vo-q-on) (ash (vo-qsel d) 16))
  :write ((when (logtest mask #xFFFF)
            (if (= (half (of-queue vo-q-on) 0 v mask) 1)
                (when (= (of-queue vo-q-on) 0) (vio-queue-enable d (vo-qsel d)))
                (vio-refuse d +rf-qenable+ "the driver wrote " (udec (half (of-queue vo-q-on) 0 v mask)) 
                            " to queue_enable of queue " (udec (vo-qsel d)) " ([VIRTIO13] 4.1.4.3.2: only 1): ignored")))))
(defdevreg modern queue-desc-low    #x20 :when (queue-p d) :place (ldb (byte 32 0) (of-queue vo-q-desc)))
(defdevreg modern queue-desc-high   #x24 :when (queue-p d) :place (ldb (byte 32 32) (of-queue vo-q-desc)))
(defdevreg modern queue-driver-low  #x28 :when (queue-p d) :place (ldb (byte 32 0) (of-queue vo-q-drv)))
(defdevreg modern queue-driver-high #x2C :when (queue-p d) :place (ldb (byte 32 32) (of-queue vo-q-drv)))
(defdevreg modern queue-device-low  #x30 :when (queue-p d) :place (ldb (byte 32 0) (of-queue vo-q-dev)))
(defdevreg modern queue-device-high #x34 :when (queue-p d) :place (ldb (byte 32 32) (of-queue vo-q-dev)))
;; queue_notif_config_data: the index; queue_reset: 0 (done at once). Not in 1.0 and 1.1 (PCI-COMMON-LEN). At 3Ch
;; admin_queue_index and admin_queue_num read 0 (no ADMIN_VQ)
(defdevreg modern queue-reset #x38 :when (and (queue-p d) (> (pci-common-len d) #x38)) :keep 0 :read (vo-qsel d)
  :write ((when (logbitp 16 v) (setf (vo-ev d) (vio-queue-reset d (vo-qsel d))))))
;; the capabilities say where these are: +REG-ISR+, +REG-DEVICE+, +REG-NOTIFY+
(defdevreg modern isr #x1000 :access :ro :read-acts t :read (isr-take d (logand mask #xFF)))
(defdevreg modern device (#x2000 :count 1024 :stride 4) :read-acts t :keep 0 :read (cfg-lanes-read d 0 (* 4 i) mask 0)
  :write ((setf (vo-ev d) (cfg-lanes-write d 0 (* 4 i) v mask 0))))
(defdevreg modern notify (#x3000 :count 1024 :stride 4) :access :wo :keep 0
  :write ((setf (vo-ev d) (vio-notified d (if (vio-has d +vio-f-notification-data+) v (logand v #xFFFF))))))

(define-device-access modern)

;;; ---- the legacy header and the space after it (I/O BAR 0) -----------------------------------------

(defun legacy-hdr (d)
  "the legacy header's length: 24 with MSI-X enabled, else 20 ([VIRTIO13] 4.1.4.10)"
  (declare (type vio d))
  (if (pci-irq-msix-enabled-p (vo-pirq d)) 24 20))

(defdevice legacy :size #x200 :width 32 :order :le :lanes :both :state (vio d :declared t)
  :rest (cfg-lanes-read d (legacy-hdr d) off mask 1)
  :rest-write ((setf (vo-ev d) (cfg-lanes-write d (legacy-hdr d) off v mask 1))))

(defdevreg legacy device-features 0 :access :ro :read (vio-feature-word d 0 1))
(defdevreg legacy driver-features 4 :keep 0 :read (aref (vo-drv d) 0)
  :write ((vio-driver-features d 0 (dev-merge (aref (vo-drv d) 0) v mask) 1)))
(defdevreg legacy queue-address 8 :when (queue-p d) :place (of-queue vo-q-pfn)
  :write ((setf (of-queue vo-q-size) (of-queue vo-q-max))
          (vio-queue-legacy d (vo-qsel d) (wrap 64 (ash v 12)) 4096)))
(defdevreg legacy no-queue-address 8 :access :ro :read 0)
;; the queue's size, queue select
(defdevreg legacy queue-size 12 :keep 0 :read (logior (if (queue-p d) (of-queue vo-q-max) 0) (ash (vo-qsel d) 16))
  :write ((when (logtest mask #xFFFF0000) (setf (vo-qsel d) (ash v -16)))))
;; queue notify, device status, ISR status (a read of its byte clears it). Of two events the status's is told
(defdevreg legacy status 16 :read-acts t
  :keep 0 :read (logior (ash (vo-status d) 16) (ash (isr-take d (ash mask -24)) 24))
  :write ((when (logtest mask #xFFFF) (setf (vo-ev d) (vio-notified d (logand v #xFFFF))))
          (when (logtest mask #xFF0000)
            (let ((notified (vo-ev d)))
              (declare (type u32 notified))
              (vio-status-write d (logand (ash v -16) #xFF))
              (when (= (vo-ev d) +vio-ev-none+) (setf (vo-ev d) notified))))))
;; the configuration vector, the queue's vector
(defdevreg legacy vectors 20 :when (= (legacy-hdr d) 24)
  :keep 0 :read (logior (vo-cfg-vec d) (ash (if (queue-p d) (of-queue vo-q-vec) +vio-no-vector+) 16))
  :write ((when (logtest mask #xFFFF) (setf (vo-cfg-vec d) (pci-vector d (logand v #xFFFF))))
          (when (and (queue-p d) (logtest mask #xFFFF0000)) (setf (of-queue vo-q-vec) (pci-vector d (ash v -16))))))

(define-device-access legacy)

;;; ---- the BARs ----------------------------------------------------------------------------

(defun vio-pci-read (d bar off mask)
  "the word at byte OFF of BAR (0 the legacy I/O BAR, 1 MSI-X, 4 the modern registers), lanes MASK read"
  (declare (type vio d) (type u32 bar off mask))
  (let ((o (logand off #xFFFFFFFC)))
    (declare (type u32 o))
    (cond ((and (= bar 0) (= (vo-legacy d) 1) (< o (vo-iosize d))) (legacy-read d o mask))
          ((and (= bar 1) (< o #x1000))
           (if (< o #x800) (pci-irq-table-read (vo-pirq d) o) (pci-irq-pba-read (vo-pirq d) (- o #x800))))
          ((and (= bar 4) (= (vo-modern d) 1) (< o +bar-modern-size+)) (modern-read d o mask))
          (t 0))))

(defun vio-pci-write (d bar off v mask)
  "the word at byte OFF of BAR written V in lanes MASK -> the event"
  (declare (type vio d) (type u32 bar off v mask))
  (let ((o (logand off #xFFFFFFFC)))
    (declare (type u32 o))
    (cond ((and (= bar 0) (= (vo-legacy d) 1) (< o (vo-iosize d)))
           (legacy-write d o v mask)
           (vio-take-event d))
          ((and (= bar 1) (< o #x800))
           (pci-irq-table-write (vo-pirq d) o v mask)
           (pci-irq-update d)
           +vio-ev-none+)
          ((and (= bar 4) (= (vo-modern d) 1) (< o +bar-modern-size+))
           (modern-write d o v mask)
           (vio-take-event d))
          (t +vio-ev-none+))))

;;; ---- the configuration space's accesses ---------------------------------------------------

(defun pcicfg-window (d)
  "the PCI_CFG window's BAR, offset and length -> T when it is one VIO-PCI-READ answers ([VIRTIO13] 4.1.4.9.2)"
  (declare (type vio d))
  (let* ((p (vo-cap-pcicfg d)) (c (vo-pcfg d))
         (bar (logand (pci-cfg-word c (ash (+ p 4) -2)) #xFF))
         (off (pci-cfg-word c (ash (+ p 8) -2))) (len (pci-cfg-word c (ash (+ p 12) -2))))
    (declare (type u32 p bar off len))
    (if (and (or (= len 1) (= len 2) (= len 4)) (= (mod off len) 0)
             (or (and (= bar 0) (= (vo-legacy d) 1) (< off (vo-iosize d)))
                 (and (= bar 4) (< off +bar-modern-size+))))
        t
        (progn (vio-refuse d +rf-pcicfg+ "the PCI_CFG window (BAR " (udec bar) ", offset " (hex off 8) ", length "
                           (udec len) ") is not an aligned access of 1, 2 or 4 bytes to BAR 0 or 4: no access")
               nil))))

(defun pcicfg-lanes (d)
  (declare (type vio d))
  (let* ((c (vo-pcfg d)) (p (vo-cap-pcicfg d)) (len (pci-cfg-word c (ash (+ p 12) -2))))
    (declare (type u32 p len))
    (cond ((= len 1) #xFF) ((= len 2) #xFFFF) (t #xFFFFFFFF))))

;; The PCI_CFG capability ([VIRTIO13] 4.1.4.9) lies where PCI-BUILD puts it: the config space gives its base, and its data
;; word at 10h is the window that its BAR, offset and length name
(defun pcicfg-data (d)
  "the window's word, its bytes in the low lanes"
  (declare (type vio d))
  (if (pcicfg-window d)
      (let* ((c (vo-pcfg d)) (p (vo-cap-pcicfg d)) (bar (logand (pci-cfg-word c (ash (+ p 4) -2)) #xFF))
             (a (pci-cfg-word c (ash (+ p 8) -2))) (sh (* 8 (logand a 3))) (m (pcicfg-lanes d)))
        (declare (type u32 p bar a sh m))
        (logand (ash (vio-pci-read d bar a (wrap 32 (ash m sh))) (- sh)) m))
      0))

(defun pcicfg-data-written (d v)
  "the window's word written V: the event is left in VO-EV, none when the window is refused"
  (declare (type vio d) (type u32 v))
  (setf (vo-ev d)
        (if (pcicfg-window d)
            (let* ((c (vo-pcfg d)) (p (vo-cap-pcicfg d)) (bar (logand (pci-cfg-word c (ash (+ p 4) -2)) #xFF))
                   (a (pci-cfg-word c (ash (+ p 8) -2))) (sh (* 8 (logand a 3))) (m (pcicfg-lanes d)))
              (declare (type u32 p bar a sh m))
              (vio-pci-write d bar a (wrap 32 (ash (logand v m) sh)) (wrap 32 (ash m sh))))
            +vio-ev-none+))
  nil)

(defdevice pcicfg :size #x20 :width 32 :order :le :lanes t :state (vio d :declared t))
;; pci_cfg_data[4] holds the 4-byte config space data window so narrow writes preserve prior bytes ([VIRTIO13] 4.1.4.9)
(defdevreg pcicfg data #x10 :place (vo-pcicfg-data d) :read (pcicfg-data d) :read-acts t :write ((pcicfg-data-written d v)))
(define-device-access pcicfg)

(defun vio-pci-cfg-read (d off)
  "the configuration word at byte OFF"
  (declare (type vio d) (type u32 off))
  (let ((o (logand off #xFFC)) (p (vo-cap-pcicfg d)))
    (declare (type u32 o p))
    (cond ((and (>= o +pci-cap-msix+) (< o +pci-caps+))
           (pci-irq-msix-read (vo-pirq d) (- o +pci-cap-msix+) (vo-cap-first d)))
          ((and (/= p 0) (= o (+ p 16))) (pcicfg-read d (- o p)))
          (t (pci-cfg-read (vo-pcfg d) o)))))

(defun vio-pci-cfg-write (d off v mask)
  "the configuration word at byte OFF written V in lanes MASK -> the event (a PCI_CFG window's write)"
  (declare (type vio d) (type u32 off v mask))
  (let ((o (logand off #xFFC)) (p (vo-cap-pcicfg d)) (ev +vio-ev-none+))
    (declare (type u32 o p ev))
    (cond ((and (>= o +pci-cap-msix+) (< o +pci-caps+))
           (pci-irq-msix-write (vo-pirq d) (- o +pci-cap-msix+) v mask)
           (pci-irq-update d))
          ((and (/= p 0) (= o (+ p 16)))
           (pcicfg-write d (- o p) v mask)
           (setq ev (vio-take-event d)))
          (t (pci-cfg-write (vo-pcfg d) o v mask)
             (when (= o 4)
               (pci-irq-command (vo-pirq d) (pci-cfg-cmd (vo-pcfg d)))
               (pci-irq-update d))))
    ev))

(defun pci-transport-reset (d)
  "the virtio reset's part of the function: the ISR cleared (the PCI header and MSI-X are the function's own)"
  (declare (type vio d))
  (setf (vo-isr d) 0)
  (pci-irq-update d))
