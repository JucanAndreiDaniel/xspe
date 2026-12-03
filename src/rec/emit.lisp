;;;; emit.lisp - writing a block's x86-64 code: registers, trampolines, fallbacks.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Run-time code (the static subset): the emitters gen.lisp makes from the
;;;; isel plans call these to place guest registers in host registers, and
;;;; the translator (run.lisp) calls them for the trampolines and for the
;;;; guest instructions that have no plan. Every byte goes through x86-emit
;;;; or x86-emit-mem (src/isa/x86/enc.lisp), from the forms' encodings.
;;;;
;;;; The guest being translated is a context (src/rec/guest.lisp sets it at
;;;; the start of each of its blocks, from its declarations): where its GPRs,
;;;; its FPRs, its pc and npc are in its state struct, how wide they are,
;;;; how many GPRs host registers may hold, and its aliases. A fallback
;;;; takes the guest's one-instruction interpreter entry for the
;;;; instruction (its step address), which takes the state and the word and
;;;; returns true when the block must be left.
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
;;;;
;;;; A linked block (define-rec-guest :chain t) takes a third argument, its host
;;;; thread's chain record (hosts.lisp), and keeps it at [rsp] (sub rsp, 16 after
;;;; the alignment), passing it on in rdx to the block it goes on to.

(in-package :rec)

(defmacro define-rec-context ()
  "the guest context's globals, sized for every guest of the build and set
   by a guest's begin (P-begin, guest.lisp): its translator calls it first,
   and a test that emits without one calls it itself. Until then they hold
   no guest (0: a ctil global's initial value cannot be an offset)"
  (let* ((cs (mapcar (lambda (g) (guest-context (car g))) *rec-regmaps*))
         (gprs (max 1 (reduce #'max (mapcar (lambda (x) (getf x :gprs)) cs))))
         (aliases (max 1 (reduce #'max (mapcar (lambda (x) (length (getf x :aliases))) cs)))))
    (when (> gprs 32)
      (error "a guest of this build holds ~D GPRs in host registers: the dirty mask has 32 bits" gprs))
    `(progn
       (defconstant +rec-gpr-capacity+ ,gprs "the most GPRs a guest of the build holds in host registers")
       (declaim (type (simple-array u8 (,gprs)) *rec-alias* *rec-uses*)
                (type (simple-array u8 (,aliases)) *rec-alias-regs*)
                (type u8 *rec-gprs* *rec-gpr-bytes* *rec-pc-bytes* *rec-nalias*)
                (type u32 *rec-gpr-base* *rec-fpr-base* *rec-pc-at* *rec-npc-at*))
       (defparameter *rec-alias* (make-array ,gprs :element-type '(unsigned-byte 8) :initial-element 255)
         "guest GPR -> its host alias in this block, or 255")
       (defparameter *rec-uses* (make-array ,gprs :element-type '(unsigned-byte 8) :initial-element 0)
         "guest GPR -> uses by the block's native instructions (to choose the hot ones)")
       (defparameter *rec-alias-regs*
         (make-array ,aliases :element-type '(unsigned-byte 8) :initial-element 255)
         "the translated guest's alias registers")
       (defparameter *rec-nalias* 0 "how many it has")
       (defparameter *rec-gprs* 0 "the translated guest's GPRs host registers may hold")
       (defparameter *rec-gpr-bytes* 0 "the size of one of its GPRs")
       (defparameter *rec-gpr-base* 0 "where its GPRs start in its state")
       (defparameter *rec-fpr-base* 0 "where its FPRs start, for a guest that has a file of them (FPR)")
       (defparameter *rec-pc-at* 0 "its pc in its state")
       (defparameter *rec-npc-at* 0 "its npc")
       (defparameter *rec-pc-bytes* 0 "the size of its pc and npc"))))

(define-rec-context)

(declaim (type (simple-array (unsigned-byte 8) (16384)) *rec-code*)
         (type u32 *rec-pos* *rec-dirty* *rec-exit*)
         (type u8 *rec-ntemp*))

(defparameter *rec-code* (make-array 16384 :element-type '(unsigned-byte 8) :initial-element 0)
  "the block being written")
(declaim (type u32 *rec-code-limit*))
(defparameter *rec-code-limit* 16384
  "the bytes of *rec-code* a block may take (its size; a test sets less): a translator ends a block before
   an instruction that might not fit with the block's end and pool (guest.lisp, rec-room-p)")
(defconstant +rec-insn-max-bytes+ 1024
  "the most code one guest instruction may take, its plan's or its interpreter call's (rec_enc and
   rec_spuenc check every emitter under it)")
(defparameter *rec-pos* 0 "the write position in *rec-code*")
(defparameter *rec-exit* 0 "where the block's exit sequence starts")
(defparameter *rec-dirty* 0 "a bit per guest GPR whose alias holds a value not yet stored")
(defparameter *rec-ntemp* 0 "scratch registers taken by the current guest instruction")

(declaim (type u8 *rec-temps-max* *rec-npush*) (type (simple-array u8 (8)) *rec-push*))
(defparameter *rec-temps-max* 0 "the most scratch registers an instruction of the block may take")
(defparameter *rec-push* (make-array 8 :element-type '(unsigned-byte 8) :initial-element 0)
  "the callee-saved registers the block uses, which its trampolines save")
(defparameter *rec-npush* 0)

(defconstant +no-reg+ 255)

(declaim (type u8 *rec-chain*) (type u32 *rec-cell-now*))
(defparameter *rec-chain* 0 "1: the guest's blocks link their normal exits (hosts.lisp)")
(defparameter *rec-cell-now* 0 "the link cell of the block being written")
(declaim (type u32 *rec-native-before*))
(defparameter *rec-native-before* 0
  "of the block's instructions written so far, the native ones (a linked block counts them in the chain record)")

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

(defun rec-x86-at (form reg base disp imm)
  "form FORM with the memory operand [BASE + DISP], BASE a host register"
  (declare (type u32 form) (type u8 reg base) (type (signed-byte 32) disp) (type u64 imm))
  (setq *rec-pos* (x86-emit-mem *rec-code* *rec-pos* form reg base 16 1 disp 0 imm))
  nil)

(defun rec-patch-rel32 (at)
  "the rel32 ending at AT jumps to the current position"
  (declare (type u32 at))
  (let ((d (wrap 32 (- *rec-pos* at))))
    (dotimes (k 4) (setf (aref *rec-code* (- at (- 4 k))) (ldb (byte 8 (* 8 k)) d))))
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

(defun rec-gpr-off (g)
  "the offset of the translated guest's GPR G in its state"
  (declare (type u8 g))
  (+ *rec-gpr-base* (* *rec-gpr-bytes* g)))

(defun rec-fpr-off (f)
  "the offset of the translated guest's FPR F (its double's bits)"
  (declare (type u8 f))
  (+ *rec-fpr-base* (* 8 f)))

(defun rec-pc-off () *rec-pc-at*)
(defun rec-npc-off () *rec-npc-at*)

(defun rec-load-gpr (r g)
  (declare (type u8 r g))
  (rec-x86-ctx (if (= *rec-gpr-bytes* 8) (x86-form-index 'mov.r64.r/m64) (x86-form-index 'mov.r32.r/m32))
               r (rec-gpr-off g)))

(defun rec-store-gpr (g r)
  (declare (type u8 r g))
  (rec-x86-ctx (if (= *rec-gpr-bytes* 8) (x86-form-index 'mov.r/m64.r64) (x86-form-index 'mov.r/m32.r32))
               r (rec-gpr-off g)))

(defun rec-state-in (off width)
  "a temporary loaded with the WIDTH-bit (32 or 64) state slot at OFF"
  (declare (type u32 off) (type u8 width))
  (let ((r (rec-temp)))
    (rec-x86-ctx (if (= width 64) (x86-form-index 'mov.r64.r/m64) (x86-form-index 'mov.r32.r/m32)) r off)
    r))

(declaim (type u8 *rec-npc-set*) (type u64 *rec-insn-pc*))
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
  "the guest's pc or npc at OFF = V, at its width"
  (declare (type u32 off) (type u64 v))
  (if (= *rec-pc-bytes* 8)
      (rec-store-u64 off v)
      (setq *rec-pos* (x86-emit-mem *rec-code* *rec-pos* (x86-form-index 'mov.r/m32.imm32) 0 (rec-reg :context)
                                    16 1 off 0 (wrap 32 v))))
  nil)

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
  (dotimes (g *rec-gprs*) (setf (aref *rec-alias* g) +no-reg+))
  (dotimes (k *rec-nalias*)
    (let ((best *rec-gprs*) (most 1))
      (dotimes (g *rec-gprs*)
        (when (and (> (aref *rec-uses* g) most) (= (aref *rec-alias* g) +no-reg+))
          (setq best g most (aref *rec-uses* g))))
      (when (< best *rec-gprs*)
        (setf (aref *rec-alias* best) (aref *rec-alias-regs* k)))))
  nil)

(defun rec-load-hot ()
  (dotimes (g *rec-gprs*)
    (when (/= (aref *rec-alias* g) +no-reg+)
      (rec-load-gpr (aref *rec-alias* g) g)))
  nil)

(defun rec-flush-dirty ()
  "store the aliases whose guest register was written"
  (dotimes (g *rec-gprs*)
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
    (dotimes (g *rec-gprs*) (when (= (aref *rec-alias* g) r) (setq used t)))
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

(defun rec-emit-pops ()
  "undo the entry's pushes and alignment"
  ;; a linked block's frame holds the chain record's address (rec-emit-prologue)
  (when (= *rec-chain* 1) (rec-x86 (x86-form-index 'add.r/m64.imm8) 0 4 0 16))
  (when (evenp *rec-npush*) (rec-x86 (x86-form-index 'add.r/m64.imm8) 0 4 0 8))
  (dotimes (i *rec-npush*)
    (rec-x86 (x86-form-index 'pop.r64) 0 (aref *rec-push* (- *rec-npush* 1 i)) 0 0))
  nil)

(defun rec-emit-epilogue ()
  ;; a linked block returns the instructions of the blocks the chain ran before it too
  (when (= *rec-chain* 1)
    (rec-x86-at (x86-form-index 'mov.r64.r/m64) 1 4 0 0)                           ; rcx: the chain record
    (rec-x86-at (x86-form-index 'add.r32.r/m32) 0 1 0 0))                          ; eax += its total
  (rec-emit-pops)
  (rec-x86 (x86-form-index 'ret) 0 0 0 0))

(defun rec-emit-link (n)
  "a linked block's normal end, its pc stored: N added to the chain's total and taken from what
   is left; then straight on to the block its cell names when there is one, the guest's pc is
   its and it fits in what is left; else return, with the cell recorded for the run loop"
  (declare (type u32 n))
  (rec-x86-at (x86-form-index 'mov.r64.r/m64) 1 4 0 0)                             ; rcx: the chain record
  (rec-x86-at (x86-form-index 'add.r/m32.imm32) 0 1 0 n)                           ; total += n
  (rec-x86-at (x86-form-index 'sub.r/m32.imm32) 0 1 4 n)                           ; left -= n
  (rec-x86-at (x86-form-index 'add.r/m32.imm32) 0 1 16 *rec-native-before*)        ; its native ones
  (rec-x86 (x86-form-index 'mov.r64.imm64) 0 2 0 (host-code-link-at *rec-cell-now*)) ; rdx: the cell
  (rec-x86-at (x86-form-index 'mov.r64.r/m64) 0 2 0 0)                             ; rax: its entry
  (rec-x86 (x86-form-index 'test.r/m64.r64) 0 0 0 0)
  (rec-x86 (x86-form-index 'je.rel32) 0 0 0 0)
  (let ((none *rec-pos*) (short 0) (other 0))
    (rec-x86-at (x86-form-index 'mov.r32.r/m32) 8 2 16 0)                         ; r8d: its length
    (rec-x86-at (x86-form-index 'cmp.r/m32.r32) 8 1 4 0)                          ; left < length?
    (rec-x86 (x86-form-index 'jb.rel32) 0 0 0 0)
    (setq short *rec-pos*)
    (rec-x86-at (x86-form-index 'mov.r64.r/m64) 8 2 8 0)                          ; r8: its guest pc
    (rec-x86-ctx (if (= *rec-pc-bytes* 8) (x86-form-index 'cmp.r64.r/m64) (x86-form-index 'cmp.r32.r/m32))
                 8 (rec-pc-off))
    (rec-x86 (x86-form-index 'jne.rel32) 0 0 0 0)
    (setq other *rec-pos*)
    ;; the next block's entry takes the state and memory where a call would pass them
    (rec-mov 7 (rec-reg :context))
    (rec-mov 6 (rec-reg :membase))
    (rec-x86-at (x86-form-index 'mov.r64.r/m64) 2 4 0 0)                         ; rdx: the chain record
    (rec-emit-pops)
    (rec-x86 (x86-form-index 'jmp.r/m64) 0 0 0 0)
    (rec-patch-rel32 none)
    (rec-patch-rel32 short)
    (rec-patch-rel32 other)
    (rec-x86-at (x86-form-index 'mov.r/m64.r64) 2 1 8 0)                          ; the cell, for the run loop
    (rec-x86 (x86-form-index 'mov.r32.imm32) 0 0 0 0)                              ; n is in the total
    (rec-emit-jmp *rec-exit*))
  nil)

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
    ;; rdx: this host thread's chain record (host-code-run-chain), kept in the frame
    (when (= *rec-chain* 1)
      (rec-x86 (x86-form-index 'sub.r/m64.imm8) 0 4 0 16)
      (rec-x86-at (x86-form-index 'mov.r/m64.r64) 2 4 0 0))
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
      (if (= *rec-pc-bytes* 8)
          (progn (rec-x86-ctx (x86-form-index 'mov.r64.r/m64) 0 (rec-npc-off))
                 (rec-x86-ctx (x86-form-index 'mov.r/m64.r64) 0 (rec-pc-off)))
          (progn (rec-x86-ctx (x86-form-index 'mov.r32.r/m32) 0 (rec-npc-off))
                 (rec-x86-ctx (x86-form-index 'mov.r/m32.r32) 0 (rec-pc-off))))
      (progn (rec-store-pc (rec-pc-off) pc)
             (rec-store-pc (rec-npc-off) pc)))
  (if (= *rec-chain* 1)
      (rec-emit-link n)
      (progn (rec-x86 (x86-form-index 'mov.r32.imm32) 0 0 0 n)
             (rec-emit-epilogue)))
  ;; the block's 128-bit constants, after its last instruction (vec.lisp)
  (rec-pool-flush))

(defun rec-emit-fallback (pc i insn step)
  "guest instruction I of the block (at PC, the word INSN) through the
   interpreter: the state is made exact, then the guest's step entry for
   INSN (at STEP) runs it; a nonzero result (it branched or raised an
   exception) leaves the block with I + 1 run"
  (declare (type u64 pc step) (type u32 i insn))
  (rec-flush-dirty)
  (rec-store-pc (rec-pc-off) pc)
  ;; SysV: membase and context are caller-saved; two pushes keep rsp aligned
  (rec-x86 (x86-form-index 'push.r64) 0 (rec-reg :membase) 0 0)
  (rec-x86 (x86-form-index 'push.r64) 0 (rec-reg :context) 0 0)
  (rec-mov 7 (rec-reg :context))                                  ; rdi: the state
  (rec-x86 (x86-form-index 'mov.r32.imm32) 0 6 0 insn)             ; esi: the instruction word
  (rec-x86 (x86-form-index 'mov.r64.imm64) 0 0 0 step)
  (rec-x86 (x86-form-index 'call.r/m64) 0 0 0 0)
  (rec-x86 (x86-form-index 'pop.r64) 0 (rec-reg :context) 0 0)
  (rec-x86 (x86-form-index 'pop.r64) 0 (rec-reg :membase) 0 0)
  (rec-x86 (x86-form-index 'test.r/m8.r8) 0 0 0 0)                ; the result is a C bool in al
  (rec-x86 (x86-form-index 'je.rel8) 0 0 0 0)
  (let ((patch (- *rec-pos* 1)))
    (when (= *rec-chain* 1)
      ;; the native instructions before this one, in the chain record
      (rec-x86-at (x86-form-index 'mov.r64.r/m64) 1 4 0 0)
      (rec-x86-at (x86-form-index 'add.r/m32.imm32) 0 1 16 *rec-native-before*))
    (rec-x86 (x86-form-index 'mov.r32.imm32) 0 0 0 (+ i 1))
    (rec-emit-jmp *rec-exit*)
    (setf (aref *rec-code* patch) (- *rec-pos* (+ patch 1))))
  ;; the instruction may have written any guest register
  (rec-load-hot)
  nil)
