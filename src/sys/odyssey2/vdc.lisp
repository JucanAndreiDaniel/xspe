;;;; vdc.lisp - Intel 8244/8245 VDC: 160x200 grid, 12 characters, 4 quads & 4 sprites.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :sys.odyssey2)

(declaim (type (simple-array u8 (256)) *vdc-regs*)
         (type (simple-array u32 (32000)) *fb*)
         (type (simple-array u32 (16)) *o2-pal*)
         (type (simple-array u8 (128)) *o2-font*))

(defparameter *vdc-regs* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *fb* (make-array 32000 :element-type 'u32 :initial-element 0)) ; 160 * 200

;; Standard 16-colour Odyssey 2 / Intel 8244 RGB palette (8 dim + 8 bright)
(defparameter *o2-pal*
  (make-array 16 :element-type 'u32
              :initial-contents
              '(#x000000 #x0000AA #x00AA00 #x00AAAA #xAA0000 #xAA00AA #xAA5500 #xAAAAAA
                #x555555 #x5555FF #x55FF55 #x55FFFF #xFF5555 #xFF55FF #xFFFF55 #xFFFFFF)))

;; Compact 16-glyph 8x8 internal character ROM subset (0..9, A..F) for VDC foreground chars
(defparameter *o2-font*
  (make-array 128 :element-type 'u8
              :initial-contents
              '(#x3C #x66 #x6E #x76 #x66 #x66 #x3C #x00  ; 0
                #x18 #x38 #x18 #x18 #x18 #x18 #x7E #x00  ; 1
                #x3C #x66 #x06 #x1C #x30 #x60 #x7E #x00  ; 2
                #x3C #x66 #x06 #x1C #x06 #x66 #x3C #x00  ; 3
                #x0C #x1C #x3C #x6C #x7E #x0C #x0C #x00  ; 4
                #x7E #x60 #x7C #x06 #x06 #x66 #x3C #x00  ; 5
                #x3C #x60 #x7C #x66 #x66 #x66 #x3C #x00  ; 6
                #x7E #x06 #x0C #x18 #x30 #x30 #x30 #x00  ; 7
                #x3C #x66 #x66 #x3C #x66 #x66 #x3C #x00  ; 8
                #x3C #x66 #x66 #x3E #x06 #x0C #x38 #x00  ; 9
                #x18 #x3C #x66 #x7E #x66 #x66 #x66 #x00  ; A
                #x7C #x66 #x66 #x7C #x66 #x66 #x7C #x00  ; B
                #x3C #x66 #x60 #x60 #x60 #x66 #x3C #x00  ; C
                #x78 #x6C #x66 #x66 #x66 #x6C #x78 #x00  ; D
                #x7E #x60 #x60 #x78 #x60 #x60 #x7E #x00  ; E
                #x7E #x60 #x60 #x78 #x60 #x60 #x60 #x00))) ; F

(defun o2-vdc-reset ()
  (dotimes (i 256) (setf (aref *vdc-regs* i) 0))
  (dotimes (i 32000) (setf (aref *fb* i) 0))
  (setq *vdc-status* 0)
  nil)

;; 256 bytes of storage; what is read or done elsewhere is a register
(defdevice o2-vdc :size #x100 :width 8 :rest (aref *vdc-regs* off) :rest-write ((setf (aref *vdc-regs* off) v)))
(defdevreg o2-vdc status #xA1 :place (aref *vdc-regs* #xA1) :read *vdc-status*)
(defdevreg o2-vdc beam-y #xA4 :place (aref *vdc-regs* #xA4) :read (logand *scanline* #xFF))
(defdevreg o2-vdc beam-x #xA5 :place (aref *vdc-regs* #xA5) :read (logand (* *line-cycles* 7) #xFF))
(defdevreg o2-vdc sound  (#xA7 :count 4) :place (aref *vdc-regs* (+ #xA7 i))
  :write ((o2-sound-load (aref *vdc-regs* #xA7) (aref *vdc-regs* #xA8) (aref *vdc-regs* #xA9) (aref *vdc-regs* #xAA))))
(define-device-access o2-vdc :read o2-vdc-read :write o2-vdc-write)

(defun o2-put-px (x y rgb)
  (declare (type u32 x y rgb))
  (when (and (< x +screen-w+) (< y +screen-h+))
    (setf (aref *fb* (+ (* y +screen-w+) x)) rgb))
  nil)

(defun o2-draw-glyph (gx gy ch rgb)
  (declare (type u32 gx gy rgb) (type u8 ch))
  (let ((base (* (logand ch #x0F) 8)))
    (declare (type u32 base))
    (dotimes (row 8)
      (let ((bits (aref *o2-font* (+ base row))))
        (declare (type u8 bits))
        (dotimes (col 8)
          (when (logbitp (- 7 col) bits)
            (o2-put-px (+ gx col) (+ gy row) rgb))))))
  nil)

(defun o2-vdc-render ()
  "render Intel 8244/8245 160x200 frame: background, programmable grid, 12 chars & 4 sprites"
  (let* ((ctrl (aref *vdc-regs* #xA0))
         (colr (aref *vdc-regs* #xA3))
         (bg-rgb (aref *o2-pal* (logand colr 7)))
         (grid-rgb (aref *o2-pal* (logior (logand (ash colr -3) 7) (if (logbitp 6 colr) 8 0)))))
    (declare (type u8 ctrl colr) (type u32 bg-rgb grid-rgb))
    ;; 1. Clear framebuffer to background colour
    (dotimes (i 32000) (setf (aref *fb* i) bg-rgb))
    ;; 2. Programmable grid (if A0h bit 3 set)
    (when (logbitp 3 ctrl)
      (let ((fill-w (if (logbitp 7 ctrl) 16 2)))
        (declare (type u32 fill-w))
        ;; 9x9 horizontal grid bars (C0h..C8h, bit r = row r)
        (dotimes (col 9)
          (let ((hbits (aref *vdc-regs* (+ #xC0 col))))
            (declare (type u8 hbits))
            (dotimes (row 8)
              (when (logbitp row hbits)
                (let ((x0 (+ 8 (* col 16)))
                      (y0 (+ 12 (* row 22))))
                  (dotimes (dy 2)
                    (dotimes (dx 16)
                      (o2-put-px (+ x0 dx) (+ y0 dy) grid-rgb))))))))
        ;; 10x8 vertical grid bars (E0h..E9h, bit r = row r)
        (dotimes (col 10)
          (let ((vbits (aref *vdc-regs* (+ #xE0 col))))
            (declare (type u8 vbits))
            (dotimes (row 8)
              (when (logbitp row vbits)
                (let ((x0 (+ 8 (* col 16)))
                      (y0 (+ 12 (* row 22))))
                  (dotimes (dy 22)
                    (dotimes (dx fill-w)
                      (o2-put-px (+ x0 dx) (+ y0 dy) grid-rgb))))))))))
    ;; 3. Foreground characters & sprites (if A0h bit 5 set)
    (when (logbitp 5 ctrl)
      ;; 12 single foreground characters (10h..3Fh)
      (dotimes (i 12)
        (let* ((base (+ #x10 (* i 4)))
               (cy (aref *vdc-regs* base))
               (cx (aref *vdc-regs* (+ base 1)))
               (ch (aref *vdc-regs* (+ base 2)))
               (at (aref *vdc-regs* (+ base 3))))
          (declare (type u8 base cy cx ch at))
          (when (and (< cy 196) (< cx 156) (or (/= ch 0) (/= at 0)))
            (let ((rgb (aref *o2-pal* (logior (logand (ash at -1) 7) 8))))
              (declare (type u32 rgb))
              (o2-draw-glyph cx cy (ash ch -3) rgb)))))
      ;; 4 hardware sprites (00h..0Fh, bitmaps at 80h..9Fh)
      (dotimes (s 4)
        (let* ((base (* s 4))
               (sy (aref *vdc-regs* base))
               (sx (aref *vdc-regs* (+ base 1)))
               (attr (aref *vdc-regs* (+ base 2)))
               (scale (if (logbitp 2 attr) 2 1))
               (rgb (aref *o2-pal* (logior (logand (ash attr -3) 7) 8)))
               (pat-base (+ #x80 (* s 8))))
          (declare (type u8 base sy sx attr scale pat-base) (type u32 rgb))
          (when (and (< sy 196) (< sx 156) (/= attr 0))
            (dotimes (row 8)
              (let ((bits (aref *vdc-regs* (+ pat-base row))))
                (declare (type u8 bits))
                (dotimes (col 8)
                  (when (logbitp col bits)
                    (dotimes (dy scale)
                      (dotimes (dx scale)
                        (o2-put-px (+ sx (* col scale) dx) (+ sy (* row scale) dy) rgb))))))))))))
  nil)

(defun o2-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x +screen-w+) (< y +screen-h+))
      (aref *fb* (+ (* y +screen-w+) x))
      0))
