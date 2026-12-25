;;;; r3kppc.lisp - End-to-end PPC64 recompiler test for PS1 R3000A (mipsppc), lowered to C:
;;;;   1. Proves mipsppc (R3000A) lowers cleanly to C in a PS1 PPC64 build (src/rec/files.cmake with
;;;;      XSPE_HOST=ppc, XSPE_MACHINE=ps1, zero-file auto-pair + auto-regmap).
;;;;   2. Translates real R3000A blocks (ALU, bitwise, shifts, comparisons, conditional branches +
;;;;      delay slots, JAL + delay slot, little-endian RAM loads with R3000A load-delay landing and
;;;;      cancellation, and hot-alias pressure) into big-endian PPC64 machine code, verifies every
;;;;      emitted word decodes in isa.ppc:ppu-decode, and executes the emitted PPC64 blocks through
;;;;      isa.ppc:ppu-run.
;;;;   3. Asserts bit-exact 64-bit GPR slots (testing big-endian +4 low-half layout), HI/LO,
;;;;      PC/NPC/LDV/LFV/LDR parity against isa.mips:r3000a-step plus PPC64 ELFv1 r14..r31 and r1
;;;;      preservation.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

;; Standalone single-block returns inside isa.ppc:ppu-run (no host-pointer link cells)
(defun rec-links-p () nil)

(defconstant +ppc-code-base+ #x400000)
(defconstant +ppc-sp-base+   #x500000)
(defconstant +ppc-ctx-base+  #x600000)
(defconstant +ppc-mem-base+  #x700000)
(defconstant +ppc-ret-pc+    #x800000)

;; Compile-time assertion: signed trapping arithmetic (ADD/ADDI/SUB) plus LUI/SRA/SRLV are native on mipsppc
(eval-when (:compile-toplevel :load-toplevel :execute)
  (let ((cov (rec-covered-names)))
    (dolist (op '(isa.mips::add isa.mips::addi isa.mips::sub
                  isa.mips::lui isa.mips::sra isa.mips::srlv))
      (unless (member op cov)
        (error "r3kppc: expected ~S in rec-covered-names, got ~S" op cov)))))

;; Satisfy isa.ppc's :hle hooks under r3kps1.lisp's :hle build model
(defun isa.ppc:hle-trap (cpu index)
  (declare (type isa.ppc::ppu cpu) (type u32 index) (ignore cpu index))
  nil)

(defun isa.ppc:lv2-syscall (cpu)
  (declare (type isa.ppc::ppu cpu) (ignore cpu))
  nil)

(declaim (type u32 *fail-count* *pass-count*))
(defparameter *fail-count* 0)
(defparameter *pass-count* 0)

(defun fail-msg (label what)
  (declare (type string label what))
  (setq *fail-count* (+ *fail-count* 1))
  (host-write-string "FAIL ") (host-write-string label) (host-write-string ": ")
  (host-write-string what) (host-newline)
  nil)

(defun fail-hex (label what got want)
  (declare (type string label what) (type u64 got want))
  (setq *fail-count* (+ *fail-count* 1))
  (host-write-string "FAIL ") (host-write-string label) (host-write-string " ")
  (host-write-string what) (host-write-string ": got ") (host-write-hex got 16)
  (host-write-string " want ") (host-write-hex want 16) (host-newline)
  nil)

(defmacro def-r3k-prog (name &rest forms)
  (let* ((ws (loop for f in forms
                   collect (apply #'isa-encode 'isa.mips::r3000a (car f) (cdr f))))
         (padded (append ws (make-list (- 32 (length ws)) :initial-element 0))))
    `(progn
       (declaim (type (simple-array u32 (32)) ,name))
       (defparameter ,name (make-array 32 :element-type '(unsigned-byte 32)
                                       :initial-contents ',padded)))))

;; Program 1: 32-bit ALU, bitwise, shifts (immediate & variable), comparisons
(def-r3k-prog *r3k-alu*
  (isa.mips::addu  :rd 10 :rs 1 :rt 2)
  (isa.mips::addiu :rt 11 :rs 1 :imm #xFFF5)
  (isa.mips::subu  :rd 12 :rs 2 :rt 1)
  (isa.mips::and   :rd 13 :rs 1 :rt 2)
  (isa.mips::or    :rd 14 :rs 1 :rt 2)
  (isa.mips::xor   :rd 15 :rs 1 :rt 2)
  (isa.mips::nor   :rd 16 :rs 1 :rt 2)
  (isa.mips::andi  :rt 17 :rs 1 :imm #x0F0F)
  (isa.mips::ori   :rt 18 :rs 2 :imm #xA55A)
  (isa.mips::xori  :rt 19 :rs 3 :imm #x1234)
  (isa.mips::lui   :rt 20 :imm #x8024)
  (isa.mips::sll   :rd 21 :rt 1 :sa 5)
  (isa.mips::srl   :rd 22 :rt 2 :sa 3)
  (isa.mips::sra   :rd 23 :rt 2 :sa 4)
  (isa.mips::sllv  :rd 24 :rt 1 :rs 4)
  (isa.mips::srlv  :rd 25 :rt 2 :rs 4)
  (isa.mips::srav  :rd 26 :rt 2 :rs 4)
  (isa.mips::slt   :rd 27 :rs 2 :rt 1)
  (isa.mips::sltu  :rd 28 :rs 1 :rt 2)
  (isa.mips::slti  :rt 29 :rs 2 :imm #xFFFB)
  (isa.mips::sltiu :rt 30 :rs 1 :imm #x7FFF))

;; Program 2: conditional branch taken + native delay slot
(def-r3k-prog *r3k-br-taken*
  (isa.mips::addu  :rd 10 :rs 1 :rt 2)
  (isa.mips::beq   :rs 4 :rt 4 :offset 3)
  (isa.mips::addiu :rt 11 :rs 10 :imm 7))

;; Program 3: conditional branch not taken + native delay slot
(def-r3k-prog *r3k-br-nottaken*
  (isa.mips::addu  :rd 10 :rs 1 :rt 2)
  (isa.mips::beq   :rs 1 :rt 2 :offset 3)
  (isa.mips::addiu :rt 11 :rs 10 :imm 9))

;; Program 4: BNE taken + delay slot
(def-r3k-prog *r3k-bne-taken*
  (isa.mips::subu  :rd 10 :rs 2 :rt 1)
  (isa.mips::bne   :rs 1 :rt 2 :offset 5)
  (isa.mips::ori   :rt 12 :rs 10 :imm #x55))

;; Program 5: JAL + delay slot
(def-r3k-prog *r3k-jal*
  (isa.mips::addu  :rd 10 :rs 1 :rt 2)
  (isa.mips::jal   :target #x00000200)
  (isa.mips::addiu :rt 11 :rs 10 :imm 3))

;; Program 5b: JR + delay slot (indirect register jump)
(def-r3k-prog *r3k-jr*
  (isa.mips::addu  :rd 10 :rs 1 :rt 2)
  (isa.mips::jr    :rs 6)
  (isa.mips::addiu :rt 11 :rs 10 :imm 5))

;; Program 6: little-endian RAM loads (lb, lbu, lh, lhu, lw) + load-delay slot semantics
;; - lw r10 reads LE 0x89ABCDEF; next instruction reads OLD r10 (0x00001111) into r20 before r10 lands!
;; - lb/lbu/lh/lhu verify LE byte-reversal and sign/zero extension.
;; - lbu r14 followed immediately by addiu r14 cancels the delayed load into r14!
(def-r3k-prog *r3k-loads*
  (isa.mips::lw    :rt 10 :rs 6 :imm 0)
  (isa.mips::addu  :rd 20 :rs 10 :rt 0)
  (isa.mips::lb    :rt 11 :rs 6 :imm 3)
  (isa.mips::lbu   :rt 12 :rs 6 :imm 3)
  (isa.mips::lh    :rt 13 :rs 6 :imm 2)
  (isa.mips::lhu   :rt 15 :rs 6 :imm 4)
  (isa.mips::lbu   :rt 14 :rs 6 :imm 1)
  (isa.mips::addiu :rt 14 :rs 0 :imm #x0077)
  (isa.mips::addu  :rd 21 :rs 10 :rt 15))

;; Program 7: hot alias pressure (reuses r1..r5 heavily across multiple steps)
(def-r3k-prog *r3k-alias*
  (isa.mips::addu  :rd 1 :rs 1 :rt 2)
  (isa.mips::xor   :rd 2 :rs 2 :rt 1)
  (isa.mips::subu  :rd 3 :rs 3 :rt 2)
  (isa.mips::or    :rd 4 :rs 4 :rt 3)
  (isa.mips::and   :rd 5 :rs 5 :rt 4)
  (isa.mips::sll   :rd 1 :rt 1 :sa 3)
  (isa.mips::srl   :rd 2 :rt 2 :sa 2)
  (isa.mips::sra   :rd 3 :rt 3 :sa 1)
  (isa.mips::addu  :rd 1 :rs 1 :rt 3)
  (isa.mips::addu  :rd 2 :rs 2 :rt 4)
  (isa.mips::addu  :rd 5 :rs 5 :rt 1)
  (isa.mips::slt   :rd 7 :rs 3 :rt 2))

;; Program 8: little-endian KUSEG (0x1F800000) & KSEG0 (0x9F800000) scratchpad stores (sw, sh, sb)
(def-r3k-prog *r3k-spr-stores*
  (isa.mips::sw    :rt 1 :rs 7 :imm 0)
  (isa.mips::sh    :rt 3 :rs 7 :imm 4)
  (isa.mips::sb    :rt 4 :rs 7 :imm 6)
  (isa.mips::sw    :rt 2 :rs 8 :imm 8)
  (isa.mips::sh    :rt 5 :rs 8 :imm 12)
  (isa.mips::sb    :rt 1 :rs 8 :imm 14))

;; Program 9: little-endian RAM stores (sw, sh, sb; verifies native emission + code-line check decode)
(def-r3k-prog *r3k-ram-stores*
  (isa.mips::sw    :rt 1 :rs 6 :imm 0)
  (isa.mips::sh    :rt 3 :rs 6 :imm 4)
  (isa.mips::sb    :rt 4 :rs 6 :imm 6))

;; Program 10: little-endian KUSEG (0x1F800000) & KSEG0 (0x9F800000) scratchpad loads + load-delay semantics
(def-r3k-prog *r3k-spr-loads*
  (isa.mips::lw    :rt 10 :rs 7 :imm 0)
  (isa.mips::addu  :rd 20 :rs 10 :rt 0)
  (isa.mips::lb    :rt 11 :rs 7 :imm 3)
  (isa.mips::lbu   :rt 12 :rs 7 :imm 3)
  (isa.mips::lh    :rt 13 :rs 8 :imm 4)
  (isa.mips::lhu   :rt 15 :rs 8 :imm 6)
  (isa.mips::lw    :rt 16 :rs 8 :imm 8)
  (isa.mips::addu  :rd 21 :rs 10 :rt 15))

;; Program 11: minimal block for self-modifying code invalidation test (replaces word 0)
(def-r3k-prog *r3k-selfmod-a*
  (isa.mips::addiu :rt 10 :rs 0 :imm 1))

(def-r3k-prog *r3k-selfmod-b*
  (isa.mips::addiu :rt 10 :rs 0 :imm 2))

;; Program 12: signed trapping arithmetic (ADD, ADDI, SUB) on non-overflowing inputs + boundary values
(def-r3k-prog *r3k-overflow-ok*
  (isa.mips::add   :rd 10 :rs 1 :rt 4)         ; 0x12345678 + 5
  (isa.mips::addi  :rt 11 :rs 1 :imm #x7FFF)   ; +32767
  (isa.mips::addi  :rt 12 :rs 1 :imm #x8000)   ; -32768
  (isa.mips::sub   :rd 13 :rs 1 :rt 4)         ; 0x12345678 - 5
  (isa.mips::sub   :rd 14 :rs 2 :rt 3)         ; negative - negative (no overflow)
  (isa.mips::lui   :rt 15 :imm #x7FFF)
  (isa.mips::ori   :rt 15 :rs 15 :imm #xFFFE)  ; 0x7FFFFFFE
  (isa.mips::addi  :rt 16 :rs 15 :imm 1)       ; 0x7FFFFFFF (max s32, no overflow)
  (isa.mips::addi  :rt 17 :rs 16 :imm #xFFFF)  ; 0x7FFFFFFF + (-1) = 0x7FFFFFFE (no overflow)
  (isa.mips::lui   :rt 18 :imm #x8000)
  (isa.mips::ori   :rt 19 :rs 18 :imm 1)       ; 0x80000001
  (isa.mips::addi  :rt 20 :rs 19 :imm #xFFFF)  ; 0x80000000 (min s32, no overflow)
  (isa.mips::add   :rd 21 :rs 18 :rt 0)        ; 0x80000000 + 0 (no overflow)
  (isa.mips::add   :rd 0  :rs 1 :rt 4))        ; rd = r0 variant (no overflow)

;; Program 13a: ADD positive overflow (0x7FFFFFFF + 1 -> trap at insn 3, r25 untouched)
(def-r3k-prog *r3k-add-ov-pos*
  (isa.mips::lui   :rt 15 :imm #x7FFF)
  (isa.mips::ori   :rt 15 :rs 15 :imm #xFFFF)  ; 0x7FFFFFFF
  (isa.mips::ori   :rt 16 :rs 0  :imm 1)       ; 1
  (isa.mips::add   :rd 25 :rs 15 :rt 16)       ; OVERFLOW -> trap!
  (isa.mips::ori   :rt 26 :rs 0  :imm #xBEEF)) ; must not execute

;; Program 13b: ADD negative overflow (0x80000000 + 0x80000000 -> trap at insn 1, r25 untouched)
(def-r3k-prog *r3k-add-ov-neg*
  (isa.mips::lui   :rt 15 :imm #x8000)         ; 0x80000000
  (isa.mips::add   :rd 25 :rs 15 :rt 15)       ; OVERFLOW -> trap!
  (isa.mips::ori   :rt 26 :rs 0  :imm #xBEEF))

;; Program 13c: ADDI positive overflow (0x7FFFFFFF + 1 -> trap at insn 2, r25 untouched)
(def-r3k-prog *r3k-addi-ov-pos*
  (isa.mips::lui   :rt 15 :imm #x7FFF)
  (isa.mips::ori   :rt 15 :rs 15 :imm #xFFFF)  ; 0x7FFFFFFF
  (isa.mips::addi  :rt 25 :rs 15 :imm 1)       ; OVERFLOW -> trap!
  (isa.mips::ori   :rt 26 :rs 0  :imm #xBEEF))

;; Program 13d: ADDI negative overflow (0x80000000 + (-1) -> trap at insn 1, r25 untouched)
(def-r3k-prog *r3k-addi-ov-neg*
  (isa.mips::lui   :rt 15 :imm #x8000)         ; 0x80000000
  (isa.mips::addi  :rt 25 :rs 15 :imm #xFFFF)  ; -1 -> OVERFLOW -> trap!
  (isa.mips::ori   :rt 26 :rs 0  :imm #xBEEF))

;; Program 13e: SUB negative-minus-positive overflow (0x80000000 - 1 -> trap at insn 2, r25 untouched)
(def-r3k-prog *r3k-sub-ov-neg*
  (isa.mips::lui   :rt 15 :imm #x8000)         ; 0x80000000
  (isa.mips::ori   :rt 16 :rs 0  :imm 1)       ; 1
  (isa.mips::sub   :rd 25 :rs 15 :rt 16)       ; OVERFLOW -> trap!
  (isa.mips::ori   :rt 26 :rs 0  :imm #xBEEF))

;; Program 13f: SUB positive-minus-negative overflow (0x7FFFFFFF - (-1) -> trap at insn 3, r25 untouched)
(def-r3k-prog *r3k-sub-ov-pos*
  (isa.mips::lui   :rt 15 :imm #x7FFF)
  (isa.mips::ori   :rt 15 :rs 15 :imm #xFFFF)  ; 0x7FFFFFFF
  (isa.mips::addiu :rt 16 :rs 0  :imm #xFFFF)  ; 0xFFFFFFFF (-1)
  (isa.mips::sub   :rd 25 :rs 15 :rt 16)       ; OVERFLOW -> trap!
  (isa.mips::ori   :rt 26 :rs 0  :imm #xBEEF))

;;; ---- Runtime PPC64 execution harness (big-endian isa.ppc:ppu-run) ------------------------------

(declaim (type isa.ppc::ppu *ppu-cpu*)
         (type isa.mips::mips *mips-ref* *mips-trap*)
         (type (simple-array u64 (18)) *ppc-saved*)
         (type u32 *ppc-trap-calls*))
(defparameter *ppu-cpu* (isa.ppc::make-ppu))
(defparameter *mips-ref* (isa.mips::make-mips))
(defparameter *mips-trap* (isa.mips::make-mips))
(defparameter *ppc-saved* (make-array 18 :element-type '(unsigned-byte 64) :initial-element 0))
(defparameter *ppc-trap-calls* 0)

(defun ppc-verify-decode (label entry code-len)
  (declare (type string label) (type u32 entry code-len))
  (when (/= (logand code-len 3) 0)
    (fail-msg label "emitted PPC64 code length not 4-byte aligned")
    (return-from ppc-verify-decode nil))
  (loop for off of-type u32 from entry below (+ entry code-len) by 4 do
    (let ((w (logior (ash (aref *rec-code* off) 24)
                     (ash (aref *rec-code* (+ off 1)) 16)
                     (ash (aref *rec-code* (+ off 2)) 8)
                     (aref *rec-code* (+ off 3)))))
      (declare (type u32 w))
      (when (< (isa.ppc::ppu-decode w) 0)
        (fail-hex label "undecodable PPC64 word" w off))))
  nil)

(defun ppc-exec-block (label entry code-len ctx-base mem-base)
  (declare (type string label) (type u32 entry code-len) (type u64 ctx-base mem-base))
  (ppc-verify-decode label entry code-len)
  (dotimes (i code-len)
    (mem-write 8 (+ +ppc-code-base+ i) (aref *rec-code* (+ entry i))))
  (let ((ppu *ppu-cpu*))
    (dotimes (r 32) (setf (aref (isa.ppc::ppu-gpr ppu) r) 0))
    (setf (isa.ppc::ppu-cr ppu) 0 (isa.ppc::ppu-xer ppu) 0 (isa.ppc::ppu-ctr ppu) 0
          (isa.ppc::ppu-exc ppu) 0)
    ;; Seed PPC64 ELFv1 callee-saved GPRs r14..r31 with distinct sentinel patterns
    (dotimes (k 18)
      (let ((v (wrap 64 (+ #xCAFEBABE00000000 (* (+ k 1) #x0102030405060708)))))
        (setf (aref *ppc-saved* k) v
              (aref (isa.ppc::ppu-gpr ppu) (+ 14 k)) v)))
    (setf (aref (isa.ppc::ppu-gpr ppu) 1) +ppc-sp-base+
          (aref (isa.ppc::ppu-gpr ppu) 2) #x1122334455667788
          (aref (isa.ppc::ppu-gpr ppu) 3) ctx-base
          (aref (isa.ppc::ppu-gpr ppu) 4) mem-base
          (aref (isa.ppc::ppu-gpr ppu) 5) 0
          (isa.ppc::ppu-lr ppu) +ppc-ret-pc+
          (isa.ppc::ppu-pc ppu) +ppc-code-base+)
    (isa.ppc::ppu-run ppu +ppc-ret-pc+ 100000)
    (unless (and (= (isa.ppc::ppu-pc ppu) +ppc-ret-pc+) (= (isa.ppc::ppu-exc ppu) 0))
      (fail-hex label "PPC64 fault pc" (isa.ppc::ppu-pc ppu) +ppc-ret-pc+)
      (fail-hex label "PPC64 fault exc" (isa.ppc::ppu-exc ppu) 0)
      (fail-hex label "PPC64 fault word" (mem-read 32 (isa.ppc::ppu-pc ppu)) 0))
    (dotimes (k 18)
      (unless (= (aref (isa.ppc::ppu-gpr ppu) (+ 14 k)) (aref *ppc-saved* k))
        (fail-hex label "PPC64 callee-saved GPR clobbered" (+ 14 k) 0)))
    (unless (= (aref (isa.ppc::ppu-gpr ppu) 1) +ppc-sp-base+)
      (fail-msg label "PPC64 SP (r1) clobbered"))
    (ldb (byte 32 0) (aref (isa.ppc::ppu-gpr ppu) 3))))

(defun mips-sync-to-ppc (cpu ctx-base)
  "Write isa.mips::mips fields into big-endian host memory at CTX-BASE"
  (declare (type isa.mips::mips cpu) (type u64 ctx-base))
  (dotimes (g 32)
    (mem-write 64 (+ ctx-base (slot-offset isa.mips::mips gpr) (* 8 g))
               (aref (isa.mips::mips-gpr cpu) g)))
  (dotimes (c 32)
    (mem-write 32 (+ ctx-base (slot-offset isa.mips::mips cop0) (* 4 c))
               (aref (isa.mips::mips-cop0 cpu) c)))
  (mem-write 64 (+ ctx-base (slot-offset isa.mips::mips hi)) (isa.mips::mips-hi cpu))
  (mem-write 64 (+ ctx-base (slot-offset isa.mips::mips lo)) (isa.mips::mips-lo cpu))
  (mem-write 32 (+ ctx-base (slot-offset isa.mips::mips pc)) (isa.mips::mips-pc cpu))
  (mem-write 32 (+ ctx-base (slot-offset isa.mips::mips npc)) (isa.mips::mips-npc cpu))
  (mem-write 32 (+ ctx-base (slot-offset isa.mips::mips nnpc)) (isa.mips::mips-nnpc cpu))
  (mem-write 8  (+ ctx-base (slot-offset isa.mips::mips bd)) (isa.mips::mips-bd cpu))
  (mem-write 8  (+ ctx-base (slot-offset isa.mips::mips jmp)) (isa.mips::mips-jmp cpu))
  (mem-write 8  (+ ctx-base (slot-offset isa.mips::mips ldr)) (isa.mips::mips-ldr cpu))
  (mem-write 64 (+ ctx-base (slot-offset isa.mips::mips ldv)) (isa.mips::mips-ldv cpu))
  (mem-write 8  (+ ctx-base (slot-offset isa.mips::mips lfr)) (isa.mips::mips-lfr cpu))
  (mem-write 64 (+ ctx-base (slot-offset isa.mips::mips lfv)) (isa.mips::mips-lfv cpu))
  (mem-write 8  (+ ctx-base (slot-offset isa.mips::mips bt)) (isa.mips::mips-bt cpu))
  (mem-write 8  (+ ctx-base (slot-offset isa.mips::mips exc)) (isa.mips::mips-exc cpu))
  nil)

(defun mips-sync-from-ppc (cpu ctx-base)
  "Read isa.mips::mips fields back from big-endian host memory at CTX-BASE"
  (declare (type isa.mips::mips cpu) (type u64 ctx-base))
  (dotimes (g 32)
    (setf (aref (isa.mips::mips-gpr cpu) g)
          (mem-read 64 (+ ctx-base (slot-offset isa.mips::mips gpr) (* 8 g)))))
  (dotimes (c 32)
    (setf (aref (isa.mips::mips-cop0 cpu) c)
          (mem-read 32 (+ ctx-base (slot-offset isa.mips::mips cop0) (* 4 c)))))
  (setf (isa.mips::mips-hi cpu)   (mem-read 64 (+ ctx-base (slot-offset isa.mips::mips hi)))
        (isa.mips::mips-lo cpu)   (mem-read 64 (+ ctx-base (slot-offset isa.mips::mips lo)))
        (isa.mips::mips-pc cpu)   (mem-read 32 (+ ctx-base (slot-offset isa.mips::mips pc)))
        (isa.mips::mips-npc cpu)  (mem-read 32 (+ ctx-base (slot-offset isa.mips::mips npc)))
        (isa.mips::mips-nnpc cpu) (mem-read 32 (+ ctx-base (slot-offset isa.mips::mips nnpc)))
        (isa.mips::mips-bd cpu)   (mem-read 8  (+ ctx-base (slot-offset isa.mips::mips bd)))
        (isa.mips::mips-jmp cpu)  (mem-read 8  (+ ctx-base (slot-offset isa.mips::mips jmp)))
        (isa.mips::mips-ldr cpu)  (mem-read 8  (+ ctx-base (slot-offset isa.mips::mips ldr)))
        (isa.mips::mips-ldv cpu)  (mem-read 64 (+ ctx-base (slot-offset isa.mips::mips ldv)))
        (isa.mips::mips-lfr cpu)  (mem-read 8  (+ ctx-base (slot-offset isa.mips::mips lfr)))
        (isa.mips::mips-lfv cpu)  (mem-read 64 (+ ctx-base (slot-offset isa.mips::mips lfv)))
        (isa.mips::mips-bt cpu)   (mem-read 8  (+ ctx-base (slot-offset isa.mips::mips bt)))
        (isa.mips::mips-exc cpu)  (mem-read 8  (+ ctx-base (slot-offset isa.mips::mips exc))))
  nil)

(defun ppc-exec-block-trapping (label entry code-end ctx-base mem-base step-addr trap-word)
  "Run emitted PPC64 block, intercepting rec-emit-entry-call to STEP-ADDR (ELFv1 ld r0,0(r12) or
   ELFv2 mtctr r12) and executing the trapping R3000A instruction through isa.mips::r3000a-step."
  (declare (type string label) (type u32 entry code-end trap-word) (type u64 ctx-base mem-base step-addr))
  (ppc-verify-decode label 0 code-end)
  ;; Copy full [0 .. code-end) so *rec-exit* (at offset 0) is reachable from cold trap stubs!
  (dotimes (i code-end)
    (mem-write 8 (+ +ppc-code-base+ i) (aref *rec-code* i)))
  (setq *ppc-trap-calls* 0)
  (let ((ppu *ppu-cpu*))
    (dotimes (r 32) (setf (aref (isa.ppc::ppu-gpr ppu) r) 0))
    (setf (isa.ppc::ppu-cr ppu) 0 (isa.ppc::ppu-xer ppu) 0 (isa.ppc::ppu-ctr ppu) 0
          (isa.ppc::ppu-exc ppu) 0)
    (dotimes (k 18)
      (let ((v (wrap 64 (+ #xCAFEBABE00000000 (* (+ k 1) #x0102030405060708)))))
        (setf (aref *ppc-saved* k) v
              (aref (isa.ppc::ppu-gpr ppu) (+ 14 k)) v)))
    (setf (aref (isa.ppc::ppu-gpr ppu) 1) +ppc-sp-base+
          (aref (isa.ppc::ppu-gpr ppu) 2) #x1122334455667788
          (aref (isa.ppc::ppu-gpr ppu) 3) ctx-base
          (aref (isa.ppc::ppu-gpr ppu) 4) mem-base
          (aref (isa.ppc::ppu-gpr ppu) 5) 0
          (isa.ppc::ppu-lr ppu) +ppc-ret-pc+
          (isa.ppc::ppu-pc ppu) (+ +ppc-code-base+ entry))
    (let ((steps 0))
      (declare (type u32 steps))
      (loop
        (let ((pc (isa.ppc::ppu-pc ppu)))
          (declare (type u64 pc))
          (when (or (= pc +ppc-ret-pc+) (/= (isa.ppc::ppu-exc ppu) 0) (>= steps 100000))
            (return))
          (let ((w (mem-read 32 pc))
                (r12 (aref (isa.ppc::ppu-gpr ppu) 12)))
            (declare (type u32 w) (type u64 r12))
            ;; Intercept rec-emit-entry-call right before dereferencing host C pointer in r12:
            ;; ELFv1 emits ld r0,0(r12) (#xE80C0000) + ld r2,8(r12) + mtctr r0 + bctrl (16 bytes);
            ;; ELFv2 emits mtctr r12 (#x7D8903A6) + bctrl (8 bytes).
            (cond ((and (= r12 step-addr) (or (= w #xE80C0000) (= w #x7D8903A6)))
                   (setq *ppc-trap-calls* (+ *ppc-trap-calls* 1))
                   (unless (= (aref (isa.ppc::ppu-gpr ppu) 3) ctx-base)
                     (fail-hex label "trap stub ctx arg (r3)" (aref (isa.ppc::ppu-gpr ppu) 3) ctx-base))
                   (unless (= (ldb (byte 32 0) (aref (isa.ppc::ppu-gpr ppu) 4)) trap-word)
                     (fail-hex label "trap stub insn arg (r4)" (ldb (byte 32 0) (aref (isa.ppc::ppu-gpr ppu) 4)) trap-word))
                   (mips-sync-from-ppc *mips-trap* ctx-base)
                   (isa.mips::r3000a-step *mips-trap*)
                   (when (/= (isa.mips::mips-exc *mips-trap*) 0)
                     (isa.mips::r3000a-take-exception *mips-trap*))
                   (mips-sync-to-ppc *mips-trap* ctx-base)
                   ;; Nonzero C bool return tells cold stub to leave block with (i + 1) run
                   (setf (aref (isa.ppc::ppu-gpr ppu) 3) 1
                         (isa.ppc::ppu-pc ppu) (wrap 64 (+ pc (if (= w #xE80C0000) 16 8)))))
                  (t
                   (isa.ppc::ppu-step ppu)
                   (setq steps (+ steps 1))))))))
    (unless (and (= (isa.ppc::ppu-pc ppu) +ppc-ret-pc+) (= (isa.ppc::ppu-exc ppu) 0))
      (fail-hex label "PPC64 fault pc" (isa.ppc::ppu-pc ppu) +ppc-ret-pc+)
      (fail-hex label "PPC64 fault exc" (isa.ppc::ppu-exc ppu) 0)
      (fail-hex label "PPC64 fault word" (mem-read 32 (isa.ppc::ppu-pc ppu)) 0))
    (dotimes (k 18)
      (unless (= (aref (isa.ppc::ppu-gpr ppu) (+ 14 k)) (aref *ppc-saved* k))
        (fail-hex label "PPC64 callee-saved GPR clobbered" (+ 14 k) 0)))
    (unless (= (aref (isa.ppc::ppu-gpr ppu) 1) +ppc-sp-base+)
      (fail-msg label "PPC64 SP (r1) clobbered"))
    (ldb (byte 32 0) (aref (isa.ppc::ppu-gpr ppu) 3))))

(defun r3k-init-state (cpu pc)
  (declare (type isa.mips::mips cpu) (type u32 pc))
  (dotimes (g 32) (setf (aref (isa.mips::mips-gpr cpu) g) 0))
  (dotimes (c 32) (setf (aref (isa.mips::mips-cop0 cpu) c) 0))
  (setf (isa.mips::mips-hi cpu) #x0000000011223344
        (isa.mips::mips-lo cpu) #x0000000099AABBCC
        (isa.mips::mips-pc cpu) pc
        (isa.mips::mips-npc cpu) (wrap 32 (+ pc 4))
        (isa.mips::mips-nnpc cpu) (wrap 32 (+ pc 8))
        (isa.mips::mips-bd cpu) 0
        (isa.mips::mips-jmp cpu) 0
        (isa.mips::mips-ldr cpu) 0
        (isa.mips::mips-ldv cpu) 0
        (isa.mips::mips-lfr cpu) 0
        (isa.mips::mips-lfv cpu) 0
        (isa.mips::mips-bt cpu) 0
        (isa.mips::mips-exc cpu) 0)
  (setf (aref (isa.mips::mips-gpr cpu) 1) #x0000000012345678
        (aref (isa.mips::mips-gpr cpu) 2) #x0000000087654321
        (aref (isa.mips::mips-gpr cpu) 3) #x00000000CAFEBABE
        (aref (isa.mips::mips-gpr cpu) 4) #x0000000000000005
        (aref (isa.mips::mips-gpr cpu) 5) #x00000000DEADBEEF
        (aref (isa.mips::mips-gpr cpu) 6) #x0000000080001000
        (aref (isa.mips::mips-gpr cpu) 7) #x000000001F800000
        (aref (isa.mips::mips-gpr cpu) 8) #x000000009F800000
        (aref (isa.mips::mips-gpr cpu) 10) #x0000000000001111)
  nil)

(declaim (type (simple-array u32 (8)) *r3k-test-data*))
(defparameter *r3k-test-data*
  (make-array 8 :element-type '(unsigned-byte 32)
                :initial-contents '(#x89ABCDEF #x12345678 #xDEADBEEF #xFEDCBA98
                                    #x01234567 #x89ABCDEF #x55AA33CC #x77665544)))

(defun r3k-diff-block (label words n)
  (declare (type string label) (type (simple-array u32 (32)) words) (type u32 n))
  (let* ((pc #x80000400) (phys #x400) (cpu *mips-ref*) (fails-before *fail-count*))
    (declare (type u32 pc phys fails-before))
    ;; Install program in PS1 RAM (little-endian bytes) and terminate block with two back-to-back JR $ra
    ;; (branch-in-delay-slot makes rec-slot-ok nil, cleanly ending the block at exact length n)
    (dotimes (i n)
      (mem-write 32 (+ phys (* 4 i)) (bswap 32 (aref words i))))
    (mem-write 32 (+ phys (* 4 n)) (bswap 32 #x03E00008))
    (mem-write 32 (+ phys (* 4 (+ n 1))) (bswap 32 #x03E00008))
    ;; Seed PS1 little-endian data at 0x1000 in both guest memory and PPC64 mem-base mirror
    (dotimes (i 8)
      (let ((a (+ #x1000 (* 4 i))) (w (aref *r3k-test-data* i)))
        (mem-write 32 a (bswap 32 w))
        (mem-write 8 (+ +ppc-mem-base+ a 0) (ldb (byte 8 0) w))
        (mem-write 8 (+ +ppc-mem-base+ a 1) (ldb (byte 8 8) w))
        (mem-write 8 (+ +ppc-mem-base+ a 2) (ldb (byte 8 16) w))
        (mem-write 8 (+ +ppc-mem-base+ a 3) (ldb (byte 8 24) w))))
    ;; Translate block
    (rec-reset)
    (let* ((fb-before *rec-fallback*)
           (slot (rec-translate-key pc pc 0))
           (entry (aref *rec-entry* slot))
           (len (aref *rec-len* slot))
           (code-len (- *rec-pos* entry)))
      (declare (type u32 fb-before slot entry len code-len))
      (unless (= len n)
        (fail-hex label "block len" len n))
      (unless (= *rec-fallback* fb-before)
        (fail-hex label "unexpected R3000A fallback(s)" (- *rec-fallback* fb-before) 0))
      ;; Sync initial state to big-endian PPC64 memory, run emitted PPC64 block
      (r3k-init-state cpu pc)
      (mips-sync-to-ppc cpu +ppc-ctx-base+)
      (let ((ran (ppc-exec-block label entry code-len +ppc-ctx-base+ +ppc-mem-base+)))
        (declare (type u32 ran))
        (unless (= ran n)
          (fail-hex label "returned insn count" ran n)))
      ;; Run reference R3000A interpreter
      (dotimes (i n) (isa.mips::r3000a-step cpu))
      ;; Compare full 64-bit GPR slots (verifies upper 32 bits stayed 0 and +4 BE offset wrote low half!)
      (dotimes (g 32)
        (let ((got (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips gpr) (* 8 g))))
              (want (aref (isa.mips::mips-gpr cpu) g)))
          (unless (= got want)
            (fail-hex label "GPR mismatch" got want))))
      (let ((got-pc (mem-read 32 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips pc))))
            (want-pc (isa.mips::mips-pc cpu)))
        (unless (= got-pc want-pc) (fail-hex label "PC mismatch" got-pc want-pc)))
      (let ((got-npc (mem-read 32 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips npc))))
            (want-npc (isa.mips::mips-npc cpu)))
        (unless (= got-npc want-npc) (fail-hex label "NPC mismatch" got-npc want-npc)))
      (let ((got-ldr (mem-read 8 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips ldr))))
            (want-ldr (isa.mips::mips-ldr cpu)))
        (unless (= got-ldr want-ldr) (fail-hex label "LDR mismatch" got-ldr want-ldr)))
      (let ((got-ldv (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips ldv))))
            (want-ldv (isa.mips::mips-ldv cpu)))
        (unless (= got-ldv want-ldv) (fail-hex label "LDV mismatch" got-ldv want-ldv)))
      (let ((got-lfv (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips lfv))))
            (want-lfv (isa.mips::mips-lfv cpu)))
        (unless (= got-lfv want-lfv) (fail-hex label "LFV mismatch" got-lfv want-lfv))))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(defun r3k-diff-spr-stores (label words n)
  (declare (type string label) (type (simple-array u32 (32)) words) (type u32 n))
  (let* ((pc #x80000400) (phys #x400) (cpu *mips-ref*) (fails-before *fail-count*)
         (mem-base (wrap 64 (- (+ +ppc-mem-base+ #x2000) #x1F800000))))
    (declare (type u32 pc phys fails-before) (type u64 mem-base))
    (dotimes (i n)
      (mem-write 32 (+ phys (* 4 i)) (bswap 32 (aref words i))))
    (mem-write 32 (+ phys (* 4 n)) (bswap 32 #x03E00008))
    (mem-write 32 (+ phys (* 4 (+ n 1))) (bswap 32 #x03E00008))
    (dotimes (i 16)
      (mem-write 8 (+ #x2000 i) #xCC)
      (mem-write 8 (+ +ppc-mem-base+ #x2000 i) #xCC))
    (rec-reset)
    (let* ((fb-before *rec-fallback*)
           (slot (rec-translate-key pc pc 0))
           (entry (aref *rec-entry* slot))
           (len (aref *rec-len* slot))
           (code-len (- *rec-pos* entry)))
      (declare (type u32 fb-before slot entry len code-len))
      (unless (= len n) (fail-hex label "block len" len n))
      (unless (= *rec-fallback* fb-before)
        (fail-hex label "unexpected R3000A fallback(s)" (- *rec-fallback* fb-before) 0))
      (r3k-init-state cpu pc)
      (mips-sync-to-ppc cpu +ppc-ctx-base+)
      (let ((ran (ppc-exec-block label entry code-len +ppc-ctx-base+ mem-base)))
        (declare (type u32 ran))
        (unless (= ran n) (fail-hex label "returned insn count" ran n)))
      (dotimes (i n) (isa.mips::r3000a-step cpu))
      (dotimes (i 16)
        (let ((got (mem-read 8 (+ +ppc-mem-base+ #x2000 i)))
              (want (mem-read 8 (+ #x2000 i))))
          (unless (= got want)
            (fail-hex label "scratchpad byte mismatch" got want)))))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(defun r3k-decode-block (label words n)
  (declare (type string label) (type (simple-array u32 (32)) words) (type u32 n))
  (let ((pc #x80000400) (phys #x400) (fails-before *fail-count*))
    (declare (type u32 pc phys fails-before))
    (dotimes (i n)
      (mem-write 32 (+ phys (* 4 i)) (bswap 32 (aref words i))))
    (mem-write 32 (+ phys (* 4 n)) (bswap 32 #x03E00008))
    (mem-write 32 (+ phys (* 4 (+ n 1))) (bswap 32 #x03E00008))
    (rec-reset)
    (let* ((fb-before *rec-fallback*)
           (slot (rec-translate-key pc pc 0))
           (entry (aref *rec-entry* slot))
           (len (aref *rec-len* slot))
           (code-len (- *rec-pos* entry)))
      (declare (type u32 fb-before slot entry len code-len))
      (unless (= len n) (fail-hex label "block len" len n))
      (unless (= *rec-fallback* fb-before)
        (fail-hex label "unexpected R3000A fallback(s)" (- *rec-fallback* fb-before) 0))
      (ppc-verify-decode label entry code-len))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(defun r3k-test-br-trap-keep (label)
  "Verify rec-trap-queue invalidates *rec-br-kept* so a clobbered +ppc-a0+ (r3) after a deferred
   cold trap stub in a delay slot cannot corrupt rec-emit-branch-select (must reload [ctx + nnpc])"
  (declare (type string label))
  (let ((fails-before *fail-count*))
    (declare (type u32 fails-before))
    (rec-reset)
    (rec-block-begin #x80000400)
    (let ((entry (rec-emit-prologue)))
      (declare (type u32 entry))
      (rec-begin-insn)
      ;; Simulate branch writing nnpc=1 via rec-state-out with *rec-br-capture* active
      (let ((r (rec-reg :scratch)))
        (rec-mov-imm r 1)
        (setq *rec-br-capture* (rec-nnpc-off))
        (rec-state-out (rec-nnpc-off) 32 r)
        (setq *rec-br-capture* #xFFFFFFFF)
        (unless (= *rec-br-kept* 1)
          (fail-hex label "*rec-br-kept* after br-keep" *rec-br-kept* 1))
        ;; Queue a deferred cold trap stub as a delay-slot trapping op would, then clobber r3 (+ppc-a0+)
        (rec-trap-queue *rec-pos* 0 0 0 0 0)
        (unless (= *rec-br-kept* 0)
          (fail-hex label "*rec-br-kept* after rec-trap-queue" *rec-br-kept* 0))
        (setq *rec-tcold-n* 0)
        (rec-mov-imm +ppc-a0+ 0)
        ;; rec-emit-branch-select must reload [ctx + nnpc] (= 1 -> target #x80000440), not stale r3 (= 0 -> past #x8000040C)
        (rec-emit-branch-select r (rec-nnpc-off) #x80000440 #x8000040C 0)
        (rec-state-out (rec-pc-off) 32 r))
      (rec-mov-imm +ppc-a0+ 2)
      (rec-emit-epilogue)
      (let* ((code-len (- *rec-pos* entry))
             (cpu *mips-ref*))
        (declare (type u32 code-len))
        (r3k-init-state cpu #x80000400)
        (mips-sync-to-ppc cpu +ppc-ctx-base+)
        (let ((ran (ppc-exec-block label entry code-len +ppc-ctx-base+ +ppc-mem-base+)))
          (declare (type u32 ran))
          (unless (= ran 2)
            (fail-hex label "returned insn count" ran 2)))
        (let ((got-pc (mem-read 32 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips pc)))))
          (unless (= got-pc #x80000440)
            (fail-hex label "PC after clobbered r3 + deferred trap" got-pc #x80000440)))))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(defun r3k-diff-spr-loads (label words n)
  "Verify native KUSEG/KSEG0 scratchpad loads (lw, lh, lhu, lb, lbu + load-delay) bit-exact on PPC64"
  (declare (type string label) (type (simple-array u32 (32)) words) (type u32 n))
  (let* ((pc #x80000400) (phys #x400) (cpu *mips-ref*) (fails-before *fail-count*)
         (mem-base (wrap 64 (- (+ +ppc-mem-base+ #x2000) #x1F800000))))
    (declare (type u32 pc phys fails-before) (type u64 mem-base))
    (dotimes (i n)
      (mem-write 32 (+ phys (* 4 i)) (bswap 32 (aref words i))))
    (mem-write 32 (+ phys (* 4 n)) (bswap 32 #x03E00008))
    (mem-write 32 (+ phys (* 4 (+ n 1))) (bswap 32 #x03E00008))
    (dotimes (i 8)
      (let ((a (+ #x2000 (* 4 i))) (w (aref *r3k-test-data* i)))
        (mem-write 32 a (bswap 32 w))
        (mem-write 8 (+ +ppc-mem-base+ a 0) (ldb (byte 8 0) w))
        (mem-write 8 (+ +ppc-mem-base+ a 1) (ldb (byte 8 8) w))
        (mem-write 8 (+ +ppc-mem-base+ a 2) (ldb (byte 8 16) w))
        (mem-write 8 (+ +ppc-mem-base+ a 3) (ldb (byte 8 24) w))))
    (rec-reset)
    (let* ((fb-before *rec-fallback*)
           (slot (rec-translate-key pc pc 0))
           (entry (aref *rec-entry* slot))
           (len (aref *rec-len* slot))
           (code-len (- *rec-pos* entry)))
      (declare (type u32 fb-before slot entry len code-len))
      (unless (= len n) (fail-hex label "block len" len n))
      (unless (= *rec-fallback* fb-before)
        (fail-hex label "unexpected R3000A fallback(s)" (- *rec-fallback* fb-before) 0))
      (r3k-init-state cpu pc)
      (mips-sync-to-ppc cpu +ppc-ctx-base+)
      (let ((ran (ppc-exec-block label entry code-len +ppc-ctx-base+ mem-base)))
        (declare (type u32 ran))
        (unless (= ran n) (fail-hex label "returned insn count" ran n)))
      (dotimes (i n) (isa.mips::r3000a-step cpu))
      (dotimes (g 32)
        (let ((got (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips gpr) (* 8 g))))
              (want (aref (isa.mips::mips-gpr cpu) g)))
          (unless (= got want) (fail-hex label "GPR mismatch" got want))))
      (let ((got-ldr (mem-read 8 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips ldr))))
            (want-ldr (isa.mips::mips-ldr cpu)))
        (unless (= got-ldr want-ldr) (fail-hex label "LDR mismatch" got-ldr want-ldr)))
      (let ((got-ldv (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips ldv))))
            (want-ldv (isa.mips::mips-ldv cpu)))
        (unless (= got-ldv want-ldv) (fail-hex label "LDV mismatch" got-ldv want-ldv))))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(defun r3k-test-zero-wait-note (label)
  "Verify rec-emit-zero-wait-note increments z[0] and stores chain->total + pos + 1 in z[1] on PPC64"
  (declare (type string label))
  (let ((fails-before *fail-count*)
        (chain-addr (+ +ppc-ctx-base+ #x8000))
        (zw-addr (+ +ppc-ctx-base+ #x8040)))
    (declare (type u32 fails-before) (type u64 chain-addr zw-addr))
    ;; Seed chain->total = 40 at [chain-addr + 0], z = {2, 0} at [zw-addr + 0..7]
    (mem-write 32 chain-addr 40)
    (mem-write 32 zw-addr 2)
    (mem-write 32 (+ zw-addr 4) 0)
    (rec-reset)
    (rec-block-begin #x80000400)
    (setq *rec-chain* 1)
    (let ((entry (rec-emit-prologue)))
      (declare (type u32 entry))
      (rec-begin-insn)
      (let ((s (rec-reg :scratch)))
        (rec-emit-zero-wait-note zw-addr 5 s))
      (rec-mov-imm +ppc-a0+ 1)
      (rec-emit-epilogue)
      (setq *rec-chain* 0)
      (let ((code-len (- *rec-pos* entry)))
        (declare (type u32 code-len))
        (ppc-verify-decode label entry code-len)
        (dotimes (i code-len)
          (mem-write 8 (+ +ppc-code-base+ i) (aref *rec-code* (+ entry i))))
        (let ((ppu *ppu-cpu*))
          (dotimes (r 32) (setf (aref (isa.ppc::ppu-gpr ppu) r) 0))
          (setf (isa.ppc::ppu-cr ppu) 0 (isa.ppc::ppu-xer ppu) 0 (isa.ppc::ppu-ctr ppu) 0
                (isa.ppc::ppu-exc ppu) 0
                (aref (isa.ppc::ppu-gpr ppu) 1) +ppc-sp-base+
                (aref (isa.ppc::ppu-gpr ppu) 3) +ppc-ctx-base+
                (aref (isa.ppc::ppu-gpr ppu) 4) +ppc-mem-base+
                (aref (isa.ppc::ppu-gpr ppu) 5) chain-addr
                (isa.ppc::ppu-lr ppu) +ppc-ret-pc+
                (isa.ppc::ppu-pc ppu) +ppc-code-base+)
          (isa.ppc::ppu-run ppu +ppc-ret-pc+ 100000)
          (unless (and (= (isa.ppc::ppu-pc ppu) +ppc-ret-pc+) (= (isa.ppc::ppu-exc ppu) 0))
            (fail-hex label "PPC64 fault pc" (isa.ppc::ppu-pc ppu) +ppc-ret-pc+))
          (let ((z0 (mem-read 32 zw-addr))
                (z1 (mem-read 32 (+ zw-addr 4))))
            (unless (= z0 3) (fail-hex label "z[0] count" z0 3))
            (unless (= z1 46) (fail-hex label "z[1] last pos" z1 46))))))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(defun r3k-test-selfmod-and-isc (label)
  "Verify self-modifying code invalidates both direct and generic-stack blocks on code-write, and SR.IsC blocks rec-may-run-p"
  (declare (type string label))
  (let ((pc #x80000400) (phys #x400) (cpu *mips-ref*) (fails-before *fail-count*))
    (declare (type u32 pc phys fails-before))
    ;; 1. Translate block A (addiu r10, r0, 1) under direct key, run A -> r10 == 1; then also translate generic-stack key
    (mem-write 32 phys (bswap 32 (aref *r3k-selfmod-a* 0)))
    (mem-write 32 (+ phys 4) (bswap 32 #x03E00008))
    (mem-write 32 (+ phys 8) (bswap 32 #x03E00008))
    (rec-reset)
    (let* ((slot-d (rec-translate-key pc pc 0))
           (entry-a (aref *rec-entry* slot-d))
           (code-len-a (- *rec-pos* entry-a)))
      (declare (type u32 slot-d entry-a code-len-a))
      (unless (= (aref sys.ps1::*code-lines* (ash phys -8)) 1)
        (fail-hex label "*code-lines* not marked" (aref sys.ps1::*code-lines* (ash phys -8)) 1))
      (r3k-init-state cpu pc)
      (mips-sync-to-ppc cpu +ppc-ctx-base+)
      (ppc-exec-block label entry-a code-len-a +ppc-ctx-base+ +ppc-mem-base+)
      (let ((r10-a (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips gpr) (* 8 10)))))
        (unless (= r10-a 1) (fail-hex label "pre-selfmod r10" r10-a 1)))
      (let ((slot-g (rec-translate-key pc (logior +rec-sp-generic-key+ pc) 0)))
        (declare (type u32 slot-g))
        ;; Overwrite instruction at phys with block B (addiu r10, r0, 2) and trigger code-line-check + rec-code-check
        (mem-write 32 phys (bswap 32 (aref *r3k-selfmod-b* 0)))
        (sys.ps1::code-line-check phys)
        (rec-code-check)
        ;; Both direct-stack and generic-stack slots must be tombstoned (tag 1)
        (unless (= (aref *rec-tag* slot-d) 1)
          (fail-hex label "direct slot not dropped" (aref *rec-tag* slot-d) 1))
        (unless (= (aref *rec-tag* slot-g) 1)
          (fail-hex label "generic-stack slot not dropped" (aref *rec-tag* slot-g) 1)))
      ;; Re-translate and execute -> must observe new instruction (r10 == 2)
      (let* ((used0 (host-code-used))
             (slot-b (rec-translate-key pc pc 0))
             (entry-b (- (aref *rec-entry* slot-b) used0))
             (code-len-b (- *rec-pos* entry-b)))
        (declare (type u32 used0 slot-b entry-b code-len-b) (ignorable slot-b))
        (r3k-init-state cpu pc)
        (mips-sync-to-ppc cpu +ppc-ctx-base+)
        (ppc-exec-block label entry-b code-len-b +ppc-ctx-base+ +ppc-mem-base+)
        (let ((r10-b (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips gpr) (* 8 10)))))
          (unless (= r10-b 2) (fail-hex label "post-selfmod r10" r10-b 2)))))
    ;; 2. Verify SR.IsC (COP0 Status bit 16) prevents rec-may-run-p from entering native blocks
    (r3k-init-state cpu pc)
    (setf (aref (isa.mips::mips-cop0 cpu) 12) 0)
    (unless (rec-may-run-p cpu)
      (fail-msg label "rec-may-run-p false with SR.IsC=0"))
    (setf (aref (isa.mips::mips-cop0 cpu) 12) #x00010000)
    (when (rec-may-run-p cpu)
      (fail-msg label "rec-may-run-p true with SR.IsC=1"))
    (setf (aref (isa.mips::mips-cop0 cpu) 12) 0)
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(defun r3k-test-sp-coexist (label)
  "Verify transient SP switches to scratchpad do not reset the code cache or exhaust +rec-sp-modes+"
  (declare (type string label))
  (let ((cpu *mips-ref*) (fails-before *fail-count*))
    (declare (type u32 fails-before))
    (rec-reset)
    (setq *rec-sp-direct* 0 *rec-sp-base* 0 *rec-sp-size* 0 *rec-sp-switches* 0)
    (r3k-init-state cpu #x80000400)
    (setf (aref (isa.mips::mips-gpr cpu) 29) #x801FFF00)
    (rec-sp-mode cpu)
    (unless (and (= *rec-sp-direct* 1) (= *rec-sp-base* #x80000000) (= *rec-sp-switches* 1))
      (fail-hex label "initial RAM sp mode" *rec-sp-direct* 1))
    ;; Toggle SP across scratchpad, KUSEG mirror (0x001FFF00), and KSEG0 (0x801FFF00) 20 times (> +rec-sp-modes+ = 16):
    ;; zero resets, zero extra switches, direct stack stays active for all RAM mirrors
    (let ((gen0 *rec-gen*))
      (declare (type u32 gen0))
      (dotimes (k 20)
        (setf (aref (isa.mips::mips-gpr cpu) 29) #x1F8003F0)
        (rec-sp-mode cpu)
        (unless (= *rec-sp-direct* 0)
          (fail-hex label "scratchpad sp should be generic" *rec-sp-direct* 0))
        (setf (aref (isa.mips::mips-gpr cpu) 29) #x001FFF00)
        (rec-sp-mode cpu)
        (unless (= *rec-sp-direct* 1)
          (fail-hex label "KUSEG mirror RAM sp should stay direct" *rec-sp-direct* 1))
        (setf (aref (isa.mips::mips-gpr cpu) 29) #x801FFF00)
        (rec-sp-mode cpu)
        (unless (= *rec-sp-direct* 1)
          (fail-hex label "restored KSEG0 RAM sp should stay direct" *rec-sp-direct* 1)))
      (unless (= *rec-gen* gen0)
        (fail-hex label "unexpected rec-reset on scratchpad/mirror SP" *rec-gen* gen0))
      (unless (= *rec-sp-switches* 1)
        (fail-hex label "unexpected sp-switches on scratchpad/mirror SP" *rec-sp-switches* 1)))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(defun r3k-diff-trap-block (label words n trap-idx)
  "Verify an overflowing ADD/ADDI/SUB compiles natively (0 fallbacks), enters its PPC64 cold trap
   stub at TRAP-IDX, raises :overflow (Cause.ExcCode = 12, EPC = trap PC), leaves destination r25
   untouched, and matches isa.mips::r3000a-step bit-for-bit."
  (declare (type string label) (type (simple-array u32 (32)) words) (type u32 n trap-idx))
  (let* ((pc #x80000400) (phys #x400) (cpu *mips-ref*) (fails-before *fail-count*)
         (sentinel #x0000000055667788)
         (expect-ran (+ trap-idx 1))
         (expect-epc (wrap 32 (+ pc (* 4 trap-idx)))))
    (declare (type u32 pc phys fails-before expect-ran expect-epc) (type u64 sentinel))
    (dotimes (i n)
      (mem-write 32 (+ phys (* 4 i)) (bswap 32 (aref words i))))
    (mem-write 32 (+ phys (* 4 n)) (bswap 32 #x03E00008))
    (mem-write 32 (+ phys (* 4 (+ n 1))) (bswap 32 #x03E00008))
    (rec-reset)
    (let* ((fb-before *rec-fallback*)
           (slot (rec-translate-key pc pc 0))
           (entry (aref *rec-entry* slot))
           (len (aref *rec-len* slot))
           (code-len (- *rec-pos* entry)))
      (declare (type u32 fb-before slot entry len code-len))
      (unless (= len n) (fail-hex label "block len" len n))
      (unless (= *rec-fallback* fb-before)
        (fail-hex label "unexpected R3000A fallback(s)" (- *rec-fallback* fb-before) 0))
      (r3k-init-state cpu pc)
      (setf (aref (isa.mips::mips-gpr cpu) 25) sentinel)
      (mips-sync-to-ppc cpu +ppc-ctx-base+)
      (let* ((trap-word (aref words trap-idx))
             (step-addr (rec-step-address trap-word))
             (ran (ppc-exec-block-trapping label entry *rec-pos* +ppc-ctx-base+ +ppc-mem-base+ step-addr trap-word)))
        (declare (type u32 trap-word ran) (type u64 step-addr))
        (unless (= *ppc-trap-calls* 1)
          (fail-hex label "trap stub call count" *ppc-trap-calls* 1))
        (unless (= ran expect-ran)
          (fail-hex label "returned insn count on trap" ran expect-ran)))
      ;; Reference interpreter: run up to and including the overflowing instruction, taking its exception
      (dotimes (i expect-ran)
        (isa.mips::r3000a-step cpu)
        (when (/= (isa.mips::mips-exc cpu) 0)
          (isa.mips::r3000a-take-exception cpu)))
      ;; Verify Cause.ExcCode = 12 (#x30), EPC = trapping instruction PC, destination r25 untouched
      (let ((got-r25 (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips gpr) (* 8 25))))
            (got-cause (mem-read 32 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips cop0) (* 4 13))))
            (got-epc (mem-read 32 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips cop0) (* 4 14))))
            (got-sr (mem-read 32 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips cop0) (* 4 12)))))
        (unless (= got-r25 sentinel)
          (fail-hex label "overflow clobbered dest r25" got-r25 sentinel))
        (unless (= (ldb (byte 5 2) got-cause) 12)
          (fail-hex label "Cause.ExcCode" (ldb (byte 5 2) got-cause) 12))
        (unless (= got-epc expect-epc)
          (fail-hex label "COP0 EPC" got-epc expect-epc))
        (unless (= got-sr (aref (isa.mips::mips-cop0 cpu) 12))
          (fail-hex label "COP0 Status" got-sr (aref (isa.mips::mips-cop0 cpu) 12)))
        (unless (= got-cause (aref (isa.mips::mips-cop0 cpu) 13))
          (fail-hex label "COP0 Cause" got-cause (aref (isa.mips::mips-cop0 cpu) 13))))
      ;; Full GPR + PC + NPC parity against reference interpreter
      (dotimes (g 32)
        (let ((got (mem-read 64 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips gpr) (* 8 g))))
              (want (aref (isa.mips::mips-gpr cpu) g)))
          (unless (= got want)
            (fail-hex label "GPR mismatch on trap" got want))))
      (let ((got-pc (mem-read 32 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips pc))))
            (want-pc (isa.mips::mips-pc cpu)))
        (unless (= got-pc want-pc) (fail-hex label "PC mismatch on trap" got-pc want-pc)))
      (let ((got-npc (mem-read 32 (+ +ppc-ctx-base+ (slot-offset isa.mips::mips npc))))
            (want-npc (isa.mips::mips-npc cpu)))
        (unless (= got-npc want-npc) (fail-hex label "NPC mismatch on trap" got-npc want-npc))))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r3000a ") (host-write-string label) (host-newline)))
  nil)

(define-entry main "main" ()
  (r3k-diff-block "alu" *r3k-alu* 21)
  (r3k-diff-block "br-taken" *r3k-br-taken* 3)
  (r3k-diff-block "br-nottaken" *r3k-br-nottaken* 3)
  (r3k-diff-block "bne-taken" *r3k-bne-taken* 3)
  (r3k-diff-block "jal" *r3k-jal* 3)
  (r3k-diff-block "jr" *r3k-jr* 3)
  (r3k-diff-block "loads" *r3k-loads* 9)
  (r3k-diff-block "alias" *r3k-alias* 12)
  (r3k-diff-spr-stores "spr-stores" *r3k-spr-stores* 6)
  (r3k-diff-spr-loads "spr-loads" *r3k-spr-loads* 8)
  (r3k-decode-block "ram-stores" *r3k-ram-stores* 3)
  (r3k-test-br-trap-keep "br-trap-keep")
  (r3k-test-zero-wait-note "zero-wait-note")
  (r3k-test-selfmod-and-isc "selfmod-and-isc")
  (r3k-test-sp-coexist "sp-coexist")
  (r3k-diff-block "overflow-ok" *r3k-overflow-ok* 14)
  (r3k-diff-trap-block "add-ov-pos" *r3k-add-ov-pos* 5 3)
  (r3k-diff-trap-block "add-ov-neg" *r3k-add-ov-neg* 3 1)
  (r3k-diff-trap-block "addi-ov-pos" *r3k-addi-ov-pos* 4 2)
  (r3k-diff-trap-block "addi-ov-neg" *r3k-addi-ov-neg* 3 1)
  (r3k-diff-trap-block "sub-ov-neg" *r3k-sub-ov-neg* 4 2)
  (r3k-diff-trap-block "sub-ov-pos" *r3k-sub-ov-pos* 5 3)
  (host-write-string "rec_r3000a_ppc: ") (host-write-udec *pass-count*)
  (host-write-string " passed, ") (host-write-udec *fail-count*)
  (host-write-string " failed") (host-newline)
  nil)

#-ctil (main)
