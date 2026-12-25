;;;; antic.lisp - Atari 800 ANTIC Display List DMA and GTIA 128-colour 320x192 renderer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.atari800)

;; GTIA registers (D000h..D01Fh)
(declaim (type (simple-array u8 (4)) *gtia-colpm* *gtia-colpf*)
         (type u8 *gtia-colbk* *gtia-prior* *gtia-gractl* *gtia-consol*)
         ;; ANTIC registers (D400h..D40Fh)
         (type u8 *antic-dmactl* *antic-chactl* *antic-hscrol* *antic-vscrol*
                  *antic-pmbase* *antic-chbase* *antic-nmien* *antic-nmist*)
         (type u16 *antic-dlist*))

(defparameter *gtia-colpm* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *gtia-colpf* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *gtia-colbk* 0)
(defparameter *gtia-prior* 0)
(defparameter *gtia-gractl* 0)
(defparameter *gtia-consol* #x07)

(defparameter *antic-dmactl* #x22)
(defparameter *antic-chactl* 0)
(defparameter *antic-dlist* 0)
(defparameter *antic-hscrol* 0)
(defparameter *antic-vscrol* 0)
(defparameter *antic-pmbase* 0)
(defparameter *antic-chbase* #xE0)
(defparameter *antic-nmien* 0)
(defparameter *antic-nmist* 0)

;; 16 Atari NTSC base hues (R, G, B weights scaled by luminance 0..7)
(declaim (type (simple-array u8 (16)) *hue-r* *hue-g* *hue-b*))
(defparameter *hue-r* (make-array 16 :element-type 'u8 :initial-contents
  '(128 160 192 224 240 208 144  80  48  32  32  48  80 128 160 192)))
(defparameter *hue-g* (make-array 16 :element-type 'u8 :initial-contents
  '(128 144 128  96  64  48  48  64  96 144 176 192 192 176 160 144)))
(defparameter *hue-b* (make-array 16 :element-type 'u8 :initial-contents
  '(128  48  32  32  64 128 192 240 240 208 144  80  48  32  32  48)))

(defun gtia-color-rgb (col)
  "convert Atari GTIA 8-bit color (HHHH LLL0) to 24-bit RGB"
  (declare (type u8 col))
  (let* ((hue (ash col -4))
         (lum (logand (ash col -1) 7))
         (scale (+ (* (the u32 lum) 32) 24)))
    (declare (type u8 hue lum) (type u32 scale))
    (if (and (= hue 0) (= lum 0))
        0
        (let* ((r (min 255 (ash (* (aref *hue-r* hue) scale) -7)))
               (g (min 255 (ash (* (aref *hue-g* hue) scale) -7)))
               (b (min 255 (ash (* (aref *hue-b* hue) scale) -7))))
          (declare (type u32 r g b))
          (logior (ash r 16) (ash g 8) b)))))

;; per-scanline registers passed to ISA.ANTIC:PICTURE: mode, msc, row, chbase, colbk, colpf0..2
(declaim (type (simple-array u16 (8)) *antic-line-regs*))
(defparameter *antic-line-regs* (make-array 8 :element-type 'u16 :initial-element 0))
(define-run-variables *antic-line-regs*)

;; the picture is ISA.ANTIC:PICTURE (src/isa/antic); each line carries its Display List mode and scan state
(define-layer-rows antic isa.antic:picture
  (ram i (mem-read 8 (+ +ram+ i)))
  (r i (aref *antic-line-regs* i))
  (colours i (gtia-color-rgb (logand (ash i 1) #xFF)) :still 0))

(defun antic-emit-line (y mode msc row)
  "record one scanline Y of ANTIC Display List output"
  (declare (type u32 y) (type u16 mode msc row))
  (when (< y +screen-h+)
    (setf (aref *antic-line-regs* 0) mode
          (aref *antic-line-regs* 1) msc
          (aref *antic-line-regs* 2) row
          (aref *antic-line-regs* 3) (ash (logand *antic-chbase* #xFC) 8)
          (aref *antic-line-regs* 4) (ash *gtia-colbk* -1)
          (aref *antic-line-regs* 5) (ash (aref *gtia-colpf* 0) -1)
          (aref *antic-line-regs* 6) (ash (aref *gtia-colpf* 1) -1)
          (aref *antic-line-regs* 7) (ash (aref *gtia-colpf* 2) -1))
    (antic-line y))
  nil)

(defun antic-reset ()
  (dotimes (i 4)
    (setf (aref *gtia-colpm* i) 0
          (aref *gtia-colpf* i) 0))
  (setq *gtia-colbk* 0 *gtia-prior* 0 *gtia-gractl* 0 *gtia-consol* #x07
        *antic-dmactl* #x22 *antic-chactl* 0 *antic-dlist* 0
        *antic-hscrol* 0 *antic-vscrol* 0 *antic-pmbase* 0
        *antic-chbase* #xE0 *antic-nmien* 0 *antic-nmist* 0)
  (dotimes (y +screen-h+) (antic-emit-line y 0 0 0))
  nil)

(defun antic-ram-byte (addr)
  (declare (type u16 addr))
  (mem-read 8 (+ +ram+ addr)))

(defun antic-render-frame ()
  "execute ANTIC Display List from *antic-dlist* to record the 320x192 picture"
  (when (= (logand *antic-dmactl* #x20) 0)
    (dotimes (y +screen-h+) (antic-emit-line y 0 0 0))
    (return-from antic-render-frame nil))
  (let ((dl *antic-dlist*)
        (msc 0)
        (y 0)
        (steps 0))
    (declare (type u16 dl msc) (type u32 y steps))
    (loop while (and (< y +screen-h+) (< steps 256)) do
      (setq steps (+ steps 1))
      (let* ((ir (antic-ram-byte dl))
             (mode (logand ir #x0F)))
        (declare (type u8 ir mode))
        (setq dl (wrap 16 (+ dl 1)))
        (cond
          ((= mode 0) ; Blank 1..8 lines
           (let ((cnt (+ (logand (ash ir -4) 7) 1)))
             (declare (type u32 cnt))
             (dotimes (k cnt)
               (when (< y +screen-h+)
                 (antic-emit-line y 0 0 0)
                 (setq y (+ y 1))))))
          ((= mode 1) ; JMP (01h) or JVB (41h)
           (let ((lo (antic-ram-byte dl))
                 (hi (antic-ram-byte (wrap 16 (+ dl 1)))))
             (declare (type u8 lo hi))
             (setq dl (logior lo (ash hi 8)))
             (when (logbitp 6 ir) (return)))) ; JVB ends frame
          (t
           ;; LMS (bit 6): load 16-bit memory scan counter
           (when (logbitp 6 ir)
             (let ((lo (antic-ram-byte dl))
                   (hi (antic-ram-byte (wrap 16 (+ dl 1)))))
               (declare (type u8 lo hi))
               (setq msc (logior lo (ash hi 8))
                     dl (wrap 16 (+ dl 2)))))
           (case mode
             (2 (dotimes (row 8)
                  (when (< (+ y row) +screen-h+)
                    (antic-emit-line (+ y row) 1 msc row)))
                (setq msc (wrap 16 (+ msc 40)) y (+ y 8)))
             (#xD (antic-emit-line y 2 msc 0)
                  (when (< (+ y 1) +screen-h+) (antic-emit-line (+ y 1) 2 msc 0))
                  (setq msc (wrap 16 (+ msc 40)) y (+ y 2)))
             (#xE (antic-emit-line y 2 msc 0)
                  (setq msc (wrap 16 (+ msc 40)) y (+ y 1)))
             (#xF (antic-emit-line y 3 msc 0)
                  (setq msc (wrap 16 (+ msc 40)) y (+ y 1)))
             (t (antic-emit-line y 0 0 0)
                (setq y (+ y 1))))))))
    ;; the list has ended: the lines that are left have the background's colour
    (loop while (< y +screen-h+) do
      (antic-emit-line y 0 0 0)
      (setq y (+ y 1))))
  nil)

(defun a8-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (antic-pixel x y)
      0))
