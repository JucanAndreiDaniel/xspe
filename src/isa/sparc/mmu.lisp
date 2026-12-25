;;;; mmu.lisp - SPARC v8 SRMMU (3-level page-table walk + TLB) and SPARC v9 sun4u I-MMU/D-MMU TLB & ASI spaces.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; SPARC v8 Reference MMU (SRMMU) [SPARC8] Appendix H, [QEMU] target/sparc/mmu_helper.c (facts only):
;;;;   - 3-level walk over 32-bit VA: L1 VA[31:24] (16 MiB), L2 VA[23:18] (256 KiB),
;;;;     L3 VA[17:12] (4 KiB), offset VA[11:0]. Context Table base = CTPR[31:2] << 6.
;;;;   - Entry Type ET[1:0]: 0 invalid, 1 PTD (next PA = PTP[31:2] << 6), 2 PTE leaf, 3 reserved.
;;;;   - PTE: PPN[31:8] (36-bit PA = PPN << 12), C[7], M[6], R[5], ACC[4:2], ET[1:0]=2.
;;;;   - ASI #x03 flush/probe, #x04 MMU registers, #x08..#x0B user/super insn/data, #x20..#x2F physical bypass.
;;;;
;;;; SPARC v9 sun4u (UltraSPARC) I-MMU and D-MMU [SPARC9], [QEMU] target/sparc/mmu_helper.c (facts only):
;;;;   - 64-entry I-TLB and 64-entry D-TLB; TTE: V[63], SIZE[62:61] (8K/64K/512K/4M), NFO[60], IE[59],
;;;;     PA[40:13], L[6], CP[5], CV[4], E[3], P[2] (priv), W[1] (write), G[0] (global).
;;;;   - LSUCR (ASI #x45): bit 2 = IM (IMMU enable), bit 3 = DM (DMMU enable).
;;;;   - ASI #x04/#x0C nucleus, #x10/#x11/#x18/#x19 as-if-user, #x14/#x15/#x1C/#x1D phys bypass,
;;;;     #x50/#x54..#x57 IMMU/ITLB/demap, #x58/#x5C..#x5F DMMU/DTLB/demap, #x80..#x8B primary/secondary.

(in-package :isa.sparc)

;;; ---- SPARC v8 SRMMU constants & access checks ------------------------------

(defconstant +srmmu-ctrl-e+  #x00000001) ; MMU Enable
(defconstant +srmmu-ctrl-nf+ #x00000002) ; No-Fault mode

(defconstant +srmmu-ft-none+   0)
(defconstant +srmmu-ft-inv+    1) ; Invalid address
(defconstant +srmmu-ft-prot+   2) ; Protection error
(defconstant +srmmu-ft-priv+   3) ; Privilege violation
(defconstant +srmmu-ft-trans+  4) ; Translation error (invalid PTD)

(defconstant +srmmu-et-inv+    0)
(defconstant +srmmu-et-ptd+    1)
(defconstant +srmmu-et-pte+    2)

;; Access code ACC[4:2] x (sup 0/1) x (access 0=load, 1=store, 2=fetch):
;; Returns 0=ok, +srmmu-ft-prot+, or +srmmu-ft-priv+ ([SPARC8] Table H-7).
(defun sparc-srmmu-check-acc (acc sup access)
  (declare (type u8 acc sup access))
  (if (= sup 0)
      ;; User mode
      (case acc
        (0 (if (= access 0) 0 +srmmu-ft-prot+))         ; R/-/-
        (1 (if (= access 2) +srmmu-ft-prot+ 0))         ; R/W/-
        (2 (if (= access 1) +srmmu-ft-prot+ 0))         ; R/-/X
        (3 0)                                           ; R/W/X
        (4 (if (= access 2) 0 +srmmu-ft-prot+))         ; -/-/X
        (5 (if (= access 0) 0 +srmmu-ft-prot+))         ; R/-/- (Super RW)
        (t +srmmu-ft-priv+))                            ; 6,7: Supervisor only
      ;; Supervisor mode
      (case acc
        (0 (if (= access 0) 0 +srmmu-ft-prot+))
        (1 (if (= access 2) +srmmu-ft-prot+ 0))
        (2 (if (= access 1) +srmmu-ft-prot+ 0))
        (3 0)
        (4 (if (= access 2) 0 +srmmu-ft-prot+))
        (5 (if (= access 2) +srmmu-ft-prot+ 0))         ; Super R/W
        (6 (if (= access 1) +srmmu-ft-prot+ 0))         ; Super R/X
        (t 0))))                                        ; 7: Super R/W/X

(defun sparc-srmmu-level-mask (level)
  "Return 32-bit VA tag mask for SRMMU page level (0=ctx/4G, 1=16M, 2=256K, 3=4K)."
  (declare (type u8 level))
  (case level
    (0 #x00000000)
    (1 #xFF000000)
    (2 #xFFFC0000)
    (t #xFFFFF000)))

(defun sparc-srmmu-record-fault (cpu va level sup access ft)
  "Update SRMMU FSR and FAR and raise :insn-access or :data-access (respecting NF on data load)."
  (declare (type sparc cpu) (type u32 va) (type u8 level sup access ft))
  (let* ((at (logior (if (= access 1) 4 0)
                     (if (= access 2) 2 0)
                     (if (/= sup 0) 1 0)))
         (old-fav (bit-at (sparc-srmmu-fsr cpu) 1))
         (ow (if (/= old-fav 0) 1 0))
         (fsr (logior (ash (logand level 3) 8)
                      (ash (logand at 7) 5)
                      (ash (logand ft 7) 2)
                      2 ; FAV=1
                      ow)))
    (setf (sparc-srmmu-fsr cpu) fsr
          (sparc-srmmu-far cpu) va
          (sparc-faddr cpu) va)
    ;; In No-Fault mode (CTRL.NF=1), data loads suppress the exception trap and return sentinel
    (if (and (= access 0) (/= (logand (sparc-srmmu-ctrl cpu) +srmmu-ctrl-nf+) 0))
        #x8000000000000000
        (progn
          (with-isa (sparc)
            (if (= access 2)
                (raise :insn-access)
                (raise :data-access)))
          0))))

(defun sparc-srmmu-tlb-lookup (cpu va ctx)
  "Search 64-entry SRMMU TLB for (VA, CTX); -> index 0..63 on hit, 64 on miss."
  (declare (type sparc cpu) (type u32 va ctx))
  (let ((hit 64)
        (tags (sparc-srmmu-tlb-tag cpu)))
    (declare (type u8 hit))
    (dotimes (i +sparc-tlb-entries+)
      (let ((tag (aref tags i)))
        (when (and (= hit 64) (/= (bit-at tag 63) 0))
          (let* ((lvl (bit-field tag 60 2))
                 (tctx (bit-field tag 32 28))
                 (tva (wrap 32 tag))
                 (mask (sparc-srmmu-level-mask lvl)))
            (when (and (= tctx (logand ctx #x0FFFFFFF))
                       (= (logand va mask) (logand tva mask)))
              (setq hit i))))))
    hit))

(defun sparc-srmmu-tlb-insert (cpu va ctx level pte)
  "Insert SRMMU translation into the 64-entry TLB."
  (declare (type sparc cpu) (type u32 va ctx pte) (type u8 level))
  (let* ((idx (logand (sparc-srmmu-tlb-ptr cpu) 63))
         (mask (sparc-srmmu-level-mask level))
         (lvl64 (logand level 3))
         (ctx64 (logand ctx #x0FFFFFFF))
         (tag (logior #x8000000000000000
                      (ash lvl64 60)
                      (ash ctx64 32)
                      (logand va mask))))
    (declare (type u8 idx) (type u32 mask) (type u64 lvl64 ctx64 tag))
    (setf (aref (sparc-srmmu-tlb-tag cpu) idx) tag
          (aref (sparc-srmmu-tlb-pte cpu) idx) pte
          (sparc-srmmu-tlb-ptr cpu) (logand (+ idx 1) 63)))
  nil)

(defun sparc-srmmu-flush (cpu va)
  "SRMMU flush (ASI #x03 store): VA[11:8] selects 0=page, 1=seg, 2=region, 3=ctx, 4=all."
  (declare (type sparc cpu) (type u32 va))
  (let ((kind (bit-field va 8 4))
        (ctx (logand (sparc-srmmu-ctx cpu) #x0FFFFFFF))
        (tags (sparc-srmmu-tlb-tag cpu)))
    (dotimes (i +sparc-tlb-entries+)
      (let ((tag (aref tags i)))
        (when (/= (bit-at tag 63) 0)
          (let* ((tctx (bit-field tag 32 28))
                 (tva (wrap 32 tag))
                 (match (case kind
                          (0 (and (= tctx ctx) (= (logand tva #xFFFFF000) (logand va #xFFFFF000))))
                          (1 (and (= tctx ctx) (= (logand tva #xFFFC0000) (logand va #xFFFC0000))))
                          (2 (and (= tctx ctx) (= (logand tva #xFF000000) (logand va #xFF000000))))
                          (3 (= tctx ctx))
                          (t t))))
            (when match
              (setf (aref tags i) 0)))))))
  nil)

(defun sparc-srmmu-walk (cpu va)
  "Walk SRMMU 3-level page table for 32-bit VA; returns packed u64:
bits[31:0] = PTE (0 on fault), bits[33:32] = level (0..3), bits[39:36] = fault type,
bits[63:40] = pte physical address >> 2 (for R/M updates)."
  (declare (type sparc cpu) (type u32 va))
  (let* ((ctx (sparc-srmmu-ctx cpu))
         (ctpr64 (logand (sparc-srmmu-ctpr cpu) #xFFFFFFFC))
         (ctpr-base (wrap 64 (ash ctpr64 4)))
         (pa (wrap 64 (+ ctpr-base (ash ctx 2))))
         (entry (sparc-load 32 pa))
         (et (logand entry 3))
         (lvl 0)
         (done 0)
         (ft 0))
    (declare (type u64 ctpr64 ctpr-base pa) (type u32 entry) (type u8 et lvl done ft))
    (cond
      ((= et +srmmu-et-pte+) (setq done 1))
      ((/= et +srmmu-et-ptd+) (setq ft +srmmu-ft-inv+ done 1)))
    ;; Levels 1 (VA[31:24]), 2 (VA[23:18]), 3 (VA[17:12])
    (loop while (and (= done 0) (< lvl 3))
          do (setq lvl (+ lvl 1))
             (let* ((idx (case lvl
                           (1 (bit-field va 24 8))
                           (2 (bit-field va 18 6))
                           (t (bit-field va 12 6))))
                    (ent64 (logand entry #xFFFFFFFC))
                    (base (wrap 64 (ash ent64 4))))
               (declare (type u64 ent64 base))
               (setq pa (wrap 64 (+ base (ash idx 2)))
                     entry (sparc-load 32 pa)
                     et (logand entry 3))
               (cond
                 ((= et +srmmu-et-pte+) (setq done 1))
                 ((= et +srmmu-et-ptd+)
                  (when (= lvl 3)
                    (setq ft +srmmu-ft-trans+ done 1)))
                 (t (setq ft +srmmu-ft-inv+ done 1)))))
    (let ((ft64 ft) (lvl64 lvl) (pa24 (logand (ash pa -2) #xFFFFFF)))
      (declare (type u64 ft64 lvl64 pa24))
      (if (/= ft 0)
          (logior (ash ft64 36) (ash lvl64 32))
          (logior (ash pa24 40)
                  (ash lvl64 32)
                  entry)))))

(defun sparc-srmmu-probe (cpu va)
  "SRMMU probe (ASI #x03 load): return PTE for VA or 0 on translation fault."
  (declare (type sparc cpu) (type u32 va))
  (let* ((res (sparc-srmmu-walk cpu va))
         (ft (bit-field res 36 4)))
    (if (= ft 0) (wrap 32 res) 0)))

(defun sparc-srmmu-translate (cpu va sup access)
  "Translate 32-bit VA through SRMMU (SUP 0=user/1=super, ACCESS 0=load/1=store/2=fetch) -> 36-bit PA."
  (declare (type sparc cpu) (type u32 va) (type u8 sup access))
  (if (= (logand (sparc-srmmu-ctrl cpu) +srmmu-ctrl-e+) 0)
      va
      (let* ((ctx (sparc-srmmu-ctx cpu))
             (hit (sparc-srmmu-tlb-lookup cpu va ctx))
             (pte 0)
             (lvl 3)
             (pte-pa 0)
             (have-pa 0))
        (declare (type u32 pte) (type u8 lvl have-pa) (type u64 pte-pa))
        (if (< hit +sparc-tlb-entries+)
            (setq pte (aref (sparc-srmmu-tlb-pte cpu) hit)
                  lvl (bit-field (aref (sparc-srmmu-tlb-tag cpu) hit) 60 2))
            (let* ((res (sparc-srmmu-walk cpu va))
                   (ft (bit-field res 36 4)))
              (setq lvl (bit-field res 32 2))
              (when (/= ft 0)
                (return-from sparc-srmmu-translate
                  (sparc-srmmu-record-fault cpu va lvl sup access ft)))
              (setq pte (wrap 32 res)
                    pte-pa (ash (bit-field res 40 24) 2)
                    have-pa 1)
              (sparc-srmmu-tlb-insert cpu va ctx lvl pte)))
        (let ((ft (sparc-srmmu-check-acc (bit-field pte 2 3) sup access)))
          (when (/= ft 0)
            (return-from sparc-srmmu-translate
              (sparc-srmmu-record-fault cpu va lvl sup access ft)))
          ;; Update R (bit 5) and M (bit 6 on store) in PTE
          (let ((need (logior #x20 (if (= access 1) #x40 0))))
            (when (/= (logandc2 need pte) 0)
              (let ((npte (logior pte need)))
                (when (/= have-pa 0)
                  (sparc-store 32 pte-pa npte))
                (when (< hit +sparc-tlb-entries+)
                  (setf (aref (sparc-srmmu-tlb-pte cpu) hit) npte)))))
          (let* ((mask (sparc-srmmu-level-mask lvl))
                 (ppn64 (bit-field pte 8 24))
                 (ppn-base (wrap 64 (ash ppn64 12)))
                 (off (logand va (wrap 32 (lognot mask)))))
            (declare (type u64 ppn64 ppn-base))
            (logior (logand ppn-base (logior #xF00000000 mask)) off))))))

;;; ---- SPARC v9 sun4u (UltraSPARC) 64-entry I-TLB & D-TLB --------------------

(defconstant +lsucr-im+ #x04) ; IMMU enable
(defconstant +lsucr-dm+ #x08) ; DMMU enable

(defun sparc-sun4u-size-mask (tte)
  "Page mask for sun4u TTE.SIZE[62:61]: 0=8K, 1=64K, 2=512K, 3=4M."
  (declare (type u64 tte))
  (case (bit-field tte 61 2)
    (0 #xFFFFFFFFFFFFE000)
    (1 #xFFFFFFFFFFFF0000)
    (2 #xFFFFFFFFFFF80000)
    (t #xFFFFFFFFFFC00000)))

(defmacro defsparc-sun4u-tlb (kind tag-acc tte-acc ptr-acc tag-reg-acc target-acc sfsr-acc is-dmmu)
  "Generate 64-entry sun4u TLB insert, demap, and translate functions for I-MMU or D-MMU."
  (let ((ins-fn (intern (format nil "SPARC-~ATLB-INSERT" kind) :isa.sparc))
        (dmap-fn (intern (format nil "SPARC-~ATLB-DEMAP" kind) :isa.sparc))
        (xlate-fn (intern (format nil "SPARC-SUN4U-TRANSLATE-~A" kind) :isa.sparc)))
    `(progn
       (defun ,ins-fn (cpu tag tte)
         (declare (type sparc cpu) (type u64 tag tte))
         (let ((idx (logand (,ptr-acc cpu) 63)))
           (setf (aref (,tag-acc cpu) idx) tag
                 (aref (,tte-acc cpu) idx) tte
                 (,ptr-acc cpu) (logand (+ idx 1) 63)))
         nil)

       (defun ,dmap-fn (cpu va)
         "sun4u demap (ASI #x57 / #x5F): VA[7:6] type (0=page,1=ctx,2=all), VA[5:4] ctx (0=P,1=S,2=N)."
         (declare (type sparc cpu) (type u64 va))
         (let* ((dtype (bit-field va 6 2))
                (csel (bit-field va 4 2))
                (ctx (case csel
                       (0 (logand (sparc-pctx cpu) #x1FFF))
                       (1 (logand (sparc-sctx cpu) #x1FFF))
                       (t 0)))
                (tags (,tag-acc cpu))
                (ttes (,tte-acc cpu)))
           (dotimes (i +sparc-tlb-entries+)
             (let ((tte (aref ttes i)))
               (when (/= (bit-at tte 63) 0)
                 (let* ((tag (aref tags i))
                        (tctx (logand tag #x1FFF))
                        (mask (sparc-sun4u-size-mask tte))
                        (glob (/= (bit-at tte 0) 0))
                        (match (case dtype
                                 (0 (and (or glob (= tctx ctx))
                                         (= (logand tag mask) (logand va mask))))
                                 (1 (and (not glob) (= tctx ctx)))
                                 (t (= (bit-at tte 6) 0))))) ; demap-all skips locked (L=1) entries
                   (when match
                     (setf (aref ttes i) (logandc2 tte #x8000000000000000))))))))
         nil)

       (defun ,xlate-fn (cpu va ctx priv write-p nofault-p)
         "Translate 64-bit VA through sun4u TLB -> physical address; sets SFSR/TAG_ACCESS and raises on fault."
         (declare (type sparc cpu) (type u64 va ctx) (type u8 priv write-p nofault-p))
         (let ((hit 64)
               (c13 (logand ctx #x1FFF))
               (tags (,tag-acc cpu))
               (ttes (,tte-acc cpu)))
           (declare (type u8 hit))
           (dotimes (i +sparc-tlb-entries+)
             (let ((tte (aref ttes i)))
               (when (and (= hit 64) (/= (bit-at tte 63) 0))
                 (let* ((tag (aref tags i))
                        (mask (sparc-sun4u-size-mask tte)))
                   (when (and (= (logand va mask) (logand tag mask))
                              (or (/= (bit-at tte 0) 0) ; Global
                                  (= (logand tag #x1FFF) c13)))
                     (setq hit i))))))
           (if (= hit 64)
               ;; TLB miss
               (progn
                 (setf (,tag-reg-acc cpu) (logior (logand va #xFFFFFFFFFFFFE000) c13)
                       (,target-acc cpu) (logior (ash c13 48) (bit-field va 22 42))
                       (,sfsr-acc cpu) (logior (if (/= write-p 0) 4 0)
                                               (if (/= priv 0) 8 0)
                                               1) ; FV=1
                       (sparc-faddr cpu) va)
                 ,@(when is-dmmu `((setf (sparc-dmmu-sfar cpu) va)))
                 (if (/= nofault-p 0)
                     #x8000000000000000
                     (progn
                       (with-isa (sparc)
                         (raise ,(if is-dmmu :data-mmu-miss :insn-mmu-miss)))
                       0)))
               ;; TLB hit: check privilege (P=bit 2), write (W=bit 1), no-fault-only (NFO=bit 60)
               (let* ((tte (aref ttes hit))
                      (p-viol (and (/= (bit-at tte 2) 0) (= priv 0)))
                      (w-viol (and (/= write-p 0) (= (bit-at tte 1) 0)))
                      (nfo-viol (and (/= (bit-at tte 60) 0) (= nofault-p 0))))
                 (cond
                   ((or p-viol nfo-viol)
                    (setf (,tag-reg-acc cpu) (logior (logand va #xFFFFFFFFFFFFE000) c13)
                          (,sfsr-acc cpu) (logior (if (/= write-p 0) 4 0)
                                                  (if (/= priv 0) 8 0)
                                                  (if p-viol #x80 0) ; FT=priv
                                                  1)
                          (sparc-faddr cpu) va)
                    ,@(when is-dmmu `((setf (sparc-dmmu-sfar cpu) va)))
                    (if (/= nofault-p 0)
                        #x8000000000000000
                        (progn
                          (with-isa (sparc)
                            (raise ,(if is-dmmu :data-access :insn-access)))
                          0)))
                   (w-viol
                    (setf (,tag-reg-acc cpu) (logior (logand va #xFFFFFFFFFFFFE000) c13)
                          (,sfsr-acc cpu) (logior 4 (if (/= priv 0) 8 0) #x40 1)
                          (sparc-faddr cpu) va)
                    ,@(when is-dmmu `((setf (sparc-dmmu-sfar cpu) va)))
                    (with-isa (sparc) (raise :data-prot))
                    0)
                   (t
                    (let* ((mask (sparc-sun4u-size-mask tte))
                           (pa-base (logand tte #x000001FFFFFFE000 mask))
                           (off (logand va (wrap 64 (lognot mask)))))
                      (logior pa-base off)))))))))))

(defsparc-sun4u-tlb i sparc-itlb-tag sparc-itlb-tte sparc-itlb-ptr
  sparc-immu-tag-access sparc-immu-tag-target sparc-immu-sfsr nil)

(defsparc-sun4u-tlb d sparc-dtlb-tag sparc-dtlb-tte sparc-dtlb-ptr
  sparc-dmmu-tag-access sparc-dmmu-tag-target sparc-dmmu-sfsr t)

;;; ---- Unified System Memory & ASI Dispatch ----------------------------------

(defun sparc-raw-load (bits pa le-p)
  (declare (type u8 bits le-p) (type u64 pa))
  (case bits
    (8  (sparc-load 8 pa))
    (16 (let ((v (sparc-load 16 pa))) (if (/= le-p 0) (bswap 16 v) v)))
    (32 (let ((v (sparc-load 32 pa))) (if (/= le-p 0) (bswap 32 v) v)))
    (t  (let ((v (sparc-load 64 pa))) (if (/= le-p 0) (bswap 64 v) v)))))

(defun sparc-raw-store (bits pa val le-p)
  (declare (type u8 bits le-p) (type u64 pa val))
  (case bits
    (8  (sparc-store 8 pa (wrap 8 val)))
    (16 (sparc-store 16 pa (if (/= le-p 0) (bswap 16 val) (wrap 16 val))))
    (32 (sparc-store 32 pa (if (/= le-p 0) (bswap 32 val) (wrap 32 val))))
    (t  (sparc-store 64 pa (if (/= le-p 0) (bswap 64 val) (wrap 64 val)))))
  nil)

(defun sparc-sys-load (cpu bits addr)
  "Primary data load of BITS (8/16/32/64) from ADDR through SRMMU (v8) or sun4u D-MMU (v9)."
  (declare (type sparc cpu) (type u8 bits) (type u64 addr))
  (let ((a (sparc-mask-addr addr)))
    (if (sparc-v9-p)
        (if (= (logand (sparc-lsucr cpu) +lsucr-dm+) 0)
            (sparc-raw-load bits a (bit-at (sparc-pstate cpu) 9))
            (let* ((priv (bit-at (sparc-pstate cpu) 2))
                   (ctx (if (= (sparc-tl cpu) 0) (sparc-pctx cpu) 0))
                   (pa (sparc-sun4u-translate-d cpu a ctx priv 0 0)))
              (if (= (sparc-exc cpu) 0)
                  (sparc-raw-load bits pa (bit-at (sparc-pstate cpu) 9))
                  0)))
        (if (= (logand (sparc-srmmu-ctrl cpu) +srmmu-ctrl-e+) 0)
            (sparc-raw-load bits a 0)
            (let ((pa (sparc-srmmu-translate cpu (wrap 32 a) (bit-at (sparc-psr cpu) 7) 0)))
              (if (and (= (sparc-exc cpu) 0) (= (bit-at pa 63) 0))
                  (sparc-raw-load bits pa 0)
                  0))))))

(defun sparc-sys-store (cpu bits addr val)
  "Primary data store of BITS (8/16/32/64) VAL to ADDR through SRMMU (v8) or sun4u D-MMU (v9)."
  (declare (type sparc cpu) (type u8 bits) (type u64 addr val))
  (let ((a (sparc-mask-addr addr)))
    (if (sparc-v9-p)
        (if (= (logand (sparc-lsucr cpu) +lsucr-dm+) 0)
            (sparc-raw-store bits a val (bit-at (sparc-pstate cpu) 9))
            (let* ((priv (bit-at (sparc-pstate cpu) 2))
                   (ctx (if (= (sparc-tl cpu) 0) (sparc-pctx cpu) 0))
                   (pa (sparc-sun4u-translate-d cpu a ctx priv 1 0)))
              (when (= (sparc-exc cpu) 0)
                (sparc-raw-store bits pa val (bit-at (sparc-pstate cpu) 9)))))
        (if (= (logand (sparc-srmmu-ctrl cpu) +srmmu-ctrl-e+) 0)
            (sparc-raw-store bits a val 0)
            (let ((pa (sparc-srmmu-translate cpu (wrap 32 a) (bit-at (sparc-psr cpu) 7) 1)))
              (when (= (sparc-exc cpu) 0)
                (sparc-raw-store bits pa val 0))))))
  nil)

(defun sparc-sys-fetch (cpu addr)
  "Fetch 32-bit big-endian instruction word at ADDR through SRMMU (v8) or sun4u I-MMU (v9)."
  (declare (type sparc cpu) (type u64 addr))
  (let ((a (sparc-mask-addr addr)))
    (if (/= (logand a 3) 0)
        (progn (with-isa (sparc) (raise :mem-not-aligned)) 0)
        (if (sparc-v9-p)
            (if (= (logand (sparc-lsucr cpu) +lsucr-im+) 0)
                (sparc-load 32 a)
                (let* ((priv (bit-at (sparc-pstate cpu) 2))
                       (ctx (if (= (sparc-tl cpu) 0) (sparc-pctx cpu) 0))
                       (pa (sparc-sun4u-translate-i cpu a ctx priv 0 0)))
                  (if (= (sparc-exc cpu) 0) (sparc-load 32 pa) 0)))
            (if (= (logand (sparc-srmmu-ctrl cpu) +srmmu-ctrl-e+) 0)
                (sparc-load 32 a)
                (let ((pa (sparc-srmmu-translate cpu (wrap 32 a) (bit-at (sparc-psr cpu) 7) 2)))
                  (if (= (sparc-exc cpu) 0) (sparc-load 32 pa) 0)))))))

;;; ---- Alternate Space Identifier (ASI) system loads & stores ----------------

(defun sparc-v8-asi-load (cpu bits addr asi)
  (declare (type sparc cpu) (type u8 bits asi) (type u32 addr))
  (cond
    ;; All v8 LDA/STA instructions are privileged (PSR.S = 1)
    ((= (bit-at (sparc-psr cpu) 7) 0)
     (with-isa (sparc) (raise :privileged)) 0)
    ((= asi #x03) (sparc-srmmu-probe cpu addr))
    ((= asi #x04)
     (case (logand addr #xF00)
       (#x000 (sparc-srmmu-ctrl cpu))
       (#x100 (sparc-srmmu-ctpr cpu))
       (#x200 (sparc-srmmu-ctx cpu))
       (#x300 (let ((v (sparc-srmmu-fsr cpu))) (setf (sparc-srmmu-fsr cpu) 0) v))
       (#x400 (sparc-srmmu-far cpu))
       (t 0)))
    ((and (>= asi #x20) (<= asi #x2F))
     ;; Physical bypass: 36-bit PA = ((asi & 0xF) << 32) | addr
     (let ((hi (logand asi #xF)))
       (declare (type u64 hi))
       (sparc-raw-load bits (logior (ash hi 32) addr) 0)))
    ((or (= asi #x08) (= asi #x09) (= asi #x0A) (= asi #x0B))
     (let* ((sup (if (or (= asi #x09) (= asi #x0B)) 1 0))
            (acc (if (or (= asi #x08) (= asi #x09)) 2 0))
            (pa (sparc-srmmu-translate cpu addr sup acc)))
       (if (and (= (sparc-exc cpu) 0) (= (bit-at pa 63) 0)) (sparc-raw-load bits pa 0) 0)))
    (t (sparc-raw-load bits addr 0))))

(defun sparc-v8-asi-store (cpu bits addr val asi)
  (declare (type sparc cpu) (type u8 bits asi) (type u32 addr) (type u64 val))
  (cond
    ((= (bit-at (sparc-psr cpu) 7) 0)
     (with-isa (sparc) (raise :privileged)))
    ((= asi #x03) (sparc-srmmu-flush cpu addr))
    ((= asi #x04)
     (let ((v32 (wrap 32 val)))
       (case (logand addr #xF00)
         (#x000 (setf (sparc-srmmu-ctrl cpu) (logand v32 #x00000003)))
         (#x100 (setf (sparc-srmmu-ctpr cpu) (logand v32 #xFFFFFFFC)))
         (#x200 (setf (sparc-srmmu-ctx cpu) v32))
         (#x300 (setf (sparc-srmmu-fsr cpu) v32))
         (#x400 (setf (sparc-srmmu-far cpu) v32))
         (t nil))))
    ((and (>= asi #x20) (<= asi #x2F))
     (let ((hi (logand asi #xF)))
       (declare (type u64 hi))
       (sparc-raw-store bits (logior (ash hi 32) addr) val 0)))
    ((or (= asi #x08) (= asi #x09) (= asi #x0A) (= asi #x0B))
     (let* ((sup (if (or (= asi #x09) (= asi #x0B)) 1 0))
            (pa (sparc-srmmu-translate cpu addr sup 1)))
       (when (= (sparc-exc cpu) 0) (sparc-raw-store bits pa val 0))))
    (t (sparc-raw-store bits addr val 0)))
  nil)

(defun sparc-v9-asi-load (cpu bits addr asi)
  (declare (type sparc cpu) (type u8 bits asi) (type u64 addr))
  (let ((priv (bit-at (sparc-pstate cpu) 2)))
    (cond
      ;; Restricted ASIs (< #x80) require PSTATE.PRIV = 1 ([SPARC9] 6.3.1.3)
      ((and (< asi #x80) (= priv 0))
       (setf (sparc-fasi cpu) asi)
       (with-isa (sparc) (raise :priv-action)) 0)
      ;; Physical bypass ASIs (big-endian #x14/#x15, little-endian #x1C/#x1D)
      ((or (= asi #x14) (= asi #x15) (= asi #x1C) (= asi #x1D))
       (sparc-raw-load bits addr (if (or (= asi #x1C) (= asi #x1D)) 1 0)))
      ;; LSU Control Register (ASI #x45)
      ((= asi #x45) (sparc-lsucr cpu))
      ;; I-MMU registers (ASI #x50) and I-TLB read (ASI #x55/#x56)
      ((= asi #x50)
       (case (logand addr #xFF)
         (#x00 (sparc-immu-tag-target cpu))
         (#x18 (sparc-immu-sfsr cpu))
         (#x28 (sparc-immu-tsb cpu))
         (#x30 (sparc-immu-tag-access cpu))
         (t 0)))
      ((= asi #x55) (aref (sparc-itlb-tte cpu) (bit-field addr 3 6)))
      ((= asi #x56) (aref (sparc-itlb-tag cpu) (bit-field addr 3 6)))
      ;; D-MMU registers (ASI #x58) and D-TLB read (ASI #x5D/#x5E)
      ((= asi #x58)
       (case (logand addr #xFF)
         (#x00 (sparc-dmmu-tag-target cpu))
         (#x08 (sparc-pctx cpu))
         (#x10 (sparc-sctx cpu))
         (#x18 (sparc-dmmu-sfsr cpu))
         (#x20 (sparc-dmmu-sfar cpu))
         (#x28 (sparc-dmmu-tsb cpu))
         (#x30 (sparc-dmmu-tag-access cpu))
         (t 0)))
      ((= asi #x5D) (aref (sparc-dtlb-tte cpu) (bit-field addr 3 6)))
      ((= asi #x5E) (aref (sparc-dtlb-tag cpu) (bit-field addr 3 6)))
      ;; Translated data ASIs (Nucleus, As-If-User, Primary, Secondary, No-Fault, Little-Endian)
      (t
       (let* ((le (if (or (= asi #x0C) (= asi #x18) (= asi #x19)
                          (= asi #x88) (= asi #x89) (= asi #x8A) (= asi #x8B))
                      1 0))
              (nf (if (or (= asi #x82) (= asi #x83) (= asi #x8A) (= asi #x8B)) 1 0))
              (epriv (if (or (= asi #x10) (= asi #x11) (= asi #x18) (= asi #x19)) 0 priv))
              (ctx (cond ((or (= asi #x04) (= asi #x0C)) 0)
                         ((or (= asi #x11) (= asi #x19) (= asi #x81) (= asi #x83)
                              (= asi #x89) (= asi #x8B))
                          (sparc-sctx cpu))
                         (t (sparc-pctx cpu)))))
         (if (= (logand (sparc-lsucr cpu) +lsucr-dm+) 0)
             (sparc-raw-load bits addr le)
            (let ((pa (sparc-sun4u-translate-d cpu addr ctx epriv 0 nf)))
              (if (and (= (sparc-exc cpu) 0) (= (bit-at pa 63) 0))
                  (sparc-raw-load bits pa le)
                  0))))))))

(defun sparc-v9-asi-store (cpu bits addr val asi)
  (declare (type sparc cpu) (type u8 bits asi) (type u64 addr val))
  (let ((priv (bit-at (sparc-pstate cpu) 2)))
    (cond
      ((and (< asi #x80) (= priv 0))
       (setf (sparc-fasi cpu) asi)
       (with-isa (sparc) (raise :priv-action)))
      ((or (= asi #x14) (= asi #x15) (= asi #x1C) (= asi #x1D))
       (sparc-raw-store bits addr val (if (or (= asi #x1C) (= asi #x1D)) 1 0)))
      ((= asi #x45) (setf (sparc-lsucr cpu) (wrap 64 val)))
      ;; I-MMU & I-TLB
      ((= asi #x50)
       (case (logand addr #xFF)
         (#x18 (setf (sparc-immu-sfsr cpu) val))
         (#x28 (setf (sparc-immu-tsb cpu) val))
         (#x30 (setf (sparc-immu-tag-access cpu) val))
         (t nil)))
      ((= asi #x54) (sparc-itlb-insert cpu (sparc-immu-tag-access cpu) val))
      ((= asi #x55)
       (let ((idx (bit-field addr 3 6)))
         (setf (aref (sparc-itlb-tag cpu) idx) (sparc-immu-tag-access cpu)
               (aref (sparc-itlb-tte cpu) idx) val)))
      ((= asi #x57) (sparc-itlb-demap cpu addr))
      ;; D-MMU & D-TLB
      ((= asi #x58)
       (case (logand addr #xFF)
         (#x08 (setf (sparc-pctx cpu) (logand val #x1FFF)))
         (#x10 (setf (sparc-sctx cpu) (logand val #x1FFF)))
         (#x18 (setf (sparc-dmmu-sfsr cpu) val))
         (#x20 (setf (sparc-dmmu-sfar cpu) val))
         (#x28 (setf (sparc-dmmu-tsb cpu) val))
         (#x30 (setf (sparc-dmmu-tag-access cpu) val))
         (t nil)))
      ((= asi #x5C) (sparc-dtlb-insert cpu (sparc-dmmu-tag-access cpu) val))
      ((= asi #x5D)
       (let ((idx (bit-field addr 3 6)))
         (setf (aref (sparc-dtlb-tag cpu) idx) (sparc-dmmu-tag-access cpu)
               (aref (sparc-dtlb-tte cpu) idx) val)))
      ((= asi #x5F) (sparc-dtlb-demap cpu addr))
      ;; Store to No-Fault ASI raises :data-access
      ((or (= asi #x82) (= asi #x83) (= asi #x8A) (= asi #x8B))
       (with-isa (sparc) (raise :data-access)))
      ;; Translated data ASIs
      (t
       (let* ((le (if (or (= asi #x0C) (= asi #x18) (= asi #x19)
                          (= asi #x88) (= asi #x89))
                      1 0))
              (epriv (if (or (= asi #x10) (= asi #x11) (= asi #x18) (= asi #x19)) 0 priv))
              (ctx (cond ((or (= asi #x04) (= asi #x0C)) 0)
                         ((or (= asi #x11) (= asi #x19) (= asi #x81) (= asi #x89)) (sparc-sctx cpu))
                         (t (sparc-pctx cpu)))))
         (if (= (logand (sparc-lsucr cpu) +lsucr-dm+) 0)
             (sparc-raw-store bits addr val le)
             (let ((pa (sparc-sun4u-translate-d cpu addr ctx epriv 1 0)))
               (when (= (sparc-exc cpu) 0)
                 (sparc-raw-store bits pa val le))))))))
  nil)

(defun sparc-sys-asi-load (cpu bits addr asi)
  "Full system-mode alternate-space load of BITS from ADDR under ASI."
  (declare (type sparc cpu) (type u8 bits asi) (type u64 addr))
  (if (sparc-v9-p)
      (sparc-v9-asi-load cpu bits (wrap 64 addr) asi)
      (sparc-v8-asi-load cpu bits (wrap 32 addr) asi)))

(defun sparc-sys-asi-store (cpu bits addr val asi)
  "Full system-mode alternate-space store of BITS VAL to ADDR under ASI."
  (declare (type sparc cpu) (type u8 bits asi) (type u64 addr val))
  (if (sparc-v9-p)
      (sparc-v9-asi-store cpu bits (wrap 64 addr) val asi)
      (sparc-v8-asi-store cpu bits (wrap 32 addr) val asi)))
