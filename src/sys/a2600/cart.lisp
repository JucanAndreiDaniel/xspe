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

;;; the boards (HORTON's sizes; a plain or standard-hotspot board's is its size, ambiguous
;;; boards are selected by --mapper)
(defconstant +cart-none+ 0)
(defconstant +cart-2k+ 1)
(defconstant +cart-4k+ 2)
(defconstant +cart-cv+ 3)
(defconstant +cart-f8+ 4)
(defconstant +cart-f6+ 5)
(defconstant +cart-f4+ 6)
(defconstant +cart-fa+ 7)
(defconstant +cart-e0+ 8)
(defconstant +cart-3f+ 9)
(defconstant +cart-e7+ 10)
(defconstant +cart-fe+ 11)

;;; the mapper the command line told: 0 auto by size, 1 CV, 2 F8, 3 F6, 4 F4, 5 FA, 6 E0, 7 3F, 8 E7, 9 FE
(defconstant +mapper-auto+ 0)
(defconstant +mapper-cv+ 1)
(defconstant +mapper-f8+ 2)
(defconstant +mapper-f6+ 3)
(defconstant +mapper-f4+ 4)
(defconstant +mapper-fa+ 5)
(defconstant +mapper-e0+ 6)
(defconstant +mapper-3f+ 7)
(defconstant +mapper-e7+ 8)
(defconstant +mapper-fe+ 9)

;;; cartridge RAM: 2 KiB covers CV (1 KiB), SuperChip (128 B), FA (256 B), and E7 (2 KiB)
(defconstant +cart-ram-cells+ 2048)

(declaim (type (simple-array (unsigned-byte 8) (2048)) *cart-ram*))
(defparameter *cart-ram* (make-array 2048 :element-type '(unsigned-byte 8) :initial-element 0)
  "the cartridge board's RAM: zeroed at power on (README.md)")

(declaim (type u8 *cart-mapper* *cart-kind* *cart-sc* *cart-bank* *cart-ram-bank* *cart-fe-arm* *cart-3f-arm* *cart-3f-val*))
(declaim (type u32 *cart-size*))
(declaim (type (simple-array (unsigned-byte 8) (4)) *cart-slot*))
(defparameter *cart-mapper* +mapper-auto+)
(defparameter *cart-kind* +cart-none+)
(defparameter *cart-sc* 0)                 ; 1 when SuperChip 128 B RAM is active (F8SC/F6SC/F4SC)
(defparameter *cart-bank* 0)               ; active 4 KiB or 2 KiB bank
(defparameter *cart-ram-bank* 0)           ; E7 256 B RAM bank (0..3)
(defparameter *cart-fe-arm* 0)             ; FE: 1 when the previous cycle accessed $01FE
(defparameter *cart-3f-arm* 0)             ; 3F: 1 when armed by an access below $0040
(defparameter *cart-3f-val* 0)             ; 3F: last bus byte seen while A12=0
(defparameter *cart-size* 0)               ; loaded image size in bytes
(defparameter *cart-slot* (make-array 4 :element-type '(unsigned-byte 8) :initial-element 0)
  "E0 1 KiB slice indices for slots 0..3")

(defconstant +cart-2k-size+ 2048)
(defconstant +cart-4k-size+ 4096)
(defconstant +cart-8k-size+ 8192)
(defconstant +cart-12k-size+ 12288)
(defconstant +cart-16k-size+ 16384)
(defconstant +cart-32k-size+ 32768)
(defconstant +cart-max-size+ 65536)

(defun cart-power-on ()
  "the slot empty at power on (the machine-boot order, src/sys/ps1's too): the board's kind is
   the image's size, and the cartridge RAM is zeroed"
  (setq *cart-kind* +cart-none+ *cart-sc* 0 *cart-bank* 0 *cart-ram-bank* 0
        *cart-fe-arm* 0 *cart-3f-arm* 0 *cart-3f-val* 0 *cart-size* 0)
  (setf (aref *cart-slot* 0) 0 (aref *cart-slot* 1) 0
        (aref *cart-slot* 2) 0 (aref *cart-slot* 3) 7)
  (dotimes (i +cart-ram-cells+)
    (declare (type u16 i))
    (setf (aref *cart-ram* i) 0))
  nil)

(defun cart-kind-by-size (n)
  "the default board for an image of N bytes -> board kind, or 0 if unsupported"
  (declare (type u64 n))
  (cond ((= n +cart-2k-size+) +cart-2k+)
        ((= n +cart-4k-size+) +cart-4k+)
        ((= n +cart-8k-size+) +cart-f8+)
        ((= n +cart-12k-size+) +cart-fa+)
        ((= n +cart-16k-size+) +cart-f6+)
        ((= n +cart-32k-size+) +cart-f4+)
        (t 0)))

(defun cart-detect-sc (size)
  "1 when every 4 KiB bank of a SIZE-byte image starts with 256 identical $00 or $FF bytes
   (SuperChip RAM window at $1000-$10FF)"
  (declare (type u32 size))
  (if (or (< size 8192) (/= (logand size #x0FFF) 0))
      0
      (let ((banks (ash size -12))
            (b0 (mem-read 8 +cart-base+))
            (ok 1))
        (declare (type u32 banks) (type u8 b0 ok))
        (dotimes (bk banks)
          (declare (type u32 bk))
          (when (= ok 1)
            (let ((base (+ +cart-base+ (ash bk 12))))
              (declare (type u32 base))
              (dotimes (i 256)
                (declare (type u32 i))
                (when (/= (mem-read 8 (+ base i)) b0)
                  (setq ok 0))))))
        ok)))

(defun cart-fa-select (bank v)
  "FA switches only with bit 0 of the data bus set"
  (declare (type u8 bank v))
  (when (logbitp 0 v) (setq *cart-bank* bank))
  nil)

;; the bank switches: an access to one of these addresses of the window selects the bank by the address
(defbusmap cart-hot (:bits 13 :sizes (8) :open #xFF)
  (f8      #x1FF8 2 :when (= *cart-kind* +cart-f8+)
           :write (setq *cart-bank* off))
  (f6      #x1FF6 4 :when (= *cart-kind* +cart-f6+)
           :write (setq *cart-bank* off))
  (f4      #x1FF4 8 :when (= *cart-kind* +cart-f4+)
           :write (setq *cart-bank* off))
  (fa      #x1FF8 3 :when (= *cart-kind* +cart-fa+)
           :write (cart-fa-select off v))
  (e0-low  #x1FE0 8 :when (= *cart-kind* +cart-e0+)
           :write (setf (aref *cart-slot* 0) off))
  (e0-mid  #x1FE8 8 :when (= *cart-kind* +cart-e0+)
           :write (setf (aref *cart-slot* 1) off))
  (e0-high #x1FF0 8 :when (= *cart-kind* +cart-e0+)
           :write (setf (aref *cart-slot* 2) off))
  (e7-bank #x1FE0 8 :when (= *cart-kind* +cart-e7+)
           :write (setq *cart-bank* off))
  (e7-ram  #x1FE8 4 :when (= *cart-kind* +cart-e7+)
           :write (setq *cart-ram-bank* off)))

(defun cart-snoop-bus (a v is-write)
  "snoop every bus cycle for boards that watch the bus (3F accesses below $40, FE stack at $01FE)"
  (declare (type u16 a) (type u8 v is-write) (ignore is-write))
  (cond ((= *cart-kind* +cart-3f+)
         (if (not (logbitp 12 a))
             (progn
               (when (< a #x0040) (setq *cart-3f-arm* 1))
               (when (= *cart-3f-arm* 1) (setq *cart-3f-val* v)))
             (when (= *cart-3f-arm* 1)
               (setq *cart-3f-arm* 0)
               (let ((nbanks (ash *cart-size* -11)))
                 (declare (type u32 nbanks))
                 (when (> nbanks 0)
                   (setq *cart-bank* (wrap 8 (mod *cart-3f-val* nbanks))))))))
        ((= *cart-kind* +cart-fe+)
         (when (= *cart-fe-arm* 1)
           (setq *cart-fe-arm* 0
                 *cart-bank* (if (logbitp 5 v) 0 1)))
         (when (= (logand a #x1FFF) #x01FE)
           (setq *cart-fe-arm* 1))))
  nil)

;;; ---- the boards' windows -------------------------------------------------------------------------------

(defun cart-latch (cell)
  "a load from a write port: the board takes it for a store and latches the bus residue into the cell"
  (declare (type u16 cell))
  (setf (aref *cart-ram* cell) *residue*)
  *residue*)

(defbusmap cart (:bits 13 :sizes (8) :open 0 :peek ((8 cart-peek)))
  ;; the RAM: a port that reads its cells and one that stores into them, told apart by the address alone
  (cv-cells   #x1000 #x0400 :value (aref *cart-ram* off) :access :ro :when (= *cart-kind* +cart-cv+))
  (cv-store   #x1400 #x0400 :value (aref *cart-ram* off) :read (cart-latch off) :peek (values *residue*)
              :when (= *cart-kind* +cart-cv+))
  (sc-store   #x1000 #x0080 :value (aref *cart-ram* off) :read (cart-latch off) :peek (values *residue*)
              :when (= *cart-sc* 1))
  (sc-cells   #x1080 #x0080 :value (aref *cart-ram* off) :access :ro :when (= *cart-sc* 1))
  (fa-store   #x1000 #x0100 :value (aref *cart-ram* off) :read (cart-latch off) :peek (values *residue*)
              :when (= *cart-kind* +cart-fa+))
  (fa-cells   #x1100 #x0100 :value (aref *cart-ram* off) :access :ro :when (= *cart-kind* +cart-fa+))
  ;; E7: 1 KiB in the place of the ROM's bank 7, and one of four pages of 256 bytes above it
  (e7-store   #x1000 #x0400 :value (aref *cart-ram* off) :read (cart-latch off) :peek (values *residue*)
              :when (and (= *cart-kind* +cart-e7+) (= *cart-bank* 7)))
  (e7-cells   #x1400 #x0400 :value (aref *cart-ram* off) :access :ro
              :when (and (= *cart-kind* +cart-e7+) (= *cart-bank* 7)))
  (page-store #x1800 #x0100 :value (aref *cart-ram* (+ 1024 (* *cart-ram-bank* 256) off))
              :read (cart-latch (+ 1024 (* *cart-ram-bank* 256) off)) :peek (values *residue*)
              :when (= *cart-kind* +cart-e7+))
  (page-cells #x1900 #x0100 :value (aref *cart-ram* (+ 1024 (* *cart-ram-bank* 256) off)) :access :ro
              :when (= *cart-kind* +cart-e7+))
  ;; the ROM: A11 does not reach a board of 2 KiB (a CV's image is wired at the window's upper half)
  (rom-2k     #x1000 #x1000 :rom +cart-base+ :mirror #x800
              :when (or (= *cart-kind* +cart-2k+) (= *cart-kind* +cart-cv+)))
  (rom-4k     #x1000 #x1000 :rom +cart-base+ :when (= *cart-kind* +cart-4k+))
  (rom-slot   #x1000 #x0400 :count 4 :rom +cart-base+ :from (* (aref *cart-slot* i) #x400)
              :when (= *cart-kind* +cart-e0+))
  (rom-half   #x1000 #x0800 :rom +cart-base+ :from (* *cart-bank* #x800)
              :when (or (= *cart-kind* +cart-3f+) (= *cart-kind* +cart-e7+)))
  (rom-last   #x1800 #x0800 :rom +cart-base+ :from (- *cart-size* #x800)
              :when (or (= *cart-kind* +cart-3f+) (= *cart-kind* +cart-e7+)))
  ;; F8, F6, F4, FA and FE switch the whole window
  (rom-bank   #x1000 #x1000 :rom +cart-base+ :from (* *cart-bank* #x1000) :when (/= *cart-kind* +cart-none+)))

(defun cart-byte (a)
  "the byte the bus address A reads: the bank switches see the access first, FA's with the byte of the bank before"
  (declare (type u16 a))
  (cart-hot-write8 a (if (= *cart-kind* +cart-fa+) (cart-peek a) 0))
  (cart-read8 a))

(defun cart-write (a v)
  "a write into the window: the bank switches first, then the RAM's write ports"
  (declare (type u16 a) (type u8 v))
  (cart-hot-write8 a v)
  (cart-write8 a v)
  nil)

(defun cart-entry ()
  "the reset vector the board's last bytes but three hold, as the CPU takes it"
  (logior (cart-peek #x1FFC) (ash (cart-peek #x1FFD) 8)))

(defun cart-mapper-kind (m size)
  "resolve --mapper M and image SIZE to a board kind (0 if unsupported)"
  (declare (type u8 m) (type u64 size))
  (cond ((= m +mapper-cv+) +cart-cv+)
        ((= m +mapper-f8+) +cart-f8+)
        ((= m +mapper-f6+) +cart-f6+)
        ((= m +mapper-f4+) +cart-f4+)
        ((= m +mapper-fa+) +cart-fa+)
        ((= m +mapper-e0+) +cart-e0+)
        ((= m +mapper-3f+) +cart-3f+)
        ((= m +mapper-e7+) +cart-e7+)
        ((= m +mapper-fe+) +cart-fe+)
        (t (cart-kind-by-size size))))

(defun cart-load (i)
  "the cartridge image named by command-line argument I into the machine's board -> 0, or an
   error (said)"
  (declare (type u32 i))
  (arg-file-load (size i +cart-base+ 1 +cart-max-size+) "cart" "the cartridge image"
    (let ((kind (cart-mapper-kind *cart-mapper* size)))
      (declare (type u8 kind))
      (if (= kind 0)
          (progn (say 0 "cart: the image is " (udec size) " bytes, which no board of --mapper " (udec *cart-mapper*)
                      " takes (src/sys/a2600/README.md)")
                 fmt-e-unsupported)
          (progn
            (setq *cart-kind* kind
                  *cart-size* (wrap 32 size)
                  *cart-bank* 0
                  *cart-ram-bank* 0
                  *cart-fe-arm* 0
                  *cart-sc* (if (or (= kind +cart-f8+) (= kind +cart-f6+) (= kind +cart-f4+))
                                (cart-detect-sc (wrap 32 size))
                                0))
            (setf (aref *cart-slot* 0) 0 (aref *cart-slot* 1) 0
                  (aref *cart-slot* 2) 0 (aref *cart-slot* 3) 7)
            0)))))

(defun cart-say ()
  "the cartridge's line: its board and its entry point"
  (cond ((= *cart-kind* +cart-2k+)
         (say 1 "cart: 2 KiB board, entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-4k+)
         (say 1 "cart: 4 KiB board, entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-cv+)
         (say 1 "cart: CommaVid board (2 KiB ROM + 1 KiB RAM), entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-f8+)
         (if (= *cart-sc* 1)
             (say 1 "cart: F8SC board (8 KiB + 128 B RAM), entry " (hex (cart-entry) 4))
             (say 1 "cart: F8 board (8 KiB), entry " (hex (cart-entry) 4))))
        ((= *cart-kind* +cart-f6+)
         (if (= *cart-sc* 1)
             (say 1 "cart: F6SC board (16 KiB + 128 B RAM), entry " (hex (cart-entry) 4))
             (say 1 "cart: F6 board (16 KiB), entry " (hex (cart-entry) 4))))
        ((= *cart-kind* +cart-f4+)
         (if (= *cart-sc* 1)
             (say 1 "cart: F4SC board (32 KiB + 128 B RAM), entry " (hex (cart-entry) 4))
             (say 1 "cart: F4 board (32 KiB), entry " (hex (cart-entry) 4))))
        ((= *cart-kind* +cart-fa+)
         (say 1 "cart: FA board (CBS RAM Plus), entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-e0+)
         (say 1 "cart: E0 board (Parker Bros), entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-3f+)
         (say 1 "cart: 3F board (Tigervision), entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-e7+)
         (say 1 "cart: E7 board (M-Network), entry " (hex (cart-entry) 4)))
        ((= *cart-kind* +cart-fe+)
         (say 1 "cart: FE board (Activision), entry " (hex (cart-entry) 4)))
        (t (say 1 "cart: no cartridge")))
  nil)
