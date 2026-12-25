;;;; virtblk.lisp - VirtIO block device (device ID 2) over dev.bus.virtio and dev.storage.blk.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [VIRTIO12] Section 5.2 (Block Device) and [VIRTIO13] Section 5.2:
;;;;   - Device ID 2 (+VIO-ID-BLK+), PCI class 010000h (mass storage SCSI/block).
;;;;   - Configuration space (5.2.4, 60 bytes):
;;;;       0  capacity (u64, 512-byte sectors)
;;;;       8  size_max (u32)
;;;;      12  seg_max (u32)
;;;;      16  geometry: cylinders (u16), heads (u8), sectors (u8)
;;;;      20  blk_size (u32)
;;;;      24  topology: physical_block_exp (u8), alignment_offset (u8),
;;;;          min_io_size (u16), opt_io_size (u32)
;;;;      32  writeback (u8, RW when CONFIG_WCE)
;;;;      34  num_queues (u16)
;;;;      36  max_discard_sectors (u32), max_discard_seg (u32),
;;;;          discard_sector_alignment (u32)
;;;;      48  max_write_zeroes_sectors (u32), max_write_zeroes_seg (u32),
;;;;          write_zeroes_may_unmap (u8)
;;;;   - Request header (16 bytes readable): type (u32), reserved (u32), sector (u64).
;;;;     Request types (5.2.6): IN (0), OUT (1), FLUSH (4), GET_ID (8),
;;;;     DISCARD (11), WRITE_ZEROES (13). Trailing 1-byte status: OK (0),
;;;;     IOERR (1), UNSUPP (2).

(in-package :dev.storage.virtblk)

;; Request types ([VIRTIO12] 5.2.6)
(defconstant +vblk-t-in+ 0)
(defconstant +vblk-t-out+ 1)
(defconstant +vblk-t-flush+ 4)
(defconstant +vblk-t-get-id+ 8)
(defconstant +vblk-t-discard+ 11)
(defconstant +vblk-t-write-zeroes+ 13)

;; Request status bytes ([VIRTIO12] 5.2.6)
(defconstant +vblk-s-ok+ 0)
(defconstant +vblk-s-ioerr+ 1)
(defconstant +vblk-s-unsupp+ 2)

;; Limits
(defconstant +vblk-sector+ 512)
(defconstant +vblk-max-sectors+ 2048)       ; 1 MiB per single request cap
(defconstant +vblk-id-len+ 20)

;; Refusal bits (above virtio core's 0..20)
(defconstant +rf-vblk-type+ 24)
(defconstant +rf-vblk-len+ 25)

(defvirtio vblk-vio :type :blk :class #x010000 :queues 1 :queue-size 128 :in-order t
  :features ((size-max 1 :since 9)
             (seg-max 2 :since 9)
             (geometry 4 :since 9)
             (ro 5 :since 9)
             (blk-size 6 :since 9)
             (flush 9 :since 9)
             (topology 10 :since 10)
             (config-wce 11 :since 10)
             (mq 12 :since 12)
             (discard 13 :since 11)
             (write-zeroes 14 :since 11)
             (lifetime 15 :since 12)
             (secure-erase 16 :since 12))
  :offer (size-max seg-max geometry blk-size flush topology config-wce discard write-zeroes)
  :config ((capacity 0 8 :init 0)
           (size-max 8 4 :init #x100000)
           (seg-max 12 4 :init 126)
           (cylinders 16 2 :init 0)
           (heads 18 1 :init 16)
           (sectors 19 1 :init 63)
           (blk-size 20 4 :init 512)
           (phys-exp 24 1 :init 0)
           (align-off 25 1 :init 0)
           (min-io 26 2 :init 1)
           (opt-io 28 4 :init 1)
           (writeback 32 1 :rw t :init 1)
           (num-queues 34 2 :init 1)
           (max-discard-sec 36 4 :init 2048)
           (max-discard-seg 40 4 :init 16)
           (discard-align 44 4 :init 1)
           (max-wz-sec 48 4 :init 2048)
           (max-wz-seg 52 4 :init 16)
           (wz-unmap 56 1 :init 1)))

(defstruct (virtblk (:include vio))
  (medium (make-blk) :type blk)
  (capacity 0 :type u64)                    ; 512-byte sectors
  (ro 0 :type u8)
  (serial (make-array 20 :element-type 'u8 :initial-element 0) :type (simple-array u8 (20)))
  (serial-len 0 :type u32)
  (stage-ea 0 :type u32)
  (io-ops 0 :type u64))

(defun virtblk-ensure-stage (b)
  (declare (type virtblk b))
  (when (= (virtblk-stage-ea b) 0)
    (setf (virtblk-stage-ea b) (stage-alloc +vblk-sector+)))
  (virtblk-stage-ea b))

(defun virtblk-sync-config (b)
  (declare (type virtblk b))
  (let* ((cap (virtblk-capacity b))
         (cyls (min #xFFFF (floor cap (* 16 63)))))
    (declare (type u64 cap cyls))
    (vblk-vio-cfg-set-capacity b cap)
    (vblk-vio-cfg-set-cylinders b cyls)
    (vblk-vio-cfg-set-blk-size b +vblk-sector+))
  nil)

(defun virtblk-setup (b rev)
  "Initialise VirtIO block device B for specification revision REV (9..13)."
  (declare (type virtblk b) (type u32 rev))
  (vblk-vio-setup b rev)
  (setf (virtblk-capacity b) 0 (virtblk-ro b) 0 (virtblk-serial-len b) 0 (virtblk-io-ops b) 0)
  (dotimes (i +vblk-id-len+) (setf (aref (virtblk-serial b) i) 0))
  ;; Default serial "XSPE-VIRTBLK"
  (setf (aref (virtblk-serial b) 0) 88 (aref (virtblk-serial b) 1) 83
        (aref (virtblk-serial b) 2) 80 (aref (virtblk-serial b) 3) 69
        (aref (virtblk-serial b) 4) 45 (aref (virtblk-serial b) 5) 86
        (aref (virtblk-serial b) 6) 66 (aref (virtblk-serial b) 7) 76
        (aref (virtblk-serial b) 8) 75 (virtblk-serial-len b) 9)
  (virtblk-sync-config b)
  nil)

(defun virtblk-reset (b)
  (declare (type virtblk b))
  (vio-reset b)
  (virtblk-sync-config b)
  nil)

(defun virtblk-attach (b m)
  "Attach block medium M to VirtIO block device B and update capacity."
  (declare (type virtblk b) (type blk m))
  (blk-share (virtblk-medium b) m)
  (setf (virtblk-capacity b) (floor (blk-bytes m) +vblk-sector+))
  (unless (blk-writable-p m)
    (setf (virtblk-ro b) 1)
    (vio-offer b +vblk-vio-f-ro+))
  (virtblk-sync-config b)
  (when (logbitp 2 (vo-status b)) (vio-config-notify b))
  nil)

(defun virtblk-set-ro (b ro)
  (declare (type virtblk b) (type u32 ro))
  (setf (virtblk-ro b) (if (/= ro 0) 1 0))
  (if (/= ro 0)
      (vio-offer b +vblk-vio-f-ro+)
      (vio-withdraw b +vblk-vio-f-ro+))
  nil)

(defun virtblk-set-geometry (b cyls heads sectors)
  (declare (type virtblk b) (type u32 cyls heads sectors))
  (vblk-vio-cfg-set-cylinders b (logand cyls #xFFFF))
  (vblk-vio-cfg-set-heads b (logand heads #xFF))
  (vblk-vio-cfg-set-sectors b (logand sectors #xFF))
  nil)

(defun virtblk-set-id (b buf len)
  "Set the up to 20-byte ASCII serial identifier from flat address BUF."
  (declare (type virtblk b) (type u32 buf len))
  (let ((n (min len +vblk-id-len+)))
    (declare (type u32 n))
    (dotimes (i +vblk-id-len+) (setf (aref (virtblk-serial b) i) 0))
    (dotimes (i n) (setf (aref (virtblk-serial b) i) (mem-read 8 (+ buf i))))
    (setf (virtblk-serial-len b) n))
  nil)

;;; ---- Request execution ([VIRTIO12] 5.2.6) -------------------------------------------------

(defun virtblk-do-in (b sector)
  "Read sectors into writable chain bytes (excluding final status byte) -> status."
  (declare (type virtblk b) (type u64 sector))
  (let* ((olen (vio-out-len b))
         (data-len (if (> olen 0) (- olen 1) 0)))
    (declare (type u64 olen data-len))
    (if (or (= data-len 0) (/= (logand data-len 511) 0))
        +vblk-s-ioerr+
        (let ((nsec (ash data-len -9)) (ea (virtblk-ensure-stage b)))
          (declare (type u64 nsec) (type u32 ea))
          (if (or (> nsec +vblk-max-sectors+) (> (+ sector nsec) (virtblk-capacity b)))
              +vblk-s-ioerr+
              (progn
                (dotimes (s (wrap 32 nsec))
                  (blk-read (virtblk-medium b) (+ sector s) ea)
                  (let ((base (* s +vblk-sector+)))
                    (declare (type u64 base))
                    (dotimes (k +vblk-sector+)
                      (vio-out8 b (+ base k) (mem-read 8 (+ ea k))))))
                +vblk-s-ok+))))))

(defun virtblk-do-out (b sector)
  "Write sectors from readable chain bytes (after 16-byte header) -> status."
  (declare (type virtblk b) (type u64 sector))
  (let* ((ilen (vio-in-len b))
         (data-len (if (>= ilen 16) (- ilen 16) 0)))
    (declare (type u64 ilen data-len))
    (cond ((or (/= (virtblk-ro b) 0) (not (blk-writable-p (virtblk-medium b))))
           +vblk-s-ioerr+)
          ((or (= data-len 0) (/= (logand data-len 511) 0))
           +vblk-s-ioerr+)
          (t
           (let ((nsec (ash data-len -9)) (ea (virtblk-ensure-stage b)))
             (declare (type u64 nsec) (type u32 ea))
             (if (or (> nsec +vblk-max-sectors+) (> (+ sector nsec) (virtblk-capacity b)))
                 +vblk-s-ioerr+
                 (progn
                   (dotimes (s (wrap 32 nsec))
                     (let ((base (+ 16 (* s +vblk-sector+))))
                       (declare (type u64 base))
                       (dotimes (k +vblk-sector+)
                         (mem-write 8 (+ ea k) (vio-in8 b (+ base k)))))
                     (blk-write (virtblk-medium b) (+ sector s) ea))
                   +vblk-s-ok+)))))))

(defun virtblk-do-discard-wz (b write-zeroes)
  "Handle DISCARD (0) or WRITE_ZEROES (1) descriptor array after 16-byte header -> status."
  (declare (type virtblk b) (type u32 write-zeroes))
  (let* ((ilen (vio-in-len b))
         (seg-bytes (if (>= ilen 16) (- ilen 16) 0)))
    (declare (type u64 ilen seg-bytes))
    (cond ((or (/= (virtblk-ro b) 0) (not (blk-writable-p (virtblk-medium b))))
           +vblk-s-ioerr+)
          ((or (= seg-bytes 0) (/= (logand seg-bytes 15) 0))
           +vblk-s-ioerr+)
          (t
           (let ((nsegs (min 16 (wrap 32 (ash seg-bytes -4))))
                 (ea (virtblk-ensure-stage b))
                 (status +vblk-s-ok+))
             (declare (type u32 nsegs ea status))
             (when (= write-zeroes 1)
               (dotimes (k +vblk-sector+) (mem-write 8 (+ ea k) 0)))
             (dotimes (i nsegs)
               (when (= status +vblk-s-ok+)
                 (let* ((off (+ 16 (* i 16)))
                        (sec (vio-in64 b off))
                        (num (vio-in32 b (+ off 8)))
                        (flags (vio-in32 b (+ off 12))))
                   (declare (type u64 off sec) (type u32 num flags))
                   (cond ((/= (logand flags (wrap 32 (lognot 1))) 0)
                          (setq status +vblk-s-unsupp+))
                         ((or (> num +vblk-max-sectors+) (> (+ sec num) (virtblk-capacity b)))
                          (setq status +vblk-s-ioerr+))
                         ((= write-zeroes 1)
                          (dotimes (s num)
                            (blk-write (virtblk-medium b) (+ sec s) ea)))))))
             status)))))

(defun virtblk-req (b q)
  "Handle one popped descriptor chain on queue Q -> bytes written."
  (declare (type virtblk b) (type u32 q) (ignore q))
  (let ((ilen (vio-in-len b)) (olen (vio-out-len b)))
    (declare (type u64 ilen olen))
    (when (or (< ilen 16) (< olen 1))
      (dev-refuse b +rf-vblk-len+ "virtblk: malformed chain (in " (udec ilen) ", out " (udec olen) ")")
      (when (>= olen 1) (vio-out8 b (- olen 1) +vblk-s-ioerr+))
      (return-from virtblk-req (if (>= olen 1) 1 0)))
    (let* ((rtype (vio-vin32 b 0))
           (sector (vio-vin64 b 8))
           (status +vblk-s-unsupp+)
           (written 1))
      (declare (type u32 rtype status written) (type u64 sector))
      (cond ((= rtype +vblk-t-in+)
             (setq status (virtblk-do-in b sector)
                   written (wrap 32 olen)))
            ((= rtype +vblk-t-out+)
             (setq status (virtblk-do-out b sector)
                   written 1))
            ((= rtype +vblk-t-flush+)
             (setq status +vblk-s-ok+ written 1))
            ((= rtype +vblk-t-get-id+)
             (let ((n (min (wrap 32 (- olen 1)) +vblk-id-len+)))
               (declare (type u32 n))
               (dotimes (i n) (vio-out8 b i (aref (virtblk-serial b) i)))
               (setq status +vblk-s-ok+ written (+ n 1))))
            ((= rtype +vblk-t-discard+)
             (setq status (virtblk-do-discard-wz b 0) written 1))
            ((= rtype +vblk-t-write-zeroes+)
             (setq status (virtblk-do-discard-wz b 1) written 1))
            (t
             (dev-refuse b +rf-vblk-type+ "virtblk: unsupported request type " (hex rtype 8))
             (setq status +vblk-s-unsupp+ written 1)))
      (vio-out8 b (- olen 1) status)
      (setf (virtblk-io-ops b) (+ (virtblk-io-ops b) 1))
      written)))

(defun virtblk-event (b ev)
  "Act on a transport event EV -> EV to pass again next turn, or +VIO-EV-NONE+."
  (declare (type virtblk b) (type u32 ev))
  (let ((again +vio-ev-none+))
    (declare (type u32 again))
    (cond ((< ev #x10000)
           (let ((left (if (vio-queue-ready-p b ev) (aref (vo-q-size b) ev) 0)))
             (declare (type u32 left))
             (loop while (and (> left 0) (vio-pop b ev))
                   do (let* ((chain (vio-chain b)) (len (virtblk-req b ev)))
                        (declare (type u64 chain) (type u32 len))
                        (setq left (- left 1))
                        (unless (= len +vio-later+) (vio-push b ev chain len))))
             (vio-flush b ev)
             (when (and (= left 0) (vio-more-p b ev)) (setq again ev))))
          ((= ev +vio-ev-reset+) (virtblk-sync-config b))
          (t nil))
    again))
