;;;; virtgpu.lisp - VirtIO GPU 2D device (device ID 16) over dev.bus.virtio and dev.video.fb.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [VIRTIO12] Section 5.7 (GPU Device) and [VIRTIO13] Section 5.7:
;;;;   - Device ID 16 (+VIO-ID-GPU+), PCI class 038000h (Display controller).
;;;;   - Virtqueues: 0 = controlq, 1 = cursorq.
;;;;   - Configuration space (5.7.4, 16 bytes):
;;;;       0  events_read (u32, RO: bit 0 = VIRTIO_GPU_EVENT_DISPLAY)
;;;;       4  events_clear (u32, RW: writing 1 bits clears events_read)
;;;;       8  num_scanouts (u32, RO: 1..16)
;;;;      12  num_capsets (u32, RO: 0 for 2D-only)
;;;;   - 24-byte control header (virtio_gpu_ctrl_hdr, little-endian):
;;;;       0  type (u32), 4 flags (u32, bit 0 FENCE), 8 fence_id (u64),
;;;;      16  ctx_id (u32), 20 ring_idx (u8), 21..23 padding.
;;;;   - 2D commands: GET_DISPLAY_INFO (0100h), RESOURCE_CREATE_2D (0101h),
;;;;     RESOURCE_UNREF (0102h), SET_SCANOUT (0103h), RESOURCE_FLUSH (0104h),
;;;;     TRANSFER_TO_HOST_2D (0105h), RESOURCE_ATTACH_BACKING (0106h),
;;;;     RESOURCE_DETACH_BACKING (0107h), GET_EDID (010Ah),
;;;;     UPDATE_CURSOR (0300h), MOVE_CURSOR (0301h).

(in-package :dev.video.virtgpu)

;; Command types ([VIRTIO12] 5.7.6.7)
(defconstant +vgpu-cmd-get-display-info+ #x0100)
(defconstant +vgpu-cmd-res-create-2d+ #x0101)
(defconstant +vgpu-cmd-res-unref+ #x0102)
(defconstant +vgpu-cmd-set-scanout+ #x0103)
(defconstant +vgpu-cmd-res-flush+ #x0104)
(defconstant +vgpu-cmd-xfer-to-host-2d+ #x0105)
(defconstant +vgpu-cmd-res-attach-backing+ #x0106)
(defconstant +vgpu-cmd-res-detach-backing+ #x0107)
(defconstant +vgpu-cmd-get-edid+ #x010A)
(defconstant +vgpu-cmd-update-cursor+ #x0300)
(defconstant +vgpu-cmd-move-cursor+ #x0301)

;; Response types ([VIRTIO12] 5.7.6.7)
(defconstant +vgpu-resp-ok-nodata+ #x1100)
(defconstant +vgpu-resp-ok-display-info+ #x1101)
(defconstant +vgpu-resp-ok-edid+ #x1104)
(defconstant +vgpu-resp-err-unspec+ #x1200)
(defconstant +vgpu-resp-err-oom+ #x1201)
(defconstant +vgpu-resp-err-bad-scanout+ #x1202)
(defconstant +vgpu-resp-err-bad-res+ #x1203)
(defconstant +vgpu-resp-err-bad-param+ #x1205)

;; 2D pixel formats ([VIRTIO12] 5.7.6.8)
(defconstant +vgpu-fmt-b8g8r8a8+ 1)
(defconstant +vgpu-fmt-b8g8r8x8+ 2)
(defconstant +vgpu-fmt-a8r8g8b8+ 3)
(defconstant +vgpu-fmt-x8r8g8b8+ 4)
(defconstant +vgpu-fmt-r8g8b8a8+ 67)
(defconstant +vgpu-fmt-x8b8g8r8+ 68)
(defconstant +vgpu-fmt-a8b8g8r8+ 121)
(defconstant +vgpu-fmt-r8g8b8x8+ 134)

;; Table capacities
(defconstant +vgpu-max-res+ 16)
(defconstant +vgpu-max-iov+ 64)             ; backing scatter-gather segments per resource
(defconstant +vgpu-max-scanouts+ 16)
(defconstant +vgpu-event-display+ 1)

;; Refusal bits (above virtio core's 0..20)
(defconstant +rf-vgpu-cmd+ 24)

(defvirtio vgpu-vio :type :gpu :class #x038000 :queues 2 :queue-size 64 :in-order t
  :features ((virgl 0 :since 11)
             (edid 1 :since 11)
             (resource-uuid 2 :since 12)
             (resource-blob 3 :since 12)
             (context-init 4 :since 12))
  :offer (edid)
  :config ((events-read 0 4 :init 0)
           (events-clear 4 4 :rw t :init 0)
           (num-scanouts 8 4 :init 1)
           (num-capsets 12 4 :init 0)))

(defmacro vgpu-arr (type n init)
  `(make-array ,n :element-type ',type :initial-element ,init))

(defstruct (virtgpu (:include vio))
  ;; Active scanout 0 view as a DEV.VIDEO.FB
  (fb (make-fb) :type fb)
  (events 0 :type u32)
  ;; Display mode table (16 scanouts)
  (disp-en (vgpu-arr u8 16 0) :type (simple-array u8 (16)))
  (disp-w (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (disp-h (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  ;; Scanout bindings (16 scanouts)
  (so-res (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (so-x (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (so-y (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (so-w (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (so-h (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  ;; 2D resource table (+vgpu-max-res+ entries)
  (res-used (vgpu-arr u8 16 0) :type (simple-array u8 (16)))
  (res-id (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (res-fmt (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (res-w (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (res-h (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  (res-niov (vgpu-arr u32 16 0) :type (simple-array u32 (16)))
  ;; Backing scatter-gather table: index = slot * 64 + k
  (iov-addr (vgpu-arr u64 1024 0) :type (simple-array u64 (1024)))
  (iov-len (vgpu-arr u32 1024 0) :type (simple-array u32 (1024)))
  ;; Cursor state
  (cursor-scanout 0 :type u32)
  (cursor-x 0 :type u32)
  (cursor-y 0 :type u32)
  (cursor-res 0 :type u32)
  (cursor-hot-x 0 :type u32)
  (cursor-hot-y 0 :type u32)
  ;; Telemetry counters
  (flushes 0 :type u64)
  (transfers 0 :type u64))

(defun vgpu-clear-state (g)
  (declare (type virtgpu g))
  (setf (virtgpu-events g) 0
        (virtgpu-cursor-scanout g) 0 (virtgpu-cursor-x g) 0 (virtgpu-cursor-y g) 0
        (virtgpu-cursor-res g) 0 (virtgpu-cursor-hot-x g) 0 (virtgpu-cursor-hot-y g) 0
        (virtgpu-flushes g) 0 (virtgpu-transfers g) 0
        (fb-addr (virtgpu-fb g)) 0 (fb-width (virtgpu-fb g)) 0 (fb-height (virtgpu-fb g)) 0
        (fb-stride (virtgpu-fb g)) 0 (fb-format (virtgpu-fb g)) 0 (fb-enabled (virtgpu-fb g)) 0)
  (dotimes (i +vgpu-max-res+)
    (setf (aref (virtgpu-res-used g) i) 0 (aref (virtgpu-res-id g) i) 0
          (aref (virtgpu-res-fmt g) i) 0 (aref (virtgpu-res-w g) i) 0
          (aref (virtgpu-res-h g) i) 0 (aref (virtgpu-res-niov g) i) 0))
  (dotimes (i +vgpu-max-scanouts+)
    (setf (aref (virtgpu-so-res g) i) 0 (aref (virtgpu-so-x g) i) 0
          (aref (virtgpu-so-y g) i) 0 (aref (virtgpu-so-w g) i) 0 (aref (virtgpu-so-h g) i) 0))
  nil)

(defun virtgpu-set-display (g scanout enabled width height)
  "Configure display head SCANOUT (0..15) geometry."
  (declare (type virtgpu g) (type u32 scanout enabled width height))
  (when (< scanout +vgpu-max-scanouts+)
    (setf (aref (virtgpu-disp-en g) scanout) (if (/= enabled 0) 1 0)
          (aref (virtgpu-disp-w g) scanout) width
          (aref (virtgpu-disp-h g) scanout) height))
  nil)

(defun virtgpu-raise-display-event (g)
  "Set VIRTIO_GPU_EVENT_DISPLAY in events_read and notify the driver."
  (declare (type virtgpu g))
  (setf (virtgpu-events g) (logior (virtgpu-events g) +vgpu-event-display+))
  (vgpu-vio-cfg-set-events-read g (virtgpu-events g))
  (when (logbitp 2 (vo-status g)) (vio-config-notify g))
  nil)

(defun virtgpu-setup (g rev)
  "Initialise VirtIO GPU 2D device G for revision REV (11..13)."
  (declare (type virtgpu g) (type u32 rev))
  (vgpu-vio-setup g rev)
  (vgpu-clear-state g)
  (dotimes (i +vgpu-max-scanouts+)
    (setf (aref (virtgpu-disp-en g) i) 0 (aref (virtgpu-disp-w g) i) 0 (aref (virtgpu-disp-h g) i) 0))
  (virtgpu-set-display g 0 1 1024 768)
  nil)

(defun virtgpu-reset (g)
  (declare (type virtgpu g))
  (vio-reset g)
  (vgpu-clear-state g)
  (vgpu-vio-cfg-set-events-read g 0)
  (vgpu-vio-cfg-set-events-clear g 0)
  nil)

(defun vgpu-find-res (g res-id)
  "Return resource slot index 0..15 for RES-ID, or #xFFFFFFFF if absent."
  (declare (type virtgpu g) (type u32 res-id))
  (let ((found #xFFFFFFFF))
    (declare (type u32 found))
    (when (/= res-id 0)
      (dotimes (i +vgpu-max-res+)
        (when (and (= found #xFFFFFFFF) (= (aref (virtgpu-res-used g) i) 1)
                   (= (aref (virtgpu-res-id g) i) res-id))
          (setq found i))))
    found))

(defun vgpu-alloc-res (g)
  "Return free resource slot 0..15, or #xFFFFFFFF if full."
  (declare (type virtgpu g))
  (let ((free #xFFFFFFFF))
    (declare (type u32 free))
    (dotimes (i +vgpu-max-res+)
      (when (and (= free #xFFFFFFFF) (= (aref (virtgpu-res-used g) i) 0))
        (setq free i)))
    free))

(defun vgpu-fmt-to-fb (fmt)
  (declare (type u32 fmt))
  (cond ((or (= fmt +vgpu-fmt-b8g8r8a8+) (= fmt +vgpu-fmt-b8g8r8x8+)) +fb-argb8888+)
        ((or (= fmt +vgpu-fmt-r8g8b8a8+) (= fmt +vgpu-fmt-r8g8b8x8+)) +fb-abgr8888+)
        (t +fb-argb8888+)))

(defun vgpu-sync-scanout0 (g)
  (declare (type virtgpu g))
  (let* ((rid (aref (virtgpu-so-res g) 0))
         (slot (vgpu-find-res g rid))
         (f (virtgpu-fb g)))
    (declare (type u32 rid slot))
    (if (= slot #xFFFFFFFF)
        (setf (fb-enabled f) 0 (fb-addr f) 0)
        (let ((niov (aref (virtgpu-res-niov g) slot)))
          (declare (type u32 niov))
          (setf (fb-enabled f) 1
                (fb-width f) (aref (virtgpu-so-w g) 0)
                (fb-height f) (aref (virtgpu-so-h g) 0)
                (fb-stride f) (* (aref (virtgpu-res-w g) slot) 4)
                (fb-format f) (vgpu-fmt-to-fb (aref (virtgpu-res-fmt g) slot))
                (fb-addr f) (if (> niov 0) (aref (virtgpu-iov-addr g) (* slot +vgpu-max-iov+)) 0)))))
  nil)

(defun vgpu-write-hdr (g resp-type req-flags fence-id)
  "Write 24-byte virtio_gpu_ctrl_hdr into writable chain bytes 0..23."
  (declare (type virtgpu g) (type u32 resp-type req-flags) (type u64 fence-id))
  (let ((rflags (logand req-flags 1)))
    (declare (type u32 rflags))
    (vio-out32 g 0 resp-type)
    (vio-out32 g 4 rflags)
    (vio-out64 g 8 (if (= rflags 1) fence-id 0))
    (vio-out32 g 16 0)
    (vio-out32 g 20 0))
  nil)

(defun vgpu-cmd-display-info (g flags fence-id)
  (declare (type virtgpu g) (type u32 flags) (type u64 fence-id))
  (vgpu-write-hdr g +vgpu-resp-ok-display-info+ flags fence-id)
  (dotimes (i +vgpu-max-scanouts+)
    (let ((off (+ 24 (* i 24))))
      (declare (type u32 off))
      (vio-out32 g off 0)                                   ; rect.x
      (vio-out32 g (+ off 4) 0)                             ; rect.y
      (vio-out32 g (+ off 8) (aref (virtgpu-disp-w g) i))   ; rect.width
      (vio-out32 g (+ off 12) (aref (virtgpu-disp-h g) i))  ; rect.height
      (vio-out32 g (+ off 16) (aref (virtgpu-disp-en g) i)) ; enabled
      (vio-out32 g (+ off 20) 0)))                          ; flags
  408)

(defun vgpu-cmd-create-2d (g)
  (declare (type virtgpu g))
  (let ((rid (vio-in32 g 24)) (fmt (vio-in32 g 28))
        (w (vio-in32 g 32)) (h (vio-in32 g 36)))
    (declare (type u32 rid fmt w h))
    (cond ((or (= rid 0) (/= (vgpu-find-res g rid) #xFFFFFFFF))
           +vgpu-resp-err-bad-res+)
          ((or (= w 0) (= h 0)) +vgpu-resp-err-bad-param+)
          (t
           (let ((slot (vgpu-alloc-res g)))
             (declare (type u32 slot))
             (if (= slot #xFFFFFFFF)
                 +vgpu-resp-err-oom+
                 (progn
                   (setf (aref (virtgpu-res-used g) slot) 1
                         (aref (virtgpu-res-id g) slot) rid
                         (aref (virtgpu-res-fmt g) slot) fmt
                         (aref (virtgpu-res-w g) slot) w
                         (aref (virtgpu-res-h g) slot) h
                         (aref (virtgpu-res-niov g) slot) 0)
                   +vgpu-resp-ok-nodata+)))))))

(defun vgpu-cmd-unref (g)
  (declare (type virtgpu g))
  (let* ((rid (vio-in32 g 24)) (slot (vgpu-find-res g rid)))
    (declare (type u32 rid slot))
    (if (= slot #xFFFFFFFF)
        +vgpu-resp-err-bad-res+
        (progn
          (setf (aref (virtgpu-res-used g) slot) 0
                (aref (virtgpu-res-id g) slot) 0
                (aref (virtgpu-res-niov g) slot) 0)
          (dotimes (i +vgpu-max-scanouts+)
            (when (= (aref (virtgpu-so-res g) i) rid)
              (setf (aref (virtgpu-so-res g) i) 0)))
          (vgpu-sync-scanout0 g)
          +vgpu-resp-ok-nodata+))))

(defun vgpu-cmd-set-scanout (g)
  (declare (type virtgpu g))
  (let ((x (vio-in32 g 24)) (y (vio-in32 g 28)) (w (vio-in32 g 32)) (h (vio-in32 g 36))
        (sid (vio-in32 g 40)) (rid (vio-in32 g 44)))
    (declare (type u32 x y w h sid rid))
    (cond ((>= sid (wrap 32 (vgpu-vio-cfg-num-scanouts g))) +vgpu-resp-err-bad-scanout+)
          ((and (/= rid 0) (= (vgpu-find-res g rid) #xFFFFFFFF)) +vgpu-resp-err-bad-res+)
          (t
           (setf (aref (virtgpu-so-res g) sid) rid
                 (aref (virtgpu-so-x g) sid) x (aref (virtgpu-so-y g) sid) y
                 (aref (virtgpu-so-w g) sid) w (aref (virtgpu-so-h g) sid) h)
           (when (= sid 0) (vgpu-sync-scanout0 g))
           +vgpu-resp-ok-nodata+))))

(defun vgpu-cmd-attach-backing (g)
  (declare (type virtgpu g))
  (let* ((rid (vio-in32 g 24)) (nr (vio-in32 g 28)) (slot (vgpu-find-res g rid)))
    (declare (type u32 rid nr slot))
    (cond ((= slot #xFFFFFFFF) +vgpu-resp-err-bad-res+)
          ((or (= nr 0) (> nr +vgpu-max-iov+) (< (vio-in-len g) (+ 32 (* nr 16))))
           +vgpu-resp-err-bad-param+)
          (t
           (let ((ok t) (base (* slot +vgpu-max-iov+)))
             (declare (type u32 base))
             (dotimes (k nr)
               (let ((off (+ 32 (* k 16))))
                 (declare (type u32 off))
                 (let ((addr (vio-in64 g off)) (len (vio-in32 g (+ off 8))))
                   (declare (type u64 addr) (type u32 len))
                   (if (vio-mem-p g addr len)
                       (setf (aref (virtgpu-iov-addr g) (+ base k)) addr
                             (aref (virtgpu-iov-len g) (+ base k)) len)
                       (setq ok nil)))))
             (if ok
                 (progn
                   (setf (aref (virtgpu-res-niov g) slot) nr)
                   (vgpu-sync-scanout0 g)
                   +vgpu-resp-ok-nodata+)
                 +vgpu-resp-err-bad-param+))))))

(defun vgpu-cmd-detach-backing (g)
  (declare (type virtgpu g))
  (let* ((rid (vio-in32 g 24)) (slot (vgpu-find-res g rid)))
    (declare (type u32 rid slot))
    (if (= slot #xFFFFFFFF)
        +vgpu-resp-err-bad-res+
        (progn
          (setf (aref (virtgpu-res-niov g) slot) 0)
          (vgpu-sync-scanout0 g)
          +vgpu-resp-ok-nodata+))))

(defun vgpu-cmd-transfer-2d (g)
  (declare (type virtgpu g))
  (let* ((rid (vio-in32 g 48)) (slot (vgpu-find-res g rid)))
    (declare (type u32 rid slot))
    (cond ((= slot #xFFFFFFFF) +vgpu-resp-err-bad-res+)
          ((= (aref (virtgpu-res-niov g) slot) 0) +vgpu-resp-err-bad-param+)
          (t
           (setf (virtgpu-transfers g) (+ (virtgpu-transfers g) 1))
           +vgpu-resp-ok-nodata+))))

(defun vgpu-cmd-flush (g)
  (declare (type virtgpu g))
  (let* ((rid (vio-in32 g 40)) (slot (vgpu-find-res g rid)))
    (declare (type u32 rid slot))
    (if (= slot #xFFFFFFFF)
        +vgpu-resp-err-bad-res+
        (progn
          (setf (virtgpu-flushes g) (+ (virtgpu-flushes g) 1))
          (when (= (aref (virtgpu-so-res g) 0) rid)
            (setf (fb-frames (virtgpu-fb g)) (+ (fb-frames (virtgpu-fb g)) 1)))
          +vgpu-resp-ok-nodata+))))

(defun vgpu-cmd-get-edid (g flags fence-id)
  "Return a minimal valid 128-byte VESA EDID 1.3 block for the requested scanout."
  (declare (type virtgpu g) (type u32 flags) (type u64 fence-id))
  (let ((sid (vio-in32 g 24)))
    (declare (type u32 sid))
    (if (>= sid (wrap 32 (vgpu-vio-cfg-num-scanouts g)))
        (progn (vgpu-write-hdr g +vgpu-resp-err-bad-scanout+ flags fence-id) 24)
        (let ((sum 0))
          (declare (type u32 sum))
          (vgpu-write-hdr g +vgpu-resp-ok-edid+ flags fence-id)
          (vio-out32 g 24 128)                              ; size = 128 bytes
          (vio-out32 g 28 0)                                ; padding
          (dotimes (i 1024) (vio-out8 g (+ 32 i) 0))
          ;; EDID 1.3 fixed header 00 FF FF FF FF FF FF 00 + version 1.3
          (dotimes (i 6) (vio-out8 g (+ 33 i) #xFF) (setq sum (+ sum #xFF)))
          (vio-out8 g (+ 32 18) 1) (vio-out8 g (+ 32 19) 3) ; EDID 1.3
          (setq sum (+ sum 4))
          (vio-out8 g (+ 32 127) (logand (- 256 (logand sum #xFF)) #xFF))
          1056))))

(defun vgpu-cmd-cursor (g ctype)
  (declare (type virtgpu g) (type u32 ctype))
  (setf (virtgpu-cursor-scanout g) (vio-in32 g 24)
        (virtgpu-cursor-x g) (vio-in32 g 28)
        (virtgpu-cursor-y g) (vio-in32 g 32))
  (when (= ctype +vgpu-cmd-update-cursor+)
    (setf (virtgpu-cursor-res g) (vio-in32 g 40)
          (virtgpu-cursor-hot-x g) (vio-in32 g 44)
          (virtgpu-cursor-hot-y g) (vio-in32 g 48)))
  +vgpu-resp-ok-nodata+)

(defun virtgpu-req (g q)
  (declare (type virtgpu g) (type u32 q) (ignore q))
  (when (< (vio-in-len g) 24)
    (return-from virtgpu-req 0))
  (let ((ctype (vio-in32 g 0))
        (flags (vio-in32 g 4))
        (fence (vio-in64 g 8))
        (olen (vio-out-len g)))
    (declare (type u32 ctype flags) (type u64 fence olen))
    (cond ((= ctype +vgpu-cmd-get-display-info+)
           (if (>= olen 408)
               (vgpu-cmd-display-info g flags fence)
               (progn (vgpu-write-hdr g +vgpu-resp-err-bad-param+ flags fence) (min (wrap 32 olen) 24))))
          ((= ctype +vgpu-cmd-get-edid+)
           (if (>= olen 1056)
               (vgpu-cmd-get-edid g flags fence)
               (progn (vgpu-write-hdr g +vgpu-resp-err-bad-param+ flags fence) (min (wrap 32 olen) 24))))
          (t
           (let ((resp (cond ((= ctype +vgpu-cmd-res-create-2d+) (vgpu-cmd-create-2d g))
                             ((= ctype +vgpu-cmd-res-unref+) (vgpu-cmd-unref g))
                             ((= ctype +vgpu-cmd-set-scanout+) (vgpu-cmd-set-scanout g))
                             ((= ctype +vgpu-cmd-res-flush+) (vgpu-cmd-flush g))
                             ((= ctype +vgpu-cmd-xfer-to-host-2d+) (vgpu-cmd-transfer-2d g))
                             ((= ctype +vgpu-cmd-res-attach-backing+) (vgpu-cmd-attach-backing g))
                             ((= ctype +vgpu-cmd-res-detach-backing+) (vgpu-cmd-detach-backing g))
                             ((or (= ctype +vgpu-cmd-update-cursor+) (= ctype +vgpu-cmd-move-cursor+))
                              (vgpu-cmd-cursor g ctype))
                             (t
                              (dev-refuse g +rf-vgpu-cmd+ "virtgpu: unsupported cmd " (hex ctype 8))
                              +vgpu-resp-err-unspec+))))
             (declare (type u32 resp))
             (when (>= olen 24) (vgpu-write-hdr g resp flags fence))
             (min (wrap 32 olen) 24))))))

(defun virtgpu-config-write (g)
  "Writing events_clear clears those bits in events_read ([VIRTIO12] 5.7.4)."
  (declare (type virtgpu g))
  (let ((clr (wrap 32 (vgpu-vio-cfg-events-clear g))))
    (declare (type u32 clr))
    (when (/= clr 0)
      (setf (virtgpu-events g) (logand (virtgpu-events g) (wrap 32 (lognot clr))))
      (vgpu-vio-cfg-set-events-read g (virtgpu-events g))
      (vgpu-vio-cfg-set-events-clear g 0)))
  nil)

(defun virtgpu-event (g ev)
  "Act on a transport event EV -> EV to pass again next turn, or +VIO-EV-NONE+."
  (declare (type virtgpu g) (type u32 ev))
  (let ((again +vio-ev-none+))
    (declare (type u32 again))
    (cond ((< ev #x10000)
           (let ((left (if (vio-queue-ready-p g ev) (aref (vo-q-size g) ev) 0)))
             (declare (type u32 left))
             (loop while (and (> left 0) (vio-pop g ev))
                   do (let* ((chain (vio-chain g)) (len (virtgpu-req g ev)))
                        (declare (type u64 chain) (type u32 len))
                        (setq left (- left 1))
                        (unless (= len +vio-later+) (vio-push g ev chain len))))
             (vio-flush g ev)
             (when (and (= left 0) (vio-more-p g ev)) (setq again ev))))
          ((= ev +vio-ev-config+) (virtgpu-config-write g))
          ((= ev +vio-ev-reset+) (vgpu-clear-state g))
          (t nil))
    again))
