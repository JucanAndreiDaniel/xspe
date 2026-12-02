;;;; state.lisp - AArch32's state at EL0 and the accessors every semantics body uses (docs/norm.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Three instruction sets on one state, as the MIPS models share theirs:
;;;; A32 (a word), T32 (a 32-bit Thumb instruction, its first halfword the
;;;; high one) and T16 (a halfword). The ISA in scope tells a body which
;;;; set it is in, so what differs is resolved at transpile time: R15 reads
;;;; the pc plus 8 in A32 and plus 4 in Thumb (Arm ARM E1.2.3, the Sail's
;;;; R_read), and an ALU write of the pc interworks in A32 only.
;;;;
;;;; The registers R0-R14 (user mode: no bank is ever selected, as
;;;; ScarletNX's arm.sail has it), the pc and the CPSR. R15 is the pc place
;;;; (DEFCONTROL), never the file's slot 15: R reads it, the *-WRITE-PC
;;;; forms write it. The CPSR is one flags register with its fields at their
;;;; architectural places (Arm ARM G1.9.3): N Z C V Q, GE, the IT bits
;;;; (IT[1:0] at 26-25, IT[7:2] at 15-10), E, T (here THUMB) and M. The
;;;; model is ARMv8-A's AArch32 at EL0 (a 32-bit Switch program's
;;;; Cortex-A57): unaligned word and halfword accesses are allowed
;;;; (SCTLR.A = 0), data is little-endian (CPSR.E = 0, SETEND is not
;;;; described), and an UNPREDICTABLE encoding raises :unpredictable, which
;;;; a machine delivers as it chooses. The FP and Advanced SIMD registers,
;;;; FPSCR, TPIDRURO and the exclusive monitor are not described yet.

(in-package :isa.a32)

(defisa a32 :width 32 :endian :little :state arm
  :doc "AArch32 A32 at EL0: encodings from sail-arm's instrs32.sail, docs/a32-from-sail.md")
(defisa t32 :width 32 :endian :little :state arm
  :doc "AArch32 T32 (32-bit Thumb) at EL0: the first halfword in the high bits")
(defisa t16 :width 16 :endian :little :state arm
  :doc "AArch32 T16 (16-bit Thumb) at EL0")

(defstruct (arm (:conc-name arm-))
  (r (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))   ; R0-R14; slot 15 is not used (the pc)
  (cpsr #x10 :type (unsigned-byte 32))              ; user mode, A32, IT 0
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8)))

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-unpredictable+ 2)
(defconstant +exc-syscall+ 3)
(defconstant +exc-breakpoint+ 4)
(defconstant +exc-alignment+ 5)

(defregs arm
  (gpr :count 16 :width 32 :role :gpr :slot arm-r)
  (cpsr :width 32 :role :flags :slot arm-cpsr
        :fields ((n 31) (z 30) (c 29) (v 28) (q 27) (it-lo 25 2) (ge 16 4) (it-hi 10 6)
                 (e 9) (thumb 5) (m 0 5))))

;; :unpredictable is AArch32's own kind: an encoding the Arm ARM calls
;; UNPREDICTABLE (the Sail's Error_Unpredictable) does nothing here and
;; leaves the choice to the machine
(defexceptions arm :place (arm-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:unpredictable +exc-unpredictable+) (:syscall +exc-syscall+)
          (:breakpoint +exc-breakpoint+) (:alignment +exc-alignment+)))
;; the length is the step's (2 or 4 bytes): LINK-ADDRESS is the next instruction's address
(defcontrol arm :pc (arm-pc cpu) :npc (arm-npc cpu) :addr-width 32 :insn-bytes :variable :rel-base :pc)
(defmem arm :order :le :addr-width 32)

;;; ---- the instruction set in scope ------------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun thumb-in-scope-p (env)
    (ecase (isa-in-scope env '(thumb-p))
      (a32 nil)
      ((t32 t16) t))))

;; CurrentInstrSet() == InstrSet_A32, a constant of the body's ISA
(defmacro a32-p (&environment env) (if (thumb-in-scope-p env) nil t))

;;; ---- the registers ---------------------------------------------------------------

;; R_read(15): the instruction's address plus 8 (A32) or 4 (Thumb)
(defmacro pc-value (&environment env)
  `(wrap 32 (+ (insn-pc) ,(if (thumb-in-scope-p env) 4 8))))
;; Align(PC, 4): Thumb's base of a literal address and of ADR
(defmacro pc-align4 () `(logand (pc-value) #xFFFFFFFC))

;; R_read(n)
(defmacro r (n)
  (if (integerp n)
      (if (= n 15) `(pc-value) `(reg gpr ,n))
      (let ((g (gensym "N")))
        `(let ((,g ,n)) (if (= ,g 15) (pc-value) (reg gpr ,g))))))
;; R_set(n, v), n not 15 (the Sail's callers write the pc through the *-WRITE-PC forms)
(defmacro set-r (n v) `(set-reg gpr ,n ,v))

;;; ---- writes of the pc (Arm ARM E1.2.3, the Sail's v8_base) ------------------------

;; BranchWritePC: to the address with bit 0 (Thumb) or bits 1-0 (A32) cleared
(defmacro branch-write-pc (address &environment env)
  `(branch-to (logand ,address ,(if (thumb-in-scope-p env) #xFFFFFFFE #xFFFFFFFC))))

;; BXWritePC: bit 0 selects Thumb (1) or A32 (0) and is cleared. An A32
;; target's bit 1 stays (Unpredictable_A32FORCEALIGNPC false): the fetch at
;; it raises :alignment (exec.lisp)
(defmacro bx-write-pc (address)
  (let ((a (gensym "A")))
    `(let ((,a ,address))
       (set-reg-field cpsr thumb (bit-at ,a 0))
       (branch-to (logand ,a #xFFFFFFFE)))))

;; ALUWritePC: interworking in A32, a branch in Thumb
(defmacro alu-write-pc (address &environment env)
  (if (thumb-in-scope-p env) `(branch-write-pc ,address) `(bx-write-pc ,address)))

;; LoadWritePC: interworking (ARMv5 and later)
(defmacro load-write-pc (address) `(bx-write-pc ,address))

;;; ---- the IT block (Arm ARM E1.2.4; the Sail's ITSTATE, PSTATE.IT) ------------------

(defmacro itstate () `(logior (ash (reg-field cpsr it-hi) 2) (reg-field cpsr it-lo)))
(defmacro set-itstate (v)
  (let ((g (gensym "V")))
    `(let ((,g ,v)) (set-reg-fields cpsr it-hi (ash ,g -2) it-lo (logand ,g 3)))))
;; InITBlock(): Thumb only (A32's ITSTATE is 0)
(defmacro in-it-block () `(/= (logand (itstate) 15) 0))
(defmacro last-in-it-block () `(= (logand (itstate) 15) 8))

;;; ---- the condition (Arm ARM F1.3, the Sail's ConditionHolds) ------------------------

;; COND<3:1> picks a test of NZCV, COND<0> negates it, except for 1111 (always)
(defmacro condition-holds (cond)
  (let ((c (gensym "C")) (r (gensym "R")))
    `(let* ((,c ,cond)
            (,r (case (ash ,c -1)
                  (0 (reg-field cpsr z))
                  (1 (reg-field cpsr c))
                  (2 (reg-field cpsr n))
                  (3 (reg-field cpsr v))
                  (4 (logand (reg-field cpsr c) (- 1 (reg-field cpsr z))))
                  (5 (b2i (= (reg-field cpsr n) (reg-field cpsr v))))
                  (6 (logand (b2i (= (reg-field cpsr n) (reg-field cpsr v))) (- 1 (reg-field cpsr z))))
                  (t 1))))
       (= (if (and (= (bit-at ,c 0) 1) (/= ,c 15)) (- 1 ,r) ,r) 1))))

;; Thumb's ConditionPassed(): CurrentCond is ITSTATE<7:4> in an IT block, else AL
(defmacro it-condition-passed ()
  `(or (not (in-it-block)) (condition-holds (ash (itstate) -4))))

;;; ---- the flags ------------------------------------------------------------------------

;; AddWithCarry's NZCV (Arm ARM J1.1.3): of the 32-bit result r of a + b + cin
(defmacro set-nzcv-add (r a b cin)
  `(set-reg-fields cpsr n (bit-at ,r 31) z (b2i (= ,r 0))
                        c (carry-out 32 ,a ,b ,cin) v (add-overflow 32 ,a ,b ,cin)))
;; a logical result's N Z, and the shifter's carry; V kept
(defmacro set-nzc (r carry)
  `(set-reg-fields cpsr n (bit-at ,r 31) z (b2i (= ,r 0)) c ,carry))
;; N and Z alone (MUL, MLA ...: C and V kept, Arm ARM ARMv6 and later)
(defmacro set-nz (r)
  `(set-reg-fields cpsr n (bit-at ,r 31) z (b2i (= ,r 0))))
