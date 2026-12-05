;;;; cart.lisp - the cartridge: a 2 KiB or a 4 KiB board, its window and its reset vector.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The cartridge slot has 24 pins: A0 to A12, D0 to D7, power, ground and
;;;; one pin tied to ground. It has no read/write line and no clock, and A12
;;;; is its chip select [VCSFACTS bus.md; 2K6SPECS "Cartridge slot"]. The
;;;; window is $1000 to $1FFF:
;;;;
;;;;   4 KiB  A0 to A11 reach the ROM: the image is the whole window.
;;;;   2 KiB  A11 does not reach the ROM, so the image answers twice: at
;;;;          $1000-$17FF and again at $1800-$1FFF [2K6SPECS "Cartridge
;;;;          mirrors"; HORTON].
;;;;
;;;; The image goes to the core's guest memory at +CART-BASE+, outside the
;;;; 6507's 13-bit space, so a save state holds it with the rest of guest
;;;; memory (docs/run.md). A save state also holds the board's kind: the
;;;; image's size is its wiring, not data of it [HORTON].
;;;;
;;;; The boards that switch banks (F8, F6, F4, E0, 3F, ...) are not described
;;;; yet: a size that names one of them is refused, with the name of what
;;;; would be needed (README.md, "What is not described yet").

(in-package :sys.a2600)

(defconstant +cart-base+ #x00100000)

;;; the boards, told apart by the image's size (HORTON's sizes)
(defconstant +cart-none+ 0)
(defconstant +cart-2k+ 1)
(defconstant +cart-4k+ 2)

(defconstant +cart-2k-size+ 2048)
(defconstant +cart-4k-size+ 4096)

(declaim (type u8 *cart-kind*))
(defparameter *cart-kind* +cart-none+)

(defun cart-power-on ()
  "the slot empty at power on (the machine-boot order, src/sys/ps1's too): the board's kind is
   the image's size, and the size is not kept (cart-kind-by-size tells it again)"
  (setq *cart-kind* +cart-none+)
  nil)

(defun cart-kind-by-size (n)
  "the board an image of N bytes is, by its size -> +CART-2K+ or +CART-4K+, or 0 (none of them)"
  (declare (type u64 n))
  (cond ((= n +cart-2k-size+) +cart-2k+)
        ((= n +cart-4k-size+) +cart-4k+)
        (t 0)))

(defun cart-offset (a)
  "the byte at bus address A (13 bits) in the board's image: A11 does not reach a 2 KiB board"
  (declare (type u16 a))
  (if (= *cart-kind* +cart-2k+) (logand a #x07FF) (logand a #x0FFF)))

(defun cart-byte (a)
  "the ROM byte the bus address A reads"
  (declare (type u16 a))
  (if (= *cart-kind* +cart-none+) 0
      (mem-read 8 (+ +cart-base+ (cart-offset a)))))

(defun cart-write (a v)
  "a write into the window: the board sees the address, and has no read/write line; a 2 KiB or
   4 KiB board does nothing (the bankswitching boards, not described yet, answer here)"
  (declare (type u16 a) (type u8 v) (ignore a v))
  nil)

(defun cart-entry ()
  "the reset vector the board's last bytes but three hold, as the CPU takes it"
  (logior (cart-byte #x1FFC) (ash (cart-byte #x1FFD) 8)))

(defun cart-load (i)
  "the cartridge image named by command-line argument I into the machine's board -> 0, or an
   error (said): the size names a board that is not described yet"
  (declare (type u32 i))
  (let* ((name (stage-alloc 4096)) (len (host-arg i name 4000)) (h (if (< len 0) -1 (host-file-open name len))))
    (if (< h 0)
        (progn (say 0 "cart: cannot open the cartridge image") fmt-e-io)
        (let ((size (host-file-size h)))
          (cond ((< size 0)
                 (host-file-close h)
                 (say 0 "cart: cannot read the cartridge image's size")
                 fmt-e-io)
                ((= (cart-kind-by-size size) 0)
                 (host-file-close h)
                 (say 0 "cart: the image is " (udec size) " bytes: only 2 KiB and 4 KiB boards are "
                      "described, the bankswitching boards are not (src/sys/a2600/README.md)")
                 fmt-e-unsupported)
                (t
                 (let ((n (host-file-read h 0 +cart-base+ (wrap 32 size))))
                   (host-file-close h)
                   (if (< n size)
                       fmt-e-io
                       (progn
                         (setq *cart-kind* (cart-kind-by-size size))
                         0)))))))))

(defun cart-say ()
  "the cartridge's line: its board and its entry point"
  (cond ((= *cart-kind* +cart-2k+)
         (say 1 "cart: 2 KiB board, the image at $1000 and $1800, entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-4k+)
         (say 1 "cart: 4 KiB board, the image at $1000, entry " (hex (cart-entry) 4)))
        (t (say 1 "cart: no cartridge")))
  nil)
