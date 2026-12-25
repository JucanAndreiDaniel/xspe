;;;; state.lisp - National Semiconductor NS32000 architectural state, memory, stream and flags.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.ns32k)

(defmacro n32 (x) `(logand ,x #xFFFFFFFF))

;;; ---- PSR bit constants (16-bit Processor Status Register) ----
(defconstant +psr-c+ #x0001)  ; Carry
(defconstant +psr-t+ #x0002)  ; Trace
(defconstant +psr-l+ #x0004)  ; Low (unsigned less-than)
(defconstant +psr-f+ #x0020)  ; Flag (signed overflow, bit test, bounds check, string match)
(defconstant +psr-z+ #x0040)  ; Zero
(defconstant +psr-n+ #x0080)  ; Negative (signed less-than)
(defconstant +psr-u+ #x0100)  ; User mode (0=supervisor, 1=user)
(defconstant +psr-s+ #x0200)  ; Stack select (0=SP0, 1=SP1)
(defconstant +psr-p+ #x0400)  ; Trace pending
(defconstant +psr-i+ #x0800)  ; Interrupt enable

;;; ---- Exception codes ----
(defconstant +exc-none+    0)
(defconstant +exc-illegal+ 1)  ; UND (undefined instruction)
(defconstant +exc-dvz+     2)  ; DVZ (integer divide by zero)
(defconstant +exc-flg+     3)  ; FLG (flag trap)
(defconstant +exc-svc+     4)  ; SVC (supervisor call)
(defconstant +exc-bpt+     5)  ; BPT (breakpoint trap)
(defconstant +exc-priv+    6)  ; ILL (privileged instruction in user mode)
(defconstant +exc-fpu+     7)  ; SLV / FPU trap
(defconstant +exc-refused+ 8)  ; Refused (unimplemented / reserved addressing mode)
(defconstant +exc-abt+     9)  ; ABT (MMU address translation / protection abort)
(defconstant +exc-trc+    10)  ; TRC (trace trap: PSR.T / PSR.P)
(defconstant +exc-dbg+    11)  ; DBG (hardware breakpoint BPR0/BPR1 or NS32532 debug)
(defconstant +exc-nmi+    12)  ; NMI (non-maskable interrupt)
(defconstant +exc-int+    13)  ; INT (maskable external interrupt)

;;; ---- MMU Register Indices (LMR / SMR) ----
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defconstant +mmu-bpr0+  #x0) ; Breakpoint Register 0
  (defconstant +mmu-bpr1+  #x1) ; Breakpoint Register 1
  (defconstant +mmu-pf0+   #x4) ; Program Flow 0 (NS32082)
  (defconstant +mmu-pf1+   #x5) ; Program Flow 1 (NS32082)
  (defconstant +mmu-sc+    #x8) ; Sequential Count (NS32082)
  (defconstant +mmu-tear+  #x9) ; Translation Exception Address Register (NS32532)
  (defconstant +mmu-msr+   #xA) ; Memory Management Status (NS32082) / MCR (NS32532)
  (defconstant +mmu-bcnt+  #xB) ; Breakpoint Count (NS32082)
  (defconstant +mmu-ptb0+  #xC) ; Page Table Base 0 (Supervisor / Single Space)
  (defconstant +mmu-ptb1+  #xD) ; Page Table Base 1 (User Space when DS=1)
  (defconstant +mmu-ivar0+ #xE) ; Invalidate Virtual Address 0 (NS32532)
  (defconstant +mmu-ivar1+ #xF) ; Invalidate Virtual Address 1 (NS32532)
  (defconstant +mmu-eia+   #xF) ; Error/Invalidate Address (NS32082) / IVAR1 (NS32532)
  (defconstant +ns32k-tlb-size+ 32))

;;; NS32082 MSR bit masks ([NS32KPRM] *(unverified)*)
(defconstant +msr-te+   #x00000001) ; Translation Error
(defconstant +msr-ed+   #x00000004) ; External Breakpoint Detect
(defconstant +msr-bd+   #x00000008) ; Breakpoint Detect
(defconstant +msr-tu+   #x00010000) ; Translate User Space
(defconstant +msr-ts+   #x00020000) ; Translate Supervisor Space
(defconstant +msr-ds+   #x00040000) ; Dual Space (PTB1 for User)
(defconstant +msr-ao+   #x00080000) ; Access Override
(defconstant +msr-ben+  #x00100000) ; Breakpoint Enable
(defconstant +msr-ub+   #x00200000) ; User Breakpoint
(defconstant +msr-ai+   #x00400000) ; Abort Interrupt
(defconstant +msr-ft+   #x00800000) ; Flow Trace

;;; NS32532 MCR bit masks ([NS32KPRM] *(unverified)*)
(defconstant +mcr-tu+   #x00000001) ; Translate User Space
(defconstant +mcr-ts+   #x00000002) ; Translate Supervisor Space
(defconstant +mcr-ds+   #x00000004) ; Dual Space (PTB1 for User)
(defconstant +mcr-ao+   #x00000008) ; Access Override

;;; PTE bit masks (NS32082 & NS32532)
(defconstant +pte-v+    #x00000001) ; Valid
(defconstant +pte-pl+   #x00000006) ; Protection Level bits [2:1]
(defconstant +pte-r+    #x00000008) ; Referenced
(defconstant +pte-m+    #x00000010) ; Modified
(defconstant +pte-ci+   #x00000040) ; Cache Inhibit (NS32532)

;;; ---- Operand descriptor kinds (stored inline on NS32K-CPU to avoid consing) ----
(defconstant +opk-gpr+ 0)
(defconstant +opk-fpr+ 1)
(defconstant +opk-mem+ 2)
(defconstant +opk-imm+ 3)
(defconstant +opk-tos+ 4)

;;; ---- Architectural state ----

(defstruct (ns32k-cpu (:conc-name ns32k-))
  (r       (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (f       (make-array 8 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (8)))
  (pc      0 :type (unsigned-byte 32))
  (npc     0 :type (unsigned-byte 32))
  (fp      0 :type (unsigned-byte 32))
  (sp0     0 :type (unsigned-byte 32))
  (sp1     0 :type (unsigned-byte 32))
  (sb      0 :type (unsigned-byte 32))
  (intbase 0 :type (unsigned-byte 32))
  (mod     0 :type (unsigned-byte 16))
  (psr     0 :type (unsigned-byte 16))
  (cfg     #x0000000F :type (unsigned-byte 32))
  (fsr     0 :type (unsigned-byte 32))
  (dbg     (make-array 5 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (5)))
  (mmu     (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (mem     (make-array 4096 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (4096)))
  (opk     (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (2)))
  (opl     (make-array 2 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (2)))
  (opi     (make-array 2 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (2)))
  (idxb    (make-array 2 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (2)))
  (stop    0 :type (unsigned-byte 8))
  (exc     0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8))
  ;; ---- System mode state: NS32082 / NS32532 MMU 32-entry TLB & Interrupt Controller ----
  (sys-mode  0 :type (unsigned-byte 8))  ; 0 = legacy 4 KiB flat RAM, 1 = full MMU + 32-bit physical memory + IDT
  (tlb-tag   (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32))) ; bit0=valid, bit1=space(0=Sup,1=User), bits31..9=VPN
  (tlb-pte   (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32))) ; cached L2 PTE (PFN + effective min(L1,L2) PL + R/M + CI)
  (tlb-l2a   (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32))) ; physical address of L2 PTE for clean-TLB write-hit M writeback
  (tlb-next  0 :type (unsigned-byte 8))  ; round-robin replacement pointer (0..31)
  (irq-pend  0 :type (unsigned-byte 8))  ; 1 = maskable external INT pending
  (irq-vec   0 :type (unsigned-byte 8))  ; external interrupt vector (0=non-vectored, 16..255=vectored)
  (nmi-pend  0 :type (unsigned-byte 8))  ; 1 = non-maskable NMI pending
  (eoi-count 0 :type (unsigned-byte 32)) ; RETI end-of-interrupt counter
  (cinv-cnt  0 :type (unsigned-byte 32))) ; NS32532 CINV cache/TLB invalidation counter

(defregs ns32k-cpu
  (r       :count 8 :width 32 :role :gpr :slot ns32k-r)
  (f       :count 8 :width 64 :role :fpr :slot ns32k-f)
  (psr     :width 16 :role :flags :codes (c l f z n) :slot ns32k-psr
           :fields ((c 0) (tr 1) (l 2) (f 5) (z 6) (n 7) (u 8) (s 9) (p 10) (i 11)))
  (fp      :width 32 :slot ns32k-fp)
  (sp0     :width 32 :slot ns32k-sp0)
  (sp1     :width 32 :slot ns32k-sp1)
  (sb      :width 32 :slot ns32k-sb)
  (intbase :width 32 :slot ns32k-intbase)
  (mod     :width 16 :slot ns32k-mod)
  (cfg     :width 32 :slot ns32k-cfg)
  (fsr     :width 32 :slot ns32k-fsr))

(defcontrol ns32k-cpu :pc (ns32k-pc cpu) :npc (ns32k-npc cpu) :addr-width 32 :insn-bytes :variable :rel-base :pc)

;;; ---- Active stack pointer (SP0 when PSR.S=0, SP1 when PSR.S=1) ----

(defun ns32k-sp (cpu)
  (declare (type ns32k-cpu cpu))
  (if (not (zerop (logand (ns32k-psr cpu) +psr-s+)))
      (ns32k-sp1 cpu)
      (ns32k-sp0 cpu)))

(defun ns32k-set-sp (cpu v)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) v))
  (let ((w (n32 v)))
    (if (not (zerop (logand (ns32k-psr cpu) +psr-s+)))
        (setf (ns32k-sp1 cpu) w)
        (setf (ns32k-sp0 cpu) w))
    w))

;;; ---- Physical memory hooks (used in system mode; flat 4 GiB guest memory) ----

(defun ns32k-phys-r8 (pa)
  (declare (type (unsigned-byte 32) pa))
  (mem-read 8 pa))

(defun ns32k-phys-w8 (pa v)
  (declare (type (unsigned-byte 32) pa) (type (unsigned-byte 8) v))
  (mem-write 8 pa v)
  v)

(defun ns32k-phys-r32 (pa)
  (declare (type (unsigned-byte 32) pa))
  (logior (the (unsigned-byte 32) (ns32k-phys-r8 pa))
          (ash (the (unsigned-byte 32) (ns32k-phys-r8 (n32 (+ pa 1)))) 8)
          (ash (the (unsigned-byte 32) (ns32k-phys-r8 (n32 (+ pa 2)))) 16)
          (ash (the (unsigned-byte 32) (ns32k-phys-r8 (n32 (+ pa 3)))) 24)))

(defun ns32k-phys-w32 (pa v)
  (declare (type (unsigned-byte 32) pa v))
  (ns32k-phys-w8 pa (logand v #xFF))
  (ns32k-phys-w8 (n32 (+ pa 1)) (logand (ash v -8) #xFF))
  (ns32k-phys-w8 (n32 (+ pa 2)) (logand (ash v -16) #xFF))
  (ns32k-phys-w8 (n32 (+ pa 3)) (logand (ash v -24) #xFF))
  v)

;;; ---- Memory, stack & stream accessors live in mmu.lisp ----

(defun ns32k-sext32 (v bits)
  (declare (type (unsigned-byte 32) v) (type (unsigned-byte 8) bits))
  (let* ((mask (if (>= bits 32) #xFFFFFFFF (n32 (- (ash 1 bits) 1))))
         (sign (ash 1 (- bits 1)))
         (x (logand v mask)))
    (if (not (zerop (logand x sign)))
        (n32 (logior x (logand #xFFFFFFFF (lognot mask))))
        x)))

;;; ---- Width / signedness / PSR flag helpers ----

(defun ns32k-size-mask (bytes)
  (declare (type (unsigned-byte 8) bytes))
  (cond ((= bytes 1) #xFF)
        ((= bytes 2) #xFFFF)
        (t           #xFFFFFFFF)))

(defun ns32k-size-bits (bytes)
  (declare (type (unsigned-byte 8) bytes))
  (cond ((= bytes 1) 8)
        ((= bytes 2) 16)
        (t           32)))

(defun ns32k-to-signed (v bytes)
  (declare (type (unsigned-byte 32) v) (type (unsigned-byte 8) bytes))
  (let* ((bits (ns32k-size-bits bytes))
         (mask (ns32k-size-mask bytes))
         (sign (ash 1 (- bits 1)))
         (x (logand v mask)))
    (if (not (zerop (logand x sign)))
        (- (the (signed-byte 64) x) (the (signed-byte 64) (ash 1 bits)))
        (the (signed-byte 64) x))))

(defun ns32k-set-flag (cpu bit val)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 16) bit) (type (unsigned-byte 8) val))
  (if (not (zerop val))
      (setf (ns32k-psr cpu) (logior (ns32k-psr cpu) bit))
      (setf (ns32k-psr cpu) (logand (ns32k-psr cpu) (logand #xFFFF (lognot bit)))))
  0)

(defun ns32k-flag-p (cpu bit)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 16) bit))
  (not (zerop (logand (ns32k-psr cpu) bit))))

(defun ns32k-set-cf (cpu c f)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) c f))
  (ns32k-set-flag cpu +psr-c+ c)
  (ns32k-set-flag cpu +psr-f+ f))

(defun ns32k-set-cmp (cpu s1 s2 bytes)
  "set PSR N, Z, L for CMP src1, src2 (Z: s1==s2, N: s1<s2 signed, L: s1<s2 unsigned)"
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) s1 s2) (type (unsigned-byte 8) bytes))
  (let* ((mask (ns32k-size-mask bytes))
         (u1 (logand s1 mask))
         (u2 (logand s2 mask))
         (i1 (ns32k-to-signed u1 bytes))
         (i2 (ns32k-to-signed u2 bytes)))
    (ns32k-set-flag cpu +psr-z+ (if (= u1 u2) 1 0))
    (ns32k-set-flag cpu +psr-n+ (if (< i1 i2) 1 0))
    (ns32k-set-flag cpu +psr-l+ (if (< u1 u2) 1 0))))

(defun ns32k-cond-p (cpu cc)
  "evaluate Series 32000 condition code CC (0..15) against PSR"
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) cc))
  (let ((c (ns32k-flag-p cpu +psr-c+))
        (l (ns32k-flag-p cpu +psr-l+))
        (f (ns32k-flag-p cpu +psr-f+))
        (z (ns32k-flag-p cpu +psr-z+))
        (n (ns32k-flag-p cpu +psr-n+)))
    (cond ((= cc 0)  z)                          ; EQ
          ((= cc 1)  (not z))                    ; NE
          ((= cc 2)  c)                          ; CS
          ((= cc 3)  (not c))                    ; CC
          ((= cc 4)  (and (not l) (not z)))      ; HI (unsigned >)
          ((= cc 5)  (or l z))                   ; LS (unsigned <=)
          ((= cc 6)  (and (not n) (not z)))      ; GT (signed >)
          ((= cc 7)  (or n z))                   ; LE (signed <=)
          ((= cc 8)  f)                          ; FS
          ((= cc 9)  (not f))                    ; FC
          ((= cc 10) l)                          ; LO (unsigned <)
          ((= cc 11) (not l))                    ; HS (unsigned >=)
          ((= cc 12) n)                          ; LT (signed <)
          ((= cc 13) (not n))                    ; GE (signed >=)
          ((= cc 14) t)                          ; UT / BR
          (t         nil))))                     ; UF

(defun ns32k-raise (cpu code)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 8) code))
  (setf (ns32k-exc cpu) code)
  0)

(defun ns32k-reset (cpu &optional (pc 0) (sp #xF00))
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) pc sp))
  (dotimes (i 8)
    (setf (aref (ns32k-r cpu) i) 0
          (aref (ns32k-f cpu) i) 0))
  (dotimes (i 5) (setf (aref (ns32k-dbg cpu) i) 0))
  (dotimes (i 16) (setf (aref (ns32k-mmu cpu) i) 0))
  (setf (ns32k-pc cpu) (n32 pc)
        (ns32k-npc cpu) (n32 pc)
        (ns32k-fp cpu) (n32 sp)
        (ns32k-sp0 cpu) (n32 sp)
        (ns32k-sp1 cpu) (n32 sp)
        (ns32k-sb cpu) 0
        (ns32k-intbase cpu) 0
        (ns32k-mod cpu) 0
        (ns32k-psr cpu) 0
        (ns32k-cfg cpu) #x0000000F
        (ns32k-fsr cpu) 0
        (ns32k-stop cpu) 0
        (ns32k-exc cpu) 0
        (ns32k-refused cpu) 0)
  0)

(defun ns32k-start (cpu pc sp)
  (declare (type ns32k-cpu cpu) (type (unsigned-byte 32) pc sp))
  (ns32k-reset cpu pc sp))
