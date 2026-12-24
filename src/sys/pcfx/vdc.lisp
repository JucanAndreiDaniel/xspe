;;;; vdc.lisp - Dual HuC6270 VDCs (VDC-A & VDC-B), HuC6261 VCE (512x16-bit YUV844 palette & priority
;;;;            compositor), HuC6272 KING (512 KiB KRAM & SCSI/BG/ADPCM stubs), HuC6271 RAINBOW & HuC6230 SoundBox.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.pcfx)

;; Forward-declared ICU update (defined in mem.lisp)
(declaim (notinline pcfx-update-irq))

;;; ---- Dual HuC6270 VDC state (idx 0 = VDC-A at 0x400, idx 1 = VDC-B at 0x500) ----------------

(declaim (type u32 *vdc-dmas*)
         (type (simple-array u8 (2)) *vdc-ar* *vdc-sr* *vdc-irq-line*)
         (type (simple-array u16 (2)) *vdc-read-buf* *vdc-write-lo*)
         (type (simple-array u16 (64)) *vdc-regs*)
         (type u8 *vce-ar*)
         (type (simple-array u16 (16)) *vce-regs*)
         (type (simple-array u16 (512)) *vce-pal*)
         (type (simple-array u8 (256)) *line-prio*)
         (type u8 *king-ar* *rainbow-ar*)
         (type u32 *king-kram-ra* *king-kram-wa* *king-kram-mode*)
         (type (simple-array u32 (128)) *king-regs*)
         (type (simple-array u16 (16)) *rainbow-regs*)
         (type (simple-array u8 (32)) *soundbox-regs*))

(defparameter *vdc-ar* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *vdc-sr* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *vdc-irq-line* (make-array 2 :element-type 'u8 :initial-element 0))
(defparameter *vdc-read-buf* (make-array 2 :element-type 'u16 :initial-element 0))
(defparameter *vdc-write-lo* (make-array 2 :element-type 'u16 :initial-element 0))
(defparameter *vdc-regs* (make-array 64 :element-type 'u16 :initial-element 0))
(defparameter *vdc-dmas* 0)

(defparameter *vce-ar* 0)
(defparameter *vce-regs* (make-array 16 :element-type 'u16 :initial-element 0))
(defparameter *vce-pal* (make-array 512 :element-type 'u16 :initial-element 0))
(defparameter *line-prio* (make-array 256 :element-type 'u8 :initial-element 0))

(defparameter *king-ar* 0)
(defparameter *king-kram-ra* 0)
(defparameter *king-kram-wa* 0)
(defparameter *king-kram-mode* 0)
(defparameter *king-regs* (make-array 128 :element-type 'u32 :initial-element 0))

(defparameter *rainbow-ar* 0)
(defparameter *rainbow-regs* (make-array 16 :element-type 'u16 :initial-element 0))
(defparameter *soundbox-regs* (make-array 32 :element-type 'u8 :initial-element 0))

(defun vdc-reset ()
  "Reset both HuC6270 VDCs, HuC6261 VCE, HuC6272 KING, HuC6271 RAINBOW and HuC6230 SoundBox."
  (setq *vdc-dmas* 0 *vce-ar* 0 *king-ar* 0 *king-kram-ra* 0 *king-kram-wa* 0 *king-kram-mode* 0
        *rainbow-ar* 0)
  (dotimes (i 2)
    (setf (aref *vdc-ar* i) 0
          (aref *vdc-sr* i) 0
          (aref *vdc-irq-line* i) 0
          (aref *vdc-read-buf* i) 0
          (aref *vdc-write-lo* i) 0))
  (dotimes (i 64) (setf (aref *vdc-regs* i) 0))
  (dotimes (i 16) (setf (aref *vce-regs* i) 0 (aref *rainbow-regs* i) 0))
  (dotimes (i 512) (setf (aref *vce-pal* i) 0))
  (dotimes (i 128) (setf (aref *king-regs* i) 0))
  (dotimes (i 32) (setf (aref *soundbox-regs* i) 0))
  nil)

(defun vdc-reg (idx reg)
  (declare (type u8 idx reg))
  (aref *vdc-regs* (+ (* idx 32) (logand reg #x1F))))

(defun vdc-set-reg (idx reg val)
  (declare (type u8 idx reg) (type u16 val))
  (setf (aref *vdc-regs* (+ (* idx 32) (logand reg #x1F))) val)
  nil)

(defun vram-r16 (idx waddr)
  (declare (type u8 idx) (type u32 waddr))
  (let ((base (if (= idx 0) +vram0-base+ +vram1-base+)))
    (declare (type u32 base))
    (mem-read 16 (+ base (* (logand waddr #x7FFF) 2)) :le)))

(defun vram-w16 (idx waddr val)
  (declare (type u8 idx) (type u32 waddr) (type u16 val))
  (let ((base (if (= idx 0) +vram0-base+ +vram1-base+)))
    (declare (type u32 base))
    (mem-write 16 (+ base (* (logand waddr #x7FFF) 2)) val :le))
  nil)

(defun satb-r16 (idx waddr)
  (declare (type u8 idx) (type u32 waddr))
  (let ((base (if (= idx 0) +satb0-base+ +satb1-base+)))
    (declare (type u32 base))
    (mem-read 16 (+ base (* (logand waddr #xFF) 2)) :le)))

(defun satb-w16 (idx waddr val)
  (declare (type u8 idx) (type u32 waddr) (type u16 val))
  (let ((base (if (= idx 0) +satb0-base+ +satb1-base+)))
    (declare (type u32 base))
    (mem-write 16 (+ base (* (logand waddr #xFF) 2)) val :le))
  nil)

(defun kram-r16 (waddr)
  (declare (type u32 waddr))
  (mem-read 16 (+ +kram-base+ (* (logand waddr #x3FFFF) 2)) :le))

(defun kram-w16 (waddr val)
  (declare (type u32 waddr) (type u16 val))
  (mem-write 16 (+ +kram-base+ (* (logand waddr #x3FFFF) 2)) val :le)
  nil)

(defun vdc-inc-step (idx)
  "VRAM address auto-increment from CR (R05) bits 12..11: 1, 32, 64 or 128."
  (declare (type u8 idx))
  (case (ldb (byte 2 11) (vdc-reg idx #x05))
    (0 1) (1 32) (2 64) (t 128)))

(defun vdc-raise (idx sr-bit cr-bit)
  (declare (type u8 idx sr-bit cr-bit))
  (setf (aref *vdc-sr* idx) (logior (aref *vdc-sr* idx) sr-bit))
  (when (/= (logand (vdc-reg idx #x05) cr-bit) 0)
    (setf (aref *vdc-irq-line* idx) 1)
    (pcfx-update-irq))
  nil)

(defun vdc-run-vram-dma (idx)
  "Execute synchronous VRAM-to-VRAM DMA (R10 SOUR -> R11 DESR, R12 LENR+1 words)."
  (declare (type u8 idx))
  (let* ((dcr (vdc-reg idx #x0F))
         (sstep (if (/= (logand dcr 4) 0) -1 1))
         (dstep (if (/= (logand dcr 8) 0) -1 1))
         (src (vdc-reg idx #x10))
         (dst (vdc-reg idx #x11))
         (cnt (+ (vdc-reg idx #x12) 1)))
    (declare (type u16 dcr src dst) (type (signed-byte 32) sstep dstep) (type u32 cnt))
    (dotimes (i cnt)
      (vram-w16 idx dst (vram-r16 idx src))
      (setq src (logand (+ src sstep) #x7FFF)
            dst (logand (+ dst dstep) #x7FFF)))
    (vdc-set-reg idx #x10 src)
    (vdc-set-reg idx #x11 dst)
    (vdc-set-reg idx #x12 0)
    (setq *vdc-dmas* (+ *vdc-dmas* 1))
    (setf (aref *vdc-sr* idx) (logior (aref *vdc-sr* idx) #x10))
    (when (/= (logand dcr 2) 0)
      (setf (aref *vdc-irq-line* idx) 1)
      (pcfx-update-irq)))
  nil)

(defun vdc-run-satb-dma (idx)
  "Copy 256 words (64 sprites) from VRAM[DVSSR] into SATB."
  (declare (type u8 idx))
  (let ((src (vdc-reg idx #x13))
        (dcr (vdc-reg idx #x0F)))
    (declare (type u16 src dcr))
    (dotimes (i 256)
      (satb-w16 idx i (vram-r16 idx (+ src i))))
    (setq *vdc-dmas* (+ *vdc-dmas* 1))
    (setf (aref *vdc-sr* idx) (logior (aref *vdc-sr* idx) #x08))
    (when (/= (logand dcr 1) 0)
      (setf (aref *vdc-irq-line* idx) 1)
      (pcfx-update-irq)))
  nil)

;;; HuC6270: the registers that AR selects, at 64 * VDC + 2 * AR (I the VDC). An AR with no name keeps its word.
(defdevice huc6270 :size #x80 :width 16
  :rest (aref *vdc-regs* (ash off -1)) :rest-write ((setf (aref *vdc-regs* (ash off -1)) (wrap 16 v))))
(defdevreg huc6270 mawr   (#x00 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x00)))
(defdevreg huc6270 marr (#x02 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x01))
  :write ((setf (aref *vdc-read-buf* i) (vram-r16 i v))))
;; VRR / VWR: the data port of VRAM, at MARR for a read and MAWR for a write
(defdevreg huc6270 vrr (#x04 :count 2 :stride #x40) :access :ro :read-acts t
  :read (let ((val (aref *vdc-read-buf* i))
              (marr (logand (+ (vdc-reg i 1) (vdc-inc-step i)) #x7FFF)))
          (declare (type u16 val marr))
          (vdc-set-reg i 1 marr)
          (setf (aref *vdc-read-buf* i) (vram-r16 i marr))
          val))
(defdevreg huc6270 vwr (#x04 :count 2 :stride #x40) :access :wo :keep 0
  :write ((let ((mawr (vdc-reg i 0)))
            (declare (type u16 mawr))
            (vram-w16 i mawr v)
            (vdc-set-reg i 0 (logand (+ mawr (vdc-inc-step i)) #x7FFF)))))
(defdevreg huc6270 cr     (#x0A :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x05)))
(defdevreg huc6270 rcr    (#x0C :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x06)))
(defdevreg huc6270 bxr    (#x0E :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x07)))
(defdevreg huc6270 byr    (#x10 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x08)))
(defdevreg huc6270 mwr    (#x12 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x09)))
(defdevreg huc6270 hsr    (#x14 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x0A)))
(defdevreg huc6270 hdr    (#x16 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x0B)))
(defdevreg huc6270 vpr    (#x18 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x0C)))
(defdevreg huc6270 vdw    (#x1A :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x0D)))
(defdevreg huc6270 vcr    (#x1C :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x0E)))
(defdevreg huc6270 dcr    (#x1E :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x0F)))
(defdevreg huc6270 sour   (#x20 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x10)))
(defdevreg huc6270 desr   (#x22 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x11)))
(defdevreg huc6270 lenr (#x24 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x12))
  :write ((vdc-run-vram-dma i)))
(defdevreg huc6270 dvssr (#x26 :count 2 :stride #x40) :place (aref *vdc-regs* (+ (* i 32) #x13))
  :write ((vdc-run-satb-dma i)))
(define-device-access huc6270 :read huc6270-read :write huc6270-write)

;;; The two ports of each VDC, at 8 * VDC: the status when read and AR when written, and the data
(defdevice vdc-port :size #x10)
(defdevreg vdc-port status (#x0 :count 2 :stride 8) :access :ro :read-acts t
  :read (let ((sr (aref *vdc-sr* i)))
          (declare (type u8 sr))
          (setf (aref *vdc-sr* i) 0
                (aref *vdc-irq-line* i) 0)
          (pcfx-update-irq)
          sr))
(defdevreg vdc-port ar   (#x0 :count 2 :stride 8) :access :wo :place (aref *vdc-ar* i) :keep #x1F)
(defdevreg vdc-port data (#x4 :count 2 :stride 8) :keep 0 :read-acts t
  :read (huc6270-read (+ (* i 64) (* 2 (logand (aref *vdc-ar* i) #x1F))))
  :write ((huc6270-write (+ (* i 64) (* 2 (logand (aref *vdc-ar* i) #x1F))) (wrap 16 v))))
(define-device-access vdc-port :read vdc-port-read :write vdc-port-write)

(defun vdc-read16 (idx off)
  "16-bit HuC6270 VDC read (off 0 = SR, off 4 = Data)."
  (declare (type u8 idx) (type u32 off))
  (vdc-port-read (+ (* idx 8) (logand off 4))))

(defun vdc-write16 (idx off val)
  "16-bit HuC6270 VDC write (off 0 = AR, off 4 = Data)."
  (declare (type u8 idx) (type u32 off) (type u16 val))
  (vdc-port-write (+ (* idx 8) (logand off 4)) val)
  nil)

;;; ---- HuC6261 VCE (512 x 16-bit YUV844 palette & priority compositor) ------------------------

(defun clamp-u8 (v)
  (declare (type (signed-byte 32) v))
  (cond ((< v 0) 0)
        ((> v 255) 255)
        (t v)))

(defun yuv844-to-rgb888 (yuv)
  "Convert HuC6261 16-bit YUV844 (YYYYYYYY UUUU VVVV, U/V biased by 8) to #x00RRGGBB."
  (declare (type u16 yuv))
  (let* ((y (ldb (byte 8 8) yuv))
         (u (- (ldb (byte 4 4) yuv) 8))
         (v (- (ldb (byte 4 0) yuv) 8))
         (r (clamp-u8 (+ y (ash (* 2871 v) -7))))
         (g (clamp-u8 (- y (ash (+ (* 704 u) (* 1464 v)) -7))))
         (b (clamp-u8 (+ y (ash (* 3632 u) -7)))))
    (declare (type (signed-byte 32) y u v) (type u8 r g b))
    (logior (ash r 16) (ash g 8) b)))

;;; HuC6261: the registers that AR selects, at 2 * AR: the colour table's address, and its data
(defdevice huc6261 :size #x20 :width 16
  :rest (aref *vce-regs* (ash off -1)) :rest-write ((setf (aref *vce-regs* (ash off -1)) (wrap 16 v))))
(defdevreg huc6261 cta #x02 :place (aref *vce-regs* 1) :keep #x1FF)
(defdevreg huc6261 ctw #x04 :access :ro :read (aref *vce-pal* (logand (aref *vce-regs* 1) #x1FF)))
(defdevreg huc6261 ctw-write #x04 :access :wo :keep 0
  :write ((let ((idx (logand (aref *vce-regs* 1) #x1FF)))
            (declare (type u16 idx))
            (setf (aref *vce-pal* idx) (wrap 16 v)
                  (aref *vce-regs* 1) (logand (+ idx 1) #x1FF)))))
(defdevreg huc6261 ctr #x06 :place (aref *vce-regs* 3) :read-acts t
  :read (let* ((idx (logand (aref *vce-regs* 1) #x1FF))
               (val (aref *vce-pal* idx)))
          (declare (type u16 idx val))
          (setf (aref *vce-regs* 1) (logand (+ idx 1) #x1FF))
          val))
(define-device-access huc6261 :read huc6261-read :write huc6261-write)

(defdevice vce-port :size 8)
(defdevreg vce-port status #x0 :access :ro
  :read (logior (logand *scanline* #x1FF)
                (if (>= *scanline* +screen-h+) #x4000 0)))
(defdevreg vce-port ar   #x0 :access :wo :place *vce-ar* :keep #x0F)
(defdevreg vce-port data #x4 :keep 0 :read-acts t
  :read (huc6261-read (* 2 (logand *vce-ar* #x0F)))
  :write ((huc6261-write (* 2 (logand *vce-ar* #x0F)) (wrap 16 v))))
(define-device-access vce-port :read vce-port-read :write vce-port-write)

(defun vce-read16 (off)
  "16-bit HuC6261 VCE read (off 0 = scanline/status, off 4 = selected register)."
  (declare (type u32 off))
  (vce-port-read off))

(defun vce-write16 (off val)
  "16-bit HuC6261 VCE write (off 0 = AR, off 4 = Data)."
  (declare (type u32 off) (type u16 val))
  (vce-port-write off val)
  nil)

;;; ---- HuC6272 KING (512 KiB KRAM, SCSI/CD-ROM & BG/ADPCM register bank) ----------------------

(defun king-kram-step (addr-reg)
  "Extract signed/unsigned auto-increment step from KING KRAM address register bits 27..18."
  (declare (type u32 addr-reg))
  (ldb (byte 10 18) addr-reg))

;;; HuC6272: the registers that AR selects, at 4 * AR; three of them are KRAM's mode and addresses, one its data
(defdevice huc6272 :size #x200
  :rest (aref *king-regs* (ash off -2)) :rest-write ((setf (aref *king-regs* (ash off -2)) v)))
(defdevreg huc6272 kram-mode          #x20 :place *king-kram-mode*)
(defdevreg huc6272 kram-read-address  #x24 :place *king-kram-ra*)
(defdevreg huc6272 kram-write-address #x28 :place *king-kram-wa*)
(defdevreg huc6272 kram-read #x2C :access :ro :read-acts t
  :read (let* ((waddr (logand *king-kram-ra* #x3FFFF))
               (step (king-kram-step *king-kram-ra*))
               (lo (kram-r16 waddr))
               (hi (kram-r16 (+ waddr 1))))
          (declare (type u32 waddr step) (type u16 lo hi))
          (setq *king-kram-ra*
                (logior (logand *king-kram-ra* #xFFFC0000)
                        (logand (+ waddr (if (= step 0) 0 step)) #x3FFFF)))
          (logior lo (ash hi 16))))
(defdevreg huc6272 kram-write #x2C :access :wo :keep 0
  :write ((let ((waddr (logand *king-kram-wa* #x3FFFF))
                (step (king-kram-step *king-kram-wa*)))
            (declare (type u32 waddr step))
            (kram-w16 waddr (logand v #xFFFF))
            (setq *king-kram-wa*
                  (logior (logand *king-kram-wa* #xFFFC0000)
                          (logand (+ waddr step) #x3FFFF))))))
(define-device-access huc6272 :read huc6272-read :write huc6272-write)

(defdevice king-port :size 8)
(defdevreg king-port status #x0 :access :ro :read 0) ; idle: no SCSI or DMA error pending
(defdevreg king-port ar     #x0 :access :wo :place *king-ar* :keep #x7F)
(defdevreg king-port data   #x4 :keep 0 :read-acts t
  :read (huc6272-read (* 4 (logand *king-ar* #x7F)))
  :write ((huc6272-write (* 4 (logand *king-ar* #x7F)) v)))
(define-device-access king-port :read king-port-read :write king-port-write)

(defun king-read32 (off)
  "32-bit HuC6272 KING read (off 0 = status, off 4 = data)."
  (declare (type u32 off))
  (king-port-read off))

(defun king-write32 (off val)
  "32-bit HuC6272 KING write (off 0 = AR, off 4 = data)."
  (declare (type u32 off) (type u32 val))
  (king-port-write off val)
  nil)

;;; ---- HuC6271 RAINBOW & HuC6230 SoundBox register stubs --------------------------------------

(defdevice rainbow-port :size 8)
(defdevreg rainbow-port status #x0 :access :ro :read 0)
(defdevreg rainbow-port ar     #x0 :access :wo :place *rainbow-ar* :keep #x0F)
(defdevreg rainbow-port data   #x4 :keep 0
  :read (aref *rainbow-regs* *rainbow-ar*)
  :write ((setf (aref *rainbow-regs* *rainbow-ar*) (wrap 16 v))))
(define-device-access rainbow-port :read rainbow-port-read :write rainbow-port-write)

(defdevice soundbox :size #x20 :width 8)
(defdevreg soundbox reg (#x00 :count 32) :place (aref *soundbox-regs* i))
(define-device-access soundbox :read soundbox-reg-read :write soundbox-reg-write)

(defun rainbow-read16 (off)
  (declare (type u32 off))
  (rainbow-port-read off))

(defun rainbow-write16 (off val)
  (declare (type u32 off) (type u16 val))
  (rainbow-port-write off val)
  nil)

(defun soundbox-read8 (off)
  (declare (type u32 off))
  (soundbox-reg-read off))

(defun soundbox-write8 (off val)
  (declare (type u32 off) (type u8 val))
  (soundbox-reg-write off val)
  nil)

;;; ---- Per-scanline Dual-VDC + HuC6261 Priority Compositor (256x240) --------------------------

(defun vdc-bg-pixel (idx x y)
  "Return (values pal-idx colour-idx) for VDC IDX BG pixel (X, Y) in 4bpp planar BAT."
  (declare (type u8 idx) (type u32 x y))
  (let* ((mwr (vdc-reg idx #x09))
         (mw-bits (ldb (byte 2 4) mwr))
         (mw (case mw-bits (0 32) (1 64) (t 128)))
         (mh (if (/= (logand mwr #x40) 0) 64 32))
         (bx (logand (+ x (vdc-reg idx #x07)) (- (* mw 8) 1)))
         (by (logand (+ y (vdc-reg idx #x08)) (- (* mh 8) 1)))
         (tx (ash bx -3))
         (ty (ash by -3))
         (fx (- 7 (logand bx 7)))
         (fy (logand by 7))
         (bat (vram-r16 idx (+ tx (* ty mw))))
         (pal (ldb (byte 4 12) bat))
         (tile (ldb (byte 12 0) bat))
         (base (* tile 16))
         (w01 (vram-r16 idx (+ base fy)))
         (w23 (vram-r16 idx (+ base 8 fy)))
         (c0 (ldb (byte 1 fx) (ldb (byte 8 0) w01)))
         (c1 (ldb (byte 1 fx) (ldb (byte 8 8) w01)))
         (c2 (ldb (byte 1 fx) (ldb (byte 8 0) w23)))
         (c3 (ldb (byte 1 fx) (ldb (byte 8 8) w23)))
         (ci (logior c0 (ash c1 1) (ash c2 2) (ash c3 3))))
    (declare (type u16 mwr bat w01 w23) (type u32 mw mh bx by tx ty tile base)
             (type u8 mw-bits fx fy pal c0 c1 c2 c3 ci))
    (values pal ci)))

(defun vdc-composite-bg (idx y srow pal-off prio)
  "Composite VDC IDX background layer onto scanline Y where PRIO >= *line-prio*[x]."
  (declare (type u8 idx prio) (type u32 y srow pal-off))
  (when (and (/= prio 0) (/= (logand (vdc-reg idx #x05) #x0080) 0))
    (dotimes (x +screen-w+)
      (multiple-value-bind (pal ci) (vdc-bg-pixel idx x y)
        (declare (type u8 pal ci))
        (when (and (/= ci 0) (>= prio (aref *line-prio* x)))
          (let* ((pidx (logand (+ pal-off (* pal 16) ci) #x1FF))
                 (rgb (yuv844-to-rgb888 (aref *vce-pal* pidx))))
            (declare (type u32 pidx rgb))
            (mem-write 32 (+ srow (* x 4)) rgb :le)
            (setf (aref *line-prio* x) prio))))))
  nil)

(defun vdc-composite-sprites (idx y srow pal-off prio)
  "Composite VDC IDX SATB sprites onto scanline Y where PRIO >= *line-prio*[x]."
  (declare (type u8 idx prio) (type u32 y srow pal-off))
  (when (and (/= prio 0) (/= (logand (vdc-reg idx #x05) #x0040) 0))
    (loop for si from 63 downto 0 do
      (let* ((sy-raw (logand (satb-r16 idx (* si 4)) #x3FF))
             (sx-raw (logand (satb-r16 idx (+ (* si 4) 1)) #x3FF))
             (pat    (satb-r16 idx (+ (* si 4) 2)))
             (attr   (satb-r16 idx (+ (* si 4) 3)))
             (sy     (- (sext 16 sy-raw) 64))
             (sx     (- (sext 16 sx-raw) 32))
             (cw     (if (/= (logand attr #x0100) 0) 32 16))
             (ch-code (ldb (byte 2 12) attr))
             (ch     (case ch-code (0 16) (1 32) (t 64)))
             (pal    (logand attr #xF)))
        (declare (type u16 sy-raw sx-raw pat attr) (type (signed-byte 32) sy sx)
                 (type u32 cw ch) (type u8 ch-code pal))
        (when (and (>= y sy) (< y (+ sy ch)))
          (let* ((dy-raw (- y sy))
                 (dy (if (/= (logand attr #x8000) 0) (- ch 1 dy-raw) dy-raw))
                 (cell-y (ash dy -4))
                 (py (logand dy 15))
                 (base-cell (logand (ash pat -1) #x3FF)))
            (declare (type u32 dy-raw dy cell-y py base-cell))
            (dotimes (dx-raw cw)
              (let ((px-scr (+ sx dx-raw)))
                (declare (type (signed-byte 32) px-scr))
                (when (and (>= px-scr 0) (< px-scr +screen-w+))
                  (let* ((dx (if (/= (logand attr #x0800) 0) (- cw 1 dx-raw) dx-raw))
                         (cell-x (ash dx -4))
                         (px (- 15 (logand dx 15)))
                         (cell (+ base-cell cell-x (* cell-y 2)))
                         (cbase (* cell 64))
                         (p0 (vram-r16 idx (+ cbase py)))
                         (p1 (vram-r16 idx (+ cbase 16 py)))
                         (p2 (vram-r16 idx (+ cbase 32 py)))
                         (p3 (vram-r16 idx (+ cbase 48 py)))
                         (ci (logior (ldb (byte 1 px) p0)
                                     (ash (ldb (byte 1 px) p1) 1)
                                     (ash (ldb (byte 1 px) p2) 2)
                                     (ash (ldb (byte 1 px) p3) 3))))
                    (declare (type u32 dx cell-x px cell cbase) (type u16 p0 p1 p2 p3) (type u8 ci))
                    (when (and (/= ci 0) (>= prio (aref *line-prio* px-scr)))
                      (let* ((pidx (logand (+ pal-off 256 (* pal 16) ci) #x1FF))
                             (rgb (yuv844-to-rgb888 (aref *vce-pal* pidx))))
                        (declare (type u32 pidx rgb))
                        (mem-write 32 (+ srow (* px-scr 4)) rgb :le)
                        (setf (aref *line-prio* px-scr) prio))))))))))))
  nil)

(defun vce-render-line (y)
  "Composite one visible NTSC scanline (Y = 0..239) from VDC-A & VDC-B via HuC6261 into +screen+."
  (declare (type u32 y))
  (when (< y +screen-h+)
    (let* ((srow (+ +screen+ (* y +screen-w+ 4)))
           (mode (aref *vce-regs* #x00))
           (pofs (aref *vce-regs* #x04))
           (prio0 (aref *vce-regs* #x08))
           (vdca-on (/= (logand mode #x1000) 0))
           (vdcb-on (/= (logand mode #x2000) 0))
           (pofa (* (ldb (byte 8 0) pofs) 2))
           (pofb (* (ldb (byte 8 8) pofs) 2))
           (pa-bg (if vdca-on (ldb (byte 3 0) prio0) 0))
           (pa-sp (if vdca-on (ldb (byte 3 3) prio0) 0))
           (pb-bg (if vdcb-on (ldb (byte 3 6) prio0) 0))
           (pb-sp (if vdcb-on (ldb (byte 3 9) prio0) 0))
           (bg0 (yuv844-to-rgb888 (aref *vce-pal* 0))))
      (declare (type u32 srow pofa pofb bg0) (type u16 mode pofs prio0)
               (type u8 pa-bg pa-sp pb-bg pb-sp))
      (dotimes (x +screen-w+)
        (mem-write 32 (+ srow (* x 4)) bg0 :le)
        (setf (aref *line-prio* x) 0))
      (vdc-composite-bg 1 y srow pofb pb-bg)
      (vdc-composite-bg 0 y srow pofa pa-bg)
      (vdc-composite-sprites 1 y srow pofb pb-sp)
      (vdc-composite-sprites 0 y srow pofa pa-sp)))
  nil)
