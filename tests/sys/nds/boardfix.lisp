;;;; boardfix.lisp - the nds board's names the display glue needs, for testing the glue without the machine.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The agreed interface (ndsctr-brief): the board (branch nds, src/sys/nds)
;;;; owns the SYS.NDS package, the VRAM spaces (vram.lisp), palette RAM, OAM
;;;; and the IRQ. This fixture stands in for them so that gpuboard.lisp tests
;;;; src/sys/nds/gpu.lisp alone: the package, the space constants with the
;;;; board's values, and accessors that read 0 (gpuboard.lisp defines them
;;;; again over its arrays), each counting its calls and saying "not
;;;; described yet" one time.

(defpackage :sys.nds
  (:use :cl :core :lib)
  (:export
    #:+vram-bga+ #:+vram-obja+ #:+vram-bgb+ #:+vram-objb+ #:+vram-lcdc+ #:+vram-tex+ #:+vram-texpal+
    #:+vram-bgexta+ #:+vram-objexta+ #:+vram-bgextb+ #:+vram-objextb+
    #:nds-vram-read #:nds-vram-write #:nds-pal-read #:nds-oam-read #:board-irq-raise
    ;; the display (gpu.lisp)
    #:nds-gpu-io-read #:nds-gpu-io-write #:nds-gpu-line #:nds-gpu-vblank #:nds-gpu-draw #:nds-gx-fifo-wants-dma
    #:nds-gpu-reset #:nds-gpu-show #:nds-frame-hash #:*nds-frame* #:*nds-gx* #:*nds-ea* #:*nds-eb*))

(in-package :sys.nds)

(defconstant +vram-bga+ 0)
(defconstant +vram-bgb+ 1)
(defconstant +vram-obja+ 2)
(defconstant +vram-objb+ 3)
(defconstant +vram-lcdc+ 4)
(defconstant +vram-bgexta+ 5)
(defconstant +vram-bgextb+ 6)
(defconstant +vram-objexta+ 7)
(defconstant +vram-objextb+ 8)
(defconstant +vram-tex+ 9)
(defconstant +vram-texpal+ 10)

(declaim (type (simple-array (unsigned-byte 64) (5)) *stub-calls*))
(defvar *stub-calls* (make-array 5 :element-type '(unsigned-byte 64) :initial-element 0))

(defun stub-call (k)
  (declare (type u8 k))
  (when (= (aref *stub-calls* k) 0)
    (host-write-string "boardfix: ")
    (host-write-string (case k (0 "nds-vram-read") (1 "nds-vram-write") (2 "nds-pal-read") (3 "nds-oam-read")
                         (t "board-irq-raise")))
    (host-write-string " is not described yet")
    (host-newline))
  (setf (aref *stub-calls* k) (wrap 64 (+ (aref *stub-calls* k) 1)))
  nil)

(declaim (notinline nds-vram-read nds-vram-write nds-pal-read nds-oam-read vram-addr board-irq-raise))

(defun nds-vram-read (width space offset)
  (declare (type u8 width space) (type u32 offset) (ignorable width space offset))
  (stub-call 0)
  0)

(defun nds-vram-write (width space offset value)
  (declare (type u8 width space) (type u32 offset value) (ignorable width space offset value))
  (stub-call 1)
  nil)

;; a display capture asks where the byte that it writes lies, for the pictures that keep a copy (compose.lisp): this
;; board has no bank, and none keeps one
(defun vram-addr (space offset)
  (declare (type u8 space) (type u32 offset) (ignore space offset))
  0)
(defmacro copies-changed (a) `(progn ,a nil))

(defun nds-pal-read (width offset)
  (declare (type u8 width) (type u32 offset) (ignorable width offset))
  (stub-call 2)
  0)

(defun nds-oam-read (width offset)
  (declare (type u8 width) (type u32 offset) (ignorable width offset))
  (stub-call 3)
  0)

(defun board-irq-raise (bit)
  (declare (type u8 bit) (ignorable bit))
  (stub-call 4)
  nil)
