;;;; fb.lisp - a scanout: a window of pixels in physical memory that a display engine sends to its panel each frame.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; What every display engine has, whatever its registers: a surface (its
;;;; physical address, width, height, bytes per line, pixel format) that is
;;;; read out once a frame while it is enabled. A vendor's engine (Tegra's
;;;; DC) derives from it, decodes its registers into these fields when they
;;;; take effect, and counts its frames.
;;;;
;;;; The formats a derived engine maps its own to:
;;;;   +FB-ARGB8888+  a little-endian word A:R:G:B, bytes B, G, R, A
;;;;   +FB-ABGR8888+  a little-endian word A:B:G:R, bytes R, G, B, A
;;;;   +FB-RGB565+    a little-endian halfword R:G:B of 5, 6, 5 bits (R in 15:11, B in 4:0)
;;;;   +FB-BGR565+    a little-endian halfword B:G:R of 5, 6, 5 bits (B in 15:11, R in 4:0)
;;;;   +FB-RGB555+    a little-endian halfword 1:R:G:B of 1, 5, 5, 5 bits (R in 14:10, B in 4:0)
;;;;   +FB-BGR555+    a little-endian halfword 1:B:G:R of 1, 5, 5, 5 bits (B in 14:10, R in 4:0)
;;;;
;;;; FB-COPY-RGBA writes the visible pixels to the flat space as bytes R, G,
;;;; B, A, line after line (what the presenter takes); FB-HASH is the
;;;; 32-bit FNV-1a of those bytes ([FNV]), which tests compare.

(in-package :dev.video.fb)

(defconstant +fb-argb8888+ 1)
(defconstant +fb-abgr8888+ 2)
(defconstant +fb-rgb565+ 3)
(defconstant +fb-bgr565+ 4)
(defconstant +fb-rgb555+ 5)
(defconstant +fb-bgr555+ 6)

(defstruct (fb (:include dev) (:conc-name fb-))
  (addr 0 :type (unsigned-byte 64))
  (width 0 :type (unsigned-byte 32))
  (height 0 :type (unsigned-byte 32))
  (stride 0 :type (unsigned-byte 32))     ; bytes from a line to the next
  (format 0 :type (unsigned-byte 32))     ; +FB-...+, 0 none: nothing shown
  (enabled 0 :type (unsigned-byte 32))
  (frames 0 :type (unsigned-byte 64)))

(defun fb-bpp (format)
  (declare (type u32 format))
  (if (>= format +fb-rgb565+) 2 4))

(defun fb-rgba (format pa)
  "the pixel at physical PA, of FORMAT, as a word with R in bits 7:0, G 15:8, B 23:16, A 31:24"
  (declare (type u32 format) (type u64 pa))
  (cond ((= format +fb-argb8888+)
         (let ((w (dev-dma-read32 pa)))
           (logior (ldb (byte 8 16) w) (ash (ldb (byte 8 8) w) 8) (ash (ldb (byte 8 0) w) 16)
                   (ash (ldb (byte 8 24) w) 24))))
        ((= format +fb-abgr8888+) (dev-dma-read32 pa))
        ((= format +fb-bgr565+)
         (let* ((h (logior (dev-dma-read8 pa) (ash (dev-dma-read8 (+ pa 1)) 8)))
                (b (ldb (byte 5 11) h)) (g (ldb (byte 6 5) h)) (r (ldb (byte 5 0) h)))
           (logior (logior (ash r 3) (ash r -2)) (ash (logior (ash g 2) (ash g -4)) 8)
                   (ash (logior (ash b 3) (ash b -2)) 16) (ash #xFF 24))))
        ((= format +fb-rgb555+)
         (let* ((h (logior (dev-dma-read8 pa) (ash (dev-dma-read8 (+ pa 1)) 8)))
                (r (ldb (byte 5 10) h)) (g (ldb (byte 5 5) h)) (b (ldb (byte 5 0) h)))
           (logior (logior (ash r 3) (ash r -2)) (ash (logior (ash g 3) (ash g -2)) 8)
                   (ash (logior (ash b 3) (ash b -2)) 16) (ash #xFF 24))))
        ((= format +fb-bgr555+)
         (let* ((h (logior (dev-dma-read8 pa) (ash (dev-dma-read8 (+ pa 1)) 8)))
                (b (ldb (byte 5 10) h)) (g (ldb (byte 5 5) h)) (r (ldb (byte 5 0) h)))
           (logior (logior (ash r 3) (ash r -2)) (ash (logior (ash g 3) (ash g -2)) 8)
                   (ash (logior (ash b 3) (ash b -2)) 16) (ash #xFF 24))))
        (t (let* ((h (logior (dev-dma-read8 pa) (ash (dev-dma-read8 (+ pa 1)) 8)))
                  (r (ldb (byte 5 11) h)) (g (ldb (byte 6 5) h)) (b (ldb (byte 5 0) h)))
             ;; each field widened by repeating its top bits
             (logior (logior (ash r 3) (ash r -2)) (ash (logior (ash g 2) (ash g -4)) 8)
                     (ash (logior (ash b 3) (ash b -2)) 16) (ash #xFF 24))))))

(defun fb-shown-p (f)
  (declare (type fb f))
  (and (= (fb-enabled f) 1) (/= (fb-format f) 0) (> (fb-width f) 0) (> (fb-height f) 0)))

(defun fb-copy-rgba (f ea)
  "the visible pixels to the flat space at EA, 4 bytes each -> the bytes written (0 when nothing is shown)"
  (declare (type fb f) (type u32 ea))
  (if (not (fb-shown-p f))
      0
      (let ((bpp (fb-bpp (fb-format f))) (o ea))
        (dotimes (y (fb-height f))
          (dotimes (x (fb-width f))
            (let ((p (fb-rgba (fb-format f) (+ (fb-addr f) (* y (fb-stride f)) (* x bpp)))))
              (mem-write 32 o p :le)
              (setq o (+ o 4)))))
        (- o ea))))

(defun fb-hash-pixel (h p)
  "the FNV-1a hash H after the pixel P (as FB-RGBA gives it), its 4 bytes from the lowest"
  (declare (type u32 h p))
  (dotimes (k 4)
    (setq h (wrap 32 (* (logxor h (ldb (byte 8 (* 8 k)) p)) #x01000193))))
  h)

(defun fb-hash (f)
  "the 32-bit FNV-1a of the visible pixels as bytes R, G, B, A ([FNV]); 0 when nothing is shown"
  (declare (type fb f))
  (if (not (fb-shown-p f))
      0
      (let ((h #x811C9DC5) (bpp (fb-bpp (fb-format f))))
        (declare (type u32 h))
        (dotimes (y (fb-height f))
          (dotimes (x (fb-width f))
            (let ((p (fb-rgba (fb-format f) (+ (fb-addr f) (* y (fb-stride f)) (* x bpp)))))
              (setq h (fb-hash-pixel h p)))))
        h)))
