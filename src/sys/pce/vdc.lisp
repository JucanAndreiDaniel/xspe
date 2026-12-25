;;;; vdc.lisp - HuC6270 VDC (64 KiB VRAM, 8x8 4bpp BG tiles, 64 sprites, DMA, RCR/VBlank IRQs) and HuC6260 VCE (512x9-bit GRB333 palette).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.pce)

;; Forward-declared IRQ helper (defined in bus.lisp)
(declaim (notinline pce-update-irq))

(declaim (type u8 *vdc-ar* *vdc-sr* *vdc-irq-line*)
         (type u16 *vdc-read-buf* *vdc-write-lo* *vce-cta*)
         (type u32 *vdc-dmas*)
         (type (simple-array (unsigned-byte 16) (32)) *vdc-regs*)
         (type (simple-array (unsigned-byte 16) (512)) *vce-pal*)
         (type (simple-array u8 (128)) *vdc-vram-marks*)
         (type (simple-array u8 (16)) *vce-pal-marks*))

(defparameter *vdc-ar* 0)               ; selected VDC register (0..1Fh)
(defparameter *vdc-sr* 0)               ; VDC status: bit2=RCR, bit3=DS, bit4=DV, bit5=VBlank
(defparameter *vdc-irq-line* 0)         ; 1 when VDC asserts IRQ1
(defparameter *vdc-read-buf* 0)
(defparameter *vdc-write-lo* 0)
(defparameter *vdc-dmas* 0)
(defparameter *vdc-regs* (make-array 32 :element-type '(unsigned-byte 16) :initial-element 0))

(defparameter *vce-cta* 0)
(defparameter *vce-pal* (make-array 512 :element-type '(unsigned-byte 16) :initial-element 0))
(defvar *vdc-vram-marks* (make-array 128 :element-type 'u8 :initial-element 0))
(defvar *vce-pal-marks* (make-array 16 :element-type 'u8 :initial-element 0))
(define-run-variables *vdc-vram-marks* *vce-pal-marks*)

;;; ---- HuC6260 VCE (512 x 9-bit GRB333 palette): its ports -----------------------------------

;;; (VCE-READ8 port), (VCE-WRITE8 port v): the colour table address (CTA), and the colour there, a byte a port.
(defdevice vce :size 8 :width 8 :rest #xFF)
(defdevreg vce control #x0 :var *vce-ctrl* :access :wo)
(defdevreg vce cta-low  #x2 :access :wo :place (ldb (byte 8 0) *vce-cta*))
(defdevreg vce cta-high #x3 :access :wo :place (ldb (byte 8 8) *vce-cta*) :keep 1)
(defdevreg vce colour-low #x4 :keep 0 :read (ldb (byte 8 0) (aref *vce-pal* *vce-cta*))
  :write ((setf (aref *vce-pal* *vce-cta*) (logior (logand (aref *vce-pal* *vce-cta*) #x100) v))
          (mark-picture-page *vce-pal-marks* 32 *vce-cta*)))
(defdevreg vce colour-high #x5 :place (ldb (byte 8 8) (aref *vce-pal* *vce-cta*)) :keep 1
  :read (prog1 (logior #xFE (ldb (byte 1 8) (aref *vce-pal* *vce-cta*)))
          (setq *vce-cta* (logand (+ *vce-cta* 1) #x1FF)))
  :read-acts t
  :write ((mark-picture-page *vce-pal-marks* 32 *vce-cta*)
          (setq *vce-cta* (logand (+ *vce-cta* 1) #x1FF))))
(define-device-access vce :read vce-read8 :write vce-write8)

(defun vdc-reset ()
  (setq *vdc-ar* 0 *vdc-sr* 0 *vdc-irq-line* 0 *vdc-read-buf* 0 *vdc-write-lo* 0 *vdc-dmas* 0
        *vce-ctrl* 0 *vce-cta* 0)
  (dotimes (i 32) (setf (aref *vdc-regs* i) 0))
  (dotimes (i 512) (setf (aref *vce-pal* i) 0))
  nil)

(defun vram-r16 (waddr)
  (declare (type u32 waddr))
  (mem-read 16 (+ +vram-base+ (* (logand waddr #x7FFF) 2)) :le))

(defun vram-w16 (waddr val)
  (declare (type u32 waddr) (type u16 val))
  (let ((a (logand waddr #x7FFF)))
    (declare (type u32 a))
    (mem-write 16 (+ +vram-base+ (* a 2)) val :le)
    (mark-picture-page *vdc-vram-marks* 256 a))
  nil)

(defun satb-r16 (idx)
  (declare (type u32 idx))
  (mem-read 16 (+ +satb-base+ (* (logand idx #xFF) 2)) :le))

(defun satb-w16 (idx val)
  (declare (type u32 idx) (type u16 val))
  (mem-write 16 (+ +satb-base+ (* (logand idx #xFF) 2)) val :le)
  nil)

(defun vdc-inc-step ()
  "VRAM address auto-increment from CR (R05) bits 12..11: 1, 32, 64 or 128."
  (case (ldb (byte 2 11) (aref *vdc-regs* #x05))
    (0 1) (1 32) (2 64) (t 128)))

(defun vdc-raise (sr-bit cr-bit)
  (declare (type u8 sr-bit cr-bit))
  (setq *vdc-sr* (logior *vdc-sr* sr-bit))
  (when (/= (logand (aref *vdc-regs* #x05) cr-bit) 0)
    (setq *vdc-irq-line* 1)
    (pce-update-irq))
  nil)

(defun vdc-run-vram-dma ()
  "Execute synchronous VRAM-to-VRAM DMA (R10 SOUR -> R11 DESR, R12 LENR+1 words)."
  (let* ((dcr (aref *vdc-regs* #x0F))
         (sstep (if (/= (logand dcr 4) 0) -1 1))
         (dstep (if (/= (logand dcr 8) 0) -1 1))
         (src (aref *vdc-regs* #x10))
         (dst (aref *vdc-regs* #x11))
         (cnt (+ (aref *vdc-regs* #x12) 1)))
    (declare (type u16 dcr src dst) (type (signed-byte 32) sstep dstep) (type u32 cnt))
    (dotimes (i cnt)
      (vram-w16 dst (vram-r16 src))
      (setq src (logand (+ src sstep) #x7FFF)
            dst (logand (+ dst dstep) #x7FFF)))
    (setf (aref *vdc-regs* #x10) src
          (aref *vdc-regs* #x11) dst
          (aref *vdc-regs* #x12) 0)
    (setq *vdc-dmas* (+ *vdc-dmas* 1)
          *vdc-sr* (logior *vdc-sr* #x10))
    (when (/= (logand dcr 2) 0)
      (setq *vdc-irq-line* 1)
      (pce-update-irq)))
  nil)

(defun vdc-run-satb-dma ()
  "Copy 256 words (64 sprites) from VRAM[DVSSR] into SATB."
  (let ((src (aref *vdc-regs* #x13))
        (dcr (aref *vdc-regs* #x0F)))
    (declare (type u16 src dcr))
    (dotimes (i 256)
      (satb-w16 i (vram-r16 (+ src i))))
    (setq *vdc-dmas* (+ *vdc-dmas* 1)
          *vdc-sr* (logior *vdc-sr* #x08))
    (when (/= (logand dcr 1) 0)
      (setq *vdc-irq-line* 1)
      (pce-update-irq)))
  nil)

;;; ---- HuC6270 VDC: its ports ----------------------------------------------------------------

;;; the 16-bit registers behind AR, at twice their numbers, a byte at a time: what a write or a read does goes by the high one
(defdevice vdc-reg :size #x40 :width 16 :lanes :both :order :le)

(defmacro defvdcreg (name number &rest write)
  "register NUMBER; WRITE, what its high byte's write does"
  `(defdevreg vdc-reg ,name ,(* 2 number) :place (aref *vdc-regs* ,number)
     ,@(when write `(:write ((when (/= 0 (logand mask #xFF00)) ,@write))))))

(defvdcreg mawr #x00)
(defvdcreg marr #x01 (setq *vdc-read-buf* (vram-r16 (aref *vdc-regs* 1))))
;; VRR/VWR: the word at MARR, read ahead; a written word goes to MAWR's address with its high byte. Each moves its address
(defdevreg vdc-reg data #x04 :keep 0
  :read (prog1 *vdc-read-buf*
          (when (/= 0 (logand mask #xFF00))
            (let ((marr (logand (+ (aref *vdc-regs* 1) (vdc-inc-step)) #x7FFF)))
              (declare (type u16 marr))
              (setf (aref *vdc-regs* 1) marr)
              (setq *vdc-read-buf* (vram-r16 marr)))))
  :read-acts t
  :write ((when (/= 0 (logand mask #x00FF))
            (setq *vdc-write-lo* (ldb (byte 8 0) written)))
          (when (/= 0 (logand mask #xFF00))
            (let ((mawr (aref *vdc-regs* 0)))
              (declare (type u16 mawr))
              (vram-w16 mawr (logior *vdc-write-lo* (logand written #xFF00)))
              (setf (aref *vdc-regs* 0) (logand (+ mawr (vdc-inc-step)) #x7FFF))))))
(defdevreg vdc-reg plain-low (#x06 :count 15 :stride 2) :place (aref *vdc-regs* (+ 3 i)))
(defvdcreg lenr  #x12 (vdc-run-vram-dma))
(defvdcreg dvssr #x13 (vdc-run-satb-dma))
(defdevreg vdc-reg plain-high (#x28 :count 12 :stride 2) :place (aref *vdc-regs* (+ 20 i)))
(define-device-access vdc-reg :parts (vdc-reg-get vdc-reg-put))

(defdevice vdc-port :size 4 :width 8)
;; a read of the status clears it and releases IRQ1
(defdevreg vdc-port status 0 :access :ro
  :read (prog1 *vdc-sr*
          (setq *vdc-sr* 0 *vdc-irq-line* 0)
          (pce-update-irq))
  :read-acts t)
(defdevreg vdc-port address 0 :access :wo :place *vdc-ar* :keep #x1F)
;; the selected register's low and high byte
(defdevreg vdc-port selected (2 :count 2) :keep 0
  :read (vdc-reg-get (+ (* 2 *vdc-ar*) i) 1)
  :read-acts t
  :write ((vdc-reg-put (+ (* 2 *vdc-ar*) i) 1 written)))
(define-device-access vdc-port :read vdc-read8 :write vdc-write8)

(defun grb333-to-rgb888 (c)
  "Convert HuC6260 9-bit GRB333 colour (GGG RRR BBB) to 24-bit #x00RRGGBB."
  (declare (type u16 c))
  (let* ((g3 (ldb (byte 3 6) c))
         (r3 (ldb (byte 3 3) c))
         (b3 (ldb (byte 3 0) c))
         (r (logior (ash r3 5) (ash r3 2) (ash r3 -1)))
         (g (logior (ash g3 5) (ash g3 2) (ash g3 -1)))
         (b (logior (ash b3 5) (ash b3 2) (ash b3 -1))))
    (declare (type u8 g3 r3 b3 r g b))
    (logior (ash r 16) (ash g 8) b)))

;;; ---- Per-scanline VDC renderer (256x240: 8x8 4bpp BG tiles + 64 SATB sprites) --------------

;; the picture is ISA.HUC6270:PICTURE (src/isa/huc6270); a line is what VRAM, SATB and registers have as it begins
(define-layer-rows vdc isa.huc6270:picture
  (vram i (vram-r16 i) :page 256 :marks *vdc-vram-marks*)
  (satb i (satb-r16 i))
  (r i (aref *vdc-regs* i))
  (colours i (grb333-to-rgb888 (aref *vce-pal* i)) :page 32 :marks *vce-pal-marks*))

(defun vdc-render-line (y)
  "Render one visible NTSC scanline (Y = 0..239) through ISA.HUC6270:PICTURE."
  (declare (type u32 y))
  (vdc-line y)
  nil)
