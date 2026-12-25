;;;; sys.lisp - IA-32's system level: real-address and protected mode, segments, control registers, interrupts, MSRs, CPUID.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; In a build with the i386-sys switch (a machine that runs its own
;;;; firmware, src/sys/q35), the IA-32 guest is the processor as the
;;;; system software sees it, from [SDM3] (Vol. 3, 325384-093US) and the
;;;; instruction pages of [SDM] Vol. 2:
;;;;
;;;; - Reset (Vol. 3A, 12.1.1, Table 12-1): real-address mode, CS F000h with
;;;;   the base FFFF0000h, EIP FFF0h, every other segment 0 with the limit
;;;;   FFFFh, CR0 60000010h, EFLAGS 2, EDX the processor's signature
;;;;   (I386-RESET).
;;;; - Real-address mode (Vol. 3B, 23.1): a segment's base is its selector
;;;;   times 16; a load changes the base and the selector only, so the
;;;;   limit and attributes a protected-mode load left stay (the firmware's
;;;;   "big real" segments).
;;;; - Protected mode (Vol. 3A, 3.4): a load of a segment register reads its
;;;;   descriptor from the GDT or the LDT (3.4.5) and checks it as MOV's,
;;;;   POP's and LDS's pages say (I386-LOAD-SEG); the descriptor's accessed
;;;;   bit is set (3.4.5.1). The code segment's D bit gives the default
;;;;   operand and address size, the stack segment's B bit the stack
;;;;   pointer's size (Vol. 3A, 5.2.1 *(unverified: the section is in
;;;;   chapter 6, "Protection", of this edition; the rule is the one of
;;;;   Vol. 2A, 3.1.1.1)*). Segment limits and the
;;;;   type checks of an access are not checked: an access past a limit is
;;;;   made, not refused (a named gap).
;;;; - Far transfers (JMP, CALL, RET, IRET): to a code segment of the same
;;;;   privilege, RET and IRET also to an outer one (Vol. 3A, 6.3.6 *the
;;;;   rule for return to an outer level*); through 16- and 32-bit call
;;;;   gates (6.8.4-6.8.6: CALL to a more privileged level on the TSS's
;;;;   stack, the gate's parameters copied; RET imm16 releases them from
;;;;   both stacks); task gates and task switches through 16- and 32-bit
;;;;   TSSs (I386-TASK-SWITCH).
;;;; - Virtual-8086 mode (Vol. 3B, chapter 22, no VME or PVI): entered by
;;;;   IRETD at CPL 0 with VM in the EFLAGS image or by a task switch to a
;;;;   TSS whose EFLAGS has VM; CPL 3, segments as real-address mode's
;;;;   (limit FFFFh, 16 bits); PUSHF, POPF, INT n, INT3, INTO and IRET below
;;;;   IOPL 3 #GP(0); IN, OUT, INS and OUTS through the TSS's I/O
;;;;   permission bit map (also at CPL > IOPL in protected mode:
;;;;   I386-IO-OK); an interrupt or exception leaves it through a
;;;;   non-conforming DPL 0 handler on the TSS's ring 0 stack, GS, FS, DS
;;;;   and ES pushed and nulled (22.3.1.1).
;;;; - Interrupts and exceptions (Vol. 3A, chapter 7): in real-address mode
;;;;   through the vector table at IDTR's base (Vol. 3B, 23.1.4: FLAGS, CS,
;;;;   IP pushed, IF, TF and AC cleared); in protected mode through 16- and
;;;;   32-bit interrupt and trap gates of the IDT (7.10, 7.12.1), to the same
;;;;   privilege or, for a handler of a more privileged segment, on the stack
;;;;   the TSS gives (7.12.1, 10.2.1); the error code of the exceptions that
;;;;   have one (7.13, Table 7-1's column); an exception in the delivery of
;;;;   another is a double fault (#DF), one in the delivery of #DF a
;;;;   shutdown (7.15, Interrupt 8). INT n, INT3 and INTO check the gate's
;;;;   DPL (7.12.1.2).
;;;; - The control registers (Vol. 3A, 2.5): CR0, CR2, CR3, CR4 written as
;;;;   MOV to CR's page checks them; the descriptor-table registers GDTR,
;;;;   IDTR, LDTR, TR (2.4).
;;;; - The MSRs kept (I386-RDMSR, I386-WRMSR; Vol. 4 not read: the indices
;;;;   are those of Vol. 3's chapters named at each): any other index is #GP(0),
;;;;   as WRMSR's and RDMSR's pages say of an unimplemented MSR.
;;;; - CPUID (I386-CPUID): the leaves 0 and 1, the features this
;;;;   description has and the build's model.
;;;;
;;;; A fault the system level raises is recorded as a form's is (state.lisp's
;;;; I386-FAULT, the vector + 1), with its error code (I386-ERRCODE); a form's
;;;; body ends at it with SYS-STOP. Linear addresses (a segment's base plus
;;;; an offset) are read and written through the machine's memory map
;;;; (bus.lisp, which the i386-sys switch needs), which translates them by
;;;; paging (paging.lisp).

(in-package :isa.i386)

;; a model with IA-32e mode (:lm, model/qemu64.lisp): EFER's LME and LMA, CR8, the SYSCALL MSRs, 4-level
;; paging (paging.lisp) and the 64-bit mode of the x86 guest (long.lisp)
(defmacro lm-model-p () (if (member :lm (i386-model-features)) t nil))

;; IA32_EFER's bits (Vol. 3A, 2.2.1, Table 2-1 *(unverified: Vol. 3A is not pinned)*): SCE (0, SYSCALL
;; and SYSRET), LME (8), LMA (10, read only: the processor's), NXE (11, the XD bit of paging)
(defconstant +efer-sce+ #x1)
(defconstant +efer-lme+ #x100)
(defconstant +efer-lma+ #x400)
(defconstant +efer-nxe+ #x800)

(defmacro lma-p (cpu) `(logbitp 10 (i386-efer ,cpu)))


;; the segment registers' numbers (state.lisp's SEL ...)
(defconstant +es+ 0)
(defconstant +cs+ 1)
(defconstant +ss+ 2)
(defconstant +ds+ 3)
(defconstant +fs+ 4)
(defconstant +gs+ 5)

;; the vectors (Vol. 3A, Table 7-1)
(defconstant +v-de+ 0)
(defconstant +v-db+ 1)
(defconstant +v-bp+ 3)
(defconstant +v-of+ 4)
(defconstant +v-ud+ 6)
(defconstant +v-nm+ 7)
(defconstant +v-df+ 8)
(defconstant +v-ts+ 10)
(defconstant +v-np+ 11)
(defconstant +v-ss+ 12)
(defconstant +v-gp+ 13)
(defconstant +v-pf+ 14)

;; EFLAGS's system flags (Vol. 3A, 2.3)
(defconstant +fl-tf+ #x100)
(defconstant +fl-if+ #x200)
(defconstant +fl-iopl+ #x3000)
(defconstant +fl-nt+ #x4000)
(defconstant +fl-rf+ #x10000)
(defconstant +fl-vm+ #x20000)
(defconstant +fl-ac+ #x40000)
(defconstant +fl-id+ #x200000)

;; what the system level refuses, by name (*I386-SYS-REFUSED*: the reason's number; guest.lisp stops the
;; step with +I386-REFUSED+ and the machine says it with I386-SAY-REFUSAL)
(defconstant +rf-gate+ 1)          ; a far JMP or CALL through an IA-32e mode call gate (16 bytes)
(defconstant +rf-cr+ 4)            ; a control register this description has not (CR1, CR5-CR7, CR8)
(defconstant +rf-shutdown+ 5)      ; an exception in the delivery of a double fault: the processor shuts down

(declaim (type u8 *i386-sys-refused*))
(defparameter *i386-sys-refused* 0)

(defmacro sys-stop ()
  "in a form's body: end the instruction when the system level raised a fault or refused (nothing written back)"
  '(unless (and (= (i386-fault cpu) 0) (= *i386-sys-refused* 0)) (return-from isa.x86::x86-sem nil)))

(defun i386-raise (cpu vector code)
  "record the fault VECTOR with the error CODE (the first one an instruction raises stays)"
  (declare (type i386 cpu) (type u8 vector) (type u32 code))
  (when (= (i386-fault cpu) 0)
    (setf (i386-fault cpu) (+ vector 1) (i386-errcode cpu) code))
  nil)

(defun i386-refuse (reason)
  (declare (type u8 reason))
  (when (= *i386-sys-refused* 0) (setq *i386-sys-refused* reason))
  nil)

;; IA-32e mode's hooks, which long.lisp defines again (a build with the x86-sys switch): 1 while the x86
;; guest's state holds the general registers, RIP and the status flags (64-bit mode, and the delivery of
;; an interrupt in IA-32e mode); an interrupt's delivery through the 64-bit IDT; SMM's entry and RSM in
;; IA-32e mode (what the IA-32 state save map has no room for kept aside); the next instruction's address
(declaim (type u8 *i386-lm-current*) (notinline i386-lm-deliver i386-lm-smi i386-lm-rsm i386-lm-ip))
(defparameter *i386-lm-current* 0)
(defun i386-lm-deliver (cpu v ret soft errp code)
  (declare (type i386 cpu) (type u8 v soft errp) (type u64 ret) (type u32 code) (ignorable cpu v ret soft errp code))
  (i386-refuse +rf-cr+)
  nil)
(defun i386-lm-ip (cpu)
  "the address of the next instruction: EIP, or RIP while the 64-bit registers are current"
  (declare (type i386 cpu))
  (i386-eip cpu))
(defun i386-lm-smi (cpu) (declare (type i386 cpu) (ignorable cpu)) nil)
(defun i386-lm-rsm (cpu) (declare (type i386 cpu) (ignorable cpu)) nil)

;;; ---- linear memory ------------------------------------------------------------------------


;; the system level's own accesses (descriptor tables, the TSS, the stack of a far transfer or an
;; interrupt) at a linear address of 64 bits (IA-32e mode's, long.lisp; the legacy modes' are below
;; 2^32): here the flat memory's; a machine with paging defines them again (notinline)
(declaim (notinline i386-lread i386-lwrite))

(defun i386-lread (cpu w a)
  "W bits (8, 16, 32) at linear address A"
  (declare (type i386 cpu) (type u8 w) (type u64 a) (ignorable cpu))
  (with-isa (i386)
    (case w (8 (mem 8 (wrap 32 a))) (16 (mem 16 (wrap 32 a))) (otherwise (mem 32 (wrap 32 a))))))

(defun i386-lwrite (cpu w a v)
  (declare (type i386 cpu) (type u8 w) (type u64 a) (type u32 v) (ignorable cpu))
  (with-isa (i386)
    (case w (8 (set-mem 8 (wrap 32 a) (wrap 8 v))) (16 (set-mem 16 (wrap 32 a) (wrap 16 v)))
          (otherwise (set-mem 32 (wrap 32 a) v))))
  nil)

;;; ---- the processor's mode ------------------------------------------------------------------

(defmacro pe-p (cpu) `(logbitp 0 (i386-cr0 ,cpu)))
(defmacro vm-p (cpu) `(logbitp 17 (i386-eflags ,cpu)))

(defun i386-cpl (cpu)
  "the current privilege level: 0 in real-address mode, 3 in virtual-8086 mode (Vol. 3B, 22.2.1), in
   protected mode the one the last load of CS set (state.lisp, PL): CS's selector is not yet a protected
   mode's between MOV CR0 and the far jump"
  (declare (type i386 cpu))
  (cond ((not (pe-p cpu)) 0)
        ((vm-p cpu) 3)
        (t (i386-pl cpu))))

(defun i386-vm86-seg (cpu n sel)
  "segment register N in virtual-8086 mode: the base SEL times 16, the limit FFFFh, a 16-bit segment of
   DPL 3 (Vol. 3B, 22.1.1: the processor forms addresses as in real-address mode)"
  (declare (type i386 cpu) (type u8 n) (type u32 sel))
  (i386-seg-set cpu n (logand sel #xFFFF) (ash (logand sel #xFFFF) 4) #xFFFF (if (= n +cs+) #xFB #xF3))
  nil)

(defun i386-vm86-iopl-p (cpu)
  "PUSHF, POPF, INT n and IRET may run: not in virtual-8086 mode, or IOPL 3; else #GP(0) (Vol. 3B, 22.2.7,
   with no VME)"
  (declare (type i386 cpu))
  (if (and (vm-p cpu) (< (ldb (byte 2 12) (i386-eflags cpu)) 3))
      (progn (i386-raise cpu +v-gp+ 0) nil)
      t))

(defun i386-io-map-ok (cpu w port)
  "the W bits at I/O port PORT clear in the TSS's I/O permission bit map: a 32-bit (or IA-32e mode's) TSS,
   the map's offset at 66h, every bit's byte within the TSS's limit (Vol. 1, 19.5.2)"
  (declare (type i386 cpu) (type u8 w) (type u32 port))
  (let ((ok (and (>= (ldb (byte 4 0) (i386-tra cpu)) 9) (>= (i386-trl cpu) #x67))))
    (when ok
      (setf (i386-sysacc cpu) 1)
      (let* ((base (i386-lread cpu 16 (wrap 64 (+ (i386-trb cpu) #x66))))
             (at (+ base (ash (logand port #xFFFF) -3))))
        (declare (type u32 base at))
        (if (> (+ at 1) (i386-trl cpu))
            (setq ok nil)
            (let ((bits (i386-lread cpu 16 (wrap 64 (+ (i386-trb cpu) at))))
                  (mask (ash (- (ash 1 (floor w 8)) 1) (logand port 7))))
              (declare (type u32 bits mask))
              (setq ok (= (logand bits mask) 0)))))
      (setf (i386-sysacc cpu) 0))
    ok))

(defun i386-io-ok (cpu w port)
  "an access of W bits at I/O port PORT may be made: real-address mode, CPL <= IOPL in protected mode,
   else (virtual-8086 mode too) its bits clear in the TSS's I/O permission bit map; else #GP(0) ([SDM] IN,
   OUT)"
  (declare (type i386 cpu) (type u8 w) (type u32 port))
  (if (or (not (pe-p cpu)) (and (not (vm-p cpu)) (<= (i386-cpl cpu) (ldb (byte 2 12) (i386-eflags cpu)))))
      t
      (let ((ok (i386-io-map-ok cpu w port)))
        (unless (= (i386-fault cpu) 0) (setq ok nil))
        (unless ok (i386-raise cpu +v-gp+ 0))
        ok)))

(defun i386-code32-p (cpu)
  "CS's D bit: 32-bit operands and addresses by default (Vol. 3A, 3.4.5)"
  (declare (type i386 cpu))
  (logbitp 14 (aref (i386-sattr cpu) +cs+)))

(defun i386-stack32-p (cpu)
  "SS's B bit: the stack pointer is ESP, else SP"
  (declare (type i386 cpu))
  (logbitp 14 (aref (i386-sattr cpu) +ss+)))

;;; ---- reset ---------------------------------------------------------------------------------

;; the processor's signature after reset, in EDX (Vol. 3A, 12.1.3) and CPUID.01H:EAX: the model's :signature
;; (define-i386-model), else family 6, model 7, stepping 3 *(unverified: a Pentium III's, the i686 model with
;; SSE; no source of xspe gives it)*
(defconstant +i386-signature+ (or (model-prop (i386-model) :signature) #x673))

(defun i386-reset (cpu)
  "the state after a power-up or RESET (Vol. 3A, Table 12-1): real-address mode at FFFF_FFF0h"
  (declare (type i386 cpu))
  (dotimes (i 8) (setf (aref (i386-gprs cpu) i) 0))
  (p6msr-reset)
  (setf (aref (i386-gprs cpu) 2) (if (lm-model-p) #x60FB1 +i386-signature+))
  (dotimes (n 6)
    (setf (aref (i386-sel cpu) n) 0 (aref (i386-sbase cpu) n) 0 (aref (i386-slimit cpu) n) #xFFFF
          ;; present, read/write, accessed (CS: execute/read, accessed), 16-bit
          (aref (i386-sattr cpu) n) #x93))
  (setf (aref (i386-sel cpu) +cs+) #xF000 (aref (i386-sbase cpu) +cs+) #xFFFF0000
        (aref (i386-sattr cpu) +cs+) #x9B (i386-pl cpu) 0)
  (setf (i386-eip cpu) #xFFF0 (i386-neip cpu) #xFFF0 (i386-eflags cpu) 2
        (i386-cr0 cpu) #x60000010 (i386-cr2 cpu) 0 (i386-cr3 cpu) 0 (i386-cr4 cpu) 0
        (i386-gdtb cpu) 0 (i386-gdtl cpu) #xFFFF (i386-idtb cpu) 0 (i386-idtl cpu) #xFFFF
        (i386-ldts cpu) 0 (i386-ldtb cpu) 0 (i386-ldtl cpu) #xFFFF
        (i386-trs cpu) 0 (i386-trb cpu) 0 (i386-trl cpu) #xFFFF (i386-tra cpu) #x8B
        (i386-efer cpu) 0 (i386-star cpu) 0 (i386-lstar cpu) 0 (i386-cstar cpu) 0 (i386-fmask cpu) 0
        (i386-fsb64 cpu) 0 (i386-gsb64 cpu) 0 (i386-kgsbase cpu) 0 (i386-sysenter-cs cpu) 0 (i386-sysenter-esp cpu) 0 (i386-sysenter-eip cpu) 0
        (i386-pat cpu) #x0007040600070406 (i386-apicbase cpu) #xFEE00900 (i386-tscoff cpu) 0
        (i386-fsbase cpu) 0 (i386-gsbase cpu) 0
        (i386-fault cpu) 0 (i386-errcode cpu) 0 (i386-halted cpu) 0 (i386-shadow cpu) 0
        (i386-mxcsr cpu) #x1F80 (i386-fcw cpu) #x40 (i386-fsw cpu) 0 (i386-ftw cpu) #xFFFF)
  ;; DR6 FFFF0FF0h, DR7 400h
  (dotimes (i 8) (setf (aref (i386-dr cpu) i) 0))
  (setf (aref (i386-dr cpu) 6) #xFFFF0FF0 (aref (i386-dr cpu) 7) #x400)
  (setq *i386-sys-refused* 0 *i386-lm-current* 0)
  (i386-tlb-flush cpu)
  nil)

;;; ---- descriptors (Vol. 3A, 3.4.5) ---------------------------------------------------------

(defun desc-base (d)
  (declare (type u64 d))
  (logior (ldb (byte 24 16) d) (ash (ldb (byte 8 56) d) 24)))

(defun desc-limit (d)
  "the limit in bytes: the 20-bit field, in 4 KiB units when G is set"
  (declare (type u64 d))
  (let ((l (logior (ldb (byte 16 0) d) (ash (ldb (byte 4 48) d) 16))))
    (declare (type u32 l))
    (if (logbitp 55 d) (wrap 32 (logior (ash l 12) #xFFF)) l)))

(defun desc-attr (d)
  "the attribute bits as SATTR holds them: type, S, DPL, P (7:0), AVL, L, D/B, G (15:12)"
  (declare (type u64 d))
  (logior (ldb (byte 8 40) d) (ash (ldb (byte 4 52) d) 12)))

(defmacro attr-dpl (a) `(ldb (byte 2 5) ,a))
(defmacro attr-present-p (a) `(logbitp 7 ,a))
(defmacro attr-s-p (a) `(logbitp 4 ,a))                    ; a code or data segment, not a system one
(defmacro attr-code-p (a) `(logbitp 3 ,a))
(defmacro attr-type (a) `(ldb (byte 4 0) ,a))

(defun i386-desc-addr (cpu sel)
  "the linear address of SEL's descriptor, or 0 with #GP(SEL) raised when it is past its table's limit"
  (declare (type i386 cpu) (type u32 sel))
  (let* ((ldt (logbitp 2 sel)) (off (logand sel #xFFF8))
         (base (if ldt (i386-ldtb cpu) (i386-gdtb cpu))) (limit (if ldt (i386-ldtl cpu) (i386-gdtl cpu))))
    (declare (type u32 off limit) (type u64 base))
    (if (> (+ off 7) limit)
        (progn (i386-raise cpu +v-gp+ (logand sel #xFFFC)) 0)
        (wrap 64 (+ base off)))))

(defun i386-desc-read (cpu a)
  "the 8 bytes at A of a descriptor table: a supervisor-mode access whatever the CPL (SYSACC)"
  (declare (type i386 cpu) (type u64 a))
  (setf (i386-sysacc cpu) 1)
  (let ((d (logior (i386-lread cpu 32 a) (ash (i386-lread cpu 32 (wrap 64 (+ a 4))) 32))))
    (declare (type u64 d))
    (setf (i386-sysacc cpu) 0)
    d))

(defun i386-desc-touch (cpu a d)
  "the descriptor at A (read as D) marked accessed (Vol. 3A, 3.4.5.1), when it is not"
  (declare (type i386 cpu) (type u64 a d))
  (unless (logbitp 40 d)
    (setf (i386-sysacc cpu) 1)
    (i386-lwrite cpu 8 (wrap 64 (+ a 5)) (logior (ldb (byte 8 40) d) 1))
    (setf (i386-sysacc cpu) 0))
  nil)

(defun i386-seg-set (cpu n sel base limit attr)
  (declare (type i386 cpu) (type u8 n) (type u32 sel base limit attr))
  (setf (aref (i386-sel cpu) n) (wrap 16 sel) (aref (i386-sbase cpu) n) base (aref (i386-slimit cpu) n) limit
        (aref (i386-sattr cpu) n) (wrap 16 attr))
  ;; the flat view of FS's and GS's bases (state.lisp)
  (when (= n +fs+) (setf (i386-fsbase cpu) base (i386-fsb64 cpu) base))
  (when (= n +gs+) (setf (i386-gsbase cpu) base (i386-gsb64 cpu) base))
  ;; a load of CS in protected mode sets the CPL (state.lisp, PL)
  (when (and (= n +cs+) (pe-p cpu) (not (vm-p cpu))) (setf (i386-pl cpu) (logand sel 3)))
  nil)

(defun i386-load-seg (cpu n sel)
  "segment register N (not CS) loaded with selector SEL -> 1, or 0 with the fault raised (MOV's, POP's
   and LDS's pages, [SDM] Vol. 2: the checks of a data or stack segment's load in protected mode)"
  (declare (type i386 cpu) (type u8 n) (type u32 sel))
  (setq sel (logand sel #xFFFF))
  (cond ((or (not (pe-p cpu)) (vm-p cpu))
         ;; real-address mode: the base is the selector times 16, the limit and attributes stay
         (i386-seg-set cpu n sel (ash sel 4) (aref (i386-slimit cpu) n) (aref (i386-sattr cpu) n))
         1)
        ((= (logand sel #xFFFC) 0)
         ;; a null selector: #GP(0) for SS; any other is loaded, unusable (P clear)
         (if (= n +ss+)
             (progn (i386-raise cpu +v-gp+ 0) 0)
             (progn (i386-seg-set cpu n sel 0 0 0) 1)))
        (t
         (let ((a (i386-desc-addr cpu sel)))
           (declare (type u64 a))
           (if (/= (i386-fault cpu) 0)
               0
               (let* ((d (i386-desc-read cpu a)) (attr (desc-attr d)) (dpl (attr-dpl attr))
                      (rpl (logand sel 3)) (cpl (i386-cpl cpu)) (type (attr-type attr)))
                 (declare (type u64 d) (type u32 attr dpl rpl cpl type))
                 (cond ((= n +ss+)
                        ;; a writable data segment with RPL = DPL = CPL
                        (cond ((or (not (attr-s-p attr)) (attr-code-p attr) (not (logbitp 1 type))
                                   (/= rpl cpl) (/= dpl cpl))
                               (i386-raise cpu +v-gp+ (logand sel #xFFFC)) 0)
                              ((not (attr-present-p attr)) (i386-raise cpu +v-ss+ (logand sel #xFFFC)) 0)
                              (t (i386-desc-touch cpu a d)
                                 (i386-seg-set cpu n sel (desc-base d) (desc-limit d) (desc-attr d))
                                 1)))
                       ;; a data segment, or a readable code segment; a data or non-conforming code
                       ;; segment's DPL at least the RPL and the CPL
                       ((or (not (attr-s-p attr)) (and (attr-code-p attr) (not (logbitp 1 type)))
                            (and (or (not (attr-code-p attr)) (not (logbitp 2 type)))
                                 (or (> rpl dpl) (> cpl dpl))))
                        (i386-raise cpu +v-gp+ (logand sel #xFFFC)) 0)
                       ((not (attr-present-p attr)) (i386-raise cpu +v-np+ (logand sel #xFFFC)) 0)
                       (t (i386-desc-touch cpu a d)
                          (i386-seg-set cpu n sel (desc-base d) (desc-limit d) (desc-attr d))
                          1))))))))

;; the segment registers as MOV r/m16, Sreg and MOV Sreg, r/m16 see them (state.lisp's definitions,
;; here the selectors themselves)
(defun x86-sreg (cpu n)
  (declare (type i386 cpu) (type u8 n))
  (aref (i386-sel cpu) (if (> n 5) 0 n)))
(defun x86-set-sreg (cpu n v)
  (declare (type i386 cpu) (type u8 n) (type u32 v))
  (i386-load-seg cpu n v)
  nil)

;;; ---- the stack (PUSH's and POP's pages: StackAddrSize from SS.B) --------------------------

(defmacro gpr (cpu n) `(aref (i386-gprs ,cpu) ,n))

(defun i386-sp (cpu)
  (declare (type i386 cpu))
  (if (i386-stack32-p cpu) (gpr cpu 4) (logand (gpr cpu 4) #xFFFF)))

(defun i386-set-sp (cpu v)
  "the stack pointer written: ESP, or SP alone with a 16-bit stack (ESP's upper half kept)"
  (declare (type i386 cpu) (type u32 v))
  (setf (gpr cpu 4) (if (i386-stack32-p cpu) v (logior (logand (gpr cpu 4) #xFFFF0000) (logand v #xFFFF))))
  nil)

(defun i386-push (cpu bytes v)
  "BYTES (2 or 4) of V pushed on the stack SS:(E)SP"
  (declare (type i386 cpu) (type u8 bytes) (type u32 v))
  (let ((sp (wrap 32 (- (i386-sp cpu) bytes))))
    (declare (type u32 sp))
    (unless (i386-stack32-p cpu) (setq sp (logand sp #xFFFF)))
    (i386-lwrite cpu (* 8 bytes) (wrap 32 (+ (aref (i386-sbase cpu) +ss+) sp)) v)
    (when (= (i386-fault cpu) 0) (i386-set-sp cpu sp)))
  nil)

(defun i386-pop (cpu bytes)
  "BYTES (2 or 4) popped from the stack"
  (declare (type i386 cpu) (type u8 bytes))
  (let* ((sp (i386-sp cpu)) (v (i386-lread cpu (* 8 bytes) (wrap 32 (+ (aref (i386-sbase cpu) +ss+) sp)))))
    (declare (type u32 sp v))
    (when (= (i386-fault cpu) 0) (i386-set-sp cpu (wrap 32 (+ sp bytes))))
    v))

(defun i386-peek (cpu bytes k)
  "BYTES at the stack pointer + K, not popped"
  (declare (type i386 cpu) (type u8 bytes) (type u32 k))
  (let ((sp (wrap 32 (+ (i386-sp cpu) k))))
    (declare (type u32 sp))
    (unless (i386-stack32-p cpu) (setq sp (logand sp #xFFFF)))
    (i386-lread cpu (* 8 bytes) (wrap 32 (+ (aref (i386-sbase cpu) +ss+) sp)))))

(defmacro osize-bytes (cpu) `(if (= (i386-osize ,cpu) 16) 2 4))

;;; ---- EFLAGS (POPF's and IRET's pages) ---------------------------------------------------

(defun i386-set-flags (cpu v bytes cpl)
  "EFLAGS written from a POPF or IRET of BYTES (2 or 4) at the privilege level CPL: the status flags, DF,
   TF, NT and, with 4, AC and ID; IOPL at CPL 0; IF at CPL <= IOPL; VM, RF, VIF and VIP kept ([SDM] POPF,
   protected mode; real-address mode is CPL 0)"
  (declare (type i386 cpu) (type u32 v cpl) (type u8 bytes))
  (let* ((old (i386-eflags cpu)) (iopl (ldb (byte 2 12) old))
         (m (logior #x4CD5 +fl-tf+ (if (= bytes 4) (logior +fl-ac+ +fl-id+) 0)
                    (if (= cpl 0) +fl-iopl+ 0) (if (<= cpl iopl) +fl-if+ 0))))
    (declare (type u32 old iopl m))
    (when (= bytes 2) (setq m (logand m #xFFFF)))
    (setf (i386-eflags cpu) (logior 2 (logand old (wrap 32 (lognot m))) (logand v m (wrap 32 (lognot #x8028))))))
  nil)

;;; ---- far transfers -----------------------------------------------------------------------

(defun i386-set-cs-real (cpu sel)
  (declare (type i386 cpu) (type u32 sel))
  (setf (aref (i386-sel cpu) +cs+) (logand sel #xFFFF) (aref (i386-sbase cpu) +cs+) (ash (logand sel #xFFFF) 4))
  nil)

(defun i386-go (cpu off)
  "EIP becomes OFF in the code segment now loaded (masked to 16 bits with a 16-bit operand size, as the
   branches' pages say): the step keeps it (FARX)"
  (declare (type i386 cpu) (type u32 off))
  (setf (i386-neip cpu) (if (= (i386-osize cpu) 16) (logand off #xFFFF) off) (i386-farx cpu) 1)
  nil)

(defun i386-tss-stack (cpu dpl)
  "the stack of privilege level DPL in the current TSS -> SS << 32 | ESP (Vol. 3A, 9.2.1: a 32-bit TSS holds
   ESPn at 4 + 8n and SSn at 8 + 8n; a 16-bit one, type 1 or 3, SPn at 2 + 4n and SSn at 4 + 4n)"
  (declare (type i386 cpu) (type u32 dpl))
  (let ((t32 (>= (ldb (byte 4 0) (i386-tra cpu)) 9)))
    (setf (i386-sysacc cpu) 1)
    (let ((sp (if t32
                  (i386-lread cpu 32 (wrap 32 (+ (i386-trb cpu) 4 (* 8 dpl))))
                  (i386-lread cpu 16 (wrap 32 (+ (i386-trb cpu) 2 (* 4 dpl))))))
          (ss (i386-lread cpu 16 (wrap 32 (+ (i386-trb cpu) (if t32 (+ 8 (* 8 dpl)) (+ 4 (* 4 dpl))))))))
      (declare (type u32 sp ss))
      (setf (i386-sysacc cpu) 0)
      (logior sp (ash (logand ss #xFFFF) 32)))))

(defun i386-call-gate (cpu gsel g kind ret)
  "a far JMP or CALL (KIND +TASK-JMP+ or +TASK-CALL+) through the call gate G, selector GSEL ([SDM] CALL,
   CALL-GATE; JMP, CALL-GATE; Vol. 3A, 6.8.4-6.8.5): the gate's DPL at least CPL and RPL; its code segment
   one of DPL <= CPL (JMP: DPL = CPL unless conforming). A CALL to a more privileged non-conforming segment
   takes the stack of that level from the TSS, pushes the old SS and ESP, copies the gate's parameter
   count of words or doublewords from the old stack; then CS and the return address. A 16-bit gate (type 4)
   pushes words and its offset is 16 bits"
  (declare (type i386 cpu) (type u32 gsel kind ret) (type u64 g))
  (let* ((gdpl (ldb (byte 2 45) g)) (cpl (i386-cpl cpu)) (b (if (logbitp 43 g) 4 2))
         (sel (ldb (byte 16 16) g)) (count (ldb (byte 5 32) g))
         (off (if (= b 4) (logior (ldb (byte 16 0) g) (ash (ldb (byte 16 48) g) 16)) (ldb (byte 16 0) g))))
    (declare (type u32 gdpl cpl sel count off) (type u8 b))
    (cond ((or (< gdpl cpl) (< gdpl (logand gsel 3))) (i386-raise cpu +v-gp+ (logand gsel #xFFFC)))
          ((not (logbitp 47 g)) (i386-raise cpu +v-np+ (logand gsel #xFFFC)))
          ((= (logand sel #xFFFC) 0) (i386-raise cpu +v-gp+ 0))
          (t
           (let ((a (i386-desc-addr cpu sel)))
             (declare (type u64 a))
             (when (/= (i386-fault cpu) 0) (return-from i386-call-gate nil))
             (let* ((d (i386-desc-read cpu a)) (attr (desc-attr d)) (dpl (attr-dpl attr))
                    (conf (logbitp 2 (attr-type attr))))
               (declare (type u64 d) (type u32 attr dpl))
               (cond ((or (not (attr-s-p attr)) (not (attr-code-p attr)) (> dpl cpl)
                          (and (= kind +task-jmp+) (not conf) (/= dpl cpl)))
                      (i386-raise cpu +v-gp+ (logand sel #xFFFC)))
                     ((not (attr-present-p attr)) (i386-raise cpu +v-np+ (logand sel #xFFFC)))
                     ((= kind +task-jmp+)
                      (i386-load-cs cpu sel a cpl)
                      (setf (i386-neip cpu) off (i386-farx cpu) 1))
                     ((and (< dpl cpl) (not conf))
                      ;; a more privileged level: its stack from the TSS, then the old one's SS, ESP and
                      ;; parameters
                      (let* ((st (i386-tss-stack cpu dpl)) (nsp (ldb (byte 32 0) st)) (nss (ldb (byte 16 32) st))
                             (oss (aref (i386-sel cpu) +ss+)) (osp (gpr cpu 4)) (ocs (aref (i386-sel cpu) +cs+))
                             (osbase (aref (i386-sbase cpu) +ss+)) (os32 (i386-stack32-p cpu))
                             (ocbase (aref (i386-sbase cpu) +cs+)) (oclimit (aref (i386-slimit cpu) +cs+))
                             (ocattr (aref (i386-sattr cpu) +cs+)) (ossl (aref (i386-slimit cpu) +ss+))
                             (ossa (aref (i386-sattr cpu) +ss+)))
                        (declare (type u64 st) (type u32 nsp nss oss osp ocs osbase ocbase oclimit ocattr ossl ossa))
                        (when (/= (i386-fault cpu) 0) (return-from i386-call-gate nil))
                        (i386-load-cs cpu sel a dpl)
                        ;; an SS the TSS gives that does not load is #TS(SS)
                        (unless (= (i386-load-seg cpu +ss+ nss) 1)
                          (i386-seg-set cpu +cs+ ocs ocbase oclimit ocattr)
                          (setf (i386-errcode cpu) (logand nss #xFFFC) (i386-fault cpu) (+ +v-ts+ 1))
                          (return-from i386-call-gate nil))
                        (setf (gpr cpu 4) nsp)
                        (i386-push cpu b oss)
                        (i386-push cpu b (if (= b 2) (logand osp #xFFFF) osp))
                        ;; the parameters, the last pushed first: old stack + (count - 1 - k) * b
                        (dotimes (k count)
                          (let* ((at (wrap 32 (+ (if os32 osp (logand osp #xFFFF)) (* b (- count 1 k)))))
                                 (v (i386-lread cpu (* 8 b) (wrap 32 (+ osbase (if os32 at (logand at #xFFFF)))))))
                            (declare (type u32 at v))
                            (i386-push cpu b v)))
                        (i386-push cpu b ocs)
                        (i386-push cpu b ret)
                        (if (= (i386-fault cpu) 0)
                            (setf (i386-neip cpu) off (i386-farx cpu) 1)
                            ;; a fault on the new stack: the old CS, SS and ESP again
                            (progn (i386-seg-set cpu +cs+ ocs ocbase oclimit ocattr)
                                   (i386-seg-set cpu +ss+ oss osbase ossl ossa)
                                   (setf (gpr cpu 4) osp)))))
                     (t
                      (i386-push cpu b (aref (i386-sel cpu) +cs+))
                      (i386-push cpu b ret)
                      (when (= (i386-fault cpu) 0)
                        (i386-load-cs cpu sel a cpl)
                        (setf (i386-neip cpu) off (i386-farx cpu) 1)))))))))
  nil)

(defun i386-code-desc (cpu sel kind ret)
  "the descriptor of code segment SEL for a far JMP or CALL (KIND: +TASK-JMP+ or +TASK-CALL+) at the same
   privilege -> its address, or 0 with the fault raised, a refusal (a call gate), or a task switched to (a
   TSS or a task gate: the old task goes on at RET)"
  (declare (type i386 cpu) (type u32 sel kind ret))
  (if (= (logand sel #xFFFC) 0)
      (progn (i386-raise cpu +v-gp+ 0) 0)
      (let ((a (i386-desc-addr cpu sel)))
        (declare (type u64 a))
        (if (/= (i386-fault cpu) 0)
            0
            (let* ((d (i386-desc-read cpu a)) (attr (desc-attr d)) (cpl (i386-cpl cpu)) (dpl (attr-dpl attr)))
              (declare (type u64 d) (type u32 attr cpl dpl))
              (cond ((not (attr-s-p attr))
                     (case (attr-type attr)
                       ((4 12) (i386-call-gate cpu sel d kind ret))
                       ;; a TSS or a task gate: DPL >= CPL and >= RPL ([SDM] JMP, CALL: TASK-GATE, TASK-STATE-SEGMENT)
                       ((1 3 9 11 5)
                        (cond ((or (< dpl cpl) (< dpl (logand sel 3))) (i386-raise cpu +v-gp+ (logand sel #xFFFC)))
                              ((not (attr-present-p attr)) (i386-raise cpu +v-np+ (logand sel #xFFFC)))
                              (t (i386-task-switch cpu (if (= (attr-type attr) 5) (ldb (byte 16 16) d) sel) kind ret))))
                       (t (i386-raise cpu +v-gp+ (logand sel #xFFFC))))
                     0)
                    ((not (attr-code-p attr)) (i386-raise cpu +v-gp+ (logand sel #xFFFC)) 0)
                    ;; conforming: DPL <= CPL; non-conforming: RPL <= CPL and DPL = CPL
                    ((if (logbitp 2 (attr-type attr))
                         (> dpl cpl)
                         (or (> (logand sel 3) cpl) (/= dpl cpl)))
                     (i386-raise cpu +v-gp+ (logand sel #xFFFC)) 0)
                    ((not (attr-present-p attr)) (i386-raise cpu +v-np+ (logand sel #xFFFC)) 0)
                    (t a)))))))

(defun i386-load-cs (cpu sel a rpl)
  "CS loaded from the descriptor at A, its selector SEL with the RPL RPL"
  (declare (type i386 cpu) (type u32 sel rpl) (type u64 a))
  (let ((d (i386-desc-read cpu a)))
    (declare (type u64 d))
    (i386-desc-touch cpu a d)
    (i386-seg-set cpu +cs+ (logior (logand sel #xFFFC) rpl) (desc-base d) (desc-limit d) (desc-attr d)))
  nil)

;;; ---- task switches ([SDM3] 9.3, "Task Switching"; 9.2, Figure 9-2's 32-bit TSS) -------------------------
;;; A JMP or CALL to a TSS or a task gate, an interrupt or exception through a task gate, or IRET with NT
;;; set. The current state goes to the current TSS (EIP, EFLAGS, the general registers, the segment
;;; selectors), the new TSS's state is loaded (CR3, EIP, EFLAGS, the registers, LDTR, the segments), TR
;;; names the new TSS and CR0.TS is set. CALL and the interrupt put the old TR in the new TSS's link field
;;; and set NT; JMP and IRET mark the old TSS available, JMP, CALL and the interrupt the new one busy.
;;; The 32-bit TSS (type 9 and 11) and the 16-bit one (type 1 and 3, Figure 9-11) are described. The checks
;;; of Table 9-1 that fault in the new task are those of the segment loads (I386-LOAD-SEG); the CS checks
;;; are its presence and its being code. The debug trap (T) and the I/O map are not read.

(defconstant +task-jmp+ 0)
(defconstant +task-call+ 1)
(defconstant +task-iret+ 2)
(defconstant +task-int+ 3)

(defun tss-get (cpu base off size)
  (declare (type i386 cpu) (type u64 base) (type u32 off) (type u8 size))
  (setf (i386-sysacc cpu) 1)
  (prog1 (i386-lread cpu size (wrap 64 (+ base off))) (setf (i386-sysacc cpu) 0)))

(defun tss-put (cpu base off size v)
  (declare (type i386 cpu) (type u64 base) (type u32 off v) (type u8 size))
  (setf (i386-sysacc cpu) 1)
  (i386-lwrite cpu size (wrap 64 (+ base off)) v)
  (setf (i386-sysacc cpu) 0)
  nil)

(defun tss-busy (cpu sel busy)
  "the GDT descriptor of TSS SEL marked busy (1) or available (0)"
  (declare (type i386 cpu) (type u32 sel busy))
  (let* ((a (wrap 64 (+ (i386-gdtb cpu) (logand sel #xFFF8)))) (b (tss-get cpu a 5 8)))
    (declare (type u64 a) (type u32 b))
    (tss-put cpu a 5 8 (if (= busy 1) (logior b 2) (logand b #xFD))))
  nil)

(defun i386-task-switch (cpu sel kind ret)
  "a switch to the task of TSS selector SEL (KIND: +TASK-JMP+, -CALL+, -IRET+ or -INT+), the old task to
   go on at RET -> 1, or 0 with a fault raised or a refusal"
  (declare (type i386 cpu) (type u32 sel kind ret))
  (when (or (logbitp 2 sel) (= (logand sel #xFFFC) 0))
    (i386-raise cpu +v-ts+ (logand sel #xFFFC))
    (return-from i386-task-switch 0))
  (let ((a (i386-desc-addr cpu sel)))
    (declare (type u64 a))
    (unless (= (i386-fault cpu) 0) (return-from i386-task-switch 0))
    (let* ((d (i386-desc-read cpu a)) (attr (desc-attr d)) (type (attr-type attr))
           (nb (desc-base d)) (nl (desc-limit d)) (ob (i386-trb cpu)) (old (i386-trs cpu)))
      (declare (type u64 d ob) (type u32 attr type nb nl old))
      (cond ((or (attr-s-p attr) (not (or (= type 1) (= type 3) (= type 9) (= type 11))))
             (i386-raise cpu +v-gp+ (logand sel #xFFFC))
             (return-from i386-task-switch 0))
            ;; IRET returns to a busy TSS; the others go to an available one
            ((/= (logand type 2) (if (= kind +task-iret+) 2 0))
             (i386-raise cpu (if (= kind +task-iret+) +v-ts+ +v-gp+) (logand sel #xFFFC))
             (return-from i386-task-switch 0))
            ((not (attr-present-p attr))
             (i386-raise cpu +v-np+ (logand sel #xFFFC))
             (return-from i386-task-switch 0))
            ((< nl (if (>= type 9) #x67 #x2B))
             (i386-raise cpu +v-ts+ (logand sel #xFFFC))
             (return-from i386-task-switch 0)))
      ;; the old task's state, in its TSS's format
      (let ((fl (i386-eflags cpu)))
        (declare (type u32 fl))
        (when (= kind +task-iret+) (setq fl (logand fl (wrap 32 (lognot #x4000)))))
        (if (>= (ldb (byte 4 0) (i386-tra cpu)) 9)
            (progn
              (tss-put cpu ob #x20 32 ret)
              (tss-put cpu ob #x24 32 fl)
              (dotimes (k 8) (tss-put cpu ob (+ #x28 (* 4 k)) 32 (gpr cpu k)))
              (dotimes (n 6) (tss-put cpu ob (+ #x48 (* 4 n)) 16 (aref (i386-sel cpu) n))))
            ;; a 16-bit TSS (Figure 9-11): IP, FLAGS, AX-DI, then ES, CS, SS, DS
            (progn
              (tss-put cpu ob #x0E 16 (logand ret #xFFFF))
              (tss-put cpu ob #x10 16 (logand fl #xFFFF))
              (dotimes (k 8) (tss-put cpu ob (+ #x12 (* 2 k)) 16 (logand (gpr cpu k) #xFFFF)))
              (dotimes (n 4) (tss-put cpu ob (+ #x22 (* 2 n)) 16 (aref (i386-sel cpu) n))))))
      (unless (= (i386-fault cpu) 0) (return-from i386-task-switch 0))
      (when (or (= kind +task-jmp+) (= kind +task-iret+)) (tss-busy cpu old 0))
      (when (or (= kind +task-call+) (= kind +task-int+)) (tss-put cpu nb 0 16 old))
      (unless (= kind +task-iret+) (tss-busy cpu sel 1))
      (setf (i386-trs cpu) (logand sel #xFFFF) (i386-trb cpu) nb (i386-trl cpu) nl
            (i386-tra cpu) (logior attr 2))
      ;; the new task's state; a 16-bit TSS has no CR3, FS or GS (they stay), and the upper halves of
      ;; EFLAGS and the registers stay *unverified: [SDM3] 9.6 says a 16-bit task's state is only these
      ;; fields*
      (let* ((t32 (>= type 9))
             (cr3 (if t32 (tss-get cpu nb #x1C 32) (i386-cr3 cpu)))
             (eip (if t32 (tss-get cpu nb #x20 32) (logand (tss-get cpu nb #x0E 16) #xFFFF)))
             (fl (if t32
                     (tss-get cpu nb #x24 32)
                     (logior (logand (i386-eflags cpu) #xFFFF0000) (logand (tss-get cpu nb #x10 16) #xFFFF))))
             (ldt (logand (tss-get cpu nb (if t32 #x60 #x2A) 16) #xFFFF))
             (cs (logand (tss-get cpu nb (if t32 #x4C #x24) 16) #xFFFF)))
        (declare (type u32 cr3 eip fl ldt cs))
        (dotimes (k 8)
          (setf (gpr cpu k) (if t32
                                (tss-get cpu nb (+ #x28 (* 4 k)) 32)
                                (logior (logand (gpr cpu k) #xFFFF0000)
                                        (logand (tss-get cpu nb (+ #x12 (* 2 k)) 16) #xFFFF)))))
        (when (or (= kind +task-call+) (= kind +task-int+)) (setq fl (logior fl #x4000)))
        (setf (i386-eflags cpu) (logior 2 (logand fl #x3F7FD7))
              (i386-cr0 cpu) (logior (i386-cr0 cpu) 8))
        (when (and t32 (logbitp 31 (i386-cr0 cpu))) (setf (i386-cr3 cpu) cr3) (i386-tlb-flush cpu))
        ;; LDTR, then CS (its RPL the new CPL), then SS and the data segments
        (if (= (logand ldt #xFFFC) 0)
            (setf (i386-ldts cpu) ldt (i386-ldtb cpu) 0 (i386-ldtl cpu) 0)
            (let ((la (i386-desc-addr cpu ldt)))
              (declare (type u64 la))
              (unless (= (i386-fault cpu) 0) (return-from i386-task-switch 0))
              (let* ((ld (i386-desc-read cpu la)) (lattr (desc-attr ld)))
                (declare (type u64 ld) (type u32 lattr))
                (when (or (logbitp 2 ldt) (attr-s-p lattr) (/= (attr-type lattr) 2) (not (attr-present-p lattr)))
                  (i386-raise cpu +v-ts+ (logand ldt #xFFFC))
                  (return-from i386-task-switch 0))
                (setf (i386-ldts cpu) ldt (i386-ldtb cpu) (desc-base ld) (i386-ldtl cpu) (desc-limit ld)))))
        ;; a 32-bit task with VM set: virtual-8086 mode, its segments as real-address mode's (Vol. 3B, 22.2.5)
        (when (vm-p cpu)
          (i386-vm86-seg cpu +cs+ cs) (i386-vm86-seg cpu +ss+ (tss-get cpu nb #x50 16))
          (i386-vm86-seg cpu +ds+ (tss-get cpu nb #x54 16)) (i386-vm86-seg cpu +es+ (tss-get cpu nb #x48 16))
          (i386-vm86-seg cpu +fs+ (tss-get cpu nb #x58 16)) (i386-vm86-seg cpu +gs+ (tss-get cpu nb #x5C 16))
          (unless (= (i386-fault cpu) 0) (return-from i386-task-switch 0))
          (setf (i386-neip cpu) (logand eip #xFFFF) (i386-eip cpu) (logand eip #xFFFF) (i386-farx cpu) 1)
          (i386-cache-flush)
          (return-from i386-task-switch 1))
        (let ((ca (if (= (logand cs #xFFFC) 0) 0 (i386-desc-addr cpu cs))))
          (declare (type u64 ca))
          (unless (= (i386-fault cpu) 0) (return-from i386-task-switch 0))
          (let ((cattr (if (= ca 0) 0 (desc-attr (i386-desc-read cpu ca)))))
            (declare (type u32 cattr))
            (when (or (= ca 0) (not (attr-s-p cattr)) (not (attr-code-p cattr)) (not (attr-present-p cattr)))
              (i386-raise cpu (if (and (/= ca 0) (not (attr-present-p cattr))) +v-np+ +v-ts+) (logand cs #xFFFC))
              (return-from i386-task-switch 0))
            (i386-load-cs cpu cs ca (logand cs 3))))
        (when (= (i386-fault cpu) 0) (i386-load-seg cpu +ss+ (logand (tss-get cpu nb (if t32 #x50 #x26) 16) #xFFFF)))
        (when (= (i386-fault cpu) 0) (i386-load-seg cpu +ds+ (logand (tss-get cpu nb (if t32 #x54 #x28) 16) #xFFFF)))
        (when (= (i386-fault cpu) 0) (i386-load-seg cpu +es+ (logand (tss-get cpu nb (if t32 #x48 #x22) 16) #xFFFF)))
        (when (and t32 (= (i386-fault cpu) 0)) (i386-load-seg cpu +fs+ (logand (tss-get cpu nb #x58 16) #xFFFF)))
        (when (and t32 (= (i386-fault cpu) 0)) (i386-load-seg cpu +gs+ (logand (tss-get cpu nb #x5C 16) #xFFFF)))
        (unless (= (i386-fault cpu) 0) (return-from i386-task-switch 0))
        (setf (i386-neip cpu) eip (i386-eip cpu) eip (i386-farx cpu) 1)
        (i386-cache-flush)
        1))))

(defun i386-jmp-far (cpu sel off)
  "JMP ptr16:16/32 and m16:16/32 ([SDM] JMP, far jumps)"
  (declare (type i386 cpu) (type u32 sel off))
  (if (or (not (pe-p cpu)) (vm-p cpu))
      (progn (i386-set-cs-real cpu sel) (i386-go cpu off))
      (let ((a (i386-code-desc cpu sel +task-jmp+ (i386-neip cpu))))
        (declare (type u64 a))
        (unless (= a 0)
          (i386-load-cs cpu sel a (i386-cpl cpu))
          (i386-go cpu off))))
  nil)

(defun i386-call-far (cpu sel off)
  "CALL ptr16:16/32 and m16:16/32: CS and EIP pushed at the operand size, then the jump ([SDM] CALL)"
  (declare (type i386 cpu) (type u32 sel off))
  (let ((b (osize-bytes cpu)) (cs (aref (i386-sel cpu) +cs+)) (ret (i386-neip cpu)))
    (declare (type u8 b) (type u32 cs ret))
    (if (or (not (pe-p cpu)) (vm-p cpu))
        (progn (i386-push cpu b cs) (i386-push cpu b ret)
               (when (= (i386-fault cpu) 0) (i386-set-cs-real cpu sel) (i386-go cpu off)))
        (let ((a (i386-code-desc cpu sel +task-call+ ret)))
          (declare (type u64 a))
          (unless (= a 0)
            (i386-push cpu b cs) (i386-push cpu b ret)
            (when (= (i386-fault cpu) 0)
              (i386-load-cs cpu sel a (i386-cpl cpu))
              (i386-go cpu off))))))
  nil)

(defun i386-null-outer (cpu n cpl)
  "after a return to the outer level CPL: data segment N is nulled when its DPL is below CPL (a data or
   non-conforming code segment; [SDM] RET, IRET)"
  (declare (type i386 cpu) (type u8 n) (type u32 cpl))
  (let ((attr (aref (i386-sattr cpu) n)))
    (declare (type u32 attr))
    (when (and (or (not (attr-code-p attr)) (not (logbitp 2 (attr-type attr)))) (< (attr-dpl attr) cpl))
      (i386-seg-set cpu n 0 0 0 0)))
  nil)

(defun i386-return-far (cpu eip cs bytes extra)
  "to CS:EIP popped (the stack past them), in protected mode; to an outer level the stack's ESP and SS
   are popped too, EXTRA bytes (RET imm16's) skipped first. -> 1, or 0 with the fault raised"
  (declare (type i386 cpu) (type u32 eip cs extra) (type u8 bytes))
  (let ((cpl (i386-cpl cpu)) (rpl (logand cs 3)))
    (declare (type u32 cpl rpl))
    (if (< rpl cpl)
        (progn (i386-raise cpu +v-gp+ (logand cs #xFFFC)) 0)
        (let ((a (if (= (logand cs #xFFFC) 0) 0 (i386-desc-addr cpu cs))))
          (declare (type u64 a))
          (cond ((/= (i386-fault cpu) 0) 0)
                ((= a 0) (i386-raise cpu +v-gp+ 0) 0)
                (t
                 (let* ((d (i386-desc-read cpu a)) (attr (desc-attr d)) (dpl (attr-dpl attr)))
                   (declare (type u64 d) (type u32 attr dpl))
                   (cond ((or (not (attr-s-p attr)) (not (attr-code-p attr))
                              (if (logbitp 2 (attr-type attr)) (> dpl rpl) (/= dpl rpl)))
                          (i386-raise cpu +v-gp+ (logand cs #xFFFC)) 0)
                         ((not (attr-present-p attr)) (i386-raise cpu +v-np+ (logand cs #xFFFC)) 0)
                         ((= rpl cpl)
                          (i386-load-cs cpu cs a rpl)
                          (i386-set-sp cpu (wrap 32 (+ (i386-sp cpu) extra)))
                          (i386-go cpu eip)
                          1)
                         (t
                          ;; an outer level: ESP and SS from the stack
                          (i386-set-sp cpu (wrap 32 (+ (i386-sp cpu) extra)))
                          (let ((nsp (i386-pop cpu bytes)) (nss (i386-pop cpu bytes)))
                            (declare (type u32 nsp nss))
                            (when (/= (i386-fault cpu) 0) (return-from i386-return-far 0))
                            (i386-load-cs cpu cs a rpl)
                            (unless (= (i386-load-seg cpu +ss+ nss) 1) (return-from i386-return-far 0))
                            ;; RET imm16 releases its bytes from the outer stack too (the parameters a call
                            ;; gate copied)
                            (setq nsp (wrap 32 (+ nsp extra)))
                            (setf (gpr cpu 4) (if (= bytes 2) (logior (logand (gpr cpu 4) #xFFFF0000) (logand nsp #xFFFF)) nsp))
                            (i386-null-outer cpu +es+ rpl) (i386-null-outer cpu +ds+ rpl)
                            (i386-null-outer cpu +fs+ rpl) (i386-null-outer cpu +gs+ rpl)
                            (i386-go cpu eip)
                            1))))))))))

(defun i386-ret-far (cpu extra)
  "RET far (CB, CA iw): EIP and CS popped at the operand size, EXTRA bytes released ([SDM] RET)"
  (declare (type i386 cpu) (type u32 extra))
  (let* ((b (osize-bytes cpu)) (eip (i386-peek cpu b 0)) (cs (logand (i386-peek cpu b b) #xFFFF)))
    (declare (type u8 b) (type u32 eip cs))
    (unless (= (i386-fault cpu) 0) (return-from i386-ret-far nil))
    (i386-set-sp cpu (wrap 32 (+ (i386-sp cpu) (* 2 b))))
    (if (or (not (pe-p cpu)) (vm-p cpu))
        (progn (i386-set-cs-real cpu cs)
               (i386-set-sp cpu (wrap 32 (+ (i386-sp cpu) extra)))
               (i386-go cpu eip))
        (i386-return-far cpu eip cs b extra)))
  nil)

(defun i386-iret-vm86 (cpu eip cs fl)
  "IRETD at CPL 0 with VM set in the EFLAGS image: to virtual-8086 mode, ESP, SS, ES, DS, FS and GS popped
   after EIP, CS and EFLAGS ([SDM] IRET, RETURN-TO-VIRTUAL-8086-MODE)"
  (declare (type i386 cpu) (type u32 eip cs fl))
  (let ((esp (i386-peek cpu 4 12)) (ss (i386-peek cpu 4 16)) (es (i386-peek cpu 4 20)) (ds (i386-peek cpu 4 24))
        (fs (i386-peek cpu 4 28)) (gs (i386-peek cpu 4 32)))
    (declare (type u32 esp ss es ds fs gs))
    (unless (= (i386-fault cpu) 0) (return-from i386-iret-vm86 nil))
    (setf (i386-eflags cpu) (logior 2 (logand fl #x3F7FD7)))
    (i386-vm86-seg cpu +cs+ cs) (i386-vm86-seg cpu +ss+ ss) (i386-vm86-seg cpu +es+ es)
    (i386-vm86-seg cpu +ds+ ds) (i386-vm86-seg cpu +fs+ fs) (i386-vm86-seg cpu +gs+ gs)
    (setf (gpr cpu 4) esp (i386-neip cpu) (logand eip #xFFFF) (i386-farx cpu) 1)
    (i386-cache-flush))
  nil)

(defun i386-iret (cpu)
  "IRET, IRETD ([SDM] IRET): real-address mode, or protected mode to the same or an outer level"
  (declare (type i386 cpu))
  (let* ((b (osize-bytes cpu)) (eip (i386-peek cpu b 0)) (cs (logand (i386-peek cpu b b) #xFFFF))
         (fl (i386-peek cpu b (* 2 b))))
    (declare (type u8 b) (type u32 eip cs fl))
    (unless (= (i386-fault cpu) 0) (return-from i386-iret nil))
    (cond ((vm-p cpu)
           ;; virtual-8086 mode: IOPL 3, as real-address mode's but IOPL kept (Vol. 3B, 22.2.7; IRET's
           ;; VIRTUAL-8086-MODE); else #GP(0)
           (when (i386-vm86-iopl-p cpu)
             (i386-set-sp cpu (wrap 32 (+ (i386-sp cpu) (* 3 b))))
             (i386-set-cs-real cpu cs)
             (setf (i386-eflags cpu)
                   (if (= b 2)
                       (logior 2 (logand (i386-eflags cpu) #xFFFF3000) (logand fl #x4FD5))
                       (logior 2 (logand (i386-eflags cpu) #x1A3000) (logand fl #x244FD5))))
             (i386-go cpu eip)))
          ((not (pe-p cpu))
           (i386-set-sp cpu (wrap 32 (+ (i386-sp cpu) (* 3 b))))
           (i386-set-cs-real cpu cs)
           ;; real-address mode: every flag but VM, VIF, VIP (IRET's REAL-ADDRESS-MODE: "EFLAGS AND 257FD5H")
           (setf (i386-eflags cpu)
                 (if (= b 2)
                     (logior 2 (logand (i386-eflags cpu) #xFFFF0000) (logand fl #x7FD5))
                     (logior 2 (logand (i386-eflags cpu) #x1A0000) (logand fl #x257FD5))))
           (i386-go cpu eip))
          ;; NT: back to the task the current TSS's link names ([SDM] IRET, TASK-RETURN)
          ((logbitp 14 (i386-eflags cpu))
           (i386-task-switch cpu (logand (tss-get cpu (i386-trb cpu) 0 16) #xFFFF) +task-iret+ (i386-neip cpu)))
          ((and (= b 4) (logbitp 17 fl) (= (i386-cpl cpu) 0)) (i386-iret-vm86 cpu eip cs fl))
          (t
           (let ((cpl (i386-cpl cpu)))
             (declare (type u32 cpl))
             (i386-set-sp cpu (wrap 32 (+ (i386-sp cpu) (* 3 b))))
             ;; the flags as the old CPL may change them
             (when (= (i386-return-far cpu eip cs b 0) 1)
               (i386-set-flags cpu fl b cpl)))))
    nil))

;;; ---- interrupts and exceptions -----------------------------------------------------------

(defun i386-has-errcode-p (v)
  "the vectors whose exception pushes an error code (Vol. 3A, Table 7-1: #DF, #TS, #NP, #SS, #GP, #PF, #AC,
   #CP)"
  (declare (type u8 v))
  (or (= v 8) (and (>= v 10) (<= v 14)) (= v 17) (= v 21)))

(defun i386-deliver (cpu v ret soft errp code)
  "interrupt or exception V, the return address RET (an offset in CS), SOFT 1 for INT n, INT3, INTO (the
   gate's DPL checked), an error code CODE when ERRP is 1 -> nothing; a fault in the delivery is raised"
  (declare (type i386 cpu) (type u8 v soft errp) (type u32 ret code))
  (setf (i386-halted cpu) 0)
  ;; IA-32e mode: the 64-bit IDT's gates, whatever the mode the interrupt comes in (long.lisp)
  (when (and (lm-model-p) (lma-p cpu))
    (i386-lm-deliver cpu v ret soft errp code)
    (return-from i386-deliver nil))
  (cond
    ;; INT n, INT3, INTO in virtual-8086 mode below IOPL 3: #GP(0) (Vol. 3B, 22.3.1.1, no VME)
    ((and (= soft 1) (not (i386-vm86-iopl-p cpu))) nil)
    ((not (pe-p cpu))
     ;; real-address mode (Vol. 3B, 23.1.4; INT n's REAL-ADDRESS-MODE): the vector's far pointer
     (if (> (+ (* 4 v) 3) (i386-idtl cpu))
         (i386-raise cpu +v-gp+ 0)
         (let* ((at (wrap 32 (+ (i386-idtb cpu) (* 4 v)))) (ip (i386-lread cpu 16 at))
                (cs (i386-lread cpu 16 (wrap 32 (+ at 2)))))
           (declare (type u32 at ip cs))
           (i386-push cpu 2 (logand (i386-eflags cpu) #xFFFF))
           (i386-push cpu 2 (aref (i386-sel cpu) +cs+))
           (i386-push cpu 2 (logand ret #xFFFF))
           (when (= (i386-fault cpu) 0)
             (setf (i386-eflags cpu) (logand (i386-eflags cpu) (wrap 32 (lognot (logior +fl-if+ +fl-tf+ +fl-ac+)))))
             (i386-set-cs-real cpu cs)
             (setf (i386-neip cpu) ip (i386-eip cpu) ip (i386-farx cpu) 1)))))
    ((> (+ (* 8 v) 7) (i386-idtl cpu))
     (i386-raise cpu +v-gp+ (+ (* 8 v) 2)))
    (t
     (let* ((ga (wrap 64 (+ (i386-idtb cpu) (* 8 v)))) (g (i386-desc-read cpu ga))
            (gtype (ldb (byte 4 40) g)) (gdpl (ldb (byte 2 45) g)) (cpl (i386-cpl cpu))
            (off (logior (ldb (byte 16 0) g) (ash (ldb (byte 16 48) g) 16)))
            (sel (ldb (byte 16 16) g)) (b 4))
       (declare (type u64 g ga) (type u32 gtype gdpl cpl off sel) (type u8 b))
       (when (/= (i386-fault cpu) 0) (return-from i386-deliver nil))
       (cond
         ;; a task gate: the switch, then the error code on the new task's stack ([SDM3] 7.12.2)
         ((= gtype 5)
          (cond ((and (= soft 1) (< gdpl cpl)) (i386-raise cpu +v-gp+ (+ (* 8 v) 2)))
                ((not (logbitp 47 g)) (i386-raise cpu +v-np+ (+ (* 8 v) 2)))
                ((= (i386-task-switch cpu sel +task-int+ ret) 1)
                 (when (= errp 1) (i386-push cpu (if (logbitp 14 (aref (i386-sattr cpu) +cs+)) 4 2) code))))
          (return-from i386-deliver nil))
         ((not (or (= gtype 6) (= gtype 7) (= gtype 14) (= gtype 15)))
          (i386-raise cpu +v-gp+ (+ (* 8 v) 2)) (return-from i386-deliver nil))
         ((and (= soft 1) (< gdpl cpl))
          (i386-raise cpu +v-gp+ (+ (* 8 v) 2)) (return-from i386-deliver nil))
         ((not (logbitp 47 g))
          (i386-raise cpu +v-np+ (+ (* 8 v) 2)) (return-from i386-deliver nil)))
       ;; a 16-bit gate (types 6, 7) pushes words; its offset is 16 bits
       (when (< gtype 8) (setq b 2 off (logand off #xFFFF)))
       (if (= (logand sel #xFFFC) 0)
           (progn (i386-raise cpu +v-gp+ 0) (return-from i386-deliver nil)))
       (let ((ca (i386-desc-addr cpu sel)))
         (declare (type u64 ca))
         (when (/= (i386-fault cpu) 0) (return-from i386-deliver nil))
         (let* ((cd (i386-desc-read cpu ca)) (cattr (desc-attr cd)) (cdpl (attr-dpl cattr))
                (oldfl (i386-eflags cpu)) (oldcs (aref (i386-sel cpu) +cs+))
                (oldss (aref (i386-sel cpu) +ss+)) (oldsp (gpr cpu 4))
                (oldbase (aref (i386-sbase cpu) +cs+)) (oldlimit (aref (i386-slimit cpu) +cs+))
                (oldattr (aref (i386-sattr cpu) +cs+)))
           (declare (type u64 cd) (type u32 cattr cdpl oldfl oldcs oldss oldsp oldbase oldlimit oldattr))
           (cond ((or (not (attr-s-p cattr)) (not (attr-code-p cattr)) (> cdpl cpl)
                      ;; from virtual-8086 mode: a non-conforming segment of DPL 0 only (Vol. 3B, 22.3.1.1)
                      (and (vm-p cpu) (or (/= cdpl 0) (logbitp 2 (attr-type cattr)))))
                  (i386-raise cpu +v-gp+ (logand sel #xFFFC)) (return-from i386-deliver nil))
                 ((not (attr-present-p cattr))
                  (i386-raise cpu +v-np+ (logand sel #xFFFC)) (return-from i386-deliver nil)))
           (if (and (< cdpl cpl) (not (logbitp 2 (attr-type cattr))))
               ;; a more privileged level: the stack of that level from the TSS (Vol. 3A, 10.2.1: a 32-bit
               ;; TSS holds ESPn at 4 + 8n and SSn at 8 + 8n; a 16-bit one, type 1 or 3, SPn at 2 + 4n and
               ;; SSn at 4 + 4n)
               (let* ((t32 (>= (ldb (byte 4 0) (i386-tra cpu)) 9))
                      (sys (setf (i386-sysacc cpu) 1))
                      (nsp (if t32
                               (i386-lread cpu 32 (wrap 32 (+ (i386-trb cpu) 4 (* 8 cdpl))))
                               (i386-lread cpu 16 (wrap 32 (+ (i386-trb cpu) 2 (* 4 cdpl))))))
                      (nss (if t32
                               (i386-lread cpu 16 (wrap 32 (+ (i386-trb cpu) 8 (* 8 cdpl))))
                               (i386-lread cpu 16 (wrap 32 (+ (i386-trb cpu) 4 (* 4 cdpl)))))))
                 (declare (type u32 nsp nss) (type u8 sys) (ignorable sys))
                 (setf (i386-sysacc cpu) 0)
                 (when (/= (i386-fault cpu) 0) (return-from i386-deliver nil))
                 ;; out of virtual-8086 mode: VM clear before the new SS is loaded as protected mode's
                 (setf (i386-eflags cpu) (logand (i386-eflags cpu) (wrap 32 (lognot +fl-vm+))))
                 ;; the new SS is loaded at the handler's level
                 (i386-load-cs cpu sel ca cdpl)
                 ;; an SS the TSS gives that does not load is #TS(SS) (7.12.1)
                 (unless (= (i386-load-seg cpu +ss+ nss) 1)
                   (i386-seg-set cpu +cs+ oldcs oldbase oldlimit oldattr)
                   (setf (i386-errcode cpu) (logand nss #xFFFC) (i386-fault cpu) (+ +v-ts+ 1)
                         (i386-eflags cpu) oldfl)
                   (return-from i386-deliver nil))
                 (setf (gpr cpu 4) nsp)
                 ;; from virtual-8086 mode: GS, FS, DS and ES pushed, then loaded null (Vol. 3B, 22.3.1.1,
                 ;; Figure 22-5)
                 (when (logbitp 17 oldfl)
                   (i386-push cpu b (aref (i386-sel cpu) +gs+)) (i386-push cpu b (aref (i386-sel cpu) +fs+))
                   (i386-push cpu b (aref (i386-sel cpu) +ds+)) (i386-push cpu b (aref (i386-sel cpu) +es+))
                   (i386-seg-set cpu +gs+ 0 0 0 0) (i386-seg-set cpu +fs+ 0 0 0 0)
                   (i386-seg-set cpu +ds+ 0 0 0 0) (i386-seg-set cpu +es+ 0 0 0 0))
                 (i386-push cpu b oldss)
                 (i386-push cpu b oldsp))
               (i386-load-cs cpu sel ca cpl))
           (i386-push cpu b oldfl)
           (i386-push cpu b oldcs)
           (i386-push cpu b ret)
           (when (= errp 1) (i386-push cpu b code))
           (when (= (i386-fault cpu) 0)
             ;; TF, VM, RF, NT cleared; IF too through an interrupt gate (types 6, 14)
             (setf (i386-eflags cpu)
                   (logand (i386-eflags cpu)
                           (wrap 32 (lognot (logior +fl-tf+ +fl-vm+ +fl-rf+ +fl-nt+
                                                    (if (logbitp 0 gtype) 0 +fl-if+))))))
             (setf (i386-neip cpu) off (i386-eip cpu) off (i386-farx cpu) 1)))))))
  nil)

(defconstant +i386-delivered+ 0)
(defconstant +i386-shutdown+ 1)

(defun i386-exception (cpu)
  "deliver the fault the instruction at EIP raised (I386-FAULT, the vector + 1; EIP the return address);
   one raised in its delivery is a double fault, one in a double fault's a shutdown -> +I386-DELIVERED+
   or +I386-SHUTDOWN+"
  (declare (type i386 cpu))
  (let* ((v (- (i386-fault cpu) 1)) (code (i386-errcode cpu)) (ret (i386-eip cpu)))
    (declare (type u8 v) (type u32 code ret))
    (setf (i386-fault cpu) 0)
    (i386-deliver cpu v ret 0 (if (i386-has-errcode-p v) 1 0) code)
    (cond ((= (i386-fault cpu) 0) +i386-delivered+)
          ((= v +v-df+) (setf (i386-fault cpu) 0) +i386-shutdown+)
          (t (setf (i386-fault cpu) 0)
             (i386-deliver cpu +v-df+ ret 0 1 0)
             (if (= (i386-fault cpu) 0)
                 +i386-delivered+
                 (progn (setf (i386-fault cpu) 0) +i386-shutdown+))))))

(defun i386-intr-ready-p (cpu)
  "a maskable interrupt may be taken before the next instruction: IF set and no MOV SS, POP SS or STI
   just before (Vol. 3A, 7.8.3)"
  (declare (type i386 cpu))
  (and (logbitp 9 (i386-eflags cpu)) (= (i386-shadow cpu) 0)))

(defun i386-intr (cpu v)
  "an external interrupt of vector V taken before the instruction at EIP (a halted processor goes on after
   its HLT) -> +I386-DELIVERED+ or +I386-SHUTDOWN+"
  (declare (type i386 cpu) (type u8 v))
  (setf (i386-fault cpu) 0)
  ;; IA-32e mode's return address is 64 bits: straight to its delivery
  (if (and (lm-model-p) (lma-p cpu))
      (i386-lm-deliver cpu v (i386-lm-ip cpu) 0 0 0)
      (i386-deliver cpu v (i386-eip cpu) 0 0 0))
  (if (= (i386-fault cpu) 0) +i386-delivered+ (i386-exception cpu)))

;;; ---- control registers (MOV to and from CR's page; Vol. 3A, 2.5) -------------------------

;; the CR4 bits this description has (Vol. 3A, 2.5): TSD (2), DE (3), PSE (4), PAE (5), MCE (6: no machine
;; check is ever raised), PGE (7), PCE (8), OSFXSR (9), OSXMMEXCPT (10); any other set is #GP(0)
(defconstant +cr4-known+ #x7FC)


;; CR8, the task-priority register of 64-bit mode (Vol. 3A, 2.5; 13.8.6.5: TPR bits 7:4): kept here; a
;; machine whose local APIC reads it defines the pair again
(declaim (type u8 *i386-cr8*) (notinline i386-cr8 i386-set-cr8))
(defparameter *i386-cr8* 0)
(defun i386-cr8 (cpu) (declare (type i386 cpu) (ignorable cpu)) *i386-cr8*)
(defun i386-set-cr8 (cpu v) (declare (type i386 cpu) (type u64 v) (ignorable cpu)) (setq *i386-cr8* (logand v 15)) nil)

(defun i386-cr (cpu n)
  "control register N as MOV from CRn reads it"
  (declare (type i386 cpu) (type u8 n))
  (case n
    (0 (i386-cr0 cpu)) (2 (i386-cr2 cpu)) (3 (i386-cr3 cpu)) (4 (i386-cr4 cpu))
    (8 (if (lm-model-p) (i386-cr8 cpu) (progn (i386-refuse +rf-cr+) 0)))
    (otherwise (i386-refuse +rf-cr+) 0)))

(defun i386-set-cr (cpu n v)
  "control register N written V ([SDM] MOV to CR: #GP(0) for PG without PE, NW without CD, a reserved bit;
   with IA-32e mode, Vol. 3A, 10.8.5 *(unverified)*: PG set with LME is IA-32e mode on (LMA), which needs
   PAE, and PG cleared outside 64-bit mode turns it off; PAE cleared while LMA is #GP(0))"
  (declare (type i386 cpu) (type u8 n) (type u64 v))
  (case n
    (0 (let ((old (i386-cr0 cpu)) (new (wrap 32 v)))
         (declare (type u32 old new))
         (cond ((and (logbitp 31 new) (not (logbitp 0 new))) (i386-raise cpu +v-gp+ 0))
               ((and (logbitp 29 new) (not (logbitp 30 new))) (i386-raise cpu +v-gp+ 0))
               ((and (logbitp 31 new) (not (logbitp 31 old)) (logbitp 8 (i386-efer cpu))
                     (not (logbitp 5 (i386-cr4 cpu))))
                (i386-raise cpu +v-gp+ 0))
               ((and (not (logbitp 31 new)) (lma-p cpu) (logbitp 13 (aref (i386-sattr cpu) +cs+)))
                ;; 64-bit mode (CS.L) cannot turn paging off
                (i386-raise cpu +v-gp+ 0))
               (t
                ;; ET (4) reads 1 (Table 12-1's note 2)
                (setf (i386-cr0 cpu) (logior new #x10))
                (when (lm-model-p)
                  (cond ((and (logbitp 31 new) (logbitp 8 (i386-efer cpu)))
                         (setf (i386-efer cpu) (logior (i386-efer cpu) +efer-lma+)))
                        ((not (logbitp 31 new))
                         (setf (i386-efer cpu) (logand (i386-efer cpu) (wrap 64 (lognot +efer-lma+)))))))
                (unless (= (logand old #x80000001) (logand new #x80000001))
                  (i386-tlb-flush cpu)
                  (i386-cache-flush))))))
    (2 (setf (i386-cr2 cpu) v))
    ;; CR3: the physical address of 52 bits at most (MAXPHYADDR) and the flags PWT, PCD; 32 bits outside
    ;; IA-32e mode
    (3 (setf (i386-cr3 cpu) (if (lma-p cpu) (logand v #xFFFFFFFFFFFFF) (wrap 32 v))) (i386-tlb-flush cpu))
    (4 (cond ((/= (logand v (wrap 64 (lognot +cr4-known+))) 0) (i386-raise cpu +v-gp+ 0))
             ((and (lma-p cpu) (not (logbitp 5 v))) (i386-raise cpu +v-gp+ 0))
             (t (setf (i386-cr4 cpu) (wrap 32 v)) (i386-tlb-flush cpu))))
    (8 (if (and (lm-model-p) (< v 16)) (i386-set-cr8 cpu v) (i386-raise cpu +v-gp+ 0)))
    (otherwise (i386-refuse +rf-cr+)))
  nil)

;;; ---- MSRs ------------------------------------------------------------------------------------

;; the time-stamp counter: the machine's clock (x86-tsc, state.lisp, which a machine defines again) plus the
;; offset a WRMSR of IA32_TIME_STAMP_COUNTER sets (Vol. 3B, 20.17)
(defun i386-tsc (cpu)
  (declare (type i386 cpu))
  (wrap 64 (+ (x86-tsc cpu) (i386-tscoff cpu))))

(declaim (type u32 *i386-msr-unknown*))
(defparameter *i386-msr-unknown* 0)   ; the last index refused (+ 1), for the machine's log

;;; The P6 family's MSRs, for a model that has them (model/pentium2.lisp): kept in *I386-P6MSR* by
;;; P6MSR-SLOT, written and read back unless said:
;;;   :mtrr   MTRRcap (FEh, read only: 8 variable ranges, the fixed ranges, write combining), MTRRphysBase0-7
;;;           and MTRRphysMask0-7 (200h-20Fh), the fixed ranges (250h, 258h, 259h, 268h-26Fh), MTRRdefType
;;;           (2FFh) ([SDM] Vol. 3A, 12.11.1-12.11.2). The memory types change no access: xspe has no cache
;;;   :mca    MCG_CAP (179h, read only: 5 banks, MCG_CTL present), MCG_STATUS (17Ah), MCG_CTL (17Bh), and
;;;           MC0-MC4's CTL, STATUS, ADDR, MISC (400h-413h) ([SDM] Vol. 3B, 16.3): no error is ever logged
;;;   :p6msr  BIOS_UPDT_TRIG (79h): a write asks the processor to load the microcode update at the linear
;;;           address written; no update is described, so none is loaded (counted in *I386-UCODE-TRIGS*) and
;;;           BIOS_SIGN_ID (8Bh) keeps the revision 0 in its high half. EBL_CR_POWERON (2Ah): the machine's
;;;           power-on configuration (I386-POWERON, the board defines it again). BBL_CR_D0-D2 (88h-8Ah),
;;;           BBL_CR_ADDR (116h), BBL_CR_DECC (118h), BBL_CR_CTL (119h), BBL_CR_TRIG (11Ah) kept;
;;;           BBL_CR_BUSY (11Bh) reads 0; BBL_CR_CTL3 (11Eh) reads its bit 23, L2 Hardware Disable, set:
;;;           xspe describes no L2 cache, so the BIOS finds none to set up
;;;           *(unverified: the P6 MSR table of [SDM] Vol. 4 is not pinned)*

(defmacro p6msr-model-p (feature) (if (member feature (i386-model-features)) t nil))

(declaim (type (simple-array u64 (64)) *i386-p6msr*) (type u32 *i386-ucode-trigs*))
(defparameter *i386-p6msr* (make-array 64 :element-type 'u64 :initial-element 0))
(defparameter *i386-ucode-trigs* 0)

(defun p6msr-slot (idx)
  "the slot of P6 MSR IDX in *I386-P6MSR*, or 64 for one the model has not"
  (declare (type u32 idx))
  (cond ((and (p6msr-model-p :mtrr) (>= idx #x200) (<= idx #x20F)) (- idx #x200))            ; 0-15
        ((and (p6msr-model-p :mtrr) (= idx #x250)) 16)
        ((and (p6msr-model-p :mtrr) (or (= idx #x258) (= idx #x259))) (+ 17 (- idx #x258)))   ; 17-18
        ((and (p6msr-model-p :mtrr) (>= idx #x268) (<= idx #x26F)) (+ 19 (- idx #x268)))      ; 19-26
        ((and (p6msr-model-p :mtrr) (= idx #x2FF)) 27)
        ((and (p6msr-model-p :mca) (or (= idx #x17A) (= idx #x17B))) (+ 28 (- idx #x17A)))    ; 28-29
        ((and (p6msr-model-p :mca) (>= idx #x400) (<= idx #x413)) (+ 30 (- idx #x400)))       ; 30-49
        ((and (p6msr-model-p :p6msr) (>= idx #x88) (<= idx #x8A)) (+ 50 (- idx #x88)))        ; 50-52
        ((and (p6msr-model-p :p6msr) (= idx #x8B)) 53)
        ((and (p6msr-model-p :p6msr) (= idx #x116)) 54)
        ((and (p6msr-model-p :p6msr) (>= idx #x118) (<= idx #x11A)) (+ 55 (- idx #x118)))     ; 55-57
        (t 64)))

;; the machine's hook: EBL_CR_POWERON (2Ah), the configuration the board's straps give the processor at reset
(declaim (notinline i386-poweron))
(defun i386-poweron (cpu)
  (declare (type i386 cpu) (ignorable cpu))
  0)

(defun p6msr-reset ()
  "the P6 MSRs at power-on: 0 ([SDM] Vol. 3A, Table 12-1: the MTRRs are invalid, MTRRdefType 0)"
  (dotimes (k 64) (setf (aref *i386-p6msr* k) 0))
  nil)

(defmacro msr-decoded (idx)
  "the MSR number that ECX's IDX names: derived from the model's errata rows (e.g. p2-a61-msr16)"
  (if (erratum-substitute-p (i386-model) :msr32 :msr16) `(logand ,idx #xFFFF) idx))

(defun i386-rdmsr (cpu idx0)
  "MSR IDX0 -> its value, or #GP(0) raised for an index this description does not keep"
  (declare (type i386 cpu) (type u32 idx0))
  (let ((idx (msr-decoded idx0)))
  (declare (type u32 idx))
  (case idx
    (#x10 (i386-tsc cpu))                         ; IA32_TIME_STAMP_COUNTER
    (#xFE (if (p6msr-model-p :mtrr) #x508 (progn (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0) 0)))
    (#x179 (if (p6msr-model-p :mca) #x105 (progn (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0) 0)))
    (#x2A (if (p6msr-model-p :p6msr) (i386-poweron cpu) (progn (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0) 0)))
    (#x11B (if (p6msr-model-p :p6msr) 0 (progn (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0) 0)))
    (#x11E (if (p6msr-model-p :p6msr) #x800000 (progn (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0) 0)))
    (#x1B (i386-apicbase cpu))                    ; IA32_APIC_BASE (Vol. 3A, 13.4.4)
    (#x174 (i386-sysenter-cs cpu))                ; IA32_SYSENTER_CS, _ESP, _EIP (Vol. 3B, SYSENTER)
    (#x175 (i386-sysenter-esp cpu))
    (#x176 (i386-sysenter-eip cpu))
    (#x277 (i386-pat cpu))                        ; IA32_PAT (Vol. 3A, 14.12.2)
    (otherwise
     (if (< (p6msr-slot idx) 64)
         (aref *i386-p6msr* (p6msr-slot idx))
     (if (lm-model-p)
         ;; IA-32e mode's MSRs (Vol. 3A, 2.2.1, 5.8.8; [SDM] SYSCALL, SWAPGS)
         (case idx
           (#xC0000080 (i386-efer cpu))           ; IA32_EFER
           (#xC0000081 (i386-star cpu))           ; IA32_STAR
           (#xC0000082 (i386-lstar cpu))          ; IA32_LSTAR
           (#xC0000083 (i386-cstar cpu))          ; IA32_CSTAR
           (#xC0000084 (i386-fmask cpu))          ; IA32_FMASK
           (#xC0000100 (i386-fsb64 cpu))          ; IA32_FS_BASE
           (#xC0000101 (i386-gsb64 cpu))          ; IA32_GS_BASE
           (#xC0000102 (i386-kgsbase cpu))        ; IA32_KERNEL_GS_BASE
           (otherwise (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0) 0))
         (progn (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0) 0)))))))

(defun i386-wrmsr (cpu idx0 v)
  (declare (type i386 cpu) (type u32 idx0) (type u64 v))
  (let ((idx (msr-decoded idx0)))
  (declare (type u32 idx))
  (case idx
    (#x10 (setf (i386-tscoff cpu) (wrap 64 (- v (x86-tsc cpu)))))
    ;; BSP (8) is read only; the base (35:12) and the global enable (11) written
    (#x1B (setf (i386-apicbase cpu) (logior (logand (i386-apicbase cpu) #x100) (logand v #xFFFFFF800)))
          (i386-apic-moved cpu))
    (#x174 (setf (i386-sysenter-cs cpu) (wrap 32 v)))
    (#x175 (setf (i386-sysenter-esp cpu) (wrap 32 v)))
    (#x176 (setf (i386-sysenter-eip cpu) (wrap 32 v)))
    (#x277 (setf (i386-pat cpu) v))
    (#x79 (if (p6msr-model-p :p6msr)
              (setq *i386-ucode-trigs* (+ *i386-ucode-trigs* 1))
              (progn (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0))))
    ;; the read-only P6 MSRs and those that keep nothing: a write is taken and changes nothing
    ((#xFE #x179 #x2A #x11B #x11E)
     (unless (or (and (= idx #xFE) (p6msr-model-p :mtrr)) (and (= idx #x179) (p6msr-model-p :mca))
                 (p6msr-model-p :p6msr))
       (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0)))
    (otherwise
     (if (< (p6msr-slot idx) 64)
         (setf (aref *i386-p6msr* (p6msr-slot idx)) v)
     (if (lm-model-p)
         (case idx
           ;; EFER: SCE, LME, NXE written, LMA kept; a reserved bit, or LME changed while paging is on, is
           ;; #GP(0) (WRMSR's page; Vol. 3A, 10.8.5)
           (#xC0000080
            (if (or (/= (logand v (wrap 64 (lognot (logior +efer-sce+ +efer-lme+ +efer-lma+ +efer-nxe+)))) 0)
                    (and (logbitp 31 (i386-cr0 cpu))
                         (/= (logand v +efer-lme+) (logand (i386-efer cpu) +efer-lme+))))
                (i386-raise cpu +v-gp+ 0)
                (progn
                  (setf (i386-efer cpu) (logior (logand v (logior +efer-sce+ +efer-lme+ +efer-nxe+))
                                                (logand (i386-efer cpu) +efer-lma+)))
                  (i386-tlb-flush cpu))))
           (#xC0000081 (setf (i386-star cpu) v))
           ;; the addresses: a non-canonical one is #GP(0)
           ((#xC0000082 #xC0000083 #xC0000100 #xC0000101 #xC0000102)
            (if (not (canonical-p v))
                (i386-raise cpu +v-gp+ 0)
                (case idx
                  (#xC0000082 (setf (i386-lstar cpu) v))
                  (#xC0000083 (setf (i386-cstar cpu) v))
                  (#xC0000100 (setf (i386-fsb64 cpu) v (aref (i386-sbase cpu) +fs+) (wrap 32 v)
                                    (i386-fsbase cpu) (wrap 32 v)))
                  (#xC0000101 (setf (i386-gsb64 cpu) v (aref (i386-sbase cpu) +gs+) (wrap 32 v)
                                    (i386-gsbase cpu) (wrap 32 v)))
                  (otherwise (setf (i386-kgsbase cpu) v)))))
           (#xC0000084 (setf (i386-fmask cpu) (wrap 32 v)))
           (otherwise (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0)))
         (progn (setq *i386-msr-unknown* (+ idx 1)) (i386-raise cpu +v-gp+ 0))))))
  nil))

;; the machine's hook: IA32_APIC_BASE written (the local APIC's window moved, or the APIC turned off)
(declaim (notinline i386-apic-moved))
(defun i386-apic-moved (cpu)
  (declare (type i386 cpu) (ignorable cpu))
  nil)

;;; ---- CPUID ([SDM] CPUID) -----------------------------------------------------------------

(defmacro cpuid-edx-1 ()
  "CPUID.01H:EDX of this build: FPU (0), PSE (3), TSC (4), MSR (5), PAE (6), CX8 (8), APIC (9), PGE (13),
   CMOV (15), and the model's PAT (16), MMX (23), FXSR (24), SSE (25), SEP (11), MCE (7), MTRR (12), MCA (14)"
  (let ((f (i386-model-features)) (v #x0A379))
    (flet ((has (k) (member k f)))
      (when (has :pat) (setq v (logior v (ash 1 16))))
      (when (has :mce) (setq v (logior v (ash 1 7))))
      (when (has :mtrr) (setq v (logior v (ash 1 12))))
      (when (has :mca) (setq v (logior v (ash 1 14))))
      (when (has :sep) (setq v (logior v (ash 1 11))))
      (when (has :mmx) (setq v (logior v (ash 1 23))))
      (when (has :fxsr) (setq v (logior v (ash 1 24))))
      (when (has :sse) (setq v (logior v (ash 1 25))))
      (unless (has :cmov) (setq v (logand v (lognot (ash 1 15)))))
      v)))

;; the qemu64 model's leaves (model/qemu64.lisp): QEMU 11.1.2's, read by CPUID in its q35 machine under
;; TCG [QEMU-CPU], as (leaf EAX EBX ECX EDX), less what this description has not: in leaf 1's EDX (and
;; the AMD copy in 80000001h's) MTRR (12), MCA (14), PSE-36 (17) (MCE, 7, stays: OVMF sets CR4.MCE, and
;; no machine check is raised); in its ECX the hypervisor bit
;; (31, no leaf 40000000h); in 80000001h's ECX SVM (2); the extended leaves end at 80000008h (QEMU's at
;; 8000000Ah, SVM's). Leaf 1: family 15, model 107, stepping 1; CLFLUSH's line 8 * 8 bytes; SSE3 and
;; CMPXCHG16B. 80000001h: LAHF/SAHF in 64-bit mode, SYSCALL (11), NX (20), LM (29). 80000002h-80000004h:
;; "QEMU Virtual CPU version 2.5+". 80000008h: 40 physical and 48 linear address bits.
(defparameter *qemu64-cpuid*
  '((#x0 #xD #x68747541 #x444D4163 #x69746E65)                 ; "AuthenticAMD" in EBX, EDX, ECX
    (#x1 #x60FB1 #x800 #x2001 #x0789ABFD)
    (#x80000000 #x80000008 #x68747541 #x444D4163 #x69746E65)
    (#x80000001 #x60FB1 #x0 #x1 #x2191ABFD)
    (#x80000002 #x554D4551 #x72695620 #x6C617574 #x55504320)
    (#x80000003 #x72657620 #x6E6F6973 #x352E3220 #x2B)
    (#x80000005 #x01FF01FF #x01FF01FF #x40020140 #x40020140)
    (#x80000006 #x0 #x42004200 #x02008140 #x00808140)
    (#x80000008 #x3028 #x0 #x0 #x0)))

(defmacro define-cpuid-lm ()
  `(defun i386-cpuid-lm (leaf)
     "the qemu64 leaf LEAF -> EAX, EBX, ECX, EDX as a 128-bit value (EAX lowest); a leaf it has not is 0s"
     (declare (type u32 leaf))
     (case leaf
       ,@(mapcar (lambda (e) `(,(first e) ,(logior (second e) (ash (third e) 32) (ash (fourth e) 64) (ash (fifth e) 96))))
                 *qemu64-cpuid*)
       (otherwise 0))))
(define-cpuid-lm)

(defun i386-cpuid-regs (leaf)
  "CPUID's EAX, EBX, ECX, EDX for LEAF as a 128-bit value (EAX lowest). Without :lm: leaf 0, the highest
   basic leaf, 1, and GenuineIntel; leaf 1: the signature, the local APIC's ID 0 (EBX 31:24), the features
   this description has; leaves past 1 as the highest basic leaf's (CPUID's page: 'If a value entered for
   CPUID.EAX is higher than the maximum input value ... the data for the highest basic information leaf is
   returned'); the extended leaves' highest is 80000000h, which has nothing. With :lm, qemu64's"
  (declare (type u32 leaf))
  (if (lm-model-p)
      (i386-cpuid-lm leaf)
      (cond ((= leaf 0)
             ;; 'GenuineIntel' in EBX, EDX, ECX
             (logior 1 (ash #x756E6547 32) (ash #x6C65746E 64) (ash #x49656E69 96)))
            ((= leaf #x80000000) #x80000000)
            (t (logior +i386-signature+ (ash (cpuid-edx-1) 96))))))

(defun i386-cpuid (cpu)
  "CPUID: EAX's leaf in EAX, EBX, ECX, EDX"
  (declare (type i386 cpu))
  (let ((r (i386-cpuid-regs (gpr cpu 0))))
    (declare (type (unsigned-byte 128) r))
    (setf (gpr cpu 0) (ldb (byte 32 0) r) (gpr cpu 3) (ldb (byte 32 32) r)
          (gpr cpu 1) (ldb (byte 32 64) r) (gpr cpu 2) (ldb (byte 32 96) r)))
  nil)

;;; ---- the code's version (guest.lisp's decode cache) ------------------------------------------

;; a number that changes when the bytes of the page holding linear address LIN may have changed, or when
;; LIN maps to another page: the decode cache keeps an instruction while its version stays. The machine
;; defines it again from its memory map (the physical page and a count of its writes); this one never
;; changes, for a machine whose code is not written while it runs
(declaim (notinline i386-code-version))
(defun i386-code-version (cpu lin)
  (declare (type i386 cpu) (type u32 lin) (ignorable cpu lin))
  0)

;; what *I386-SYS-REFUSED* names, said by the machine after the stop +I386-REFUSED+ (guest.lisp)
(defun i386-say-refusal ()
  (case *i386-sys-refused*
    (1 (host-write-string "a far JMP or CALL through an IA-32e mode call gate, which the system level does not describe yet"))
    (4 (host-write-string "a control register IA-32 has not (CR1, CR5-CR8)"))
    (5 (host-write-string "an exception in the delivery of a double fault: the processor shuts down (a triple fault)"))
    (otherwise (host-write-string "nothing")))
  nil)

;;; ---- system-management mode ([SDM3] 34.3-34.5) ------------------------------------------------------
;;; An SMI saves the state of Table 34-1 at SMBASE + 8000H + 7E00H-7FFFH (the IA-32 map: the processor has
;;; no long mode) and enters SMM with Table 34-4's registers; RSM takes the state back from the map,
;;; SMBASE from its field when the revision identifier's bit 17 (relocation) is set.
;;;
;;; Table 34-1 marks the hidden parts, CR4 and the descriptor-table registers "reserved" (34.4.1: saved,
;;; not readable). Firmware reads and writes them all the same: SeaBIOS rel-1.17.0's 32-bit calls from
;;; 16-bit code (call32_smm) copy a whole map saved in 32-bit flat mode back over the current one and
;;; leave with RSM, so RSM must take every hidden part from the map. The offsets below are those of the
;;; P6 family's map as QEMU 11.1.2 keeps it [QEMU-SMM] *unverified* (no Intel document gives them); the
;;; attributes are the descriptor's bits 40-55 with bits 48-51 (the limit's) clear, as SATTR holds them.
;;; The revision's low word 0 is SeaBIOS's IA-32 value (SMM_REV_I32) *unverified*. The I/O restart and
;;; auto HALT restart fields are written 0 and not acted on.

(defconstant +smm-revision+ #x00020000)

(defun smm-put (cpu off v)
  (declare (type i386 cpu) (type u32 off) (type u64 v))
  (i386-phys-write32 (+ (i386-smbase cpu) #x8000 off) (wrap 32 v)))

(defun smm-get (cpu off)
  (declare (type i386 cpu) (type u32 off))
  (i386-phys-read32 (+ (i386-smbase cpu) #x8000 off)))

(defun smm-seg-at (n)
  "the map's offset of segment register N's hidden part (attributes; limit at +4, base at +8)"
  (declare (type u32 n))
  (if (< n 3) (+ #x7F84 (* 12 n)) (+ #x7F2C (* 12 (- n 3)))))

(defun i386-smi (cpu)
  "an SMI taken before the instruction at EIP (or after a HLT, which then stays left)"
  (declare (type i386 cpu))
  (when (lm-model-p) (i386-lm-smi cpu))
  (let ((eip (i386-eip cpu)))
    (declare (type u32 eip))
    ;; in SMM first: the map is in SMRAM, which the chipset may open only to SMM's accesses
    (setf (i386-smm cpu) 1)
    (smm-put cpu #x7FFC (i386-cr0 cpu)) (smm-put cpu #x7FF8 (i386-cr3 cpu))
    (smm-put cpu #x7FF4 (i386-eflags cpu)) (smm-put cpu #x7FF0 eip)
    (dotimes (k 8) (smm-put cpu (- #x7FEC (* 4 k)) (gpr cpu (- 7 k))))
    (smm-put cpu #x7FCC (aref (i386-dr cpu) 6)) (smm-put cpu #x7FC8 (aref (i386-dr cpu) 7))
    (smm-put cpu #x7FC4 (i386-trs cpu)) (smm-put cpu #x7FC0 (i386-ldts cpu))
    (dotimes (n 6)
      (let ((at (smm-seg-at n)))
        (declare (type u32 at))
        (smm-put cpu (+ #x7FA8 (* 4 n)) (aref (i386-sel cpu) n))
        (smm-put cpu at (aref (i386-sattr cpu) n))
        (smm-put cpu (+ at 4) (aref (i386-slimit cpu) n))
        (smm-put cpu (+ at 8) (aref (i386-sbase cpu) n))))
    (smm-put cpu #x7F80 (i386-ldtb cpu)) (smm-put cpu #x7F7C (i386-ldtl cpu)) (smm-put cpu #x7F78 #x82)
    (smm-put cpu #x7F74 (i386-gdtb cpu)) (smm-put cpu #x7F70 (i386-gdtl cpu))
    (smm-put cpu #x7F64 (i386-trb cpu)) (smm-put cpu #x7F60 (i386-trl cpu)) (smm-put cpu #x7F5C (i386-tra cpu))
    (smm-put cpu #x7F58 (i386-idtb cpu)) (smm-put cpu #x7F54 (i386-idtl cpu))
    (smm-put cpu #x7F14 (i386-cr4 cpu)) (smm-put cpu #x7F00 0)
    (smm-put cpu #x7EFC +smm-revision+) (smm-put cpu #x7EF8 (i386-smbase cpu))
    (setf (i386-halted cpu) 0 (i386-shadow cpu) 0)
    ;; Table 34-4
    (setf (i386-cr0 cpu) (logand (i386-cr0 cpu) (wrap 32 (lognot #x8000000D))) (i386-cr4 cpu) 0
          (i386-eflags cpu) 2 (i386-eip cpu) #x8000 (aref (i386-dr cpu) 7) #x400)
    (i386-seg-set cpu +cs+ (logand (ash (i386-smbase cpu) -4) #xFFFF) (i386-smbase cpu) #xFFFFFFFF #x9B)
    (dotimes (n 6) (unless (= n +cs+) (i386-seg-set cpu n 0 0 #xFFFFFFFF #x93)))
    (setf (i386-pl cpu) 0)
    (i386-tlb-flush cpu)
    (i386-cache-flush))
  nil)

(defun i386-rsm (cpu)
  "RSM: the state back from the map, hidden parts, CR4 and descriptor-table registers too; #UD outside SMM"
  (declare (type i386 cpu))
  (if (= (i386-smm cpu) 0)
      (i386-raise cpu +v-ud+ 0)
      (let ((rev (smm-get cpu #x7EFC)) (base (smm-get cpu #x7EF8)))
        (declare (type u32 rev base))
        (setf (i386-cr0 cpu) (logior (smm-get cpu #x7FFC) #x10) (i386-cr3 cpu) (smm-get cpu #x7FF8)
              (i386-cr4 cpu) (smm-get cpu #x7F14)
              (i386-eflags cpu) (logior (logand (smm-get cpu #x7FF4) #x3F7FD7) 2) (i386-neip cpu) (smm-get cpu #x7FF0)
              (i386-farx cpu) 1)
        (dotimes (k 8) (setf (gpr cpu (- 7 k)) (smm-get cpu (- #x7FEC (* 4 k)))))
        (setf (aref (i386-dr cpu) 6) (smm-get cpu #x7FCC) (aref (i386-dr cpu) 7) (smm-get cpu #x7FC8))
        (dotimes (n 6)
          (let ((at (smm-seg-at n)))
            (declare (type u32 at))
            (i386-seg-set cpu n (logand (smm-get cpu (+ #x7FA8 (* 4 n))) #xFFFF) (smm-get cpu (+ at 8))
                          (smm-get cpu (+ at 4)) (logand (smm-get cpu at) #xF0FF))))
        ;; the CPL back from SS's DPL (Vol. 3C, 25.4.1): CS's selector may not be a protected mode's yet
        (setf (i386-pl cpu) (ldb (byte 2 5) (aref (i386-sattr cpu) +ss+)))
        (setf (i386-ldts cpu) (logand (smm-get cpu #x7FC0) #xFFFF) (i386-ldtb cpu) (smm-get cpu #x7F80)
              (i386-ldtl cpu) (smm-get cpu #x7F7C)
              (i386-trs cpu) (logand (smm-get cpu #x7FC4) #xFFFF) (i386-trb cpu) (smm-get cpu #x7F64)
              (i386-trl cpu) (smm-get cpu #x7F60) (i386-tra cpu) (logand (smm-get cpu #x7F5C) #xF0FF)
              (i386-gdtb cpu) (smm-get cpu #x7F74) (i386-gdtl cpu) (logand (smm-get cpu #x7F70) #xFFFF)
              (i386-idtb cpu) (smm-get cpu #x7F58) (i386-idtl cpu) (logand (smm-get cpu #x7F54) #xFFFF))
        (when (logbitp 17 rev) (setf (i386-smbase cpu) base))
        (when (lm-model-p) (i386-lm-rsm cpu))
        ;; out of SMM last: the map was read from SMRAM
        (setf (i386-smm cpu) 0)
        (i386-tlb-flush cpu)
        (i386-cache-flush)))
  nil)
