;;;; virtblk.lisp - tests of VirtIO block device advertised size_max/seg_max vs accepted request limit.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :dev.storage.virtblk)

(defun check (label got want)
  (if (equal got want)
      (format t "ok ~A~%" label)
      (error "FAIL ~A: got ~S, want ~S" label got want)))

(defun put-str (ea s)
  (let ((n (length s)))
    (dotimes (i n) (mem-write 8 (+ ea i) (char-code (char s i))))
    n))

(defun gwr8 (pa v) (dev-dma-write8 pa v))
(defun grd8 (pa) (dev-dma-read8 pa))
(defun gwr16 (pa v) (gwr8 pa (logand v #xFF)) (gwr8 (+ pa 1) (logand (ash v -8) #xFF)))
(defun gwr32 (pa v) (dev-dma-write32 pa v))
(defun gwr64 (pa v) (gwr32 pa (logand v #xFFFFFFFF)) (gwr32 (+ pa 4) (logand (ash v -32) #xFFFFFFFF)))

(defun put-desc (base idx addr len flags next)
  (let ((p (+ base (* idx 16))))
    (gwr64 p addr)
    (gwr32 (+ p 8) len)
    (gwr16 (+ p 12) flags)
    (gwr16 (+ p 14) next)))

(defun run-virtblk-tests ()
  (host-wmem-reserve 36)
  ;; 2 MiB backing disk (4096 sectors) so both 1 MiB (max legal) and >1 MiB (over limit) are in capacity
  (let* ((img-size (* 2 1024 1024))
         (arr (make-array img-size :element-type '(unsigned-byte 8) :initial-element 0))
         (m (make-blk))
         (b (make-virtblk)))
    (dotimes (i img-size) (setf (aref arr i) (logand (+ (ash i -9) i) #xFF)))
    (ref-host-file-put "vblk.img" arr)
    (let* ((pa (stage-alloc 64)) (len (put-str pa "vblk.img")))
      (blk-open m pa len 512)
      (blk-set-overlay m #x180000000))
    (virtblk-setup b 12)
    (vio-mmio-init b 2)
    (vio-memory b 0 #x1000000)
    (virtblk-attach b m)
    ;; Configure MMIO v2 transport and check advertised size_max * seg_max <= 1 MiB
    (vio-mmio-write b #x70 1 #xFFFFFFFF) ; ACKNOWLEDGE
    (vio-mmio-write b #x70 3 #xFFFFFFFF) ; DRIVER
    ;; Accept offered features (low + high)
    (vio-mmio-write b #x14 0 #xFFFFFFFF)
    (let ((f0 (vio-mmio-read b #x10 #xFFFFFFFF)))
      (vio-mmio-write b #x24 0 #xFFFFFFFF) (vio-mmio-write b #x20 f0 #xFFFFFFFF))
    (vio-mmio-write b #x14 1 #xFFFFFFFF)
    ;; Accept VIRTIO_F_VERSION_1 (bit 32 -> bit 0 of high word) without VIRTIO_F_RING_PACKED
    (vio-mmio-write b #x24 1 #xFFFFFFFF)
    (vio-mmio-write b #x20 (logand (vio-mmio-read b #x10 #xFFFFFFFF) 1) #xFFFFFFFF)
    (vio-mmio-write b #x70 11 #xFFFFFFFF) ; FEATURES_OK
    ;; Read config space: size_max @ +0x108, seg_max @ +0x10C
    (let ((size-max (vio-mmio-read b #x108 #xFFFFFFFF))
          (seg-max (vio-mmio-read b #x10C #xFFFFFFFF)))
      (check "virtblk size_max * seg_max matches 1 MiB accepted limit"
             (list size-max seg-max (* size-max seg-max))
             (list #x4000 64 #x100000))
      ;; Set up split queue 0: desc=0x10000, avail=0x12000, used=0x14000, size=128
      (vio-mmio-write b #x30 0 #xFFFFFFFF)
      (vio-mmio-write b #x38 128 #xFFFFFFFF)
      (vio-mmio-write b #x80 #x10000 #xFFFFFFFF) (vio-mmio-write b #x84 0 #xFFFFFFFF)
      (vio-mmio-write b #x90 #x12000 #xFFFFFFFF) (vio-mmio-write b #x94 0 #xFFFFFFFF)
      (vio-mmio-write b #xA0 #x14000 #xFFFFFFFF) (vio-mmio-write b #xA4 0 #xFFFFFFFF)
      (vio-mmio-write b #x44 1 #xFFFFFFFF)
      (vio-mmio-write b #x70 15 #xFFFFFFFF) ; DRIVER_OK

      ;; ---- 1. Maximal advertised request: seg_max (64) x size_max (16 KiB) = 1 MiB READ ----
      ;; Header at 0x20000: type=IN(0), reserved=0, sector=10
      (gwr32 #x20000 +vblk-t-in+) (gwr32 #x20004 0) (gwr64 #x20008 10)
      (put-desc #x10000 0 #x20000 16 1 1) ; NEXT
      (dotimes (i seg-max)
        (put-desc #x10000 (+ 1 i) (+ #x100000 (* i size-max)) size-max 3 (+ 2 i))) ; WRITE|NEXT
      ;; Status byte at 0x20100 (pre-fill 0xFF)
      (gwr8 #x20100 #xFF)
      (put-desc #x10000 (+ 1 seg-max) #x20100 1 2 0) ; WRITE
      (gwr16 #x12004 0) ; avail ring[0] = desc 0
      (gwr16 #x12002 1) ; avail idx = 1
      (virtblk-event b (vio-mmio-write b #x50 0 #xFFFFFFFF))
      (check "maximal advertised 64x16KiB (1 MiB) READ returns OK" (grd8 #x20100) +vblk-s-ok+)
      ;; Spot-check first byte (sector 10 offset 0) and last byte (sector 10 + 1 MiB - 1)
      (check "1 MiB READ spot-check first and last bytes"
             (list (grd8 #x100000) (grd8 (+ #x100000 #xFFFFF)))
             (list (logand (+ 10 0) #xFF)
                   (logand (+ (+ 10 2047) #xFFFFF) #xFF)))

      ;; ---- 2. Oversized request (1 MiB + 512 B = 2049 sectors) returns IOERR ----
      (gwr32 #x20000 +vblk-t-in+) (gwr32 #x20004 0) (gwr64 #x20008 0)
      (put-desc #x10000 70 #x20000 16 1 71)
      (put-desc #x10000 71 #x100000 (+ #x100000 512) 3 72)
      (gwr8 #x20101 #xFF)
      (put-desc #x10000 72 #x20101 1 2 0)
      (gwr16 #x12006 70) ; avail ring[1] = desc 70
      (gwr16 #x12002 2)  ; avail idx = 2
      (virtblk-event b (vio-mmio-write b #x50 0 #xFFFFFFFF))
      (check "oversized 2049-sector READ returns IOERR" (grd8 #x20101) +vblk-s-ioerr+))))

(run-virtblk-tests)
