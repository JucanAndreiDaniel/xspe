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
;;;; The CommaVid (CV) board carries a 2 KiB image wired at the window's upper
;;;; half, $1800-$1FFF, and 1 KiB of RAM in the lower half. The edge has no
;;;; read/write line, so the board tells a load from a store by the address
;;;; alone, and it splits the RAM into two ports for that: a read port at
;;;; $1000-$13FF and a write port at $1400-$17FF, both reaching the same
;;;; cells [2K6SPECS "Cartridge mirrors"; the accuracy suite's
;;;; cartridge/ram-cv]. A load of the write port takes the access for a store
;;;; and latches the bus residue into the cell, which destroys it: what the
;;;; cell keeps is the last byte driven onto the data lines. The power-on RAM
;;;; content is undefined (a choice, README.md: zeroed here).
;;;;
;;;; A CV image's size names a plain 2 KiB board, and nothing in the image
;;;; tells the two apart, so the mapper tells it: --mapper 1 (main.lisp). The
;;;; boards that switch banks (F8, F6, F4, E0, 3F, ...) are not described yet:
;;;; a size that names one of them is refused, with the name of what would be
;;;; needed (README.md, "What is not described yet").

(in-package :sys.a2600)

(defconstant +cart-base+ #x00100000)

;;; the boards (HORTON's sizes; a plain board's is its size, a CV board's the mapper)
(defconstant +cart-none+ 0)
(defconstant +cart-2k+ 1)
(defconstant +cart-4k+ 2)
(defconstant +cart-cv+ 3)

;;; the mapper the command line told: 0 a plain board by its size, 1 a CommaVid board
(defconstant +mapper-auto+ 0)
(defconstant +mapper-cv+ 1)

;;; the CV board's 1 KiB, split into a read port and a write port
(defconstant +cart-ram-cells+ 1024)
(defconstant +cart-cv-read-lo+ #x1000)     ; the read port, $F000
(defconstant +cart-cv-rom-lo+ #x1800)      ; the ROM, $F800
(defconstant +cart-cv-write-lo+ #x1400)    ; the write port, $F400

(declaim (type (simple-array (unsigned-byte 8) (1024)) *cart-ram*))
(defparameter *cart-ram* (make-array 1024 :element-type '(unsigned-byte 8) :initial-element 0)
  "the CV board's RAM: the power-on content is undefined, zeroed here (README.md)")

(declaim (type u8 *cart-mapper*))
(defparameter *cart-mapper* +mapper-auto+)

(defconstant +cart-2k-size+ 2048)
(defconstant +cart-4k-size+ 4096)

(declaim (type u8 *cart-kind*))
(defparameter *cart-kind* +cart-none+)

(defun cart-power-on ()
  "the slot empty at power on (the machine-boot order, src/sys/ps1's too): the board's kind is
   the image's size, and the size is not kept (cart-kind-by-size tells it again); the CV
   board's RAM is the machine's own and is zeroed"
  (setq *cart-kind* +cart-none+)
  (dotimes (i +cart-ram-cells+)
    (declare (type u16 i))
    (setf (aref *cart-ram* i) 0))
  nil)

(defun cart-kind-by-size (n)
  "the board an image of N bytes is, by its size -> +CART-2K+ or +CART-4K+, or 0 (none of them)"
  (declare (type u64 n))
  (cond ((= n +cart-2k-size+) +cart-2k+)
        ((= n +cart-4k-size+) +cart-4k+)
        (t 0)))

(defun cart-offset (a)
  "the byte at bus address A (13 bits) in the board's image: A11 does not reach a 2 KiB board,
   and a CV board's image is wired at the window's upper half, so A11 is its own chip select"
  (declare (type u16 a))
  (cond ((= *cart-kind* +cart-cv+) (logand a #x07FF))
        ((= *cart-kind* +cart-2k+) (logand a #x07FF))
        (t (logand a #x0FFF))))

(defun cart-ram-cell (a)
  "the CV cell the bus address A reaches: the same cell on both ports"
  (declare (type u16 a))
  (logand a (- +cart-ram-cells+ 1)))

(defun cart-cv-read (a)
  "a CV board's load at A: the read port drives its cell, and the write port takes the access
   for a store and latches the bus residue into the cell (the destructive read)"
  (declare (type u16 a))
  (if (< a +cart-cv-write-lo+)
      (aref *cart-ram* (cart-ram-cell a))            ; the read port: RAM drives the lines
      (let ((cell (cart-ram-cell a)))                ; the write port: a store of the residue
        (declare (type u16 cell))
        (setf (aref *cart-ram* cell) *residue*)
        *residue*)))

(defun cart-cv-write (a v)
  "a CV board's store at A: the read port does nothing, the write port latches the byte"
  (declare (type u16 a) (type u8 v))
  (when (>= a +cart-cv-write-lo+)
    (setf (aref *cart-ram* (cart-ram-cell a)) v))
  nil)

(defun cart-byte (a)
  "the byte the bus address A reads: the ROM's, or a CV board's RAM cell"
  (declare (type u16 a))
  (cond ((= *cart-kind* +cart-none+) 0)
        ((= *cart-kind* +cart-cv+)
         (if (>= a +cart-cv-rom-lo+)
             (mem-read 8 (+ +cart-base+ (cart-offset a)))   ; the ROM's half of the window
             (cart-cv-read a)))                            ; the RAM's half
        (t (mem-read 8 (+ +cart-base+ (cart-offset a))))))

(defun cart-peek (a)
  "the byte at bus address A with no cycle and no effect: a CV write-port peek returns the
   residue without latching it into RAM"
  (declare (type u16 a))
  (cond ((= *cart-kind* +cart-none+) 0)
        ((= *cart-kind* +cart-cv+)
         (cond ((>= a +cart-cv-rom-lo+) (mem-read 8 (+ +cart-base+ (cart-offset a))))
               ((< a +cart-cv-write-lo+) (aref *cart-ram* (cart-ram-cell a)))
               (t *residue*)))
        (t (mem-read 8 (+ +cart-base+ (cart-offset a))))))

(defun cart-write (a v)
  "a write into the window: the board sees the address and has no read/write line; a plain
   board does nothing, and a CV board's write port latches the byte into its cell (the
   bankswitching boards, not described yet, answer here)"
  (declare (type u16 a) (type u8 v))
  (when (= *cart-kind* +cart-cv+) (cart-cv-write a v))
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
                         (if (= *cart-mapper* +mapper-cv+)
                           (setq *cart-kind* +cart-cv+)
                           (setq *cart-kind* (cart-kind-by-size size)))
                       0)))))))))

(defun cart-say ()
  "the cartridge's line: its board and its entry point"
  (cond ((= *cart-kind* +cart-2k+)
         (say 1 "cart: 2 KiB board, the image at $1000 and $1800, entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-4k+)
         (say 1 "cart: 4 KiB board, the image at $1000, entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-cv+)
         (say 1 "cart: CommaVid board, the image at $1800 with 1 KiB of RAM, entry "
               (hex (cart-entry) 4)))
        (t (say 1 "cart: no cartridge")))
  nil)
