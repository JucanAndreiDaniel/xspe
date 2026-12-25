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
         (type (simple-array u16 (16)) *vid-palette*)
         (type (simple-array u16 (16384)) *shifter-dma*)
         (type (simple-array u8 (1)) *shifter-pal-marks*))

(defparameter *vid-base* #x000F8000)
(defparameter *vid-mode* 0)
(defparameter *vid-sync* #x02)
(defparameter *vid-palette* (make-array 16 :element-type 'u16 :initial-element 0))
(defvar *shifter-dma* (make-array 16384 :element-type 'u16 :initial-element 0) "latched 16-bit Shifter DMA words, 80 per active scanline")
(defvar *shifter-pal-marks* (make-array 1 :element-type 'u8 :initial-element 0) "1 when the 16-entry Shifter palette was written")
(define-run-variables *shifter-dma* *shifter-pal-marks*)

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
  (dotimes (i 16384) (setf (aref *shifter-dma* i) 0))
  (mark-picture-page *shifter-pal-marks* 32 0)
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
(defdevreg st-pal colour (0 :count 16) :place (aref *vid-palette* i) :keep #x0777
  :write ((mark-picture-page *shifter-pal-marks* 32 0)))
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

;; the picture is ISA.STSHIFTER:PICTURE (src/isa/stshifter/pixel.lisp); each active scanline
;; latches its 80 big-endian 16-bit DMA words into *SHIFTER-DMA* and emits two output rows.
(define-layer-rows shifter-pic isa.stshifter:picture
  (dma i (aref *shifter-dma* i))
  (r i (if (= i 0) *vid-mode* (logand (aref *vid-palette* 0) 1)))
  (colours i (cond ((< i 16) (shifter-rgb (aref *vid-palette* i)))
                   ((= i 16) #x000000)
                   ((= i 17) #xFFFFFF)
                   (t 0))
           :page 32 :marks *shifter-pal-marks* :copies 400))

(defun shifter-render-line (line)
  "latch active scanline LINE (63..262) DMA words and submit its two 640x400 rows to the declarative Shifter picture"
  (declare (type u16 line))
  (when (and (>= line +first-active-line+)
             (< line (+ +first-active-line+ +active-lines+)))
    (let* ((y (- line +first-active-line+))
           (base (+ *vid-base* (* y 160)))
           (dst (* y 80)))
      (declare (type u32 y base dst))
      (dotimes (k 80)
        (setf (aref *shifter-dma* (+ dst k)) (shifter-ram16 (+ base (* k 2)))))
      (shifter-pic-line (* y 2))
      (shifter-pic-line (+ (* y 2) 1))))
  nil)
