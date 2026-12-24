;;;; mem.lisp - Xbox 360 512 MiB unified big-endian memory map and physical/virtual allocators.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Address regions (32-bit effective addresses in core's sparse flat 4 GiB space, big-endian):
;;;;   00000000-1FFFFFFF  512 MiB unified GDDR3 physical memory (pool allocations from 01000000h)
;;;;   40000000-6EFFFFFF  Virtual memory heap (NtAllocateVirtualMemory, 64 KiB aligned)
;;;;   6F000000-70000000  Thread stacks (main thread stack top at 70000000h)
;;;;   80000000-8000FFFF  Kernel PCR / per-thread KPCR blocks (r13 points here)
;;;;   80010000-8002FFFF  HLE import thunk stubs (hletrap <slot>; blr)
;;;;   80030000-8003FFFF  Kernel / XAM exported data variables (XboxKrnlVersion, HardwareInfo, ...)
;;;;   82000000-9FFFFFFF  XEX2 / ELF64 title image space (default XEX base 82000000h)
;;;;   A0000000-BFFFFFFF  Physical uncached / write-combined alias (-> 00000000-1FFFFFFF)
;;;;   C0000000-DFFFFFFF  Physical cached / write-combined alias (-> 00000000-1FFFFFFF)
;;;;   E8000000-EBFFFFFF  File loader staging area
;;;;   EC000000-EFFFFFFF  Basic-compression / PE unpack scratch

(in-package :sys.x360)

(defconstant +phys-base+       #x00000000)
(defconstant +phys-size+       #x20000000) ; 512 MiB unified GDDR3
(defconstant +phys-alloc-base+ #x01000000) ; physical pool starts at 16 MiB
(defconstant +virt-heap-base+  #x40000000)
(defconstant +virt-heap-end+   #x6F000000)
(defconstant +stack-top+       #x70000000)
(defconstant +stack-size+      #x00100000)
(defconstant +kpcr-base+       #x80000000)
(defconstant +hle-thunk-base+  #x80010000)
(defconstant +hle-thunk-size+  #x00020000)
(defconstant +kdata-base+      #x80030000)
(defconstant +image-base+      #x82000000)
(defconstant +image-end+       #xA0000000)
(defconstant +stage-base+      #xE8000000)
(defconstant +inflate-scratch+ #xEC000000)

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

(defun mem-reset ()
  (setq *phys-cursor* +phys-alloc-base+
        *virt-cursor* +virt-heap-base+
        *phys-used* 0
        *virt-used* 0)
  (dotimes (i +max-allocs+)
    (setf (aref *alloc-base* i) 0
          (aref *alloc-size* i) 0
          (aref *alloc-kind* i) 0))
  nil)

(defun x360-phys-translate (va)
  "Translate an Xbox 360 virtual address VA to its 32-bit physical address (masked to 512 MiB)."
  (declare (type u32 va))
  (cond ((< va +phys-size+) va)
        ((and (>= va #xA0000000) (< va #xC0000000)) (- va #xA0000000))
        ((and (>= va #xC0000000) (< va #xE0000000)) (- va #xC0000000))
        (t (logand va #x1FFFFFFF))))

;; one flat space, big-endian: no access is translated, the physical aliases are the allocators' alone
;; (X360-PHYS-TRANSLATE)
(defbusmap x360 (:bits 32 :order :be :aligned t :open 0)
  (ram #x00000000 #x100000000 :ram 0))

(defun x360-peek32 (va)
  "Non-side-effecting big-endian 32-bit peek for --peek and tests."
  (declare (type u32 va))
  (mem-read 32 va))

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
    (when (or (< base +phys-alloc-base+) (> (+ base sz) +phys-size+))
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
