;;;; clint.lisp - RISC-V Core-Local Interruptor (SiFive CLINT / RISC-V ACLINT).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [SIFIVE-CLINT] (SiFive E31 / U54 Core Complex Manual, CLINT chapter)
;;;; and [RVACLINT] (RISC-V Advanced Core Local Interruptor Specification 1.0):
;;;;   0000h + 4*h   msip[h]      32-bit machine software interrupt pending (bit 0 RW, 31:1 zero)
;;;;   4000h + 8*h   mtimecmp[h]  64-bit machine timer compare (low at +0, high at +4)
;;;;   BFF8h         mtime        64-bit machine real-time counter (low at BFF8h, high at BFFCh)
;;;;
;;;; Each hart's timer interrupt (MTIP) is asserted while unsigned mtime >=
;;;; mtimecmp[h]; its software interrupt (MSIP) while msip[h] bit 0 is set.
;;;; mtimecmp resets to all-1s so no timer interrupt fires immediately after
;;;; reset *(unverified: SiFive leaves reset value implementation-defined;
;;;; QEMU virt initializes mtimecmp to all-1s)*.
;;;;
;;;; DEV-IRQ packs MTIP for harts 0..15 in bits 15:0 and MSIP for harts 0..15
;;;; in bits 31:16.

(in-package :dev.irq.clint)

(defconstant +clint-harts+ 16)

(defstruct (clint (:include dev) (:conc-name clint-))
  (msip-regs (make-array +clint-harts+ :element-type 'u32 :initial-element 0)
   :type (simple-array u32 (16)))
  (mtimecmp (make-array +clint-harts+ :element-type 'u64 :initial-element #xFFFFFFFFFFFFFFFF)
   :type (simple-array u64 (16)))
  (mtime 0 :type u64)
  (msip-out 0 :type u32)
  (mtip-out 0 :type u32))

(defun clint-update (c)
  "Recompute per-hart MSIP and MTIP masks and mirror into DEV-IRQ."
  (declare (type clint c))
  (let ((ms 0) (mt 0) (now (clint-mtime c)))
    (declare (type u32 ms mt) (type u64 now))
    (dotimes (h +clint-harts+)
      (when (/= (aref (clint-msip-regs c) h) 0)
        (setq ms (logior ms (wrap 32 (ash 1 h)))))
      (when (>= now (aref (clint-mtimecmp c) h))
        (setq mt (logior mt (wrap 32 (ash 1 h))))))
    (setf (clint-msip-out c) ms
          (clint-mtip-out c) mt
          (dev-irq c) (logior mt (wrap 32 (ash ms 16)))))
  nil)

(defun clint-write-msip (c h written mask)
  (declare (type clint c) (type u32 h written mask))
  (when (logbitp 0 mask)
    (setf (aref (clint-msip-regs c) h) (logand written 1))
    (clint-update c))
  nil)

(defun clint-write-cmp-lo (c h written mask)
  (declare (type clint c) (type u32 h written mask))
  (let* ((cur (aref (clint-mtimecmp c) h))
         (lo (dev-merge (ldb (byte 32 0) cur) written mask))
         (hi (ldb (byte 32 32) cur)))
    (declare (type u64 cur) (type u32 lo hi))
    (setf (aref (clint-mtimecmp c) h) (logior (ash hi 32) lo))
    (clint-update c))
  nil)

(defun clint-write-cmp-hi (c h written mask)
  (declare (type clint c) (type u32 h written mask))
  (let* ((cur (aref (clint-mtimecmp c) h))
         (lo (ldb (byte 32 0) cur))
         (hi (dev-merge (ldb (byte 32 32) cur) written mask)))
    (declare (type u64 cur) (type u32 lo hi))
    (setf (aref (clint-mtimecmp c) h) (logior (ash hi 32) lo))
    (clint-update c))
  nil)

(defun clint-write-mtime-lo (c written mask)
  (declare (type clint c) (type u32 written mask))
  (let* ((cur (clint-mtime c))
         (lo (dev-merge (ldb (byte 32 0) cur) written mask))
         (hi (ldb (byte 32 32) cur)))
    (declare (type u64 cur) (type u32 lo hi))
    (setf (clint-mtime c) (logior (ash hi 32) lo))
    (clint-update c))
  nil)

(defun clint-write-mtime-hi (c written mask)
  (declare (type clint c) (type u32 written mask))
  (let* ((cur (clint-mtime c))
         (lo (ldb (byte 32 0) cur))
         (hi (dev-merge (ldb (byte 32 32) cur) written mask)))
    (declare (type u64 cur) (type u32 lo hi))
    (setf (clint-mtime c) (logior (ash hi 32) lo))
    (clint-update c))
  nil)

(defdevice clint :size #x10000 :width 32 :order :le :lanes t :state (clint c :declared t))

(defdevreg clint msip (#x0000 :count 16) :keep 0
  :read (aref (clint-msip-regs c) i)
  :write ((clint-write-msip c i written mask)))
(defdevreg clint mtimecmp-lo (#x4000 :count 16 :stride 8) :keep 0
  :read (ldb (byte 32 0) (aref (clint-mtimecmp c) i))
  :write ((clint-write-cmp-lo c i written mask)))
(defdevreg clint mtimecmp-hi (#x4004 :count 16 :stride 8) :keep 0
  :read (ldb (byte 32 32) (aref (clint-mtimecmp c) i))
  :write ((clint-write-cmp-hi c i written mask)))
(defdevreg clint mtime-lo #xBFF8 :keep 0 :moves t
  :read (ldb (byte 32 0) (clint-mtime c))
  :write ((clint-write-mtime-lo c written mask)))
(defdevreg clint mtime-hi #xBFFC :keep 0 :moves t
  :read (ldb (byte 32 32) (clint-mtime c))
  :write ((clint-write-mtime-hi c written mask)))

(define-device-access clint)

(defun clint-read64 (c off)
  "64-bit little-endian read at 8-byte aligned offset OFF."
  (declare (type clint c) (type u32 off))
  (let ((lo (clint-read c off))
        (hi (clint-read c (wrap 32 (+ off 4)))))
    (declare (type u32 lo hi))
    (logior (ash hi 32) lo)))

(defun clint-write64 (c off v)
  "64-bit little-endian write of V at 8-byte aligned offset OFF."
  (declare (type clint c) (type u32 off) (type u64 v))
  (clint-write c off (ldb (byte 32 0) v) #xFFFFFFFF)
  (clint-write c (wrap 32 (+ off 4)) (ldb (byte 32 32) v) #xFFFFFFFF)
  nil)

(defun clint-reset (c)
  (declare (type clint c))
  (dev-reset c)
  (dotimes (h +clint-harts+)
    (setf (aref (clint-msip-regs c) h) 0
          (aref (clint-mtimecmp c) h) #xFFFFFFFFFFFFFFFF))
  (setf (clint-mtime c) 0
        (clint-msip-out c) 0
        (clint-mtip-out c) 0)
  nil)

(defun clint-tick (c delta)
  "Advance virtual MTIME by DELTA ticks and update MTIP outputs."
  (declare (type clint c) (type u64 delta))
  (setf (clint-mtime c) (wrap 64 (+ (clint-mtime c) delta)))
  (clint-update c)
  nil)

(defun clint-advance (c now)
  "Set virtual MTIME to absolute counter NOW (if monotonic) and update MTIP outputs."
  (declare (type clint c) (type u64 now))
  (when (> now (clint-mtime c))
    (setf (clint-mtime c) now)
    (clint-update c))
  nil)

(defun clint-msip (c h)
  "1 if hart H's machine software interrupt is pending, else 0."
  (declare (type clint c) (type u32 h))
  (if (< h +clint-harts+) (ldb (byte 1 h) (clint-msip-out c)) 0))

(defun clint-mtip (c h)
  "1 if hart H's machine timer interrupt is pending, else 0."
  (declare (type clint c) (type u32 h))
  (if (< h +clint-harts+) (ldb (byte 1 h) (clint-mtip-out c)) 0))

(defun clint-msip-mask (c)
  (declare (type clint c))
  (clint-msip-out c))

(defun clint-mtip-mask (c)
  (declare (type clint c))
  (clint-mtip-out c))
