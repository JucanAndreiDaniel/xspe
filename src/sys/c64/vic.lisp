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
         (type (simple-array u8 (64)) *vic-regs*)
         (type u16 *vic-raster-cmp*)
         (type u8 *vic-irr* *vic-imr*))

(defparameter *vic-pal*
  (make-array 16 :element-type 'u32 :initial-contents
    '(#x000000 #xFFFFFF #x813338 #x75CEC8
      #x8E3C97 #x56AC4D #x2E2C9B #xEDF171
      #x8E5029 #x553800 #xC46C71 #x4A4A4A
      #x7B7B7B #xA9FF9F #x706DEB #xB2B2B2)))

(defparameter *vic-regs* (make-array 64 :element-type 'u8 :initial-element 0))
(defparameter *vic-raster-cmp* 0)
(defparameter *vic-irr* 0)              ; bits 0..3: raster, spr-bg, spr-spr, lightpen
(defparameter *vic-imr* 0)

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
  (dotimes (i (* +screen-w+ +screen-h+))
    (mem-write 32 (+ +screen+ (* 4 i)) 0 :le))
  nil)

(defun vic-mem-read8 (addr)
  "read byte as seen by VIC-II within the current 16 KiB bank (Character ROM at $1000/$9000)"
  (declare (type u16 addr))
  (let ((full (logand (+ (cia-vic-bank) (logand addr #x3FFF)) #xFFFF)))
    (declare (type u16 full))
    (if (or (= (logand full #xF000) #x1000) (= (logand full #xF000) #x9000))
        (mem-read 8 (+ +chargen+ (logand full #x0FFF)))
        (mem-read 8 (+ +ram+ full)))))

(defun vic-put-pixel (x y col)
  (declare (type u32 x y) (type u8 col))
  (mem-write 32 (+ +screen+ (* 4 (+ x (* +screen-w+ y)))) (aref *vic-pal* (logand col 15)) :le)
  nil)

(defun vic-draw-sprites (line vis-y)
  "render enabled hardware sprites overlapping raster LINE onto screen row VIS-Y"
  (declare (type u16 line) (type u32 vis-y))
  (let* ((en (aref *vic-regs* #x15))
         (x-msb (aref *vic-regs* #x10))
         (y-exp (aref *vic-regs* #x17))
         (x-exp (aref *vic-regs* #x1D))
         (mcm (aref *vic-regs* #x1C))
         (scr-off (* (ash (aref *vic-regs* #x18) -4) #x400))
         (mc0 (logand (aref *vic-regs* #x25) 15))
         (mc1 (logand (aref *vic-regs* #x26) 15)))
    (declare (type u8 en x-msb y-exp x-exp mcm mc0 mc1) (type u16 scr-off))
    (when (/= en 0)
      ;; Draw back-to-front (sprite 7 down to sprite 0 so sprite 0 has highest priority)
      (loop for i of-type s32 from 7 downto 0 do
        (when (logbitp i en)
          (let* ((sy (aref *vic-regs* (+ (* i 2) 1)))
                 (ye (if (logbitp i y-exp) 1 0))
                 (h (if (= ye 1) 42 21)))
            (declare (type u8 sy ye h))
            (when (and (>= line sy) (< line (+ sy h)))
              (let* ((sx (logior (aref *vic-regs* (* i 2)) (if (logbitp i x-msb) 256 0)))
                     (xe (if (logbitp i x-exp) 1 0))
                     (mc (if (logbitp i mcm) 1 0))
                     (row (if (= ye 1) (ash (- line sy) -1) (- line sy)))
                     (ptr (vic-mem-read8 (+ scr-off #x03F8 i)))
                     (base (+ (* ptr 64) (* row 3)))
                     (bits (logior (ash (vic-mem-read8 base) 16)
                                   (ash (vic-mem-read8 (+ base 1)) 8)
                                   (vic-mem-read8 (+ base 2))))
                     (scol (logand (aref *vic-regs* (+ #x27 i)) 15))
                     (w (if (= xe 1) 48 24)))
                (declare (type u16 sx base) (type u8 xe mc row ptr scol w) (type u32 bits))
                (dotimes (dx w)
                  ;; Sprite X=24 aligns with left edge of 320px active display (x = +border-x+ = 32)
                  (let ((px (+ (- sx 24) +border-x+ dx)))
                    (declare (type s32 px))
                    (when (and (>= px +border-x+) (< px (+ +border-x+ 320)))
                      (let ((src-x (if (= xe 1) (ash dx -1) dx)))
                        (declare (type u8 src-x))
                        (if (= mc 1)
                            (let ((pair (logand (ash bits (- (* 2 (- 11 (ash src-x -1))))) 3)))
                              (declare (type u8 pair))
                              (case pair
                                (1 (vic-put-pixel px vis-y mc0))
                                (2 (vic-put-pixel px vis-y scol))
                                (3 (vic-put-pixel px vis-y mc1))))
                            (when (logbitp (- 23 src-x) bits)
                              (vic-put-pixel px vis-y scol))))))))))))))
  nil)

(defun vic-render-line (line)
  "render raster LINE into +SCREEN+ if within visible range (15..286)"
  (declare (type u16 line))
  (when (and (>= line +first-vis-line+) (< line (+ +first-vis-line+ +screen-h+)))
    (let* ((vis-y (- line +first-vis-line+))
           (border-col (logand (aref *vic-regs* #x20) 15))
           (ctrl1 (aref *vic-regs* #x11))
           (ctrl2 (aref *vic-regs* #x16))
           (den (ldb (byte 1 4) ctrl1))
           (bmm (ldb (byte 1 5) ctrl1))
           (mcm (ldb (byte 1 4) ctrl2)))
      (declare (type u32 vis-y) (type u8 border-col ctrl1 ctrl2 den bmm mcm))
      ;; Fill entire scanline with border colour
      (dotimes (x +screen-w+)
        (vic-put-pixel x vis-y border-col))
      ;; Active 320x200 window (raster lines 51..250 -> vis-y 36..235)
      (when (and (= den 1) (>= line 51) (< line 251))
        (let* ((ay (- line 51))
               (crow (ash ay -3))
               (cy (logand ay 7))
               (memptr (aref *vic-regs* #x18))
               (scr-off (* (ash memptr -4) #x400))
               (chr-off (* (logand (ash memptr -1) 7) #x800))
               (bmp-off (* (logand (ash memptr -3) 1) #x2000))
               (bg0 (logand (aref *vic-regs* #x21) 15))
               (bg1 (logand (aref *vic-regs* #x22) 15))
               (bg2 (logand (aref *vic-regs* #x23) 15)))
          (declare (type u32 ay crow cy) (type u8 memptr bg0 bg1 bg2) (type u16 scr-off chr-off bmp-off))
          (dotimes (col 40)
            (let* ((cell (+ (* crow 40) col))
                   (scr (vic-mem-read8 (+ scr-off cell)))
                   (cram (logand (mem-read 8 (+ +cram+ cell)) 15))
                   (x0 (+ +border-x+ (* col 8))))
              (declare (type u16 cell) (type u8 scr cram) (type u32 x0))
              (cond
                ;; Standard Bitmap Mode (BMM=1, MCM=0)
                ((and (= bmm 1) (= mcm 0))
                 (let ((bits (vic-mem-read8 (+ bmp-off (* cell 8) cy)))
                       (fg (ash scr -4))
                       (bg (logand scr 15)))
                   (declare (type u8 bits fg bg))
                   (dotimes (px 8)
                     (vic-put-pixel (+ x0 px) vis-y (if (logbitp (- 7 px) bits) fg bg)))))
                ;; Multicolour Bitmap Mode (BMM=1, MCM=1)
                ((and (= bmm 1) (= mcm 1))
                 (let ((bits (vic-mem-read8 (+ bmp-off (* cell 8) cy))))
                   (declare (type u8 bits))
                   (dotimes (pair-i 4)
                     (let* ((p (logand (ash bits (- (* 2 (- 3 pair-i)))) 3))
                            (c (case p (0 bg0) (1 (ash scr -4)) (2 (logand scr 15)) (t cram))))
                       (declare (type u8 p c))
                       (vic-put-pixel (+ x0 (* pair-i 2)) vis-y c)
                       (vic-put-pixel (+ x0 (* pair-i 2) 1) vis-y c)))))
                ;; Multicolour Text Mode (BMM=0, MCM=1, Color RAM bit 3 set)
                ((and (= mcm 1) (logbitp 3 cram))
                 (let ((bits (vic-mem-read8 (+ chr-off (* scr 8) cy)))
                       (fg (logand cram 7)))
                   (declare (type u8 bits fg))
                   (dotimes (pair-i 4)
                     (let* ((p (logand (ash bits (- (* 2 (- 3 pair-i)))) 3))
                            (c (case p (0 bg0) (1 bg1) (2 bg2) (t fg))))
                       (declare (type u8 p c))
                       (vic-put-pixel (+ x0 (* pair-i 2)) vis-y c)
                       (vic-put-pixel (+ x0 (* pair-i 2) 1) vis-y c)))))
                ;; Standard Text Mode (BMM=0)
                (t
                 (let ((bits (vic-mem-read8 (+ chr-off (* scr 8) cy))))
                   (declare (type u8 bits))
                   (dotimes (px 8)
                     (vic-put-pixel (+ x0 px) vis-y (if (logbitp (- 7 px) bits) cram bg0))))))))
          (vic-draw-sprites line vis-y)))))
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
