;;;; libc.lisp - the HLE BIOS's C library (the A table's string, memory, number and heap functions, printf).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [PSXSPX] "BIOS Function Summary": A(0Ah)-A(39h), A(3Eh) puts and
;;;; A(3Fh) printf. They work on guest memory (RAM, kernel addresses as
;;;; user ones); the heap is a first-fit list of blocks whose header word
;;;; holds the size (header included) and bit 0 = in use, as [XPS1EMU]'s.

(in-package :sys.ps1.bios)

(defun g-strlen (s)
  (declare (type u32 s))
  (if (= s 0)
      0
      (let ((n 0))
        (declare (type u32 n))
        (loop while (and (/= (rd8 (+ s n)) 0) (< n #x100000)) do (setq n (+ n 1)))
        n)))

(defun g-strncmp (a b n)
  "-> the difference of the first differing bytes, as a u32"
  (declare (type u32 a b n))
  (dotimes (i n 0)
    (let ((ca (rd8 (+ a i))) (cb (rd8 (+ b i))))
      (unless (= ca cb) (return (wrap 32 (- ca cb))))
      (when (= ca 0) (return 0)))))

(defun g-strchr (s c)
  (declare (type u32 s c))
  (loop
    (let ((ch (rd8 s)))
      (when (= ch (logand c #xFF)) (return s))
      (when (= ch 0) (return 0))
      (setq s (wrap 32 (+ s 1))))))

(defun g-strrchr (s c)
  (declare (type u32 s c))
  (let ((last 0))
    (declare (type u32 last))
    (loop
      (let ((ch (rd8 s)))
        (when (= ch (logand c #xFF)) (setq last s))
        (when (= ch 0) (return last))
        (setq s (wrap 32 (+ s 1)))))))

(defun g-in-set (set c)
  (declare (type u32 set c))
  (loop
    (let ((ch (rd8 set)))
      (when (= ch 0) (return nil))
      (when (= ch c) (return t))
      (setq set (wrap 32 (+ set 1))))))

(defun g-memmove (d s n)
  (declare (type u32 d s n))
  (if (< d s)
      (dotimes (i n) (wr8 (+ d i) (rd8 (+ s i))))
      (let ((i n))
        (declare (type u32 i))
        (loop while (> i 0) do
          (setq i (- i 1))
          (wr8 (+ d i) (rd8 (+ s i))))))
  nil)

(declaim (type u32 *strtol-end*))
(defparameter *strtol-end* 0)

(defun g-strtol (s base)
  "the number at S in BASE (0: by its prefix) -> its value as a u32; the
   end in *STRTOL-END*"
  (declare (type u32 s base))
  (let ((v 0) (neg nil))
    (declare (type u32 v))
    (loop while (let ((c (rd8 s))) (or (= c 32) (and (>= c 9) (<= c 13)))) do (setq s (+ s 1)))
    (cond ((= (rd8 s) 45) (setq neg t s (+ s 1)))
          ((= (rd8 s) 43) (setq s (+ s 1))))
    (cond ((and (or (= base 0) (= base 16)) (= (rd8 s) 48) (= (logior (rd8 (+ s 1)) 32) 120))
           (setq s (+ s 2) base 16))
          ((and (= base 0) (= (rd8 s) 48)) (setq base 8))
          ((= base 0) (setq base 10)))
    (loop
      (let* ((c (rd8 s))
             (d (cond ((and (>= c 48) (<= c 57)) (- c 48))
                      ((and (>= (logior c 32) 97) (<= (logior c 32) 122)) (+ (- (logior c 32) 97) 10))
                      (t 99))))
        (when (>= d base) (return))
        (setq v (wrap 32 (+ (* v base) d)) s (+ s 1))))
    (setq *strtol-end* s)
    (if neg (wrap 32 (- v)) v)))

;;; ---- the heap ----------------------------------------------------------------------------------

(defun heap-init (addr size)
  "A(39h) InitHeap: the heap's address and size, nothing written there yet: a program may still use what lies
   at its start (a racing-city game's constructors' table, which it calls after InitHeap); the first malloc
   makes the free block"
  (declare (type u32 addr size))
  (setq addr (logand (+ addr 3) #xFFFFFFFC) size (logand size #xFFFFFFFC))
  (setq *heap-start* addr *heap-end* (wrap 32 (+ addr size)) *heap-fresh* (if (>= size 8) 1 0))
  nil)

(defun heap-malloc (n)
  (declare (type u32 n))
  (let ((p *heap-start*))
    (declare (type u32 p))
    (when (= p 0) (return-from heap-malloc 0))
    (when (= *heap-fresh* 1)
      (wr32 p (- *heap-end* p))
      (setq *heap-fresh* 0))
    (setq n (max 8 (+ (logand (+ n 3) #xFFFFFFFC) 4)))
    (loop while (< p *heap-end*) do
      (let* ((h (rd32 p)) (s (logand h #xFFFFFFFC)))
        (declare (type u32 s))
        (when (= s 0) (return))
        (unless (logbitp 0 h)
          ;; coalesce the free blocks that follow
          (let ((q (+ p s)))
            (declare (type u32 q))
            (loop while (< q *heap-end*) do
              (let ((hq (rd32 q)))
                (when (or (logbitp 0 hq) (= (logand hq #xFFFFFFFC) 0)) (return))
                (setq s (+ s (logand hq #xFFFFFFFC)) q (+ p s)))))
          (wr32 p s)
          (when (>= s n)
            (if (>= (- s n) 8)
                (progn (wr32 p (logior n 1)) (wr32 (+ p n) (- s n)))
                (wr32 p (logior s 1)))
            (return-from heap-malloc (+ p 4))))
        (setq p (+ p s))))
    0))

(defun heap-free (ptr)
  (declare (type u32 ptr))
  (when (and (>= ptr (+ *heap-start* 4)) (< ptr *heap-end*))
    (wr32 (- ptr 4) (logand (rd32 (- ptr 4)) #xFFFFFFFE)))
  nil)

;;; ---- the console -------------------------------------------------------------------------------

(declaim (type u32 *tty-buf*))
(defparameter *tty-buf* 0)             ; a staging byte

(defun tty-char (c)
  "the character C to the console (the BIOS's TTY)"
  (declare (type u32 c))
  (when (= *tty-buf* 0) (setq *tty-buf* (stage-alloc 64)))
  (mem-write 8 *tty-buf* (logand c #xFF))
  (host-write-bytes *tty-buf* 1)
  nil)

(defun tty-puts (s)
  (declare (type u32 s))
  (let ((n (g-strlen s)))
    (dotimes (i n) (tty-char (rd8 (+ s i))))
    n))

(declaim (type (simple-array (unsigned-byte 8) (12)) *tty-digits*))
(defparameter *tty-digits* (make-array 12 :element-type '(unsigned-byte 8) :initial-element 0))

(defun tty-number (v base width zero neg)
  "V in BASE, at least WIDTH digits (padded with 0 when ZERO, else spaces), a minus with NEG -> chars"
  (declare (type u32 v base width) (type u8 zero neg))
  (let ((digits *tty-digits*) (n 0) (out 0))
    (declare (type u32 n out))
    (loop
      (setf (aref digits n) (mod v base))
      (setq n (+ n 1) v (floor v base))
      (when (or (= v 0) (>= n 12)) (return)))
    (let ((len (+ n neg)))
      (when (and (= zero 1) (= neg 1)) (tty-char 45) (setq out (+ out 1)))
      (loop while (< len width) do
        (tty-char (if (= zero 1) 48 32)) (setq len (+ len 1) out (+ out 1)))
      (when (and (= zero 0) (= neg 1)) (tty-char 45) (setq out (+ out 1))))
    (loop while (> n 0) do
      (setq n (- n 1))
      (let ((d (aref digits n))) (tty-char (if (< d 10) (+ 48 d) (+ 87 d))))
      (setq out (+ out 1)))
    out))

(defun g-printf (fmt argi)
  "printf of the format at FMT with the guest's arguments from number ARGI -> characters written"
  (declare (type u32 fmt argi))
  (let ((out 0))
    (declare (type u32 out))
    (loop
      (let ((c (rd8 fmt)))
        (setq fmt (+ fmt 1))
        (when (= c 0) (return))
        (if (/= c 37)
            (progn (tty-char c) (setq out (+ out 1)))
            (let ((zero 0) (width 0) (f (rd8 fmt)))
              (declare (type u8 zero) (type u32 width))
              (loop while (or (= f 45) (= f 43) (= f 32) (= f 35) (= f 108) (= f 104) (= f 46)
                              (and (>= f 48) (<= f 57))) do
                (cond ((and (= f 48) (= width 0)) (setq zero 1))
                      ((and (>= f 48) (<= f 57)) (setq width (+ (* width 10) (- f 48)))))
                (setq fmt (+ fmt 1) f (rd8 fmt)))
              (setq fmt (+ fmt 1))
              (case f
                (0 (return))
                ((100 105) (let ((v (arg argi)))
                             (setq argi (+ argi 1))
                             (setq out (+ out (if (logbitp 31 v)
                                                  (tty-number (wrap 32 (- v)) 10 width zero 1)
                                                  (tty-number v 10 width zero 0))))))
                (117 (setq out (+ out (tty-number (arg argi) 10 width zero 0)) argi (+ argi 1)))
                ((120 88 112) (setq out (+ out (tty-number (arg argi) 16 (if (= f 112) 8 width) (if (= f 112) 1 zero) 0))
                                    argi (+ argi 1)))
                (111 (setq out (+ out (tty-number (arg argi) 8 width zero 0)) argi (+ argi 1)))
                (99 (tty-char (arg argi)) (setq argi (+ argi 1) out (+ out 1)))
                (115 (let* ((s (arg argi)) (n (g-strlen s)))
                       (setq argi (+ argi 1))
                       (loop while (< n width) do (tty-char 32) (setq width (- width 1) out (+ out 1)))
                       (setq out (+ out (tty-puts s)))))
                (37 (tty-char 37) (setq out (+ out 1)))
                (t nil))))))
    out))
