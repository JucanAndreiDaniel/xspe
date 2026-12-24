;;;; shifter.lisp - Atari ST Shifter video registers and planar scanline renderer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shifter register map ($FF8200-$FF8263):
;;;;   $FF8201  video base high  (bits 23..16)
;;;;   $FF8203  video base mid   (bits 15..8)
;;;;   $FF8205  video counter high (read-only on ST)
;;;;   $FF8207  video counter mid
;;;;   $FF8209  video counter low
;;;;   $FF820A  sync mode (bit 1: 1 = 50 Hz PAL, 0 = 60 Hz NTSC)
;;;;   $FF8240-$FF825F  16 x 9-bit colour palette (0RRR 0GGG 0BBB)
;;;;   $FF8260  shift mode (0 = 320x200x16, 1 = 640x200x4, 2 = 640x400 mono)

(in-package :sys.st)

(declaim (type u32 *vid-base*)
         (type u8 *vid-mode* *vid-sync*)
         (type (simple-array u16 (16)) *vid-palette*))

(defparameter *vid-base* #x000F8000)
(defparameter *vid-mode* 0)
(defparameter *vid-sync* #x02)
(defparameter *vid-palette* (make-array 16 :element-type 'u16 :initial-element 0))

(defun st-expand3 (c)
  "expand a 3-bit ST colour component (0..7) to 8 bits (0..255)"
  (declare (type u8 c))
  (let ((v (logand c 7)))
    (declare (type u8 v))
    (logior (ash v 5) (ash v 2) (ash v -1))))

(defun shifter-rgb (entry)
  "convert a 9-bit ST Shifter palette word (0RRR0GGG0BBB) to #x00RRGGBB"
  (declare (type u16 entry))
  (let ((r (st-expand3 (logand (ash entry -8) 7)))
        (g (st-expand3 (logand (ash entry -4) 7)))
        (b (st-expand3 (logand entry 7))))
    (declare (type u8 r g b))
    (logior (ash r 16) (ash g 8) b)))

(defun shifter-power-on ()
  "reset ST Shifter to power-on state"
  (setq *vid-base* (if (>= *ram-size* #x00080000) (- *ram-size* #x8000) #x00018000)
        *vid-mode* 0
        *vid-sync* #x02)
  (dotimes (i 16) (setf (aref *vid-palette* i) 0))
  ;; Default white on index 0, black on index 15 (matches ST mono/TOS defaults)
  (setf (aref *vid-palette* 0) #x0777)
  (dotimes (i (* +screen-w+ +screen-h+))
    (mem-write 32 (+ +screen+ (* 4 i)) 0 :le))
  nil)

(defun shifter-counter ()
  "approximate 24-bit Shifter video address counter for the current scanline"
  (if (and (>= *scanline* +first-active-line+)
           (< *scanline* (+ +first-active-line+ +active-lines+)))
      (let* ((y (- *scanline* +first-active-line+))
             (stride (if (= *vid-mode* 2) 160 160)))
        (declare (type u32 y stride))
        (logand (+ *vid-base* (* y stride)) #xFFFFFF))
      *vid-base*))

;; the sixteen palette words at 40h..5Fh, three bits a colour
(defdevice st-pal :size #x20 :width 16 :order :be :lanes t)
(defdevreg st-pal colour (0 :count 16) :place (aref *vid-palette* i) :keep #x0777)
(define-device-access st-pal :parts (st-pal-read-part st-pal-write-part))

;; the byte registers; the video base keeps no low byte, and the counter is where the beam's DMA is
(defdevice st-shf :size #x100 :width 8)
(defdevreg st-shf base-high #x01 :keep 0 :read (logand (ash *vid-base* -16) #xFF)
  :write ((setq *vid-base* (logior (logand *vid-base* #x00FF00) (ash (logand v #x3F) 16)))))
(defdevreg st-shf base-mid  #x03 :keep 0 :read (logand (ash *vid-base* -8) #xFF)
  :write ((setq *vid-base* (logior (logand *vid-base* #xFF0000) (ash v 8)))))
(defdevreg st-shf count-high #x05 :access :ro :read (logand (ash (shifter-counter) -16) #xFF))
(defdevreg st-shf count-mid  #x07 :access :ro :read (logand (ash (shifter-counter) -8) #xFF))
(defdevreg st-shf count-low  #x09 :access :ro :read (logand (shifter-counter) #xFF))
(defdevreg st-shf sync       #x0A :place *vid-sync* :keep #x03)
(defdevreg st-shf resolution #x60 :place *vid-mode* :keep #x03)
(define-device-access st-shf)

;; SHIFTER-READ8 to SHIFTER-WRITE16, by the offset from $FF8200: the palette is words and takes a byte's lanes, the
;; rest is bytes and a word is two of them.
(defbusmap shifter (:bits 8 :sizes (8 16) :order :be :aligned t :open 0)
  (palette   #x40 #x20  :read (st-pal-read-part off bytes) :write (st-pal-write-part off bytes v))
  (registers #x00 #x100 :width 8 :read (st-shf-read off) :write (st-shf-write off v)))

(defun shifter-ram16 (addr)
  "read a big-endian 16-bit word from ST RAM for Shifter DMA (0 if out of RAM)"
  (declare (type u32 addr))
  (let ((a (logand addr #x3FFFFE)))
    (declare (type u32 a))
    (if (< (+ a 1) *ram-size*)
        (logior (ash (mem-read 8 (+ +ram+ a)) 8)
                (mem-read 8 (+ +ram+ a 1)))
        0)))

(defun shifter-put-pixel (x y rgb)
  (declare (type u32 x y rgb))
  (mem-write 32 (+ +screen+ (* 4 (+ x (* +screen-w+ y)))) rgb :le)
  nil)

(defun shifter-render-mono-row (row src-addr inv)
  "render one 640-pixel monochrome row at Y=ROW from SRC-ADDR (80 bytes)"
  (declare (type u32 row src-addr) (type u8 inv))
  (let ((fg (if (= inv 0) #x000000 #xFFFFFF))
        (bg (if (= inv 0) #xFFFFFF #x000000)))
    (declare (type u32 fg bg))
    (dotimes (grp 40)
      (let ((w (shifter-ram16 (+ src-addr (* grp 2))))
            (x0 (* grp 16)))
        (declare (type u16 w) (type u32 x0))
        (dotimes (k 16)
          (let ((bit (logand (ash w (- k 15)) 1)))
            (declare (type u8 bit))
            (shifter-put-pixel (+ x0 k) row (if (= bit 1) fg bg)))))))
  nil)

(defun shifter-render-line (line)
  "render active scanline LINE (63..262) into the 640x400 output buffer"
  (declare (type u16 line))
  (when (and (>= line +first-active-line+)
             (< line (+ +first-active-line+ +active-lines+)))
    (let* ((y (- line +first-active-line+))
           (row0 (* y 2))
           (row1 (+ row0 1)))
      (declare (type u32 y row0 row1))
      (cond
        ;; Mode 0: 320x200, 4 interleaved bitplanes (16 colours), doubled 2x2 to 640x400
        ((= *vid-mode* 0)
         (let ((base (+ *vid-base* (* y 160))))
           (declare (type u32 base))
           (dotimes (grp 20)
             (let* ((off (+ base (* grp 8)))
                    (p0 (shifter-ram16 off))
                    (p1 (shifter-ram16 (+ off 2)))
                    (p2 (shifter-ram16 (+ off 4)))
                    (p3 (shifter-ram16 (+ off 6)))
                    (x0 (* grp 32)))
               (declare (type u32 off x0) (type u16 p0 p1 p2 p3))
               (dotimes (k 16)
                 (let* ((sh (- k 15))
                        (idx (logior (logand (ash p0 sh) 1)
                                     (ash (logand (ash p1 sh) 1) 1)
                                     (ash (logand (ash p2 sh) 1) 2)
                                     (ash (logand (ash p3 sh) 1) 3)))
                        (rgb (shifter-rgb (aref *vid-palette* idx)))
                        (px (+ x0 (* k 2))))
                   (declare (type s32 sh) (type u8 idx) (type u32 rgb px))
                   (shifter-put-pixel px row0 rgb)
                   (shifter-put-pixel (+ px 1) row0 rgb)
                   (shifter-put-pixel px row1 rgb)
                   (shifter-put-pixel (+ px 1) row1 rgb)))))))
        ;; Mode 1: 640x200, 2 interleaved bitplanes (4 colours), doubled 1x2 to 640x400
        ((= *vid-mode* 1)
         (let ((base (+ *vid-base* (* y 160))))
           (declare (type u32 base))
           (dotimes (grp 40)
             (let* ((off (+ base (* grp 4)))
                    (p0 (shifter-ram16 off))
                    (p1 (shifter-ram16 (+ off 2)))
                    (x0 (* grp 16)))
               (declare (type u32 off x0) (type u16 p0 p1))
               (dotimes (k 16)
                 (let* ((sh (- k 15))
                        (idx (logior (logand (ash p0 sh) 1)
                                     (ash (logand (ash p1 sh) 1) 1)))
                        (rgb (shifter-rgb (aref *vid-palette* idx)))
                        (px (+ x0 k)))
                   (declare (type s32 sh) (type u8 idx) (type u32 rgb px))
                   (shifter-put-pixel px row0 rgb)
                   (shifter-put-pixel px row1 rgb)))))))
        ;; Mode 2: 640x400, 1 bitplane monochrome (2 rows per active scanline)
        (t
         (let ((inv (logand (aref *vid-palette* 0) 1)))
           (declare (type u8 inv))
           (shifter-render-mono-row row0 (+ *vid-base* (* row0 80)) inv)
           (shifter-render-mono-row row1 (+ *vid-base* (* row1 80)) inv))))))
  nil)
