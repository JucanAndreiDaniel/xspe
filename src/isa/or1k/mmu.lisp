;;;; mmu.lisp - OpenRISC 1000 DMMU/IMMU 64-entry TLB and 2-level hardware page-table walk.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [OR1KARCH] chapters 9-10 (DMMU, IMMU, ATB/hardware TLB reload),
;;;; [QEMU] target/openrisc/mmu.c (facts only):
;;;;   - 8 KiB pages (13 offset bits); 64-set direct-mapped DTLB and ITLB indexed by VA[18:13].
;;;;   - Match Register (MR): VPN[31:13], CID[4:1] (checked when SR.CE=1), V[0].
;;;;   - DTLB Translate Register (TR): PPN[31:13], SRE[9], SWE[8], URE[7], UWE[6], D[5], A[4], ...
;;;;   - ITLB Translate Register (TR): PPN[31:13], UXE[7], SXE[6], D[5], A[4], ...
;;;;   - 2-level page table walk when DMMUCR/IMMUCR[31:10] != 0:
;;;;       L1: base = CR & #xFFFFFC00, idx = VA[31:24] (256 entries x 4B = 1 KiB);
;;;;           bit 0 = Present (V), bit 9 = Last (16 MiB huge page leaf).
;;;;       L2: base = L1_desc & #xFFFFE000, idx = VA[23:13] (2048 entries x 4B = 8 KiB);
;;;;           bit 0 = Present (V), PPN[31:13], fills TLB MR/TR on hit.
;;;;   - On miss/fault: sets EEAR = VA and raises :dtlb-miss / :itlb-miss / :dpf / :ipf.

(in-package :isa.or1k)

;;; ---- Macro-generated 64-entry DMMU and IMMU TLB + 2-level walk -------------

(defmacro defor1k-tlb (kind mr-acc tr-acc cr-acc miss-kind pf-kind is-dmmu)
  "Generate invalidate, 2-level walk, and translate functions for OR1K DMMU or IMMU."
  (let ((inv-fn   (intern (format nil "OR1K-~ATLB-INV" kind) :isa.or1k))
        (walk-fn  (intern (format nil "OR1K-~AMMU-WALK" kind) :isa.or1k))
        (xlate-fn (intern (format nil "OR1K-~AMMU-TRANSLATE" kind) :isa.or1k)))
    `(progn
       (defun ,inv-fn (cpu va)
         "Invalidate TLB entry matching VA (DTLBEIR / ITLBEIR write)."
         (declare (type or1k cpu) (type u32 va))
         (let* ((idx (bit-field va 13 6))
                (mr (aref (,mr-acc cpu) idx)))
           (when (and (/= (logand mr 1) 0)
                      (= (logand mr #xFFFFE000) (logand va #xFFFFE000)))
             (setf (aref (,mr-acc cpu) idx) (logandc2 mr 1))))
         nil)

       (defun ,walk-fn (cpu va)
         "2-level OpenRISC page-table walk from CR[31:10]; refills TLB and returns 1 on hit, 0 on miss."
         (declare (type or1k cpu) (type u32 va))
         (let ((l1-base (logand (,cr-acc cpu) #xFFFFFC00)))
           (when (= l1-base 0)
             (return-from ,walk-fn 0))
           (let* ((l1-idx (bit-field va 24 8))
                  (l1-addr (wrap 32 (+ l1-base (ash l1-idx 2))))
                  (l1-desc (or1k-load 32 l1-addr)))
             (when (= (logand l1-desc 1) 0)
               (return-from ,walk-fn 0))
             (let ((idx (bit-field va 13 6))
                   (cid (if (/= (logand (or1k-sr cpu) +sr-ce+) 0)
                            (ash (bit-field (or1k-sr cpu) 28 4) 1)
                            0)))
               (if (/= (bit-at l1-desc 9) 0)
                   ;; Level-1 huge page (16 MiB): synthesize 8 KiB TLB entry for VA's page
                   (let* ((ppn (logior (logand l1-desc #xFF000000) (logand va #x00FFE000)))
                          (mr (logior (logand va #xFFFFE000) cid 1))
                          (tr (logior ppn (logand l1-desc #x000003FF))))
                     (setf (aref (,mr-acc cpu) idx) mr
                           (aref (,tr-acc cpu) idx) tr)
                     1)
                   ;; Level-2 walk: 11-bit index VA[23:13] in 8 KiB L2 table
                   (let* ((l2-base (logand l1-desc #xFFFFE000))
                          (l2-idx (bit-field va 13 11))
                          (l2-addr (wrap 32 (+ l2-base (ash l2-idx 2))))
                          (l2-desc (or1k-load 32 l2-addr)))
                     (when (= (logand l2-desc 1) 0)
                       (return-from ,walk-fn 0))
                     (let ((mr (logior (logand va #xFFFFE000) cid 1))
                           (tr (logior (logand l2-desc #xFFFFE000) (logand l2-desc #x000003FF))))
                       (setf (aref (,mr-acc cpu) idx) mr
                             (aref (,tr-acc cpu) idx) tr)
                       1)))))))

       (defun ,xlate-fn (cpu va write-p)
         "Translate 32-bit VA through OR1K MMU (WRITE-P 0=read/exec, 1=write) -> 32-bit PA."
         (declare (type or1k cpu) (type u32 va) (type u8 write-p))
         (let* ((sr (or1k-sr cpu))
                (idx (bit-field va 13 6))
                (mr (aref (,mr-acc cpu) idx))
                (cid-ok (or (= (logand sr +sr-ce+) 0)
                            (= (bit-field mr 1 4) (bit-field sr 28 4))))
                (hit (and (/= (logand mr 1) 0)
                          (= (logand mr #xFFFFE000) (logand va #xFFFFE000))
                          cid-ok)))
           (unless hit
             (when (= (,walk-fn cpu va) 0)
               (setf (or1k-eear cpu) va)
               (with-isa (or1k) (raise ,miss-kind))
               (return-from ,xlate-fn 0)))
           (let* ((tr (aref (,tr-acc cpu) idx))
                  (sup (/= (logand sr +sr-sm+) 0))
                  (ok ,(if is-dmmu
                           `(if sup
                                (if (/= write-p 0) (/= (bit-at tr 8) 0) (/= (bit-at tr 9) 0))
                                (if (/= write-p 0) (/= (bit-at tr 6) 0) (/= (bit-at tr 7) 0)))
                           `(if sup
                                (/= (bit-at tr 6) 0)
                                (/= (bit-at tr 7) 0)))))
             (declare (ignorable write-p))
             (unless ok
               (setf (or1k-eear cpu) va)
               (with-isa (or1k) (raise ,pf-kind))
               (return-from ,xlate-fn 0))
             (logior (logand tr #xFFFFE000) (logand va #x00001FFF))))))))

(defor1k-tlb d or1k-dtlbmr or1k-dtlbtr or1k-dmmucr :dtlb-miss :dpf t)
(defor1k-tlb i or1k-itlbmr or1k-itlbtr or1k-immucr :itlb-miss :ipf nil)

;;; ---- System-Mode MMU-Translated Loads, Stores & Instruction Fetch ----------

(defun or1k-sys-load (cpu bits va)
  "System-mode big-endian load of BITS (8/16/32) from VA through DMMU when SR.DME=1."
  (declare (type or1k cpu) (type u8 bits) (type u32 va))
  (let ((bytes (ash bits -3)))
    (when (and (> bytes 1) (/= (logand va (- bytes 1)) 0))
      (setf (or1k-eear cpu) va)
      (with-isa (or1k) (raise :align))
      (return-from or1k-sys-load 0))
    (let ((pa (if (/= (logand (or1k-sr cpu) +sr-dme+) 0)
                  (or1k-dmmu-translate cpu va 0)
                  va)))
      (if (/= (or1k-exc cpu) 0)
          0
          (case bits
            (8  (or1k-load 8 pa))
            (16 (or1k-load 16 pa))
            (t  (or1k-load 32 pa)))))))

(defun or1k-sys-store (cpu bits va val)
  "System-mode big-endian store of BITS (8/16/32) VAL to VA through DMMU when SR.DME=1."
  (declare (type or1k cpu) (type u8 bits) (type u32 va val))
  (let ((bytes (ash bits -3)))
    (when (and (> bytes 1) (/= (logand va (- bytes 1)) 0))
      (setf (or1k-eear cpu) va)
      (with-isa (or1k) (raise :align))
      (return-from or1k-sys-store nil))
    (let ((pa (if (/= (logand (or1k-sr cpu) +sr-dme+) 0)
                  (or1k-dmmu-translate cpu va 1)
                  va)))
      (when (= (or1k-exc cpu) 0)
        (case bits
          (8  (or1k-store 8 pa (wrap 8 val)))
          (16 (or1k-store 16 pa (wrap 16 val)))
          (t  (or1k-store 32 pa (wrap 32 val)))))))
  nil)

(defun or1k-sys-fetch (cpu pc)
  "Fetch 32-bit big-endian instruction word at PC through IMMU when SR.IME=1."
  (declare (type or1k cpu) (type u32 pc))
  (when (/= (logand pc 3) 0)
    (setf (or1k-eear cpu) pc)
    (with-isa (or1k) (raise :align))
    (return-from or1k-sys-fetch 0))
  (let ((pa (if (/= (logand (or1k-sr cpu) +sr-ime+) 0)
                (or1k-immu-translate cpu pc 0)
                pc)))
    (if (/= (or1k-exc cpu) 0)
        0
        (or1k-load 32 pa))))
