;;;; vgacard.lisp - a PCI VGA card in a slot of the board: the std VGA (src/dev/video/vga) and its option ROM.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The board's own card is not described *(a gap: the XPS H266 shipped
;;;; with a PCI card of its own, whose ROM is the card's firmware)*. In its
;;;; place: the std VGA (1234h:1111h), at device 13 *(this description's
;;;; choice: a slot)*, with its BARs, its expansion ROM, the window
;;;; A0000h-BFFFFh and the ports 1CEh-1D0h (VBE) and 3B0h-3DFh. The ROM is
;;;; --vgabios's file, by default QEMU's vgabios-stdvga.bin, read at run time
;;;; (never in git). Dell's BIOS finds it by its PCI class and runs it.

(in-package :sys.xpsh266)

(defconstant +vga-devfn+ 104)          ; 00:0D.0 (board.lisp's CFG-READ names it)

(declaim (type u32 *opt-vgabios* *vga-ready*) (type dev.video.vga:vga *vga*))
(defparameter *opt-vgabios* #xFFFFFFFF)
(defparameter *vga* (dev.video.vga:make-vga))
(defparameter *vga-ready* 0)

(defun vga-load-rom ()
  "--vgabios's file, else QEMU's vgabios-stdvga.bin, into the staging space, as the card's option ROM"
  (let* ((p (stage-alloc 4096))
         (n (arg-path *opt-vgabios* p 4000 "/usr/local/share/qemu/vgabios-stdvga.bin" "/usr/share/qemu/vgabios-stdvga.bin"))
         (h (if (< n 0) -1 (host-file-open p (wrap 32 n)))))
    (declare (type u32 p) (type (signed-byte 32) n h))
    (cond ((< n 0)
           (say 0 "xpsh266: no VGA BIOS: QEMU's vgabios-stdvga.bin is in neither /usr/local/share/qemu nor"
                " /usr/share/qemu; --vgabios FILE names one. The BIOS finds no video ROM"))
          ((< h 0) (say 0 "xpsh266: the VGA BIOS " (text p n) " cannot be opened: no video ROM"))
          (t
           (let ((size (host-file-size h)))
             (declare (type (signed-byte 64) size))
             (if (or (<= size 0) (> size dev.video.vga:+vga-rom-bytes+))
                 (say 0 "xpsh266: the VGA BIOS " (text p n) " is " (dec size) " bytes: at most 64 KiB is taken")
                 (let ((ea (stage-alloc (wrap 32 size))))
                   (declare (type u32 ea))
                   (host-file-read h 0 ea (wrap 32 size))
                   (dev.video.vga:vga-set-rom *vga* ea (wrap 32 size))
                   (say 1 "xpsh266: the VGA BIOS " (text p n) ", " (dec size) " bytes")))
             (host-file-close h)))))
  nil)

(defun vgacard-reset ()
  (when (= *vga-ready* 0)
    (setq *vga-ready* 1)
    (dev.video.vga:vga-set-vram *vga* (stage-alloc dev.video.vga:+vga-vram-bytes+) dev.video.vga:+vga-vram-bytes+)
    (vga-load-rom))
  (dev.video.vga:vga-reset *vga*)
  nil)

(defun vgacard-rom-read (off size)
  (declare (type u32 off size))
  (let ((v 0))
    (declare (type u32 v))
    (dotimes (i size) (setq v (logior v (ash (dev.video.vga:vga-rom-read *vga* (+ off i)) (* 8 i)))))
    v))

(defun vgacard-window-read (off size)
  "SIZE bytes of the window at A0000h + OFF"
  (declare (type u32 off size))
  (let ((v 0))
    (declare (type u32 v))
    (dotimes (i size) (setq v (logior v (ash (dev.video.vga:vga-mem-read *vga* (+ off i)) (* 8 i)))))
    v))

(defun vgacard-window-write (off size v)
  (declare (type u32 off size v))
  (dotimes (i size) (dev.video.vga:vga-mem-write *vga* (+ off i) (ldb (byte 8 (* 8 i)) v)))
  nil)

(defun vgacard-port-p (port)
  (declare (type u32 port))
  (or (and (>= port #x1CE) (<= port #x1D0)) (and (>= port #x3B0) (<= port #x3DF))))

;;; the picture
(defun picture-size ()
  "the picture's size, width + 65536 x height (0 while the VGA has shown nothing)"
  (dev.video.vga:vga-size *vga*))

;; the picture through the presenter: show.lisp defines it again where the presenter is loaded
(declaim (notinline xpsh-show))
(defun xpsh-show () nil)
