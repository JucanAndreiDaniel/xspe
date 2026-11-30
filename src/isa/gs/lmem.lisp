;;;; lmem.lisp - the GS's local memory: pages, blocks, columns, the swizzled pixel layouts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [GSUM] "Local Memory": the 4 MiB are 512 pages of 8 KiB, a page 32
;;;; blocks of 256 bytes, a block 4 columns of 64 bytes. A buffer starts
;;;; at a block (BP, in units of 64 words) and is BW * 64 pixels wide; a
;;;; pixel's address depends on its format:
;;;;
;;;;   format             page (pixels)  block (pixels)  blocks in a page
;;;;   PSMCT32/24, Z32/24    64 x 32        8 x 8           8 x 4
;;;;   PSMCT16/16S, Z16/16S  64 x 64       16 x 8           4 x 8
;;;;   PSMT8                128 x 64       16 x 16          8 x 4
;;;;   PSMT4                128 x 128      32 x 16          4 x 8
;;;;
;;;; block = (BP + 32 (page row * pages across + page column) + the block's
;;;; number in its page) xor (#x18 for the Z formats), modulo 16384; the
;;;; pixel's place in its block is the column layout. The block numbers
;;;; and column layouts are the GS manual's tables; here they are written
;;;; as the bit interleavings that produce them (bit i of a result taken
;;;; from a bit of x or y), each checked against PCSX2's tables [PCSX2]
;;;; (pcsx2/GS/GSTables.cpp blockTable*, columnTable*, and the Z formats'
;;;; xor #x18 of GSLocalMemory.h swizzle32Z) for every position.
;;;; PSMT8H, PSMT4HL and PSMT4HH keep their texels in bits 24-31, 24-27,
;;;; 28-31 of a PSMCT32 layout; PSMCT24 and PSMZ24 the low 24 bits of one.
;;;; Words are little-endian, as the EE sees transferred data.

(in-package :isa.gs)

(defmacro b@ (v i) `(ldb (byte 1 ,i) ,v))

;; the block numbers within a page
(defmacro gs-blk32 (bx by)                  ; 8 x 4 blocks (PSMCT32, PSMT8)
  `(logior (b@ ,bx 0) (ash (b@ ,by 0) 1) (ash (b@ ,bx 1) 2) (ash (b@ ,by 1) 3) (ash (b@ ,bx 2) 4)))
(defmacro gs-blk16 (bx by)                  ; 4 x 8 blocks (PSMCT16, PSMT4)
  `(logior (b@ ,by 0) (ash (b@ ,bx 0) 1) (ash (b@ ,by 1) 2) (ash (b@ ,bx 1) 3) (ash (b@ ,by 2) 4)))
(defmacro gs-blk16s (bx by)                 ; 4 x 8 blocks (PSMCT16S)
  `(logior (b@ ,by 0) (ash (b@ ,bx 0) 1) (ash (b@ ,by 2) 2) (ash (b@ ,by 1) 3) (ash (b@ ,bx 1) 4)))

;; the place of pixel (x, y) within its block: a word (32), halfword (16), byte (8), nibble (4)
(defmacro gs-col32 (x y)
  `(logior (b@ ,x 0) (ash (b@ ,y 0) 1) (ash (b@ ,x 1) 2) (ash (b@ ,x 2) 3) (ash (b@ ,y 1) 4) (ash (b@ ,y 2) 5)))
(defmacro gs-col16 (x y)
  `(logior (b@ ,x 3) (ash (b@ ,x 0) 1) (ash (b@ ,y 0) 2) (ash (b@ ,x 1) 3) (ash (b@ ,x 2) 4)
           (ash (b@ ,y 1) 5) (ash (b@ ,y 2) 6)))
(defmacro gs-col8 (x y)                     ; x 0..15, y 0..15: 4 columns of 16 x 4
  `(let ((c (ldb (byte 2 2) ,y)) (r (ldb (byte 2 0) ,y)))
     (logior (ash c 6) (ash (b@ ,x 0) 2) (ash (b@ ,x 1) 4)
             (ash (logxor (b@ ,x 2) (ash r -1) (logand c 1)) 5)
             (ash (b@ ,x 3) 1) (ash (logand r 1) 3) (ash r -1))))
(defmacro gs-col4 (x y)                     ; x 0..31, y 0..15: 4 columns of 32 x 4
  `(let ((c (ldb (byte 2 2) ,y)) (r (ldb (byte 2 0) ,y)))
     (logior (ash c 7) (ash (b@ ,x 0) 3) (ash (b@ ,x 1) 5)
             (ash (logxor (b@ ,x 2) (ash r -1) (logand c 1)) 6)
             (ash (b@ ,x 3) 1) (ash (b@ ,x 4) 2) (ash (logand r 1) 4) (ash r -1))))

(defun gs-addr32 (bp bw x y z)
  "the word of pixel (X, Y) of a 32-bit buffer at block BP, BW * 64 wide (Z 1: a Z format)"
  (declare (type (unsigned-byte 32) bp bw x y) (type (unsigned-byte 1) z))
  (let* ((page (+ (* (ldb (byte 6 5) y) bw) (ldb (byte 6 6) x)))
         (block (logand (logxor (+ bp (* 32 page) (gs-blk32 (ldb (byte 3 3) x) (ldb (byte 2 3) y))) (* z #x18))
                        #x3FFF)))
    (+ (* block 64) (gs-col32 (ldb (byte 3 0) x) (ldb (byte 3 0) y)))))

(defun gs-addr16 (bp bw x y s z)
  "the halfword of pixel (X, Y) of a 16-bit buffer (S 1: PSMCT16S, Z 1: a Z format)"
  (declare (type (unsigned-byte 32) bp bw x y) (type (unsigned-byte 1) s z))
  (let* ((page (+ (* (ldb (byte 6 6) y) bw) (ldb (byte 6 6) x)))
         (bx (ldb (byte 2 4) x)) (by (ldb (byte 3 3) y))
         (block (logand (logxor (+ bp (* 32 page) (if (= s 1) (gs-blk16s bx by) (gs-blk16 bx by))) (* z #x18))
                        #x3FFF)))
    (+ (* block 128) (gs-col16 (ldb (byte 4 0) x) (ldb (byte 3 0) y)))))

(defun gs-addr8 (bp bw x y)
  "the byte of pixel (X, Y) of an 8-bit buffer (pages 128 wide: BW / 2 of them across)"
  (declare (type (unsigned-byte 32) bp bw x y))
  (let* ((page (+ (* (ldb (byte 6 6) y) (ash bw -1)) (ldb (byte 6 7) x)))
         (block (logand (+ bp (* 32 page) (gs-blk32 (ldb (byte 3 4) x) (ldb (byte 2 4) y))) #x3FFF)))
    (+ (* block 256) (gs-col8 (ldb (byte 4 0) x) (ldb (byte 4 0) y)))))

(defun gs-addr4 (bp bw x y)
  "the nibble of pixel (X, Y) of a 4-bit buffer (pages 128 x 128)"
  (declare (type (unsigned-byte 32) bp bw x y))
  (let* ((page (+ (* (ldb (byte 6 7) y) (ash bw -1)) (ldb (byte 6 7) x)))
         (block (logand (+ bp (* 32 page) (gs-blk16 (ldb (byte 2 5) x) (ldb (byte 3 4) y))) #x3FFF)))
    (+ (* block 512) (gs-col4 (ldb (byte 5 0) x) (ldb (byte 4 0) y)))))

;;; ---- bytes, halfwords and nibbles of the words ------------------------------------------

(defun gs-mem-read8 (g a)
  (declare (type gsm g) (type (unsigned-byte 32) a))
  (ldb (byte 8 (* 8 (logand a 3))) (aref (gsm-mem g) (logand (ash a -2) #xFFFFF))))

(defun gs-mem-write8 (g a v)
  (declare (type gsm g) (type (unsigned-byte 32) a) (type (unsigned-byte 8) v))
  (let ((i (logand (ash a -2) #xFFFFF)))
    (setf (aref (gsm-mem g) i) (dpb v (byte 8 (* 8 (logand a 3))) (aref (gsm-mem g) i))))
  nil)

(defmacro gs-half (g h)
  `(ldb (byte 16 (* 16 (logand ,h 1))) (aref (gsm-mem ,g) (logand (ash ,h -1) #xFFFFF))))
(defmacro gs-set-half (g h v)
  `(let ((i (logand (ash ,h -1) #xFFFFF)))
     (setf (aref (gsm-mem ,g) i) (dpb ,v (byte 16 (* 16 (logand ,h 1))) (aref (gsm-mem ,g) i)))))

(defun gs-psm-bits (psm)
  "the bits a pixel of format PSM takes in a transfer: 32, 24, 16, 8 or 4"
  (declare (type (unsigned-byte 8) psm))
  (case psm
    ((#x00 #x30) 32) ((#x01 #x31) 24) ((#x02 #x0A #x32 #x3A) 16)
    ((#x13 #x1B) 8) ((#x14 #x24 #x2C) 4)
    (t 32)))

(defun gs-read-pixel (g psm bp bw x y)
  "the stored value of pixel (X, Y) of the buffer: its bits only (24, 16, 8, 4 of them)"
  (declare (type gsm g) (type (unsigned-byte 8) psm) (type (unsigned-byte 32) bp bw x y))
  (let ((m (gsm-mem g)))
    (case psm
      (#x00 (aref m (gs-addr32 bp bw x y 0)))
      (#x30 (aref m (gs-addr32 bp bw x y 1)))
      (#x01 (logand (aref m (gs-addr32 bp bw x y 0)) #xFFFFFF))
      (#x31 (logand (aref m (gs-addr32 bp bw x y 1)) #xFFFFFF))
      (#x02 (let ((h (gs-addr16 bp bw x y 0 0))) (gs-half g h)))
      (#x0A (let ((h (gs-addr16 bp bw x y 1 0))) (gs-half g h)))
      (#x32 (let ((h (gs-addr16 bp bw x y 0 1))) (gs-half g h)))
      (#x3A (let ((h (gs-addr16 bp bw x y 1 1))) (gs-half g h)))
      (#x13 (gs-mem-read8 g (gs-addr8 bp bw x y)))
      (#x14 (let ((n (gs-addr4 bp bw x y)))
              (ldb (byte 4 (* 4 (logand n 1))) (gs-mem-read8 g (ash n -1)))))
      (#x1B (ldb (byte 8 24) (aref m (gs-addr32 bp bw x y 0))))
      (#x24 (ldb (byte 4 24) (aref m (gs-addr32 bp bw x y 0))))
      (#x2C (ldb (byte 4 28) (aref m (gs-addr32 bp bw x y 0))))
      (t (aref m (gs-addr32 bp bw x y 0))))))

(defun gs-write-pixel (g psm bp bw x y v)
  "store V's bits as pixel (X, Y) of the buffer (the other bits of its word kept)"
  (declare (type gsm g) (type (unsigned-byte 8) psm) (type (unsigned-byte 32) bp bw x y v))
  (let ((m (gsm-mem g)))
    (case psm
      (#x00 (setf (aref m (gs-addr32 bp bw x y 0)) v))
      (#x30 (setf (aref m (gs-addr32 bp bw x y 1)) v))
      ((#x01 #x31)
       (let ((i (gs-addr32 bp bw x y (if (= psm #x31) 1 0))))
         (setf (aref m i) (dpb v (byte 24 0) (aref m i)))))
      ((#x02 #x0A #x32 #x3A)
       (let ((h (gs-addr16 bp bw x y (if (or (= psm #x0A) (= psm #x3A)) 1 0) (if (>= psm #x30) 1 0))))
         (gs-set-half g h (logand v #xFFFF))))
      (#x13 (gs-mem-write8 g (gs-addr8 bp bw x y) (logand v #xFF)))
      (#x14 (let* ((n (gs-addr4 bp bw x y)) (b (gs-mem-read8 g (ash n -1))))
              (gs-mem-write8 g (ash n -1) (dpb (logand v 15) (byte 4 (* 4 (logand n 1))) b))))
      (#x1B (let ((i (gs-addr32 bp bw x y 0))) (setf (aref m i) (dpb v (byte 8 24) (aref m i)))))
      (#x24 (let ((i (gs-addr32 bp bw x y 0))) (setf (aref m i) (dpb v (byte 4 24) (aref m i)))))
      (#x2C (let ((i (gs-addr32 bp bw x y 0))) (setf (aref m i) (dpb v (byte 4 28) (aref m i)))))
      (t (setf (aref m (gs-addr32 bp bw x y 0)) v))))
  nil)

(defun gs-color32 (psm v)
  "a colour of format PSM (32, 24, 16 bits) as A8B8G8R8 (R in the low byte): a 16-bit
   colour's 5-bit channels shifted left 3, its A bit as #x80; 24 bits keep alpha 0"
  (declare (type (unsigned-byte 8) psm) (type (unsigned-byte 32) v))
  (case psm
    ((#x02 #x0A #x32 #x3A)
     (logior (ash (ldb (byte 5 0) v) 3) (ash (ldb (byte 5 5) v) 11) (ash (ldb (byte 5 10) v) 19)
             (if (logbitp 15 v) #x80000000 0)))
    ((#x01 #x31) (logand v #xFFFFFF))
    (t v)))
