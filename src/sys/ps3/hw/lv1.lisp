;;;; lv1.lisp - the PS3's LV1 hypercall interface for booting an OtherOS LPAR (petitboot, Linux).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; When --otheros FILE is given (without --lv0), the PPU's two threads
;;;; start directly in an OtherOS logical partition (MSR[SF]=1, MSR[HV]=0,
;;;; LPCR[LPES0]=LPCR[LPES1]=1, RMO at real address 0) and xspe answers
;;;; the LV1 hypercalls (sc 1, +exc-hcall+) that Linux's PS3 platform
;;;; calls ([LINUX37] arch/powerpc/include/asm/lv1call.h,
;;;; arch/powerpc/platforms/ps3/{mm,htab,interrupt,repository,system-bus}.c,
;;;; drivers/ps3/{ps3-vuart,ps3av,ps3stor_lib}.c, drivers/scsi/ps3rom.c,
;;;; drivers/video/ps3fb.c).
;;;;
;;;; Real address map in OtherOS mode (LPAR addresses map 1:1 to real
;;;; addresses in wide memory):
;;;;   0x0000_0000 .. 0x07FF_FFFF  128 MiB RMO / bootmem (rm_size)
;;;;   0x0800_0000 .. 0x0EFF_FFFF  112 MiB highmem pool (lv1_allocate_memory)
;;;;   0x0FC0_0000 .. 0x0FC0_FFFF   64 KiB OS area / boot_dat
;;;;   0x0FE0_0000 .. 0x0FEF_FFFF    1 MiB hardware page table (HTAB, SDR1)
;;;;   0x1000_0000 .. 0x11FF_FFFF   32 MiB RSX VRAM / driver_info / DMA ctrl
;;;;     0x1000_0000 .. 0x11DF_FFFF  30 MiB DDR VRAM
;;;;     0x11E0_0000 .. 0x11E0_FFFF  64 KiB DMA control
;;;;     0x11F0_0000 .. 0x11F1_FFFF 128 KiB gpu_driver_info
;;;;     0x11F2_0000 .. 0x11F3_FFFF 128 KiB reports
;;;;
;;;; Unimplemented hypercalls and unknown repository nodes are named once
;;;; and return LV1_NOT_IMPLEMENTED (-20) or LV1_NO_ENTRY (-6).

(in-package :sys.ps3.hw)

;;; ---- constants ([LINUX37] asm/ps3.h, asm/lv1call.h, ps3/platform.h) -------------------------------

(defconstant +lv1-success+ 0)
(defconstant +lv1-resource-shortage+ -2)
(defconstant +lv1-denied-by-policy+ -4)
(defconstant +lv1-no-entry+ -6)
(defconstant +lv1-busy+ -9)
(defconstant +lv1-empty+ -10)
(defconstant +lv1-illegal-param+ -17)
(defconstant +lv1-not-implemented+ -20)

(defconstant +lv1-rm-size+ #x08000000)       ; 128 MiB bootmem (RMO)
(defconstant +lv1-ram-total+ #x0F000000)     ; 240 MiB total LPAR RAM (128 MiB RMO + 112 MiB highmem)
(defconstant +lv1-bootdat-pa+ #x0FC00000)     ; 64 KiB OS area / boot_dat
(defconstant +lv1-bootdat-size+ #x10000)
(defconstant +lv1-htab-pa+ #x0FE00000)       ; up to 1 MiB real PowerPC64 HTAB
(defconstant +lv1-vram-pa+ #x10000000)       ; 32 MiB RSX VRAM + control structures
(defconstant +lv1-vram-size+ #x02000000)
(defconstant +lv1-dma-ctrl-pa+ #x11E00000)
(defconstant +lv1-dinfo-pa+ #x11F00000)
(defconstant +lv1-reports-pa+ #x11F20000)
(defconstant +lv1-ohci-pa+ #x12000000)
(defconstant +lv1-ohci-size+ #x1000)
(defconstant +lv1-ohci-irq-id+ 30)

(defconstant +lv1-lpar-id+ 2)
(defconstant +lv1-ppe-id+ 0)

;; firmware version 3.15.0 (major 3, minor 15, rev 0)
(defconstant +lv1-fw-version+ (logior (ash 3 48) (ash 15 32)))

;;; ---- global state ----------------------------------------------------------------------------------

(declaim (type u32 *lv1-active* *lv1-halted* *lv1-vas-id* *lv1-vas-next* *lv1-htab-order* *lv1-evict-rr*)
         (type u64 *lv1-mem-next* *lv1-hcalls* *lv1-vsync-next* *lv1-vblank-count*)
         (type (simple-array u8 (2)) *lv1-paused* *lv1-pause-flags*)
         (type (simple-array u64 (2)) *lv1-irq-bmp*))
(defparameter *lv1-active* 0)                ; 1 when booted with --otheros
(defparameter *lv1-halted* 0)                ; 1 after lv1_panic or lv1_shutdown_logical_partition
(defparameter *lv1-vas-id* 0)
(defparameter *lv1-vas-next* 1)
(defparameter *lv1-htab-order* 20)           ; log2(htab_size_bytes), 18..20
(defparameter *lv1-evict-rr* 0)              ; round-robin victim index for HTAB eviction
(defparameter *lv1-mem-next* +lv1-rm-size+)  ; bump allocator for lv1_allocate_memory
(defparameter *lv1-hcalls* 0)
(defparameter *lv1-vsync-next* 0)
(defparameter *lv1-vblank-count* 0)
(defparameter *lv1-paused* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *lv1-pause-flags* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *lv1-irq-bmp* (make-array 2 :element-type 'u64 :initial-element 0))

;; highmem allocation table (up to 16 regions, freed on lv1_release_memory for kexec)
(declaim (type (simple-array u64 (16)) *lv1-reg-base* *lv1-reg-size*)
         (type (simple-array u8 (16)) *lv1-reg-used*))
(defparameter *lv1-reg-base* (make-array 16 :element-type 'u64 :initial-element 0))
(defparameter *lv1-reg-size* (make-array 16 :element-type 'u64 :initial-element 0))
(defparameter *lv1-reg-used* (make-array 16 :element-type 'u8 :initial-element 0))

;; unnamed hypercall logging (once per number, 0..255)
(declaim (type (simple-array u8 (256)) *lv1-unimp-said*))
(defparameter *lv1-unimp-said* (make-array 256 :element-type 'u8 :initial-element 0))

;; what a described hypercall is asked for and answers without describing it (a device, an attribute, a command), said
;; once each: the call's number and the value it was asked for
(declaim (type u32 *lv1-asked-n*) (type (simple-array u8 (64)) *lv1-asked-call*)
         (type (simple-array u64 (64)) *lv1-asked*))
(defparameter *lv1-asked-n* 0)
(defparameter *lv1-asked-call* (make-array 64 :element-type 'u8 :initial-element 0))
(defparameter *lv1-asked* (make-array 64 :element-type 'u64 :initial-element 0))

(defun lv1-first-p (call v)
  "does hypercall CALL meet V for the first time? (64 are kept; past them nothing is new, which is said)"
  (declare (type u8 call) (type u64 v))
  (dotimes (i *lv1-asked-n*)
    (when (and (= (aref *lv1-asked-call* i) call) (= (aref *lv1-asked* i) v)) (return-from lv1-first-p nil)))
  (cond ((< *lv1-asked-n* 64)
         (setf (aref *lv1-asked-call* *lv1-asked-n*) call (aref *lv1-asked* *lv1-asked-n*) v)
         (setq *lv1-asked-n* (+ *lv1-asked-n* 1))
         (when (= *lv1-asked-n* 64)
           (say 1 "ps3: lv1: 64 things not described were asked for: later ones are not named"))
         t)
        (t nil)))

;; dynamic repository nodes (created by guest via lv1_create_repository_node, e.g., kexec)
(defconstant +lv1-repo-max+ 64)
(declaim (type u32 *lv1-repo-n* *lv1-repo-miss*)
         (type (simple-array u64 (64)) *lv1-rn1* *lv1-rn2* *lv1-rn3* *lv1-rn4* *lv1-rv1* *lv1-rv2*)
         (type (simple-array u8 (64)) *lv1-rused*))
(defparameter *lv1-repo-n* 0)
(defparameter *lv1-repo-miss* 0)
(defparameter *lv1-rn1* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *lv1-rn2* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *lv1-rn3* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *lv1-rn4* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *lv1-rv1* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *lv1-rv2* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *lv1-rused* (make-array 64 :element-type 'u8 :initial-element 0))

;; interrupt outlets and plugs: outlet 1..127 -> (thread, plug, active)
(defconstant +lv1-outlet-max+ 128)
(declaim (type u32 *lv1-outlet-next*)
         (type (simple-array u8 (128)) *lv1-out-used* *lv1-out-conn* *lv1-out-thr* *lv1-out-plug*))
(defparameter *lv1-outlet-next* 1)
(defparameter *lv1-out-used* (make-array 128 :element-type 'u8 :initial-element 0))
(defparameter *lv1-out-conn* (make-array 128 :element-type 'u8 :initial-element 0))
(defparameter *lv1-out-thr* (make-array 128 :element-type 'u8 :initial-element 0))
(defparameter *lv1-out-plug* (make-array 128 :element-type 'u8 :initial-element 0))

;; device event port bindings (bus 4 = storage, dev 1 = BD-ROM, dev 2 = HDD, dev ~0 = notify)
(declaim (type u32 *lv1-bd-outlet* *lv1-hdd-outlet* *lv1-notify-outlet* *lv1-notify-idx*
               *lv1-vuart-outlet* *lv1-gpu-outlet* *lv1-ohci-outlet*))
(defparameter *lv1-bd-outlet* 0)
(defparameter *lv1-hdd-outlet* 0)
(defparameter *lv1-notify-outlet* 0)
(defparameter *lv1-notify-idx* 0)
(defparameter *lv1-vuart-outlet* 0)
(defparameter *lv1-gpu-outlet* 0)
(defparameter *lv1-ohci-outlet* 0)

;; storage block media for LV1 (reusing dev.storage.blk)
(declaim (type dev.storage.blk:blk *lv1-bd* *lv1-hdd*)
         (type u32 *lv1-bd-open* *lv1-hdd-open* *lv1-sec-buf* *lv1-atapi-said*)
         (type u64 *lv1-stor-tag* *lv1-bd-last-tag* *lv1-bd-last-st* *lv1-hdd-last-tag* *lv1-hdd-last-st*
               *lv1-notify-last-tag* *lv1-notify-last-st*))
(defparameter *lv1-bd* (dev.storage.blk:make-blk))
(defparameter *lv1-hdd* (dev.storage.blk:make-blk))
(defparameter *lv1-bd-open* 0)
(defparameter *lv1-hdd-open* 0)
(defparameter *lv1-sec-buf* 0)
(defparameter *lv1-atapi-said* 0)
(defparameter *lv1-stor-tag* 1)
(defparameter *lv1-bd-last-tag* 0)
(defparameter *lv1-bd-last-st* 0)
(defparameter *lv1-hdd-last-tag* 0)
(defparameter *lv1-hdd-last-st* 0)
(defparameter *lv1-notify-last-tag* 0)
(defparameter *lv1-notify-last-st* 0)

;; VUART state: 3 ports (0 = avset, 1 = unused, 2 = sysmgr), 4 KiB RX ring per port
(defconstant +vuart-ring+ 4096)
(declaim (type u64 *lv1-vuart-bmp*)
         (type (simple-array u8 (12288)) *vuart-rx*)
         (type (simple-array u32 (3)) *vuart-rx-r* *vuart-rx-w* *vuart-rx-n* *vuart-imask* *vuart-txtrig* *vuart-rxtrig*))
(defparameter *lv1-vuart-bmp* 0)
(defparameter *vuart-rx* (make-array 12288 :element-type 'u8 :initial-element 0))
(defparameter *vuart-rx-r* (make-array 3 :element-type 'u32 :initial-element 0))
(defparameter *vuart-rx-w* (make-array 3 :element-type 'u32 :initial-element 0))
(defparameter *vuart-rx-n* (make-array 3 :element-type 'u32 :initial-element 0))
(defparameter *vuart-imask* (make-array 3 :element-type 'u32 :initial-element 0))
(defparameter *vuart-txtrig* (make-array 3 :element-type 'u32 :initial-element 1))
(defparameter *vuart-rxtrig* (make-array 3 :element-type 'u32 :initial-element 1))

;; GPU / ps3fb state
(declaim (type u32 *lv1-gpu-open* *lv1-fb-w* *lv1-fb-h* *lv1-fb-stride* *lv1-fb-dirty* *lv1-blit-said*)
         (type u64 *lv1-fb-xdr* *lv1-fb-ioif* *lv1-fb-src-off* *lv1-gpu-vram-size*)
         (type (simple-array u64 (8)) *lv1-iomap-ioif* *lv1-iomap-xdr* *lv1-iomap-size*)
         (type (simple-array u8 (8)) *lv1-iomap-used*))
(defparameter *lv1-gpu-open* 0)
(defparameter *lv1-fb-w* 1280)
(defparameter *lv1-fb-h* 720)
(defparameter *lv1-fb-stride* 5120)
(defparameter *lv1-fb-dirty* 0)
(defparameter *lv1-blit-said* 0)
(defparameter *lv1-fb-xdr* 0)
(defparameter *lv1-fb-ioif* #x0D000000)
(defparameter *lv1-fb-src-off* #x10000)
(defparameter *lv1-gpu-vram-size* #x01200000)
(defparameter *lv1-iomap-ioif* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *lv1-iomap-xdr* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *lv1-iomap-size* (make-array 8 :element-type 'u64 :initial-element 0))
(defparameter *lv1-iomap-used* (make-array 8 :element-type 'u8 :initial-element 0))

(defun lv1-iomap-clear ()
  (dotimes (i 8)
    (setf (aref *lv1-iomap-used* i) 0 (aref *lv1-iomap-ioif* i) 0
          (aref *lv1-iomap-xdr* i) 0 (aref *lv1-iomap-size* i) 0))
  nil)

(defun lv1-iomap-set (ioif xdr size)
  (declare (type u64 ioif xdr size))
  (let ((slot 8))
    (declare (type u32 slot))
    (dotimes (i 8)
      (when (and (= (aref *lv1-iomap-used* i) 1) (= (aref *lv1-iomap-ioif* i) ioif))
        (setq slot i)))
    (when (= slot 8)
      (dotimes (i 8) (when (and (= slot 8) (= (aref *lv1-iomap-used* i) 0)) (setq slot i))))
    (when (< slot 8)
      (setf (aref *lv1-iomap-used* slot) 1 (aref *lv1-iomap-ioif* slot) ioif
            (aref *lv1-iomap-xdr* slot) xdr (aref *lv1-iomap-size* slot) size)))
  nil)

(defun lv1-iomap-resolve (ioif-addr)
  "resolve GPU IOIF address to XDR base and offset, updating *lv1-fb-xdr* and *lv1-fb-src-off*"
  (declare (type u64 ioif-addr))
  (let ((hit 0))
    (declare (type u32 hit))
    (dotimes (i 8)
      (when (and (= hit 0) (= (aref *lv1-iomap-used* i) 1)
                 (>= ioif-addr (aref *lv1-iomap-ioif* i))
                 (< ioif-addr (+ (aref *lv1-iomap-ioif* i) (aref *lv1-iomap-size* i))))
        (setq *lv1-fb-ioif* (aref *lv1-iomap-ioif* i)
              *lv1-fb-xdr* (aref *lv1-iomap-xdr* i)
              *lv1-fb-src-off* (- ioif-addr (aref *lv1-iomap-ioif* i))
              hit 1)))
    (when (= hit 0)
      (setq *lv1-fb-src-off* (if (>= ioif-addr *lv1-fb-ioif*) (- ioif-addr *lv1-fb-ioif*) ioif-addr))))
  nil)

;;; ---- reset & storage open --------------------------------------------------------------------------

(defun lv1-open-media ()
  "open --bd and --hdd into *lv1-bd* / *lv1-hdd* once for LV1 storage hypercalls"
  (when (and (= *lv1-bd-open* 0) (/= *opt-bd* +patac-no-arg+))
    (let* ((p (stage-alloc 4096)) (n (host-arg *opt-bd* p 4000)))
      (declare (type u32 p) (type s32 n))
      (if (and (> n 0) (= (dev.storage.blk:blk-open *lv1-bd* p (wrap 32 n) 2048) 1))
          (progn (setq *lv1-bd-open* 1)
                 (say 1 "ps3: lv1: BD-ROM opened (" (udec (floor (dev.storage.blk:blk-bytes *lv1-bd*) 2048)) " sectors)"))
          (say 0 "ps3: lv1: --bd could not be opened"))))
  (when (and (= *lv1-hdd-open* 0) (/= *opt-hdd* +patac-no-arg+))
    (let* ((p (stage-alloc 4096)) (n (host-arg *opt-hdd* p 4000)))
      (declare (type u32 p) (type s32 n))
      (if (and (> n 0) (= (dev.storage.blk:blk-open *lv1-hdd* p (wrap 32 n) 512) 1))
          (progn (setq *lv1-hdd-open* 1)
                 ;; where its writes go, as for the disk of patac.lisp: IMAGE.xov, or the image itself with --hdd-rw
                 (when (<= (dev.storage.blk:blk-bytes *lv1-hdd*) dev.storage.blk:+blk-overlay-max+)
                   (dev.storage.blk:blk-set-overlay *lv1-hdd* (ash 1 38)))
                 (dev.storage.blk:blk-disk-store *lv1-hdd* 0 p (wrap 32 n) *opt-hdd-rw*)
                 (unless (dev.storage.blk:blk-writable-p *lv1-hdd*)
                   (say 0 "ps3: lv1: --hdd takes no writes: they are refused (LV1_DENIED_BY_POLICY)"))
                 (say 1 "ps3: lv1: HDD opened (" (udec (floor (dev.storage.blk:blk-bytes *lv1-hdd*) 512)) " sectors)"))
          (say 0 "ps3: lv1: --hdd could not be opened"))))
  nil)

(defun lv1-reset ()
  (setq *lv1-halted* 0 *lv1-vas-id* 0 *lv1-vas-next* 1 *lv1-htab-order* 20 *lv1-evict-rr* 0
        *lv1-mem-next* +lv1-rm-size+ *lv1-hcalls* 0 *lv1-vsync-next* (floor +ppu-hz+ 60)
        *lv1-vblank-count* 0 *lv1-repo-n* 0 *lv1-repo-miss* 0 *lv1-outlet-next* 1
        *lv1-bd-outlet* 0 *lv1-hdd-outlet* 0 *lv1-notify-outlet* 0 *lv1-notify-idx* 0
        *lv1-vuart-outlet* 0 *lv1-gpu-outlet* 0 *lv1-ohci-outlet* 0
        *lv1-atapi-said* 0 *lv1-asked-n* 0 *lv1-stor-tag* 1 *lv1-bd-last-tag* 0 *lv1-bd-last-st* 0
        *lv1-hdd-last-tag* 0 *lv1-hdd-last-st* 0 *lv1-notify-last-tag* 0 *lv1-notify-last-st* 0 *lv1-vuart-bmp* 0
        *lv1-gpu-open* 0 *lv1-fb-w* 1280 *lv1-fb-h* 720 *lv1-fb-stride* 5120 *lv1-fb-dirty* 0
        *lv1-blit-said* 0 *lv1-fb-xdr* 0 *lv1-fb-ioif* #x0D000000 *lv1-fb-src-off* #x10000)
  (lv1-iomap-clear)
  (dotimes (i 2)
    (setf (aref *lv1-paused* i) 0 (aref *lv1-pause-flags* i) 0 (aref *lv1-irq-bmp* i) 0))
  (dotimes (i 16)
    (setf (aref *lv1-reg-base* i) 0 (aref *lv1-reg-size* i) 0 (aref *lv1-reg-used* i) 0))
  (dotimes (i 256) (setf (aref *lv1-unimp-said* i) 0))
  (dotimes (i +lv1-repo-max+) (setf (aref *lv1-rused* i) 0))
  (dotimes (i +lv1-outlet-max+)
    (setf (aref *lv1-out-used* i) 0 (aref *lv1-out-conn* i) 0
          (aref *lv1-out-thr* i) 0 (aref *lv1-out-plug* i) 0))
  (dotimes (p 3)
    (setf (aref *vuart-rx-r* p) 0 (aref *vuart-rx-w* p) 0 (aref *vuart-rx-n* p) 0
          (aref *vuart-imask* p) 0 (aref *vuart-txtrig* p) 1 (aref *vuart-rxtrig* p) 1))
  (when (= *lv1-sec-buf* 0) (setq *lv1-sec-buf* (stage-alloc 4096)))
  (when (= *lv1-active* 1) (lv1-open-media))
  nil)

;;; ---- interrupt bitmap & outlets --------------------------------------------------------------------

(defun lv1-alloc-outlet ()
  "allocate an unused outlet ID 1..127, or 0 if full"
  (let ((found 0))
    (declare (type u32 found))
    (dotimes (k 127)
      (let ((id (+ 1 (mod (+ *lv1-outlet-next* k) 127))))
        (declare (type u32 id))
        (when (and (= found 0) (= (aref *lv1-out-used* id) 0))
          (setf (aref *lv1-out-used* id) 1 (aref *lv1-out-conn* id) 0)
          (setq *lv1-outlet-next* (+ 1 (mod id 127)) found id))))
    found))

(defun lv1-free-outlet (id)
  (declare (type u64 id))
  (when (and (> id 0) (< id +lv1-outlet-max+))
    (setf (aref *lv1-out-used* id) 0 (aref *lv1-out-conn* id) 0))
  nil)

(defun lv1-raise-outlet (outlet)
  "assert the plug connected to OUTLET in its thread's IRQ bitmap, waking that thread if paused"
  (declare (type u64 outlet))
  (when (and (> outlet 0) (< outlet +lv1-outlet-max+) (= (aref *lv1-out-conn* outlet) 1))
    (let* ((thr (aref *lv1-out-thr* outlet))
           (plug (aref *lv1-out-plug* outlet))
           (bmp (aref *lv1-irq-bmp* thr)))
      (declare (type u32 thr plug) (type u64 bmp))
      (when (and (/= bmp 0) (< plug 64))
        (let ((st (phys-read bmp 8)))
          (declare (type u64 st))
          (phys-write bmp 8 (logior st (ash 1 (- 63 plug))))
          (setf (aref *lv1-paused* thr) 0)))))
  nil)

(defun lv1-irq-pending (k)
  "1 when thread K has an unmasked pending IRQ in its state bitmap"
  (declare (type u32 k))
  (let ((bmp (aref *lv1-irq-bmp* k)))
    (declare (type u64 bmp))
    (if (= bmp 0)
        0
        (let ((st (phys-read bmp 8)) (mk (phys-read (+ bmp 32) 8)))
          (declare (type u64 st mk))
          (if (/= (logand st mk) 0) 1 0)))))

(defun lv1-check-wake (k cpu)
  "wake paused thread K if an IRQ is pending or (with flags=0) its decrementer is pending"
  (declare (type u32 k) (type ppu cpu))
  (when (= (aref *lv1-paused* k) 1)
    (when (or (= (lv1-irq-pending k) 1)
              (and (= (aref *lv1-pause-flags* k) 0) (= (isa.ppc::ppc64-dec-pending cpu) 1)))
      (setf (aref *lv1-paused* k) 0)))
  nil)

;;; ---- VUART (port 0 = avset, port 2 = sysmgr) -------------------------------------------------------

(defun vuart-update-bmp ()
  "update ports_bmp at *lv1-vuart-bmp* and fire VUART IRQ if any enabled port needs service"
  (let ((bits 0))
    (declare (type u64 bits))
    (dotimes (p 3)
      (let ((im (aref *vuart-imask* p)) (rxn (aref *vuart-rx-n* p)))
        (declare (type u32 im rxn))
        ;; TX always ready (bit 0), RX ready when rxn >= rxtrig (bit 1)
        (let ((st (logior 1 (if (and (> rxn 0) (>= rxn (aref *vuart-rxtrig* p))) 2 0))))
          (declare (type u32 st))
          (when (/= (logand st im) 0)
            (setq bits (logior bits (ash 1 (- 63 p))))))))
    (when (/= *lv1-vuart-bmp* 0)
      (phys-write *lv1-vuart-bmp* 8 bits))
    (when (/= bits 0)
      (lv1-raise-outlet *lv1-vuart-outlet*)))
  nil)

(defun vuart-rx-push (p b)
  (declare (type u32 p b))
  (when (and (< p 3) (< (aref *vuart-rx-n* p) +vuart-ring+))
    (let ((w (aref *vuart-rx-w* p)))
      (declare (type u32 w))
      (setf (aref *vuart-rx* (+ (* p +vuart-ring+) w)) (logand b #xFF)
            (aref *vuart-rx-w* p) (logand (+ w 1) (- +vuart-ring+ 1))
            (aref *vuart-rx-n* p) (+ (aref *vuart-rx-n* p) 1))))
  nil)

(defun vuart-rx-pop (p)
  (declare (type u32 p))
  (if (or (>= p 3) (= (aref *vuart-rx-n* p) 0))
      0
      (let* ((r (aref *vuart-rx-r* p))
             (b (aref *vuart-rx* (+ (* p +vuart-ring+) r))))
        (declare (type u32 r b))
        (setf (aref *vuart-rx-r* p) (logand (+ r 1) (- +vuart-ring+ 1))
              (aref *vuart-rx-n* p) (- (aref *vuart-rx-n* p) 1))
        b)))

(defun vuart-rx-u16 (p v)
  (declare (type u32 p v))
  (vuart-rx-push p (ldb (byte 8 8) v))
  (vuart-rx-push p (ldb (byte 8 0) v))
  nil)

(defun vuart-rx-u32 (p v)
  (declare (type u32 p) (type u64 v))
  (vuart-rx-push p (ldb (byte 8 24) v))
  (vuart-rx-push p (ldb (byte 8 16) v))
  (vuart-rx-push p (ldb (byte 8 8) v))
  (vuart-rx-push p (ldb (byte 8 0) v))
  nil)

(defun vuart-av-reply (ver cid status payload-bytes)
  "push a ps3av reply: 4-byte hdr (version:16, size:16 = 8+payload) then cid|0x80000000, status, payload zeros"
  (declare (type u32 ver cid status payload-bytes))
  (vuart-rx-u16 0 ver)
  (vuart-rx-u16 0 (+ 8 payload-bytes))
  (vuart-rx-u32 0 (logior cid #x80000000))
  (vuart-rx-u32 0 status)
  (dotimes (i payload-bytes) (vuart-rx-push 0 0))
  nil)

(defun vuart-av-handle (buf len)
  "handle a ps3av packet written to VUART port 0 ([LINUX37] drivers/ps3/ps3av.c, asm/ps3av.h)"
  (declare (type u64 buf len))
  (when (>= len 8)
    (let ((ver (phys-read buf 2)) (cid (phys-read (+ buf 4) 4)))
      (declare (type u64 ver cid))
      (cond
        ;; PS3AV_CID_AV_GET_HW_CONF (0x00000003): reply body = cid(4)+status(4)+num_hdmi(2)+num_avmulti(2)+num_spdif(2)+pad(2) = 16
        ((= cid #x00000003)
         (vuart-rx-u16 0 (wrap 32 ver)) (vuart-rx-u16 0 16)
         (vuart-rx-u32 0 (logior (wrap 32 cid) #x80000000)) (vuart-rx-u32 0 0)
         (vuart-rx-u16 0 1) (vuart-rx-u16 0 1) (vuart-rx-u16 0 1) (vuart-rx-u16 0 0))
        ;; PS3AV_CID_AV_GET_MONITOR_INFO (0x00000004): body = cid(4)+status(4)+ps3av_info_monitor(256) = 264
        ((= cid #x00000004)
         (let ((head (if (>= len 10) (phys-read (+ buf 8) 2) 0)))
           (declare (type u64 head))
           (vuart-rx-u16 0 (wrap 32 ver)) (vuart-rx-u16 0 264)
           (vuart-rx-u32 0 (logior (wrap 32 cid) #x80000000)) (vuart-rx-u32 0 0)
           ;; ps3av_info_monitor (256 bytes packed): avport(1), monitor_id(10), monitor_type(1: 1=HDMI), monitor_name(16)
           (vuart-rx-push 0 (wrap 32 head))
           (dotimes (i 10) (vuart-rx-push 0 0))
           (vuart-rx-push 0 (if (= head 0) 1 0))
           (dotimes (i 16) (vuart-rx-push 0 0))
           ;; res_60 (8): res_bits=0x001F (480i..1080p), native=0x0004 (720p)
           (vuart-rx-u32 0 #x0000001F) (vuart-rx-u32 0 #x00000004)
           ;; res_50 (8), res_other (8), res_vesa (8)
           (vuart-rx-u32 0 #x0000001F) (vuart-rx-u32 0 0)
           (vuart-rx-u32 0 0) (vuart-rx-u32 0 0)
           (vuart-rx-u32 0 0) (vuart-rx-u32 0 0)
           ;; ps3av_info_cs (4): rgb=1, yuv444=1, yuv422=1, pad=0
           (vuart-rx-push 0 1) (vuart-rx-push 0 1) (vuart-rx-push 0 1) (vuart-rx-push 0 0)
           ;; ps3av_info_color (20) + supported_ai(1) + speaker_info(1) + num_audio(1) + reserved(169) = 192 bytes
           (dotimes (i 192) (vuart-rx-push 0 0))))
        ;; all other AV commands (INIT, FIN, VIDEO_INIT, VIDEO_MODE, MUTE, AUDIO_INIT, etc.): status 0
        (t
         (when (lv1-first-p 163 cid)
           (say 1 "ps3: lv1: AV command " (hex cid 8) " has no effect described: status 0"))
         (vuart-av-reply (wrap 32 ver) (wrap 32 cid) 0 4)))
      (vuart-update-bmp)))
  nil)

(defun vuart-sysmgr-handle (buf len)
  "handle a sysmgr packet written to VUART port 2 ([LINUX37] drivers/ps3/ps3-sys-manager.c)"
  (declare (type u64 buf len))
  (when (>= len 16)
    (let ((ver (phys-read buf 1)) (size (phys-read (+ buf 1) 1)) (sid (phys-read (+ buf 2) 2)))
      (declare (type u64 ver size sid))
      (say 2 "ps3: lv1: sysmgr packet ver " (udec ver) " size " (udec size) " sid " (hex sid 4))))
  nil)

;;; ---- repository ([LINUX37] ps3/repository.c) -------------------------------------------------------

(defmacro repo-str (s)
  "pack up to 8 ASCII characters S into a big-endian u64 (zero-padded on the right)"
  (let ((v 0))
    (dotimes (i (min (length s) 8))
      (setq v (logior v (ash (char-code (char s i)) (* 8 (- 7 i))))))
    v))

(defmacro repo-first (s idx)
  "make_first_field(S, IDX): top 4 bytes shifted right 32, plus IDX"
  `(+ (ash (repo-str ,s) -32) ,idx))

(defun repo-read (lpar n1 n2 n3 n4 cpu)
  "look up repository node (N1, N2, N3, N4) -> 0 (v1 in r4, v2 in r5) or +LV1-NO-ENTRY+"
  (declare (type u64 lpar n1 n2 n3 n4) (type ppu cpu) (ignore lpar))
  ;; first check dynamic nodes created by the guest
  (dotimes (i *lv1-repo-n*)
    (when (and (= (aref *lv1-rused* i) 1)
               (= (aref *lv1-rn1* i) n1) (= (aref *lv1-rn2* i) n2)
               (= (aref *lv1-rn3* i) n3) (= (aref *lv1-rn4* i) n4))
      (setf (aref (ppu-gpr cpu) 4) (aref *lv1-rv1* i)
            (aref (ppu-gpr cpu) 5) (aref *lv1-rv2* i))
      (return-from repo-read +lv1-success+)))
  (let ((ok 1) (v1 0) (v2 0)
        (bd-blks (if (= *lv1-bd-open* 1) (floor (dev.storage.blk:blk-bytes *lv1-bd*) 2048) 0))
        (hdd-blks (if (= *lv1-hdd-open* 1) (floor (dev.storage.blk:blk-bytes *lv1-hdd*) 512) 0))
        (ndevs (+ *lv1-bd-open* *lv1-hdd-open*)))
    (declare (type u32 ok ndevs) (type u64 v1 v2 bd-blks hdd-blks))
    (cond
      ;; bi.*
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "pun")) (= n3 0) (= n4 0)) (setq v1 1))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (+ (repo-str "pu") 0)) (= n3 0) (= n4 0)) (setq v1 +lv1-ppe-id+))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "pu")) (= n3 +lv1-ppe-id+) (= n4 (repo-str "rm_base"))) (setq v1 0))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "pu")) (= n3 +lv1-ppe-id+) (= n4 (repo-str "rm_size"))) (setq v1 +lv1-rm-size+))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "rgntotal")) (= n3 0) (= n4 0)) (setq v1 +lv1-ram-total+))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "spun")) (= n3 0) (= n4 0)) (setq v1 0))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "spursvn")) (= n3 0) (= n4 0)) (setq v1 0))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "boot_dat")) (= n3 (repo-str "address")) (= n4 0)) (setq v1 +lv1-bootdat-pa+))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "boot_dat")) (= n3 (repo-str "size")) (= n4 0)) (setq v1 +lv1-bootdat-size+))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "vir_uart")) (= n3 (repo-str "port")) (= n4 (repo-str "avset"))) (setq v1 0))
      ((and (= n1 (repo-first "bi" 0)) (= n2 (repo-str "vir_uart")) (= n3 (repo-str "port")) (= n4 (repo-str "sysmgr"))) (setq v1 2))
      ;; ben / be.*
      ((and (= n1 (repo-first "ben" 0)) (= n2 0) (= n3 0) (= n4 0)) (setq v1 1))
      ((and (= n1 (repo-first "be" 0)) (= n2 0) (= n3 0) (= n4 0)) (setq v1 0))
      ((and (= n1 (repo-first "be" 0)) (= n2 0) (= n3 (repo-str "clock")) (= n4 0)) (setq v1 +tb-hz+))
      ((and (= n1 (repo-first "be" 0)) (= n2 0) (= n3 (repo-str "lpm")) (= n4 (repo-str "priv"))) (setq v1 0 v2 0))
      ;; highmem: 0 pre-allocated regions (Linux allocates via lv1_allocate_memory)
      ((and (= n1 (repo-first "highmem" 0)) (= n2 (repo-str "region")) (= n3 (repo-str "count")) (= n4 0)) (setq v1 0))
      ;; bus 0: storage bus (PS3_BUS_TYPE_STORAGE = 5, bus_id = 4)
      ((and (= n1 (repo-first "bus" 0)) (= n2 (repo-str "id")) (= n3 0) (= n4 0)) (setq v1 4))
      ((and (= n1 (repo-first "bus" 0)) (= n2 (repo-str "type")) (= n3 0) (= n4 0)) (setq v1 5))
      ((and (= n1 (repo-first "bus" 0)) (= n2 (repo-str "num_dev")) (= n3 0) (= n4 0)) (setq v1 ndevs))
      ;; bus 0 dev 0: BD-ROM (dev_id = 1, dev_type = 5 PS3_DEV_TYPE_STOR_ROM) when --bd is given
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (repo-str "id")) (= n4 0)) (setq v1 1))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (repo-str "type")) (= n4 0)) (setq v1 5))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (+ (repo-str "intr") 0)) (= n4 0))
       (setq v1 2 v2 0))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (repo-str "port")) (= n4 0)) (setq v1 0))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (repo-str "blk_size")) (= n4 0)) (setq v1 2048))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (repo-str "n_blocks")) (= n4 0)) (setq v1 bd-blks))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (repo-str "n_regs")) (= n4 0)) (setq v1 1))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (+ (repo-str "region") 0)) (= n4 (repo-str "id"))) (setq v1 0))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (+ (repo-str "region") 0)) (= n4 (repo-str "start"))) (setq v1 0))
      ((and (= *lv1-bd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") 0)) (= n3 (+ (repo-str "region") 0)) (= n4 (repo-str "size"))) (setq v1 bd-blks))
      ;; bus 0 dev 1 (or 0 if no BD): HDD (dev_id = 2, dev_type = 0 PS3_DEV_TYPE_STOR_DISK) when --hdd is given
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (repo-str "id")) (= n4 0)) (setq v1 2))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (repo-str "type")) (= n4 0)) (setq v1 0))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (+ (repo-str "intr") 0)) (= n4 0))
       (setq v1 2 v2 0))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (repo-str "port")) (= n4 0)) (setq v1 0))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (repo-str "blk_size")) (= n4 0)) (setq v1 512))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (repo-str "n_blocks")) (= n4 0)) (setq v1 hdd-blks))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (repo-str "n_regs")) (= n4 0)) (setq v1 1))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (+ (repo-str "region") 0)) (= n4 (repo-str "id"))) (setq v1 0))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (+ (repo-str "region") 0)) (= n4 (repo-str "start"))) (setq v1 0))
      ((and (= *lv1-hdd-open* 1) (= n1 (repo-first "bus" 0)) (= n2 (+ (repo-str "dev") *lv1-bd-open*)) (= n3 (+ (repo-str "region") 0)) (= n4 (repo-str "size"))) (setq v1 hdd-blks))
      ;; bus 1: Southbridge bus (PS3_BUS_TYPE_SB = 4, bus_id = 1), dev 0 = USB OHCI (PS3_DEV_TYPE_SB_USB = 4)
      ((and (= n1 (repo-first "bus" 1)) (= n2 (repo-str "id")) (= n3 0) (= n4 0)) (setq v1 1))
      ((and (= n1 (repo-first "bus" 1)) (= n2 (repo-str "type")) (= n3 0) (= n4 0)) (setq v1 4))
      ((and (= n1 (repo-first "bus" 1)) (= n2 (repo-str "num_dev")) (= n3 0) (= n4 0)) (setq v1 1))
      ((and (= n1 (repo-first "bus" 1)) (= n2 (+ (repo-str "dev") 0)) (= n3 (repo-str "id")) (= n4 0)) (setq v1 1))
      ((and (= n1 (repo-first "bus" 1)) (= n2 (+ (repo-str "dev") 0)) (= n3 (repo-str "type")) (= n4 0)) (setq v1 4))
      ((and (= n1 (repo-first "bus" 1)) (= n2 (+ (repo-str "dev") 0)) (= n3 (+ (repo-str "intr") 0)) (= n4 0))
       (setq v1 3 v2 +lv1-ohci-irq-id+))
      ((and (= n1 (repo-first "bus" 1)) (= n2 (+ (repo-str "dev") 0)) (= n3 (+ (repo-str "reg") 0)) (= n4 (repo-str "type")))
       (setq v1 3))
      ((and (= n1 (repo-first "bus" 1)) (= n2 (+ (repo-str "dev") 0)) (= n3 (+ (repo-str "reg") 0)) (= n4 (repo-str "data")))
       (setq v1 +lv1-ohci-pa+ v2 +lv1-ohci-size+))
      (t (setq ok 0)))
    (if (= ok 1)
        (progn (setf (aref (ppu-gpr cpu) 4) v1 (aref (ppu-gpr cpu) 5) v2) +lv1-success+)
        (progn
          (when (< *lv1-repo-miss* 32)
            (setq *lv1-repo-miss* (+ *lv1-repo-miss* 1))
            (say 2 "ps3: lv1: repo miss n1=" (hex n1 16) " n2=" (hex n2 16) " n3=" (hex n3 16) " n4=" (hex n4 16)))
          +lv1-no-entry+))))

(defun repo-create (n1 n2 n3 n4 v1 v2)
  (declare (type u64 n1 n2 n3 n4 v1 v2))
  (dotimes (i *lv1-repo-n*)
    (when (and (= (aref *lv1-rused* i) 1)
               (= (aref *lv1-rn1* i) n1) (= (aref *lv1-rn2* i) n2)
               (= (aref *lv1-rn3* i) n3) (= (aref *lv1-rn4* i) n4))
      (setf (aref *lv1-rv1* i) v1 (aref *lv1-rv2* i) v2)
      (return-from repo-create +lv1-success+)))
  (let ((slot *lv1-repo-n*))
    (declare (type u32 slot))
    (dotimes (i *lv1-repo-n*)
      (when (= (aref *lv1-rused* i) 0) (setq slot i) (return)))
    (if (>= slot +lv1-repo-max+)
        +lv1-resource-shortage+
        (progn
          (when (= slot *lv1-repo-n*) (setq *lv1-repo-n* (+ *lv1-repo-n* 1)))
          (setf (aref *lv1-rused* slot) 1
                (aref *lv1-rn1* slot) n1 (aref *lv1-rn2* slot) n2
                (aref *lv1-rn3* slot) n3 (aref *lv1-rn4* slot) n4
                (aref *lv1-rv1* slot) v1 (aref *lv1-rv2* slot) v2)
          +lv1-success+))))

(defun repo-delete (n1 n2 n3 n4)
  (declare (type u64 n1 n2 n3 n4))
  (dotimes (i *lv1-repo-n*)
    (when (and (= (aref *lv1-rused* i) 1)
               (= (aref *lv1-rn1* i) n1) (= (aref *lv1-rn2* i) n2)
               (= (aref *lv1-rn3* i) n3) (= (aref *lv1-rn4* i) n4))
      (setf (aref *lv1-rused* i) 0)
      (return-from repo-delete +lv1-success+)))
  +lv1-no-entry+)

;;; ---- HTAB management ([LINUX37] ps3/htab.c) --------------------------------------------------------

(defun htab-slot-count () (ash 1 (- *lv1-htab-order* 4)))

(defun htab-clear ()
  (let ((n (ash 1 (- *lv1-htab-order* 3))))
    (declare (type u64 n))
    (dotimes (i n) (phys-write (+ +lv1-htab-pa+ (* i 8)) 8 0)))
  nil)

(defun lv1-tlb-flush-all ()
  (dotimes (k +threads+)
    (isa.ppc::ppc64-tlb-flush (aref *threads* k)))
  (setq *hw-flush-due* 1)
  nil)

(defun lv1-tlb-flush-pte (old-v)
  "flush both threads' TLBs after evicting/replacing valid PTE OLD-V; the kernel's links (kern-gen: the segment of SLB
   entry 0) are kept when OLD-V is of neither thread's entry 0"
  (declare (type u64 old-v))
  (let ((vsid (ash old-v -12)) (kern 0))
    (declare (type u64 vsid) (type u8 kern))
    (dotimes (k +threads+)
      (let ((c (aref *threads* k)))
        (when (and (logbitp 27 (aref (ppu-slb-e c) 0)) (= (ash (aref (ppu-slb-v c) 0) -12) vsid))
          (setq kern 1))))
    (if (= kern 1)
        (lv1-tlb-flush-all)
        (dotimes (k +threads+)
          (isa.ppc::ppc64-tlb-flush-user (aref *threads* k)))))
  (setq *hw-flush-due* 1)
  nil)

(defun htab-set-sdr1 (on)
  (declare (type u32 on))
  (let ((sdr (if (= on 1) (logior +lv1-htab-pa+ (- *lv1-htab-order* 18)) 0)))
    (declare (type u64 sdr))
    (dotimes (k +threads+)
      (setf (aref (ppu-spr (aref *threads* k)) isa.ppc::+spr-sdr1+) sdr)
      (isa.ppc::ppc64-tlb-flush (aref *threads* k))))
  nil)

(defun lv1-insert-hpte (group hv hr evict-mask cpu)
  (declare (type u64 group hv hr evict-mask) (type ppu cpu))
  (let* ((slots (htab-slot-count))
         (g1 (logand group (- slots 8)))
         (g2 (logxor g1 (- slots 8)))
         (idx #xFFFFFFFFFFFFFFFF)
         (ev 0) (er 0) (use-v hv))
    (declare (type u64 slots g1 g2 idx ev er use-v))
    ;; search primary PTEG for invalid slot
    (dotimes (i 8)
      (when (= idx #xFFFFFFFFFFFFFFFF)
        (let ((v (phys-read (+ +lv1-htab-pa+ (* (+ g1 i) 16)) 8)))
          (when (= (logand v 1) 0) (setq idx (+ g1 i) use-v (logandc2 hv 2))))))
    ;; search secondary PTEG for invalid slot
    (when (= idx #xFFFFFFFFFFFFFFFF)
      (dotimes (i 8)
        (when (= idx #xFFFFFFFFFFFFFFFF)
          (let ((v (phys-read (+ +lv1-htab-pa+ (* (+ g2 i) 16)) 8)))
            (when (= (logand v 1) 0) (setq idx (+ g2 i) use-v (logior hv 2)))))))
    ;; evict from primary where (v & evict-mask) == 0
    (when (= idx #xFFFFFFFFFFFFFFFF)
      (dotimes (j 8)
        (when (= idx #xFFFFFFFFFFFFFFFF)
          (let* ((i (logand (+ *lv1-evict-rr* j) 7))
                 (v (phys-read (+ +lv1-htab-pa+ (* (+ g1 i) 16)) 8)))
            (when (= (logand v evict-mask) 0)
              (setq idx (+ g1 i) ev v er (phys-read (+ +lv1-htab-pa+ (* (+ g1 i) 16) 8) 8)
                    use-v (logandc2 hv 2) *lv1-evict-rr* (logand (+ i 1) 7)))))))
    ;; evict from secondary where (v & evict-mask) == 0
    (when (= idx #xFFFFFFFFFFFFFFFF)
      (dotimes (j 8)
        (when (= idx #xFFFFFFFFFFFFFFFF)
          (let* ((i (logand (+ *lv1-evict-rr* j) 7))
                 (v (phys-read (+ +lv1-htab-pa+ (* (+ g2 i) 16)) 8)))
            (when (= (logand v evict-mask) 0)
              (setq idx (+ g2 i) ev v er (phys-read (+ +lv1-htab-pa+ (* (+ g2 i) 16) 8) 8)
                    use-v (logior hv 2) *lv1-evict-rr* (logand (+ i 1) 7)))))))
    (if (= idx #xFFFFFFFFFFFFFFFF)
        +lv1-resource-shortage+
        (progn
          (phys-write (+ +lv1-htab-pa+ (* idx 16)) 8 use-v)
          (phys-write (+ +lv1-htab-pa+ (* idx 16) 8) 8 hr)
          (when (/= (logand ev 1) 0) (lv1-tlb-flush-pte ev))
          (setf (aref (ppu-gpr cpu) 4) idx (aref (ppu-gpr cpu) 5) ev (aref (ppu-gpr cpu) 6) er)
          +lv1-success+))))

;;; ---- storage (BD-ROM & HDD, [LINUX37] drivers/scsi/ps3rom.c, drivers/ps3/ps3stor_lib.c) ------------

(defun lv1-blocks-p (m bs start count)
  "are the COUNT blocks of BS bytes from START on the medium M? (BLK-READ gives zeros past its end)"
  (declare (type dev.storage.blk:blk m) (type u32 bs) (type u64 start count))
  (let ((n (floor (+ (dev.storage.blk:blk-bytes m) (- bs 1)) bs)))
    (declare (type u64 n))
    (and (<= count n) (<= start (- n count)))))

(defun lv1-bd-read-sectors (start count dst)
  (declare (type u64 start count dst))
  (dotimes (s count)
    (dev.storage.blk:blk-read *lv1-bd* (+ start s) *lv1-sec-buf*)
    (dotimes (i 2048)
      (phys-write (+ dst (* s 2048) i) 1 (mem-read 8 (+ *lv1-sec-buf* i)))))
  nil)

(defun lv1-hdd-read-sectors (start count dst)
  (declare (type u64 start count dst))
  (dotimes (s count)
    (dev.storage.blk:blk-read *lv1-hdd* (+ start s) *lv1-sec-buf*)
    (dotimes (i 512)
      (phys-write (+ dst (* s 512) i) 1 (mem-read 8 (+ *lv1-sec-buf* i)))))
  nil)

(defun lv1-hdd-write-sectors (start count src)
  (declare (type u64 start count src))
  (dotimes (s count)
    (dotimes (i 512)
      (mem-write 8 (+ *lv1-sec-buf* i) (wrap 8 (phys-read (+ src (* s 512) i) 1))))
    (dev.storage.blk:blk-write *lv1-hdd* (+ start s) *lv1-sec-buf*))
  nil)

;; the status of a command that ends in CHECK CONDITION, as ps3rom.c reads it (decode_lv1_status): the SCSI status 02h,
;; the sense key 5 (ILLEGAL REQUEST), ASC and ASCQ
(defconstant +atapi-bad-opcode+ #x02052000)
(defconstant +atapi-bad-lba+ #x02052100)
(defconstant +atapi-bad-field+ #x02052400)

(defun lv1-atapi-read (lba count dst dlen)
  "READ of COUNT sectors to the DLEN bytes at DST -> the command's status"
  (declare (type u64 lba count dst dlen))
  (cond ((not (lv1-blocks-p *lv1-bd* 2048 lba count)) +atapi-bad-lba+)
        ((> (* count 2048) dlen) +atapi-bad-field+)
        (t (lv1-bd-read-sectors lba count dst) 0)))

(defmacro lv1-atapi-put-str (dst off s)
  `(progn ,@(loop for i from 0 below (length s)
                  collect `(phys-write (+ ,dst ,off ,i) 1 ,(char-code (char s i))))))

;;; the packet ([MMC5] each command's table), its bytes the first of ps3rom's command block at AT in guest memory. OP,
;;; the first, is read before the data buffer is cleared, which may lie over the block
(defcommands lv1-atapi
  :width 8 :with ((at u64) (op u64) (dst u64) (dlen u64) (blks u64))
  :items ((k) (wrap 8 (if (= k 0) op (phys-read (+ at k) 1)))) :answers u32
  :unknown ((when (lv1-first-p 248 (item 0))
              (say 1 "ps3: lv1: ATAPI opcode " (hex (item 0) 2) " (len " (udec dlen) ") is not described: ILLEGAL REQUEST"))
            +atapi-bad-opcode+)
  :doc "the packet commands of the drive lv1 gives ps3rom")

(definsn lv1-atapi test-unit-ready "00000000" (:doc "TEST UNIT READY") 0)
(definsn lv1-atapi prevent-allow "00011110" (:doc "PREVENT ALLOW MEDIUM REMOVAL") 0)
(definsn lv1-atapi start-stop-unit "00011011" (:doc "START STOP UNIT") 0)
(definsn lv1-atapi request-sense "00000011" (:doc "REQUEST SENSE")
  (when (>= dlen 18)
    (phys-write dst 1 #x70) (phys-write (+ dst 7) 1 10))
  0)
(definsn lv1-atapi inquiry "00010010" (:doc "INQUIRY")
  (when (>= dlen 36)
    (phys-write dst 1 #x05)             ; CD/DVD-ROM
    (phys-write (+ dst 1) 1 #x80)       ; removable
    (phys-write (+ dst 2) 1 #x05)       ; SPC-3
    (phys-write (+ dst 3) 1 #x02)       ; response data format 2
    (phys-write (+ dst 4) 1 31)         ; additional length
    (lv1-atapi-put-str dst 8  "SONY    ")
    (lv1-atapi-put-str dst 16 "PS3 BD-ROM      ")
    (lv1-atapi-put-str dst 32 "1.00"))
  0)
(definsn lv1-atapi read-capacity "00100101" (:doc "READ CAPACITY (10)")
  (when (>= dlen 8)
    (phys-write dst 4 (if (> blks 0) (- blks 1) 0))
    (phys-write (+ dst 4) 4 2048))
  0)
(definsn lv1-atapi read-10 "00101000 -------- lba:32 -------- length:16" (:doc "READ (10)")
  (lv1-atapi-read lba length dst dlen))
(definsn lv1-atapi read-12 "10101000 -------- lba:32 length:32" (:doc "READ (12)")
  (lv1-atapi-read lba length dst dlen))
(definsn lv1-atapi read-toc "01000011 ------ msf:1 -" (:doc "READ TOC: a single data track 1 and the lead-out AAh")
  (when (>= dlen 12)
    (phys-write dst 2 18) (phys-write (+ dst 2) 1 1) (phys-write (+ dst 3) 1 1)
    ;; track 1 descriptor
    (when (>= dlen 12)
      (phys-write (+ dst 5) 1 #x14) (phys-write (+ dst 6) 1 1)
      (phys-write (+ dst 8) 4 (if (= msf 1) #x00000200 0)))
    ;; leadout descriptor
    (when (>= dlen 20)
      (phys-write (+ dst 13) 1 #x14) (phys-write (+ dst 14) 1 #xAA)
      (phys-write (+ dst 16) 4 blks)))
  0)
(definsn lv1-atapi get-configuration "01000110" (:doc "GET CONFIGURATION: the current profile 0010h DVD-ROM")
  (when (>= dlen 8)
    (phys-write dst 4 4) (phys-write (+ dst 6) 2 #x0010))
  0)
(definsn lv1-atapi get-event-status "01001010" (:doc "GET EVENT STATUS NOTIFICATION: media class 4, media present")
  (when (>= dlen 8)
    (phys-write dst 2 6) (phys-write (+ dst 2) 1 4) (phys-write (+ dst 3) 1 #x10)
    (phys-write (+ dst 5) 1 2))
  0)
(definsn lv1-atapi read-disc-information "01010001" (:doc "READ DISC INFORMATION: a complete disc, 1 session, 1 track")
  (when (>= dlen 32)
    (phys-write dst 2 32) (phys-write (+ dst 2) 1 #x0E)
    (phys-write (+ dst 3) 1 1) (phys-write (+ dst 4) 1 1)
    (phys-write (+ dst 5) 1 1) (phys-write (+ dst 6) 1 1))
  0)
(definsn lv1-atapi read-track-information "01010010" (:doc "READ TRACK INFORMATION: track 1 of BLKS blocks")
  (when (>= dlen 28)
    (phys-write dst 2 34) (phys-write (+ dst 2) 1 1) (phys-write (+ dst 3) 1 1)
    (phys-write (+ dst 5) 1 #x04) (phys-write (+ dst 6) 1 #x01)
    (phys-write (+ dst 8) 4 0) (phys-write (+ dst 24) 4 blks))
  0)
(definsn lv1-atapi mode-sense-10 "01011010" (:doc "MODE SENSE (10)")
  (when (>= dlen 8)
    (phys-write dst 2 6) (phys-write (+ dst 2) 1 #x70))
  0)
(define-commands lv1-atapi :run lv1-atapi-run)

(defun lv1-atapi-exec (in-lpar out-lpar out-len)
  "execute a SCSI/ATAPI command block from ps3rom -> async status (0 = ok)"
  (declare (type u64 in-lpar out-lpar out-len))
  (let* ((op (phys-read in-lpar 1))
         (buf (phys-read (+ in-lpar 56) 8))
         (arglen (phys-read (+ in-lpar 64) 4))
         (dst (if (/= buf 0) buf out-lpar))
         (dlen (if (/= arglen 0) arglen out-len))
         (blks (if (= *lv1-bd-open* 1) (floor (dev.storage.blk:blk-bytes *lv1-bd*) 2048) 0)))
    (declare (type u64 op buf arglen dst dlen blks))
    (when (< *lv1-atapi-said* 16)
      (setq *lv1-atapi-said* (+ *lv1-atapi-said* 1))
      (say 2 "ps3: lv1: ATAPI op " (hex op 2) " len " (udec dlen) " dst " (hex dst 8)))
    (when (and (/= dst 0) (> dlen 0) (<= dlen #x20000))
      (dotimes (i (min dlen 256)) (phys-write (+ dst i) 1 0)))
    (lv1-atapi-run in-lpar op dst dlen blks)))

;;; ---- GPU / ps3fb ([LINUX37] drivers/video/ps3fb.c) -------------------------------------------------

(defun lv1-gpu-init-dinfo ()
  "initialize gpu_driver_info at +lv1-dinfo-pa+ (version 0x211, irq outlet)"
  (dotimes (i 1024) (phys-write (+ +lv1-dinfo-pa+ (* i 8)) 8 0))
  (when (= *lv1-gpu-outlet* 0) (setq *lv1-gpu-outlet* (lv1-alloc-outlet)))
  ;; gpu_driver_info: +0 version_driver, +4 version_gpu, +8 memory_size, +12 hardware_channel,
  ;; +16 nvcore_frequency, +20 memory_frequency
  (phys-write +lv1-dinfo-pa+ 4 #x211)
  (phys-write (+ +lv1-dinfo-pa+ 4) 4 #x4D)
  (phys-write (+ +lv1-dinfo-pa+ 8) 4 (wrap 32 *lv1-gpu-vram-size*))
  (phys-write (+ +lv1-dinfo-pa+ 12) 4 1)
  (phys-write (+ +lv1-dinfo-pa+ 16) 4 500000000)
  (phys-write (+ +lv1-dinfo-pa+ 20) 4 650000000)
  ;; irq (its first word the outlet) in the 64-bit ABI: 6 u32s and reserved[1063] end at 4276, padded to 8 for
  ;; display_head[0].be_time_stamp at 4280 (0x10B8); 8 display_heads of 64 bytes, so irq is at 4792 (0x12B8)
  (phys-write (+ +lv1-dinfo-pa+ #x12B8) 4 *lv1-gpu-outlet*)
  nil)

(defun lv1-fb-take ()
  "1 when ps3fb has a dirty frame ready to present (and clears the dirty flag), else 0"
  (if (and (= *lv1-active* 1) (= *lv1-fb-dirty* 1) (/= *lv1-fb-xdr* 0))
      (progn (setq *lv1-fb-dirty* 0) 1)
      0))

;;; ---- periodic tick (60 Hz VSync for ps3fb) ---------------------------------------------------------

(defun lv1-tick ()
  (when (= *lv1-active* 1)
    (lv1-ohci-tick)
    (when (>= *ticks* *lv1-vsync-next*)
      (setq *lv1-vsync-next* (+ *lv1-vsync-next* (floor +ppu-hz+ 60))
            *lv1-vblank-count* (+ *lv1-vblank-count* 1))
      (when (and (= *lv1-gpu-open* 1) (/= *lv1-gpu-outlet* 0))
        ;; update vblank_count on head 0 and head 1, assert VSYNC_1 | FLIP_1 if unmasked
        (phys-write (+ +lv1-dinfo-pa+ #x10B8 48) 8 *lv1-vblank-count*)
        (phys-write (+ +lv1-dinfo-pa+ #x10B8 64 48) 8 *lv1-vblank-count*)
        (let ((mask (phys-read (+ +lv1-dinfo-pa+ #x12C0) 4)))
          (declare (type u64 mask))
          (when (/= (logand mask #x1B) 0)
            (phys-write (+ +lv1-dinfo-pa+ #x12BC) 4 (logior (phys-read (+ +lv1-dinfo-pa+ #x12BC) 4)
                                                            (logand mask #x1B)))
            (lv1-raise-outlet *lv1-gpu-outlet*)))
        (when (/= *lv1-fb-xdr* 0) (setq *lv1-fb-dirty* 1)))))
  nil)

;;; ---- hypercall dispatch (sc 1) ---------------------------------------------------------------------

(defun lv1-device-asked (call bus dev)
  "hypercall CALL is for device DEV of bus BUS: said once when the repository names no such device (the storage bus's
   device ~0 is its notifier)"
  (declare (type u8 call) (type u64 bus dev))
  (unless (or (and (= bus 1) (= dev 1))
              (and (= bus 4) (or (and (= dev 1) (= *lv1-bd-open* 1)) (and (= dev 2) (= *lv1-hdd-open* 1))
                                 (= dev #xFFFFFFFFFFFFFFFF))))
    (when (lv1-first-p call (logxor (wrap 64 (ash bus 48)) dev))
      (say 1 "ps3: lv1: hcall " (udec call) " for device " (hex dev 1) " of bus " (hex bus 1)
           ", which is not there: answered as if it were")))
  nil)

(defun lv1-hcall (k cpu)
  "dispatch LV1 hypercall r11 on thread K: inputs r3..r10, status in r3, outputs in r4..r10; advance PC"
  (declare (type u32 k) (type ppu cpu))
  (let* ((num (aref (ppu-gpr cpu) 11))
         (a0 (aref (ppu-gpr cpu) 3))
         (a1 (aref (ppu-gpr cpu) 4))
         (a2 (aref (ppu-gpr cpu) 5))
         (a3 (aref (ppu-gpr cpu) 6))
         (a4 (aref (ppu-gpr cpu) 7))
         (a5 (aref (ppu-gpr cpu) 8))
         (res +lv1-success+))
    (declare (type u64 num a0 a1 a2 a3 a4 a5) (type s64 res))
    (setq *lv1-hcalls* (+ *lv1-hcalls* 1))
    (case num
      ;; 0: lv1_allocate_memory(size, page_size_exp, flags, alloc_flags) -> base, muid
      (0
       (let* ((align (if (and (>= a1 12) (<= a1 24)) (ash 1 a1) #x1000000))
              (base (logand (+ *lv1-mem-next* (- align 1)) (lognot (- align 1)))))
         (declare (type u64 align base))
         (if (or (= a0 0) (> (+ base a0) +lv1-ram-total+))
             (setq res +lv1-resource-shortage+)
             (let ((slot 16))
               (declare (type u32 slot))
               (dotimes (i 16) (when (and (= slot 16) (= (aref *lv1-reg-used* i) 0)) (setq slot i)))
               (if (= slot 16)
                   (setq res +lv1-resource-shortage+)
                   (progn
                     (setf (aref *lv1-reg-used* slot) 1
                           (aref *lv1-reg-base* slot) base
                           (aref *lv1-reg-size* slot) a0)
                     (setq *lv1-mem-next* (+ base a0))
                     (setf (aref (ppu-gpr cpu) 4) base (aref (ppu-gpr cpu) 5) (+ slot 1))
                     (say 2 "ps3: lv1: allocate_memory " (hex a0 8) " -> " (hex base 8))))))))
      ;; 1: lv1_write_htab_entry(vas_id, slot, hpte_v, hpte_r)
      (1
       (if (< a1 (htab-slot-count))
           (let ((old-v (phys-read (+ +lv1-htab-pa+ (* a1 16)) 8)))
             (declare (type u64 old-v))
             (phys-write (+ +lv1-htab-pa+ (* a1 16)) 8 a2)
             (phys-write (+ +lv1-htab-pa+ (* a1 16) 8) 8 a3)
             (when (/= (logand old-v 1) 0) (lv1-tlb-flush-pte old-v)))
           (setq res +lv1-illegal-param+)))
      ;; 2: lv1_construct_virtual_address_space(htab_order, n_psize, page_sizes) -> vas_id, htab_size
      (2
       (let ((ord (if (and (>= a0 18) (<= a0 20)) (wrap 32 a0) 20)))
         (declare (type u32 ord))
         (setq *lv1-htab-order* ord)
         (htab-clear)
         (let ((vid *lv1-vas-next*))
           (declare (type u32 vid))
           (setq *lv1-vas-next* (+ vid 1))
           (setf (aref (ppu-gpr cpu) 4) vid (aref (ppu-gpr cpu) 5) (ash 1 ord))
           (say 2 "ps3: lv1: construct_vas id " (udec vid) " htab_size " (hex (ash 1 ord) 6)))))
      ;; 4: lv1_get_virtual_address_space_id_of_ppe() -> vas_id
      (4 (setf (aref (ppu-gpr cpu) 4) *lv1-vas-id*))
      ;; 6: lv1_query_logical_partition_address_region_info(lpar_addr) -> start, size, access, max_psize, flags
      (6
       (if (< a0 +lv1-rm-size+)
           (setf (aref (ppu-gpr cpu) 4) 0 (aref (ppu-gpr cpu) 5) +lv1-rm-size+
                 (aref (ppu-gpr cpu) 6) 3 (aref (ppu-gpr cpu) 7) 24 (aref (ppu-gpr cpu) 8) 0)
           (let ((found 0))
             (declare (type u32 found))
             (dotimes (i 16)
               (when (and (= found 0) (= (aref *lv1-reg-used* i) 1)
                          (>= a0 (aref *lv1-reg-base* i))
                          (< a0 (+ (aref *lv1-reg-base* i) (aref *lv1-reg-size* i))))
                 (setf (aref (ppu-gpr cpu) 4) (aref *lv1-reg-base* i)
                       (aref (ppu-gpr cpu) 5) (aref *lv1-reg-size* i)
                       (aref (ppu-gpr cpu) 6) 3 (aref (ppu-gpr cpu) 7) 24 (aref (ppu-gpr cpu) 8) 0)
                 (setq found 1)))
             (when (= found 0) (setq res +lv1-no-entry+)))))
      ;; 7: lv1_select_virtual_address_space(vas_id)
      (7
       (setq *lv1-vas-id* (wrap 32 a0))
       (htab-set-sdr1 (if (= a0 0) 0 1)))
      ;; 9: lv1_pause(flags)
      (9
       (setf (aref *lv1-paused* k) 1 (aref *lv1-pause-flags* k) (wrap 8 (logand a0 1))))
      ;; 10: lv1_destruct_virtual_address_space(vas_id)
      (10
       (when (= (wrap 32 a0) *lv1-vas-id*)
         (setq *lv1-vas-id* 0)
         (htab-set-sdr1 0)))
      ;; 11: lv1_configure_irq_state_bitmap(ppe_id, thread_id, lpar_addr)
      (11
       (if (< a1 2)
           (progn (setf (aref *lv1-irq-bmp* a1) a2)
                  (say 2 "ps3: lv1: irq_state_bitmap thread " (udec a1) " -> " (hex a2 8)))
           (setq res +lv1-illegal-param+)))
      ;; 12: lv1_connect_irq_plug_ext(ppe_id, thread_id, plug, outlet, flags)
      (12
       (if (and (< a1 2) (< a2 64) (> a3 0) (< a3 +lv1-outlet-max+))
           (setf (aref *lv1-out-conn* a3) 1
                 (aref *lv1-out-thr* a3) (wrap 8 a1)
                 (aref *lv1-out-plug* a3) (wrap 8 a2))
           (setq res +lv1-illegal-param+)))
      ;; 13: lv1_release_memory(lpar_addr)
      (13
       (let ((found 0))
         (declare (type u32 found))
         (dotimes (i 16)
           (when (and (= (aref *lv1-reg-used* i) 1) (= (aref *lv1-reg-base* i) a0))
             (setf (aref *lv1-reg-used* i) 0)
             (setq found 1)))
         ;; rewind bump pointer if no regions remain (clean for kexec)
         (let ((any 0))
           (declare (type u32 any))
           (dotimes (i 16) (when (= (aref *lv1-reg-used* i) 1) (setq any 1)))
           (when (= any 0) (setq *lv1-mem-next* +lv1-rm-size+)))
         (when (= found 0) (setq res +lv1-no-entry+))))
      ;; 15: lv1_put_iopte
      (15 nil)
      ;; 17: lv1_disconnect_irq_plug_ext(ppe_id, thread_id, plug)
      (17
       (dotimes (i +lv1-outlet-max+)
         (when (and (= (aref *lv1-out-conn* i) 1) (= (aref *lv1-out-thr* i) a1) (= (aref *lv1-out-plug* i) a2))
           (setf (aref *lv1-out-conn* i) 0))))
      ;; 18: lv1_construct_event_receive_port() -> outlet
      (18
       (let ((o (lv1-alloc-outlet)))
         (declare (type u32 o))
         (if (= o 0) (setq res +lv1-resource-shortage+) (setf (aref (ppu-gpr cpu) 4) o))))
      ;; 19: lv1_destruct_event_receive_port(outlet)
      (19 (lv1-free-outlet a0))
      ;; 24: lv1_send_event_locally(outlet)
      (24 (lv1-raise-outlet a0))
      ;; 27: lv1_end_of_interrupt(plug) / 30: lv1_end_of_interrupt_ext(ppe_id, thread_id, plug)
      ((27 30)
       (let* ((thr (if (= num 27) k (wrap 32 a1)))
              (plug (if (= num 27) (wrap 32 a0) (wrap 32 a2)))
              (bmp (if (< thr 2) (aref *lv1-irq-bmp* thr) 0)))
         (declare (type u32 thr plug) (type u64 bmp))
         (when (and (/= bmp 0) (< plug 64))
           (phys-write bmp 8 (logandc2 (phys-read bmp 8) (ash 1 (- 63 plug))))
           ;; re-assert VUART if still pending
           (when (and (/= *lv1-vuart-outlet* 0) (= (aref *lv1-out-conn* *lv1-vuart-outlet*) 1)
                      (= (aref *lv1-out-thr* *lv1-vuart-outlet*) thr) (= (aref *lv1-out-plug* *lv1-vuart-outlet*) plug))
             (vuart-update-bmp)))))
      ;; 28: lv1_connect_irq_plug(plug, outlet)
      (28
       (if (and (< a0 64) (> a1 0) (< a1 +lv1-outlet-max+))
           (setf (aref *lv1-out-conn* a1) 1 (aref *lv1-out-thr* a1) 0 (aref *lv1-out-plug* a1) (wrap 8 a0))
           (setq res +lv1-illegal-param+)))
      ;; 29: lv1_disconnect_irq_plug(plug)
      (29
       (dotimes (i +lv1-outlet-max+)
         (when (and (= (aref *lv1-out-conn* i) 1) (= (aref *lv1-out-thr* i) 0) (= (aref *lv1-out-plug* i) a0))
           (setf (aref *lv1-out-conn* i) 0))))
      ;; 31: lv1_did_update_interrupt_mask(ppe_id, thread_id)
      (31 nil)
      ;; 44: lv1_shutdown_logical_partition(cmd)
      (44
       (say 0 "ps3: lv1: shutdown_logical_partition cmd " (udec a0))
       (setq *lv1-halted* 1))
      ;; 69: lv1_get_logical_ppe_id() -> ppe_id
      (69 (setf (aref (ppu-gpr cpu) 4) +lv1-ppe-id+))
      ;; 74: lv1_get_logical_partition_id() -> lpar_id
      (74 (setf (aref (ppu-gpr cpu) 4) +lv1-lpar-id+))
      ;; 77: lv1_configure_execution_time_variable
      (77 nil)
      ;; 90: lv1_create_repository_node(n1, n2, n3, n4, v1, v2)
      (90 (setq res (repo-create a0 a1 a2 a3 a4 a5)))
      ;; 91: lv1_read_repository_node(lpar, n1, n2, n3, n4) -> v1, v2
      (91 (setq res (repo-read a0 a1 a2 a3 a4 cpu)))
      ;; 92: lv1_write_repository_node(n1, n2, n3, n4, v1, v2)
      (92 (setq res (repo-create a0 a1 a2 a3 a4 a5)))
      ;; 93: lv1_delete_repository_node(n1, n2, n3, n4)
      (93 (setq res (repo-delete a0 a1 a2 a3)))
      ;; 95: lv1_read_htab_entries(vas_id, slot) -> v0, v1, v2, v3, packed_r
      (95
       (let ((base (logand a1 #xFFFFFFFFFFFFFFFC)))
         (declare (type u64 base))
         (if (< (+ base 3) (htab-slot-count))
             (let ((rs 0))
               (declare (type u64 rs))
               (dotimes (i 4)
                 (let ((v (phys-read (+ +lv1-htab-pa+ (* (+ base i) 16)) 8))
                       (r (phys-read (+ +lv1-htab-pa+ (* (+ base i) 16) 8) 8)))
                   (declare (type u64 v r))
                   (setf (aref (ppu-gpr cpu) (+ 4 i)) v)
                   (setq rs (logior (ash rs 12) (logand r #xFFF)))))
               (setf (aref (ppu-gpr cpu) 8) rs))
             (setq res +lv1-illegal-param+))))
      ;; 96: lv1_set_dabr(dabr, dabrx)
      (96
       (setf (aref (ppu-spr cpu) isa.ppc::+spr-dabr+) a0
             (aref (ppu-spr cpu) isa.ppc::+spr-dabrx+) a1))
      ;; 103: lv1_get_total_execution_time(ppe_id, thread_id) -> time
      (103 (setf (aref (ppu-gpr cpu) 4) *ticks*))
      ;; 116: lv1_allocate_io_segment / 117: lv1_release_io_segment
      (116 (setf (aref (ppu-gpr cpu) 4) #x80000000))
      (117 nil)
      ;; 120: lv1_construct_io_irq_outlet(interrupt_id) -> outlet
      (120
       (let ((o (lv1-alloc-outlet)))
         (declare (type u32 o))
         (if (= o 0)
             (setq res +lv1-resource-shortage+)
             (progn
               (if (= a0 +lv1-ohci-irq-id+)
                   (setq *lv1-ohci-outlet* o)
                   (when (lv1-first-p 120 a0)
                     (say 1 "ps3: lv1: construct_io_irq_outlet of interrupt " (udec a0) ", which nothing raises")))
               (setf (aref (ppu-gpr cpu) 4) o)))))
      ;; 121: lv1_destruct_io_irq_outlet(outlet)
      (121
       (when (= a0 *lv1-ohci-outlet*) (setq *lv1-ohci-outlet* 0))
       (lv1-free-outlet a0))
      ;; 127: lv1_get_version_info() -> version, reserved
      (127 (setf (aref (ppu-gpr cpu) 4) +lv1-fw-version+ (aref (ppu-gpr cpu) 5) 0))
      ;; 158: lv1_insert_htab_entry(vas_id, hpte_group, hpte_v, hpte_r, evict_mask, flags) -> idx, ev, er
      (158 (setq res (lv1-insert-hpte a1 a2 a3 a4 cpu)))
      ;; 162: lv1_read_virtual_uart(port, lpar_buf, size) -> bytes_read
      (162
       (if (>= a0 3)
           (setq res +lv1-illegal-param+)
           (let* ((p (wrap 32 a0)) (n (min a2 (aref *vuart-rx-n* p))))
             (declare (type u32 p) (type u64 n))
             (dotimes (i n) (phys-write (+ a1 i) 1 (vuart-rx-pop p)))
             (setf (aref (ppu-gpr cpu) 4) n)
             (vuart-update-bmp))))
      ;; 163: lv1_write_virtual_uart(port, lpar_buf, size) -> bytes_written
      (163
       (if (>= a0 3)
           (setq res +lv1-illegal-param+)
           (progn
             (cond ((= a0 0) (vuart-av-handle a1 a2))
                   ((= a0 2) (vuart-sysmgr-handle a1 a2)))
             (setf (aref (ppu-gpr cpu) 4) a2))))
      ;; 164: lv1_set_virtual_uart_param(port, param, value)
      (164
       (if (>= a0 3)
           (setq res +lv1-illegal-param+)
           (let ((p (wrap 32 a0)))
             (declare (type u32 p))
             (case a1
               (0 (setf (aref *vuart-txtrig* p) (wrap 32 a2)))
               (1 (setf (aref *vuart-rxtrig* p) (wrap 32 a2)))
               (2 (setf (aref *vuart-imask* p) (wrap 32 a2)) (vuart-update-bmp))
               (t (when (lv1-first-p 164 a1)
                    (say 1 "ps3: lv1: set_virtual_uart_param " (udec a1) " is not described: nothing set")))))))
      ;; 165: lv1_get_virtual_uart_param(port, param) -> value
      (165
       (if (>= a0 3)
           (setq res +lv1-illegal-param+)
           (let ((p (wrap 32 a0)) (v 0))
             (declare (type u32 p) (type u64 v))
             (case a1
               (0 (setq v (aref *vuart-txtrig* p)))
               (1 (setq v (aref *vuart-rxtrig* p)))
               (2 (setq v (aref *vuart-imask* p)))
               (3 (setq v +vuart-ring+))
               (4 (setq v (aref *vuart-rx-n* p)))
               (5 (setq v +vuart-ring+))
               (6 (setq v 0))
               (7 (setq v (logior 1 (if (and (> (aref *vuart-rx-n* p) 0)
                                             (>= (aref *vuart-rx-n* p) (aref *vuart-rxtrig* p)))
                                        2 0))))
               (t (setq res +lv1-illegal-param+)))
             (setf (aref (ppu-gpr cpu) 4) v))))
      ;; 166: lv1_configure_virtual_uart_irq(lpar_bmp) -> outlet
      (166
       (setq *lv1-vuart-bmp* a0)
       (when (= *lv1-vuart-outlet* 0) (setq *lv1-vuart-outlet* (lv1-alloc-outlet)))
       (setf (aref (ppu-gpr cpu) 4) *lv1-vuart-outlet*)
       (vuart-update-bmp))
      ;; 170: lv1_open_device / 171: lv1_close_device
      ((170 171) (lv1-device-asked (wrap 8 num) a0 a1))
      ;; 172: lv1_map_device_mmio_region(bus_id, dev_id, bus_addr, size, page_size) -> lpar_addr
      (172
       (lv1-device-asked (wrap 8 num) a0 a1)
       (setf (aref (ppu-gpr cpu) 4) a2))
      ;; 173: lv1_unmap_device_mmio_region
      (173 nil)
      ;; 174: lv1_allocate_device_dma_region(bus_id, dev_id, size, page_size, type) -> bus_addr
      (174
       (lv1-device-asked (wrap 8 num) a0 a1)
       (setf (aref (ppu-gpr cpu) 4) #x80000000))
      ;; 176: lv1_map_device_dma_region(bus_id, dev_id, lpar_addr, bus_addr, len, flags). The OHCI (bus 1's device 1)
      ;; alone masters memory here, through the one mapping of usb.lisp; a storage device's region is the driver's
      ;; bounce buffer at bus 80000000h, and its calls name the buffer by its LPAR address
      (176
       (lv1-device-asked (wrap 8 num) a0 a1)
       (when (and (= a0 1) (= a1 1) (/= a3 (wrap 64 (+ a2 #x80000000))))
         (say 1 "ps3: lv1: map_device_dma_region " (hex a2 8) " at bus " (hex a3 8)
              ": only 80000000 + address is described")
         (setq res +lv1-illegal-param+)))
      ;; 175, 177: free/unmap_device_dma_region
      ((175 177) nil)
      ;; 197: lv1_connect_interrupt_event_receive_port(bus_id, dev_id, outlet, interrupt_id)
      (197
       (when (= a0 4)
         (cond ((= a1 1) (setq *lv1-bd-outlet* (wrap 32 a2) *lv1-atapi-said* 0))
               ((= a1 2) (setq *lv1-hdd-outlet* (wrap 32 a2)))
               ((= a1 #xFFFFFFFFFFFFFFFF) (setq *lv1-notify-outlet* (wrap 32 a2)))))
       (when (or (/= a0 4) (and (/= a1 1) (/= a1 2) (/= a1 #xFFFFFFFFFFFFFFFF)))
         (when (lv1-first-p 197 (logxor (wrap 64 (ash a0 48)) a1))
           (say 1 "ps3: lv1: connect_interrupt_event_receive_port for device " (hex a1 1) " of bus " (hex a0 1)
                ": nothing raises it"))))
      ;; 198: lv1_disconnect_interrupt_event_receive_port
      (198
       (when (= a0 4)
         (cond ((= a1 1) (setq *lv1-bd-outlet* 0))
               ((= a1 2) (setq *lv1-hdd-outlet* 0))
               ((= a1 #xFFFFFFFFFFFFFFFF) (setq *lv1-notify-outlet* 0)))))
      ;; 202: lv1_deconfigure_virtual_uart_irq
      (202 (setq *lv1-vuart-bmp* 0))
      ;; 210: lv1_gpu_open / 211: lv1_gpu_close
      (210 (setq *lv1-gpu-open* 1))
      (211 (setq *lv1-gpu-open* 0 *lv1-fb-xdr* 0 *lv1-fb-dirty* 0 *lv1-blit-said* 0) (lv1-iomap-clear))
      ;; 214: lv1_gpu_memory_allocate(ddr_size, ...) -> mem_handle, ddr_lpar
      (214
       (setq *lv1-gpu-vram-size* (min a0 #x01E00000))
       (setf (aref (ppu-gpr cpu) 4) 1 (aref (ppu-gpr cpu) 5) +lv1-vram-pa+))
      ;; 216: lv1_gpu_memory_free
      (216 nil)
      ;; 217: lv1_gpu_context_allocate(mem_handle, flags) -> ctx, dma_ctrl, dinfo, reports, reports_size
      (217
       (lv1-gpu-init-dinfo)
       (setf (aref (ppu-gpr cpu) 4) 1
             (aref (ppu-gpr cpu) 5) +lv1-dma-ctrl-pa+
             (aref (ppu-gpr cpu) 6) +lv1-dinfo-pa+
             (aref (ppu-gpr cpu) 7) +lv1-reports-pa+
             (aref (ppu-gpr cpu) 8) #x20000))
      ;; 218: lv1_gpu_context_free
      (218 nil)
      ;; 221: lv1_gpu_context_iomap(ctx, ioif, lpar, size, flags)
      (221
       (lv1-iomap-set a1 a2 a3)
       (when (= *lv1-fb-xdr* 0) (setq *lv1-fb-ioif* a1 *lv1-fb-xdr* a2))
       (say 2 "ps3: lv1: gpu_context_iomap ioif " (hex a1 8) " xdr " (hex a2 8) " size " (hex a3 8)))
      ;; 225: lv1_gpu_context_attribute(ctx, attr, p0, p1, p2, p3) ([LINUX37] asm/ps3gpu.h)
      (225
       (cond
         ;; 0x600: L1GPU_CONTEXT_ATTRIBUTE_FB_SETUP(xdr_lpar, cmd_buf_size, ioif)
         ((= a1 #x600)
          (setq *lv1-fb-xdr* a2 *lv1-fb-ioif* a4))
         ;; 0x601: L1GPU_CONTEXT_ATTRIBUTE_FB_BLIT(ddr_off, ioif_src, flags|(w<<16)|h, dst_stride|(src_stride<<32))
         ((= a1 #x601)
          (let* ((w (ldb (byte 16 16) a4)) (h (ldb (byte 16 0) a4))
                 (src-ll (ldb (byte 32 32) a5)) (dst-ll (ldb (byte 32 0) a5))
                 (stride (if (/= src-ll 0) src-ll dst-ll)))
            (declare (type u32 w h src-ll dst-ll stride))
            (when (and (> w 0) (> h 0))
              (when (< *lv1-blit-said* 8)
                (setq *lv1-blit-said* (+ *lv1-blit-said* 1))
                (say 2 "ps3: lv1: ps3fb blit " (udec w) "x" (udec h) " stride " (udec stride) " src " (hex a3 8)))
              ;; ps3fb_set_par clears multiple DDR frames in one blit (h > 1200); keep display geometry <= 1200
              (when (and (<= w 1920) (<= h 1200))
                (lv1-iomap-resolve a3)
                (setq *lv1-fb-w* w *lv1-fb-h* h *lv1-fb-stride* stride))
              (setq *lv1-fb-dirty* 1))))
         ;; 0x602: FB_BLIT_SYNC, 0x603: FB_CLOSE, 0x101: DISPLAY_SYNC
         ((or (= a1 #x602) (= a1 #x603) (= a1 #x101)) nil)
         ;; 0x102: L1GPU_CONTEXT_ATTRIBUTE_DISPLAY_FLIP
         ((= a1 #x102)
          (setq *lv1-fb-dirty* 1))
         (t (when (lv1-first-p 225 a1)
              (say 1 "ps3: lv1: gpu_context_attribute " (hex a1 3) " is not described: answered 0")))))
      ;; 227: lv1_gpu_context_intr -> cause (read & clear gpu_driver_info.irq.status)
      (227
       (let ((st (phys-read (+ +lv1-dinfo-pa+ #x12BC) 4)))
         (declare (type u64 st))
         (phys-write (+ +lv1-dinfo-pa+ #x12BC) 4 0)
         (setf (aref (ppu-gpr cpu) 4) st)))
      ;; 228: lv1_gpu_attribute
      (228 nil)
      ;; 232: lv1_get_rtc() -> rtc, tb
      (232
       (let ((tb (ppu-timebase)))
         (declare (type u64 tb))
         ;; seconds since 2000-01-01 ([LINUX37] ps3/os-area.c), 410313600 = 2013-01-01
         (setf (aref (ppu-gpr cpu) 4) (+ 410313600 (floor tb +tb-hz+))
               (aref (ppu-gpr cpu) 5) tb)))
      ;; 245: lv1_storage_read(dev_id, region_id, start, count, flags, lpar_buf) -> tag
      (245
       (let ((tag *lv1-stor-tag*))
         (declare (type u64 tag))
         (setq *lv1-stor-tag* (+ tag 1))
         (cond ((= a0 #xFFFFFFFFFFFFFFFF)
                ;; PS3_NOTIFICATION_DEV_ID ([LINUX37] ps3/device-init.c): deliver attached storage devices
                (setf (aref (ppu-gpr cpu) 4) tag)
                (cond ((and (= *lv1-notify-idx* 0) (= *lv1-bd-open* 1))
                       (phys-write a5 8 1) (phys-write (+ a5 8) 8 4) (phys-write (+ a5 16) 8 1)
                       (phys-write (+ a5 24) 8 5) (phys-write (+ a5 32) 8 0)
                       (setq *lv1-notify-idx* 1 *lv1-notify-last-tag* tag *lv1-notify-last-st* 0)
                       (lv1-raise-outlet *lv1-notify-outlet*))
                      ((and (<= *lv1-notify-idx* 1) (= *lv1-hdd-open* 1))
                       (phys-write a5 8 1) (phys-write (+ a5 8) 8 4) (phys-write (+ a5 16) 8 2)
                       (phys-write (+ a5 24) 8 0) (phys-write (+ a5 32) 8 0)
                       (setq *lv1-notify-idx* 2 *lv1-notify-last-tag* tag *lv1-notify-last-st* 0)
                       (lv1-raise-outlet *lv1-notify-outlet*))
                      (t (setq *lv1-notify-idx* 2))))
               ((or (and (= a0 1) (= *lv1-bd-open* 1) (not (lv1-blocks-p *lv1-bd* 2048 a2 a3)))
                    (and (= a0 2) (= *lv1-hdd-open* 1) (not (lv1-blocks-p *lv1-hdd* 512 a2 a3))))
                (say 1 "ps3: lv1: storage_read dev " (udec a0) " block " (udec a2) " count " (udec a3) ": past its end")
                (setq res +lv1-illegal-param+))
               ((and (= a0 1) (= *lv1-bd-open* 1))
                (when (<= tag 32)
                  (say 2 "ps3: lv1: BD read lba " (udec a2) " count " (udec a3) " -> " (hex a5 8)))
                (lv1-bd-read-sectors a2 a3 a5)
                (setq *lv1-bd-last-tag* tag *lv1-bd-last-st* 0)
                (setf (aref (ppu-gpr cpu) 4) tag)
                (lv1-raise-outlet *lv1-bd-outlet*))
               ((and (= a0 2) (= *lv1-hdd-open* 1))
                (lv1-hdd-read-sectors a2 a3 a5)
                (setq *lv1-hdd-last-tag* tag *lv1-hdd-last-st* 0)
                (setf (aref (ppu-gpr cpu) 4) tag)
                (lv1-raise-outlet *lv1-hdd-outlet*))
               (t (setq res +lv1-no-entry+)))))
      ;; 246: lv1_storage_write(dev_id, region_id, start, count, flags, lpar_buf) -> tag
      (246
       (let ((tag *lv1-stor-tag*))
         (declare (type u64 tag))
         (setq *lv1-stor-tag* (+ tag 1))
         (cond ((= a0 #xFFFFFFFFFFFFFFFF)
                (setq *lv1-notify-idx* 0 *lv1-notify-last-tag* tag *lv1-notify-last-st* 0)
                (setf (aref (ppu-gpr cpu) 4) tag)
                (lv1-raise-outlet *lv1-notify-outlet*))
               ((and (= a0 2) (= *lv1-hdd-open* 1) (not (lv1-blocks-p *lv1-hdd* 512 a2 a3)))
                (say 1 "ps3: lv1: storage_write dev 2 block " (udec a2) " count " (udec a3) ": past its end")
                (setq res +lv1-illegal-param+))
               ((and (= a0 2) (= *lv1-hdd-open* 1) (dev.storage.blk:blk-writable-p *lv1-hdd*))
                (lv1-hdd-write-sectors a2 a3 a5)
                (setq *lv1-hdd-last-tag* tag *lv1-hdd-last-st* 0)
                (setf (aref (ppu-gpr cpu) 4) tag)
                (lv1-raise-outlet *lv1-hdd-outlet*))
               (t (setq res +lv1-denied-by-policy+)))))
      ;; 248: lv1_storage_send_device_command(dev_id, cmd, in_lpar, in_len, out_lpar, out_len) -> tag
      (248
       (let ((tag *lv1-stor-tag*))
         (declare (type u64 tag))
         (setq *lv1-stor-tag* (+ tag 1))
         (if (and (= a0 1) (= a1 1) (= *lv1-bd-open* 1))
             (let ((st (lv1-atapi-exec a2 a4 a5)))
               (declare (type u64 st))
               (setq *lv1-bd-last-tag* tag *lv1-bd-last-st* st)
               (setf (aref (ppu-gpr cpu) 4) tag)
               (lv1-raise-outlet *lv1-bd-outlet*))
             (setq res +lv1-not-implemented+))))
      ;; 249: lv1_storage_get_async_status(dev_id) -> tag, status
      (249
       (cond ((= a0 1) (setf (aref (ppu-gpr cpu) 4) *lv1-bd-last-tag* (aref (ppu-gpr cpu) 5) *lv1-bd-last-st*))
             ((= a0 2) (setf (aref (ppu-gpr cpu) 4) *lv1-hdd-last-tag* (aref (ppu-gpr cpu) 5) *lv1-hdd-last-st*))
             ((= a0 #xFFFFFFFFFFFFFFFF)
              (setf (aref (ppu-gpr cpu) 4) *lv1-notify-last-tag* (aref (ppu-gpr cpu) 5) *lv1-notify-last-st*))
             (t (setq res +lv1-no-entry+))))
      ;; 254: lv1_storage_check_async_status(dev_id, tag) -> status
      (254
       (when (lv1-first-p 254 0) (say 1 "ps3: lv1: storage_check_async_status always answers 0"))
       (setf (aref (ppu-gpr cpu) 4) 0))
      ;; 255: lv1_panic(reboot)
      (255
       (say 0 "ps3: lv1: panic (reboot=" (udec a0) ") at pc " (hex (ppu-pc cpu) 16))
       (setq *lv1-halted* 1))
      (t
       (when (and (< num 256) (= (aref *lv1-unimp-said* num) 0))
         (setf (aref *lv1-unimp-said* num) 1)
         (say 1 "ps3: lv1: hcall " (udec num) " (r3=" (hex a0 16) " r4=" (hex a1 16)
              " r5=" (hex a2 16) ") is not described: returning LV1_NOT_IMPLEMENTED (-20)"))
       (setq res +lv1-not-implemented+)))
    (setf (aref (ppu-gpr cpu) 3) (wrap 64 res)
          (ppu-exc cpu) 0
          (ppu-pc cpu) (wrap 64 (+ (ppu-pc cpu) 4))
          (ppu-npc cpu) (wrap 64 (+ (ppu-pc cpu) 4))))
  nil)

(defun say-lv1 ()
  (when (= *lv1-active* 1)
    (say 1 "ps3: lv1: " (udec *lv1-hcalls*) " hypercalls, vblanks " (udec *lv1-vblank-count*)
         ", fb " (udec *lv1-fb-w*) "x" (udec *lv1-fb-h*))
    (say-lv1-ohci))
  nil)
