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
(defconstant +cart-cv-read-lo+ #x1000)     ; the read port, $F000
(defconstant +cart-cv-rom-lo+ #x1800)      ; the ROM, $F800
(defconstant +cart-cv-write-lo+ #x1400)    ; the write port, $F400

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

(defun cart-offset (a)
  "the byte at bus address A (13 bits) in the board's image: A11 does not reach a 2 KiB board,
   and a CV board's image is wired at the window's upper half, so A11 is its own chip select"
  (declare (type u16 a))
  (cond ((= *cart-kind* +cart-cv+) (logand a #x07FF))
        ((= *cart-kind* +cart-2k+) (logand a #x07FF))
        ((or (= *cart-kind* +cart-f8+) (= *cart-kind* +cart-f6+)
             (= *cart-kind* +cart-f4+) (= *cart-kind* +cart-fa+)
             (= *cart-kind* +cart-fe+))
         (+ (ash (the u32 *cart-bank*) 12) (logand a #x0FFF)))
        ((= *cart-kind* +cart-e0+)
         (let ((slot (logand (ash a -10) 3)))
           (declare (type u8 slot))
           (+ (ash (the u32 (aref *cart-slot* slot)) 10) (logand a #x03FF))))
        ((= *cart-kind* +cart-3f+)
         (if (< a #x1800)
             (+ (ash (the u32 *cart-bank*) 11) (logand a #x07FF))
             (+ (- *cart-size* 2048) (logand a #x07FF))))
        ((= *cart-kind* +cart-e7+)
         (if (< a #x1800)
             (+ (ash (the u32 *cart-bank*) 11) (logand a #x07FF))
             (+ (- *cart-size* 2048) (logand a #x07FF))))
        (t (logand a #x0FFF))))

(defun cart-hotspot (a v)
  "update bank state on a cartridge window access at A (13 bits) with bus data V"
  (declare (type u16 a) (type u8 v))
  (cond ((= *cart-kind* +cart-f8+)
         (when (or (= a #x1FF8) (= a #x1FF9))
           (setq *cart-bank* (wrap 8 (- a #x1FF8)))))
        ((= *cart-kind* +cart-f6+)
         (when (and (>= a #x1FF6) (<= a #x1FF9))
           (setq *cart-bank* (wrap 8 (- a #x1FF6)))))
        ((= *cart-kind* +cart-f4+)
         (when (and (>= a #x1FF4) (<= a #x1FFB))
           (setq *cart-bank* (wrap 8 (- a #x1FF4)))))
        ((= *cart-kind* +cart-fa+)
         (when (and (>= a #x1FF8) (<= a #x1FFA) (logbitp 0 v))
           (setq *cart-bank* (wrap 8 (- a #x1FF8)))))
        ((= *cart-kind* +cart-e0+)
         (cond ((and (>= a #x1FE0) (<= a #x1FE7))
                (setf (aref *cart-slot* 0) (wrap 8 (- a #x1FE0))))
               ((and (>= a #x1FE8) (<= a #x1FEF))
                (setf (aref *cart-slot* 1) (wrap 8 (- a #x1FE8))))
               ((and (>= a #x1FF0) (<= a #x1FF7))
                (setf (aref *cart-slot* 2) (wrap 8 (- a #x1FF0))))))
        ((= *cart-kind* +cart-e7+)
         (cond ((and (>= a #x1FE0) (<= a #x1FE7))
                (setq *cart-bank* (wrap 8 (- a #x1FE0))))
               ((and (>= a #x1FE8) (<= a #x1FEB))
                (setq *cart-ram-bank* (wrap 8 (- a #x1FE8)))))))
  nil)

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

(defun cart-ram-cell (a)
  "the CV cell the bus address A reaches: the same cell on both ports (1 KiB)"
  (declare (type u16 a))
  (logand a #x03FF))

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
  "the byte the bus address A reads: handles hotspots, on-cart RAM, and banked ROM"
  (declare (type u16 a))
  (let ((pre (if (= *cart-kind* +cart-fa+) (mem-read 8 (+ +cart-base+ (cart-offset a))) 0)))
    (declare (type u8 pre))
    (cart-hotspot a pre))
  (cond ((= *cart-kind* +cart-none+) 0)
        ((= *cart-kind* +cart-cv+)
         (if (>= a +cart-cv-rom-lo+)
             (mem-read 8 (+ +cart-base+ (cart-offset a)))
             (cart-cv-read a)))
        ((and (= *cart-sc* 1) (< a #x1100))
         (if (< a #x1080)
             (progn (setf (aref *cart-ram* (logand a #x7F)) *residue*) *residue*)
             (aref *cart-ram* (logand a #x7F))))
        ((and (= *cart-kind* +cart-fa+) (< a #x1200))
         (if (< a #x1100)
             (progn (setf (aref *cart-ram* (logand a #xFF)) *residue*) *residue*)
             (aref *cart-ram* (logand a #xFF))))
        ((and (= *cart-kind* +cart-e7+) (= *cart-bank* 7) (< a #x1800))
         (if (< a #x1400)
             (progn (setf (aref *cart-ram* (logand a #x03FF)) *residue*) *residue*)
             (aref *cart-ram* (logand a #x03FF))))
        ((and (= *cart-kind* +cart-e7+) (>= a #x1800) (< a #x1A00))
         (let ((cell (+ 1024 (ash (the u16 *cart-ram-bank*) 8) (logand a #xFF))))
           (declare (type u16 cell))
           (if (< a #x1900)
               (progn (setf (aref *cart-ram* cell) *residue*) *residue*)
               (aref *cart-ram* cell))))
        (t (mem-read 8 (+ +cart-base+ (cart-offset a))))))

(defun cart-peek (a)
  "the byte at bus address A with no cycle and no effect"
  (declare (type u16 a))
  (cond ((= *cart-kind* +cart-none+) 0)
        ((= *cart-kind* +cart-cv+)
         (cond ((>= a +cart-cv-rom-lo+) (mem-read 8 (+ +cart-base+ (cart-offset a))))
               ((< a +cart-cv-write-lo+) (aref *cart-ram* (cart-ram-cell a)))
               (t *residue*)))
        ((and (= *cart-sc* 1) (< a #x1100))
         (if (< a #x1080) *residue* (aref *cart-ram* (logand a #x7F))))
        ((and (= *cart-kind* +cart-fa+) (< a #x1200))
         (if (< a #x1100) *residue* (aref *cart-ram* (logand a #xFF))))
        ((and (= *cart-kind* +cart-e7+) (= *cart-bank* 7) (< a #x1800))
         (if (< a #x1400) *residue* (aref *cart-ram* (logand a #x03FF))))
        ((and (= *cart-kind* +cart-e7+) (>= a #x1800) (< a #x1A00))
         (if (< a #x1900) *residue*
             (aref *cart-ram* (+ 1024 (ash (the u16 *cart-ram-bank*) 8) (logand a #xFF)))))
        (t (mem-read 8 (+ +cart-base+ (cart-offset a))))))

(defun cart-write (a v)
  "a write into the window: triggers hotspots and latches on-cart RAM write ports"
  (declare (type u16 a) (type u8 v))
  (cart-hotspot a v)
  (cond ((= *cart-kind* +cart-cv+) (cart-cv-write a v))
        ((and (= *cart-sc* 1) (< a #x1080))
         (setf (aref *cart-ram* (logand a #x7F)) v))
        ((and (= *cart-kind* +cart-fa+) (< a #x1100))
         (setf (aref *cart-ram* (logand a #xFF)) v))
        ((and (= *cart-kind* +cart-e7+) (= *cart-bank* 7) (< a #x1400))
         (setf (aref *cart-ram* (logand a #x03FF)) v))
        ((and (= *cart-kind* +cart-e7+) (>= a #x1800) (< a #x1900))
         (setf (aref *cart-ram* (+ 1024 (ash (the u16 *cart-ram-bank*) 8) (logand a #xFF))) v)))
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
  (let* ((name (stage-alloc 4096)) (len (host-arg i name 4000)) (h (if (< len 0) -1 (host-file-open name len))))
    (if (< h 0)
        (progn (say 0 "cart: cannot open the cartridge image") fmt-e-io)
        (let ((size (host-file-size h)))
          (cond ((< size 0)
                 (host-file-close h)
                 (say 0 "cart: cannot read the cartridge image's size")
                 fmt-e-io)
                ((or (> size +cart-max-size+) (= (cart-mapper-kind *cart-mapper* size) 0))
                 (host-file-close h)
                 (say 0 "cart: the image is " (udec size) " bytes: unsupported size or mapper (src/sys/a2600/README.md)")
                 fmt-e-unsupported)
                (t
                 (let ((n (host-file-read h 0 +cart-base+ (wrap 32 size))))
                   (host-file-close h)
                   (if (< n size)
                       fmt-e-io
                       (let ((kind (cart-mapper-kind *cart-mapper* size)))
                         (declare (type u8 kind))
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
                         0)))))))))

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
