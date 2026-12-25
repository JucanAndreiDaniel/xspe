;;;; mmu.lisp - Alpha AXP 3-level/4-level page-table walk, KSEG, and 64-entry ITB/DTB translation.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AAH] Part II-A ch. 3 (Memory Management), [EV4HRM] [EV5HRM] [EV6HRM],
;;;; [QEMU] target/alpha/helper.c (facts only):
;;;;   - 8 KiB pages (13 offset bits); PTE is 64 bits:
;;;;       V[0], FOR[1], FOW[2], FOE[3], ASM[4] (global), GH[6:5] (8^GH pages: 8K/64K/512K/4M),
;;;;       KRE[8], ERE[9], SRE[10], URE[11], KWE[12], EWE[13], SWE[14], UWE[15], PFN[63:32].
;;;;   - 3-level walk (43-bit sign-extended VA, va-48=0): L1 VA[42:33], L2 VA[32:23], L3 VA[22:13].
;;;;   - 4-level walk (48-bit sign-extended VA, va-48=1, EV6): L0 VA[52:43], L1 VA[42:33],
;;;;     L2 VA[32:23], L3 VA[22:13].
;;;;   - KSEG (Kernel mode CM=0): #xFFFFFC0000000000..#xFFFFFDFFFFFFFFFF maps directly to
;;;;     PA = VA & #x000000FFFFFFFFFF (40-bit / 43-bit physical).
;;;;   - Separate 64-entry ITB (instruction) and 64-entry DTB (data) with ASN + ASM + GH support.

(in-package :isa.alpha)

;;; ---- PTE & MM_STAT bit definitions -----------------------------------------

(defconstant +pte-v+   #x0001) ; Valid
(defconstant +pte-for+ #x0002) ; Fault On Read
(defconstant +pte-fow+ #x0004) ; Fault On Write
(defconstant +pte-foe+ #x0008) ; Fault On Execute
(defconstant +pte-asm+ #x0010) ; Address Space Match (global across ASNs)

(defconstant +mm-stat-wr+       #x0001) ; 1 = write access
(defconstant +mm-stat-acv+      #x0002) ; Access Control Violation
(defconstant +mm-stat-for+      #x0004) ; Fault On Read
(defconstant +mm-stat-fow+      #x0008) ; Fault On Write
(defconstant +mm-stat-dtb-miss+ #x10000)

(defun alpha-gh-mask (pte)
  "Return VA page mask for PTE Granularity Hint GH[6:5] (0=8K, 1=64K, 2=512K, 3=4M)."
  (declare (type u64 pte))
  (case (bit-field pte 5 2)
    (0 #xFFFFFFFFFFFFE000)
    (1 #xFFFFFFFFFFFF0000)
    (2 #xFFFFFFFFFFF80000)
    (t #xFFFFFFFFFFC00000)))

(defun alpha-va-canonical-p (cpu va)
  "Return 1 if VA is sign-extended canonical for 43-bit (va-48=0) or 48-bit (va-48=1) VA, else 0."
  (declare (type alpha cpu) (type u64 va))
  (if (= (alpha-va-48 cpu) 0)
      (let ((hi (bit-field va 42 22)))
        (if (or (= hi 0) (= hi #x3FFFFF)) 1 0))
      (let ((hi (bit-field va 47 17)))
        (if (or (= hi 0) (= hi #x1FFFF)) 1 0))))

(defun alpha-kseg-p (cpu va)
  "Return 1 if VA lies in Alpha KSEG (#xFFFFFC0000000000..#xFFFFFDFFFFFFFFFF, or 48-bit KSEG)."
  (declare (type alpha cpu) (type u64 va))
  (if (= (alpha-va-48 cpu) 0)
      (if (= (bit-field va 41 23) #x7FFFFE) 1 0)
      (if (= (bit-field va 46 18) #x3FFFE) 1 0)))

;;; ---- Macro-generated 64-entry ITB and DTB ----------------------------------

(defmacro defalpha-tlb (kind tag-acc pte-acc asn-acc ptr-acc)
  "Generate 64-entry Alpha TLB lookup, insert, IA, IAP, and IS operations for ITB or DTB."
  (let ((find-fn (intern (format nil "ALPHA-~ATB-FIND" kind) :isa.alpha))
        (ins-fn  (intern (format nil "ALPHA-~ATB-INSERT" kind) :isa.alpha))
        (ia-fn   (intern (format nil "ALPHA-~ATB-IA" kind) :isa.alpha))
        (iap-fn  (intern (format nil "ALPHA-~ATB-IAP" kind) :isa.alpha))
        (is-fn   (intern (format nil "ALPHA-~ATB-IS" kind) :isa.alpha)))
    `(progn
       (defun ,find-fn (cpu va)
         "Search 64-entry TLB for VA under current ASN; -> index 0..63 on hit, 64 on miss."
         (declare (type alpha cpu) (type u64 va))
         (let ((hit 64)
               (asn (alpha-asn cpu))
               (tags (,tag-acc cpu))
               (ptes (,pte-acc cpu))
               (asns (,asn-acc cpu)))
           (declare (type u8 hit asn))
           (dotimes (i +alpha-tlb-entries+)
             (let ((pte (aref ptes i)))
               (when (and (= hit 64) (/= (logand pte +pte-v+) 0))
                 (let ((mask (alpha-gh-mask pte)))
                   (when (and (= (logand va mask) (logand (aref tags i) mask))
                              (or (/= (logand pte +pte-asm+) 0)
                                  (= (aref asns i) asn)))
                     (setq hit i))))))
           hit))

       (defun ,ins-fn (cpu va pte asn)
         "Insert (VA, PTE, ASN) into the 64-entry TLB."
         (declare (type alpha cpu) (type u64 va pte) (type u8 asn))
         (let ((idx (logand (,ptr-acc cpu) 63)))
           (setf (aref (,tag-acc cpu) idx) (logand va #xFFFFFFFFFFFFE000)
                 (aref (,pte-acc cpu) idx) pte
                 (aref (,asn-acc cpu) idx) asn
                 (,ptr-acc cpu) (logand (+ idx 1) 63)))
         0)

       (defun ,ia-fn (cpu)
         "Invalidate all entries in this TLB (ITB_IA / DTB_IA)."
         (declare (type alpha cpu))
         (let ((ptes (,pte-acc cpu)))
           (dotimes (i +alpha-tlb-entries+)
             (setf (aref ptes i) 0)))
         0)

       (defun ,iap-fn (cpu)
         "Invalidate all non-ASM (process) entries in this TLB (ITB_IAP / DTB_IAP)."
         (declare (type alpha cpu))
         (let ((ptes (,pte-acc cpu)))
           (dotimes (i +alpha-tlb-entries+)
             (when (= (logand (aref ptes i) +pte-asm+) 0)
               (setf (aref ptes i) 0))))
         0)

       (defun ,is-fn (cpu va)
         "Invalidate single VA entry matching current ASN or ASM (ITB_IS / DTB_IS)."
         (declare (type alpha cpu) (type u64 va))
         (let ((asn (alpha-asn cpu))
               (tags (,tag-acc cpu))
               (ptes (,pte-acc cpu))
               (asns (,asn-acc cpu)))
           (dotimes (i +alpha-tlb-entries+)
             (let ((pte (aref ptes i)))
               (when (/= (logand pte +pte-v+) 0)
                 (let ((mask (alpha-gh-mask pte)))
                   (when (and (= (logand va mask) (logand (aref tags i) mask))
                              (or (/= (logand pte +pte-asm+) 0)
                                  (= (aref asns i) asn)))
                     (setf (aref ptes i) 0)))))))
         0))))

(defalpha-tlb i alpha-itb-tag alpha-itb-pte alpha-itb-asn alpha-itb-ptr)
(defalpha-tlb d alpha-dtb-tag alpha-dtb-pte alpha-dtb-asn alpha-dtb-ptr)

;;; ---- 3-level & 4-level Alpha Page-Table Walk -------------------------------

(defun alpha-pt-walk (cpu va)
  "Walk Alpha 3-level (va-48=0) or 4-level (va-48=1) page tables from PTBR for VA.
Returns the leaf 64-bit PTE (with V=1 on success, or V=0 on invalid intermediate/leaf PTE)."
  (declare (type alpha cpu) (type u64 va))
  (when (= (alpha-va-canonical-p cpu va) 0)
    (return-from alpha-pt-walk 0))
  (let ((table-pfn (alpha-ptbr cpu)))
    (declare (type u64 table-pfn))
    ;; Optional Level 0 for 48-bit VA (EV6 VA_48): index = VA[52:43] (canonical sign-extended)
    (when (/= (alpha-va-48 cpu) 0)
      (let* ((l0-idx (bit-field va 43 10))
             (l0-pa (wrap 64 (+ (wrap 64 (ash table-pfn 13)) (ash l0-idx 3))))
             (l0-pte (mem-read 64 l0-pa :le)))
        (declare (type u64 l0-idx l0-pa l0-pte))
        (when (= (logand l0-pte +pte-v+) 0)
          (return-from alpha-pt-walk 0))
        (setq table-pfn (bit-field l0-pte 32 32))))
    ;; Level 1: VA[42:33]
    (let* ((l1-idx (bit-field va 33 10))
           (l1-pa (wrap 64 (+ (wrap 64 (ash table-pfn 13)) (ash l1-idx 3))))
           (l1-pte (mem-read 64 l1-pa :le)))
      (declare (type u64 l1-idx l1-pa l1-pte))
      (when (= (logand l1-pte +pte-v+) 0)
        (return-from alpha-pt-walk 0))
      ;; Level 2: VA[32:23]
      (let* ((l2-pfn (bit-field l1-pte 32 32))
             (l2-idx (bit-field va 23 10))
             (l2-pa (wrap 64 (+ (wrap 64 (ash l2-pfn 13)) (ash l2-idx 3))))
             (l2-pte (mem-read 64 l2-pa :le)))
        (declare (type u64 l2-pfn l2-idx l2-pa l2-pte))
        (when (= (logand l2-pte +pte-v+) 0)
          (return-from alpha-pt-walk 0))
        ;; Level 3: VA[22:13] -> leaf PTE
        (let* ((l3-pfn (bit-field l2-pte 32 32))
               (l3-idx (bit-field va 13 10))
               (l3-pa (wrap 64 (+ (wrap 64 (ash l3-pfn 13)) (ash l3-idx 3)))))
          (declare (type u64 l3-pfn l3-idx l3-pa))
          (mem-read 64 l3-pa :le))))))

;;; ---- Permission Checking & Full MMU Translation ----------------------------

(defun alpha-record-mm-fault (cpu va access exc stat-bits)
  "Record VA, MM_STAT, FADDR and pending EXC on CPU; returns 0."
  (declare (type alpha cpu) (type u64 va stat-bits) (type u8 access) (type u16 exc))
  (setf (alpha-va cpu) va
        (alpha-faddr cpu) va
        (alpha-mm-stat cpu) (logior stat-bits (if (= access 1) +mm-stat-wr+ 0))
        (alpha-exc cpu) exc)
  0)

(defun alpha-check-pte (cpu va pte cm access)
  "Check Alpha PTE validity, CM read/write permissions (KRE..URE/KWE..UWE), and FOR/FOW/FOE.
Returns 0 on success; records fault and returns 1 on failure."
  (declare (type alpha cpu) (type u64 va pte) (type u8 cm access))
  (let* ((m2 (logand cm 3))
         (r-ok (/= (logand (ash pte (- (+ 8 m2))) 1) 0))
         (w-ok (/= (logand (ash pte (- (+ 12 m2))) 1) 0)))
    (cond
      ((= (logand pte +pte-v+) 0)
       (alpha-record-mm-fault cpu va access +exc-acv+ +mm-stat-acv+) 1)
      ((and (= access 1) (not w-ok))
       (alpha-record-mm-fault cpu va access +exc-acv+ +mm-stat-acv+) 1)
      ((and (/= access 1) (not r-ok))
       (alpha-record-mm-fault cpu va access +exc-acv+ +mm-stat-acv+) 1)
      ((and (= access 0) (/= (logand pte +pte-for+) 0))
       (alpha-record-mm-fault cpu va access +exc-for+ +mm-stat-for+) 1)
      ((and (= access 1) (/= (logand pte +pte-fow+) 0))
       (alpha-record-mm-fault cpu va access +exc-fow+ +mm-stat-fow+) 1)
      ((and (= access 2) (/= (logand pte +pte-foe+) 0))
       (alpha-record-mm-fault cpu va access +exc-foe+ 0) 1)
      (t 0))))

(defun alpha-mmu-translate (cpu va access cm walk-on-miss)
  "Translate 64-bit VA for ACCESS (0=read, 1=write, 2=fetch) in mode CM (0=K..3=U).
When WALK-ON-MISS is non-zero, performs 3/4-level page-table walk and refills ITB/DTB on miss;
otherwise raises +exc-itb-miss+ / +exc-dtb-miss-single+ for PALcode software refill."
  (declare (type alpha cpu) (type u64 va) (type u8 access cm walk-on-miss))
  (when (= (alpha-mmu-en cpu) 0)
    (return-from alpha-mmu-translate va))
  ;; KSEG superpage direct physical mapping (Kernel mode only)
  (when (/= (alpha-kseg-p cpu va) 0)
    (if (= (logand cm 3) 0)
        (return-from alpha-mmu-translate (logand va #x000000FFFFFFFFFF))
        (progn
          (alpha-record-mm-fault cpu va access +exc-acv+ +mm-stat-acv+)
          (return-from alpha-mmu-translate 0))))
  ;; Canonical VA check
  (when (= (alpha-va-canonical-p cpu va) 0)
    (alpha-record-mm-fault cpu va access +exc-acv+ +mm-stat-acv+)
    (return-from alpha-mmu-translate 0))
  ;; TLB lookup (ITB for fetch, DTB for load/store)
  (let* ((is-i (= access 2))
         (idx (if is-i (alpha-itb-find cpu va) (alpha-dtb-find cpu va)))
         (pte 0))
    (declare (type u8 idx) (type u64 pte))
    (if (< idx +alpha-tlb-entries+)
        (setq pte (if is-i (aref (alpha-itb-pte cpu) idx) (aref (alpha-dtb-pte cpu) idx)))
        (if (= walk-on-miss 0)
            (progn
              (alpha-record-mm-fault cpu va access
                                     (if is-i +exc-itb-miss+ +exc-dtb-miss-single+)
                                     (if is-i 0 +mm-stat-dtb-miss+))
              (return-from alpha-mmu-translate 0))
            (progn
              (setq pte (alpha-pt-walk cpu va))
              (when (= (logand pte +pte-v+) 0)
                (alpha-record-mm-fault cpu va access
                                       (if is-i +exc-itb-miss+ +exc-dtb-miss-single+)
                                       +mm-stat-acv+)
                (return-from alpha-mmu-translate 0))
              (if is-i
                  (alpha-itb-insert cpu va pte (alpha-asn cpu))
                  (alpha-dtb-insert cpu va pte (alpha-asn cpu))))))
    ;; Permission & Fault-On checks
    (when (/= (alpha-check-pte cpu va pte cm access) 0)
      (return-from alpha-mmu-translate 0))
    ;; Assemble physical address: (PFN << 13) masked by GH + page offset
    (let* ((mask (alpha-gh-mask pte))
           (pfn (bit-field pte 32 32))
           (pbase (logand (wrap 64 (ash pfn 13)) mask))
           (off (logand va (wrap 64 (lognot mask)))))
      (declare (type u64 mask pfn pbase off))
      (logior pbase off))))

;;; ---- System-Mode MMU-Translated Memory Accesses ----------------------------

(defun alpha-sys-load (cpu bits va)
  "System-mode little-endian load of BITS (8/16/32/64) from VA through Alpha D-MMU."
  (declare (type alpha cpu) (type u8 bits) (type u64 va))
  (let ((bytes (ash bits -3)))
    (when (and (> bytes 1) (/= (logand va (- bytes 1)) 0))
      (setf (alpha-faddr cpu) va (alpha-va cpu) va (alpha-exc cpu) +exc-unalign-load+)
      (return-from alpha-sys-load 0))
    (let* ((cm (bit-field (alpha-ps cpu) 3 2))
           (pa (alpha-mmu-translate cpu va 0 cm 1)))
      (if (/= (alpha-exc cpu) 0)
          0
          (case bits
            (8  (mem-read 8 pa :le))
            (16 (mem-read 16 pa :le))
            (32 (mem-read 32 pa :le))
            (t  (mem-read 64 pa :le)))))))

(defun alpha-sys-store (cpu bits va val)
  "System-mode little-endian store of BITS (8/16/32/64) VAL to VA through Alpha D-MMU."
  (declare (type alpha cpu) (type u8 bits) (type u64 va val))
  (let ((bytes (ash bits -3)))
    (when (and (> bytes 1) (/= (logand va (- bytes 1)) 0))
      (setf (alpha-faddr cpu) va (alpha-va cpu) va (alpha-exc cpu) +exc-unalign-store+)
      (return-from alpha-sys-store 0))
    (let* ((cm (bit-field (alpha-ps cpu) 3 2))
           (pa (alpha-mmu-translate cpu va 1 cm 1)))
      (when (= (alpha-exc cpu) 0)
        (case bits
          (8  (mem-write 8 pa (wrap 8 val) :le))
          (16 (mem-write 16 pa (wrap 16 val) :le))
          (32 (mem-write 32 pa (wrap 32 val) :le))
          (t  (mem-write 64 pa (wrap 64 val) :le))))))
  0)

(defun alpha-sys-fetch (cpu pc)
  "Fetch 32-bit little-endian instruction word at PC (bypasses MMU in PAL mode PC<0>=1)."
  (declare (type alpha cpu) (type u64 pc))
  (let ((aligned (logandc2 pc 3)))
    (if (or (/= (logand pc 1) 0) (= (alpha-mmu-en cpu) 0))
        (mem-read 32 aligned :le)
        (let* ((cm (bit-field (alpha-ps cpu) 3 2))
               (pa (alpha-mmu-translate cpu aligned 2 cm 1)))
          (if (/= (alpha-exc cpu) 0)
              0
              (mem-read 32 pa :le))))))
