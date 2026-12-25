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
    ;; Reset NS32532 into system mode (PC=#x1000, ISP=#x2000, INTBASE=#x0800, is-532=1)
    (ns32k-reset-sys cpu #x1000 #x2000 #x0800 1)
    ;; Set up 2-level 4 KiB page tables for PTB0 (#x4000) and PTB1 (#x6000)
    ;; L1[0] -> L2 at #x5000 (valid=1, PL=3)
    (ns32k-phys-w32 #x4000 (logior #x5000 #x07))
    ;; L2[1] (VA #x1000 code): identity PA #x1000, valid, PL=3
    (ns32k-phys-w32 (+ #x5000 (* 1 4)) (logior #x1000 #x07))
    ;; L2[2] (VA #x2000 stack): identity PA #x2000, valid, PL=3
    (ns32k-phys-w32 (+ #x5000 (* 2 4)) (logior #x2000 #x07))
    ;; L2[3] (VA #x3000 data): maps to PA #x8000, valid, PL=3
    (ns32k-phys-w32 (+ #x5000 (* 3 4)) (logior #x8000 #x07))
    ;; PTB1 (user space): L1[0] -> L2 at #x7000; L2[3] (VA #x3000) -> PA #x9000
    (ns32k-phys-w32 #x6000 (logior #x7000 #x07))
    (ns32k-phys-w32 (+ #x7000 (* 3 4)) (logior #x9000 #x07))

    (ns32k-lmr cpu +mmu-ptb0+ #x4000)
    (ns32k-lmr cpu +mmu-ptb1+ #x6000)
    ;; Enable TS + TU + DS in MCR
    (ns32k-lmr cpu +mmu-msr+ (logior +mcr-ts+ +mcr-tu+ +mcr-ds+))

    ;; Write distinct sentinels at PA #x8000 and PA #x9000
    (ns32k-phys-w32 #x8000 #x11112222)
    (ns32k-phys-w32 #x8004 #x33334444)
    (ns32k-phys-w32 #x9000 #x55556666)
    (ns32k-phys-w32 #x9004 #x77778888)

    ;; 1. Translate VA #x3000 in supervisor space -> PA #x8000 (fills TLB space 0)
    (chk "mmu-sup-read" (ns32k-r32 cpu #x3000) #x11112222)
    ;; Remap PTB0 L2[3] to PA #x8000 -> PA #xA000 and invalidate via IVAR0
    (ns32k-phys-w32 #xA000 #xAABBCCDD)
    (ns32k-phys-w32 (+ #x5000 (* 3 4)) (logior #xA000 #x07))
    ;; Still hits TLB before IVAR0
    (chk "mmu-tlb-hit-before-ivar0" (ns32k-r32 cpu #x3000) #x11112222)
    (ns32k-lmr cpu +mmu-ivar0+ #x3000)
    (chk "mmu-after-ivar0" (ns32k-r32 cpu #x3000) #xAABBCCDD)

    ;; 2. User space (space 1) translation & IVAR1 invalidation
    (setf (ns32k-psr cpu) +psr-u+)
    (chk "mmu-user-read" (ns32k-r32 cpu #x3000) #x55556666)
    (ns32k-phys-w32 #xB000 #xDEADBEEF)
    (ns32k-phys-w32 (+ #x7000 (* 3 4)) (logior #xB000 #x07))
    (ns32k-lmr cpu +mmu-ivar1+ #x3000)
    (chk "mmu-after-ivar1" (ns32k-r32 cpu #x3000) #xDEADBEEF)

    ;; 3. Privileged LMR in user mode -> IDT slot 4 (ILL) via ns32532-step-sys
    (ns32k-lmr cpu +mmu-msr+ 0) ; unmapped for IDT test
    ;; Module descriptor at #x0900: SB=#x0A00, link=0, PB=#x0C00
    (ns32k-phys-w32 #x0900 #x0A00)
    (ns32k-phys-w32 #x0908 #x0C00)
    ;; IDT slot 4 (#x0800 + 16): mod=#x0900, off=#x0020 -> handler PC = #x0C20
    (ns32k-phys-w32 (+ #x0800 (* 4 4)) (logior (ash #x0020 16) #x0900))
    (ns32k-load cpu (ns32k-assemble '((lmr 12 :r0)) #x1000) #x1000)
    (setf (ns32k-pc cpu) #x1000
          (ns32k-psr cpu) +psr-u+)
    (ns32532-step-sys cpu)
    (chk "priv-idt-pc" (ns32k-pc cpu) #x0C20)
    (chk "priv-idt-sup" (logand (ns32k-psr cpu) +psr-u+) 0))
  (format t "ns32k_sys: ~D failures~%" *fails*)
  (when (> *fails* 0) (error "ns32k_sys failed")))

(run-tests)
