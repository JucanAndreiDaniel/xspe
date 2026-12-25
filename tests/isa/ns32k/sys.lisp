;;;; sys.lisp - NS32532 system-mode tests: 2-level MMU translation, IVAR0/IVAR1 TLB invalidation & privilege IDT trap.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
(in-package :isa.ns32k)

(defvar *fails* 0)

(defun chk (name got want)
  (unless (equal got want)
    (format t "FAIL ~A: got ~S, want ~S~%" name got want)
    (incf *fails*)))

(defun run-tests ()
  (let ((cpu (make-ns32k-cpu)))
    ;; Reset NS32532 into system mode (PC=#x1000, ISP=#x2000, INTBASE=#x0800)
    (ns32k-reset-sys cpu #x1000 #x2000 #x0800)
    ;; Set up 2-level 4 KiB page tables for PTB0 (#x4000) and PTB1 (#x6000)
    ;; L1[0] -> L2 at #x5000 (valid=1, PL=3)
    (ns32k-phys-w32 #x4000 (logior #x5000 #x07))
    ;; L2[1] (VA #x1000 code): identity PA #x1000, valid, PL=3
    (ns32k-phys-w32 (+ #x5000 (* 1 4)) (logior #x1000 #x07))
    ;; L2[2] (VA #x2000 stack): identity PA #x2000, valid, PL=3
    (ns32k-phys-w32 (+ #x5000 (* 2 4)) (logior #x2000 #x07))
    ;; L2[3] (VA #x3000 data): maps to PA #x8000, valid, PL=3
    (ns32k-phys-w32 (+ #x5000 (* 3 4)) (logior #x8000 #x07))
    ;; L1[1] (VA #x400000): L1 PL=1 (Sup RW only), L2 at #xD000 (4 KiB-aligned) with L2[0] PL=3 (tests min(L1,L2) PL in TLB)
    (ns32k-phys-w32 (+ #x4000 (* 1 4)) (logior #xD000 #x03))
    (ns32k-phys-w32 #xD000 (logior #xC000 #x07))
    ;; PTB1 (user space): L1[0] -> L2 at #x7000; L2[3] (VA #x3000) -> PA #x9000
    (ns32k-phys-w32 #x6000 (logior #x7000 #x07))
    (ns32k-phys-w32 (+ #x7000 (* 3 4)) (logior #x9000 #x07))

    (ns32532-lmr cpu +mmu-ptb0+ #x4000)
    (ns32532-lmr cpu +mmu-ptb1+ #x6000)
    ;; Enable TS + TU + DS in MCR
    (ns32532-lmr cpu +mmu-msr+ (logior +mcr-ts+ +mcr-tu+ +mcr-ds+))

    ;; Write distinct sentinels at PA #x8000, #x9000, #xC000
    (ns32k-phys-w32 #x8000 #x11112222)
    (ns32k-phys-w32 #x8004 #x33334444)
    (ns32k-phys-w32 #x9000 #x55556666)
    (ns32k-phys-w32 #x9004 #x77778888)
    (ns32k-phys-w32 #xC000 #xFEEDFACE)

    ;; 1. Translate VA #x3000 in supervisor space -> PA #x8000 (fills TLB space 0)
    (chk "mmu-sup-read" (ns32532-r32 cpu #x3000) #x11112222)
    ;; Clean-TLB write hit on VA #x3000 must write +pte-m+ back to in-memory L2[3] PTE
    (chk "mmu-l2-m-before-wr" (logand (ns32k-phys-r32 (+ #x5000 (* 3 4))) +pte-m+) 0)
    (ns32532-w32 cpu #x3004 #x13572468)
    (chk "mmu-l2-m-after-tlb-wr" (logand (ns32k-phys-r32 (+ #x5000 (* 3 4))) +pte-m+) +pte-m+)
    ;; Remap PTB0 L2[3] to PA #xA000 and invalidate via IVAR0
    (ns32k-phys-w32 #xA000 #xAABBCCDD)
    (ns32k-phys-w32 (+ #x5000 (* 3 4)) (logior #xA000 #x07))
    ;; Still hits TLB before IVAR0
    (chk "mmu-tlb-hit-before-ivar0" (ns32532-r32 cpu #x3000) #x11112222)
    (ns32532-lmr cpu +mmu-ivar0+ #x3000)
    (chk "mmu-after-ivar0" (ns32532-r32 cpu #x3000) #xAABBCCDD)

    ;; 2. User space (space 1) translation & IVAR1 invalidation
    (setf (ns32k-psr cpu) +psr-u+)
    (chk "mmu-user-read" (ns32532-r32 cpu #x3000) #x55556666)
    (ns32k-phys-w32 #xB000 #xDEADBEEF)
    (ns32k-phys-w32 (+ #x7000 (* 3 4)) (logior #xB000 #x07))
    (ns32532-lmr cpu +mmu-ivar1+ #x3000)
    (chk "mmu-after-ivar1" (ns32532-r32 cpu #x3000) #xDEADBEEF)

    ;; 3. L1 PL=1 + L2 PL=3 in single-space (DS=0): Supervisor populates TLB, User must still ABT!
    (ns32532-lmr cpu +mmu-msr+ (logior +mcr-ts+ +mcr-tu+)) ; DS=0
    (ns32k-tlb-flush-all cpu)
    (setf (ns32k-psr cpu) 0 (ns32k-exc cpu) 0)
    (chk "l1-pl-sup-ok" (ns32532-r32 cpu #x400000) #xFEEDFACE)
    (setf (ns32k-psr cpu) +psr-u+ (ns32k-exc cpu) 0)
    (ns32532-r32 cpu #x400000)
    (chk "l1-pl-user-abt" (ns32k-exc cpu) +exc-abt+)

    ;; 4. Faulting MOVD from unmapped VA #x800000 to R0 must leave R0 intact
    (ns32k-phys-w32 #x0900 #x0A00)
    (ns32k-phys-w32 #x0908 #x0C00)
    ;; IDT slot 2 (ABT) & slot 4 (ILL)
    (ns32k-phys-w32 (+ #x0800 (* 2 4)) (logior (ash #x0010 16) #x0900))
    (ns32k-phys-w32 (+ #x0800 (* 4 4)) (logior (ash #x0020 16) #x0900))
    ;; Unmap MMU for code at #x1000? Keep TS=1, L2[0] (VA #x0000..#x0FFF) identity for IDT/MOD!
    (ns32k-phys-w32 (+ #x5000 (* 0 4)) (logior #x0000 #x07))
    (ns32k-tlb-flush-all cpu)
    (setf (ns32k-psr cpu) 0 (ns32k-exc cpu) 0
          (aref (ns32k-r cpu) 0) #xCAFE1234
          (aref (ns32k-r cpu) 1) #x00800000) ; unmapped L1[2]
    ;; MOVD 0(R1), R0
    (let ((code (ns32k-assemble '((movd (:rel :r1 0) :r0)) #x1000)))
      (loop for b in code for i from 0 do (ns32k-phys-w8 (+ #x1000 i) b)))
    (setf (ns32k-pc cpu) #x1000)
    (ns32532-step-sys cpu)
    (chk "abt-movd-pc" (ns32k-pc cpu) #x0C10)
    (chk "abt-movd-r0-intact" (aref (ns32k-r cpu) 0) #xCAFE1234)

    ;; 5. Privileged LMR & privileged SPR INTBASE in user mode -> IDT slot 4 (ILL)
    (ns32532-lmr cpu +mmu-msr+ 0) ; unmapped for IDT test
    (let ((code (ns32k-assemble '((lmr 12 :r0)) #x1000)))
      (loop for b in code for i from 0 do (ns32k-phys-w8 (+ #x1000 i) b)))
    (setf (ns32k-pc cpu) #x1000
          (ns32k-psr cpu) +psr-u+)
    (ns32532-step-sys cpu)
    (chk "priv-idt-pc" (ns32k-pc cpu) #x0C20)
    (chk "priv-idt-sup" (logand (ns32k-psr cpu) +psr-u+) 0)
    ;; User-mode SPR INTBASE (preg #xE) must raise +exc-priv+
    (let ((code (ns32k-assemble '((sprd #xE :r0)) #x1010)))
      (loop for b in code for i from 0 do (ns32k-phys-w8 (+ #x1010 i) b)))
    (setf (ns32k-pc cpu) #x1010
          (ns32k-psr cpu) +psr-u+
          (aref (ns32k-r cpu) 0) #x55555555)
    (ns32532-step-sys cpu)
    (chk "priv-spr-pc" (ns32k-pc cpu) #x0C20)
    (chk "priv-spr-r0-intact" (aref (ns32k-r cpu) 0) #x55555555)

    ;; 6. NS32032 compile-time model (NS32082 512-byte MMU)
    (ns32k-reset-sys cpu #x1000 #x2000 #x0800)
    ;; PTB0=#x4000, L1[0] -> L2 at #x5000 (512B aligned), L2[1] (VA #x200) -> PA #x6000
    (ns32k-phys-w32 #x4000 (logior #x5000 #x07))
    (ns32k-phys-w32 (+ #x5000 (* 1 4)) (logior #x6000 #x07))
    (ns32k-phys-w32 #x6000 #x03200082)
    (ns32032-lmr cpu +mmu-ptb0+ #x4000)
    (ns32032-lmr cpu +mmu-msr+ +msr-ts+)
    (chk "ns32032-mmu-read" (ns32032-r32 cpu #x0200) #x03200082))
  (format t "ns32k_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "ns32k_sys failed")))

(run-tests)
