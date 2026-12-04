;;;; mmu.lisp - the GPU's address space: 40 bits of GPU addresses in 4 KiB pages, each mapped page a guest page.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Copyright 2026 the ScarletNX contributors
;;;; Ported from ScarletNX's src/nx/hle/services/nvdrv.c and nvdrv.h (the
;;;; gmmu_* functions and their runs, GRun; [SCARLETNX]), whose geometry is
;;;; Eden's Tegra::MemoryManager (src/video_core/memory_manager.h):
;;;; SPDX-FileCopyrightText: Copyright 2026 Eden Emulator Project
;;;; SPDX-FileCopyrightText: Copyright 2018 yuzu Emulator Project
;;;; SPDX-FileCopyrightText: 2021 Skyline Team and Contributors
;;;; SPDX-FileCopyrightText: 2022 yuzu Emulator Project
;;;; SPDX-FileCopyrightText: 2022 Skyline Team and Contributors
;;;; (Eden's code is GPL-2.0-or-later.)
;;;;
;;;; The GPU reads and writes guest memory through its own address space:
;;;; 40 bits (the characteristics' gpu_va_bit_count, 0x28), 4 KiB pages. A
;;;; mapped page shows a guest page, with the PTE kind of its mapping (0 is
;;;; pitch: the GPU reads the memory as it lies; another kind is a block
;;;; linear one). The pages are kept as runs, sorted by GPU page and
;;;; disjoint: a run of PAGES pages from GPU page GPAGE shows guest pages
;;;; from CPAGE on, all of KIND. ScarletNX keeps the same runs beside its
;;;; two-level page table, which is its own form (no PDE or PTE of the
;;;; GM20B's); the translations are the same.
;;;;
;;;;   * (gmmu-map gva cpu size kind): the pages of [gva, gva + size) show
;;;;     guest memory from CPU on (both page aligned) -> 1, or 0 when the
;;;;     runs are full (*GMMU-FULL* counts it, said once)
;;;;   * (gmmu-unmap gva size own cpu): the pages of [gva, gva + size) show
;;;;     nothing; with OWN 1, only the pages that still show the guest pages
;;;;     a mapping of CPU at GVA put there (an unmap of one buffer leaves what
;;;;     was mapped over it since)
;;;;   * (gmmu-set-kind gva size kind): the mapped pages of the range take
;;;;     KIND, their memory unchanged
;;;;   * (gmmu-translate gva) -> its guest address, 0 when its page is not
;;;;     mapped; (gmmu-kind gva) -> its page's kind, pitch when not mapped
;;;;
;;;; The callers (src/sys/horizon/service/nvdrv.lisp) check that a range is
;;;; inside the 40 bits and that the guest memory is inside the guest's
;;;; space. Not done: ScarletNX's check that the guest memory behind a page
;;;; is still mapped (the kit has no memory map yet).

(in-package :isa.maxwell)

(defconstant +gmmu-va-bits+ 40)
(defconstant +gmmu-page+ #x1000)
(defconstant +gmmu-kind-pitch+ 0)
(defconstant +gmmu-runs+ 8192)

(declaim (type (simple-array (unsigned-byte 64) (8192)) *gmmu-gpage* *gmmu-pages* *gmmu-cpage*)
         (type (simple-array (unsigned-byte 8) (8192)) *gmmu-kind*)
         (type (unsigned-byte 32) *gmmu-n* *gmmu-full*))
(defparameter *gmmu-gpage* (make-array 8192 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *gmmu-pages* (make-array 8192 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *gmmu-cpage* (make-array 8192 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *gmmu-kind* (make-array 8192 :element-type '(unsigned-byte 8) :initial-element 0))
(defparameter *gmmu-n* 0)
(defparameter *gmmu-full* 0)

(defun gmmu-reset ()
  (setq *gmmu-n* 0 *gmmu-full* 0)
  nil)

(defun gmmu-find (g)
  "the first run that ends past GPU page G"
  (declare (type (unsigned-byte 64) g))
  (let ((lo 0) (hi *gmmu-n*))
    (declare (type (unsigned-byte 32) lo hi))
    (loop
      (when (>= lo hi) (return lo))
      (let ((m (+ lo (ash (- hi lo) -1))))
        (declare (type (unsigned-byte 32) m))
        (if (<= (+ (aref *gmmu-gpage* m) (aref *gmmu-pages* m)) g)
            (setq lo (+ m 1))
            (setq hi m))))))

(defun gmmu-open (k)
  "room for a run at place K, the runs from K on moved up one -> T, or NIL when full"
  (declare (type (unsigned-byte 32) k))
  (if (>= *gmmu-n* +gmmu-runs+)
      (progn (setq *gmmu-full* (+ *gmmu-full* 1))
             (when (= *gmmu-full* 1)
               (say 0 "maxwell: the GPU's address space has no room for more than " (udec +gmmu-runs+)
                    " runs: a mapping is refused"))
             nil)
      (let ((i *gmmu-n*))
        (declare (type (unsigned-byte 32) i))
        (loop
          (when (<= i k) (return))
          (setf (aref *gmmu-gpage* i) (aref *gmmu-gpage* (- i 1))
                (aref *gmmu-pages* i) (aref *gmmu-pages* (- i 1))
                (aref *gmmu-cpage* i) (aref *gmmu-cpage* (- i 1))
                (aref *gmmu-kind* i) (aref *gmmu-kind* (- i 1)))
          (setq i (- i 1)))
        (setq *gmmu-n* (+ *gmmu-n* 1))
        t)))

(defun gmmu-close (k)
  "run K goes, the runs after it moved down one"
  (declare (type (unsigned-byte 32) k))
  (let ((i k))
    (declare (type (unsigned-byte 32) i))
    (loop
      (when (>= (+ i 1) *gmmu-n*) (return))
      (setf (aref *gmmu-gpage* i) (aref *gmmu-gpage* (+ i 1))
            (aref *gmmu-pages* i) (aref *gmmu-pages* (+ i 1))
            (aref *gmmu-cpage* i) (aref *gmmu-cpage* (+ i 1))
            (aref *gmmu-kind* i) (aref *gmmu-kind* (+ i 1)))
      (setq i (+ i 1)))
    (setq *gmmu-n* (- *gmmu-n* 1)))
  nil)

(defun gmmu-split (g)
  "a run across GPU page G (G inside it, not its first page) becomes two, the second from G -> T, or NIL when the
   runs are full"
  (declare (type (unsigned-byte 64) g))
  (let ((k (gmmu-find g)))
    (declare (type (unsigned-byte 32) k))
    (if (and (< k *gmmu-n*) (< (aref *gmmu-gpage* k) g))
        (let ((head (- g (aref *gmmu-gpage* k))))
          (declare (type (unsigned-byte 64) head))
          (if (gmmu-open (+ k 1))
              (progn (setf (aref *gmmu-gpage* (+ k 1)) g
                           (aref *gmmu-pages* (+ k 1)) (- (aref *gmmu-pages* k) head)
                           (aref *gmmu-cpage* (+ k 1)) (+ (aref *gmmu-cpage* k) head)
                           (aref *gmmu-kind* (+ k 1)) (aref *gmmu-kind* k)
                           (aref *gmmu-pages* k) head)
                     t)
              nil))
        t)))

(defun gmmu-cut (g0 g1 own c0)
  "GPU pages [G0, G1) out of the runs; with OWN 1 only from the runs that show guest page C0 + (p - G0) at each page
   p -> T, or NIL when a split found the runs full (nothing then changed but the split)"
  (declare (type (unsigned-byte 64) g0 g1 c0) (type (unsigned-byte 8) own))
  (if (and (gmmu-split g0) (gmmu-split g1))
      (let ((k (gmmu-find g0)))
        (declare (type (unsigned-byte 32) k))
        (loop
          (when (or (>= k *gmmu-n*) (>= (aref *gmmu-gpage* k) g1)) (return))
          (if (or (= own 0) (= (wrap 64 (- (aref *gmmu-cpage* k) (aref *gmmu-gpage* k))) (wrap 64 (- c0 g0))))
              (gmmu-close k)
              (setq k (+ k 1))))
        t)
      nil))

(defun gmmu-map (gva cpu size kind)
  (declare (type (unsigned-byte 64) gva cpu size) (type (unsigned-byte 32) kind))
  (if (= size 0)
      1
      (let ((g0 (ash gva -12)) (g1 (+ (ash (- (+ gva size) 1) -12) 1)))
        (declare (type (unsigned-byte 64) g0 g1))
        (if (gmmu-cut g0 g1 0 0)
            (let ((k (gmmu-find g0)))
              (declare (type (unsigned-byte 32) k))
              (if (gmmu-open k)
                  (progn (setf (aref *gmmu-gpage* k) g0 (aref *gmmu-pages* k) (- g1 g0)
                               (aref *gmmu-cpage* k) (ash cpu -12) (aref *gmmu-kind* k) (logand kind #xFF))
                         1)
                  0))
            0))))

(defun gmmu-unmap (gva size own cpu)
  (declare (type (unsigned-byte 64) gva size cpu) (type (unsigned-byte 8) own))
  (when (> size 0)
    (gmmu-cut (ash gva -12) (+ (ash (- (+ gva size) 1) -12) 1) own (ash cpu -12)))
  nil)

(defun gmmu-set-kind (gva size kind)
  (declare (type (unsigned-byte 64) gva size) (type (unsigned-byte 32) kind))
  (when (> size 0)
    (let ((g0 (ash gva -12)) (g1 (+ (ash (- (+ gva size) 1) -12) 1)))
      (declare (type (unsigned-byte 64) g0 g1))
      (when (and (gmmu-split g0) (gmmu-split g1))
        (let ((k (gmmu-find g0)))
          (declare (type (unsigned-byte 32) k))
          (loop
            (when (or (>= k *gmmu-n*) (>= (aref *gmmu-gpage* k) g1)) (return))
            (setf (aref *gmmu-kind* k) (logand kind #xFF))
            (setq k (+ k 1)))))))
  nil)

(defun gmmu-run-of (gva)
  "the run that has GVA's page, or +GMMU-RUNS+"
  (declare (type (unsigned-byte 64) gva))
  (let* ((g (ash gva -12)) (k (gmmu-find g)))
    (declare (type (unsigned-byte 64) g) (type (unsigned-byte 32) k))
    (if (and (< k *gmmu-n*) (<= (aref *gmmu-gpage* k) g)) k +gmmu-runs+)))

(defun gmmu-translate (gva)
  (declare (type (unsigned-byte 64) gva))
  (let ((k (gmmu-run-of gva)))
    (declare (type (unsigned-byte 32) k))
    (if (= k +gmmu-runs+)
        0
        (logior (ash (+ (aref *gmmu-cpage* k) (- (ash gva -12) (aref *gmmu-gpage* k))) 12) (logand gva #xFFF)))))

(defun gmmu-kind (gva)
  (declare (type (unsigned-byte 64) gva))
  (let ((k (gmmu-run-of gva)))
    (declare (type (unsigned-byte 32) k))
    (if (= k +gmmu-runs+) +gmmu-kind-pitch+ (aref *gmmu-kind* k))))
