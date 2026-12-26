;;;; gsown_mock.lisp - mock presenter and gsvk backend for PS2 GS ownership tests (tests/sys/ps2/gsown.lisp).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :present
  (:use :cl :core)
  (:export #:*present* #:present-video-mode #:present-picture #:present-picture-guest
           #:present-show #:present-frame-end))

(in-package :present)

(defparameter *present* 0)
(defun present-video-mode (w h aw ah) (declare (ignore w h aw ah)) nil)
(defun present-picture (w h) (declare (ignore w h)) 0)
(defun present-picture-guest (buf) (declare (ignore buf)) nil)
(defun present-show () nil)
(defun present-frame-end (p img) (declare (ignore p img)) nil)

(defpackage :gsvk
  (:use :cl :core :isa.gs)
  (:export #:*mock-reads* #:*mock-uploads* #:*mock-read-rc* #:*mock-xfer-mask*
           #:gsvk-open #:gsvk-clut-put #:gsvk-clut-load #:gsvk-clut-read
           #:gsvk-upload-pages #:gsvk-read-older-pages #:gsvk-xfer-pages
           #:gsvk-pages-of #:gsvk-pages-needed #:gsvk-draw
           #:gsvk-drawn-x0 #:gsvk-drawn-y0 #:gsvk-drawn-x1 #:gsvk-drawn-y1
           #:gsvk-drawn-fbp #:gsvk-drawn-fbw #:gsvk-drawn-fpsm
           #:gsvk-drawn-z #:gsvk-drawn-zbp #:gsvk-drawn-zpsm
           #:gsvk-xfer-begin #:gsvk-xfer-active-p #:gsvk-xfer-word
           #:gsvk-picture #:gsvk-picture-hash #:gsvk-picture-hash-later
           #:gsvk-hashes #:gsvk-hash-take #:gsvk-hashes-settle
           #:gsvk-read #:gsvk-word #:gsvk-near-p #:gsvk-page-kind #:gsvk-flush
           #:gsvk-drawn #:gsvk-declined #:gsvk-declined-sampling #:gsvk-declined-targets
           #:gsvk-dispatches #:gsvk-clut-loads #:gsvk-batches #:gsvk-batched
           #:gsvk-xfer-dispatches #:gsvk-xfer-chunks #:gsvk-xfer-pixels #:gsvk-xfer-declined
           #:gsvk-uploaded-pages #:gsvk-batch-why #:gsvk-xfer-why))

(in-package :gsvk)

(declaim (type u32 *mock-reads* *mock-uploads*)
         (type s32 *mock-read-rc*)
         (type (simple-array (unsigned-byte 8) (512)) *mock-xfer-mask*))
(defparameter *mock-reads* 0)
(defparameter *mock-uploads* 0)
(defparameter *mock-read-rc* 0)
(defparameter *mock-xfer-mask* (make-array 512 :element-type '(unsigned-byte 8) :initial-element 0))

(defun gsvk-open () 0)
(defun gsvk-clut-put (g) (declare (type gsm g) (ignore g)) nil)
(defun gsvk-clut-load (csm bp bw psm x y four base)
  (declare (type u8 csm psm four) (type u32 bp bw x y base) (ignore csm bp bw psm x y four base)) 1)
(defun gsvk-clut-read (g) (declare (type gsm g) (ignore g)) 0)
(defun gsvk-upload-pages (g p n)
  (declare (type gsm g) (type u32 p n) (ignore g p))
  (setq *mock-uploads* (+ *mock-uploads* n)) nil)
(defun gsvk-read-older-pages (g want older)
  (declare (type gsm g) (type (simple-array (unsigned-byte 8) (512)) want older) (ignore g))
  (setq *mock-reads* (+ *mock-reads* 1))
  (if (= *mock-read-rc* 0)
      (progn
        (dotimes (p 512)
          (when (and (= (aref want p) 1) (= (aref older p) 1))
            (setf (aref older p) 0)))
        0)
      *mock-read-rc*))
(defun gsvk-xfer-pages (pages val)
  (declare (type (simple-array (unsigned-byte 8) (512)) pages) (type u8 val))
  (dotimes (p 512)
    (when (/= (aref *mock-xfer-mask* p) 0)
      (setf (aref pages p) val)))
  nil)
(defun gsvk-pages-of (pages bp bw psm x0 y0 x1 y1 val)
  (declare (type (simple-array (unsigned-byte 8) (512)) pages) (type u32 bp bw x0 y0 x1 y1 val) (type u8 psm))
  (gs-pages-of pages bp bw psm x0 y0 x1 y1 val))
(defun gsvk-pages-needed (want)
  (declare (type (simple-array (unsigned-byte 8) (512)) want) (ignore want)) nil)
(defun gsvk-draw (g) (declare (type gsm g) (ignore g)) 1)
(defun gsvk-drawn-x0 () 0)
(defun gsvk-drawn-y0 () 0)
(defun gsvk-drawn-x1 () 0)
(defun gsvk-drawn-y1 () 0)
(defun gsvk-drawn-fbp () 0)
(defun gsvk-drawn-fbw () 1)
(defun gsvk-drawn-fpsm () 0)
(defun gsvk-drawn-z () 0)
(defun gsvk-drawn-zbp () 0)
(defun gsvk-drawn-zpsm () 0)
(defun gsvk-xfer-begin (bb pos reg) (declare (type u64 bb pos reg) (ignore bb pos reg)) 0)
(defun gsvk-xfer-active-p () nil)
(defun gsvk-xfer-word (val) (declare (type u64 val) (ignore val)) 0)
(defun gsvk-picture (g w h) (declare (type gsm g) (type u32 w h) (ignore g w h)) 1)
(defun gsvk-picture-hash (img w h) (declare (type u32 img w h) (ignore img w h)) (the u64 0))
(defun gsvk-picture-hash-later (img w h) (declare (type u32 img w h) (ignore img w h)) 1)
(defun gsvk-hashes () 0)
(defun gsvk-hash-take () (the u64 0))
(defun gsvk-hashes-settle () nil)
(defun gsvk-read (first n) (declare (type u32 first n) (ignore first n)) 0)
(defun gsvk-word (i) (declare (type u32 i) (ignore i)) 0)
(defun gsvk-near-p (i d r) (declare (type u32 i d r) (ignore i d r)) t)
(defun gsvk-page-kind (p) (declare (type u32 p) (ignore p)) 0)
(defun gsvk-flush () nil)
(defun gsvk-drawn () 0)
(defun gsvk-declined () 0)
(defun gsvk-declined-sampling () 0)
(defun gsvk-declined-targets () 0)
(defun gsvk-dispatches () 0)
(defun gsvk-clut-loads () 0)
(defun gsvk-batches () 0)
(defun gsvk-batched () 0)
(defun gsvk-xfer-dispatches () 0)
(defun gsvk-xfer-chunks () 0)
(defun gsvk-xfer-pixels () 0)
(defun gsvk-xfer-declined () 0)
(defun gsvk-uploaded-pages () 0)
(defun gsvk-batch-why (k) (declare (type u32 k) (ignore k)) 0)
(defun gsvk-xfer-why (k) (declare (type u32 k) (ignore k)) 0)
