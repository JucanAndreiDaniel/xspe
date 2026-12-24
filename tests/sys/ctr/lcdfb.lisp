;;;; lcdfb.lisp - the LCDs' frame buffers as GSP gives them (ctr_lcd_fb): virtual addresses, shown at a vblank.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A program (libctru's gfx) gives SetBufferSwap the frame buffers' virtual
;;;; addresses in the linear heap (#x14000000 up). Each screen's frame buffer
;;;; holds a few pixels of our own, in RGB8 (the top) and RGBA8 (the bottom);
;;;; the vblank's picture must show them where gpulcd.lisp's layout says
;;;; (portrait rows, the top screen above the bottom one, centred).

(in-package :sys.ctr)

(defun put-rgb8 (va stride x y rgb)
  (let ((a (+ va (* x stride) (* (- 239 y) 3))))
    (wr8 a (ldb (byte 8 0) rgb)) (wr8 (+ a 1) (ldb (byte 8 8) rgb)) (wr8 (+ a 2) (ldb (byte 8 16) rgb))))

(defun put-rgba8 (va stride x y rgba)
  (wr32 (+ va (* x stride) (* (- 239 y) 4)) rgba))

(mem-set-mode 0)
(fc-alloc-linear #x14000000 #x200000)
;; the top screen: RGB8, 240 x 3 bytes a row, at the heap's start; the bottom: RGBA8 at #x14100000
(put-rgb8 #x14000000 720 0 0 #x0000FF)
(put-rgb8 #x14000000 720 399 239 #x00FF00)
(put-rgb8 #x14000000 720 200 100 #xFF8040)
(put-rgba8 #x14100000 960 0 0 #xFF0000FF)
(put-rgba8 #x14100000 960 319 239 #x00FF00FF)
(ctr-lcd-set-fb 0 #x14000000 0 720 1)
(ctr-lcd-set-fb 1 #x14100000 0 960 0)
(ctr-gpu-vblank)

(format t "top frame buffer at ~8,'0X, bottom at ~8,'0X, shown ~D~%" (aref *lcd* 0) (aref *lcd* 4) present::*shown*)
(dolist (p '((0 0) (399 239) (200 100) (1 1) (40 240) (359 479) (0 240)))
  (format t "picture (~D,~D) ~8,'0X~%" (first p) (second p) (aref present::*picture* (+ (first p) (* 400 (second p))))))

;; gpu-ext-transfer: transfer-in/out are in 8-byte units; bits 29..31 wrap at 32 bits [3DBREW]
(wr32 #x14000000 #xCAFEBABE)
(wr32 #x14010000 0)
(ctr-gpu-io-write32 #x1EF00C00 (logior #x20000000 (ash #x20000000 -3)))
(ctr-gpu-io-write32 #x1EF00C04 (logior #x20000000 (ash #x20010000 -3)))
(ctr-gpu-io-write32 #x1EF00C10 8)       ; bit 3: texture copy
(ctr-gpu-io-write32 #x1EF00C20 16)      ; 16 bytes
(ctr-gpu-io-write32 #x1EF00C24 0)
(ctr-gpu-io-write32 #x1EF00C28 0)
(ctr-gpu-io-write32 #x1EF00C18 1)       ; trigger
(format t "transfer wrap32 ~8,'0X~%" (rd32 #x14010000))
