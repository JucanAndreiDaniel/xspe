;;;; state.lisp - the Alpha state: the register files, FPCR, the lock flag, the cycle counter, control flow, exceptions, memory.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One state for every model [AAH] 3.1 *(unverified)*:
;;;;
;;;;   r            R0-R31, 64 bits; R31 reads as zero and a write to it is
;;;;                dropped (core's :zero)
;;;;   f            F0-F31, 64 bits, in the register formats of the
;;;;                floating-point data types (ieee.lisp, vax.lisp); F31
;;;;                reads as zero (+0.0 in every format)
;;;;   pc npc       the instruction and the next one (no delay slot)
;;;;   fpcr         the floating-point control register (ieee.lisp)
;;;;   lock lock-addr  the lock flag and the locked range's address of
;;;;                LDx_L/STx_C (int.lisp)
;;;;   pcc          the processor cycle counter of RPCC: bits 31-0 the
;;;;                count, bits 63-32 the offset that the operating system
;;;;                keeps there [AAH] 4.11.? *(unverified)*
;;;;   intr         the VAX-compatibility interrupt flag of RC and RS
;;;;   exc faddr    a pending exception and its address, for the step
;;;;   exc-sum exc-mask  an arithmetic trap's exception summary and register
;;;;                write mask (below)
;;;;   shadow       1 while a trap is held in its shadow (below)
;;;;   palfn        CALL_PAL's function, for the PAL hook (pal.lisp)
;;;;   stop refused a stop and a refusal (exec.lisp)
;;;;
;;;; Alpha has no condition codes: a compare writes a register [AAH] 4.2.
;;;;
;;;; Control flow (docs/norm.md topic 4): no delay slot. A branch's target
;;;; is the updated PC (the instruction + 4) plus 4 times the displacement
;;;; (:rel-base :next).
;;;;
;;;; Exceptions (docs/norm.md, topic 3): a body raises by kind and the code
;;;; is left in exc; a raise leaves the body at once (:exit). The kinds:
;;;;
;;;;   :illegal       OPCDEC: an encoding no model's table has, a reserved
;;;;                  CALL_PAL function, a PALcode-reserved opcode outside
;;;;                  PAL mode
;;;;   :alignment     an unaligned access of a load or store that requires
;;;;                  alignment (:address, :access :load or :store)
;;;;   :float :overflow  an arithmetic trap: a floating-point exception
;;;;                  (ieee.lisp, vax.lisp) or an integer overflow of a /V
;;;;                  instruction; exc-sum holds the summary bits and
;;;;                  exc-mask the registers written (below)
;;;;   :call-pal      CALL_PAL with a defined function (pal.lisp)
;;;;   :not-described a refusal (sh-refused names it)
;;;;
;;;; The arithmetic traps are imprecise [AAH] 4.7.7 and 5.? *(unverified)*:
;;;; the trap is reported at some instruction after the one that caused
;;;; it, no later than the next TRAPB or EXCB, and the instructions in
;;;; between (the trap shadow) may have run. The PALcode gives the
;;;; operating system the exception summary (bit 0 SWC, software
;;;; completion requested; 1 INV; 2 DZE; 3 OVF; 4 UNF; 5 INE; 6 IOV) and
;;;; the register write mask (bit n for Rn, bit 32 + n for Fn: the
;;;; registers that the trapping instructions wrote). Decision E (the
;;;; maintainer chose it): a model property, resolved when the description
;;;; is transpiled (zero cost):
;;;;
;;;;   :precise-traps (ev6, ev67, ev68; [EV6HRM] *(unverified)*)
;;;;                  the trap is reported at the instruction that caused
;;;;                  it: exc-sum and exc-mask are its own, pc stays at the
;;;;                  instruction (the run-loop contract) and the trap PC,
;;;;                  where the program goes on, is pc + 4 (faddr)
;;;;   the others     (ev4 to pca56) the trap is held: the instruction
;;;;                  completes, exc-sum and exc-mask gather it (an OR with
;;;;                  those of earlier traps held in the same shadow) and
;;;;                  shadow is 1. The shadow ends at the next TRAPB, EXCB,
;;;;                  CALL_PAL, branch or jump (defalpha's :shadow-end): it
;;;;                  raises the held trap before it runs, pc at it, and
;;;;                  the trap PC is that pc (faddr). Where in the shadow a
;;;;                  chip reports is the chip's; the end of the shadow is
;;;;                  the latest point the rules of software completion let
;;;;                  it, and a program that keeps them (no register of the
;;;;                  shadow read or written again before the TRAPB, no
;;;;                  branch out of it) sees no difference.
;;;;
;;;; Where the destination is written before the trap (an integer /V: the
;;;; truncated result [AAH] 4.2 *(unverified)*) the body writes it and then
;;;; traps. What is UNPREDICTABLE: the destination of a floating-point
;;;; instruction that traps (written (undefined 64), ieee.lisp).
;;;;
;;;; Memory (topic 8): little-endian, 64-bit virtual addresses. The core's
;;;; flat space takes an address modulo 2^32; the translation of a
;;;; 43- to 48-bit virtual address space is the PALcode's and the
;;;; operating system's, so the machine's (README.md, "The boundary").

(in-package :isa.alpha)

(defstruct (alpha (:conc-name alpha-))
  (r (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (f (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (pc 0 :type (unsigned-byte 64))
  (npc 0 :type (unsigned-byte 64))
  (fpcr 0 :type (unsigned-byte 64))
  (lock 0 :type (unsigned-byte 8))
  (lock-addr 0 :type (unsigned-byte 64))
  (pcc 0 :type (unsigned-byte 64))
  (intr 0 :type (unsigned-byte 8))
  (ipr (make-array 1024 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (1024)))
  (exc 0 :type (unsigned-byte 16))
  (faddr 0 :type (unsigned-byte 64))
  (exc-sum 0 :type (unsigned-byte 64))
  (exc-mask 0 :type (unsigned-byte 64))
  (shadow 0 :type (unsigned-byte 8))
  (palfn 0 :type (unsigned-byte 32))
  (stop 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8))
  ;; System-mode architectural IPRs & PALcode state ([AAH] II-A, [QEMU] target/alpha/cpu.h)
  (ps 0 :type (unsigned-byte 64))          ; CM[4:3] (0=K,1=E,2=S,3=U), VMM[5], SW[1:0]
  (ipl 0 :type (unsigned-byte 8))          ; Interrupt Priority Level (0..31)
  (vptb 0 :type (unsigned-byte 64))        ; Virtual Page Table Base
  (asn 0 :type (unsigned-byte 8))          ; Address Space Number (0..255)
  (palbr 0 :type (unsigned-byte 64))       ; PALcode Base Register
  (exc-addr 0 :type (unsigned-byte 64))    ; Exception Address (bit 0 = saved PAL mode)
  (mm-stat 0 :type (unsigned-byte 64))     ; Memory Management Status (WR/ACV/FOR/FOW/OPCODE/RA)
  (va 0 :type (unsigned-byte 64))          ; Faulting Virtual Address
  (ptbr 0 :type (unsigned-byte 64))        ; Page Table Base Register (PFN of L1/L0 table)
  (ksp 0 :type (unsigned-byte 64))         ; Kernel Stack Pointer
  (esp 0 :type (unsigned-byte 64))         ; Executive Stack Pointer
  (ssp 0 :type (unsigned-byte 64))         ; Supervisor Stack Pointer
  (usp 0 :type (unsigned-byte 64))         ; User Stack Pointer
  (unique 0 :type (unsigned-byte 64))      ; Process Unique Value (TLS)
  (whami 0 :type (unsigned-byte 64))       ; CPU ID (Who Am I)
  (sysvalue 0 :type (unsigned-byte 64))    ; OS per-CPU system value
  (mces 0 :type (unsigned-byte 64))        ; Machine Check Error Summary
  (sirr 0 :type (unsigned-byte 32))        ; Software Interrupt Request Register
  (astrr 0 :type (unsigned-byte 8))        ; AST Request Register
  (aster 0 :type (unsigned-byte 8))        ; AST Enable Register
  (fen 1 :type (unsigned-byte 8))          ; Floating-Point Enable (1 at reset)
  (irq-pending 0 :type (unsigned-byte 32)) ; Pending hardware interrupt bitmask
  (irq-level 0 :type (unsigned-byte 8))    ; Highest pending interrupt level
  (mmu-en 0 :type (unsigned-byte 8))       ; 0 = flat physical, 1 = Alpha MMU active
  (va-48 0 :type (unsigned-byte 8))        ; 0 = 3-level 43-bit VA, 1 = 4-level 48-bit VA (EV6)
  (itb-tag-reg 0 :type (unsigned-byte 64)) ; Staged ITB_TAG for ITB_PTE insert
  (dtb-tag-reg 0 :type (unsigned-byte 64)) ; Staged DTB_TAG for DTB_PTE insert
  (dtb-alt-cm 0 :type (unsigned-byte 8))   ; Alternate mode for HW_LD/a, HW_ST/a
  ;; 64-entry Instruction TLB (ITB) & 64-entry Data TLB (DTB)
  (itb-tag (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (64)))
  (itb-pte (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (64)))
  (itb-asn (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (64)))
  (itb-ptr 0 :type (unsigned-byte 8))
  (dtb-tag (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (64)))
  (dtb-pte (make-array 64 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (64)))
  (dtb-asn (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (64)))
  (dtb-ptr 0 :type (unsigned-byte 8)))

;;; pending exceptions (alpha-exc): the description's own numbers
(defconstant +exc-opcdec+ 1)              ; an illegal or reserved instruction
(defconstant +exc-unalign-load+ 2)        ; an unaligned load
(defconstant +exc-unalign-store+ 3)       ; an unaligned store
(defconstant +exc-arith+ 4)               ; an arithmetic trap (exc-sum, exc-mask)
(defconstant +exc-call-pal+ 5)            ; CALL_PAL (palfn)
(defconstant +exc-itb-miss+ 6)            ; Instruction TLB miss
(defconstant +exc-dtb-miss-single+ 7)     ; Data TLB single miss
(defconstant +exc-dtb-miss-double+ 8)     ; Data TLB double miss (VPTE miss)
(defconstant +exc-acv+ 9)                 ; Access Control Violation / TNV
(defconstant +exc-for+ 10)                ; Fault On Read
(defconstant +exc-fow+ 11)                ; Fault On Write
(defconstant +exc-foe+ 12)                ; Fault On Execute
(defconstant +exc-fen+ 13)                ; Floating-Point Disabled
(defconstant +exc-interrupt+ 14)          ; Hardware/software interrupt
(defconstant +exc-mchk+ 15)               ; Machine check
(defconstant +exc-refused+ #x100)         ; not described yet: the step stops (alpha-refused says what)

;;; what a refusal names (alpha-refused): each a thing the description does
;;; not describe yet, with the reason in the file that refuses it
(defconstant +refused-undescribed+ 1)     ; an encoding of the table without semantics (exec.lisp)
(defconstant +refused-pal-mode+ 2)        ; CALL_PAL in an LLE build: PAL mode (pal.lisp)
(defconstant +refused-no-pal+ 3)          ; CALL_PAL with no PAL hook of a machine (pal.lisp)
(defconstant +refused-unpredictable+ 4)   ; an outcome the handbook leaves UNPREDICTABLE (int.lisp: STx_C)

;;; the exception summary of an arithmetic trap (header)
(defconstant +sum-swc+ 1)
(defconstant +sum-inv+ 2)
(defconstant +sum-dze+ 4)
(defconstant +sum-ovf+ 8)
(defconstant +sum-unf+ 16)
(defconstant +sum-ine+ 32)
(defconstant +sum-iov+ 64)

;;; internal processor register (IPR) table bounds and model EXC_ADDR indices (pal.lisp, sys.lisp)
(defconstant +alpha-ipr-count+ 1024)
(defconstant +alpha-tlb-entries+ 64)
(defconstant +ev4-ipr-exc-addr+ #x24)     ; 21064 Ibox IPR 4 (0x20 | 4)
(defconstant +ev5-ipr-exc-addr+ #x10B)    ; 21164 Ibox IPR 0x10B
(defconstant +ev6-ipr-exc-addr+ #x0F)     ; 21264 Ibox EXC_ADDR (index 0x0F)

;;; ---- registers -------------------------------------------------------------------
;;;
;;; docs/norm.md, topics 1 and 2. FPCR's fields [AAH] 4.7.8 *(unverified)*:
;;; DNZ 48 (denormal operands to zero), INVD 49, DZED 50, OVFD 51 (trap
;;; disables), INV 52, DZE 53, OVF 54, UNF 55, INE 56, IOV 57 (the
;;; exception bits), DYN 58-59 (the dynamic rounding mode: 0 chopped, 1
;;; minus infinity, 2 normal, 3 plus infinity), UNDZ 60 (underflow to
;;; zero), UNFD 61, INED 62 (trap disables), SUM 63 (the OR of the
;;; exception bits). Bits 47-0 read as zero.

(defregs alpha
  (r :count 32 :width 64 :zero 31 :role :gpr)
  (f :count 32 :width 64 :zero 31 :role :fpr)
  (fpcr :width 64 :codes (inv dze ovf unf ine iov sum)
        :fields ((dnz 48) (invd 49) (dzed 50) (ovfd 51)
                 (inv 52) (dze 53) (ovf 54) (unf 55) (ine 56) (iov 57)
                 (dyn 58 2) (undz 60) (unfd 61) (ined 62) (sum 63)))
  (lock :width 8 :codes t) (lock-addr :width 64) (pcc :width 64 :codes t) (intr :width 8))

;; the bits of FPCR that a model has (header): 63-48
(defconstant +fpcr-mask+ #xFFFF000000000000)

;;; ---- control flow ------------------------------------------------------------------

(defcontrol alpha :pc (alpha-pc cpu) :npc (alpha-npc cpu) :addr-width 64 :insn-bytes 4 :rel-base :next)

;;; ---- exceptions --------------------------------------------------------------------

(defexceptions alpha :place (alpha-exc cpu)
  :record ((:address (alpha-faddr cpu) 64))
  :exit (return-from alpha-sem 0)
  :kinds ((:illegal +exc-opcdec+)
          (:alignment (:load +exc-unalign-load+) (:store +exc-unalign-store+))
          (:float +exc-arith+) (:overflow +exc-arith+)
          (:call-pal +exc-call-pal+)
          (:not-described +exc-refused+)))

;; refuse what is not described yet: WHAT (a +refused-...+) recorded,
;; the step stops; never a silent wrong result (CLAUDE.md)
(defmacro refuse (what)
  `(progn (setf (alpha-refused cpu) ,what) (raise :not-described)))

;; an arithmetic trap (header): the summary SUM (with SWC when the
;; instruction asks for software completion) and the destination's bit
;; MASKBIT of the register write mask; reported now (:precise-traps) or
;; held in the shadow. Either way the body ends.
(defmacro arith-trap (kind sum maskbit)
  `(feature-case
    (:precise-traps
     (setf (alpha-exc-sum cpu) ,sum
           (alpha-exc-mask cpu) (ash 1 ,maskbit)
           (alpha-faddr cpu) (wrap 64 (+ (insn-pc) 4)))
     (raise ,kind))
    (t
     (if (= (alpha-shadow cpu) 0)
         (setf (alpha-exc-sum cpu) ,sum
               (alpha-exc-mask cpu) (ash 1 ,maskbit))
         (setf (alpha-exc-sum cpu) (logior (alpha-exc-sum cpu) ,sum)
               (alpha-exc-mask cpu) (logior (alpha-exc-mask cpu) (ash 1 ,maskbit))))
     (setf (alpha-shadow cpu) 1)
     (return-from alpha-sem 0))))

;; the end of a trap shadow (header): a held trap is raised before the
;; instruction runs, with the trap PC at it
(defmacro shadow-end ()
  `(feature-case
    (:precise-traps nil)
    (t (when (= (alpha-shadow cpu) 1)
         (setf (alpha-shadow cpu) 0
               (alpha-faddr cpu) (insn-pc))
         (raise :float)))))

;;; ---- memory ------------------------------------------------------------------------
;;;
;;; docs/norm.md, topic 8. The accesses of a body:
;;;
;;;   (ld n va access)   an n-bit read at va (n 8 16 32 64)
;;;   (st n va v)        an n-bit write
;;;
;;; An access of n > 8 bits at an address that is not a multiple of n/8
;;; is an alignment fault [AAH] 4.? *(unverified)*, except where the body
;;; aligns the address itself (LDQ_U, STQ_U).

(defmem alpha :order :le :addr-width 64)

(defmacro aligned-check (n va access)
  (if (= n 8)
      nil
      `(when (/= (logand ,va ,(1- (/ n 8))) 0)
         (raise :alignment :address ,va :access ,access))))

(defmacro ld (n va)
  (let ((g (gensym "VA")))
    `(let ((,g (wrap 64 ,va)))
       (aligned-check ,n ,g :load)
       (mem ,n ,g))))

;; a store of this processor to the locked range clears the lock flag
;; (int.lisp, decision I)
(defmacro st (n va v)
  (let ((g (gensym "VA")))
    `(let ((,g (wrap 64 ,va)))
       (aligned-check ,n ,g :store)
       (when (and (= (reg lock) 1) (= (logandc2 ,g (- (model-value :lock-range) 1)) (reg lock-addr)))
         (set-reg lock 0))
       (set-mem ,n ,g (wrap ,n ,v)))))
