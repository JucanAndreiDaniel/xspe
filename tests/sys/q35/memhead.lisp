;;;; memhead.lisp - what src/sys/q35/mem.lisp needs of the machine, for mem.lisp beside this file: a bus with no devices on it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The real package loads every device of the board. Here the video window and the MMIO answer with a number made of the
;;;; address and count what is written to them, so that a test sees which bytes went where.

(defpackage :sys.q35 (:use :cl :core :lib :dev) (:export #:*opt-mem*))
(in-package :sys.q35)

(defstruct (i386 (:conc-name i386-)) (smm 0 :type u32))
(declaim (type i386 *cpu*) (type u32 *smramc* *vga-writes* *vga-last* *mmio-writes*))
(defparameter *cpu* (make-i386))
(defparameter *smramc* 0)
(defparameter *vga-writes* 0)               ; bytes written to the video window
(defparameter *vga-last* 0)                 ; the last one: its address << 8 | its value
(defparameter *mmio-writes* 0)

(defun smramc () *smramc*)

(defun vga-read (pa size)
  "each byte of the window reads as 50h + the low 4 bits of its address"
  (declare (type u32 pa size))
  (let ((v 0))
    (declare (type u32 v))
    (dotimes (k size) (setq v (logior v (ash (+ #x50 (logand (+ pa k) 15)) (* 8 k)))))
    v))

(defun vga-write (pa size v)
  (declare (type u32 pa size v))
  (dotimes (k size)
    (setq *vga-writes* (+ *vga-writes* 1)
          *vga-last* (wrap 32 (logior (ash (+ pa k) 8) (ldb (byte 8 (* 8 k)) v)))))
  nil)

(defun mmio-read (pa size) (declare (type u64 pa) (type u32 size) (ignore pa size)) #xFFFFFFFF)
(defun mmio-write (pa size v)
  (declare (type u64 pa) (type u32 size v) (ignore pa size v))
  (setq *mmio-writes* (+ *mmio-writes* 1))
  nil)
