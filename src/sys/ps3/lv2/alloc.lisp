;;;; alloc.lisp - guest memory arenas for LV2 and the HLE libraries.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; An arena is a range of guest addresses cut into granules (4 KiB or
;;;; 64 KiB) and allocated first fit at a requested alignment. LEN holds an
;;;; allocation's length in granules at its first granule; USED marks every
;;;; granule in use. It describes which addresses are handed out; the
;;;; platform maps all of guest memory, so nothing is mapped here.
;;;;
;;;;   *user-arena*   sys_memory_allocate: 0x30000000, 213 MiB in 64 KiB
;;;;                  granules (the user memory a game sees)
;;;;   *sys-arena*    HLE-internal objects (TLS, GCM context, ...):
;;;;                  0x2E000000, 16 MiB in 4 KiB granules
;;;;   *stack-arena*  PPU thread stacks: 0xD0000000, 16 MiB in 4 KiB granules
;;;;   *prx-arena*    the segments of PRX modules (prx.lisp): the main region
;;;;                  above the executable, up to 0x10000000, in 64 KiB
;;;;                  granules; empty until the loader places it
;;;; The addresses inside the user and stack regions follow LV2's layout; the
;;;; HLE system region and the PRX arena are this implementation's choice.

(in-package :sys.ps3.lv2)

(defconstant arena-max-granules 4096)

(defstruct (arena (:conc-name arena-))
  (base 0 :type (unsigned-byte 32))
  (shift 12 :type (unsigned-byte 8))          ; granule = 2^shift bytes
  (count 0 :type (unsigned-byte 32))          ; granules in the arena
  (used-bytes 0 :type (unsigned-byte 32))
  (len (make-array 4096 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (4096)))
  (used (make-array 4096 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (4096))))

(declaim (type arena *user-arena* *sys-arena* *stack-arena* *prx-arena*))
(defparameter *user-arena* (make-arena :base #x30000000 :shift 16 :count (ash #x0D500000 -16)))
(defparameter *sys-arena* (make-arena :base #x2E000000 :shift 12 :count 4096))
(defparameter *stack-arena* (make-arena :base #xD0000000 :shift 12 :count 4096))
(defparameter *prx-arena* (make-arena :base 0 :shift 16 :count 0))

(defun arena-size (a)
  (declare (type arena a))
  (ash (arena-count a) (arena-shift a)))

(defun arena-reset (a)
  (declare (type arena a))
  (setf (arena-used-bytes a) 0)
  (dotimes (i 4096)
    (setf (aref (arena-len a) i) 0
          (aref (arena-used a) i) 0)))

(defun arena-alloc (a size align)
  "-> the guest address of SIZE bytes (rounded up to granules) aligned to
   ALIGN (at least a granule), or 0 when there is no room"
  (declare (type arena a) (type (unsigned-byte 32) size align))
  (let* ((shift (arena-shift a))
         (n (ash (+ size (- (ash 1 shift) 1)) (- shift)))
         (step (max 1 (ash align (- shift))))
         (i 0))
    (declare (type (unsigned-byte 32) n step i))
    (when (or (= n 0) (> n (arena-count a)))
      (return-from arena-alloc 0))
    (loop while (<= (+ i n) (arena-count a)) do
      (let ((free 1) (j 0))
        (declare (type (unsigned-byte 32) j) (type (unsigned-byte 1) free))
        (loop while (and (= free 1) (< j n)) do
          (when (/= (aref (arena-used a) (+ i j)) 0) (setq free 0))
          (setq j (+ j 1)))
        (when (= free 1)
          (dotimes (k n) (setf (aref (arena-used a) (+ i k)) 1))
          (setf (aref (arena-len a) i) n)
          (setf (arena-used-bytes a) (+ (arena-used-bytes a) (ash n shift)))
          (return-from arena-alloc (+ (arena-base a) (ash i shift)))))
      (setq i (+ i step)))
    0))

(defun arena-owns (a addr)
  "T when ADDR is the start of an allocation of A"
  (declare (type arena a) (type (unsigned-byte 32) addr))
  (and (>= addr (arena-base a))
       (< (- addr (arena-base a)) (arena-size a))
       (= (logand (- addr (arena-base a)) (- (ash 1 (arena-shift a)) 1)) 0)
       (/= (aref (arena-len a) (ash (- addr (arena-base a)) (- (arena-shift a)))) 0)))

(defun arena-free (a addr)
  "free the allocation starting at ADDR; -> its size in bytes, 0 if none"
  (declare (type arena a) (type (unsigned-byte 32) addr))
  (if (not (arena-owns a addr))
      0
      (let* ((i (ash (- addr (arena-base a)) (- (arena-shift a))))
             (n (aref (arena-len a) i)))
        (dotimes (k n) (setf (aref (arena-used a) (+ i k)) 0))
        (setf (aref (arena-len a) i) 0)
        (setf (arena-used-bytes a) (- (arena-used-bytes a) (ash n (arena-shift a))))
        (ash n (arena-shift a)))))

;; HLE-internal allocation, zero-filled; 0 when out of room
(defun hle-alloc (size align)
  (declare (type (unsigned-byte 32) size align))
  (let ((a (arena-alloc *sys-arena* size align)))
    (when (/= a 0) (guest-fill a size 0))
    a))
