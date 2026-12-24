;;;; mm.lisp - the Xbox 360 kernel's memory manager: the virtual heap and the physical pool.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :os.x360krnl)

(defconstant +max-allocs+ 256)

(declaim (type u32 *phys-cursor* *virt-cursor* *phys-used* *virt-used*)
         (type (simple-array (unsigned-byte 32) (256)) *alloc-base* *alloc-size*)
         (type (simple-array (unsigned-byte 8) (256)) *alloc-kind*))
(defparameter *phys-cursor* +phys-alloc-base+)
(defparameter *virt-cursor* +virt-heap-base+)
(defparameter *phys-used* 0)
(defparameter *virt-used* 0)
;; kind: 0 = empty, 1 = virtual, 2 = physical
(defparameter *alloc-base* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *alloc-size* (make-array 256 :element-type '(unsigned-byte 32) :initial-element 0))
(defparameter *alloc-kind* (make-array 256 :element-type '(unsigned-byte 8) :initial-element 0))

(defun x360-mm-reset ()
  "forget every allocation"
  (setq *phys-cursor* +phys-alloc-base+
        *virt-cursor* +virt-heap-base+
        *phys-used* 0
        *virt-used* 0)
  (dotimes (i +max-allocs+)
    (setf (aref *alloc-base* i) 0
          (aref *alloc-size* i) 0
          (aref *alloc-kind* i) 0))
  nil)

(defun align-up (v align)
  (declare (type u32 v align))
  (let ((a (if (= align 0) 4096 align)))
    (declare (type u32 a))
    (logand (wrap 32 (+ v (- a 1))) (wrap 32 (lognot (- a 1))))))

(defun record-alloc (base size kind)
  (declare (type u32 base size) (type u8 kind))
  (dotimes (i +max-allocs+)
    (when (= (aref *alloc-kind* i) 0)
      (setf (aref *alloc-base* i) base
            (aref *alloc-size* i) size
            (aref *alloc-kind* i) kind)
      (return-from record-alloc 1)))
  0)

(defun x360-virt-alloc (size align)
  "Allocate SIZE bytes (rounded to 64 KiB) from virtual heap; returns VA or 0 on failure."
  (declare (type u32 size align))
  (let* ((a (if (< align #x10000) #x10000 align))
         (sz (align-up (if (= size 0) #x10000 size) #x1000))
         (base (align-up *virt-cursor* a)))
    (declare (type u32 a sz base))
    (when (or (< base +virt-heap-base+) (> (+ base sz) +virt-heap-end+))
      (return-from x360-virt-alloc 0))
    (when (= (record-alloc base sz 1) 0)
      (return-from x360-virt-alloc 0))
    (setq *virt-cursor* (wrap 32 (+ base sz))
          *virt-used* (wrap 32 (+ *virt-used* sz)))
    (dotimes (i sz)
      (mem-write 8 (wrap 32 (+ base i)) 0))
    base))

(defun x360-virt-free (base)
  "Free a tracked virtual allocation at BASE; returns 1 on success, 0 if unknown."
  (declare (type u32 base))
  (dotimes (i +max-allocs+)
    (when (and (= (aref *alloc-kind* i) 1) (= (aref *alloc-base* i) base))
      (let ((sz (aref *alloc-size* i)))
        (declare (type u32 sz))
        (setq *virt-used* (if (>= *virt-used* sz) (- *virt-used* sz) 0)))
      (setf (aref *alloc-base* i) 0
            (aref *alloc-size* i) 0
            (aref *alloc-kind* i) 0)
      (return-from x360-virt-free 1)))
  0)

(defun x360-phys-alloc (size align)
  "Allocate SIZE bytes from the 512 MiB unified physical pool; returns VA in 01000000-1FFFFFFFh or 0."
  (declare (type u32 size align))
  (let* ((a (if (< align #x1000) #x1000 align))
         (sz (align-up (if (= size 0) #x1000 size) #x1000))
         (base (align-up *phys-cursor* a)))
    (declare (type u32 a sz base))
    (when (or (< base +phys-alloc-base+) (> (+ base sz) (x360-hw-phys-size)))
      (return-from x360-phys-alloc 0))
    (when (= (record-alloc base sz 2) 0)
      (return-from x360-phys-alloc 0))
    (setq *phys-cursor* (wrap 32 (+ base sz))
          *phys-used* (wrap 32 (+ *phys-used* sz)))
    (dotimes (i sz)
      (mem-write 8 (wrap 32 (+ base i)) 0))
    base))

(defun x360-phys-free (base)
  "Free a tracked physical allocation at BASE; returns 1 on success, 0 if unknown."
  (declare (type u32 base))
  (let ((pa (x360-phys-translate base)))
    (declare (type u32 pa))
    (dotimes (i +max-allocs+)
      (when (and (= (aref *alloc-kind* i) 2) (= (aref *alloc-base* i) pa))
        (let ((sz (aref *alloc-size* i)))
          (declare (type u32 sz))
          (setq *phys-used* (if (>= *phys-used* sz) (- *phys-used* sz) 0)))
        (setf (aref *alloc-base* i) 0
              (aref *alloc-size* i) 0
              (aref *alloc-kind* i) 0)
        (return-from x360-phys-free 1))))
  0)

(defun x360-alloc-size (base)
  "Query size of a tracked virtual or physical allocation at BASE (0 if unknown)."
  (declare (type u32 base))
  (let ((pa (x360-phys-translate base)))
    (declare (type u32 pa))
    (dotimes (i +max-allocs+)
      (let ((k (aref *alloc-kind* i)))
        (declare (type u8 k))
        (when (and (/= k 0)
                   (or (= (aref *alloc-base* i) base)
                       (and (= k 2) (= (aref *alloc-base* i) pa))))
          (return-from x360-alloc-size (aref *alloc-size* i))))))
  0)
