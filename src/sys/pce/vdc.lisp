;;;; vdc.lisp - HuC6270 VDC (64 KiB VRAM, 8x8 4bpp BG tiles, 64 sprites, DMA, RCR/VBlank IRQs) and HuC6260 VCE (512x9-bit GRB333 palette).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.pce)

;; Forward-declared IRQ helper (defined in bus.lisp)
(declaim (notinline pce-update-irq))

(declaim (type u8 *vdc-ar* *vdc-sr* *vdc-irq-line*)
         (type u16 *vdc-read-buf* *vdc-write-lo* *vce-cta*)
         (type u32 *vdc-dmas*)
         (type (simple-array (unsigned-byte 16) (32)) *vdc-regs*)
         (type (simple-array (unsigned-byte 16) (512)) *vce-pal*))

(defparameter *vdc-ar* 0)               ; selected VDC register (0..1Fh)
(defparameter *vdc-sr* 0)               ; VDC status: bit2=RCR, bit3=DS, bit4=DV, bit5=VBlank
(defparameter *vdc-irq-line* 0)         ; 1 when VDC asserts IRQ1
(defparameter *vdc-read-buf* 0)
(defparameter *vdc-write-lo* 0)
(defparameter *vdc-dmas* 0)
(defparameter *vdc-regs* (make-array 32 :element-type '(unsigned-byte 16) :initial-element 0))

(defparameter *vce-cta* 0)
(defparameter *vce-pal* (make-array 512 :element-type '(unsigned-byte 16) :initial-element 0))

;;; ---- HuC6260 VCE (512 x 9-bit GRB333 palette): its ports -----------------------------------

;;; (VCE-READ8 port), (VCE-WRITE8 port v): the colour table address (CTA), and the colour there, a byte a port.
(defdevice vce :size 8 :width 8 :rest #xFF)
(defdevreg vce control #x0 :var *vce-ctrl* :access :wo)
(defdevreg vce cta-low  #x2 :access :wo :place (ldb (byte 8 0) *vce-cta*))
(defdevreg vce cta-high #x3 :access :wo :place (ldb (byte 8 8) *vce-cta*) :keep 1)
(defdevreg vce colour-low #x4 :keep 0 :read (ldb (byte 8 0) (aref *vce-pal* *vce-cta*))
  :write ((setf (aref *vce-pal* *vce-cta*) (logior (logand (aref *vce-pal* *vce-cta*) #x100) v))))
(defdevreg vce colour-high #x5 :place (ldb (byte 8 8) (aref *vce-pal* *vce-cta*)) :keep 1
  :read (prog1 (logior #xFE (ldb (byte 1 8) (aref *vce-pal* *vce-cta*)))
          (setq *vce-cta* (logand (+ *vce-cta* 1) #x1FF)))
  :read-acts t
  :write ((setq *vce-cta* (logand (+ *vce-cta* 1) #x1FF))))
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
  (mem-write 16 (+ +vram-base+ (* (logand waddr #x7FFF) 2)) val :le)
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

(defun vdc-bg-pixel (x y)
  "Return (values pal-idx colour-idx) for BG pixel (X, Y) in 4bpp planar BAT."
  (declare (type u32 x y))
  (let* ((mwr (aref *vdc-regs* #x09))
         (mw-bits (ldb (byte 2 4) mwr))
         (mw (case mw-bits (0 32) (1 64) (t 128)))
         (mh (if (/= (logand mwr #x40) 0) 64 32))
         (bx (logand (+ x (aref *vdc-regs* #x07)) (- (* mw 8) 1)))
         (by (logand (+ y (aref *vdc-regs* #x08)) (- (* mh 8) 1)))
         (tx (ash bx -3))
         (ty (ash by -3))
         (fx (- 7 (logand bx 7)))
         (fy (logand by 7))
         (bat (vram-r16 (+ tx (* ty mw))))
         (pal (ldb (byte 4 12) bat))
         (tile (ldb (byte 12 0) bat))
         (base (* tile 16))
         (w01 (vram-r16 (+ base fy)))
         (w23 (vram-r16 (+ base 8 fy)))
         (c0 (ldb (byte 1 fx) (ldb (byte 8 0) w01)))
         (c1 (ldb (byte 1 fx) (ldb (byte 8 8) w01)))
         (c2 (ldb (byte 1 fx) (ldb (byte 8 0) w23)))
         (c3 (ldb (byte 1 fx) (ldb (byte 8 8) w23)))
         (ci (logior c0 (ash c1 1) (ash c2 2) (ash c3 3))))
    (declare (type u16 mwr bat w01 w23) (type u32 mw mh bx by tx ty tile base)
             (type u8 mw-bits fx fy pal c0 c1 c2 c3 ci))
    (values pal ci)))

(defun vdc-render-sprites (y srow)
  "Draw active SATB sprites intersecting scanline Y into SROW."
  (declare (type u32 y srow))
  ;; Draw from sprite 63 down to 0 so sprite 0 has highest priority
  (loop for si from 63 downto 0 do
    (let* ((sy-raw (logand (satb-r16 (* si 4)) #x3FF))
           (sx-raw (logand (satb-r16 (+ (* si 4) 1)) #x3FF))
           (pat    (satb-r16 (+ (* si 4) 2)))
           (attr   (satb-r16 (+ (* si 4) 3)))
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
                       (p0 (vram-r16 (+ cbase py)))
                       (p1 (vram-r16 (+ cbase 16 py)))
                       (p2 (vram-r16 (+ cbase 32 py)))
                       (p3 (vram-r16 (+ cbase 48 py)))
                       (ci (logior (ldb (byte 1 px) p0)
                                   (ash (ldb (byte 1 px) p1) 1)
                                   (ash (ldb (byte 1 px) p2) 2)
                                   (ash (ldb (byte 1 px) p3) 3))))
                  (declare (type u32 dx cell-x px cell cbase) (type u16 p0 p1 p2 p3) (type u8 ci))
                  (when (/= ci 0)
                    (let ((rgb (grb333-to-rgb888 (aref *vce-pal* (+ 256 (* pal 16) ci)))))
                      (declare (type u32 rgb))
                      (mem-write 32 (+ srow (* px-scr 4)) rgb :le)))))))))))
  nil)

(defun vdc-render-line (y)
  "Render one visible NTSC scanline (Y = 0..239) into +screen+."
  (declare (type u32 y))
  (when (< y +screen-h+)
    (let* ((srow (+ +screen+ (* y +screen-w+ 4)))
           (cr (aref *vdc-regs* #x05))
           (bg-on (/= (logand cr #x0080) 0))
           (sp-on (/= (logand cr #x0040) 0))
           (bg0 (grb333-to-rgb888 (aref *vce-pal* (if bg-on 0 #x100)))))
      (declare (type u32 srow bg0) (type u16 cr))
      (if (not bg-on)
          (dotimes (x +screen-w+)
            (mem-write 32 (+ srow (* x 4)) bg0 :le))
          (dotimes (x +screen-w+)
            (multiple-value-bind (pal ci) (vdc-bg-pixel x y)
              (declare (type u8 pal ci))
              (let ((rgb (if (= ci 0) bg0 (grb333-to-rgb888 (aref *vce-pal* (+ (* pal 16) ci))))))
                (declare (type u32 rgb))
                (mem-write 32 (+ srow (* x 4)) rgb :le)))))
      (when sp-on
        (vdc-render-sprites y srow))))
  nil)
