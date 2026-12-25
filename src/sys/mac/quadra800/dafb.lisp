;;;; dafb.lisp - Quadra 800 DAFB video controller, 256-entry RAMDAC CLUT and 640x480 renderer.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Mapped at $F9800000-$F98003FF (32-bit big-endian registers):
;;;;   +$0000  DAFB_BASE      (VRAM byte offset of display start)
;;;;   +$0004  DAFB_STRIDE    (bytes per scanline; 0 = auto from depth)
;;;;   +$0008  DAFB_DEPTH     (0 = 1bpp mono, 1 = 8bpp CLUT, 2 = 16bpp RGB555, 3 = 32bpp 00RRGGBB)
;;;;   +$000C  DAFB_CTRL      (bit 0 = display enable, bit 1 = VBlank IRQ enable)
;;;;   +$0010  DAFB_IRQ_STAT  (bit 0 = VBlank IRQ pending; write 1 to clear)
;;;;   +$0200  CLUT_ADDR      (write sets CLUT index 0..255 and resets RGB channel to 0)
;;;;   +$0204  CLUT_DATA      (3 sequential writes set R, G, B then auto-increment CLUT index)

(in-package :sys.mac)

(declaim (type u8 *clut-idx* *clut-chan*)
         (type u32 *dafb-line-mode* *dafb-line-row* *dafb-frame-words*)
         (type (simple-array u32 (256)) *dafb-clut*))

(defparameter *clut-idx* 0)
(defparameter *clut-chan* 0)
(defparameter *dafb-line-mode* 0)
(defparameter *dafb-line-row* 0)
(defparameter *dafb-frame-words* 0)
(defparameter *dafb-clut* (make-array 256 :element-type 'u32 :initial-element 0))
(define-run-variables *dafb-line-mode* *dafb-line-row* *dafb-frame-words*)

;;; The registers (this file's head).
(defdevice dafb :size #x400 :width 32)
(defdevreg dafb base      #x000 :var *dafb-base* :keep #x000FFFFC)
(defdevreg dafb stride    #x004 :var *dafb-stride* :keep #x0000FFFF)
(defdevreg dafb depth     #x008 :var *dafb-depth* :keep #x3 :reset 1) ; 8bpp default
(defdevreg dafb ctrl      #x00C :var *dafb-ctrl* :reset 1             ; display enabled
  :fields ((enable 0) (irq-enable 1)))
(defdevreg dafb irq-stat  #x010 :var *dafb-irq* :fields ((vblank 0 1 :w1c)))
(defdevreg dafb clut-addr #x200 :place *clut-idx* :reset 0 :keep #xFF :write ((setq *clut-chan* 0)))
;; R, G, B one write each, then the index moves on
(defdevreg dafb clut-data #x204 :access :wo :keep 0
  :write ((let* ((idx *clut-idx*)
                 (cur (aref *dafb-clut* idx))
                 (c (logand v #xFF)))
            (declare (type u8 idx c) (type u32 cur))
            (cond
              ((= *clut-chan* 0)
               (setf (aref *dafb-clut* idx) (logior (logand cur #x00FFFF) (ash c 16)))
               (setq *clut-chan* 1))
              ((= *clut-chan* 1)
               (setf (aref *dafb-clut* idx) (logior (logand cur #xFF00FF) (ash c 8)))
               (setq *clut-chan* 2))
              (t
               (setf (aref *dafb-clut* idx) (logior (logand cur #xFFFF00) c))
               (setq *clut-chan* 0
                     *clut-idx* (wrap 8 (+ idx 1))))))))
(define-device-access dafb :read dafb-read32 :write dafb-write32)

(define-picture-rows dafb-rows
  :isa isa.dafbvid:screen :step isa.dafbvid:screen-step :state (isa.dafbvid:make-screen)
  :size (+screen-w+ +screen-h+)
  :x isa.dafbvid::x :y isa.dafbvid::y :colour isa.dafbvid::rgb
  :program (1 k *dafb-line-mode*)
  :values ((isa.dafbvid::row *dafb-line-row*))
  :memories ((isa.dafbvid::clut 256 i (aref *dafb-clut* i))
             (isa.dafbvid::vram 262144 i (mem-read 32 (+ +vram+ (ash i 2)) :be)
                                :words *dafb-frame-words*)))

(defun dafb-power-on ()
  (dafb-registers-reset)
  (setq *clut-chan* 0 *dafb-frame-words* 0
        *dafb-line-mode* isa.dafbvid:+mode-blank+ *dafb-line-row* 0)
  ;; Default 256-entry greyscale ramp (index 0 = white, 255 = black)
  (dotimes (i 256)
    (let ((g (- 255 i)))
      (declare (type u8 g))
      (setf (aref *dafb-clut* i) (logior (ash g 16) (ash g 8) g))))
  (dotimes (y +screen-h+) (dafb-rows-line y))
  nil)

(defun dafb-rgb555 (p)
  "convert 16-bit big-endian RGB555 (0RRRRRGGGGGBBBBB) to #x00RRGGBB"
  (declare (type u16 p))
  (let* ((r5 (logand (ash p -10) 31))
         (g5 (logand (ash p -5) 31))
         (b5 (logand p 31))
         (r (logior (ash r5 3) (ash r5 -2)))
         (g (logior (ash g5 3) (ash g5 -2)))
         (b (logior (ash b5 3) (ash b5 -2))))
    (declare (type u8 r5 g5 b5 r g b))
    (logior (ash r 16) (ash g 8) b)))

(defun dafb-render-frame ()
  "latch 640x480 DAFB scanlines for CPU and GPU presentation"
  (if (= (logand *dafb-ctrl* 1) 0)
      (progn
        (setq *dafb-frame-words* 0
              *dafb-line-mode* isa.dafbvid:+mode-blank+
              *dafb-line-row* 0)
        (dotimes (y +screen-h+) (dafb-rows-line y)))
      (let* ((d *dafb-depth*)
             (row-bytes (case d (0 80) (1 640) (2 1280) (t 2560)))
             (stride (if (/= *dafb-stride* 0) *dafb-stride* row-bytes))
             (end-byte (+ *dafb-base* (* (- +screen-h+ 1) stride) row-bytes)))
        (declare (type u32 d row-bytes stride end-byte))
        (setq *dafb-frame-words* (min 262144 (ash (+ end-byte 3) -2))
              *dafb-line-mode* (+ d 1))
        (dotimes (y +screen-h+)
          (setq *dafb-line-row* (min (+ *dafb-base* (* y stride)) +vram-size+))
          (dafb-rows-line y))))
  nil)
