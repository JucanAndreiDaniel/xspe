;;;; state.lisp - the one MIPS state every model runs on, and the accessors every semantics body uses.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One abstract machine for every MIPS model (model.lisp): the state is the
;;;; union of what the models architect, and a model uses the part it has.
;;;; [MIPSIV] ch. 1 and [R3000] ch. 2: 32 general registers with r0 hard-wired
;;;; to 0, HI and LO, the pc; coprocessor 0 (system control), 1 (the FPU), 2
;;;; (a coprocessor of the implementation: the PS1's GTE, the PS2's VU0).
;;;;
;;;;  - gpr:   the 32 GPRs, 64 bits. In a model of :xlen 32 (R3000A) each
;;;;           holds a 32-bit value zero-extended (its high half is always 0);
;;;;           in a model of :xlen 64 (R5900) the full register. A 32-bit
;;;;           result is written through SET-GPR32, which in a 64-bit model
;;;;           sign-extends it ([MIPSIV] 1.4: "32-bit operations ... sign-
;;;;           extend"), so a MIPS I program computes the same 32-bit values on
;;;;           both: the PS1's code runs on the PS2's EE.
;;;;  - gprhi: the high 64 bits of each GPR of the R5900, which are 128 bits
;;;;           wide for its multimedia instructions (MMI, lq/sq) [EEUM].
;;;;  - hi lo: the multiply/divide results; hi1 lo1 the R5900's second
;;;;           pipeline's (mult1, div1 ...); sa the R5900's shift amount
;;;;           register (mtsa, qfsrv).
;;;;  - pc npc nnpc: the instruction executing, the next one (its delay slot
;;;;           when it is a branch) and the one after. A step moves npc to pc
;;;;           and nnpc to npc; a taken branch writes nnpc (BRANCH-TO), so the
;;;;           delay slot runs first; a branch-likely not taken skips its slot
;;;;           (NULLIFY). jmp: 1 if the instruction wrote nnpc; bd: 1 while
;;;;           the instruction executing is in a delay slot (Cause.BD).
;;;;  - ldr ldv: a load in flight in its load delay slot (the R3000A's: the
;;;;           next instruction still sees the old value) [R3000] 2.5.
;;;;  - cop0:  the coprocessor 0 registers (32 bits each).
;;;;  - fpr fcr31 facc: the R5900's single-precision FPU registers, its
;;;;           control/status register and its accumulator [EEUM] ch. 8.
;;;;  - cop2d cop2c: coprocessor 2's data and control registers as mfc2/cfc2
;;;;           number them (the GTE's [PSXSPX]; the VU0's integer and special
;;;;           registers vi0-vi15, status, MAC, clip, R, I, Q ... [VUUM]).
;;;;  - vf:    VU0's 32 floating-point vectors, lanes x y z w at 4r+0 ... 4r+3.
;;;;  - exc:   an exception left for the run loop (codes below).
;;;;  - lfr lfv: in a model with :load-delay, the load in flight while the
;;;;           instruction executes (ldr ldv as the step found them):
;;;;           lwl/lwr merge with it (mips1.lisp GPR-INFLIGHT). 0 outside a step.
;;;;  - bt:    1 while the instruction executing is in the delay slot of a
;;;;           branch that was taken (Cause.BT, [PSXSPX] "cop0r13"); in a
;;;;           model with :load-delay bd is then 1 for the slot of any branch,
;;;;           taken or not, as Cause.BD is (exec.lisp).
;;;;  - cpcond0: the R5900's coprocessor 0 condition (BC0F/BC0T), which its
;;;;           machine sets from the DMAC [EEUM] (cop0.lisp).
;;;;  - cop0x: the R5900's COP0 registers with their own moves: 1 IAB, 2
;;;;           IABM, 3 DAB, 4 DABM, 5 DVB, 6 DVBM, 8 PCR0, 9 PCR1 (cop0.lisp).
;;;;  - tlb:   the R5900's 48 TLB entries, 4 words each: PageMask, EntryHi,
;;;;           EntryLo0, EntryLo1 (cop0.lisp).
;;;;  - vacc:  VU0's accumulator ACC, lanes x y z w (vu0.lisp).
;;;;
;;;; Slots may be added, never renamed (the recompiler addresses them by
;;;; offset, other areas read them by name).
;;;;
;;;; Memory: both CPUs are used little-endian; the core's guest memory
;;;; (src/core/mem.lisp) is big-endian, so an access is the byte swap of the
;;;; core's (MIPS-LOAD, MIPS-STORE), as RV64's. Addresses are 32 bits (the
;;;; R5900 runs in 32-bit address mode). Mapping segments (kuseg, kseg0,
;;;; kseg1) and devices to memory is the machine's (src/sys).

(in-package :isa.mips)

(defstruct (mips (:conc-name mips-))
  (gpr (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (gprhi (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (hi 0 :type (unsigned-byte 64))
  (lo 0 :type (unsigned-byte 64))
  (hi1 0 :type (unsigned-byte 64))
  (lo1 0 :type (unsigned-byte 64))
  (sa 0 :type (unsigned-byte 32))
  (pc 0 :type (unsigned-byte 32))
  (npc 4 :type (unsigned-byte 32))
  (nnpc 8 :type (unsigned-byte 32))
  (bd 0 :type (unsigned-byte 8))
  (jmp 0 :type (unsigned-byte 8))
  (ldr 0 :type (unsigned-byte 8))
  (ldv 0 :type (unsigned-byte 64))
  (cop0 (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (fpr (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (fcr31 0 :type (unsigned-byte 32))
  (facc 0 :type (unsigned-byte 32))
  (cop2d (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (cop2c (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (vf (make-array 128 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (128)))
  (exc 0 :type (unsigned-byte 8))
  (lfr 0 :type (unsigned-byte 8))
  (lfv 0 :type (unsigned-byte 64))
  (bt 0 :type (unsigned-byte 8))
  ;; the R5900's (cop0.lisp, vu0.lisp)
  (cpcond0 0 :type (unsigned-byte 8))
  (cop0x (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (tlb (make-array 192 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (192)))
  (vacc (make-array 4 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4))))

;;; pending exceptions (mips-exc): the ExcCode of Cause [MIPSIV] 5.2, plus 1
;;; for "illegal" (reserved instruction: no instruction of the model has
;;; this encoding), so that 0 stays "none"
(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)           ; RI, ExcCode 10
(defconstant +exc-syscall+ 2)           ; Sys, 8
(defconstant +exc-break+ 3)             ; Bp, 9
(defconstant +exc-overflow+ 4)          ; Ov, 12
(defconstant +exc-adel+ 5)              ; AdEL, 4: a misaligned load or fetch
(defconstant +exc-ades+ 6)              ; AdES, 5: a misaligned store
(defconstant +exc-trap+ 7)              ; Tr, 13 (MIPS II on)
(defconstant +exc-cpu+ 8)               ; CpU, 11: a coprocessor unusable
(defconstant +exc-interrupt+ 9)         ; Int, 0: taken by a model's interrupt check
(defconstant +exc-ibe+ 10)              ; IBE, 6: a bus error on a fetch (raised by a machine's bus, bus.lisp)
(defconstant +exc-dbe+ 11)              ; DBE, 7: a bus error on a load or store (the same)

;;; ---- registers -------------------------------------------------------------------
;;;
;;; The files every model has, for core's reg and set-reg (docs/norm.md,
;;; topic 1): (reg gpr n) reads GPR n (its 64-bit slot), (set-reg gpr n v)
;;; writes it unless n is 0; isel reads (reg gpr n) as the operand (:reg n).
;;; The GPRs, HI and LO are XLEN bits wide in 64-bit slots; the R5900's
;;; upper GPR halves, HI1, LO1 and SA, its FPU (fpr, fcr31 with its
;;; condition C, facc) and VU0 (vf: lanes x y z w of vf r at 4r+0 .. 4r+3;
;;; vacc) are its own; cop2d and cop2c are coprocessor 2's (the GTE's or
;;; VU0's, as mfc2/cfc2 number them).

(defregs mips
  (gpr :count 32 :width (model-value :xlen) :storage 64 :zero 0 :role :gpr)
  (gprhi :count 32 :width 64)
  (hi :width (model-value :xlen) :storage 64)
  (lo :width (model-value :xlen) :storage 64)
  (hi1 :width 64) (lo1 :width 64) (sa :width 32)
  (cop0 :count 32 :width 32)
  (fpr :count 32 :width 32)
  (fcr31 :width 32 :fields ((c 23)))
  (facc :width 32)
  (cop2d :count 32 :width 32)
  (cop2c :count 32 :width 32)
  (vf :count 128 :width 32)
  (vacc :count 4 :width 32))

;; The helpers below depend on the model: each reads it, through its
;; &environment, where it expands (a DEFINSN body, WITH-MIPS-MODEL)

;; the XLEN-bit register value: (wrap 32 ...) of a 32-bit model's, a 64-bit model's whole
(defmacro xgpr (n &environment env) `(wrap ,(env-xlen env) (reg gpr ,n)))

;; the register's value read as a signed XLEN-bit integer (slt, branches on sign)
(defmacro sgpr (n &environment env) `(sext ,(env-xlen env) (reg gpr ,n)))

;; V cut to XLEN bits
(defmacro xwrap (v &environment env) `(wrap ,(env-xlen env) ,v))

;; write V's low 32 bits as a 32-bit result: as it is in a 32-bit model,
;; sign-extended to 64 bits in a 64-bit model [MIPSIV] 1.4
(defmacro set-gpr32 (n v) `(set-reg-ext gpr ,n 32 ,v :sign))

;; write an XLEN-bit result (logical operations, which keep the width)
(defmacro set-gprx (n v &environment env) `(set-reg gpr ,n (wrap ,(env-xlen env) ,v)))

;; a value as an XLEN-bit register value: an address (pc + 8, link) or a
;; 32-bit word, sign-extended in a 64-bit model
(defmacro reg32 (v &environment env)
  (if (= (env-xlen env) 32) `(wrap 32 ,v) `(wrap 64 (sext 32 ,v))))


;;; ---- memory ------------------------------------------------------------------------
;;;
;;; docs/norm.md, topic 8: little-endian, 32-bit addresses; instructions use
;;; core's mem and set-mem. A machine with a memory map declares the memory
;;; again with its bus (bus.lisp).

(defmem mips :order :le :addr-width 32)

;; an N-bit access at address A for code outside an instruction (loaders, tests)
(defmacro mips-load (n a) `(with-isa (mips) (mem ,n ,a)))
(defmacro mips-store (n a v) `(with-isa (mips) (set-mem ,n ,a ,v)))

;; the effective address base + sign-extended offset, 32 bits [MIPSIV] 3.1
(defmacro vaddr (base offset) `(ea (+ (reg gpr ,base) (sext 16 ,offset))))

;;; ---- control flow ------------------------------------------------------------------
;;;
;;; docs/norm.md, topic 4: one branch delay slot (a taken branch writes nnpc
;;; and taken, core's branch-to; a branch-likely not taken skips its slot,
;;; nullify), the delay slot's address as a relative branch's base (pc-rel),
;;; the return address past the slot (link-address), and in a model with
;;; :load-delay the load in flight (set-reg-load, exec.lisp)

(defcontrol mips :pc (mips-pc cpu) :npc (mips-npc cpu) :nnpc (mips-nnpc cpu) :taken (mips-jmp cpu)
  :delay 1 :load-delay (:reg (mips-ldr cpu) :value (mips-ldv cpu) :when (model-has :load-delay))
  :addr-width 32 :insn-bytes 4 :rel-base :next)

;; a PC-relative branch's target: the delay slot's address plus offset * 4
(defmacro branch-target (offset) `(pc-rel (ash (sext 16 ,offset) 2)))

;;; ---- exceptions ----------------------------------------------------------------
;;;
;;; docs/norm.md, topic 3: a body raises by kind (core's raise); the code is
;;; left in mips-exc for the run loop, an address error's address in
;;; BadVAddr (coprocessor 0 register 8) and a coprocessor-unusable's unit in
;;; Cause.CE (register 13, bits 29..28)

(defexceptions mips :place (mips-exc cpu)
  :record ((:address (aref (mips-cop0 cpu) 8) 32)
           (:unit (aref (mips-cop0 cpu) 13) 2 28))
  :kinds ((:illegal +exc-illegal+) (:syscall +exc-syscall+) (:breakpoint +exc-break+)
          (:overflow +exc-overflow+) (:trap +exc-trap+) (:cop-unusable +exc-cpu+)
          (:address-error (:fetch +exc-adel+) (:load +exc-adel+) (:store +exc-ades+))
          (:bus-error (:fetch +exc-ibe+) (:load +exc-dbe+) (:store +exc-dbe+))))
