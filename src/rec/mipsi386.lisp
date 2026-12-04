;;;; mipsi386.lisp - the VR4300 on IA-32: the emitters, the state, the step entry and the N64's block runs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The glue of the VR4300 (src/isa/mips, an N64 build) on the IA-32 host,
;;;; with its register map (mipsi386m.lisp); the rest of src/rec is
;;;; guest-neutral. The emitters come from the isel's plans
;;;; (src/isel/mipsi386.lisp, VR4300-I386-VARIANTS: a register as two
;;;; 32-bit halves); an instruction with none runs in the interpreter, called
;;;; from the block (emit.lisp, rec-emit-fallback).
;;;;
;;;; Blocks and the delay slot. A block is straight code up to a branch
;;;; with a static target and its delay slot (below, "The branch at a
;;;; block's end"); no block holds another instruction that writes the flow
;;;; of control (JR, JALR, ERET: npc, nnpc, the taken flag, the pc), or
;;;; moves to or from the system coprocessor (MFC0, MTC0), or works on the
;;;; TLB or the caches: REC-OUTSIDE-P, from what each one writes (its
;;;; symexec). The run loop (sys.n64's CPU-STEPS, redefined here) steps
;;;; those itself, and an instruction in a delay slot when it starts there
;;;; (bd), so a block always starts with npc = pc + 4 and nnpc = pc + 8, and
;;;; Count is exact when an MFC0 reads it. A block runs only from KSEG0 or
;;;; KSEG1 code in RDRAM (an address whose physical one the CPU's mapping
;;;; does not change) and marks the 256-byte lines it read (sys.n64's
;;;; *CODE-LINES*): a write to one drops the blocks that may hold it before
;;;; the next block runs (REC-CODE-CHECK).

(in-package :rec)

;;; ---- the emitters, from (vr4300-i386-variants) ------------------------------------------

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun vr4300-writes-names (insn)
    "the symbol names in what INSN writes (its symexec), and in its places"
    (let ((out nil))
      (labels ((walk (x) (cond ((symbolp x) (pushnew (symbol-name x) out :test #'string=))
                               ((consp x) (walk (car x)) (walk (cdr x))))))
        (walk (mips-writes insn)))
      out))

  (defparameter *vr4300-outside-names*
    '("MIPS-NPC" "MIPS-NNPC" "MIPS-JMP" "MIPS-PC" "VR4300-COP0-WRITE" "VR4300-COP0-READ"
      "VR4300-PC-TARGET" "NULLIFY" "VR4300-TLB-WRITE" "VR4300-TLB-PROBE" "VR4300-CACHE-OP")
    "the places and functions whose mention puts an instruction outside the blocks (header)")

  (defun vr4300-outside-p (insn)
    "does VR4300 instruction INSN write the flow of control, or move to or
     from COP0, or work on the TLB or the caches (header)? An exception's
     record (BadVAddr, Cause) and a store (what symexec cannot tell: memory)
     are not: the interpreter runs them in a block, which it leaves on an
     exception (REC-STEP)"
    (intersection (vr4300-writes-names insn) *vr4300-outside-names* :test #'string=)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun vr4300-static-code (e insn)
    "E, an expression of INSN's fields and (mips-npc cpu) (VR4300-BRANCH-INFO),
     as code of the variables INSN (the word) and NPC"
    (let ((x e))
      (loop for (f pos w) in (insn-fields insn)
            do (setq x (subst `(ldb (byte ,w ,pos) insn) f x)))
      (subst 'npc '(isa.mips:mips-npc cpu) x :test #'equal)))

  (defun vr4300-vaddr (insn)
    "the virtual address a load or store INSN accesses (the address its
     VR4300-TRANSLATE effect translates), as code of INSN (the word) and
     CPU; nil for an instruction with no access"
    (let ((e (cdr (find-if (lambda (w) (and (consp (car w)) (eq (caar w) :effect)
                                             (string= (symbol-name (second (car w))) "VR4300-TRANSLATE")))
                           (mips-writes insn)))))
      (when (and (consp e) (not (eq e :unknown)))
        (let ((x (third e)))
          (loop for (f pos w) in (insn-fields insn)
                do (setq x (subst `(aref (isa.mips::mips-gpr cpu) (ldb (byte ,w ,pos) insn)) (list :reg f) x
                                  :test #'equal)
                         x (subst `(ldb (byte ,w ,pos) insn) f x)))
          x))))

  (defun load-defs ()
    "the loads a block runs natively (src/isel/mipsi386.lisp,
     VR4300-I386-LOAD-VARIANTS): REC-LOAD-BITS (the access's bits, 0 none),
     REC-LOAD-ADDR (the address plans: (:keep 0) its low half, (:keep 1)
     the base's guard), REC-LOAD-VALUE (the value plans, the loaded word as
     (:reg 64) and (:reg 96))"
    (let ((defs nil) (bits nil) (addrs nil) (values nil))
      (dolist (row (vr4300-i386-load-variants 'isa.mips::vr4300))
        (destructuring-bind (name n avs vvs) row
          (when (and (some #'variant-fits-p avs) (some #'variant-fits-p vvs))
            (let* ((i (find-insn 'isa.mips::vr4300 name)) (k (insn-index i))
                   (fa (intern (format nil "REC-LOAD-ADDR/~A" (symbol-name name)) :rec))
                   (fv (intern (format nil "REC-LOAD-VALUE/~A" (symbol-name name)) :rec)))
              (push (gen-emitter fa i avs) defs)
              (push (gen-emitter fv i vvs) defs)
              (push `(,k ,n) bits)
              (push `(,k (,fa insn emit)) addrs)
              (push `(,k (,fv insn emit)) values)))))
      `(,@(nreverse defs)
        (defun rec-load-bits (insn)
          (declare (type u32 insn))
          (case (isa.mips::vr4300-decode insn) ,@(nreverse bits) (t 0)))
        (defun rec-load-addr (insn emit)
          (declare (type u32 insn))
          (case (isa.mips::vr4300-decode insn) ,@(nreverse addrs) (t nil)))
        (defun rec-load-value (insn emit)
          (declare (type u32 insn))
          (case (isa.mips::vr4300-decode insn) ,@(nreverse values) (t nil))))))

  (defun vaddr-defs ()
    "REC-VADDR: the 64-bit address a load or store accesses, 1 for another
     instruction (no access is at an odd address and of a word: never
     direct, so the caller tells them apart by REC-PHYS's test)"
    (let ((cases nil))
      (dolist (i (isa-insn-list 'isa.mips::vr4300))
        (let ((v (vr4300-vaddr i)))
          (when v (push `(,(insn-index i) (wrap 64 ,v)) cases))))
      `((defun rec-vaddr (insn cpu)
          (declare (type u32 insn) (type isa.mips::mips cpu))
          (case (isa.mips::vr4300-decode insn) ,@(nreverse cases) (t 1))))))

  (defun branch-defs ()
    "the branches a block holds (src/isel/mipsi386.lisp, VR4300-BRANCH-INFO):
     REC-BRANCH-KIND (0 none, 1 a condition with a plan, 2 always; + 4
     likely), REC-BRANCH-COND (the condition's plan, into nnpc),
     REC-BRANCH-TARGET (the 64-bit target for NPC), REC-BRANCH-LINK-REG and
     REC-BRANCH-LINK (a link's register, 255 for none, and its value)"
    (let ((variants (vr4300-i386-branch-variants 'isa.mips::vr4300))
          (defs nil) (kinds nil) (conds nil) (targets nil) (lregs nil) (lvals nil))
      (dolist (i (isa-insn-list 'isa.mips::vr4300))
        (let ((info (vr4300-branch-info i)) (k (insn-index i)))
          (when info
            (let* ((always (eq (getf info :cond) t))
                   (vs (second (assoc (insn-name i) variants)))
                   (fits (and vs (some #'variant-fits-p vs))))
              (when (or always fits)
                (unless always
                  (let ((fn (intern (format nil "REC-BRANCH-COND/~A" (symbol-name (insn-name i))) :rec)))
                    (push (gen-emitter fn i vs) defs)
                    (push `(,k (,fn insn emit)) conds)))
                (push `(,k ,(+ (if always 2 1) (if (getf info :likely) 4 0))) kinds)
                (push `(,k ,(vr4300-static-code (getf info :target) i)) targets)
                (when (getf info :links)
                  (when (cdr (getf info :links)) (error "~A: more than one link" (insn-name i)))
                  (let ((l (first (getf info :links))))
                    (push `(,k ,(vr4300-static-code (car l) i)) lregs)
                    (push `(,k ,(vr4300-static-code (cdr l) i)) lvals))))))))
      `(,@(nreverse defs)
        (defun rec-branch-kind (insn)
          (declare (type u32 insn))
          (case (isa.mips::vr4300-decode insn) ,@(nreverse kinds) (t 0)))
        (defun rec-branch-cond (insn emit)
          (declare (type u32 insn))
          (case (isa.mips::vr4300-decode insn) ,@(nreverse conds) (t nil)))
        (defun rec-branch-target (insn npc)
          (declare (type u32 insn npc))
          (wrap 64 (case (isa.mips::vr4300-decode insn) ,@(nreverse targets) (t 0))))
        (defun rec-branch-link-reg (insn)
          (declare (type u32 insn))
          (case (isa.mips::vr4300-decode insn) ,@(nreverse lregs) (t 255)))
        (defun rec-branch-link (insn npc)
          (declare (type u32 insn npc))
          (wrap 64 (case (isa.mips::vr4300-decode insn) ,@(nreverse lvals) (t 0))))))))

(defmacro define-vr4300-emitters ()
  (let ((defs nil) (cases nil) (names nil) (outside nil))
    (dolist (i (isa-insn-list 'isa.mips::vr4300))
      (when (vr4300-outside-p i) (push (insn-index i) outside)))
    (dolist (x (vr4300-i386-variants 'isa.mips::vr4300))
      (destructuring-bind (name variants traps) x
        ;; a trap condition is the interpreter's (no plan tests one yet)
        (when (and variants (null traps) (some #'variant-fits-p variants))
          (let ((insn (find-insn 'isa.mips::vr4300 name))
                (fn (intern (format nil "REC-NATIVE/~A" (symbol-name name)) :rec)))
            (unless (member (insn-index insn) outside)
              (push (gen-emitter fn insn variants) defs)
              (push `(,(insn-index insn) (,fn insn emit)) cases)
              (push name names))))))
    `(progn
       ,@(nreverse defs)
       (defun rec-native (insn emit)
         "INSN's native emitter (EMIT: write its code, else count its
          registers) -> t, or nil: no plan or a guard fails"
         (declare (type u32 insn))
         (case (isa.mips::vr4300-decode insn)
           ,@(sort cases #'< :key #'car)
           (t nil)))
       (defun rec-outside-p (insn)
         (declare (type u32 insn))
         (case (isa.mips::vr4300-decode insn) (,outside t) (t nil)))
       ,@(branch-defs)
       ,@(vaddr-defs)
       ,@(load-defs)
       (defun rec-ends-block-p (insn) (declare (type u32 insn) (ignore insn)) nil)
       (defun rec-hook-p (insn) (declare (type u32 insn) (ignore insn)) nil)
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (defun rec-covered-names () ',(reverse names))))))

(define-vr4300-emitters)

;;; ---- the state and the step entry ------------------------------------------------------------

(defun rec-phys (pc)
  "the physical address of PC when it is KSEG0 or KSEG1 code in RDRAM, else
   #xFFFFFFFF. An unaligned PC is not code: its fetch raises an address
   error (the interpreter's), and no block starts there"
  (declare (type u64 pc))
  (let ((p (logand pc #x1FFFFFFF)))
    (if (and (>= pc #x80000000) (< pc #xC0000000) (< p sys.n64::*rdram-size*) (= (logand pc 3) 0))
        p
        #xFFFFFFFF)))

(defun rec-fetch (addr)
  "the instruction word at ADDR (a block's: KSEG0 or KSEG1 code in RDRAM); its page marked"
  (declare (type u64 addr))
  (let ((p (rec-phys addr)))
    (if (= p #xFFFFFFFF)
        0
        (progn (setf (aref sys.n64::*code-lines* (ash p -8)) 1)
               (isa.mips::mips-bus-read32 p)))))

(defun rec-gpr-off (g)
  "the offset of guest GPR half G in the state: 0-31 a register's low word, 32-63 its high word"
  (declare (type u8 g))
  (if (< g 32)
      (+ (slot-offset isa.mips::mips isa.mips::gpr) (* 8 g))
      (+ (slot-offset isa.mips::mips isa.mips::gpr) (* 8 (- g 32)) 4)))

(defun rec-fpr-off (f) (declare (type u8 f)) (+ (slot-offset isa.mips::mips isa.mips::gpr) (* 8 f)))
(defun rec-pc-off () (slot-offset isa.mips::mips isa.mips::pc))
(defun rec-npc-off () (slot-offset isa.mips::mips isa.mips::npc))
(defun rec-nnpc-off () (slot-offset isa.mips::mips isa.mips::nnpc))
;; the one state slot a plan writes: nnpc, where a block keeps its branch's condition
(defmacro rec-state-off (slot)
  (if (string= (symbol-name slot) "NNPC")
      '(rec-nnpc-off)
      (error "the VR4300's plans write no state slot ~S but nnpc" slot)))
(defmacro rec-state-width (slot) (declare (ignore slot)) 32)

;; the translator's hooks (block.lisp): every instruction is a word, one
;; mode (the key is the address), no static state
(defun rec-insn-bytes (insn) (declare (type u32 insn) (ignore insn)) 4)
(defun rec-insn-done (insn fallback) (declare (type u32 insn) (type u8 fallback) (ignore insn fallback)) nil)
(defun rec-block-end-sync (at) (declare (type u64 at) (ignore at)) nil)

;;; The branch at a block's end. A branch or jump whose target is static in
;;; the block (REC-BRANCH-KIND: its address and fields give it) and whose
;;; condition has a plan is the block's last instruction but one; its delay
;;; slot is the last (block.lisp, REC-DELAY-BRANCH-P). The block keeps the
;;; condition, 0 or 1, in the nnpc slot (the plan's write; 1 for a jump)
;;; while the slot runs, then makes the state the interpreter's after the
;;; two steps: pc the target or the address past the slot, npc and nnpc
;;; after it. A likely branch not taken leaves the block before its slot (it
;;; skips it, NULLIFY). A delay slot that the interpreter runs gets the
;;; state after the branch's step first (npc the next pc, jmp the
;;; condition, bd 1), as the step expects in a delay slot.

(declaim (type u8 *rec-br* *rec-br-slot*) (type u32 *rec-br-pc* *rec-br-target*))
(defparameter *rec-br* 0 "1: the block's branch was translated; the next instruction is its slot")
(defparameter *rec-br-slot* 0 "1: the block's delay slot is native")
(defparameter *rec-br-pc* 0 "the block's branch's address")
(defparameter *rec-br-target* 0 "its target")
(declaim (type u64 *rec-branches* *rec-slots-native*))
(defparameter *rec-branches* 0 "branches translated at a block's end")
(defparameter *rec-slots-native* 0 "of their delay slots, native")

(defun rec-block-begin (key)
  (declare (type u64 key) (ignore key))
  (setq *rec-br* 0 *rec-br-slot* 0)
  nil)

(defun rec-delay-branch-p (at insn)
  "is INSN at AT a branch a block holds with its slot: a target that is a
   32-bit address (HLE), no gap (vr4300-pc-target) to refuse"
  (declare (type u64 at) (type u32 insn))
  (and (/= (rec-branch-kind insn) 0)
       (let ((v (rec-branch-target insn (wrap 32 (+ at 4)))))
         (= v (wrap 64 (sext 32 v))))))

(defun rec-count-one (insn)
  (declare (type u32 insn))
  (cond ((/= (rec-branch-kind insn) 0) (rec-branch-cond insn nil) (rec-need-temps 1) t)
        ((/= (rec-load-bits insn) 0) (rec-load-addr insn nil) (rec-load-value insn nil) (rec-need-temps 3) t)
        (t (rec-native insn nil))))

;;; A load from RDRAM. The machine's host map (src/sys/n64/rdram.lisp): a
;;; KSEG0 or KSEG1 address whose physical one is in RDRAM is at the host
;;; address mem + (address AND 1FFFFFFFh), its bytes in the guest's order
;;; (big-endian): ((va AND DFFFFFFFh) - 80000000h) below the RDRAM's size
;;; selects it. The block computes the address and the base's guard
;;; (REC-LOAD-ADDR, plans), tests them and the alignment, loads and swaps
;;; the bytes, and gives the word to the value's plans (REC-LOAD-VALUE);
;;; any other access (a device, a TLB-mapped or misaligned address, an
;;; address not sign-extended) is the interpreter's, called from the block
;;; (REC-STEP), as before.

(defun rec-patch32 (at)
  "the rel32 of the jump whose displacement is at AT: to here"
  (declare (type u32 at))
  (let ((d (wrap 32 (- *rec-pos* (+ at 4)))))
    (dotimes (k 4) (setf (aref *rec-code* (+ at k)) (ldb (byte 8 (* 8 k)) d))))
  nil)

(defun rec-emit-load (at i insn)
  "load INSN at AT, the block's I-th: from RDRAM natively, else through the interpreter"
  (declare (type u64 at) (type u32 i insn))
  ;; base is a displacement, [k1 + base]: the host address's 32 bits as the signed value the encoder takes
  (let ((n (rec-load-bits insn)) (base (sext 32 (host-mem-base))) (p1 0) (p2 0) (p3 0) (pj 0))
    (declare (type u32 n p1 p2 p3 pj) (type (signed-byte 32) base))
    (rec-flush-dirty)
    (setq *rec-reserved* 0)
    (rec-load-addr insn t)
    (let ((k0 (aref *rec-kept* 0)) (k1 (aref *rec-kept* 1)))
      ;; the guard, the alignment, the range
      (rec-x86 (rec-form test.r/m32.r32) k1 k1 0 0)
      (rec-x86 (rec-form je.rel32) 0 0 0 0)
      (setq p1 (- *rec-pos* 4))
      (when (> n 8)
        (rec-x86 (rec-form test.r/m32.imm32) 0 k0 0 (- (ash n -3) 1))
        (rec-x86 (rec-form jne.rel32) 0 0 0 0)
        (setq p2 (- *rec-pos* 4)))
      (rec-mov k1 k0)
      (rec-x86 (rec-form and.r/m32.imm32) 0 k1 0 #xDFFFFFFF)
      (rec-x86 (rec-form sub.r/m32.imm32) 0 k1 0 #x80000000)
      (rec-x86 (rec-form cmp.r/m32.imm32) 0 k1 0 sys.n64::*rdram-size*)
      (rec-x86 (rec-form jae.rel32) 0 0 0 0)
      (setq p3 (- *rec-pos* 4))
      ;; the bytes, big-endian
      (case n
        (8 (rec-emit-m (rec-form movzx.r32.r/m8) k0 k1 (rec-no-index) 1 base 0 0))
        (16 (rec-emit-m (rec-form movzx.r32.r/m16) k0 k1 (rec-no-index) 1 base 0 0)
            (rec-x86 (rec-form bswap.r32) 0 k0 0 0)
            (rec-x86 (rec-form shr.r/m32.imm8) 0 k0 0 16))
        (32 (rec-emit-m (rec-form mov.r32.r/m32) k0 k1 (rec-no-index) 1 base 0 0)
            (rec-x86 (rec-form bswap.r32) 0 k0 0 0))
        (t (rec-emit-m (rec-form mov.r32.r/m32) k0 k1 (rec-no-index) 1 (sext 32 (wrap 32 (+ base 4))) 0 0)
           (rec-x86 (rec-form bswap.r32) 0 k0 0 0)
           (rec-emit-m (rec-form mov.r32.r/m32) k1 k1 (rec-no-index) 1 base 0 0)
           (rec-x86 (rec-form bswap.r32) 0 k1 0 0)))
      ;; the value's plans
      (setf (aref *rec-loaded* 0) k0 (aref *rec-loaded* 1) k1)
      (setq *rec-reserved* 0)
      (rec-reserve k0)
      (when (= n 64) (rec-reserve k1))
      (rec-load-value insn t)
      (setq *rec-reserved* 0)
      (let ((dirty *rec-dirty*))
        (declare (type u64 dirty))
        (rec-x86 (rec-form jmp.rel32) 0 0 0 0)
        (setq pj (- *rec-pos* 4))
        ;; the interpreter's way; after it the aliases are what the state
        ;; holds, so the native way's dirty ones stay right
        (rec-patch32 p1)
        (when (> n 8) (rec-patch32 p2))
        (rec-patch32 p3)
        (rec-emit-fallback at i insn)
        (setq *rec-dirty* dirty))
      (rec-patch32 pj)))
  t)

(defun rec-branch-link-out (insn npc)
  "the branch's link, a static value, to its register's halves"
  (declare (type u32 insn npc))
  (let ((g (rec-branch-link-reg insn)))
    (when (and (/= g 255) (/= g 0))
      (let ((v (rec-branch-link insn npc)))
        (rec-begin-insn)
        (let ((r (rec-temp)))
          (rec-x86 (rec-form mov.r32.imm32) 0 r 0 (wrap 32 v))
          (rec-gpr-out g r)
          (rec-x86 (rec-form mov.r32.imm32) 0 r 0 (wrap 32 (ash v -32)))
          (rec-gpr-out (+ g 32) r)))))
  nil)

(defun rec-branch-next (r)
  "host register R (a scratch one) = the pc after the slot: the condition
   in nnpc selects the target or the address past the slot, branch-free"
  (declare (type u8 r))
  (let ((past (wrap 32 (+ *rec-br-pc* 8))))
    (rec-x86-ctx (rec-form mov.r32.r/m32) r (rec-nnpc-off))
    (rec-x86 (rec-form neg.r/m32) 0 r 0 0)
    (rec-x86 (rec-form and.r/m32.imm32) 0 r 0 (wrap 32 (- *rec-br-target* past)))
    (rec-x86 (rec-form add.r/m32.imm32) 0 r 0 past))
  nil)

(defun rec-emit-branch (at i insn)
  "the block's branch at AT, its I-th instruction"
  (declare (type u64 at) (type u32 i insn))
  (let ((kind (rec-branch-kind insn)) (npc (wrap 32 (+ at 4))))
    (setq *rec-branches* (+ *rec-branches* 1))
    (setq *rec-br* 1 *rec-br-pc* (wrap 32 at) *rec-br-target* (wrap 32 (rec-branch-target insn npc)))
    (if (= (logand kind 3) 2)
        (rec-x86-ctx-imm (rec-form mov.r/m32.imm32) (rec-nnpc-off) 1)
        (rec-branch-cond insn t))
    (rec-branch-link-out insn npc)
    (when (/= (logand kind 4) 0)
      ;; likely, not taken: the slot is skipped; the block ends past it
      (rec-flush-dirty)
      (rec-x86-ctx-imm (rec-form cmp.r/m32.imm8) (rec-nnpc-off) 0)
      (rec-x86 (rec-form jne.rel8) 0 0 0 0)
      (let ((patch (- *rec-pos* 1)) (past (wrap 32 (+ at 8))))
        (rec-store-pc (rec-pc-off) past)
        (rec-npc-sync past)
        (rec-x86 (rec-form mov.r32.imm32) 0 0 0 (+ i 1))
        (rec-emit-jmp *rec-exit*)
        (setf (aref *rec-code* patch) (- *rec-pos* (+ patch 1)))))
    t))

(defun rec-emit-one (at i insn)
  "INSN at AT, the block's I-th: native, or through the interpreter -> true when native"
  (declare (type u64 at) (type u32 i insn))
  (cond
    ((= *rec-br* 1)
     ;; the delay slot
     (setq *rec-br* 2)
     (if (rec-native insn t)
         (progn (setq *rec-br-slot* 1 *rec-slots-native* (+ *rec-slots-native* 1)) t)
         (progn
           ;; the state after the branch's step: npc the next pc, jmp the condition, bd 1
           (rec-x86-ctx (rec-form mov.r32.r/m32) 1 (rec-nnpc-off))
           (rec-x86-ctx (rec-form mov.r/m8.r8) 1 (slot-offset isa.mips::mips isa.mips::jmp))
           (rec-branch-next 0)
           (rec-x86-ctx (rec-form mov.r/m32.r32) 0 (rec-npc-off))
           (rec-x86-ctx-imm (rec-form mov.r/m8.imm8) (slot-offset isa.mips::mips isa.mips::bd) 1)
           (setq *rec-no-sync* 1)
           (rec-emit-fallback at i insn)
           nil)))
    ((/= (rec-branch-kind insn) 0) (rec-emit-branch at i insn))
    ((/= (rec-load-bits insn) 0) (rec-emit-load at i insn))
    ((rec-native insn t) t)
    (t (rec-emit-fallback at i insn) nil)))

(defun rec-block-end-pc (at)
  "after a native delay slot: pc, npc and nnpc from the branch's condition"
  (declare (type u64 at) (ignore at))
  (when (= *rec-br-slot* 1)
    (rec-flush-dirty)
    (rec-branch-next 0)
    (rec-x86-ctx (rec-form mov.r/m32.r32) 0 (rec-pc-off))
    (rec-x86 (rec-form add.r/m32.imm8) 0 0 0 4)
    (rec-x86-ctx (rec-form mov.r/m32.r32) 0 (rec-npc-off))
    (rec-x86 (rec-form add.r/m32.imm8) 0 0 0 4)
    (rec-x86-ctx (rec-form mov.r/m32.r32) 0 (rec-nnpc-off))
    t))

;; the interpreter for one instruction, called from recompiled code: one
;; step at (mips-pc cpu) (pc, npc and nnpc made exact by the block); true
;; when the block must be left (an exception, the instruction went
;; elsewhere than the next one, it wrote translated code, or an interrupt
;; is to be taken: the run loop takes it before the next step). INSN, the
;; word, is decoded again by the step.
(declaim (type u8 *rec-unrun* *rec-step-next*) (type u64 *rec-io-exits*))
(defparameter *rec-unrun* 0 "1: the block left before its last instruction (REC-STEP)")
(defparameter *rec-step-next* 0 "1: the run loop steps the next instruction (one a block left unrun)")
(defparameter *rec-io-exits* 0 "blocks left before a load or store not in RDRAM")

(defun rec-io-p (insn cpu)
  "does INSN, a load or store, access anything but RDRAM through KSEG0 or
   KSEG1 (a device, the cartridge, a TLB-mapped address)? (1 from REC-VADDR:
   no access)"
  (declare (type u32 insn) (type isa.mips::mips cpu))
  (let ((v (rec-vaddr insn cpu)))
    (and (/= v 1)
         (or (/= v (wrap 64 (sext 32 v))) (= (rec-phys (wrap 32 v)) #xFFFFFFFF)))))

(define-entry rec-step "rec_step" (cpu insn)
  (declare (type isa.mips::mips cpu) (type u32 insn))
  (let ((pc (isa.mips::mips-pc cpu)))
    ;; a device access: the block leaves before it, so that the run loop
    ;; brings time, the RSP and the events up to it first and steps it
    (if (rec-io-p insn cpu)
        (progn (setq *rec-unrun* 1 *rec-io-exits* (+ *rec-io-exits* 1))
               t)
        (progn
          (isa.mips::vr4300-step cpu)
          (or (/= (isa.mips::mips-exc cpu) 0) (/= (isa.mips::mips-pc cpu) (wrap 32 (+ pc 4)))
              ;; a store into translated code (the next instruction may be new), or
              ;; one that raised an interrupt the CPU takes before the next
              (/= sys.n64::*code-ndirty* 0) (/= sys.n64::*code-overflow* 0)
              (isa.mips::vr4300-interrupt-p cpu))))))

(defun rec-step-address (insn)
  (declare (type u32 insn) (ignore insn))
  (entry-address rec-step))

;; a block of VR4300 code: uint32_t (*)(mips *cpu, uint8_t *mem) -> the
;; instructions run. A Lisp runs no machine code: the reference interprets
;; the instructions the block was made from, with its exit rules.
(defhost host-code-run ((entry u32) (cpu isa.mips::mips)) u32
  (rec-reference-run entry cpu))

(defun rec-reference-run (entry cpu)
  (let* ((slot (rec-slot (isa.mips::mips-pc cpu))) (len (aref *rec-len* slot)) (n 0))
    (unless (= (aref *rec-entry* slot) entry)
      (error "no block at ~X has entry ~D" (isa.mips::mips-pc cpu) entry))
    (loop
      (when (>= n len) (return n))
      (setq n (+ n 1))
      (when (rec-step cpu 0) (return n)))))

;;; ---- the N64's run loop ------------------------------------------------------------------------

(declaim (type u8 *rec-enabled*))
(defparameter *rec-enabled* 1 "0: the machine interprets, as without src/rec")
(declaim (type u64 *rec-idle* *rec-dropped*))
(defparameter *rec-dropped* 0 "code lines whose blocks were dropped (REC-CODE-CHECK)")
(defparameter *rec-idle* 0 "instructions of self-loops run at once (REC-SELF-LOOP-P)")

(defun rec-code-check ()
  "drop the blocks whose code may have changed (sys.n64's *CODE-DIRTY*): a
   block holds at most +REC-MAX-INSNS+ words, so those that start up to that
   far before a written line, through its end, in KSEG0 and KSEG1; every
   block when the queue overflowed"
  (when (/= sys.n64::*code-overflow* 0)
    (rec-reset)
    (dotimes (i 32768) (setf (aref sys.n64::*code-lines* i) 0))
    (setq sys.n64::*code-overflow* 0 sys.n64::*code-ndirty* 0 *rec-resets* (+ *rec-resets* 1)))
  (dotimes (k sys.n64::*code-ndirty*)
    (let* ((p (ash (aref sys.n64::*code-dirty* k) 8))
           (from (if (> p (* 4 +rec-max-insns+)) (- p (* 4 +rec-max-insns+)) 0)))
      (declare (type u32 p from))
      (loop for a of-type u32 from from below (+ p 256) by 4
            do (rec-drop (logior #x80000000 a))
               (rec-drop (logior #xA0000000 a)))
      (setq *rec-dropped* (+ *rec-dropped* 1))))
  (setq sys.n64::*code-ndirty* 0)
  nil)

;; The self-loop: a branch or jump to its own address (B ., J to itself, or
;; a conditional branch with offset -1: a poll of a register, BEQ v0, r0, .)
;; whose delay slot is the canonical NOP (SLL r0, r0, 0, which writes r0:
;; nothing). Once it is taken, nothing in the loop changes what it reads (its
;; condition's registers; a link is the same value each time): each pair of
;; steps is the same until an interrupt. So the run loop runs an even number
;; of its instructions at once, as many as fit before the next thing the CPU
;; would see (N64-BUDGET): the same instructions, Count and events as
;; stepping them, in one step of the loop. A conditional one is stepped
;; once first (the branch and its slot), and runs at once only when it was
;; taken. A recognition of two words, named here (CLAUDE.md: a pattern only
;; where the description has no rule; [OPTN64] core/hle/unit.s finds
;; unconditional ones); what the words do is the description's, and the
;; branch is one the blocks hold (REC-BRANCH-KIND, its static target).
(defun rec-self-loop (pc)
  "0: the code at PC (KSEG0 or KSEG1 in RDRAM) is no self-loop (above); 1:
   an unconditional one; 2: a conditional one"
  (declare (type u64 pc))
  (let ((p (rec-phys pc)))
    (if (and (/= p #xFFFFFFFF) (< (+ p 4) sys.n64::*rdram-size*) (= (isa.mips::mips-bus-read32 (+ p 4)) 0))
        (let* ((w (isa.mips::mips-bus-read32 p)) (kind (rec-branch-kind w)))
          (if (and (/= kind 0) (= (rec-branch-target w (wrap 32 (+ pc 4))) (wrap 64 (sext 32 pc))))
              (if (= (logand kind 3) 2) 1 2)
              0))
        0)))

(defun rec-step-one (cpu)
  (declare (type isa.mips::mips cpu))
  (isa.mips::vr4300-step cpu)
  (sys.n64::n64-exception cpu)
  1)

;; sys.n64's CPU-STEPS (loop.lisp): a block at the pc when one may run there
;; and fits in the budget, else one step
(defun sys.n64::cpu-steps (cpu cpi)
  (declare (type isa.mips::mips cpu) (type u32 cpi))
  (let ((pc (isa.mips::mips-pc cpu)))
    (progn
      (cond ((or (= *rec-enabled* 0) (/= (isa.mips::mips-bd cpu) 0) (= (rec-phys pc) #xFFFFFFFF)
                 (= *rec-step-next* 1))
             (setq *rec-step-next* 0)
             (rec-step-one cpu))
            ((/= (rec-self-loop pc) 0)
             (let ((b (sys.n64::n64-budget cpu cpi)))
               (cond ((< b 4) (rec-step-one cpu))
                     ((= (rec-self-loop pc) 1)
                      (let ((n (logand b #xFFFFFFFE))) (setq *rec-idle* (+ *rec-idle* n)) n))
                     (t
                      ;; the branch: taken, then its slot, then the rest at once
                      (rec-step-one cpu)
                      (if (or (= (isa.mips::mips-jmp cpu) 0) (/= (isa.mips::mips-pc cpu) (wrap 32 (+ pc 4))))
                          1
                          (progn
                            (rec-step-one cpu)
                            (if (/= (isa.mips::mips-pc cpu) pc)
                                2
                                (let ((n (logand (- b 2) #xFFFFFFFE)))
                                  (setq *rec-idle* (+ *rec-idle* n))
                                  (+ n 2)))))))))
            (t (rec-run-blocks cpu (sys.n64::n64-budget cpu cpi)))))))

;; Blocks one after the other, in one step of the run loop: as long as the
;; next block fits in what is left of BUDGET (nothing the CPU would see
;; happens before its end: N64-BUDGET) and the last one left nothing for
;; the loop to do: no exception, no interrupt to take, no instruction to
;; step (a device access, a delay slot, code outside RDRAM, a self-loop).
;; The RSP then runs after them all (as after one block, loop.lisp): what
;; the CPU sees of it comes through the devices, and each device access
;; first returns to the loop.
(defun rec-run-blocks (cpu budget)
  "run blocks from the pc (above) -> the instructions run (one stepped
   when no block fits)"
  (declare (type isa.mips::mips cpu) (type u32 budget))
  (let ((total 0) (go t))
    (declare (type u32 total))
    (loop
      (unless go (return))
      (setq go nil)
      (rec-code-check)
      (let* ((pc (isa.mips::mips-pc cpu)) (slot (rec-lookup pc)) (len (aref *rec-len* slot)))
        (when (and (> len 0) (<= len (- budget total)))
          (let ((n (progn (setq *rec-entered* (+ *rec-entered* 1))
                          (host-code-run (aref *rec-entry* slot) cpu))))
            (declare (type u32 n))
            (when (= *rec-unrun* 1)
              ;; it left before its last instruction, a device access
              (setq *rec-unrun* 0 n (- n 1) *rec-step-next* 1))
            (rec-count-run slot n)
            (setq total (+ total n))
            (if (/= (isa.mips::mips-exc cpu) 0)
                (sys.n64::n64-exception cpu)
                (let ((at (isa.mips::mips-pc cpu)))
                  (setq go (and (= *rec-step-next* 0) (= (isa.mips::mips-bd cpu) 0)
                                (/= (rec-phys at) #xFFFFFFFF) (= (rec-self-loop at) 0)
                                (not (isa.mips::vr4300-interrupt-p cpu))))))))))
    (if (= total 0)
        (progn (setq *rec-step-next* 0) (rec-step-one cpu))
        total)))

(defun rec-summary ()
  "the recompiler's counts, after the run's summary"
  (host-write-string "rec: blocks ") (host-write-udec *rec-blocks*)
  (host-write-string " (") (host-write-udec *rec-native*) (host-write-string " native, ")
  (host-write-udec *rec-fallback*) (host-write-string " interpreter calls), resets ") (host-write-udec *rec-resets*)
  (host-write-string ", lines dropped ") (host-write-udec *rec-dropped*)
  (host-write-string ", branches ") (host-write-udec *rec-branches*)
  (host-write-string " (native slots ") (host-write-udec *rec-slots-native*) (host-write-string ")")
  (host-write-string ", device exits ") (host-write-udec *rec-io-exits*)
  (host-write-string "; ran ") (host-write-udec *rec-entered*) (host-write-string " blocks, ")
  (host-write-udec *rec-ran*) (host-write-string " instructions (") (host-write-udec *rec-ran-native*)
  (host-write-string " native), self-loops ") (host-write-udec *rec-idle*)
  (host-write-string ", stepped ") (host-write-udec (- sys.n64::*insns* (+ *rec-ran* *rec-idle*)))
  (host-newline)
  nil)
