;;;; mmu.lisp - Axis CRISv32 I-MMU & D-MMU, banked support registers and virtual memory operands.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [CRISV32PRM] & ETRAX FS MMU model [QEMU]:
;;;;   - Support register banks selected by SRS (P3[1:0]):
;;;;       SRS = 0: General/core support registers S0..S15
;;;;       SRS = 1: Instruction MMU (I-MMU)
;;;;       SRS = 2: Data MMU (D-MMU)
;;;;       SRS = 3: Extra bank
;;;;   - MMU registers in banks 1 and 2:
;;;;       S0 R_MMU_CONFIG   [15:0] seg_0..seg_f (1=linear via kbase, 0=paged),
;;;;                         [16] mmu_enable, [17] we (write check), [18] ex (exec check)
;;;;       S1 R_MMU_KBASE_LO 4-bit physical base nibbles for linear segments 0..7
;;;;       S2 R_MMU_KBASE_HI 4-bit physical base nibbles for linear segments 8..15
;;;;       S3 R_MMU_CAUSE    [31:13] VPN, [10] M (1=miss, 0=prot), [9:8] OP, [7:0] PID
;;;;       S4 R_TLB_SELECT   [3:0] idx (set 0..15), [5:4] set (way 0..3)
;;;;       S5 R_TLB_HI       [31:13] VPN (8 KiB page), [7:0] PID
;;;;       S6 R_TLB_LO       [31:13] PFN, [4] G, [3] V, [2] K, [1] W, [0] X
;;;;   - 64 entries per MMU (16 sets x 4 ways, indexed by VA[16:13]).

(in-package :isa.cris)

;;; ---- Banked support register & TLB accessors ------------------------------

(defun cris-tlb-flush (cpu)
  "Invalidate all 64 I-TLB and 64 D-TLB entries."
  (declare (type cris cpu))
  (dotimes (i 64)
    (setf (aref (cris-itlb-hi cpu) i) 0
          (aref (cris-itlb-lo cpu) i) 0
          (aref (cris-dtlb-hi cpu) i) 0
          (aref (cris-dtlb-lo cpu) i) 0))
  nil)

(defun cris-tlb-sel-index (cpu bank)
  "Decode R_TLB_SELECT (S4 of BANK 1 or 2) into flat 0..63 TLB array index."
  (declare (type cris cpu) (type (unsigned-byte 8) bank))
  (let* ((sel (aref (cris-supr cpu) (+ (ash bank 4) +s-tlb-select+)))
         (idx (logand sel #x0F))
         (way (bit-field sel 4 2)))
    (declare (type (unsigned-byte 32) sel) (type (unsigned-byte 8) idx way))
    (logior (ash idx 2) way)))

(defmacro def-cris-mmu-regs ()
  "Generate CRIS-SUPR-READ and CRIS-SUPR-WRITE dispatching SRS=1 (I-MMU) and SRS=2 (D-MMU)."
  `(progn
     (defun cris-supr-read (cpu sreg)
       "Read support register SREG (0..15) in the bank selected by SRS (P3[1:0])."
       (declare (type cris cpu) (type (unsigned-byte 8) sreg))
       (let* ((bank (logand (aref (cris-sr cpu) +p-srs+) 3))
              (s (logand sreg #x0F))
              (flat (+ (ash bank 4) s)))
         (declare (type (unsigned-byte 8) bank s flat))
         (if (or (= bank +srs-immu+) (= bank +srs-dmmu+))
             (cond
               ((= s +s-tlb-hi+)
                (let ((ti (cris-tlb-sel-index cpu bank)))
                  (if (= bank +srs-immu+) (aref (cris-itlb-hi cpu) ti) (aref (cris-dtlb-hi cpu) ti))))
               ((= s +s-tlb-lo+)
                (let ((ti (cris-tlb-sel-index cpu bank)))
                  (if (= bank +srs-immu+) (aref (cris-itlb-lo cpu) ti) (aref (cris-dtlb-lo cpu) ti))))
               (t (aref (cris-supr cpu) flat)))
             (aref (cris-supr cpu) flat))))
     (defun cris-supr-write (cpu sreg val)
       "Write VAL to support register SREG (0..15) in the bank selected by SRS (P3[1:0])."
       (declare (type cris cpu) (type (unsigned-byte 8) sreg) (type (unsigned-byte 32) val))
       (let* ((bank (logand (aref (cris-sr cpu) +p-srs+) 3))
              (s (logand sreg #x0F))
              (flat (+ (ash bank 4) s))
              (v (wrap 32 val)))
         (declare (type (unsigned-byte 8) bank s flat) (type (unsigned-byte 32) v))
         (if (or (= bank +srs-immu+) (= bank +srs-dmmu+))
             (cond
               ((= s +s-mmu-cause+) nil) ; R_MMU_CAUSE is read-only
               ((= s +s-tlb-select+)
                (setf (aref (cris-supr cpu) flat) (logand v #x3F)))
               ((= s +s-tlb-hi+)
                (let ((ti (cris-tlb-sel-index cpu bank))
                      (h (logand v #xFFFFE0FF)))
                  (setf (aref (cris-supr cpu) flat) h)
                  (if (= bank +srs-immu+)
                      (setf (aref (cris-itlb-hi cpu) ti) h)
                      (setf (aref (cris-dtlb-hi cpu) ti) h))))
               ((= s +s-tlb-lo+)
                (let ((ti (cris-tlb-sel-index cpu bank))
                      (l (logand v #xFFFFE01F)))
                  (setf (aref (cris-supr cpu) flat) l)
                  (if (= bank +srs-immu+)
                      (setf (aref (cris-itlb-lo cpu) ti) l)
                      (setf (aref (cris-dtlb-lo cpu) ti) l))))
               (t (setf (aref (cris-supr cpu) flat) v)))
             (setf (aref (cris-supr cpu) flat) v)))
       nil)))

(def-cris-mmu-regs)

;;; ---- CRISv32 MMU translation (8 KiB pages, 16-set x 4-way TLB) ------------

(defun cris-record-mmu-fault (cpu bank va acc miss-p code)
  "Populate R_MMU_CAUSE in BANK (1=I-MMU, 2=D-MMU), EDA (if data) and set cris-exc."
  (declare (type cris cpu) (type (unsigned-byte 32) va)
           (type (unsigned-byte 8) bank acc miss-p code))
  (let* ((pid (logand (aref (cris-sr cpu) +p-pid+) #xFF))
         (op (if (= acc 1) 1 0))
         (cause (logior (logand va #xFFFFE000)
                        (if (/= miss-p 0) #x0400 0)
                        (ash op 8)
                        pid)))
    (declare (type (unsigned-byte 32) cause) (type (unsigned-byte 8) pid op))
    (setf (aref (cris-supr cpu) (+ (ash bank 4) +s-mmu-cause+)) cause)
    (when (= bank +srs-dmmu+)
      (setf (aref (cris-sr cpu) +p-eda+) va))
    (setf (cris-exc cpu) code))
  nil)

(defun cris-mmu-translate (cpu va acc)
  "Translate virtual address VA for ACC (0=data read, 1=data write, 2=fetch).
   Returns physical address or records R_MMU_CAUSE/EDA, sets cris-exc and returns 0."
  (declare (type cris cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) acc))
  (let* ((bank (if (= acc 2) +srs-immu+ +srs-dmmu+))
         (base (ash bank 4))
         (cfg (aref (cris-supr cpu) (+ base +s-mmu-config+))))
    (declare (type (unsigned-byte 8) bank base) (type (unsigned-byte 32) cfg))
    ;; MMU disabled (R_MMU_CONFIG bit 16 == 0): flat physical addressing
    (if (= (bit-at cfg 16) 0)
        va
        (let* ((user (logand (ash (cris-ccs cpu) -6) 1))
               (seg (bit-field va 28 4)))
          (declare (type (unsigned-byte 8) user seg))
          (if (/= (bit-at cfg seg) 0)
              ;; Linear kernel segment remapped via R_MMU_KBASE_LO / R_MMU_KBASE_HI
              (if (/= user 0)
                  (progn
                    (cris-record-mmu-fault cpu bank va acc 0
                      (if (= bank +srs-immu+) +exc-tlb-iprot+ +exc-tlb-dprot+))
                    0)
                  (let* ((kreg (aref (cris-supr cpu)
                                     (+ base (if (< seg 8) +s-mmu-kbase-lo+ +s-mmu-kbase-hi+))))
                         (nib (logand (ash kreg (- (ash (logand seg 7) 2))) #x0F)))
                    (declare (type (unsigned-byte 32) kreg) (type (unsigned-byte 8) nib))
                    (logior (wrap 32 (ash nib 28)) (logand va #x0FFFFFFF))))
              ;; Paged segment: 16 sets x 4 ways (8 KiB pages, set = VA[16:13])
              (let* ((set (bit-field va 13 4))
                     (vpn (logand va #xFFFFE000))
                     (pid (logand (aref (cris-sr cpu) +p-pid+) #xFF))
                     (tlb-hi (if (= bank +srs-immu+) (cris-itlb-hi cpu) (cris-dtlb-hi cpu)))
                     (tlb-lo (if (= bank +srs-immu+) (cris-itlb-lo cpu) (cris-dtlb-lo cpu)))
                     (hit 4))
                (declare (type (unsigned-byte 32) vpn)
                         (type (unsigned-byte 8) set pid hit))
                (dotimes (w 4)
                  (when (= hit 4)
                    (let* ((idx (logior (ash set 2) w))
                           (hi (aref tlb-hi idx))
                           (lo (aref tlb-lo idx)))
                      (when (and (= (logand hi #xFFFFE000) vpn)
                                 (or (/= (bit-at lo 4) 0) ; Global
                                     (= (logand hi #xFF) pid)))
                        (setq hit w)))))
                (if (= hit 4)
                    (progn
                      (cris-record-mmu-fault cpu bank va acc 1
                        (if (= bank +srs-immu+) +exc-tlb-imiss+ +exc-tlb-dmiss+))
                      0)
                    (let* ((idx (logior (ash set 2) hit))
                           (lo (aref tlb-lo idx))
                           (valid (bit-at lo 3))
                           (kern (bit-at lo 2))
                           (wr (bit-at lo 1))
                           (ex (bit-at lo 0))
                           (we-en (bit-at cfg 17))
                           (ex-en (bit-at cfg 18))
                           (denied (or (= valid 0)
                                       (and (/= kern 0) (/= user 0))
                                       (and (= acc 1) (/= we-en 0) (= wr 0))
                                       (and (= acc 2) (/= ex-en 0) (= ex 0)))))
                      (if denied
                          (progn
                            (cris-record-mmu-fault cpu bank va acc 0
                              (if (= bank +srs-immu+) +exc-tlb-iprot+ +exc-tlb-dprot+))
                            0)
                          (logior (logand lo #xFFFFE000) (logand va #x1FFF)))))))))))

;;; ---- Virtual memory read/write/fetch & instruction-stream helpers ---------

(defun cris-vread (cpu nbytes va)
  "Translate VA for data load and read NBYTES (1, 2 or 4); returns 0 on fault."
  (declare (type cris cpu) (type (unsigned-byte 8) nbytes) (type (unsigned-byte 32) va))
  (let ((pa (cris-mmu-translate cpu va 0)))
    (if (= (cris-exc cpu) 0)
        (cris-mem-read nbytes pa)
        0)))

(defun cris-vwrite (cpu nbytes va val)
  "Translate VA for data store and write NBYTES (1, 2 or 4); no-op on fault."
  (declare (type cris cpu) (type (unsigned-byte 8) nbytes) (type (unsigned-byte 32) va val))
  (let ((pa (cris-mmu-translate cpu va 1)))
    (when (= (cris-exc cpu) 0)
      (cris-mem-write nbytes pa val)))
  nil)

(defun cris-vfetch16 (cpu va)
  "Translate VA for instruction fetch and read 16-bit halfword; returns 0 on fault."
  (declare (type cris cpu) (type (unsigned-byte 32) va))
  (let ((pa (cris-mmu-translate cpu va 2)))
    (if (= (cris-exc cpu) 0)
        (cris-mem-read 2 pa)
        0)))

(defsemantics cris cris-next16 ()
  "Consume next 16-bit little-endian word from instruction stream at NPC (through I-MMU)."
  (let* ((addr (cris-npc cpu))
         (v (cris-vfetch16 cpu addr)))
    (when (= (cris-exc cpu) 0)
      (setf (cris-npc cpu) (wrap 32 (+ addr 2))))
    v))

(defsemantics cris cris-next32 ()
  "Consume next 32-bit little-endian dword from instruction stream at NPC (through I-MMU)."
  (let* ((addr (cris-npc cpu))
         (lo (cris-vfetch16 cpu addr))
         (hi (if (= (cris-exc cpu) 0) (cris-vfetch16 cpu (wrap 32 (+ addr 2))) 0)))
    (when (= (cris-exc cpu) 0)
      (setf (cris-npc cpu) (wrap 32 (+ addr 4))))
    (logior lo (wrap 32 (ash hi 16)))))

(defsemantics cris cris-read-src-op ((r1 (unsigned-byte 8)) (inc (unsigned-byte 8)) (nbytes (unsigned-byte 8)))
  "Read NBYTES (1/2/4) from source operand [r1], [r1+], [PC+] immediate, or v10 prefix EA."
  (cond
    ;; v10 prefixed memory operand (BDAP/BIAP/DIP)
    ((/= (cris-prefix-active cpu) 0)
     (let* ((ea (cris-prefix-ea cpu))
            (val (cris-vread cpu nbytes ea)))
       (when (and (= (cris-exc cpu) 0) (/= inc 0))
         (cris-gpr-write cpu r1 ea))
       val))
    ;; inline immediate [PC+] (inc=1, r1=15): byte/word take 2 bytes, dword takes 4 bytes
    ((and (/= inc 0) (= r1 15))
     (case nbytes
       (1 (logand (cris-next16 cpu) #xFF))
       (2 (cris-next16 cpu))
       (t (cris-next32 cpu))))
    ;; register indirect [r1] or post-increment [r1+]
    (t
     (let* ((ea (cris-gpr-read cpu r1))
            (val (cris-vread cpu nbytes ea)))
       (when (and (= (cris-exc cpu) 0) (/= inc 0))
         (cris-gpr-write cpu r1 (wrap 32 (+ ea nbytes))))
       val))))

(defsemantics cris cris-write-dst-op ((r1 (unsigned-byte 8)) (inc (unsigned-byte 8)) (nbytes (unsigned-byte 8))
                                      (val (unsigned-byte 32)))
  "Write NBYTES (1/2/4) of VAL to destination operand [r1], [r1+], or v10 prefix EA."
  (cond
    ((/= (cris-prefix-active cpu) 0)
     (let ((ea (cris-prefix-ea cpu)))
       (cris-vwrite cpu nbytes ea val)
       (when (and (= (cris-exc cpu) 0) (/= inc 0))
         (cris-gpr-write cpu r1 ea))))
    (t
     (let ((ea (cris-gpr-read cpu r1)))
       (cris-vwrite cpu nbytes ea val)
       (when (and (= (cris-exc cpu) 0) (/= inc 0))
         (cris-gpr-write cpu r1 (wrap 32 (+ ea nbytes)))))))
  nil)
