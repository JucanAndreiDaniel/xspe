;;;; arena.lisp - the memory control blocks: allocate, free, resize [MSDOS] v4.0/src/DOS/ALLOC.ASM, INC/ARENA.INC.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A block's header is the paragraph before it: 4Dh, or 5Ah on the last one; the owner's PSP, 0 when free; the size
;;;; in paragraphs, header not counted; 3 bytes; the owner's name, 8 bytes. The chain is in guest memory, where a
;;;; program may read it (and break it: error 7).

(in-package :os.dos)

(defconstant +mcb-more+ #x4D)
(defconstant +mcb-last+ #x5A)

(defparameter *dos-arena* 0)            ; the first header's segment
(defparameter *dos-strategy* 0)         ; 0 first fit, 1 best fit, 2 last fit
(defparameter *dos-largest* 0)          ; after a failed request, the largest free block
(declaim (type u16 *dos-arena* *dos-largest*) (type u8 *dos-strategy*))

(defun mcb-sig (m) (declare (type u16 m)) (dos-peek8 (dos-lin m 0)))
(defun mcb-owner (m) (declare (type u16 m)) (dos-peek16 (dos-lin m 1)))
(defun mcb-size (m) (declare (type u16 m)) (dos-peek16 (dos-lin m 3)))
(defun mcb-set (m sig owner size)
  (declare (type u16 m owner size) (type u8 sig))
  (dos-poke8 (dos-lin m 0) sig)
  (dos-poke16 (dos-lin m 1) owner)
  (dos-poke16 (dos-lin m 3) size)
  nil)

(defun mcb-good (m)
  (declare (type u16 m))
  (if (or (= (mcb-sig m) +mcb-more+) (= (mcb-sig m) +mcb-last+)) 1 0))

(defun mcb-next (m)
  (declare (type u16 m))
  (logand (+ m (mcb-size m) 1) #xFFFF))

;; an arena of one free block from segment FIRST up to, not including, segment TOP
(defun mcb-init (first top)
  (declare (type u16 first top))
  (setq *dos-arena* first *dos-strategy* 0)
  (dos-fill (dos-lin first 0) 16 0)
  (mcb-set first +mcb-last+ 0 (- top first 1))
  nil)

;; join the free blocks that follow M to it -> 0, or 1 when the chain is broken
(defun mcb-coalesce (m)
  (declare (type u16 m))
  (loop
    (when (= (mcb-sig m) +mcb-last+) (return-from mcb-coalesce 0))
    (let ((n (mcb-next m)))
      (when (= (mcb-good n) 0) (return-from mcb-coalesce 1))
      (when (/= (mcb-owner n) 0) (return-from mcb-coalesce 0))
      (mcb-set m (mcb-sig n) (mcb-owner m) (logand (+ (mcb-size m) (mcb-size n) 1) #xFFFF)))))

;; cut M to PARAS paragraphs; what is left is a free block
(defun mcb-split (m paras)
  (declare (type u16 m paras))
  (let ((left (- (mcb-size m) paras)))
    (when (> left 0)
      (let ((n (logand (+ m paras 1) #xFFFF)))
        (dos-fill (dos-lin n 0) 16 0)
        (mcb-set n (mcb-sig m) 0 (- left 1))
        (mcb-set m +mcb-more+ (mcb-owner m) paras))))
  nil)

;; PARAS paragraphs for OWNER -> the block's segment, or minus the error
(defun mcb-alloc (paras owner)
  (declare (type u16 paras owner))
  (let ((m *dos-arena*) (first -1) (best -1) (last -1) (most 0))
    (declare (type u16 m most) (type s32 first best last))
    (loop
      (when (= (mcb-good m) 0) (return-from mcb-alloc (- +err-arena-trashed+)))
      (when (= (mcb-owner m) 0)
        (when (= (mcb-coalesce m) 1) (return-from mcb-alloc (- +err-arena-trashed+)))
        (let ((size (mcb-size m)))
          (setq most (max most size))
          (when (>= size paras)
            (when (< first 0) (setq first m))
            (when (or (< best 0) (> (mcb-size best) size)) (setq best m))
            (setq last m))))
      (when (= (mcb-sig m) +mcb-last+) (return))
      (setq m (mcb-next m)))
    (when (< first 0)
      (setq *dos-largest* most)
      (return-from mcb-alloc (- +err-not-enough-memory+)))
    (let ((take (case *dos-strategy* (0 first) (1 best) (t last))))
      (declare (type s32 take))
      (setq m (logand take #xFFFF))
      (if (and (> *dos-strategy* 1) (> (mcb-size m) paras))
          ;; last fit takes the top of the block
          (let ((low (- (mcb-size m) paras 1))
                (sig (mcb-sig m)))
            (mcb-set m +mcb-more+ 0 low)
            (setq m (logand (+ m low 1) #xFFFF))
            (dos-fill (dos-lin m 0) 16 0)
            (mcb-set m sig owner paras))
          (progn
            (mcb-split m paras)
            (dos-poke16 (dos-lin m 1) owner)))
      (+ m 1))))

(defun mcb-free (seg)
  "the block at SEG freed -> 0 or the error"
  (declare (type u16 seg))
  (let ((m (logand (- seg 1) #xFFFF)))
    (if (= (mcb-good m) 0)
        +err-invalid-block+
        (progn (dos-poke16 (dos-lin m 1) 0) 0))))

;; the block at SEG made PARAS long -> 0 or the error; too long, and it is left as long as it can be (*DOS-LARGEST*)
(defun mcb-resize (seg paras)
  (declare (type u16 seg paras))
  (let ((m (logand (- seg 1) #xFFFF)))
    (when (= (mcb-good m) 0) (return-from mcb-resize +err-invalid-block+))
    (when (= (mcb-coalesce m) 1) (return-from mcb-resize +err-arena-trashed+))
    (when (> paras (mcb-size m))
      (setq *dos-largest* (mcb-size m))
      (return-from mcb-resize +err-not-enough-memory+))
    (mcb-split m paras)
    0))

(defun mcb-free-owned (owner)
  (declare (type u16 owner))
  (let ((m *dos-arena*))
    (declare (type u16 m))
    (loop
      (when (= (mcb-good m) 0) (return))
      (when (= (mcb-owner m) owner) (dos-poke16 (dos-lin m 1) 0))
      (when (= (mcb-sig m) +mcb-last+) (return))
      (setq m (mcb-next m))))
  nil)
