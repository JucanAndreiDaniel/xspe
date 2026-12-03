;;;; emit.lisp - writing a block's x86-64 code: registers, trampolines, fallbacks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Run-time code (the static subset): the emitters gen.lisp makes from the
;;;; isel plans call these to place guest registers in host registers, and
;;;; the translator (run.lisp) calls them for the trampolines and for the
;;;; guest instructions that have no plan. Every byte goes through x86-emit
;;;; or x86-emit-mem (src/isa/x86/enc.lisp), from the forms' encodings.
;;;;
;;;; What the guest provides (its pair glue, ppcx86.lisp): (rec-gpr-off g), (rec-pc-off),
;;;; (rec-npc-off): offsets in its state struct; (rec-step-address insn): its
;;;; one-instruction interpreter entry for the instruction word INSN, which
;;;; takes the state and the word and returns true when the block must be
;;;; left.
;;;;
;;;; A block is a function uint32_t block(state *cpu, uint8_t *mem):
;;;;
;;;;   exit:   add rsp, 8; pop r15 ... pop rbx; ret     <- early exits jump here
;;;;   entry:  push rbx ... push r15; sub rsp, 8        (the SysV callee-saved
;;;;           mov context, rdi; mov membase, rsi        ones it uses; rsp
;;;;                                                     16-aligned)
;;;;           mov alias, [context + gpr]  (each hot guest GPR)
;;;;           ... one guest instruction after the other ...
;;;;           mov [context + gpr], alias  (each one written)
;;;;           pc = npc = the next guest address; eax = instructions run
;;;;           add rsp, 8; pop ...; ret

(in-package :rec)

(declaim (type (simple-array (unsigned-byte 8) (16384)) *rec-code*)
         (type u32 *rec-pos* *rec-dirty* *rec-exit*)
         (type u8 *rec-ntemp*)
         (type (simple-array u8 (32)) *rec-alias* *rec-uses*))

(defparameter *rec-code* (make-array 16384 :element-type '(unsigned-byte 8) :initial-element 0)
  "the block being written")
(defparameter *rec-pos* 0 "the write position in *rec-code*")
(defparameter *rec-exit* 0 "where the block's exit sequence starts")
(defparameter *rec-alias* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 255)
  "guest GPR -> its host alias in this block, or 255")
(defparameter *rec-uses* (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0)
  "guest GPR -> uses by the block's native instructions (to choose the hot ones)")
(defparameter *rec-dirty* 0 "a bit per guest GPR whose alias holds a value not yet stored")
(defparameter *rec-ntemp* 0 "scratch registers taken by the current guest instruction")

(declaim (type u8 *rec-temps-max* *rec-npush*) (type (simple-array u8 (8)) *rec-push*))
(defparameter *rec-temps-max* 0 "the most scratch registers an instruction of the block may take")
(defparameter *rec-push* (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0)
  "the callee-saved registers the block uses, which its trampolines save")
(defparameter *rec-npush* 0)

(defconstant +no-reg+ 255)

;;; ---- bytes ------------------------------------------------------------------------------------

(defun rec-x86 (form reg rm vvvv imm)
  "form FORM with register operands"
  (declare (type u32 form) (type u8 reg rm vvvv) (type u64 imm))
  (setq *rec-pos* (x86-emit *rec-code* *rec-pos* form reg rm vvvv imm))
  nil)

(defun rec-x86-ctx (form reg disp)
  "form FORM with the memory operand [context + DISP]"
  (declare (type u32 form disp) (type u8 reg))
  (setq *rec-pos* (x86-emit-mem *rec-code* *rec-pos* form reg (rec-reg :context) 16 1 disp 0 0))
  nil)

(defun rec-x86-mem (form reg addr vvvv imm)
  "form FORM with the memory operand [membase + ADDR]: guest memory at the
   32-bit guest address in register ADDR"
  (declare (type u32 form) (type u8 reg addr vvvv) (type u64 imm))
  (setq *rec-pos* (x86-emit-mem *rec-code* *rec-pos* form reg (rec-reg :membase) addr 1 0 vvvv imm))
  nil)

(defun rec-mov (dst src)
  (declare (type u8 dst src))
  (unless (= dst src)
    (rec-x86 (x86-form-index 'mov.r/m64.r64) src dst 0 0)))

(defun rec-x86-ctx-imm (form disp imm)
  "form FORM with the memory operand [context + DISP] and the immediate IMM"
  (declare (type u32 form disp) (type u64 imm))
  (setq *rec-pos* (x86-emit-mem *rec-code* *rec-pos* form 0 (rec-reg :context) 16 1 disp 0 imm))
  nil)

;; a guest GPR narrower than 64 bits (rec-gpr-bits) is held zero-extended:
;; MOV r32, r/m32 clears the high half
(defun rec-load-gpr (r g)
  (declare (type u8 r g))
  (rec-x86-ctx (if (= (rec-gpr-bits) 64) (x86-form-index 'mov.r64.r/m64) (x86-form-index 'mov.r32.r/m32))
               r (rec-gpr-off g)))

(defun rec-store-gpr (g r)
  (declare (type u8 r g))
  (rec-x86-ctx (if (= (rec-gpr-bits) 64) (x86-form-index 'mov.r/m64.r64) (x86-form-index 'mov.r/m32.r32))
               r (rec-gpr-off g)))

(defun rec-state-in (off width)
  "a temporary loaded with the WIDTH-bit (32 or 64) state slot at OFF"
  (declare (type u32 off) (type u8 width))
  (let ((r (rec-temp)))
    (rec-x86-ctx (if (= width 64) (x86-form-index 'mov.r64.r/m64) (x86-form-index 'mov.r32.r/m32)) r off)
    r))

(declaim (type u8 *rec-npc-set* *rec-writes-npc*) (type u64 *rec-insn-pc*))
(defparameter *rec-writes-npc* 0
  "1: the variant an emitter's count pass chose writes npc (a branch: its
   block ends there)")
(defparameter *rec-npc-set* 0 "1: an instruction of the block set npc natively")
(defparameter *rec-insn-pc* 0 "the guest address of the instruction being translated")

(defun rec-state-out (off width r)
  "the WIDTH-bit (32 or 64) state slot at OFF = register R"
  (declare (type u32 off) (type u8 width r))
  (rec-x86-ctx (if (= width 64) (x86-form-index 'mov.r/m64.r64) (x86-form-index 'mov.r/m32.r32)) r off)
  (when (= off (rec-npc-off)) (setq *rec-npc-set* 1))
  nil)

(defun rec-store-u64 (off v)
  "[context + OFF] = V, through rax"
  (declare (type u32 off) (type u64 v))
  (rec-x86 (x86-form-index 'mov.r64.imm64) 0 0 0 v)
  (rec-x86-ctx (x86-form-index 'mov.r/m64.r64) 0 off))

(defun rec-store-pc (off v)
  "the guest's pc or npc at [context + OFF] = V (rec-pc-bits wide)"
  (declare (type u32 off) (type u64 v))
  (if (= (rec-pc-bits) 64)
      (rec-store-u64 off v)
      (rec-x86-ctx-imm (x86-form-index 'mov.r/m32.imm32) off (wrap 32 v))))

(defun rec-state-field-out (off pos width r bit)
  "the WIDTH-bit field at POS of the 32-bit state slot at OFF = register R
   (BIT 1: R holds 0 or 1 already, a SETcc's); the other bits kept. R is a
   plan's result: a temporary is shifted in place, an alias copied first"
  (declare (type u32 off) (type u8 pos width r bit))
  (let ((v r) (mask (wrap 32 (ash (- (ash 1 width) 1) pos))))
    (declare (type u8 v) (type u64 mask))
    (unless (rec-temp-p r)
      (setq v (rec-temp))
      (rec-mov v r))
    (when (and (= bit 0) (< width 32))
      (rec-x86 (x86-form-index 'and.r/m32.imm32) 0 v 0 (- (ash 1 width) 1)))
    (when (> pos 0) (rec-x86 (x86-form-index 'shl.r/m32.imm8) 0 v 0 pos))
    (rec-x86-ctx-imm (x86-form-index 'and.r/m32.imm32) off (wrap 32 (lognot mask)))
    (rec-x86-ctx (x86-form-index 'or.r/m32.r32) v off)
    nil))

;;; ---- guest registers in host registers ----------------------------------------------------------

(declaim (type u32 *rec-tfree*))
(defparameter *rec-tfree* 0 "a bit per scratch register (by its index in *rec-scratch*) that is free")

(defun rec-begin-insn ()
  (setq *rec-ntemp* 0 *rec-tfree* (- (ash 1 +rec-nscratch+) 1))
  nil)

(defun rec-temp ()
  "a scratch register for the current guest instruction: the free one
   first in *rec-scratch*. A plan's temporaries are freed by the form that
   reads them (rec-temp-free), so an instruction never takes more than the
   most it holds at once (gen.lisp's plan-temps), counted from the first"
  (let ((i 0))
    (declare (type u8 i))
    (loop (when (or (logbitp i *rec-tfree*) (>= i +rec-nscratch+)) (return)) (setq i (+ i 1)))
    (setq *rec-tfree* (logand *rec-tfree* (lognot (ash 1 i))))
    (when (>= i *rec-ntemp*) (setq *rec-ntemp* (+ i 1)))
    (aref *rec-scratch* i)))

(defun rec-temp-free (r keep)
  "register R, read by a form whose result is KEEP, holds nothing now: a
   temporary is free again (an alias or the result itself stays)"
  (declare (type u8 r keep))
  (when (and (/= r keep) (rec-temp-p r))
    (dotimes (i +rec-nscratch+)
      (when (= (aref *rec-scratch* i) r)
        (setq *rec-tfree* (logior *rec-tfree* (ash 1 i))))))
  nil)

(defun rec-taken-p (r)
  "does the current guest instruction hold scratch register R as a temporary?"
  (declare (type u8 r))
  (let ((taken 0))
    (declare (type u8 taken))
    (dotimes (i +rec-nscratch+)
      (when (and (= (aref *rec-scratch* i) r) (not (logbitp i *rec-tfree*)))
        (setq taken 1)))
    (= taken 1)))

(defun rec-temp-avoiding (x y)
  "a scratch register other than X and Y for the current guest instruction,
   as REC-TEMP takes one (the plan counts the two it passes over: gen.lisp's
   plan-temps)"
  (declare (type u8 x y))
  (let ((i 0))
    (declare (type u8 i))
    (loop (when (or (>= i +rec-nscratch+)
                    (and (logbitp i *rec-tfree*) (/= (aref *rec-scratch* i) x) (/= (aref *rec-scratch* i) y)))
            (return))
          (setq i (+ i 1)))
    (setq *rec-tfree* (logand *rec-tfree* (lognot (ash 1 i))))
    (when (>= i *rec-ntemp*) (setq *rec-ntemp* (+ i 1)))
    (aref *rec-scratch* i)))

(defun rec-mul-high (form want a b hi)
  "FORM, a one-operand multiply (MUL or IMUL r/m64: rdx:rax <- rax * r/m),
   of the registers A and B (the product is the same either way round),
   and -> a register holding its high half (HI 1: rdx) or its low (rax):
   WANT when it is neither of them, else a temporary. Temporaries the
   instruction holds in RAX and RDX, other than A and B, keep their values
   (push and pop around it)"
  (declare (type u32 form) (type u8 want a b hi))
  (let ((save-ax (and (rec-taken-p 0) (/= a 0) (/= b 0)))
        (save-dx (and (rec-taken-p 2) (/= a 2) (/= b 2)))
        (m 0) (r 0))
    (declare (type u8 m r))
    (when save-ax (rec-x86 (x86-form-index 'push.r64) 0 0 0 0))
    (when save-dx (rec-x86 (x86-form-index 'push.r64) 0 2 0 0))
    (cond ((= b 0) (setq m a))
          ((= a 0) (setq m b))
          (t (rec-mov 0 a) (setq m b)))
    (rec-x86 form 0 m 0 0)
    (setq r (if (and (/= want +no-reg+) (/= want 0) (/= want 2)) want (rec-temp-avoiding 0 2)))
    (rec-mov r (if (= hi 1) 2 0))
    (when save-dx (rec-x86 (x86-form-index 'pop.r64) 0 2 0 0))
    (when save-ax (rec-x86 (x86-form-index 'pop.r64) 0 0 0 0))
    r))

(defun rec-temp-p (r)
  (declare (type u8 r))
  (and (< r 16) (logbitp r +rec-scratch-mask+)))

(defun rec-count (g)
  "count a use of guest GPR G (the translator's first pass)"
  (declare (type u8 g))
  (when (< (aref *rec-uses* g) 255)
    (setf (aref *rec-uses* g) (+ (aref *rec-uses* g) 1)))
  nil)

(defun rec-need-temps (n)
  "an instruction of the block may take N scratch registers (the first pass)"
  (declare (type u8 n))
  (when (> n *rec-temps-max*) (setq *rec-temps-max* (min n +rec-nscratch+)))
  nil)

(defun rec-gpr-in (g)
  "a host register holding guest GPR G: its alias, or a temporary loaded from the state"
  (declare (type u8 g))
  (let ((a (aref *rec-alias* g)))
    (if (/= a +no-reg+)
        a
        (let ((r (rec-temp)))
          (rec-load-gpr r g)
          r))))

(defun rec-const-in (v)
  "a temporary holding the constant V"
  (declare (type u64 v))
  (let ((r (rec-temp)))
    (rec-x86 (x86-form-index 'mov.r64.imm64) 0 r 0 v)
    r))

(defun rec-gpr-want (g)
  "where the result for guest GPR G is best computed: its alias, or +no-reg+"
  (declare (type u8 g))
  (aref *rec-alias* g))

(defun rec-dest (want rwin o1 o2)
  "the register a form writes its result to. WANT: the preferred one
   (+no-reg+: any); RWIN: the register of the input the form reads as its
   destination (two-address forms; +no-reg+ for a form that only writes it);
   O1, O2: its other register inputs. A two-address form gets its first
   input copied into the result first, so the result may not be another
   input's register"
  (declare (type u8 want rwin o1 o2))
  (let ((r (cond ((and (/= want +no-reg+)
                       (or (= rwin +no-reg+) (= rwin want) (and (/= o1 want) (/= o2 want))))
                  want)
                 ((and (/= rwin +no-reg+) (rec-temp-p rwin) (/= rwin o1) (/= rwin o2)) rwin)
                 (t (rec-temp)))))
    (when (/= rwin +no-reg+) (rec-mov r rwin))
    r))

(defun rec-dest-cmov (want dest a b src)
  "the register CMOVcc writes: DEST copied in first (a move keeps the
   flags), so it may not be A, B (the producer's) or SRC; WANT preferred"
  (declare (type u8 want dest a b src))
  (let ((r (cond ((and (/= want +no-reg+) (or (= want dest) (and (/= want a) (/= want b) (/= want src))))
                  want)
                 ((and (rec-temp-p dest) (/= dest a) (/= dest b) (/= dest src)) dest)
                 (t (rec-temp)))))
    (rec-mov r dest)
    r))

(defun rec-gpr-out (g r)
  "guest GPR G = host register R"
  (declare (type u8 g r))
  (let ((a (aref *rec-alias* g)))
    (if (/= a +no-reg+)
        (progn (rec-mov a r)
               (setq *rec-dirty* (logior *rec-dirty* (ash 1 g))))
        (rec-store-gpr g r))
    nil))

;;; ---- hot registers ---------------------------------------------------------------------------------

(defun rec-choose-hot ()
  "give the most used guest GPRs (two uses at least) the alias registers"
  (dotimes (g 32) (setf (aref *rec-alias* g) +no-reg+))
  (dotimes (k +rec-nalias+)
    (let ((best 32) (most 1))
      (dotimes (g 32)
        (when (and (> (aref *rec-uses* g) most) (= (aref *rec-alias* g) +no-reg+))
          (setq best g most (aref *rec-uses* g))))
      (when (< best 32)
        (setf (aref *rec-alias* best) (aref *rec-alias-regs* k)))))
  nil)

(defun rec-load-hot ()
  (dotimes (g 32)
    (when (/= (aref *rec-alias* g) +no-reg+)
      (rec-load-gpr (aref *rec-alias* g) g)))
  nil)

(defun rec-flush-dirty ()
  "store the aliases whose guest register was written"
  (dotimes (g 32)
    (when (logbitp g *rec-dirty*)
      (rec-store-gpr g (aref *rec-alias* g))))
  (setq *rec-dirty* 0)
  nil)

;;; ---- trampolines ---------------------------------------------------------------------------------------

(defun rec-reg-used-p (r)
  "does the block use host register R: an alias given out, or a scratch
   register within the most any of its instructions takes"
  (declare (type u8 r))
  (let ((used nil))
    (dotimes (g 32) (when (= (aref *rec-alias* g) r) (setq used t)))
    (dotimes (i *rec-temps-max*) (when (= (aref *rec-scratch* i) r) (setq used t)))
    used))

(defun rec-choose-saved ()
  "the callee-saved registers the block's trampolines save: those it uses"
  (setq *rec-npush* 0)
  (dotimes (i (length *rec-saved*))
    (when (rec-reg-used-p (aref *rec-saved* i))
      (setf (aref *rec-push* *rec-npush*) (aref *rec-saved* i))
      (setq *rec-npush* (+ *rec-npush* 1))))
  nil)

(defun rec-emit-epilogue ()
  (when (evenp *rec-npush*) (rec-x86 (x86-form-index 'add.r/m64.imm8) 0 4 0 8))
  (dotimes (i *rec-npush*)
    (rec-x86 (x86-form-index 'pop.r64) 0 (aref *rec-push* (- *rec-npush* 1 i)) 0 0))
  (rec-x86 (x86-form-index 'ret) 0 0 0 0))

(defun rec-emit-prologue ()
  "-> the entry offset. The exit sequence comes first, so that early exits
   jump back to a known place"
  (setq *rec-pos* 0 *rec-dirty* 0 *rec-exit* 0 *rec-npc-set* 0)
  (rec-choose-saved)
  (rec-emit-epilogue)
  (let ((entry *rec-pos*))
    (dotimes (i *rec-npush*)
      (rec-x86 (x86-form-index 'push.r64) 0 (aref *rec-push* i) 0 0))
    ;; rsp 16-aligned: the call pushed 8 bytes
    (when (evenp *rec-npush*) (rec-x86 (x86-form-index 'sub.r/m64.imm8) 0 4 0 8))
    (rec-mov (rec-reg :context) 7)                                 ; rdi: the state
    (rec-mov (rec-reg :membase) 6)                                 ; rsi: guest memory
    (rec-load-hot)
    entry))

(defun rec-emit-jmp (target)
  "jmp rel32 to TARGET in the block"
  (declare (type u32 target))
  (rec-x86 (x86-form-index 'jmp.rel32) 0 0 0 (wrap 32 (- target (+ *rec-pos* 5)))))

(defun rec-emit-end (pc n)
  "the block's normal end: store what was written, pc = npc = PC, N run;
   after a native branch (it set npc), pc = npc"
  (declare (type u64 pc) (type u32 n))
  (rec-flush-dirty)
  (if (= *rec-npc-set* 1)
      (if (= (rec-pc-bits) 64)
          (progn (rec-x86-ctx (x86-form-index 'mov.r64.r/m64) 0 (rec-npc-off))
                 (rec-x86-ctx (x86-form-index 'mov.r/m64.r64) 0 (rec-pc-off)))
          (progn (rec-x86-ctx (x86-form-index 'mov.r32.r/m32) 0 (rec-npc-off))
                 (rec-x86-ctx (x86-form-index 'mov.r/m32.r32) 0 (rec-pc-off))))
      (progn (rec-store-pc (rec-pc-off) pc)
             (rec-store-pc (rec-npc-off) pc)))
  (rec-x86 (x86-form-index 'mov.r32.imm32) 0 0 0 n)
  (rec-emit-epilogue)
  ;; the block's 128-bit constants, after its last instruction (vec.lisp)
  (rec-pool-flush))

(defun rec-emit-fallback (pc i insn)
  "guest instruction I of the block (at PC, the word INSN) through the
   interpreter: the state is made exact, then the guest's step entry for
   INSN runs it; a nonzero result (it branched or raised an exception)
   leaves the block with I + 1 run"
  (declare (type u64 pc) (type u32 i insn))
  (rec-flush-dirty)
  (rec-store-pc (rec-pc-off) pc)
  ;; SysV: membase and context are caller-saved; two pushes keep rsp aligned
  (rec-x86 (x86-form-index 'push.r64) 0 (rec-reg :membase) 0 0)
  (rec-x86 (x86-form-index 'push.r64) 0 (rec-reg :context) 0 0)
  (rec-mov 7 (rec-reg :context))                                  ; rdi: the state
  (rec-x86 (x86-form-index 'mov.r32.imm32) 0 6 0 insn)             ; esi: the instruction word
  (rec-x86 (x86-form-index 'mov.r64.imm64) 0 0 0 (rec-step-address insn))
  (rec-x86 (x86-form-index 'call.r/m64) 0 0 0 0)
  (rec-x86 (x86-form-index 'pop.r64) 0 (rec-reg :context) 0 0)
  (rec-x86 (x86-form-index 'pop.r64) 0 (rec-reg :membase) 0 0)
  (rec-x86 (x86-form-index 'test.r/m8.r8) 0 0 0 0)                ; the result is a C bool in al
  (rec-x86 (x86-form-index 'je.rel8) 0 0 0 0)
  (let ((patch (- *rec-pos* 1)))
    (rec-x86 (x86-form-index 'mov.r32.imm32) 0 0 0 (+ i 1))
    (rec-emit-jmp *rec-exit*)
    (setf (aref *rec-code* patch) (- *rec-pos* (+ patch 1))))
  ;; the instruction may have written any guest register
  (rec-load-hot)
  nil)
