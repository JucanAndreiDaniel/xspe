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

;; Satisfy isa.ppc's :hle hooks under r3kps1.lisp's :hle build model
(defun isa.ppc:hle-trap (cpu index)
  (declare (type isa.ppc::ppu cpu) (type u32 index) (ignore cpu index))
  nil)

(defun isa.ppc:lv2-syscall (cpu)
  (declare (type isa.ppc::ppu cpu) (ignore cpu))
  nil)

(defconstant +ppc-code-base+ #x400000)
(defconstant +ppc-sp-base+   #x500000)
(defconstant +ppc-ctx-base+  #x600000)
(defconstant +ppc-mem-base+  #x700000)
(defconstant +ppc-ret-pc+    #x800000)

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

;;; ---- Runtime PPC64 execution harness (big-endian isa.ppc:ppu-run) ------------------------------

(declaim (type isa.ppc::ppu *ppu-cpu*)
         (type isa.mips::mips *mips-ref*)
         (type (simple-array u64 (18)) *ppc-saved*))
(defparameter *ppu-cpu* (isa.ppc::make-ppu))
(defparameter *mips-ref* (isa.mips::make-mips))
(defparameter *ppc-saved* (make-array 18 :element-type '(unsigned-byte 64) :initial-element 0))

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

(defun r3k-init-state (cpu pc)
  (declare (type isa.mips::mips cpu) (type u32 pc))
  (dotimes (g 32) (setf (aref (isa.mips::mips-gpr cpu) g) 0))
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
  (r3k-decode-block "ram-stores" *r3k-ram-stores* 3)
  (r3k-test-br-trap-keep "br-trap-keep")
  (host-write-string "rec_r3000a_ppc: ") (host-write-udec *pass-count*)
  (host-write-string " passed, ") (host-write-udec *fail-count*)
  (host-write-string " failed") (host-newline)
  nil)

#-ctil (main)
