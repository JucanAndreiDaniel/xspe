;;;; vic.lisp - MOS 6569 VIC-II video controller: 16-colour palette, text/bitmap/sprite rendering and raster IRQ.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; PAL 6569 (312 raster lines x 63 cycles/line):
;;;; - Supports Standard Text, Multicolour Text, Standard Bitmap, Multicolour
;;;;   Bitmap, and 8 hardware sprites (24x21, hires/multicolour, X/Y expand).
;;;; - Renders into a 384x272 framebuffer (320x200 active area at raster lines
;;;;   51..250 with 32px left/right and 36px top/bottom border showing $D020).
;;;; - Fires Raster IRQ (IRR bit 0) at cycle 0 when *RASTER-LINE* matches the
;;;;   9-bit raster compare register ($D011 bit 7 : $D012).

(in-package :sys.c64)

;; Standard 16-colour C64 palette (Colodore / Pepto RGB888)
(declaim (type (simple-array u32 (16)) *vic-pal*)
         (type (simple-array u8 (64)) *vic-regs* *vic-vmem-marks*)
         (type (simple-array u8 (16)) *vic-cram-marks*)
         (type u16 *vic-raster-cmp*)
         (type u8 *vic-irr* *vic-imr*))

(defparameter *vic-pal*
  (make-array 16 :element-type 'u32 :initial-contents
    '(#x000000 #xFFFFFF #x813338 #x75CEC8
      #x8E3C97 #x56AC4D #x2E2C9B #xEDF171
      #x8E5029 #x553800 #xC46C71 #x4A4A4A
      #x7B7B7B #xA9FF9F #x706DEB #xB2B2B2)))

(defparameter *vic-regs* (make-array 64 :element-type 'u8 :initial-element 0))
(defvar *vic-vmem-marks* (make-array 64 :element-type 'u8 :initial-element 0) "a 256-byte page of the VIC-II 16 KiB view was written")
(defvar *vic-cram-marks* (make-array 16 :element-type 'u8 :initial-element 0) "a 64-byte page of Color RAM was written")
(define-run-variables *vic-vmem-marks* *vic-cram-marks*)
(defparameter *vic-raster-cmp* 0)
(defparameter *vic-irr* 0)              ; bits 0..3: raster, spr-bg, spr-spr, lightpen
(defparameter *vic-imr* 0)

(defun vic-mark-all-vmem ()
  "mark all 64 pages of the VIC-II 16 KiB view dirty (e.g. after a CIA2 bank change)"
  (dotimes (p 64) (setf (aref *vic-vmem-marks* p) 1))
  nil)

(defun vic-irq-active-p ()
  (if (/= (logand *vic-irr* *vic-imr* #x0F) 0) 1 0))

(defun vic-power-on ()
  (dotimes (i 64) (setf (aref *vic-regs* i) 0))
  (setf (aref *vic-regs* #x11) #x1B     ; DEN=1, RSEL=1 (25 rows), YSCROLL=3
        (aref *vic-regs* #x16) #xC8     ; CSEL=1 (40 cols)
        (aref *vic-regs* #x18) #x14     ; screen $0400, char $1000
        (aref *vic-regs* #x20) 14       ; light blue border
        (aref *vic-regs* #x21) 6)       ; blue background
  (setq *vic-raster-cmp* 0 *vic-irr* 0 *vic-imr* 0
        *raster-line* 0 *line-cycle* 0)
  (vic-mark-all-vmem)
  (dotimes (p 16) (setf (aref *vic-cram-marks* p) 1))
  nil)

(defun vic-mem-read8 (addr)
  "read byte as seen by VIC-II within the current 16 KiB bank (Character ROM at $1000/$9000)"
  (declare (type u16 addr))
  (let ((full (logand (+ (cia-vic-bank) (logand addr #x3FFF)) #xFFFF)))
    (declare (type u16 full))
    (if (or (= (logand full #xF000) #x1000) (= (logand full #xF000) #x9000))
        (mem-read 8 (+ +chargen+ (logand full #x0FFF)))
        (mem-read 8 (+ +ram+ full)))))

;; the picture is ISA.VIC2:PICTURE (src/isa/vic2/pixel.lisp); each visible scanline captures
;; the VIC-II registers, 16 KiB bank view, and Color RAM as they stand when the line begins.
(define-layer-rows vic-pic isa.vic2:picture
  (vmem i (vic-mem-read8 (logand i #x3FFF)) :page 256 :marks *vic-vmem-marks*)
  (cram i (logand (mem-read 8 (+ +cram+ i)) 15) :page 64 :marks *vic-cram-marks*)
  (r i (aref *vic-regs* i))
  (colours i (aref *vic-pal* i)))

(defun vic-render-line (line)
  "record visible raster LINE (15..286) into the declarative VIC-II picture"
  (declare (type u16 line))
  (when (and (>= line +first-vis-line+) (< line (+ +first-vis-line+ +screen-h+)))
    (vic-pic-line (- line +first-vis-line+)))
  nil)

(defun vic-check-raster-irq ()
  (when (= *raster-line* *vic-raster-cmp*)
    (setq *vic-irr* (logior *vic-irr* 1))
    (c64-update-irq))
  nil)

(defun vic-tick ()
  "advance VIC-II by 1 CPU cycle"
  (when (= *line-cycle* 0)
    (vic-check-raster-irq)
    (vic-render-line *raster-line*))
  (setq *line-cycle* (+ *line-cycle* 1))
  (when (>= *line-cycle* +cycles-per-line+)
    (setq *line-cycle* 0 *raster-line* (+ *raster-line* 1))
    (when (>= *raster-line* +lines-per-frame+)
      (setq *raster-line* 0
            *frames* (+ *frames* 1)
            *frame-done* 1)
      (c64-frame)))
  nil)

;; the VIC-II's 47 registers, at every 64th byte of its page; the other offsets read FFh
(defdevice vic :size #x40 :width 8 :rest #xFF)
(defdevreg vic sprite-xy (#x00 :count 16) :place (aref *vic-regs* (+ #x00 i)))
(defdevreg vic msb-x    #x10 :place (aref *vic-regs* #x10))
(defdevreg vic control1 #x11 :place (aref *vic-regs* #x11)      ; bit 7 reads the raster's bit 8, and writes the compare's
  :read (logior (logand (aref *vic-regs* #x11) #x7F) (ash (logand (ash *raster-line* -8) 1) 7))
  :write ((setq *vic-raster-cmp* (logior (logand *vic-raster-cmp* #xFF) (ash (ldb (byte 1 7) v) 8)))))
(defdevreg vic raster   #x12 :place (aref *vic-regs* #x12) :read (logand *raster-line* #xFF)
  :write ((setq *vic-raster-cmp* (logior (logand *vic-raster-cmp* #x100) v))))
(defdevreg vic lp-x     #x13 :place (aref *vic-regs* #x13))
(defdevreg vic lp-y     #x14 :place (aref *vic-regs* #x14))
(defdevreg vic sprite-enable #x15 :place (aref *vic-regs* #x15))
(defdevreg vic control2 #x16 :place (aref *vic-regs* #x16) :ones #xC0)
(defdevreg vic expand-y #x17 :place (aref *vic-regs* #x17))
(defdevreg vic memory   #x18 :place (aref *vic-regs* #x18) :ones #x01)
(defdevreg vic irr      #x19 :keep 0                              ; the four sources; a 1 written clears one
  :read (logior #x70 (logand *vic-irr* #x0F) (if (= (vic-irq-active-p) 1) #x80 0))
  :write ((setq *vic-irr* (logandc2 *vic-irr* (logand v #x0F))) (c64-update-irq)))
(defdevreg vic imr      #x1A :keep 0 :read (logior #xF0 (logand *vic-imr* #x0F))
  :write ((setq *vic-imr* (logand v #x0F)) (c64-update-irq)))
(defdevreg vic priority #x1B :place (aref *vic-regs* #x1B))
(defdevreg vic sprite-mc #x1C :place (aref *vic-regs* #x1C))
(defdevreg vic expand-x #x1D :place (aref *vic-regs* #x1D))
(defdevreg vic coll-ss  #x1E :place (aref *vic-regs* #x1E))
(defdevreg vic coll-sb  #x1F :place (aref *vic-regs* #x1F))
;; border, four backgrounds, two multicolours, eight sprite colours: four bits each
(defdevreg vic colour   (#x20 :count 15) :place (aref *vic-regs* (+ #x20 i)) :ones #xF0)
(define-device-access vic :read vic-read :write vic-write)
