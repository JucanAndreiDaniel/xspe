;;;; ppu.lisp - CPS-A/B custom 384x224 PPU: 12-bit+brightness palette, Scroll1/2/3 & OBJ sprites.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; CPS-A registers (800100h-80013Fh, 32 words):
;;;;   00h OBJ base, 02h Scroll1 base, 04h Scroll2 base, 06h Scroll3 base,
;;;;   08h RowScroll base, 0Ah Palette base (all shifted left by 8 into 192 KiB GFX RAM),
;;;;   0Ch/0Eh Scroll1 X/Y, 10h/12h Scroll2 X/Y, 14h/16h Scroll3 X/Y, 22h Video Control.
;;;; CPS-B registers (800140h-80017Fh, 32 words):
;;;;   26h Layer Control (bit 1=OBJ, bit 2=Scroll1, bit 3=Scroll2, bit 4=Scroll3),
;;;;   28h Palette Control, 2Ah/2Ch 16x16 unsigned multiplier inputs, 2Eh/30h product.
;;;;
;;;; GFX ROM tiles use 4-bpp packed nibbles (high nibble = left pixel, low nibble = right pixel;
;;;; colour index 15 = transparent): 32 bytes/8x8, 128 bytes/16x16, 512 bytes/32x32.

(in-package :sys.cps1)

(declaim (type (simple-array u16 (32)) *cps-a* *cps-b*))

(defparameter *cps-a* (make-array 32 :element-type 'u16 :initial-element 0))
(defparameter *cps-b* (make-array 32 :element-type 'u16 :initial-element 0))

(defun cps-ppu-power-on ()
  (dotimes (i 32)
    (setf (aref *cps-a* i) 0 (aref *cps-b* i) 0))
  ;; Default layer control (reg 13h = offset 26h): enable OBJ + Scroll1 + Scroll2 + Scroll3
  (setf (aref *cps-b* #x13) #x001E)
  (dotimes (i #x30000) (mem-write 8 (+ +gfxram+ i) 0))
  (setq *gfx-gen* (wrap 32 (+ *gfx-gen* 1)))
  nil)

(defun gfxram-read16 (off)
  "big-endian 16-bit read from 192 KiB CPS GFX RAM at byte offset OFF"
  (declare (type u32 off))
  (let ((a (if (< off #x30000) off (mod off #x30000))))
    (declare (type u32 a))
    (logior (ash (mem-read 8 (+ +gfxram+ a)) 8)
            (mem-read 8 (+ +gfxram+ (logand (+ a 1) #x3FFFF))))))

(defun cps-base-off (reg-idx)
  "decode CPS-A base register REG-IDX to byte offset inside 192 KiB GFX RAM"
  (declare (type u8 reg-idx))
  (let ((raw (ash (logand (aref *cps-a* reg-idx) #x03FF) 8)))
    (declare (type u32 raw))
    (if (< raw #x30000) raw (mod raw #x30000))))

(defun cps-pal-rgb (pal-base pal-idx col-idx)
  "decode 16-bit CPS-1 palette entry (4-bit brightness + 4-bit R/G/B) to #x00RRGGBB"
  (declare (type u32 pal-base) (type u16 pal-idx) (type u8 col-idx))
  (let* ((off (+ pal-base (ash (+ (ash pal-idx 4) col-idx) 1)))
         (w (gfxram-read16 off))
         (br (+ 16 (logand (ash w -12) #x0F)))
         (r (min 255 (ash (* (logand (ash w -8) #x0F) br) -1)))
         (g (min 255 (ash (* (logand (ash w -4) #x0F) br) -1)))
         (b (min 255 (ash (* (logand w #x0F) br) -1))))
    (declare (type u32 off r g b) (type u16 w) (type u8 br))
    (logior (ash r 16) (ash g 8) b)))

;; the picture is ISA.CPS1PPU:PICTURE (src/isa/cps1ppu)
(define-layer-rows cps-ppu isa.cps1ppu:picture
  (gfxram i (gfxram-read16 (* i 2)))
  (gfxrom i (if (< i *gfx-size*) (mem-read 8 (+ +gfxrom+ i)) 0) :still *gfx-gen*)
  (a i (aref *cps-a* i))
  (b i (aref *cps-b* i))
  (cfg i (if (= i 0) *gfx-size* 0))
  (colours i (cps-pal-rgb (cps-base-off 5) (ash i -4) (logand i 15))))

(defun cps-render-frame ()
  "composite CPS-1 384x224 frame through ISA.CPS1PPU:PICTURE"
  (dotimes (y +screen-h+)
    (cps-ppu-line y))
  nil)

(defun cps-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (cps-ppu-pixel x y)
      0))

(defun cps-line-event ()
  "advance CPS-1 raster line, trigger 68k Level 2 VBlank IRQ at line 224, wrap at 262"
  (setq *vline* (+ *vline* 1))
  (z80-catch-up)
  (cps1-audio-advance +line-clocks+)
  (when (= *vline* +screen-h+)
    (cps-render-frame)
    (setf (m68k-irq *cpu*) 2))
  (when (= *vline* (+ +screen-h+ 4))
    (setf (m68k-irq *cpu*) 0))
  (when (>= *vline* +lines-per-frame+)
    (setq *vline* 0
          *frames* (wrap 64 (+ *frames* 1))
          *frame-done* 1)
    (cps1-frame))
  (sched-in +ev-line+ +line-clocks+)
  nil)
