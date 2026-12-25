;;;; video.lisp - FM Towns CRTC, two-layer VRAM, 256-colour palette and 16x16 sprite compositor.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; FM Towns graphics hardware:
;;;; - 512 KiB Graphics VRAM (*vram*): Layer 0 at 00000h..3FFFFh, Layer 1 at 40000h..7FFFFh.
;;;; - 128 KiB Sprite RAM (*sram*): up to 1024 8-byte sprite attribute records (0000h..1FFFh)
;;;;   followed by 16x16 sprite patterns and 16-entry GRB555 colour tables.
;;;; - 15-bit high-colour pixel format is GRB555 (bit 15 transparent/priority, 14..10 G, 9..5 R, 4..0 B).
;;;; - 8-bit 256-colour and 4-bit 16-colour modes index the 256-entry RGB palette (ports FD90h..FD96h).

(in-package :sys.towns)

(defconstant +screen-w+      320)
(defconstant +screen-h+      240)
(defconstant +screen-pixels+ (* 320 240))
(defconstant +layer1-off+    #x40000)        ; Layer 1 starts at +256 KiB in VRAM

(declaim (type (simple-array u8 (#x80000)) *vram*)
         (type (simple-array u8 (#x20000)) *sram*)
         (type (simple-array u32 (76800)) *fb*)
         (type (simple-array u16 (32)) *crtc*)
         (type (simple-array u8 (4)) *vout*)
         (type (simple-array u8 (8)) *spr-reg*)
         (type (simple-array u8 (256)) *pal-r* *pal-g* *pal-b*)
         (type u32 *fb-w* *fb-h* *pal-gen*)
         (type u8 *crtc-idx* *vout-idx* *spr-idx* *pal-idx* *video-mode* *vram-bank*))

(defparameter *vram* (make-array #x80000 :element-type 'u8 :initial-element 0))
(defparameter *sram* (make-array #x20000 :element-type 'u8 :initial-element 0))
(defparameter *fb* (make-array 76800 :element-type 'u32 :initial-element #xFF000000))
(defparameter *crtc* (make-array 32 :element-type 'u16 :initial-element 0))
(defparameter *vout* (make-array 4 :element-type 'u8 :initial-element 0))
(defparameter *spr-reg* (make-array 8 :element-type 'u8 :initial-element 0))
(defparameter *pal-r* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *pal-g* (make-array 256 :element-type 'u8 :initial-element 0))
(defparameter *pal-b* (make-array 256 :element-type 'u8 :initial-element 0))

(defparameter *fb-w* +screen-w+)
(defparameter *fb-h* +screen-h+)
(defparameter *pal-gen* 1)
(define-run-variables *pal-gen*)
(defparameter *crtc-idx* 0)
(defparameter *vout-idx* 0)
(defparameter *spr-idx* 0)
(defparameter *pal-idx* 0)
(defparameter *video-mode* #x03)             ; default: Layer 0 = 15-bit GRB555, Layer 1 = off
(defparameter *vram-bank* 0)

(defun towns-pal-changed ()
  "advance the palette generation so the declarative colour table refreshes"
  (setq *pal-gen* (wrap 32 (+ *pal-gen* 1)))
  nil)

(defun grb555-to-xrgb8888 (p)
  "Convert FM Towns 15-bit GRB555 (bits 14..10 G, 9..5 R, 4..0 B) to XRGB8888."
  (declare (type u16 p))
  (let* ((g5 (ldb (byte 5 10) p))
         (r5 (ldb (byte 5 5) p))
         (b5 (ldb (byte 5 0) p))
         (r (logior (ash r5 3) (ash r5 -2)))
         (g (logior (ash g5 3) (ash g5 -2)))
         (b (logior (ash b5 3) (ash b5 -2))))
    (declare (type u32 g5 r5 b5 r g b))
    (logior #xFF000000 (ash r 16) (ash g 8) b)))

(defun pal-to-xrgb8888 (idx)
  (declare (type u8 idx))
  (logior #xFF000000
          (ash (aref *pal-r* idx) 16)
          (ash (aref *pal-g* idx) 8)
          (aref *pal-b* idx)))

;; the picture is ISA.TOWNSVID:PICTURE (src/isa/townsvid/pixel.lisp): two VRAM layers
;; (4/8/15-bit, programmable priority) and 16x16 sprites over 512 KiB VRAM + 128 KiB SRAM.
(define-layer-rows towns-pic isa.townsvid:picture
  (vram i (aref *vram* i))
  (sram i (aref *sram* i))
  (r i (cond ((< i 8) (aref *spr-reg* i))
             ((= i 8) (aref *vout* 0))
             (t *video-mode*)))
  (colours i (cond ((< i 256) (logand (pal-to-xrgb8888 i) #xFFFFFF))
                   ((< i 33024) (logand (grb555-to-xrgb8888 (- i 256)) #xFFFFFF))
                   (t 0))
           :still *pal-gen*))

(defun video-reset ()
  (dotimes (i +vram-size+) (setf (aref *vram* i) 0))
  (dotimes (i +sram-size+) (setf (aref *sram* i) 0))
  (dotimes (i +screen-pixels+) (setf (aref *fb* i) #xFF000000))
  (dotimes (i 32) (setf (aref *crtc* i) 0))
  (dotimes (i 4) (setf (aref *vout* i) 0))
  (dotimes (i 8) (setf (aref *spr-reg* i) 0))
  ;; Default VGA/Towns basic 16-colour ramp + greyscale palette
  (dotimes (i 256)
    (setf (aref *pal-r* i) i
          (aref *pal-g* i) i
          (aref *pal-b* i) i))
  (setf (aref *vout* 0) #x01)                ; Layer 0 enabled by default
  (setq *fb-w* +screen-w+ *fb-h* +screen-h+
        *crtc-idx* 0 *vout-idx* 0 *spr-idx* 0 *pal-idx* 0
        *video-mode* #x03 *vram-bank* 0)
  (towns-pal-changed)
  nil)

(defun video-render ()
  "Composite enabled VRAM layers (respecting priority bit) and sprites via ISA.TOWNSVID:PICTURE."
  (dotimes (y *fb-h*) (towns-pic-line y))
  (towns-pic-finish)
  nil)

(defun video-fb-hash ()
  "FNV-1a 64-bit hash of the rendered 320x240 XRGB8888 framebuffer."
  (let ((h +gfx-fnv-offset+))
    (declare (type u64 h))
    (dotimes (y *fb-h* h)
      (dotimes (x *fb-w*)
        (let ((p (towns-pic-pixel x y)))
          (declare (type u32 p))
          (setq h (gfx-mix h (logand p #xFF)))
          (setq h (gfx-mix h (logand (ash p -8) #xFF)))
          (setq h (gfx-mix h (logand (ash p -16) #xFF))))))))

(defun video-fb-pixel (x y)
  (declare (type u32 x y))
  (if (and (< x *fb-w*) (< y *fb-h*))
      (logior #xFF000000 (towns-pic-pixel x y))
      0))
