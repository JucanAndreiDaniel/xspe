;;;; mmu.lisp - National Semiconductor NS32082 / NS32532 MMU (2-level page tables, 32-entry TLB) & memory bus.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [NS32082] NS32082 Memory Management Unit Data Sheet (24-bit VA, 512-byte pages):
;;;;   - L1 index = VA[23:16] (256 x 4B at PTB0/PTB1 & #xFFFFFE00)
;;;;   - L2 index = VA[15:9]  (128 x 4B at L1_PTE & #xFFFFFE00)
;;;;   - Offset   = VA[8:0]   (9 bits, 512 B)
;;;;   - MSR bits: TU(16), TS(17), DS(18), AO(19), BEN(20), UB(21), AI(22), FT(23);
;;;;     status: TE(0), ED(2), BD(3), TET(12..10: 1=PL, 2=L1 invalid, 3=L2 invalid).
;;;;
;;;; [NS32532] NS32532-20/25/30 High Performance 32-Bit Microprocessor Data Sheet (32-bit VA, 4 KiB pages):
;;;;   - L1 index = VA[31:22] (1024 x 4B at PTB0/PTB1 & #xFFFFF000)
;;;;   - L2 index = VA[21:12] (1024 x 4B at L1_PTE & #xFFFFF000)
;;;;   - Offset   = VA[11:0]  (12 bits, 4 KiB)
;;;;   - MCR bits: TU(0), TS(1), DS(2), AO(3); TEAR (#x9), IVAR0 (#xE), IVAR1 (#xF).
;;;;
;;;; Protection Level PL = PTE[2:1] (both NS32082 and NS32532):
;;;;   00: Supervisor Read-Only    01: Supervisor Read/Write
;;;;   10: Sup RW / User RO        11: Sup RW / User RW

(in-package :isa.ns32k)

;;; ---- 32-Entry Fully-Associative TLB ----------------------------------------

(defun ns32k-tlb-flush-all (cpu)
  "Invalidate all 32 entries in the NS32082/NS32532 TLB."
  (declare (type ns32k-cpu cpu))
  (dotimes (i +ns32k-tlb-size+)
    (setf (aref (ns32k-tlb-tag cpu) i) 0
          (aref (ns32k-tlb-pte cpu) i) 0))
  (setf (ns32k-tlb-next cpu) 0)
  0)

(defun ns32k-tlb-flush-space (cpu space)
  "Invalidate all TLB entries belonging to address SPACE (0=PTB0/Sup, 1=PTB1/User)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) space))
  (let ((sp-bit (ash (logand space 1) 1)))
    (declare (type (unsigned-byte 32) sp-bit))
    (dotimes (i +ns32k-tlb-size+)
      (let ((tag (aref (ns32k-tlb-tag cpu) i)))
        (declare (type (unsigned-byte 32) tag))
        (when (and (/= (logand tag 1) 0) (= (logand tag 2) sp-bit))
          (setf (aref (ns32k-tlb-tag cpu) i) 0
                (aref (ns32k-tlb-pte cpu) i) 0)))))
  0)

(defun ns32k-tlb-make-tag (va space is-532)
  "Build TLB tag word: VPN in high bits | space(bit 1) | valid(bit 0)."
  (declare (type (unsigned-byte 32) va) (type (unsigned-byte 8) space is-532))
  (let ((vpn-mask (if (/= is-532 0) #xFFFFF000 #x00FFFE00)))
    (declare (type (unsigned-byte 32) vpn-mask))
    (logior (logand va vpn-mask) (ash (logand space 1) 1) 1)))

(defun ns32k-tlb-inv-va (cpu va space)
  "Invalidate any TLB entry matching VA in address SPACE (EIA / IVAR0 / IVAR1 write)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) space))
  (let ((want (ns32k-tlb-make-tag va space (ns32k-is-532 cpu))))
    (declare (type (unsigned-byte 32) want))
    (dotimes (i +ns32k-tlb-size+)
      (when (= (aref (ns32k-tlb-tag cpu) i) want)
        (setf (aref (ns32k-tlb-tag cpu) i) 0
              (aref (ns32k-tlb-pte cpu) i) 0))))
  0)

(defun ns32k-tlb-lookup (cpu tag)
  "Search 32-entry TLB for TAG; return slot index 0..31 or 32 on miss."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) tag))
  (dotimes (i +ns32k-tlb-size+)
    (when (= (aref (ns32k-tlb-tag cpu) i) tag)
      (return-from ns32k-tlb-lookup i)))
  +ns32k-tlb-size+)

(defun ns32k-tlb-insert (cpu tag pte)
  "Insert (TAG, PTE) into 32-entry TLB using round-robin replacement."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) tag pte))
  (let ((slot (ns32k-tlb-next cpu)))
    (declare (type (unsigned-byte 8) slot))
    (setf (aref (ns32k-tlb-tag cpu) slot) tag
          (aref (ns32k-tlb-pte cpu) slot) pte
          (ns32k-tlb-next cpu) (logand (+ slot 1) 31)))
  0)

;;; ---- LMR / SMR MMU Register Access -----------------------------------------

(defun ns32k-lmr (cpu mreg val)
  "Load MMU Register MREG (0..15) with VAL; handles PTB0/PTB1 TLB flush and EIA/IVAR invalidation."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) mreg) (type (unsigned-byte 32) val))
  (let ((r (logand mreg #xF))
        (v (n32 val))
        (is532 (ns32k-is-532 cpu)))
    (declare (type (unsigned-byte 8) r is532) (type (unsigned-byte 32) v))
    (setf (aref (ns32k-mmu cpu) r) v)
    (cond
      ((= r +mmu-ptb0+) (ns32k-tlb-flush-space cpu 0))
      ((= r +mmu-ptb1+) (ns32k-tlb-flush-space cpu 1))
      ((and (/= is532 0) (= r +mmu-ivar0+)) (ns32k-tlb-inv-va cpu v 0))
      ((and (/= is532 0) (= r +mmu-ivar1+)) (ns32k-tlb-inv-va cpu v 1))
      ((and (= is532 0) (= r +mmu-eia+))
       ;; NS32082 EIA: bit 31 selects address space (0=PTB0, 1=PTB1)
       (ns32k-tlb-inv-va cpu v (logand (ash v -31) 1)))))
  0)

(defun ns32k-smr (cpu mreg)
  "Store/Read MMU Register MREG (0..15)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) mreg))
  (aref (ns32k-mmu cpu) (logand mreg #xF)))

;;; ---- Protection Check, 2-Level Page Table Walk & Translation ---------------

(defun ns32k-pl-ok-p (pl user-p write-p)
  "Check Series 32000 2-bit Protection Level PL (0..3) for USER-P (0/1) and WRITE-P (0/1)."
  (declare (type (unsigned-byte 8) pl user-p write-p))
  (if (/= user-p 0)
      (if (/= write-p 0) (= pl 3) (>= pl 2))
      (if (/= write-p 0) (>= pl 1) t)))

(defun ns32k-mmu-enabled-p (cpu user-p)
  "Non-zero when MMU translation is active for USER-P (0=Sup, 1=User)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) user-p))
  (let ((msr (aref (ns32k-mmu cpu) +mmu-msr+)))
    (declare (type (unsigned-byte 32) msr))
    (if (/= (ns32k-is-532 cpu) 0)
        (if (/= user-p 0)
            (if (/= (logand msr +mcr-tu+) 0) 1 0)
            (if (/= (logand msr +mcr-ts+) 0) 1 0))
        (if (/= user-p 0)
            (if (/= (logand msr +msr-tu+) 0) 1 0)
            (if (/= (logand msr +msr-ts+) 0) 1 0)))))

(defun ns32k-mmu-dual-space-p (cpu)
  "Non-zero when Dual Space (DS) is enabled (User space uses PTB1)."
  (declare (type ns32k-cpu cpu))
  (let ((msr (aref (ns32k-mmu cpu) +mmu-msr+)))
    (declare (type (unsigned-byte 32) msr))
    (if (/= (ns32k-is-532 cpu) 0)
        (if (/= (logand msr +mcr-ds+) 0) 1 0)
        (if (/= (logand msr +msr-ds+) 0) 1 0))))

(defun ns32k-mmu-record-fault (cpu va space tet)
  "Record MMU translation fault: update EIA/TEAR and MSR.TET/TE, raise +exc-abt+."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) space tet))
  (let ((is532 (ns32k-is-532 cpu)))
    (declare (type (unsigned-byte 8) is532))
    (if (/= is532 0)
        (setf (aref (ns32k-mmu cpu) +mmu-tear+) va)
        (let* ((msr (aref (ns32k-mmu cpu) +mmu-msr+))
               (eia (logior (logand va #x00FFFFFF) (ash (the (unsigned-byte 32) (logand space 1)) 31)))
               (nmsr (logior (logand msr #xFFFFE3FE) (ash (the (unsigned-byte 32) (logand tet 7)) 10) +msr-te+)))
          (declare (type (unsigned-byte 32) msr eia nmsr))
          (setf (aref (ns32k-mmu cpu) +mmu-eia+) eia
                (aref (ns32k-mmu cpu) +mmu-msr+) nmsr))))
  (ns32k-raise cpu +exc-abt+)
  0)

(defun ns32k-mmu-translate (cpu va user-p write-p no-fault)
  "Translate virtual address VA through NS32082 (512B) or NS32532 (4KiB) 2-level MMU & 32-entry TLB.
USER-P: 0=Supervisor, 1=User. WRITE-P: 0=Read/Exec, 1=Write. NO-FAULT: 1 for RDVAL/WRVAL.
Returns physical address (or #xFFFFFFFF on fault; raises +exc-abt+ unless NO-FAULT=1)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) va)
           (type (unsigned-byte 8) user-p write-p no-fault))
  (let ((is532 (ns32k-is-532 cpu)))
    (declare (type (unsigned-byte 8) is532))
    (when (= (ns32k-mmu-enabled-p cpu user-p) 0)
      (return-from ns32k-mmu-translate (if (/= is532 0) va (logand va #x00FFFFFF))))
    (let* ((space (if (and (/= user-p 0) (/= (ns32k-mmu-dual-space-p cpu) 0)) 1 0))
           (tag (ns32k-tlb-make-tag va space is532))
           (slot (ns32k-tlb-lookup cpu tag))
           (pte 0)
           (l2-addr 0)
           (walked 0))
      (declare (type (unsigned-byte 8) space slot walked)
               (type (unsigned-byte 32) tag pte l2-addr))
      (if (< slot +ns32k-tlb-size+)
          (setq pte (aref (ns32k-tlb-pte cpu) slot))
          ;; 2-level hardware page table walk
          (let* ((ptb (aref (ns32k-mmu cpu) (if (/= space 0) +mmu-ptb1+ +mmu-ptb0+)))
                 (l1-base (logand ptb (if (/= is532 0) #xFFFFF000 #x00FFFE00)))
                 (l1-idx (if (/= is532 0) (logand (ash va -22) #x3FF) (logand (ash va -16) #xFF)))
                 (l1-pte (ns32k-phys-r32 (n32 (+ l1-base (ash l1-idx 2))))))
            (declare (type (unsigned-byte 32) ptb l1-base l1-idx l1-pte))
            (when (= (logand l1-pte +pte-v+) 0)
              (when (= no-fault 0) (ns32k-mmu-record-fault cpu va space 2))
              (return-from ns32k-mmu-translate #xFFFFFFFF))
            ;; Check L1 protection level as well (most restrictive of L1 and L2)
            (let ((l1-pl (logand (ash l1-pte -1) 3)))
              (declare (type (unsigned-byte 8) l1-pl))
              (unless (ns32k-pl-ok-p l1-pl user-p write-p)
                (when (= no-fault 0) (ns32k-mmu-record-fault cpu va space 1))
                (return-from ns32k-mmu-translate #xFFFFFFFF)))
            (let* ((l2-base (logand l1-pte (if (/= is532 0) #xFFFFF000 #x00FFFE00)))
                   (l2-idx (if (/= is532 0) (logand (ash va -12) #x3FF) (logand (ash va -9) #x7F))))
              (declare (type (unsigned-byte 32) l2-base l2-idx))
              (setq l2-addr (n32 (+ l2-base (ash l2-idx 2)))
                    pte (ns32k-phys-r32 l2-addr)
                    walked 1)
              (when (= (logand pte +pte-v+) 0)
                (when (= no-fault 0) (ns32k-mmu-record-fault cpu va space 3))
                (return-from ns32k-mmu-translate #xFFFFFFFF)))))
      ;; Check L2 protection level
      (let ((pl (logand (ash pte -1) 3)))
        (declare (type (unsigned-byte 8) pl))
        (unless (ns32k-pl-ok-p pl user-p write-p)
          (when (= no-fault 0) (ns32k-mmu-record-fault cpu va space 1))
          (return-from ns32k-mmu-translate #xFFFFFFFF)))
      ;; Update Referenced / Modified bits in memory & refill TLB
      (when (and (= no-fault 0)
                 (or (/= walked 0)
                     (and (/= write-p 0) (= (logand pte +pte-m+) 0))))
        (let ((npte (logior pte +pte-r+ (if (/= write-p 0) +pte-m+ 0))))
          (declare (type (unsigned-byte 32) npte))
          (when (and (/= walked 0) (/= npte pte))
            (ns32k-phys-w32 l2-addr npte))
          (setq pte npte)
          (if (< slot +ns32k-tlb-size+)
              (setf (aref (ns32k-tlb-pte cpu) slot) pte)
              (ns32k-tlb-insert cpu tag pte))))
      (if (/= is532 0)
          (logior (logand pte #xFFFFF000) (logand va #x00000FFF))
          (logior (logand pte #x00FFFE00) (logand va #x000001FF))))))

(defun ns32k-mmu-validate (cpu va write-p)
  "RDVAL (WRITE-P=0) / WRVAL (WRITE-P=1): test if VA is accessible in User Mode without trapping.
Returns 0 if valid (PSR.F <- 0), 1 if invalid/protected (PSR.F <- 1)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) write-p))
  (if (= (ns32k-sys-mode cpu) 0)
      0
      (let ((pa (ns32k-mmu-translate cpu va 1 write-p 1)))
        (declare (type (unsigned-byte 32) pa))
        (if (= pa #xFFFFFFFF) 1 0))))

;;; ---- Hardware Breakpoint Check (BPR0 / BPR1) -------------------------------

(defun ns32k-bpr-check (cpu va access)
  "Check NS32082 BPR0/BPR1 hardware breakpoints (ACCESS: 0=exec, 1=read, 2=write). Returns 1 if hit."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) va) (type (unsigned-byte 8) access))
  (when (and (/= (ns32k-sys-mode cpu) 0)
             (= (ns32k-is-532 cpu) 0)
             (/= (logand (aref (ns32k-mmu cpu) +mmu-msr+) +msr-ben+) 0))
    (let ((bit (case access (0 (ash 1 29)) (1 (ash 1 28)) (t (ash 1 27))))
          (addr24 (logand va #x00FFFFFF)))
      (declare (type (unsigned-byte 32) bit addr24))
      (dotimes (i 2)
        (let ((bpr (aref (ns32k-mmu cpu) i)))
          (declare (type (unsigned-byte 32) bpr))
          (when (and (/= (logand bpr bit) 0)
                     (= (logand bpr #x00FFFFFF) addr24))
            (setf (aref (ns32k-mmu cpu) +mmu-msr+)
                  (logior (aref (ns32k-mmu cpu) +mmu-msr+) +msr-bd+))
            (return-from ns32k-bpr-check 1))))))
  0)

;;; ---- Little-endian Data Memory (4 KiB inline in legacy mode, MMU+phys in sys-mode) ----

(defun ns32k-r8-space (cpu addr user-p)
  "Read 8-bit byte at ADDR in explicit address space USER-P (0=Sup, 1=User)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) user-p))
  (if (= (ns32k-sys-mode cpu) 0)
      (aref (ns32k-mem cpu) (logand addr #xFFF))
      (let ((pa (ns32k-mmu-translate cpu addr user-p 0 0)))
        (declare (type (unsigned-byte 32) pa))
        (if (= pa #xFFFFFFFF) 0 (ns32k-phys-r8 pa)))))

(defun ns32k-w8-space (cpu addr v user-p)
  "Write 8-bit byte V at ADDR in explicit address space USER-P (0=Sup, 1=User)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) v user-p))
  (if (= (ns32k-sys-mode cpu) 0)
      (setf (aref (ns32k-mem cpu) (logand addr #xFFF)) (logand v #xFF))
      (let ((pa (ns32k-mmu-translate cpu addr user-p 1 0)))
        (declare (type (unsigned-byte 32) pa))
        (if (= pa #xFFFFFFFF) 0 (ns32k-phys-w8 pa (logand v #xFF))))))

(defun ns32k-r8 (cpu addr)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr))
  (if (= (ns32k-sys-mode cpu) 0)
      (aref (ns32k-mem cpu) (logand addr #xFFF))
      (ns32k-r8-space cpu addr (if (ns32k-flag-p cpu +psr-u+) 1 0))))

(defun ns32k-w8 (cpu addr v)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) v))
  (if (= (ns32k-sys-mode cpu) 0)
      (setf (aref (ns32k-mem cpu) (logand addr #xFFF)) (logand v #xFF))
      (ns32k-w8-space cpu addr v (if (ns32k-flag-p cpu +psr-u+) 1 0))))

(defun ns32k-r16 (cpu addr)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr))
  (logior (ns32k-r8 cpu addr)
          (ash (the (unsigned-byte 16) (ns32k-r8 cpu (n32 (+ addr 1)))) 8)))

(defun ns32k-w16 (cpu addr v)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 16) v))
  (ns32k-w8 cpu addr (logand v #xFF))
  (ns32k-w8 cpu (n32 (+ addr 1)) (logand (ash v -8) #xFF))
  v)

(defun ns32k-r32 (cpu addr)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr))
  (logior (ns32k-r16 cpu addr)
          (ash (the (unsigned-byte 32) (ns32k-r16 cpu (n32 (+ addr 2)))) 16)))

(defun ns32k-w32 (cpu addr v)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 32) v))
  (ns32k-w16 cpu addr (logand v #xFFFF))
  (ns32k-w16 cpu (n32 (+ addr 2)) (logand (ash v -16) #xFFFF))
  v)

(defun ns32k-r64 (cpu addr)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr))
  (logior (the (unsigned-byte 64) (ns32k-r32 cpu addr))
          (ash (the (unsigned-byte 64) (ns32k-r32 cpu (n32 (+ addr 4)))) 32)))

(defun ns32k-w64 (cpu addr v)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 64) v))
  (ns32k-w32 cpu addr (logand v #xFFFFFFFF))
  (ns32k-w32 cpu (n32 (+ addr 4)) (logand (ash v -32) #xFFFFFFFF))
  v)

(defun ns32k-rmem (cpu addr bytes)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) bytes))
  (cond ((= bytes 1) (the (unsigned-byte 64) (ns32k-r8 cpu addr)))
        ((= bytes 2) (the (unsigned-byte 64) (ns32k-r16 cpu addr)))
        ((= bytes 4) (the (unsigned-byte 64) (ns32k-r32 cpu addr)))
        (t           (ns32k-r64 cpu addr))))

(defun ns32k-wmem (cpu addr bytes v)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr)
           (type (unsigned-byte 8) bytes) (type (unsigned-byte 64) v))
  (cond ((= bytes 1) (ns32k-w8 cpu addr (logand v #xFF)))
        ((= bytes 2) (ns32k-w16 cpu addr (logand v #xFFFF)))
        ((= bytes 4) (ns32k-w32 cpu addr (logand v #xFFFFFFFF)))
        (t           (ns32k-w64 cpu addr v)))
  0)

(defun ns32k-rmem-space (cpu addr bytes user-p)
  "Read BYTES (1/2/4) little-endian value from ADDR in explicit USER-P (0=Sup, 1=User) space (MOVSU/MOVUS)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr) (type (unsigned-byte 8) bytes user-p))
  (let ((acc 0))
    (declare (type (unsigned-byte 64) acc))
    (dotimes (i bytes)
      (let ((b (ns32k-r8-space cpu (n32 (+ addr i)) user-p)))
        (declare (type (unsigned-byte 8) b))
        (setq acc (logior acc (ash (the (unsigned-byte 64) b) (* i 8))))))
    acc))

(defun ns32k-wmem-space (cpu addr bytes v user-p)
  "Write BYTES (1/2/4) little-endian value V to ADDR in explicit USER-P (0=Sup, 1=User) space (MOVSU/MOVUS)."
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) addr)
           (type (unsigned-byte 8) bytes user-p) (type (unsigned-byte 64) v))
  (dotimes (i bytes)
    (ns32k-w8-space cpu (n32 (+ addr i)) (logand (ash v (- (* i 8))) #xFF) user-p))
  0)

;;; ---- Stack helpers (downward-growing stack) ----

(defun ns32k-push32 (cpu v)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) v))
  (let ((sp (n32 (- (ns32k-sp cpu) 4))))
    (ns32k-set-sp cpu sp)
    (ns32k-w32 cpu sp v)
    sp))

(defun ns32k-pop32 (cpu)
  (declare (type ns32k-cpu cpu))
  (let* ((sp (ns32k-sp cpu))
         (v (ns32k-r32 cpu sp)))
    (ns32k-set-sp cpu (n32 (+ sp 4)))
    v))

(defun ns32k-push16 (cpu v)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 16) v))
  (let ((sp (n32 (- (ns32k-sp cpu) 2))))
    (ns32k-set-sp cpu sp)
    (ns32k-w16 cpu sp v)
    sp))

(defun ns32k-pop16 (cpu)
  (declare (type ns32k-cpu cpu))
  (let* ((sp (ns32k-sp cpu))
         (v (ns32k-r16 cpu sp)))
    (ns32k-set-sp cpu (n32 (+ sp 2)))
    v))

;;; ---- Big-endian instruction stream readers (advance NPC) ----

(defun ns32k-stream-u8 (cpu)
  (declare (type ns32k-cpu cpu))
  (let* ((p (ns32k-npc cpu))
         (b (ns32k-r8 cpu p)))
    (setf (ns32k-npc cpu) (n32 (+ p 1)))
    b))

(defun ns32k-stream-be16 (cpu)
  (declare (type ns32k-cpu cpu))
  (let* ((b0 (ns32k-stream-u8 cpu))
         (b1 (ns32k-stream-u8 cpu)))
    (logior (ash (the (unsigned-byte 16) b0) 8) b1)))

(defun ns32k-stream-be32 (cpu)
  (declare (type ns32k-cpu cpu))
  (let* ((w0 (ns32k-stream-be16 cpu))
         (w1 (ns32k-stream-be16 cpu)))
    (logior (ash (the (unsigned-byte 32) w0) 16) w1)))

(defun ns32k-stream-be64 (cpu)
  (declare (type ns32k-cpu cpu))
  (let* ((d0 (ns32k-stream-be32 cpu))
         (d1 (ns32k-stream-be32 cpu)))
    (logior (ash (the (unsigned-byte 64) d0) 32) d1)))

(defun ns32k-stream-disp (cpu)
  "read a Series 32000 variable-length signed displacement as a 32-bit two's complement value"
  (declare (type ns32k-cpu cpu))
  (let* ((b0 (ns32k-stream-u8 cpu))
         (top (logand b0 #xC0)))
    (cond ((< top #x80)
           (ns32k-sext32 (the (unsigned-byte 32) b0) 7))
          ((= top #x80)
           (let* ((b1 (ns32k-stream-u8 cpu))
                  (raw (logior (ash (the (unsigned-byte 32) (logand b0 #x3F)) 8) b1)))
             (ns32k-sext32 raw 14)))
          (t
           (let* ((b1 (ns32k-stream-u8 cpu))
                  (b2 (ns32k-stream-u8 cpu))
                  (b3 (ns32k-stream-u8 cpu))
                  (raw (logior (ash (the (unsigned-byte 32) (logand b0 #x3F)) 24)
                               (ash (the (unsigned-byte 32) b1) 16)
                               (ash (the (unsigned-byte 32) b2) 8)
                               b3)))
             (ns32k-sext32 raw 30))))))
