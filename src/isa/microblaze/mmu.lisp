;;;; mmu.lisp - MicroBlaze 64-entry UTLB MMU, zone protection, stack bounds and SPR dispatch.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MBREF] chapters 2-3 (MMU, Zone Protection, Stack Protection, SPRs) and
;;;; QEMU's documented MicroBlaze MMU behaviour [QEMU]:
;;;;   - 64-entry fully-associative Unified TLB (UTLB): each entry stores
;;;;     TLBHI (TAG[31:10], SIZE[9:7] -> 1KiB..16MiB = 1024 << 2*SIZE, V[6],
;;;;     E[5], U0[4]), TLBLO (RPN[31:10], EX[9], WR[8], ZSEL[7:4], W[3], I[2],
;;;;     M[1], G[0]), and 8-bit TID (0 = global, else matches PID[7:0]).
;;;;   - Zone Protection Register (ZPR): 16 two-bit zone fields Z0..Z15 packed
;;;;     MSB-first (Z0 at bits [31:30], Z15 at bits [1:0]):
;;;;       00: user denied (DIZ), kernel governed by WR/EX
;;;;       01: user and kernel governed by WR/EX
;;;;       10: user governed by WR/EX, kernel full R/W/X
;;;;       11: user and kernel full R/W/X
;;;;   - Stack Protection: when SLR < SHR, MB-CHECK-STACK raises :stack-prot
;;;;     if r1 falls outside [SLR, SHR].

(in-package :isa.microblaze)

;;; ---- UTLB page size mask and lookup ---------------------------------------

(defun mb-tlb-page-mask (hi)
  "Compute 32-bit virtual/physical page mask from TLBHI.SIZE[9:7] (1 KiB .. 16 MiB)."
  (declare (type (unsigned-byte 32) hi))
  (let* ((sz (bit-field hi 7 3))
         (shift (+ 10 (ash sz 1))))
    (declare (type (unsigned-byte 8) sz shift))
    (wrap 32 (ash #xFFFFFFFF shift))))

(defun mb-tlb-find (cpu va)
  "Search 64-entry UTLB for VA matching current PID[7:0] (or global TID=0).
   Returns index 0..63 on hit, or 64 on miss."
  (declare (type microblaze cpu) (type (unsigned-byte 32) va))
  (let ((pid (logand (mb-pid cpu) #xFF))
        (hit 64))
    (declare (type (unsigned-byte 8) pid hit))
    (dotimes (i 64)
      (when (= hit 64)
        (let ((hi (aref (mb-utlb-hi cpu) i)))
          (when (/= (bit-at hi 6) 0)
            (let ((tid (aref (mb-utlb-tid cpu) i)))
              (when (or (= tid 0) (= tid pid))
                (let ((mask (mb-tlb-page-mask hi)))
                  (when (= (logand va mask) (logand hi mask))
                    (setq hit i)))))))))
    hit))

(defun mb-tlb-flush (cpu)
  "Invalidate all 64 UTLB entries."
  (declare (type microblaze cpu))
  (dotimes (i 64)
    (setf (aref (mb-utlb-hi cpu) i) 0
          (aref (mb-utlb-lo cpu) i) 0
          (aref (mb-utlb-tid cpu) i) 0))
  nil)

(defun mb-tlb-search (cpu va)
  "MTS RTLBSX: search UTLB for VA and update TLBX (bit 31 = MISS, bits [5:0] = index)."
  (declare (type microblaze cpu) (type (unsigned-byte 32) va))
  (let ((idx (mb-tlb-find cpu va)))
    (declare (type (unsigned-byte 8) idx))
    (if (< idx 64)
        (setf (mb-tlbx cpu) idx)
        (setf (mb-tlbx cpu) (logior #x80000000 (logand (mb-tlbx cpu) #x3F)))))
  nil)

;;; ---- ZPR zone protection and virtual-to-physical translation --------------

(defun mb-zpr-mode (zpr zsel)
  "Extract 2-bit zone protection mode for zone ZSEL (0..15, MSB-0 packed in ZPR)."
  (declare (type (unsigned-byte 32) zpr) (type (unsigned-byte 8) zsel))
  (let ((shift (- 30 (ash (logand zsel 15) 1))))
    (declare (type (unsigned-byte 8) shift))
    (logand (ash zpr (- shift)) 3)))

(defun mb-mmu-translate (cpu va acc)
  "Translate virtual address VA for access ACC (0=load, 1=store, 2=fetch).
   Returns physical address when permitted, or sets EAR/ESR, raises MMU fault and returns 0."
  (declare (type microblaze cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) acc))
  (with-isa (microblaze)
    (if (= (reg-field msr vm) 0)
        va
        (let ((idx (mb-tlb-find cpu va)))
          (declare (type (unsigned-byte 8) idx))
          (if (= idx 64)
              (progn
                (setf (mb-ear cpu) va)
                (if (= acc 2)
                    (progn (setf (mb-esr cpu) +esr-ec-itlb-miss+)
                           (raise :itlb-miss))
                    (progn (setf (mb-esr cpu) (logior +esr-ec-dtlb-miss+
                                                      (if (= acc 1) #x0800 0)))
                           (raise :dtlb-miss)))
                0)
              (let* ((hi (aref (mb-utlb-hi cpu) idx))
                     (lo (aref (mb-utlb-lo cpu) idx))
                     (um (reg-field msr um))
                     (zsel (bit-field lo 4 4))
                     (zmode (mb-zpr-mode (mb-zpr cpu) zsel))
                     (wr (bit-at lo 8))
                     (ex (bit-at lo 9))
                     (diz 0)
                     (ok 1))
                (declare (type (unsigned-byte 32) hi lo)
                         (type (unsigned-byte 8) um zsel zmode wr ex diz ok))
                (cond
                  ;; Zone 0: user always denied (DIZ=1); kernel uses WR/EX
                  ((= zmode 0)
                   (if (/= um 0)
                       (setf ok 0 diz 1)
                       (when (or (and (= acc 1) (= wr 0))
                                 (and (= acc 2) (= ex 0)))
                         (setf ok 0))))
                  ;; Zone 1: both user and kernel governed by WR/EX
                  ((= zmode 1)
                   (when (or (and (= acc 1) (= wr 0))
                             (and (= acc 2) (= ex 0)))
                     (setf ok 0)))
                  ;; Zone 2: kernel full R/W/X; user governed by WR/EX
                  ((= zmode 2)
                   (when (and (/= um 0)
                              (or (and (= acc 1) (= wr 0))
                                  (and (= acc 2) (= ex 0))))
                     (setf ok 0)))
                  ;; Zone 3: both user and kernel full R/W/X
                  (t nil))
                (if (= ok 0)
                    (progn
                      (setf (mb-ear cpu) va)
                      (if (= acc 2)
                          (progn (setf (mb-esr cpu) (logior +esr-ec-iprot+
                                                            (if (/= diz 0) #x0400 0)))
                                 (raise :iprot))
                          (progn (setf (mb-esr cpu) (logior +esr-ec-dprot+
                                                            (if (= acc 1) #x0800 0)
                                                            (if (/= diz 0) #x0400 0)))
                                 (raise :dprot)))
                      0)
                    (let ((mask (mb-tlb-page-mask hi)))
                      (declare (type (unsigned-byte 32) mask))
                      (logior (logand lo mask)
                              (logand va (wrap 32 (lognot mask))))))))))))

;;; ---- Stack protection check (SLR / SHR) -----------------------------------

(defun mb-check-stack (cpu)
  "Check r1 against [SLR, SHR] when stack protection is active (SLR < SHR)."
  (declare (type microblaze cpu))
  (let ((slr (mb-slr cpu))
        (shr (mb-shr cpu)))
    (declare (type (unsigned-byte 32) slr shr))
    (when (< slr shr)
      (let ((sp (aref (mb-r cpu) 1)))
        (declare (type (unsigned-byte 32) sp))
        (when (or (< sp slr) (> sp shr))
          (setf (mb-ear cpu) sp
                (mb-esr cpu) +esr-ec-stack-prot+)
          (with-isa (microblaze) (raise :stack-prot))))))
  nil)

;;; ---- Virtual-address load/store/fetch wrappers ----------------------------

(defun mb-vload (cpu n va)
  "Translate VA for load and read N bits in native byte order (no-op on fault)."
  (declare (type microblaze cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 32) va))
  (let ((pa (mb-mmu-translate cpu va 0)))
    (if (= (mb-exc cpu) 0)
        (mb-load n pa)
        0)))

(defun mb-vload-rev (cpu n va)
  "Translate VA for load and read N bits in reversed byte order (no-op on fault)."
  (declare (type microblaze cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 32) va))
  (let ((pa (mb-mmu-translate cpu va 0)))
    (if (= (mb-exc cpu) 0)
        (mb-load-rev n pa)
        0)))

(defun mb-vstore (cpu n va val)
  "Translate VA for store and write N bits in native byte order (no-op on fault)."
  (declare (type microblaze cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 32) va val))
  (let ((pa (mb-mmu-translate cpu va 1)))
    (when (= (mb-exc cpu) 0)
      (mb-store n pa val)))
  nil)

(defun mb-vstore-rev (cpu n va val)
  "Translate VA for store and write N bits in reversed byte order (no-op on fault)."
  (declare (type microblaze cpu) (type (unsigned-byte 8) n) (type (unsigned-byte 32) va val))
  (let ((pa (mb-mmu-translate cpu va 1)))
    (when (= (mb-exc cpu) 0)
      (mb-store-rev n pa val)))
  nil)

(defun mb-vfetch (cpu va)
  "Translate VA for instruction fetch and read 32-bit instruction word."
  (declare (type microblaze cpu) (type (unsigned-byte 32) va))
  (let ((pa (mb-mmu-translate cpu va 2)))
    (if (= (mb-exc cpu) 0)
        (mb-load 32 pa)
        0)))

;;; ---- Declarative SPR table macro (MFS / MTS) ------------------------------

(defmacro def-mb-spr-table (&body entries)
  "Generate MB-SPR-READ and MB-SPR-WRITE from a declarative SPR specification.
   Each entry is (const-expr :read read-form [:write write-form])."
  `(progn
     (defun mb-spr-read (cpu idx)
       "Read MicroBlaze special-purpose register IDX ([MBREF] MFS)."
       (declare (type microblaze cpu) (type (unsigned-byte 16) idx))
       (cond
         ,@(mapcar (lambda (e)
                     `((= idx ,(first e)) ,(getf (rest e) :read)))
                   entries)
         ((and (>= idx +spr-pvr0+) (<= idx #x200C))
          (aref (mb-pvr cpu) (- idx +spr-pvr0+)))
         (t (aref (mb-spr cpu) (logand idx #x3F)))))
     (defun mb-spr-write (cpu idx val)
       "Write MicroBlaze special-purpose register IDX ([MBREF] MTS)."
       (declare (type microblaze cpu) (type (unsigned-byte 16) idx) (type (unsigned-byte 32) val))
       (let ((v (wrap 32 val)))
         (declare (type (unsigned-byte 32) v))
         (cond
           ,@(loop for e in entries
                   for wf = (getf (rest e) :write :__ro__)
                   collect `((= idx ,(first e)) ,(if (eq wf :__ro__) nil wf)))
           ((and (>= idx +spr-pvr0+) (<= idx #x200C)) nil)
           (t (setf (aref (mb-spr cpu) (logand idx #x3F)) v))))
       nil)))

(def-mb-spr-table
  (+spr-pc+    :read (mb-pc cpu))
  (+spr-msr+   :read (mb-msr cpu)
               :write (let ((cbit (bit-at v 2)))
                        (setf (mb-msr cpu) (dpb cbit (byte 1 31) (logandc2 v #x400)))))
  (+spr-ear+   :read (mb-ear cpu)   :write (setf (mb-ear cpu) v))
  (+spr-esr+   :read (mb-esr cpu)   :write (setf (mb-esr cpu) v))
  (+spr-fsr+   :read (mb-fsr cpu)   :write (setf (mb-fsr cpu) (logand v #x1F)))
  (+spr-btr+   :read (mb-btr cpu)   :write (setf (mb-btr cpu) v))
  (+spr-edr+   :read (mb-edr cpu)   :write (setf (mb-edr cpu) v))
  (+spr-slr+   :read (mb-slr cpu)   :write (setf (mb-slr cpu) v))
  (+spr-shr+   :read (mb-shr cpu)   :write (setf (mb-shr cpu) v))
  (+spr-pid+   :read (logand (mb-pid cpu) #xFF)
               :write (setf (mb-pid cpu) (logand v #xFF)))
  (+spr-zpr+   :read (mb-zpr cpu)   :write (setf (mb-zpr cpu) v))
  (+spr-tlbx+  :read (mb-tlbx cpu)
               :write (setf (mb-tlbx cpu) (logand v #x8000003F)))
  (+spr-tlblo+ :read (let* ((i (logand (mb-tlbx cpu) #x3F))
                            (lo (aref (mb-utlb-lo cpu) i)))
                       (setf (mb-tlblo cpu) lo)
                       lo)
               :write (let ((i (logand (mb-tlbx cpu) #x3F)))
                        (setf (mb-tlblo cpu) v)
                        (setf (aref (mb-utlb-lo cpu) i) v)))
  (+spr-tlbhi+ :read (let* ((i (logand (mb-tlbx cpu) #x3F))
                            (hi (aref (mb-utlb-hi cpu) i)))
                       (setf (mb-pid cpu) (aref (mb-utlb-tid cpu) i))
                       (setf (mb-tlbhi cpu) hi)
                       hi)
               :write (let ((i (logand (mb-tlbx cpu) #x3F)))
                        (setf (mb-tlbhi cpu) v)
                        (setf (aref (mb-utlb-hi cpu) i) v)
                        (setf (aref (mb-utlb-tid cpu) i) (logand (mb-pid cpu) #xFF))))
  (+spr-tlbsx+ :read 0
               :write (mb-tlb-search cpu v)))
