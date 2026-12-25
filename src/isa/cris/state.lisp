;;;; state.lisp - Axis CRIS v10 / v32 architected state, flags, special/support/MMU registers and helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Axis CRIS architecture [CRISV32PRM] [BINUTILS]:
;;;; - 16 32-bit GPRs r0..r15 (r14 = sp; r15 = PC on v10, ACR on v32).
;;;; - 16 special registers p0..p15 (p0=bz, p1=vr, p4=wz, p7=mof, p8=dz, p11=srp;
;;;;   v10: p5=ccr, p9=ibr, p10=irp, p12=bar, p13=dccr, p14=brp, p15=usp;
;;;;   v32: p2=pid, p3=srs, p5=exs, p6=eda, p9=ebp, p10=erp, p12=nrp, p13=ccs, p14=usp, p15=spc).
;;;; - 4 banks x 16 32-bit support registers s0..s15 selected by SRS[1:0] (v32):
;;;;   bank 0 general, bank 1 I-MMU, bank 2 D-MMU, bank 3 extra.
;;;; - Dual 64-entry (16 sets x 4 ways, 8 KiB pages) I-TLB and D-TLB.
;;;; - Condition-code / status flags in CCS (v32) / CCR (v10):
;;;;     [0] C  [1] V  [2] Z  [3] N  [4] X  [5] I  [6] U  [7] P(SB/WF)
;;;;     [8] R  [9] S  [30] M  [31] Q  (v32 3-level 10-bit stack in bits [29:0]).
;;;; - Little-endian 32-bit memory; 16-bit base opcodes with inline 16/32-bit
;;;;   immediates, 1-instruction delay slots, and v10 BDAP/BIAP/DIP prefixes.

(in-package :isa.cris)

(defisa cris :width 16 :endian :little :state cris
  :doc "Axis Communications 32-bit CRIS v10 / v32 RISC architecture")

(defstruct (cris (:conc-name cris-))
  (r (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (sr (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (supr (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (itlb-hi (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (itlb-lo (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (dtlb-hi (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (dtlb-lo (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (ccs 0 :type (unsigned-byte 32))      ; CCS (v32) / CCR (v10) flags
  (ksp 0 :type (unsigned-byte 32))      ; saved kernel SP during user mode (v32)
  (pc 0 :type (unsigned-byte 32))       ; current instruction byte address
  (npc 0 :type (unsigned-byte 32))      ; next instruction byte address (after inline immediates)
  (delay-active 0 :type (unsigned-byte 8)) ; 1 when next instruction is a delay slot
  (delay-pc 0 :type (unsigned-byte 32)) ; target PC after delay slot completes
  (in-delay 0 :type (unsigned-byte 8))  ; 1 while current instruction is a delay slot
  (prefix-active 0 :type (unsigned-byte 8)) ; 1 when v10 BDAP/BIAP/DIP prefix is active
  (prefix-ea 0 :type (unsigned-byte 32)) ; v10 effective address computed by prefix
  (irq-pending 0 :type (unsigned-byte 8)) ; external interrupt pending
  (irq-vec 32 :type (unsigned-byte 8))  ; external interrupt vector (32..255)
  (nmi-pending 0 :type (unsigned-byte 8)) ; NMI pending
  (halted 0 :type (unsigned-byte 8))    ; 1 when halted waiting for interrupt
  (exc 0 :type (unsigned-byte 8))       ; pending exception/trap
  (break-vec 0 :type (unsigned-byte 8)) ; last BREAK #uimm4 vector
  (flush-count 0 :type (unsigned-byte 32))) ; cache flush counter (fidxd/fidxi/ftagd/ftagi/rbf/sbfs)

;;; ---- Special register indices (P0..P15, [CRISV32PRM] Table 3.2) -----------

(defconstant +p-bz+      0)
(defconstant +p-vr+      1)
(defconstant +p-pid+     2)
(defconstant +p-srs+     3)
(defconstant +p-wz+      4)
(defconstant +p-exs+     5)   ; v32 EXS / EXCP; v10 CCR
(defconstant +p-ccr+     5)
(defconstant +p-eda+     6)
(defconstant +p-mof+     7)
(defconstant +p-dz+      8)
(defconstant +p-ebp+     9)   ; v32 EBP; v10 IBR
(defconstant +p-ibr+     9)
(defconstant +p-erp+     10)  ; v32 ERP; v10 IRP
(defconstant +p-irp+     10)
(defconstant +p-srp+     11)
(defconstant +p-nrp+     12)  ; v32 NRP; v10 BAR
(defconstant +p-bar+     12)
(defconstant +p-ccs+     13)  ; v32 CCS; v10 DCCR
(defconstant +p-dccr+    13)
(defconstant +p-usp+     14)  ; v32 USP; v10 BRP
(defconstant +p-brp+     14)
(defconstant +p-spc+     15)  ; v32 SPC; v10 USP
(defconstant +p-v10-usp+ 15)

;;; ---- MMU support register banks & indices (SRS=1 I-MMU, SRS=2 D-MMU) ------

(defconstant +srs-general+    0)
(defconstant +srs-immu+       1)
(defconstant +srs-dmmu+       2)
(defconstant +s-mmu-config+   0)  ; R_MMU_CONFIG / RW_MM_CFG
(defconstant +s-mmu-kbase-lo+ 1)  ; R_MMU_KBASE_LO
(defconstant +s-mmu-kbase-hi+ 2)  ; R_MMU_KBASE_HI
(defconstant +s-mmu-cause+    3)  ; R_MMU_CAUSE
(defconstant +s-tlb-select+   4)  ; R_TLB_SELECT
(defconstant +s-tlb-hi+       5)  ; R_TLB_HI
(defconstant +s-tlb-lo+       6)  ; R_TLB_LO

;;; ---- Pending exceptions (cris-exc) ----------------------------------------

(defconstant +exc-none+       0)
(defconstant +exc-illegal+    1)
(defconstant +exc-break+      2)
(defconstant +exc-halt+       3)
(defconstant +exc-privileged+ 4)
(defconstant +exc-tlb-imiss+  5)
(defconstant +exc-tlb-iprot+  6)
(defconstant +exc-tlb-dmiss+  7)
(defconstant +exc-tlb-dprot+  8)

(defexceptions cris :place (cris-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:break +exc-break+) (:halt +exc-halt+)
          (:privileged +exc-privileged+)
          (:tlb-imiss +exc-tlb-imiss+) (:tlb-iprot +exc-tlb-iprot+)
          (:tlb-dmiss +exc-tlb-dmiss+) (:tlb-dprot +exc-tlb-dprot+)))

(defregs cris
  (gpr :count 16 :width 32 :role :gpr :slot cris-r)
  (preg :count 16 :width 32 :slot cris-sr)
  (sreg :count 64 :width 32 :slot cris-supr)
  (ccs :width 32 :role :flags :codes (c v z n) :slot cris-ccs
       :fields ((c 0) (v 1) (z 2) (n 3) (x 4) (i 5) (u 6) (p 7) (r 8) (s 9) (m 30) (q 31)))
  (ksp :width 32 :slot cris-ksp))

(defcontrol cris :pc (cris-pc cpu) :npc (cris-npc cpu)
  :addr-width 32 :storage 32 :insn-bytes 2 :rel-base :current)

(defmem cris :order :le :addr-width 32)

;;; ---- flag bit helpers & privilege check macro -----------------------------

(defconstant +cc-c+ #x0001)
(defconstant +cc-v+ #x0002)
(defconstant +cc-z+ #x0004)
(defconstant +cc-n+ #x0008)
(defconstant +cc-x+ #x0010)
(defconstant +cc-i+ #x0020)
(defconstant +cc-u+ #x0040)
(defconstant +cc-p+ #x0080)
(defconstant +cc-r+ #x0100)
(defconstant +cc-s+ #x0200)
(defconstant +cc-m+ #x40000000)
(defconstant +cc-q+ #x80000000)

(defsemantics cris cris-flag ((bit (unsigned-byte 8)))
  (logand (ash (reg ccs) (- bit)) 1))

(defsemantics cris cris-set-flag ((bit (unsigned-byte 8)) (val (unsigned-byte 8)))
  (let ((mask (ash 1 bit)))
    (set-reg ccs (if (/= (logand val 1) 0)
                     (logior (reg ccs) mask)
                     (logand (reg ccs) (wrap 32 (lognot mask))))))
  nil)

(defmacro cris-priv-check (&body body)
  "Execute BODY only in kernel mode (CCS.U = 0); raise :privileged in user mode."
  `(if (/= (cris-flag cpu 6) 0)
       (raise :privileged)
       (progn ,@body)))

(defsemantics cris cris-reset-xp ()
  "Clear X flag (and v10 prefix state) at the end of a non-prefix instruction."
  (set-reg ccs (logand (reg ccs) (wrap 32 (lognot +cc-x+))))
  (setf (cris-prefix-active cpu) 0)
  nil)

(defsemantics cris cris-cond-p ((cc (unsigned-byte 8)))
  "Evaluate 4-bit CRIS condition code CC against CCS/CCR flags -> 1 or 0."
  (let ((c (cris-flag cpu 0))
        (v (cris-flag cpu 1))
        (z (cris-flag cpu 2))
        (n (cris-flag cpu 3))
        (p (cris-flag cpu 7)))
    (case (logand cc #xF)
      (0  (b2i (= c 0)))                           ; cc / hs
      (1  (b2i (/= c 0)))                          ; cs / lo
      (2  (b2i (= z 0)))                           ; ne
      (3  (b2i (/= z 0)))                          ; eq
      (4  (b2i (= v 0)))                           ; vc
      (5  (b2i (/= v 0)))                          ; vs
      (6  (b2i (= n 0)))                           ; pl
      (7  (b2i (/= n 0)))                          ; mi
      (8  (b2i (or (/= c 0) (/= z 0))))            ; ls
      (9  (b2i (and (= c 0) (= z 0))))             ; hi
      (10 (b2i (= n v)))                           ; ge
      (11 (b2i (/= n v)))                          ; lt
      (12 (b2i (and (= z 0) (= n v))))             ; gt
      (13 (b2i (or (/= z 0) (/= n v))))            ; le
      (14 1)                                       ; a (always)
      (t  (b2i (/= p 0))))))                       ; wf (v10) / sb (v32)

;;; ---- GPR and special register accessors -----------------------------------

(defsemantics cris cris-gpr-read ((idx (unsigned-byte 8)))
  "Read GPR IDX (0..15); on v10 r15 reads current NPC."
  (let ((i (logand idx #xF)))
    (with-isa (cris)
      (feature-case
        (:crisv10 (if (= i 15) (cris-npc cpu) (reg gpr i)))
        (t (reg gpr i))))))

(defsemantics cris cris-gpr-write ((idx (unsigned-byte 8)) (val (unsigned-byte 32)))
  "Write 32-bit VAL to GPR IDX; on v10 writing r15 updates NPC (branch)."
  (let ((i (logand idx #xF)))
    (with-isa (cris)
      (feature-case
        (:crisv10
         (if (= i 15)
             (progn (setf (cris-npc cpu) val)
                    (set-reg gpr 15 val))
             (set-reg gpr i val)))
        (t (set-reg gpr i val)))))
  nil)

(defsemantics cris cris-gpr-write-sized ((idx (unsigned-byte 8)) (m (unsigned-byte 8)) (val (unsigned-byte 32)))
  "Write byte (m=0), word (m=1) or dword (m=2) VAL into low bits of GPR IDX."
  (let ((cur (cris-gpr-read cpu idx)))
    (cris-gpr-write cpu idx
      (case m
        (0 (logior (logand cur #xFFFFFF00) (logand val #xFF)))
        (1 (logior (logand cur #xFFFF0000) (logand val #xFFFF)))
        (t val)))))

(defun cris-preg-bytes (p)
  "Byte width (1, 2 or 4) of special register P."
  (declare (type (unsigned-byte 8) p))
  (with-isa (cris)
    (case (logand p #xF)
      ((0 1 3) 1)
      (4 2)
      (5 (feature-case (:crisv10 2) (t 4)))
      (t 4))))

(defun cris-preg-privileged-p (p)
  "Return 1 if special register P requires kernel mode to write, else 0."
  (declare (type (unsigned-byte 8) p))
  (case (logand p #xF)
    ((0 1 4 7 8 11) 0)  ; bz, vr, wz, mof, dz, srp are user-accessible
    (t 1)))

(defsemantics cris cris-preg-read ((p (unsigned-byte 8)))
  "Read special register P[0..15] respecting zero regs, VR, CCS/CCR and USP."
  (let ((idx (logand p #xF)))
    (with-isa (cris)
      (case idx
        ((0 4 8) 0)                                ; bz, wz, dz
        (1 (feature-case (:crisv32 32) (t 10)))    ; vr
        (5 (feature-case (:crisv10 (logand (reg ccs) #xFFFF))
                         (t (reg preg 5))))
        (13 (feature-case (:crisv32 (reg ccs))
                          (t (reg preg 13))))
        (14 (feature-case (:crisv32 (if (/= (cris-flag cpu 6) 0)
                                        (reg gpr 14)
                                        (reg preg 14)))
                          (t (reg preg 14))))
        (t (reg preg idx))))))

(defsemantics cris cris-preg-write ((p (unsigned-byte 8)) (val (unsigned-byte 32)))
  "Write VAL to special register P[0..15] (read-only bz/wz/dz/vr ignored; swaps USP/KSP on U flip)."
  (let ((idx (logand p #xF)))
    (with-isa (cris)
      (case idx
        ((0 1 4 8) nil)
        (2 (set-reg preg 2 (logand val #xFF)))     ; PID[7:0]
        (3 (set-reg preg 3 (logand val #x03)))     ; SRS[1:0]
        (5 (feature-case (:crisv10 (set-reg ccs (logand val #xFFFF)))
                         (t (set-reg preg 5 val))))
        (13 (feature-case
              (:crisv32
               (let ((old-u (cris-flag cpu 6))
                     (new-u (logand (ash val -6) 1)))
                 (cond
                   ((and (= old-u 0) (/= new-u 0))
                    (set-reg ksp (reg gpr 14))
                    (set-reg gpr 14 (reg preg 14)))
                   ((and (/= old-u 0) (= new-u 0))
                    (set-reg preg 14 (reg gpr 14))
                    (set-reg gpr 14 (reg ksp))))
                 (set-reg ccs val)
                 (set-reg preg 13 val)))
              (t (set-reg preg 13 val))))
        (14 (feature-case
              (:crisv32
               (when (/= (cris-flag cpu 6) 0)
                 (set-reg gpr 14 val))
               (set-reg preg 14 val))
              (t (set-reg preg 14 val))))
        (t (set-reg preg idx val)))))
  nil)

;;; ---- physical memory helpers & arithmetic/move flags ----------------------

(defun-in-place cris-mem-read (nbytes addr)
  "NBYTES (1, 2 or 4) of physical guest memory at ADDR."
  (declare (type (unsigned-byte 8) nbytes) (type (unsigned-byte 32) addr))
  (with-isa (cris)
    (case nbytes
      (1 (mem 8 addr))
      (2 (mem 16 addr))
      (t (mem 32 addr)))))

(defun-in-place cris-mem-write (nbytes addr val)
  "Store the low NBYTES (1, 2 or 4) of VAL to physical guest memory at ADDR."
  (declare (type (unsigned-byte 8) nbytes) (type (unsigned-byte 32) addr val))
  (with-isa (cris)
    (case nbytes
      (1 (set-mem 8 addr (wrap 8 val)))
      (2 (set-mem 16 addr (wrap 16 val)))
      (t (set-mem 32 addr val))))
  nil)

(defun cris-size-bytes (m)
  (declare (type (unsigned-byte 8) m))
  (case m (0 1) (1 2) (t 4)))

(defsemantics cris cris-set-nzvc ((n (unsigned-byte 8)) (z (unsigned-byte 8)) (v (unsigned-byte 8))
                                  (c (unsigned-byte 8)))
  (let ((keep (logand (reg ccs) (wrap 32 (lognot #x1F))))) ; clears X,N,Z,V,C
    (set-reg ccs (logior keep
                         (logand c 1)
                         (ash (logand v 1) 1)
                         (ash (logand z 1) 2)
                         (ash (logand n 1) 3)))
    (setf (cris-prefix-active cpu) 0))
  nil)

(defsemantics cris cris-set-move-flags ((m (unsigned-byte 8)) (val (unsigned-byte 32)))
  "Set N, Z (and on v10 clear V, C; on v32 preserve V, C), and clear X."
  (let* ((nbits (case m (0 8) (1 16) (t 32)))
         (masked (ldb (byte nbits 0) val))
         (n (ldb (byte 1 (- nbits 1)) masked))
         (z (b2i (= masked 0))))
    (with-isa (cris)
      (feature-case
        (:crisv32
         (let ((keep (logand (reg ccs) (wrap 32 (lognot #x1C))))) ; clear X,N,Z; keep V,C
           (set-reg ccs (logior keep (ash z 2) (ash n 3)))
           (setf (cris-prefix-active cpu) 0)))
        (t
         (cris-set-nzvc cpu n z 0 0)))))
  nil)

(defsemantics cris cris-do-add ((m (unsigned-byte 8)) (a (unsigned-byte 32)) (b (unsigned-byte 32)))
  "Add A + B (+ C if X=1) at width m (0=8, 1=16, 2=32), updating NZVC and clearing X."
  (let* ((x (cris-flag cpu 4))
         (cin (if (/= x 0) (cris-flag cpu 0) 0))
         (old-z (cris-flag cpu 2)))
    (case m
      (0 (let* ((r (wrap 8 (+ a b cin)))
                (c (carry-out 8 a b cin))
                (v (add-overflow 8 a b cin))
                (n (bit-at r 7))
                (z (if (/= x 0) (logand old-z (b2i (= r 0))) (b2i (= r 0)))))
           (cris-set-nzvc cpu n z v c)
           r))
      (1 (let* ((r (wrap 16 (+ a b cin)))
                (c (carry-out 16 a b cin))
                (v (add-overflow 16 a b cin))
                (n (bit-at r 15))
                (z (if (/= x 0) (logand old-z (b2i (= r 0))) (b2i (= r 0)))))
           (cris-set-nzvc cpu n z v c)
           r))
      (t (let* ((r (wrap 32 (+ a b cin)))
                (c (carry-out 32 a b cin))
                (v (add-overflow 32 a b cin))
                (n (bit-at r 31))
                (z (if (/= x 0) (logand old-z (b2i (= r 0))) (b2i (= r 0)))))
           (cris-set-nzvc cpu n z v c)
           r)))))

(defsemantics cris cris-do-sub ((m (unsigned-byte 8)) (a (unsigned-byte 32)) (b (unsigned-byte 32)))
  "Subtract A - B (- C if X=1) at width m (0=8, 1=16, 2=32), setting C=borrow and clearing X."
  (let* ((x (cris-flag cpu 4))
         (bin (if (/= x 0) (cris-flag cpu 0) 0))
         (old-z (cris-flag cpu 2)))
    (case m
      (0 (let* ((r (wrap 8 (- a b bin)))
                (c (borrow-out 8 a b bin))
                (v (sub-overflow 8 a b bin))
                (n (bit-at r 7))
                (z (if (/= x 0) (logand old-z (b2i (= r 0))) (b2i (= r 0)))))
           (cris-set-nzvc cpu n z v c)
           r))
      (1 (let* ((r (wrap 16 (- a b bin)))
                (c (borrow-out 16 a b bin))
                (v (sub-overflow 16 a b bin))
                (n (bit-at r 15))
                (z (if (/= x 0) (logand old-z (b2i (= r 0))) (b2i (= r 0)))))
           (cris-set-nzvc cpu n z v c)
           r))
      (t (let* ((r (wrap 32 (- a b bin)))
                (c (borrow-out 32 a b bin))
                (v (sub-overflow 32 a b bin))
                (n (bit-at r 31))
                (z (if (/= x 0) (logand old-z (b2i (= r 0))) (b2i (= r 0)))))
           (cris-set-nzvc cpu n z v c)
           r)))))

(defsemantics cris cris-delay-branch ((target (unsigned-byte 32)))
  "Schedule a 1-instruction delay-slot branch to TARGET."
  (setf (cris-delay-active cpu) 1
        (cris-delay-pc cpu) target)
  nil)
