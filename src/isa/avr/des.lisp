;;;; des.lisp - AVR XMEGA single-round DES instruction ([AVRISAM] DES, [FIPS46]).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; AVR XMEGA DES K (round K in 0..15):
;;;;   r0..r7   64-bit data block (r0 = bits 63..56 MSB, r7 = bits 7..0 LSB)
;;;;   r8..r15  64-bit key (r8 = bits 63..56 MSB, r15 = bits 7..0 LSB)
;;;;   SREG.H   0 = encrypt, 1 = decrypt
;;;; Round 0 applies Initial Permutation (IP) to data and PC-1 to key; each round
;;;; executes one Feistel round (with key rotation per the FIPS 46-3 schedule);
;;;; round 15 swaps the final halves and applies Final Permutation (IP^-1).
;;;; Executing DES 0 through DES 15 consecutively computes standard 64-bit DES.

(in-package :isa.avr)

(defmacro define-avr-des-perm-tables ()
  "FIPS 46-3 DES bit-permutation tables: IP, FP = IP^-1, E (32->48 expansion), and PC-1 (key parity drop)."
  (let* ((ip (loop for c in '(1 3 5 7 0 2 4 6)
                   append (loop for r from 7 downto 0 collect (+ (* r 8) c 1))))
         (fp-vec (make-array 64 :initial-element 0))
         (e (loop for g below 8
                  append (loop for j below 6 collect (1+ (mod (+ (* 4 g) j -1) 32)))))
         (pc1 (append (loop for c in '(0 1 2) append (loop for r from 7 downto 0 collect (+ (* r 8) c 1)))
                      (loop for r from 7 downto 4 collect (+ (* r 8) 4))
                      (loop for c in '(6 5 4) append (loop for r from 7 downto 0 collect (+ (* r 8) c 1)))
                      (loop for r from 3 downto 0 collect (+ (* r 8) 4)))))
    (loop for val in ip for idx from 1 do (setf (aref fp-vec (1- val)) idx))
    `(progn
       (defparameter *avr-des-ip*  (make-array 64 :element-type '(unsigned-byte 8) :initial-contents ',ip))
       (defparameter *avr-des-fp*  (make-array 64 :element-type '(unsigned-byte 8) :initial-contents ',(loop for i below 64 collect (aref fp-vec i))))
       (defparameter *avr-des-e*   (make-array 48 :element-type '(unsigned-byte 8) :initial-contents ',e))
       (defparameter *avr-des-pc1* (make-array 56 :element-type '(unsigned-byte 8) :initial-contents ',pc1)))))
(declaim (type (simple-array (unsigned-byte 8) (64)) *avr-des-ip* *avr-des-fp*)
         (type (simple-array (unsigned-byte 8) (48)) *avr-des-e*)
         (type (simple-array (unsigned-byte 8) (56)) *avr-des-pc1*))
(define-avr-des-perm-tables)

(defparameter *avr-des-p*
  (make-array 32 :element-type '(unsigned-byte 8)
    :initial-contents
    '(16  7 20 21 29 12 28 17  1 15 23 26  5 18 31 10
       2  8 24 14 32 27  3  9 19 13 30  6 22 11  4 25)))
(declaim (type (simple-array (unsigned-byte 8) (32)) *avr-des-p*))

(defparameter *avr-des-pc2*
  (make-array 48 :element-type '(unsigned-byte 8)
    :initial-contents
    '(14 17 11 24  1  5  3 28 15  6 21 10
      23 19 12  4 26  8 16  7 27 20 13  2
      41 52 31 37 47 55 30 40 51 45 33 48
      44 49 39 56 34 53 46 42 50 36 29 32)))
(declaim (type (simple-array (unsigned-byte 8) (48)) *avr-des-pc2*))

(defparameter *avr-des-shifts*
  (make-array 16 :element-type '(unsigned-byte 8)
    :initial-contents '(1 1 2 2 2 2 2 2 1 2 2 2 2 2 2 1)))
(declaim (type (simple-array (unsigned-byte 8) (16)) *avr-des-shifts*))

(defparameter *avr-des-sbox*
  (make-array 512 :element-type '(unsigned-byte 8)
    :initial-contents
    '(;; S1
      14  4 13  1  2 15 11  8  3 10  6 12  5  9  0  7
       0 15  7  4 14  2 13  1 10  6 12 11  9  5  3  8
       4  1 14  8 13  6  2 11 15 12  9  7  3 10  5  0
      15 12  8  2  4  9  1  7  5 11  3 14 10  0  6 13
      ;; S2
      15  1  8 14  6 11  3  4  9  7  2 13 12  0  5 10
       3 13  4  7 15  2  8 14 12  0  1 10  6  9 11  5
       0 14  7 11 10  4 13  1  5  8 12  6  9  3  2 15
      13  8 10  1  3 15  4  2 11  6  7 12  0  5 14  9
      ;; S3
      10  0  9 14  6  3 15  5  1 13 12  7 11  4  2  8
      13  7  0  9  3  4  6 10  2  8  5 14 12 11 15  1
      13  6  4  9  8 15  3  0 11  1  2 12  5 10 14  7
       1 10 13  0  6  9  8  7  4 15 14  3 11  5  2 12
      ;; S4
       7 13 14  3  0  6  9 10  1  2  8  5 11 12  4 15
      13  8 11  5  6 15  0  3  4  7  2 12  1 10 14  9
      10  6  9  0 12 11  7 13 15  1  3 14  5  2  8  4
       3 15  0  6 10  1 13  8  9  4  5 11 12  7  2 14
      ;; S5
       2 12  4  1  7 10 11  6  8  5  3 15 13  0 14  9
      14 11  2 12  4  7 13  1  5  0 15 10  3  9  8  6
       4  2  1 11 10 13  7  8 15  9 12  5  6  3  0 14
      11  8 12  7  1 14  2 13  6 15  0  9 10  4  5  3
      ;; S6
      12  1 10 15  9  2  6  8  0 13  3  4 14  7  5 11
      10 15  4  2  7 12  9  5  6  1 13 14  0 11  3  8
       9 14 15  5  2  8 12  3  7  0  4 10  1 13 11  6
       4  3  2 12  9  5 15 10 11 14  1  7  6  0  8 13
      ;; S7
       4 11  2 14 15  0  8 13  3 12  9  7  5 10  6  1
      13  0 11  7  4  9  1 10 14  3  5 12  2 15  8  6
       1  4 11 13 12  3  7 14 10 15  6  8  0  5  9  2
       6 11 13  8  1  4 10  7  9  5  0 15 14  2  3 12
      ;; S8
      13  2  8  4  6 15 11  1 10  9  3 14  5  0 12  7
       1 15 13  8 10  3  7  4 12  5  6 11  0 14  9  2
       7 11  4  1  9 12 14  2  0  6 10 13 15  3  5  8
       2  1 14  7  4 10  8 13 15 12  9  0  3  5  6 11)))
(declaim (type (simple-array (unsigned-byte 8) (512)) *avr-des-sbox*))

(defmacro avr-des-perm (val in-bits tbl out-bits)
  "Permute VAL (IN-BITS wide, bit 1 = MSB) through 1-based FIPS 46-3 table TBL of OUT-BITS entries."
  `(let ((val ,val) (acc 0))
     (declare (type (unsigned-byte 64) val acc))
     (dotimes (i ,out-bits acc)
       (let* ((src-bit (- ,in-bits (aref ,tbl i)))
              (b (logand (ash val (- src-bit)) 1)))
         (setq acc (logior (ash acc 1) b))))))

(defun avr-des-rot28-left (v n)
  (declare (type (unsigned-byte 32) v) (type (unsigned-byte 8) n))
  (logand (logior (ash v n) (ash v (- n 28))) #x0FFFFFFF))

(defun avr-des-rot28-right (v n)
  (declare (type (unsigned-byte 32) v) (type (unsigned-byte 8) n))
  (logand (logior (ash v (- n)) (ash v (- 28 n))) #x0FFFFFFF))

(defun avr-des-feistel (r subkey)
  (declare (type (unsigned-byte 32) r) (type (unsigned-byte 64) subkey))
  (let* ((exp (avr-des-perm r 32 *avr-des-e* 48))
         (x (logxor exp subkey))
         (s-out 0))
    (declare (type (unsigned-byte 64) exp x) (type (unsigned-byte 32) s-out))
    (dotimes (i 8)
      (let* ((chunk (logand (ash x (- (* (- 7 i) 6))) #x3F))
             (row (logior (ash (logand (ash chunk -5) 1) 1) (logand chunk 1)))
             (col (logand (ash chunk -1) #xF))
             (sv (aref *avr-des-sbox* (+ (* i 64) (* row 16) col))))
        (setq s-out (logior (ash s-out 4) sv))))
    (wrap 32 (avr-des-perm s-out 32 *avr-des-p* 32))))

(defun avr-des-read64 (cpu base)
  (declare (type avr cpu) (type (unsigned-byte 8) base))
  (let ((v 0))
    (declare (type (unsigned-byte 64) v))
    (dotimes (i 8 v)
      (setq v (logior (ash v 8) (aref (avr-r cpu) (+ base i)))))))

(defun avr-des-write64 (cpu base v)
  (declare (type avr cpu) (type (unsigned-byte 8) base) (type (unsigned-byte 64) v))
  (dotimes (i 8)
    (setf (aref (avr-r cpu) (+ base i)) (logand (ash v (* -8 (- 7 i))) #xFF)))
  nil)

(defavr des (:asm "des" k) (:doc "Data Encryption Standard Round")
  (let* ((dec (/= (bit-at (reg sreg) 5) 0))
         (data (avr-des-read64 cpu 0))
         (key (avr-des-read64 cpu 8)))
    (declare (type (unsigned-byte 64) data key))
    ;; Round 0: apply IP to data and PC-1 to key (packed in 56 bits of r8..r14)
    (when (= k 0)
      (setq data (avr-des-perm data 64 *avr-des-ip* 64))
      (setq key (avr-des-perm key 64 *avr-des-pc1* 56)))
    (let* ((c (wrap 32 (logand (ash key -28) #x0FFFFFFF)))
           (d (wrap 32 (logand key #x0FFFFFFF)))
           (sh (aref *avr-des-shifts* (logand k 15))))
      (declare (type (unsigned-byte 32) c d))
      ;; Encrypt rotates left before PC-2; decrypt rotates right after round 0
      (if dec
          (when (> k 0)
            (let ((dsh (aref *avr-des-shifts* (- 16 k))))
              (setq c (avr-des-rot28-right c dsh)
                    d (avr-des-rot28-right d dsh))))
          (setq c (avr-des-rot28-left c sh)
                d (avr-des-rot28-left d sh)))
      (let* ((cd (logior (ash c 28) d))
             (subkey (avr-des-perm cd 56 *avr-des-pc2* 48))
             (l (wrap 32 (logand (ash data -32) #xFFFFFFFF)))
             (r (wrap 32 (logand data #xFFFFFFFF)))
             (new-r (wrap 32 (logxor l (avr-des-feistel r subkey))))
             (out (if (= k 15)
                      (avr-des-perm (logior (ash new-r 32) r) 64 *avr-des-fp* 64)
                      (logior (ash r 32) new-r))))
        (avr-des-write64 cpu 0 out)
        (avr-des-write64 cpu 8 cd)))))
