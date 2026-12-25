;;;; vramown_mock.lisp - mock presenter backend for PS1 VRAM ownership tests (tests/sys/ps1/vramown.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Verifies PS1 1024x512 VRAM ownership end-to-end with a mock presenter VRAM copy:
;;;;   1. Side-by-side GPU draws into Target A (0,0 320x240) and Target B (320,0 320x240) coexist in 2 slots.
;;;;   2. GP0(C0h) readback of Target B via ps1-gpu-read lands ONLY Target B from GPU VRAM into CPU VRAM;
;;;;      Target A stays GPU-owned; a second readback of Target B triggers zero GPU readbacks.
;;;;   3. GP0(A0h) CPU upload into a sub-rectangle of Target A touches GPU ownership (is-write=1), splits/updates
;;;;      ownership cleanly, and uploads CPU pixels to GPU VRAM.
;;;;   4. Wrapped VRAM writes across (1024, 512) edges split into up to four pieces cleanly.
;;;;   5. GPU reuse after upload re-arms ownership; ps1-show advances the present clock; machine reset/load resets.

(defpackage :present
  (:use :cl :core)
  (:export #:present-raster-open #:present-raster-upload-begin #:present-raster-put16 #:present-raster-upload
           #:present-raster-read #:present-raster-get #:present-raster-show
           #:present-raster-draw #:present-raster-want-x #:present-raster-want-y
           #:present-raster-want-w #:present-raster-want-h
           #:present-picture #:present-picture-put #:present-show
           #:present-video-mode #:present-show-black #:define-pixel-draws))

(in-package :present)

(declaim (type (simple-array u16 (524288)) *mock-gpu-vram*)
         (type (simple-array u16 (524288)) *mock-stage*)
         (type (simple-array u16 (524288)) *mock-read*)
         (type (simple-array u32 (524288)) *mock-pic*)
         (type u32 *mock-uploads* *mock-reads* *mock-draws* *mock-want-x* *mock-want-y* *mock-want-w* *mock-want-h*
               *mock-pic-w* *mock-pic-h* *mock-pic-shows*)
         (type u8 *mock-draw-rc* *mock-pic-capture*)
         (type u16 *mock-draw-fill*))
(defparameter *mock-gpu-vram* (make-array 524288 :element-type 'u16 :initial-element 0))
(defparameter *mock-stage* (make-array 524288 :element-type 'u16 :initial-element 0))
(defparameter *mock-read* (make-array 524288 :element-type 'u16 :initial-element 0))
(defparameter *mock-pic* (make-array 524288 :element-type 'u32 :initial-element 0))
(defparameter *mock-uploads* 0)
(defparameter *mock-reads* 0)
(defparameter *mock-draws* 0)
(defparameter *mock-want-x* 0)
(defparameter *mock-want-y* 0)
(defparameter *mock-want-w* 0)
(defparameter *mock-want-h* 0)
(defparameter *mock-pic-w* 0)
(defparameter *mock-pic-h* 0)
(defparameter *mock-pic-shows* 0)
(defparameter *mock-draw-rc* 1)
(defparameter *mock-pic-capture* 0)
(defparameter *mock-draw-fill* 0)

(defun present-video-mode (w h an ad)
  (declare (type u32 w h an ad) (ignore w h an ad))
  nil)

(defun present-show-black () nil)
(defun present-picture (w h)
  (declare (type u32 w h))
  (if (= *mock-pic-capture* 1)
      (progn (setq *mock-pic-w* w *mock-pic-h* h) 1)
      0))
(defun present-picture-put (i v)
  (declare (type u32 i v))
  (when (and (= *mock-pic-capture* 1) (< i 524288))
    (setf (aref *mock-pic* i) v))
  nil)
(defun present-show ()
  (when (= *mock-pic-capture* 1)
    (setq *mock-pic-shows* (+ *mock-pic-shows* 1)))
  nil)

(defun present-raster-open (w h)
  (declare (type u32 w h) (ignore w h))
  (dotimes (i 524288) (setf (aref *mock-gpu-vram* i) 0))
  (setq *mock-uploads* 0 *mock-reads* 0 *mock-draws* 0)
  0)

(defun present-raster-upload-begin (w h)
  (declare (type u32 w h) (ignore w h))
  0)

(defun present-raster-put16 (off val)
  (declare (type u32 off) (type u16 val))
  (setf (aref *mock-stage* (ash off -1)) val)
  nil)

(defun present-raster-upload (x y w h at)
  (declare (type u32 x y w h at) (ignore at))
  (setq *mock-uploads* (+ *mock-uploads* 1))
  (dotimes (j h)
    (dotimes (i w)
      (setf (aref *mock-gpu-vram* (+ (logand (+ x i) 1023) (* 1024 (logand (+ y j) 511))))
            (aref *mock-stage* (+ i (* j w))))))
  nil)

(defun present-raster-read (x y w h)
  (declare (type u32 x y w h))
  (setq *mock-reads* (+ *mock-reads* 1))
  (dotimes (j h)
    (dotimes (i w)
      (setf (aref *mock-read* (+ i (* j w)))
            (aref *mock-gpu-vram* (+ (logand (+ x i) 1023) (* 1024 (logand (+ y j) 511)))))))
  0)

(defun present-raster-get (off bytes)
  (declare (type u32 off bytes) (ignore bytes))
  (aref *mock-read* (ash off -1)))

(defun present-raster-show (x y w h b24)
  (declare (type u32 x y w h b24) (ignore x y w h b24))
  0)

(defun present-raster-draw (gfx)
  (declare (type gfx gfx))
  (setq *mock-draws* (+ *mock-draws* 1))
  (let* ((sx (min (gs scissor 0 x) 1023))
         (sy (min (gs scissor 0 y) 511))
         (sw (min (gs scissor 0 width) (- 1024 sx)))
         (sh (min (gs scissor 0 height) (- 512 sy))))
    (declare (type u32 sx sy sw sh))
    (setq *mock-want-x* sx *mock-want-y* sy *mock-want-w* sw *mock-want-h* sh)
    (when (and (= *mock-draw-rc* 1) (> sw 0) (> sh 0))
      (let* ((c (gs immediate 0 color))
             (fill (if (/= *mock-draw-fill* 0)
                       *mock-draw-fill*
                       (wrap 16 (logior (ldb (byte 5 3) c)
                                        (ash (ldb (byte 5 11) c) 5)
                                        (ash (ldb (byte 5 19) c) 10))))))
        (declare (type u32 c) (type u16 fill))
        (dotimes (j sh)
          (dotimes (i sw)
            (setf (aref *mock-gpu-vram* (+ sx i (* 1024 (+ sy j)))) fill))))))
  *mock-draw-rc*)

(defun present-raster-want-x () *mock-want-x*)
(defun present-raster-want-y () *mock-want-y*)
(defun present-raster-want-w () *mock-want-w*)
(defun present-raster-want-h () *mock-want-h*)

(defmacro define-pixel-draws ((name (s type) cmd) &rest rest)
  (declare (ignore rest))
  `(defun ,name (,s ,cmd from to)
     (declare (type ,type ,s) (type u32 ,cmd) (type s32 from to) (ignore ,cmd))
     (setq *mock-draws* (+ *mock-draws* 1))
     (when (= *mock-draw-rc* 1)
       ;; Fill the drawn box in *mock-gpu-vram* with *mock-draw-fill* so GPU-only pixels are observable on readback
       (let* ((gfx (isa.psxgpu:gpu-gfx ,s))
              (sx (gs scissor 0 x)) (sy (gs scissor 0 y))
              (sw (gs scissor 0 width)) (sh (gs scissor 0 height))
              (y0 (max (the s32 sy) (max 0 from)))
              (y1 (min (the s32 (+ sy sh)) (min 512 to)))
              (x0 (min sx 1023)) (x1 (min (+ sx sw) 1024)))
         (declare (type u32 sx sy sw sh x0 x1) (type s32 y0 y1))
         (when (and (> sw 0) (> sh 0) (< x0 x1) (< y0 y1))
           (loop for y of-type s32 from y0 below y1 do
             (loop for x of-type u32 from x0 below x1 do
               (setf (aref *mock-gpu-vram* (+ x (* 1024 (wrap 32 y)))) *mock-draw-fill*))))))
     *mock-draw-rc*))
