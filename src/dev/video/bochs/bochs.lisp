;;;; bochs.lisp - Bochs VBE Dispi / QEMU stdvga linear framebuffer interface over dev.video.fb.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [BOCHSVBE] (Bochs VBE Display API):
;;;;   Inner 16-bit DISPI register file (selected by index port 01CEh, accessed at 01CFh,
;;;;   or directly at MMIO BAR2 offset 0500h + 2 * index *(unverified: QEMU bochs-display)*):
;;;;     0  VBE_DISPI_INDEX_ID               (B0C0h..B0C5h, reset B0C5h)
;;;;     1  VBE_DISPI_INDEX_XRES             (multiple of 8; reads max 16000 when GETCAPS=1)
;;;;     2  VBE_DISPI_INDEX_YRES             (reads max 12000 when GETCAPS=1)
;;;;     3  VBE_DISPI_INDEX_BPP              (4, 8, 15, 16, 24, 32; reads max 32 when GETCAPS=1)
;;;;     4  VBE_DISPI_INDEX_ENABLE           (ENABLED 0, GETCAPS 1, 8BIT_DAC 5, LFB 6, NOCLEARMEM 7)
;;;;     5  VBE_DISPI_INDEX_BANK             (64 KiB bank number for legacy A0000h window)
;;;;     6  VBE_DISPI_INDEX_VIRT_WIDTH       (clamped >= XRES)
;;;;     7  VBE_DISPI_INDEX_VIRT_HEIGHT      (RO: VRAM bytes / pitch)
;;;;     8  VBE_DISPI_INDEX_X_OFFSET         (pan X in pixels)
;;;;     9  VBE_DISPI_INDEX_Y_OFFSET         (pan Y in scanlines)
;;;;    10  VBE_DISPI_INDEX_VIDEO_MEMORY_64K (RO: VRAM size in 64 KiB units)
;;;;
;;;; PCI function (1234:1111, class 030000h VGA-compatible controller):
;;;;   BAR0  16 MiB linear framebuffer (MEM32)
;;;;   BAR2  4 KiB MMIO register block (DISPI at 0500h..0515h).
;;;;
;;;; Derives from DEV.VIDEO.FB:FB so enabled linear modes synchronise directly
;;;; into FB-ADDR, FB-WIDTH, FB-HEIGHT, FB-STRIDE, FB-FORMAT, and FB-ENABLED.

(in-package :dev.video.bochs)

;; VBE DISPI IDs & limits ([BOCHSVBE])
(defconstant +vbe-id0+ #xB0C0)
(defconstant +vbe-id5+ #xB0C5)
(defconstant +vbe-max-xres+ 16000)
(defconstant +vbe-max-yres+ 12000)
(defconstant +vbe-max-bpp+ 32)

;; ENABLE register flags
(defconstant +vbe-en-enabled+ #x01)
(defconstant +vbe-en-getcaps+ #x02)
(defconstant +vbe-en-8bit-dac+ #x20)
(defconstant +vbe-en-lfb+ #x40)
(defconstant +vbe-en-noclear+ #x80)

;; PCI IDs (QEMU stdvga / bochs-display, *unverified*)
(defconstant +bochs-vid+ #x1234)
(defconstant +bochs-did+ #x1111)
(defconstant +bochs-default-vram+ #x1000000) ; 16 MiB

(defstruct (bochs-vbe (:include fb))
  (cfg (make-pci-cfg) :type pci-cfg)
  (vram-pa 0 :type u64)                     ; physical base of LFB (defaults to PCI BAR0)
  (vram-size +bochs-default-vram+ :type u32)
  ;; Outer index register
  (index 0 :type u16)
  ;; Inner 16-bit DISPI registers
  (id +vbe-id5+ :type u16)
  (xres 0 :type u16)
  (yres 0 :type u16)
  (bpp 8 :type u16)
  (enable 0 :type u16)
  (bank 0 :type u16)
  (virt-width 0 :type u16)
  (virt-height 0 :type u16)
  (x-offset 0 :type u16)
  (y-offset 0 :type u16))

(defun bochs-bytes-per-pixel (bpp)
  (declare (type u32 bpp))
  (cond ((<= bpp 8) 1)
        ((<= bpp 16) 2)
        ((= bpp 24) 3)
        (t 4)))

(defun bochs-vbe-lfb-addr (b)
  (declare (type bochs-vbe b))
  (if (/= (bochs-vbe-vram-pa b) 0)
      (bochs-vbe-vram-pa b)
      (pci-cfg-bar-base (bochs-vbe-cfg b) 0)))

(defun bochs-vbe-bank-offset (b)
  (declare (type bochs-vbe b))
  (wrap 32 (ash (bochs-vbe-bank b) 16)))

(defun bochs-vbe-fixup (b)
  "Clamp geometry and virtual stride to VRAM bounds and sync FB scanout fields ([BOCHSVBE])."
  (declare (type bochs-vbe b))
  (let* ((xr (logand (min (bochs-vbe-xres b) +vbe-max-xres+) #xFFF8))
         (yr (min (bochs-vbe-yres b) +vbe-max-yres+))
         (bpp (bochs-vbe-bpp b))
         (bypp (bochs-bytes-per-pixel bpp))
         (vw (max xr (bochs-vbe-virt-width b)))
         (pitch (max 1 (* vw bypp)))
         (vh (min #xFFFF (floor (bochs-vbe-vram-size b) pitch))))
    (declare (type u32 xr yr bpp bypp vw pitch vh))
    (when (> yr vh) (setq yr vh))
    (let* ((max-xoff (if (> vw xr) (- vw xr) 0))
           (max-yoff (if (> vh yr) (- vh yr) 0))
           (xo (min (bochs-vbe-x-offset b) max-xoff))
           (yo (min (bochs-vbe-y-offset b) max-yoff))
           (en (if (logbitp 0 (bochs-vbe-enable b)) 1 0))
           (fmt (cond ((= bpp 32) +fb-argb8888+)
                      ((= bpp 16) +fb-rgb565+)
                      (t 0))))
      (declare (type u32 max-xoff max-yoff xo yo en fmt))
      (setf (bochs-vbe-xres b) (wrap 16 xr)
            (bochs-vbe-yres b) (wrap 16 yr)
            (bochs-vbe-virt-width b) (wrap 16 vw)
            (bochs-vbe-virt-height b) (wrap 16 vh)
            (bochs-vbe-x-offset b) (wrap 16 xo)
            (bochs-vbe-y-offset b) (wrap 16 yo)
            (fb-enabled b) en
            (fb-width b) xr
            (fb-height b) yr
            (fb-stride b) pitch
            (fb-format b) fmt
            (fb-addr b) (wrap 64 (+ (bochs-vbe-lfb-addr b) (* yo pitch) (* xo bypp))))))
  nil)

(defun bochs-enable-write (b old v)
  (declare (type bochs-vbe b) (type u16 old v))
  (when (and (not (logbitp 0 old)) (logbitp 0 v))
    (setf (bochs-vbe-virt-width b) (bochs-vbe-xres b)
          (bochs-vbe-x-offset b) 0
          (bochs-vbe-y-offset b) 0
          (bochs-vbe-bank b) 0)
    (bochs-vbe-fixup b))
  (when (not (logbitp 0 v))
    (setf (fb-enabled b) 0))
  nil)

;;; ---- Inner 16-bit DISPI register file (offsets 0..10 in 16-bit words -> byte offsets 0..20) -

(defdevice bochs-dispi :size 32 :width 16 :order :le :state (bochs-vbe b :declared t) :rest 0)

(defdevreg bochs-dispi id #x00 :reset #xB0C5
  :write ((unless (<= +vbe-id0+ v +vbe-id5+) (setf (bochs-vbe-id b) +vbe-id5+))))
(defdevreg bochs-dispi xres #x02
  :read (if (logbitp 1 (bochs-vbe-enable b)) +vbe-max-xres+ (bochs-vbe-xres b))
  :write ((when (not (logbitp 0 (bochs-vbe-enable b)))
            (setf (bochs-vbe-xres b) (logand (min v +vbe-max-xres+) #xFFF8)))))
(defdevreg bochs-dispi yres #x04
  :read (if (logbitp 1 (bochs-vbe-enable b)) +vbe-max-yres+ (bochs-vbe-yres b))
  :write ((when (not (logbitp 0 (bochs-vbe-enable b)))
            (setf (bochs-vbe-yres b) (min v +vbe-max-yres+)))))
(defdevreg bochs-dispi bpp #x06 :reset 8
  :read (if (logbitp 1 (bochs-vbe-enable b)) +vbe-max-bpp+ (bochs-vbe-bpp b))
  :write ((when (not (logbitp 0 (bochs-vbe-enable b)))
            (let ((ok (or (= v 4) (= v 8) (= v 15) (= v 16) (= v 24) (= v 32))))
              (setf (bochs-vbe-bpp b) (if ok v 8))))))
(defdevreg bochs-dispi enable #x08
  :write ((bochs-enable-write b old v)))
(defdevreg bochs-dispi bank #x0A
  :write ((let ((nb (max 1 (ash (bochs-vbe-vram-size b) -16))))
            (declare (type u32 nb))
            (when (>= v nb) (setf (bochs-vbe-bank b) 0)))))
(defdevreg bochs-dispi virt-width #x0C
  :write ((bochs-vbe-fixup b)))
(defdevreg bochs-dispi virt-height #x0E :access :ro)
(defdevreg bochs-dispi x-offset #x10
  :write ((bochs-vbe-fixup b)))
(defdevreg bochs-dispi y-offset #x12
  :write ((bochs-vbe-fixup b)))
(defdevreg bochs-dispi vmem-64k #x14 :access :ro
  :read (wrap 16 (ash (bochs-vbe-vram-size b) -16)))

(define-device-access bochs-dispi :read bochs-dispi-word-read :write bochs-dispi-word-write
  :reset bochs-dispi-registers-reset)

(defun bochs-dispi-read (b idx)
  "Read 16-bit VBE DISPI register by register index IDX (0..10)."
  (declare (type bochs-vbe b) (type u32 idx))
  (if (<= idx 10) (bochs-dispi-word-read b (ash idx 1)) 0))

(defun bochs-dispi-write (b idx v)
  "Write 16-bit value V to VBE DISPI register by register index IDX (0..10)."
  (declare (type bochs-vbe b) (type u32 idx v))
  (when (<= idx 10) (bochs-dispi-word-write b (ash idx 1) (logand v #xFFFF)))
  nil)

;;; ---- Outer I/O port interface (01CEh index, 01CFh/01D0h data) -----------------------------

(defdevice bochs-io :size 4 :width 16 :order :le :state (bochs-vbe b :declared t) :rest 0)
(defdevreg bochs-io index 0)
(defdevreg bochs-io data  2 :keep 0
  :read (bochs-dispi-read b (bochs-vbe-index b))
  :write ((bochs-dispi-write b (bochs-vbe-index b) v)))

(define-device-access bochs-io :read bochs-io-read :write bochs-io-write :reset bochs-io-registers-reset)

;;; ---- PCI BAR2 MMIO interface (DISPI registers at 0500h..0515h, *unverified*) --------------

(defun bochs-mmio-read (b off)
  "Read 32-bit little-endian word from PCI BAR2 MMIO window at byte offset OFF."
  (declare (type bochs-vbe b) (type u32 off))
  (let ((a (logand off #xFFC)))
    (declare (type u32 a))
    (if (and (>= a #x500) (< a #x518))
        (let ((idx (ash (- a #x500) -1)))
          (declare (type u32 idx))
          (logior (bochs-dispi-read b idx) (ash (bochs-dispi-read b (+ idx 1)) 16)))
        0)))

(defun bochs-mmio-write (b off v mask)
  "Write 32-bit lane-masked word V to PCI BAR2 MMIO window at byte offset OFF."
  (declare (type bochs-vbe b) (type u32 off v mask))
  (let ((a (logand off #xFFC)))
    (declare (type u32 a))
    (when (and (>= a #x500) (< a #x518))
      (let ((idx (ash (- a #x500) -1)))
        (declare (type u32 idx))
        (when (/= (logand mask #x0000FFFF) 0)
          (bochs-dispi-write b idx (logand v #xFFFF)))
        (when (/= (logand mask #xFFFF0000) 0)
          (bochs-dispi-write b (+ idx 1) (ldb (byte 16 16) v))))))
  nil)

(defun bochs-vbe-set-vram (b pa size)
  "Configure physical LFB base PA and VRAM SIZE (bytes, multiple of 64 KiB)."
  (declare (type bochs-vbe b) (type u64 pa) (type u32 size))
  (setf (bochs-vbe-vram-pa b) pa
        (bochs-vbe-vram-size b) (max #x10000 size))
  (bochs-vbe-fixup b)
  nil)

(defun bochs-pci-read (b off)
  (declare (type bochs-vbe b) (type u32 off))
  (pci-cfg-read (bochs-vbe-cfg b) off))

(defun bochs-pci-write (b off v mask)
  (declare (type bochs-vbe b) (type u32 off v mask))
  (pci-cfg-write (bochs-vbe-cfg b) off v mask)
  (when (= (bochs-vbe-vram-pa b) 0) (bochs-vbe-fixup b))
  nil)

(defun bochs-vbe-reset (b)
  (declare (type bochs-vbe b))
  (dev-reset b)
  (bochs-dispi-registers-reset b)
  (bochs-io-registers-reset b)
  (setf (fb-addr b) 0 (fb-width b) 0 (fb-height b) 0 (fb-stride b) 0
        (fb-format b) 0 (fb-enabled b) 0 (fb-frames b) 0
        (bochs-vbe-vram-size b) +bochs-default-vram+)
  (pci-cfg-init (bochs-vbe-cfg b) +bochs-vid+ +bochs-did+ #x02 #x030000 #x0003)
  (pci-cfg-bar (bochs-vbe-cfg b) 0 +pci-bar-mem32+ +bochs-default-vram+)
  (pci-cfg-bar (bochs-vbe-cfg b) 2 +pci-bar-mem32+ 4096)
  nil)
