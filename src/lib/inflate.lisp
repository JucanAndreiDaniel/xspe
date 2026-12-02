;;;; inflate.lisp - zlib (RFC 1950) and DEFLATE (RFC 1951) decompression, guest to guest.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; SELF segments are often zlib streams. (zlib-inflate src n dst max)
;;;; unpacks the stream of N bytes at guest SRC into at most MAX bytes at
;;;; guest DST and checks its Adler-32; (inflate ...) does a raw DEFLATE
;;;; stream. Both return the bytes written, or LDR-E-INFLATE / LDR-E-SPACE.
;;;; The output is its own window: back references read the bytes already
;;;; written to DST.
;;;;
;;;; Huffman codes are canonical (RFC 1951 3.2.2): a code is decoded bit by
;;;; bit from the count of codes of each length and the symbols in code
;;;; order, which is all a decoding table needs.

(in-package :lib)

;;; ---- the bit reader ---------------------------------------------------------------------

(declaim (type u32 *inf-in* *inf-in-end* *inf-out* *inf-out-start* *inf-out-end*)
         (type u32 *inf-bits*) (type (unsigned-byte 6) *inf-nbits*)
         (type (unsigned-byte 1) *inf-error*))
(defparameter *inf-in* 0)          ; next input byte
(defparameter *inf-in-end* 0)
(defparameter *inf-out* 0)         ; next output byte
(defparameter *inf-out-start* 0)
(defparameter *inf-out-end* 0)
(defparameter *inf-bits* 0)        ; bits not consumed yet, the next one lowest
(defparameter *inf-nbits* 0)
(defparameter *inf-error* 0)       ; set by a read past the end

(defun inf-bits (n)
  "the next N bits of the stream (N <= 16), the first one lowest"
  (declare (type (unsigned-byte 5) n))
  (loop while (< *inf-nbits* n) do
    (if (< *inf-in* *inf-in-end*)
        (progn (setq *inf-bits* (logior *inf-bits* (ash (mem-read 8 *inf-in*) *inf-nbits*)))
               (setq *inf-in* (+ *inf-in* 1)))
        (setq *inf-error* 1))
    (setq *inf-nbits* (+ *inf-nbits* 8)))
  (let ((v (ldb (byte n 0) *inf-bits*)))
    (setq *inf-bits* (ash *inf-bits* (- n))
          *inf-nbits* (- *inf-nbits* n))
    v))

;;; ---- Huffman tables -------------------------------------------------------------------------

(defconstant inf-max-bits 15)

;; counts of codes per length (index 0..15) and symbols in code order, for
;; the literal/length code (288 symbols) and the distance code (32)
(declaim (type (simple-array (unsigned-byte 16) (16)) *inf-lcount* *inf-dcount*)
         (type (simple-array (unsigned-byte 16) (288)) *inf-lsym*)
         (type (simple-array (unsigned-byte 16) (32)) *inf-dsym*)
         (type (simple-array (unsigned-byte 16) (16)) *inf-offs*)
         (type (simple-array (unsigned-byte 8) (335)) *inf-lengths*))
(defparameter *inf-lcount* (make-array 16 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *inf-dcount* (make-array 16 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *inf-lsym* (make-array 288 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *inf-dsym* (make-array 32 :element-type '(unsigned-byte 16) :initial-element 0))
(defparameter *inf-offs* (make-array 16 :element-type '(unsigned-byte 16) :initial-element 0))
;; a dynamic block reads its code lengths after the code length code's 19: up to 286
;; literal/length and 30 distance lengths, 19 + 286 + 30 in all
(defparameter *inf-lengths* (make-array 335 :element-type '(unsigned-byte 8) :initial-element 0))

;; (inf-build count sym from n): the canonical code of the N code lengths
;; at *inf-lengths* + FROM into COUNT and SYM -> T, or NIL when the
;; lengths over-subscribe the code (an incomplete code is allowed, as zlib
;; allows a single distance code)
(defmacro inf-build (count sym from n)
  `(let ((left 1))
     (declare (type (signed-byte 32) left))
     (dotimes (len 16) (setf (aref ,count len) 0))
     (dotimes (s ,n) (let ((l (aref *inf-lengths* (+ ,from s))))
                       (setf (aref ,count l) (+ (aref ,count l) 1))))
     (setf (aref *inf-offs* 1) 0)
     (loop for len from 1 below inf-max-bits do
       (setf (aref *inf-offs* (+ len 1)) (+ (aref *inf-offs* len) (aref ,count len))))
     (dotimes (s ,n)
       (let ((l (aref *inf-lengths* (+ ,from s))))
         (when (/= l 0)
           (setf (aref ,sym (aref *inf-offs* l)) s)
           (setf (aref *inf-offs* l) (+ (aref *inf-offs* l) 1)))))
     (loop for len from 1 to inf-max-bits do
       (setq left (- (* 2 left) (aref ,count len))))
     (>= left 0)))

(defun inf-build-lit (n)
  (declare (type (unsigned-byte 16) n))
  (inf-build *inf-lcount* *inf-lsym* 0 n))

(defun inf-build-dist (from n)
  (declare (type (unsigned-byte 16) from n))
  (inf-build *inf-dcount* *inf-dsym* from n))

;; (inf-decode count sym): the next symbol of the code, or -1
(defmacro inf-decode (count sym)
  `(let ((code 0) (start 0) (index 0) (result -1))
     (declare (type (signed-byte 32) code start index result))
     (loop for len from 1 to inf-max-bits do
       (setq code (logior code (inf-bits 1)))
       (let ((n (aref ,count len)))
         (when (< (- code start) n)
           (setq result (aref ,sym (+ index (- code start))))
           (return))
         (setq index (+ index n)
               start (* 2 (+ start n))
               code (* 2 code))))
     result))

(defun inf-decode-lit () (inf-decode *inf-lcount* *inf-lsym*))
(defun inf-decode-dist () (inf-decode *inf-dcount* *inf-dsym*))

;;; ---- the tables of RFC 1951 3.2.5 -------------------------------------------------------------

(declaim (type (simple-array (unsigned-byte 16) (29)) *inf-len-base* *inf-len-extra*)
         (type (simple-array (unsigned-byte 16) (30)) *inf-dist-base* *inf-dist-extra*)
         (type (simple-array (unsigned-byte 8) (19)) *inf-clen-order*))
(defparameter *inf-len-base*
  (make-array 29 :element-type '(unsigned-byte 16)
                 :initial-contents '(3 4 5 6 7 8 9 10 11 13 15 17 19 23 27 31
                                     35 43 51 59 67 83 99 115 131 163 195 227 258)))
(defparameter *inf-len-extra*
  (make-array 29 :element-type '(unsigned-byte 16)
                 :initial-contents '(0 0 0 0 0 0 0 0 1 1 1 1 2 2 2 2 3 3 3 3 4 4 4 4 5 5 5 5 0)))
(defparameter *inf-dist-base*
  (make-array 30 :element-type '(unsigned-byte 16)
                 :initial-contents '(1 2 3 4 5 7 9 13 17 25 33 49 65 97 129 193 257 385 513 769
                                     1025 1537 2049 3073 4097 6145 8193 12289 16385 24577)))
(defparameter *inf-dist-extra*
  (make-array 30 :element-type '(unsigned-byte 16)
                 :initial-contents '(0 0 0 0 1 1 2 2 3 3 4 4 5 5 6 6 7 7 8 8 9 9 10 10 11 11 12 12 13 13)))
;; the order in which code length code lengths are sent
(defparameter *inf-clen-order*
  (make-array 19 :element-type '(unsigned-byte 8)
                 :initial-contents '(16 17 18 0 8 7 9 6 10 5 11 4 12 3 13 2 14 1 15)))

;;; ---- blocks ------------------------------------------------------------------------------------

(defun inf-put (b)
  (declare (type u8 b))
  (if (< *inf-out* *inf-out-end*)
      (progn (mem-write 8 *inf-out* b) (setq *inf-out* (+ *inf-out* 1)) t)
      nil))

(defun inf-stored ()
  "a stored block -> 0, or an error"
  (setq *inf-bits* 0 *inf-nbits* 0)        ; to the byte boundary
  (if (> (+ *inf-in* 4) *inf-in-end*)
      fmt-e-inflate
      (let ((len (le16 *inf-in*)) (nlen (le16 (+ *inf-in* 2))))
        (setq *inf-in* (+ *inf-in* 4))
        (cond ((/= (logxor len nlen) #xFFFF) fmt-e-inflate)
              ((> (+ *inf-in* len) *inf-in-end*) fmt-e-inflate)
              ((> (+ *inf-out* len) *inf-out-end*) fmt-e-space)
              (t (guest-move *inf-out* *inf-in* len)
                 (setq *inf-out* (+ *inf-out* len) *inf-in* (+ *inf-in* len))
                 0)))))

(defun inf-codes ()
  "the symbols of a Huffman block, with the codes built -> 0, or an error"
  (loop
    (let ((sym (inf-decode-lit)))
      (cond ((or (< sym 0) (= *inf-error* 1)) (return fmt-e-inflate))
            ((< sym 256) (unless (inf-put sym) (return fmt-e-space)))
            ((= sym 256) (return 0))
            ((> sym 285) (return fmt-e-inflate))
            (t
             (let* ((li (- sym 257))
                    (len (+ (aref *inf-len-base* li) (inf-bits (aref *inf-len-extra* li))))
                    (dsym (inf-decode-dist)))
               (when (or (< dsym 0) (> dsym 29)) (return fmt-e-inflate))
               (let ((dist (+ (aref *inf-dist-base* dsym) (inf-bits (aref *inf-dist-extra* dsym)))))
                 (when (> dist (- *inf-out* *inf-out-start*)) (return fmt-e-inflate))
                 (when (> (+ *inf-out* len) *inf-out-end*) (return fmt-e-space))
                 ;; byte by byte: the source may overlap what is being written
                 (dotimes (i len)
                   (mem-write 8 (+ *inf-out* i) (mem-read 8 (- (+ *inf-out* i) dist))))
                 (setq *inf-out* (+ *inf-out* len)))))))))

(defun inf-fixed ()
  "a block with the fixed codes"
  (dotimes (s 288)
    (setf (aref *inf-lengths* s) (cond ((< s 144) 8) ((< s 256) 9) ((< s 280) 7) (t 8))))
  (inf-build-lit 288)
  (dotimes (s 30) (setf (aref *inf-lengths* (+ 288 s)) 5))
  (inf-build-dist 288 30)
  (inf-codes))

(defun inf-dynamic ()
  "a block with codes sent in its header"
  (let ((nlen (+ (inf-bits 5) 257)) (ndist (+ (inf-bits 5) 1)) (ncode (+ (inf-bits 4) 4)))
    (when (or (> nlen 286) (> ndist 30)) (return-from inf-dynamic fmt-e-inflate))
    ;; the code length code, built in the literal tables for the moment
    (dotimes (i 19) (setf (aref *inf-lengths* i) 0))
    (dotimes (i ncode) (setf (aref *inf-lengths* (aref *inf-clen-order* i)) (inf-bits 3)))
    (unless (inf-build-lit 19) (return-from inf-dynamic fmt-e-inflate))
    ;; the code lengths of both codes, read into *inf-lengths* after the 19
    (let ((i 0) (total (+ nlen ndist)) (base 19))
      (declare (type (unsigned-byte 16) i))
      (loop while (< i total) do
        (let ((sym (inf-decode-lit)) (rep 0) (val 0))
          (declare (type (unsigned-byte 8) rep val))
          (cond ((or (< sym 0) (= *inf-error* 1)) (return-from inf-dynamic fmt-e-inflate))
                ((< sym 16) (setq rep 1 val sym))
                ((= sym 16)
                 (when (= i 0) (return-from inf-dynamic fmt-e-inflate))
                 (setq val (aref *inf-lengths* (+ base i -1)) rep (+ 3 (inf-bits 2))))
                ((= sym 17) (setq rep (+ 3 (inf-bits 3))))
                (t (setq rep (+ 11 (inf-bits 7)))))
          (when (> (+ i rep) total) (return-from inf-dynamic fmt-e-inflate))
          (dotimes (k rep) (setf (aref *inf-lengths* (+ base i k)) val))
          (setq i (+ i rep))))
      ;; move them to the front, then build both codes
      (dotimes (k total) (setf (aref *inf-lengths* k) (aref *inf-lengths* (+ base k))))
      (when (= (aref *inf-lengths* 256) 0) (return-from inf-dynamic fmt-e-inflate))
      (unless (and (inf-build-lit nlen) (inf-build-dist nlen ndist))
        (return-from inf-dynamic fmt-e-inflate))
      (inf-codes))))

(defun inflate (src n dst max)
  "the raw DEFLATE stream of N bytes at SRC into at most MAX bytes at DST
   -> the bytes written, or a negative error"
  (declare (type u32 src n dst max))
  (setq *inf-in* src *inf-in-end* (+ src n)
        *inf-out* dst *inf-out-start* dst *inf-out-end* (+ dst max)
        *inf-bits* 0 *inf-nbits* 0 *inf-error* 0)
  (loop
    (let* ((final (inf-bits 1)) (btype (inf-bits 2))
           (r (case btype
                (0 (inf-stored))
                (1 (inf-fixed))
                (2 (inf-dynamic))
                (t fmt-e-inflate))))
      (cond ((= *inf-error* 1) (return fmt-e-inflate))
            ((/= r 0) (return r))
            ((= final 1) (return (- *inf-out* dst)))))))

(defun adler32 (ea n)
  (declare (type u32 ea n))
  (let ((a 1) (b 0))
    (declare (type u32 a b))
    (dotimes (i n)
      (setq a (mod (+ a (mem-read 8 (+ ea i))) 65521)
            b (mod (+ b a) 65521)))
    (logior (ash b 16) a)))

(defun zlib-inflate (src n dst max)
  "the zlib stream of N bytes at SRC into at most MAX bytes at DST -> the
   bytes written, or a negative error (also for a wrong Adler-32)"
  (declare (type u32 src n dst max))
  (let ((cmf (mem-read 8 src)) (flg (mem-read 8 (+ src 1))))
    (if (or (< n 6) (/= (logand cmf 15) 8) (> (ash cmf -4) 7)
            (/= (mod (+ (* 256 cmf) flg) 31) 0) (logbitp 5 flg))
        fmt-e-inflate
        (let ((r (inflate (+ src 2) (- n 2) dst max)))
          (cond ((< r 0) r)
                ;; the checksum follows the last block, from the next byte boundary
                ((> (+ *inf-in* 4) *inf-in-end*) fmt-e-inflate)
                ((/= (mem-read 32 *inf-in*) (adler32 dst r)) fmt-e-inflate)
                (t r))))))
