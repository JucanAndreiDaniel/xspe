;;;; show.lisp - the PS1 through the presenter: its primitives drawn on Vulkan, its display area shown.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded by the binary only (XSPE_MACHINE_MAIN), after the presenter.
;;;;
;;;; With *VK-RASTER* 1 (--raster 1) the presenter keeps a copy of VRAM on
;;;; the GPU (src/present/raster.lisp): every primitive the GPU draws, said
;;;; in the abstract state, is drawn there exactly by compute shaders, and
;;;; what VRAM gets otherwise (fills, copies, transfers from the CPU) is
;;;; uploaded from the machine's VRAM; the display area is shown from that
;;;; copy. The machine's VRAM stays the reference rasterizer's, the one the
;;;; CPU reads and the frame hashes are made of: --raster-check N compares
;;;; the two every N frames.
;;;;
;;;; With *VK-RASTER* 0 the display area of the machine's VRAM (present.lisp)
;;;; becomes a picture of its size (src/present/picture.lisp). Either way
;;;; the frame is blitted to the window or, offscreen, to the image the
;;;; device layer reads back and, with --dump-frames, writes as a PPM.

(in-package :sys.ps1)

(declaim (type u8 *vk-raster*) (type u64 *raster-check*))
(defparameter *vk-raster* 0)
(defparameter *raster-check* 0)

(defun ps1-raster-open ()
  "the presenter's copy of VRAM, from the machine's -> 0, or negative (drawn in software only then)"
  (let ((r (present:present-raster-open 1024 512)))
    (if (/= r 0)
        (setq *vk-raster* 0)
        (progn (setq *vk-raster* 1) (raster-upload 0 0 1024 512)))
    r))

(defun raster-upload (x y w h)
  "VRAM's rectangle (in VRAM) to the presenter's copy"
  (declare (type u32 x y w h))
  (let ((at (present:present-raster-upload-begin w h)) (o 0))
    (declare (type u32 o))
    (dotimes (j h)
      (dotimes (i w)
        (present:host-vkp-put16 (+ at o) (vram-ref *gpu* (+ x i) (+ y j)))
        (setq o (+ o 2))))
    (present:present-raster-upload x y w h at))
  nil)

(defun gpu-drawn (gpu)
  (when (= *vk-raster* 1)
    (present:present-raster-draw (gpu-gfx gpu)))
  nil)

(defun gpu-written (gpu x y w h)
  "the rectangle, wrapped at VRAM's edges: up to four pieces"
  (declare (type u32 x y w h) (ignorable gpu))
  (when (and (= *vk-raster* 1) (> w 0) (> h 0))
    (let* ((x0 (logand x 1023)) (y0 (logand y 511))
           (w0 (min w (- 1024 x0))) (h0 (min h (- 512 y0)))
           (w1 (- (min w 1024) w0)) (h1 (- (min h 512) h0)))
      (raster-upload x0 y0 w0 h0)
      (when (> w1 0) (raster-upload 0 y0 w1 h0))
      (when (> h1 0) (raster-upload x0 0 w0 h1))
      (when (and (> w1 0) (> h1 0)) (raster-upload 0 0 w1 h1))))
  nil)

(defun ps1-raster-check ()
  "the presenter's VRAM against the machine's: say how many pixels differ, the first of them -> that count"
  (if (/= (present:present-raster-read 0 0 1024 512) 0)
      0
      (let ((n 0) (first #xFFFFFFFF))
        (declare (type u32 n first))
        (dotimes (i 524288)
          (unless (= (present:host-vkp-get (* 2 i) 2) (aref (gpu-vram *gpu*) i))
            (when (= n 0) (setq first i))
            (setq n (+ n 1))))
        (if (= n 0)
            (say 0 "raster check frame " (udec *frames*) ": VRAM equal")
            (say 0 "raster check frame " (udec *frames*) ": " (udec n) " pixels differ, the first at "
                 (udec (logand first 1023)) "," (udec (ash first -10)) " vk " (hex (present:host-vkp-get (* 2 first) 2) 4)
                 " ref " (hex (aref (gpu-vram *gpu*) first) 4)))
        n)))

(defun ps1-show ()
  "show the display area (all of VRAM with *SHOW-VRAM*), or black with the display off"
  (when (and (/= *raster-check* 0) (= *vk-raster* 1) (= (mod *frames* *raster-check*) 0))
    (ps1-raster-check))
  (let* ((s (if (= *show-vram* 1) (+ 1024 (* 65536 512)) (display-size))) (w (logand s #xFFFF)) (h (ash s -16)))
    (cond ((or (and (= *show-vram* 0) (not (gpu-display-enabled-p *gpu*))) (= w 0) (= h 0))
           (present:present-show-black))
          ((= *vk-raster* 1)
           (if (= *show-vram* 1)
               (present:present-raster-show 0 0 1024 512 0)
               (present:present-raster-show (gpu-disp-x *gpu*) (gpu-disp-y *gpu*) w h
                                            (if (gpu-24bit-p *gpu*) 1 0))))
          ((= (present:present-picture w h) 1)
           (let ((i 0))
             (declare (type u32 i))
             (dotimes (y h)
               (dotimes (x w)
                 (let ((c (if (= *show-vram* 1) (vram-rgb (vram-ref *gpu* x y)) (display-rgb *gpu* x y))))
                   ;; #xRRGGBB to R G B A bytes
                   (present:present-picture-put i (logior (ash (logand c #xFF) 16) (logand c #xFF00) (ash c -16)
                                                          #xFF000000))
                   (setq i (+ i 1))))))
           (present:present-show))))
  nil)
