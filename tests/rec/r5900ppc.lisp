;;;; r5900ppc.lisp - End-to-end PPC64 recompiler test for PS2 R5900 (mipsppc), lowered to C:
;;;;   1. Proves mipsppc (R5900) lowers cleanly to C in a PS2 PPC64 build (src/rec/files.cmake with
;;;;      XSPE_HOST=ppc, XSPE_MACHINE=ps2, zero-file auto-pair + auto-regmap).
;;;;   2. Translates real R5900 blocks (32/64-bit ALU, bitwise, shifts, comparisons, branches + delay
;;;;      slots, little-endian RAM loads and stores with code-line checks) into big-endian PPC64
;;;;      machine code, verifies every emitted word decodes in isa.ppc:ppu-decode, and executes the
;;;;      emitted PPC64 blocks through isa.ppc:ppu-run.
;;;;   3. Asserts bit-exact 64-bit GPR, PC/NPC, and little-endian RAM parity against isa.mips:r5900-step
;;;;      plus PPC64 ELFv1 r14..r31 and r1 preservation.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

;; Standalone single-block returns inside isa.ppc:ppu-run (no host-pointer link cells)
(defun rec-links-p () nil)

;; Satisfy isa.ppc's :hle hooks under eeps2.lisp's :hle build model; index 1 runs real R5900 fallback step
(defun isa.ppc:hle-trap (ppu index)
  (declare (type isa.ppc::ppu ppu) (type u32 index))
  (when (= index 1)
    (let ((ctx (aref (isa.ppc::ppu-gpr ppu) 3)))
      (declare (type u64 ctx))
      (setq *ppc-step-calls* (+ *ppc-step-calls* 1))
      (mips-sync-from-ppc *mips-got* ctx)
      (isa.mips::r5900-step *mips-got*)
      (let ((e (isa.mips::mips-exc *mips-got*)))
        (declare (type u8 e))
        (when (/= e 0)
          (isa.mips::r5900-take-exception *mips-got* (isa.mips::r5900-exc-code e))))
      (mips-sync-to-ppc *mips-got* ctx)
      (setf (aref (isa.ppc::ppu-gpr ppu) 3) *ppc-step-ret*)))
  nil)

(defun isa.ppc:lv2-syscall (cpu)
  (declare (type isa.ppc::ppu cpu) (ignore cpu))
  nil)

(defconstant +ppc-code-base+  #x00400000)
(defconstant +ppc-step-pc+    #x00410000)
(defconstant +ppc-step-opd+   #x00410080)
(defconstant +ppc-sp-base+    #x00500000)
(defconstant +ppc-ctx-base+   #x00600000)
(defconstant +ppc-ret-pc+     #x00700000)
(defconstant +ppc-mem-base+   #x00800000)

(declaim (type u32 *fail-count* *pass-count* *ppc-step-calls* *ppc-step-ret*))
(defparameter *fail-count* 0)
(defparameter *pass-count* 0)
(defparameter *ppc-step-calls* 0)
(defparameter *ppc-step-ret* 1)

;; Route compiled PPC64 fallback calls (rec-emit-fallback -> rec-step-address) to an in-memory PPC64 ELFv1 OPD
;; that invokes isa.ppc:hle-trap index 1 -> real isa.mips:r5900-step + r5900-take-exception inside ppu-run
(defun rec-step-address (insn)
  (declare (type u32 insn) (ignore insn))
  +ppc-step-opd+)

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

(defmacro def-r59-prog (name &rest forms)
  (let* ((ws (loop for f in forms
                   collect (apply #'isa-encode 'isa.mips::r5900 (car f) (cdr f))))
         (padded (append ws (make-list (- 32 (length ws)) :initial-element 0))))
    `(progn
       (declaim (type (simple-array u32 (32)) ,name))
       (defparameter ,name (make-array 32 :element-type '(unsigned-byte 32)
                                       :initial-contents ',padded)))))

;; Program 1: 32-bit and 64-bit ALU, bitwise, shifts, comparisons
(def-r59-prog *r59-alu*
  (isa.mips::addu   :rd 10 :rs 1 :rt 2)
  (isa.mips::addiu  :rt 11 :rs 1 :imm #xFFF5)
  (isa.mips::subu   :rd 12 :rs 2 :rt 1)
  (isa.mips::and    :rd 13 :rs 1 :rt 2)
  (isa.mips::or     :rd 14 :rs 1 :rt 2)
  (isa.mips::xor    :rd 15 :rs 1 :rt 2)
  (isa.mips::nor    :rd 16 :rs 1 :rt 2)
  (isa.mips::andi   :rt 17 :rs 1 :imm #x0F0F)
  (isa.mips::ori    :rt 18 :rs 2 :imm #xA55A)
  (isa.mips::xori   :rt 19 :rs 3 :imm #x1234)
  (isa.mips::lui    :rt 20 :imm #x8024)
  (isa.mips::sll    :rd 21 :rt 1 :sa 5)
  (isa.mips::srl    :rd 22 :rt 1 :sa 3)
  (isa.mips::sra    :rd 23 :rt 2 :sa 4)
  (isa.mips::slt    :rd 24 :rs 2 :rt 1)
  (isa.mips::sltu   :rd 25 :rs 1 :rt 2)
  (isa.mips::daddu  :rd 26 :rs 1 :rt 2)
  (isa.mips::dsubu  :rd 27 :rs 2 :rt 1)
  (isa.mips::dsll   :rd 28 :rt 1 :sa 7)
  (isa.mips::dsrl32 :rd 29 :rt 2 :sa 4))

;; Program 2: conditional branch taken + delay slot
(def-r59-prog *r59-br-taken*
  (isa.mips::addu  :rd 10 :rs 1 :rt 2)
  (isa.mips::beq   :rs 4 :rt 4 :offset 3)
  (isa.mips::addiu :rt 11 :rs 10 :imm 7))

;; Program 3: conditional branch not taken + delay slot
(def-r59-prog *r59-br-nottaken*
  (isa.mips::addu  :rd 10 :rs 1 :rt 2)
  (isa.mips::beq   :rs 1 :rt 2 :offset 3)
  (isa.mips::addiu :rt 11 :rs 10 :imm 9))

;; Program 4: little-endian EE RAM loads (lb, lbu, lh, lhu, lw, lwu, ld)
;; Exercises rec-emit-window-guard (miss), rec-emit-ram-read (swap=0, lwbrx+rldimi / lwbrx / lhbrx / lbzx)
(def-r59-prog *r59-loads*
  (isa.mips::ld  :rt 10 :rs 6 :imm 0)
  (isa.mips::lw  :rt 11 :rs 6 :imm 8)
  (isa.mips::lwu :rt 12 :rs 6 :imm 0)
  (isa.mips::lh  :rt 13 :rs 6 :imm 12)
  (isa.mips::lhu :rt 14 :rs 6 :imm 12)
  (isa.mips::lb  :rt 15 :rs 6 :imm 14)
  (isa.mips::lbu :rt 16 :rs 6 :imm 14))

;; Program 5: little-endian scratchpad window (0x70000000) stores and loads
;; Exercises rec-emit-window-guard (hit), rec-emit-ram-write (stwbrx+srdi+stwbrx / stwbrx / sthbrx / stbx),
;; and rec-emit-ram-read on the scratchpad path
(def-r59-prog *r59-spr*
  (isa.mips::sd  :rt 2 :rs 7 :imm 0)
  (isa.mips::sw  :rt 1 :rs 7 :imm 8)
  (isa.mips::sh  :rt 3 :rs 7 :imm 12)
  (isa.mips::sb  :rt 4 :rs 7 :imm 14)
  (isa.mips::ld  :rt 10 :rs 7 :imm 0)
  (isa.mips::lw  :rt 11 :rs 7 :imm 8)
  (isa.mips::lwu :rt 12 :rs 7 :imm 0)
  (isa.mips::lh  :rt 13 :rs 7 :imm 12)
  (isa.mips::lhu :rt 14 :rs 7 :imm 12)
  (isa.mips::lb  :rt 15 :rs 7 :imm 14)
  (isa.mips::lbu :rt 16 :rs 7 :imm 14))

;; Program 6: EE RAM stores (exercises rec-emit-code-line-check + rec-emit-ram-write emission and decode)
(def-r59-prog *r59-ram-store*
  (isa.mips::sd  :rt 2 :rs 6 :imm 0)
  (isa.mips::sw  :rt 1 :rs 6 :imm 8)
  (isa.mips::sh  :rt 3 :rs 6 :imm 12)
  (isa.mips::sb  :rt 4 :rs 6 :imm 14))

;; Program 7: native DSUB (trapping 64-bit signed sub) in taken, not-taken, JAL, and JR delay slots
(def-r59-prog *r59-delay-dsub-taken*
  (isa.mips::beq  :rs 1 :rt 1 :offset 3)
  (isa.mips::dsub :rd 11 :rs 9 :rt 4))

(def-r59-prog *r59-delay-dsub-nottaken*
  (isa.mips::beq  :rs 1 :rt 2 :offset 3)
  (isa.mips::dsub :rd 11 :rs 9 :rt 4))

(def-r59-prog *r59-delay-dsub-jal*
  (isa.mips::jal  :target #x00000200)
  (isa.mips::dsub :rd 11 :rs 9 :rt 4))

(def-r59-prog *r59-delay-dsub-jr*
  (isa.mips::jr   :rs 6)
  (isa.mips::dsub :rd 11 :rs 9 :rt 4))

;;; ---- Runtime PPC64 execution harness (big-endian isa.ppc:ppu-run) ------------------------------

(declaim (type isa.ppc::ppu *ppu-cpu*)
         (type isa.mips::mips *mips-ref* *mips-got*)
         (type (simple-array u64 (18)) *ppc-saved*))
(defparameter *ppu-cpu* (isa.ppc::make-ppu))
(defparameter *mips-ref* (isa.mips::make-mips))
(defparameter *mips-got* (isa.mips::make-mips))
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
  (mem-write 8  (+ ctx-base (slot-offset isa.mips::mips exc)) (isa.mips::mips-exc cpu))
  nil)

(defun mips-sync-from-ppc (cpu ctx-base)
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
        (isa.mips::mips-exc cpu)  (mem-read 8  (+ ctx-base (slot-offset isa.mips::mips exc))))
  nil)

(defun r59-init-state (cpu pc)
  (declare (type isa.mips::mips cpu) (type u32 pc))
  (dotimes (g 32) (setf (aref (isa.mips::mips-gpr cpu) g) 0))
  (dotimes (c 32) (setf (aref (isa.mips::mips-cop0 cpu) c) 0))
  (setf (isa.mips::mips-hi cpu) #x1122334455667788
        (isa.mips::mips-lo cpu) #x99AABBCCDDEEFF00
        (isa.mips::mips-pc cpu) pc
        (isa.mips::mips-npc cpu) (wrap 32 (+ pc 4))
        (isa.mips::mips-nnpc cpu) (wrap 32 (+ pc 8))
        (isa.mips::mips-bd cpu) 0
        (isa.mips::mips-jmp cpu) 0
        (isa.mips::mips-exc cpu) 0)
  (setf (aref (isa.mips::mips-gpr cpu) 1) #x0000000012345678
        (aref (isa.mips::mips-gpr cpu) 2) #xFFFFFFFF87654321
        (aref (isa.mips::mips-gpr cpu) 3) #x00000000CAFEBABE
        (aref (isa.mips::mips-gpr cpu) 4) #x00000000000000A5
        (aref (isa.mips::mips-gpr cpu) 6) #x0000000000001000
        (aref (isa.mips::mips-gpr cpu) 7) #x0000000070000000)
  nil)

(declaim (type (simple-array u8 (16)) *r59-seed-bytes*))
(defparameter *r59-seed-bytes*
  (make-array 16 :element-type '(unsigned-byte 8)
                 :initial-contents '(#x21 #x43 #x65 #x87 #xEF #xCD #xAB #x89
                                     #x78 #x56 #x34 #x92 #xBE #xBA #xA5 #x7F)))

(defun r59-seed-ram (off)
  "seed 16 bytes of little-endian test data at both EE RAM OFF and PPC membase+OFF"
  (declare (type u32 off))
  (dotimes (i 16)
    (mem-write 8 (+ off i) (aref *r59-seed-bytes* i))
    (mem-write 8 (+ +ppc-mem-base+ off i) (aref *r59-seed-bytes* i)))
  nil)

(defun r59-diff-block (label words n spr-p)
  (declare (type string label) (type (simple-array u32 (32)) words) (type u32 n) (type u8 spr-p))
  (let* ((pc #x00000400) (phys #x400) (cpu *mips-ref*) (fails-before *fail-count*)
         (data-off (if (= spr-p 1) #x2000 #x1000))
         (mem-base (if (= spr-p 1) (wrap 64 (- (+ +ppc-mem-base+ #x2000) #x70000000)) +ppc-mem-base+)))
    (declare (type u32 pc phys fails-before data-off) (type u64 mem-base))
    ;; Install program in EE RAM (little-endian) and terminate with back-to-back JR $ra
    (dotimes (i n)
      (mem-write 32 (+ phys (* 4 i)) (bswap 32 (aref words i))))
    (mem-write 32 (+ phys (* 4 n)) (bswap 32 #x03E00008))
    (mem-write 32 (+ phys (* 4 (+ n 1))) (bswap 32 #x03E00008))
    ;; Zero data area and seed EE RAM loads region
    (dotimes (i #x40)
      (mem-write 8 (+ data-off i) 0)
      (mem-write 8 (+ +ppc-mem-base+ data-off i) 0))
    (when (= spr-p 0) (r59-seed-ram #x1000))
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
        (fail-hex label "unexpected R5900 fallback(s)" (- *rec-fallback* fb-before) 0))
      ;; Sync initial state to big-endian PPC64 memory, run emitted PPC64 block
      (r59-init-state cpu pc)
      (mips-sync-to-ppc cpu +ppc-ctx-base+)
      (let ((ran (ppc-exec-block label entry code-len +ppc-ctx-base+ mem-base)))
        (declare (type u32 ran))
        (unless (= ran n)
          (fail-hex label "returned insn count" ran n)))
      ;; Run reference R5900 interpreter
      (dotimes (i n) (isa.mips::r5900-step cpu))
      ;; Compare GPRs, PC, NPC, and data bytes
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
      (dotimes (i #x40)
        (let ((got (mem-read 8 (+ +ppc-mem-base+ data-off i)))
              (want (mem-read 8 (+ data-off i))))
          (unless (= got want)
            (fail-hex label "RAM byte mismatch" got want)))))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r5900 ") (host-write-string label) (host-newline)))
  nil)

(defun r59-decode-only (label words n)
  (declare (type string label) (type (simple-array u32 (32)) words) (type u32 n))
  (let ((pc #x00000400) (phys #x400) (fails-before *fail-count*))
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
      (unless (= len n)
        (fail-hex label "block len" len n))
      (unless (= *rec-fallback* fb-before)
        (fail-hex label "unexpected R5900 fallback(s)" (- *rec-fallback* fb-before) 0))
      (ppc-verify-decode label entry code-len))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r5900 ") (host-write-string label) (host-newline)))
  nil)

(define-needs-check ee-needs isa.mips::r5900 rec isa.mips::r5900-decode isa.mips::daddu :begin nil)
(define-needs-check ee-needs-la isa.mips::r5900 rec isa.mips::r5900-decode nil :begin nil :native rec-load-addr
  :what "load address")
(define-needs-check ee-needs-lv isa.mips::r5900 rec isa.mips::r5900-decode nil :begin nil :native rec-load-value
  :what "load value")
(define-needs-check ee-needs-sa isa.mips::r5900 rec isa.mips::r5900-decode nil :begin nil :native rec-store-addr
  :what "store address")
(define-needs-check ee-needs-sv isa.mips::r5900 rec isa.mips::r5900-decode nil :begin nil :native rec-store-value
  :what "store value")

(defun r59-test-vjoin ()
  "verify rec-vjoin-in and rec-vjoin-out on both aliased and unaliased R5900 128-bit GPRs (gpr + gprhi)"
  (let ((fails-before *fail-count*)
        (off-gpr (slot-offset isa.mips::mips gpr))
        (off-hi  (slot-offset isa.mips::mips gprhi)))
    (declare (type u32 fails-before off-gpr off-hi))
    (rec-reset)
    (setq *rec-gpr-base* off-gpr)
    (dotimes (g *rec-gprs-held*) (setf (aref *rec-uses* g) 0))
    (setq *rec-temps-max* 0)
    (rec-vbegin-block)
    ;; Make g=1 and g=4 hot so they get host GPR aliases; leave g=2 and g=3 unaliased in context memory
    (setq *rec-counting* 1)
    (rec-count 1) (rec-count 1)
    (rec-count 4) (rec-count 4)
    (setq *rec-counting* 0)
    (rec-choose-hot)
    (rec-choose-vhot)
    (unless (/= (aref *rec-alias* 1) +no-reg+) (fail-msg "vjoin" "g=1 expected aliased"))
    (unless (=  (aref *rec-alias* 2) +no-reg+) (fail-msg "vjoin" "g=2 expected unaliased"))
    (unless (=  (aref *rec-alias* 3) +no-reg+) (fail-msg "vjoin" "g=3 expected unaliased"))
    (unless (/= (aref *rec-alias* 4) +no-reg+) (fail-msg "vjoin" "g=4 expected aliased"))
    (setq *rec-dirty* 0 *rec-chain* 0 *rec-aot* 0 *rec-aot-internal* 0)
    (let ((entry (rec-emit-prologue)))
      (declare (type u32 entry))
      (rec-begin-insn)
      (rec-vec-begin)
      (let ((va (rec-vjoin-in 1 (+ off-hi 8)))
            (vb (rec-vjoin-in 2 (+ off-hi 16)))
            (vc (rec-vtemp)))
        (declare (type u8 va vb vc))
        (rec-ppc (ppcw vadduhm :vd vc :va va :vb vb))
        (rec-vjoin-out 3 (+ off-hi 24) vc)
        (rec-vjoin-out 4 (+ off-hi 32) vc)
        (rec-vtemp-free vc 255) (rec-vtemp-free vb 255) (rec-vtemp-free va 255))
      (rec-flush-dirty)
      (rec-mov-imm +ppc-a0+ 1)
      (rec-emit-epilogue)
      (let ((code-len (- *rec-pos* entry)))
        (declare (type u32 code-len))
        ;; g=1: hi=0001_0002_0003_FFFF, lo=0004_0005_0006_0007
        ;; g=2: hi=0010_0020_0030_0002, lo=0002_0003_0004_0005
        (mem-write 64 (+ +ppc-ctx-base+ off-gpr 8)  #x0004000500060007)
        (mem-write 64 (+ +ppc-ctx-base+ off-hi  8)  #x000100020003FFFF)
        (mem-write 64 (+ +ppc-ctx-base+ off-gpr 16) #x0002000300040005)
        (mem-write 64 (+ +ppc-ctx-base+ off-hi  16) #x0010002000300002)
        (mem-write 64 (+ +ppc-ctx-base+ off-gpr 24) 0)
        (mem-write 64 (+ +ppc-ctx-base+ off-hi  24) 0)
        (mem-write 64 (+ +ppc-ctx-base+ off-gpr 32) #xDEADBEEFCAFEBABE)
        (mem-write 64 (+ +ppc-ctx-base+ off-hi  32) #xDEADBEEFCAFEBABE)
        (let ((ran (ppc-exec-block "vjoin" entry code-len +ppc-ctx-base+ +ppc-mem-base+)))
          (declare (type u32 ran))
          (unless (= ran 1) (fail-hex "vjoin" "ret" ran 1)))
        ;; vadduhm: hi=0011_0022_0033_0001, lo=0006_0008_000A_000C
        (let ((lo3 (mem-read 64 (+ +ppc-ctx-base+ off-gpr 24)))
              (hi3 (mem-read 64 (+ +ppc-ctx-base+ off-hi  24)))
              (lo4 (mem-read 64 (+ +ppc-ctx-base+ off-gpr 32)))
              (hi4 (mem-read 64 (+ +ppc-ctx-base+ off-hi  32))))
          (declare (type u64 lo3 hi3 lo4 hi4))
          (unless (= lo3 #x00060008000A000C) (fail-hex "vjoin" "unaliased gpr[3]"   lo3 #x00060008000A000C))
          (unless (= hi3 #x0011002200330001) (fail-hex "vjoin" "unaliased gprhi[3]" hi3 #x0011002200330001))
          (unless (= lo4 #x00060008000A000C) (fail-hex "vjoin" "aliased gpr[4]"     lo4 #x00060008000A000C))
          (unless (= hi4 #x0011002200330001) (fail-hex "vjoin" "aliased gprhi[4]"   hi4 #x0011002200330001)))))
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r5900 vjoin") (host-newline)))
  nil)

(defun r59-check-delay-dsub (label prog overflow-p step-ret)
  "Compile a 2-instruction R5900 block (branch + native trapping DSUB delay slot) through real
   rec-translate-key -> rec-native -> rec-seed-join (*rec-slot-exit* = 1), execute the emitted
   PPC64 machine code in isa.ppc:ppu-run, and assert bit-exact guest state parity against
   r5900-step (+ r5900-take-exception on overflow), plus step()-returns-0 fallthrough exit."
  (declare (type string label) (type (simple-array u32 (32)) prog) (type u32 overflow-p step-ret))
  (let ((pc #x00000400) (phys #x400) (ref *mips-ref*) (got *mips-got*))
    (declare (type u32 pc phys))
    (dotimes (i 2)
      (mem-write 32 (+ phys (* 4 i)) (bswap 32 (aref prog i))))
    (mem-write 32 (+ phys 8) (bswap 32 #x03E00008))
    (mem-write 32 (+ phys 12) (bswap 32 #x03E00008))
    (rec-reset)
    (let* ((fb0 *rec-fallback*) (sn0 *rec-slots-native*)
           (slot (rec-translate-key pc pc 0))
           (entry (aref *rec-entry* slot))
           (len (aref *rec-len* slot))
           (code-len (- *rec-pos* entry)))
      (declare (type u32 slot entry len code-len) (type u64 fb0 sn0))
      (unless (= len 2) (fail-hex label "dsub-slot len" len 2))
      (unless (= *rec-fallback* fb0) (fail-hex label "dsub-slot unexpected fallback" (- *rec-fallback* fb0) 0))
      (unless (= *rec-slots-native* (+ sn0 1)) (fail-hex label "dsub-slot not native" (- *rec-slots-native* sn0) 1))
      (ppc-verify-decode label entry code-len)
      ;; Copy shared exit epilogue [0..entry) right before +ppc-code-base+ so slow-path rec-exit-with reaches it
      (dotimes (i entry)
        (mem-write 8 (+ (- +ppc-code-base+ entry) i) (aref *rec-code* i)))
      ;; Seed operands: overflow-p=1 computes INT64_MAX - (-1) (64-bit signed overflow); overflow-p=0 computes 100 - 42
      (r59-init-state ref pc)
      (if (= overflow-p 1)
          (setf (aref (isa.mips::mips-gpr ref) 9) #x7FFFFFFFFFFFFFFF
                (aref (isa.mips::mips-gpr ref) 4) #xFFFFFFFFFFFFFFFF)
          (setf (aref (isa.mips::mips-gpr ref) 9) 100
                (aref (isa.mips::mips-gpr ref) 4) 42))
      (setf (aref (isa.mips::mips-gpr ref) 11) #x000000000000BEEF
            (aref (isa.mips::mips-gpr ref) 31) #x000000000000CAFE)
      (mips-sync-to-ppc ref +ppc-ctx-base+)
      (setq *ppc-step-calls* 0 *ppc-step-ret* step-ret)
      (let ((ran (ppc-exec-block label entry code-len +ppc-ctx-base+ +ppc-mem-base+)))
        (declare (type u32 ran))
        (unless (= ran 2) (fail-hex label "dsub-slot ran" ran 2))
        (unless (= *ppc-step-calls* overflow-p)
          (fail-hex label "dsub-slot fallback calls" *ppc-step-calls* overflow-p)))
      ;; Reference interpreter
      (isa.mips::r5900-step ref)
      (isa.mips::r5900-step ref)
      (when (= overflow-p 1)
        (let ((e (isa.mips::mips-exc ref)))
          (declare (type u8 e))
          (unless (/= e 0) (fail-hex label "dsub-slot ref did not trap" e 4))
          (isa.mips::r5900-take-exception ref (isa.mips::r5900-exc-code e))))
      (mips-sync-from-ppc got +ppc-ctx-base+)
      (dotimes (g 32)
        (let ((gv (aref (isa.mips::mips-gpr got) g))
              (wv (aref (isa.mips::mips-gpr ref) g)))
          (unless (= gv wv) (fail-hex label "dsub-slot GPR mismatch" gv wv))))
      (when (= overflow-p 1)
        (unless (= (aref (isa.mips::mips-gpr got) 11) #x000000000000BEEF)
          (fail-hex label "dsub-slot dst r11 modified" (aref (isa.mips::mips-gpr got) 11) #x000000000000BEEF)))
      (unless (= (isa.mips::mips-pc got) (isa.mips::mips-pc ref))
        (fail-hex label "dsub-slot pc" (isa.mips::mips-pc got) (isa.mips::mips-pc ref)))
      (unless (= (isa.mips::mips-npc got) (isa.mips::mips-npc ref))
        (fail-hex label "dsub-slot npc" (isa.mips::mips-npc got) (isa.mips::mips-npc ref)))
      (unless (= (isa.mips::mips-bd got) (isa.mips::mips-bd ref))
        (fail-hex label "dsub-slot bd" (isa.mips::mips-bd got) (isa.mips::mips-bd ref)))
      (unless (= (isa.mips::mips-jmp got) (isa.mips::mips-jmp ref))
        (fail-hex label "dsub-slot jmp" (isa.mips::mips-jmp got) (isa.mips::mips-jmp ref)))
      (unless (= (isa.mips::mips-exc got) (isa.mips::mips-exc ref))
        (fail-hex label "dsub-slot exc" (isa.mips::mips-exc got) (isa.mips::mips-exc ref)))
      (when (= overflow-p 1)
        (unless (= (isa.mips::mips-nnpc got) (isa.mips::mips-nnpc ref))
          (fail-hex label "dsub-slot nnpc" (isa.mips::mips-nnpc got) (isa.mips::mips-nnpc ref)))
        (let ((got-sr (aref (isa.mips::mips-cop0 got) 12))
              (want-sr (aref (isa.mips::mips-cop0 ref) 12))
              (got-cause (aref (isa.mips::mips-cop0 got) 13))
              (want-cause (aref (isa.mips::mips-cop0 ref) 13))
              (got-epc (aref (isa.mips::mips-cop0 got) 14))
              (want-epc (aref (isa.mips::mips-cop0 ref) 14)))
          (unless (= got-sr want-sr) (fail-hex label "dsub-slot COP0.SR" got-sr want-sr))
          (unless (= got-cause want-cause) (fail-hex label "dsub-slot COP0.Cause" got-cause want-cause))
          (unless (= got-epc want-epc) (fail-hex label "dsub-slot COP0.EPC" got-epc want-epc))
          (unless (= (logand got-cause #x7C) #x30)
            (fail-hex label "dsub-slot Cause.ExcCode != Ov(12)" got-cause #x30))))))
  nil)

(defun r59-test-delay-dsub-ovf (label)
  "End-to-end PPC64 execution test of real generated native DSUB inside taken, not-taken, JAL,
   and JR delay slots (hot path, overflow slow path through rec-seed-join, step()-returns-0 exit,
   and *rec-br-kept* preservation across rec-emit-one of native DSUB)."
  (declare (type string label))
  (let ((fails-before *fail-count*))
    (declare (type u32 fails-before))
    ;; Install PPC64 HLE fallback thunk at +ppc-step-pc+: hletrap 1 (#x04000001); blr (#x4E800020)
    ;; and ELFv1 OPD at +ppc-step-opd+ -> (+ppc-step-pc+, TOC sentinel)
    (mem-write 32 +ppc-step-pc+ #x04000001)
    (mem-write 32 (+ +ppc-step-pc+ 4) #x4E800020)
    (mem-write 64 +ppc-step-opd+ +ppc-step-pc+)
    (mem-write 64 (+ +ppc-step-opd+ 8) #x1122334455667788)
    ;; Verify *rec-br-kept* = 1 survives real rec-emit-one of native DSUB in a conditional delay slot
    (let ((pc #x00000400))
      (declare (type u32 pc))
      (rec-reset)
      (rec-block-begin pc)
      (rec-emit-prologue)
      (setq *rec-insn-pc* pc *rec-insn-index* 0)
      (rec-emit-one pc 0 (aref *r59-delay-dsub-taken* 0))
      (unless (= *rec-br-kept* 1) (fail-hex label "pre-dsub *rec-br-kept*" *rec-br-kept* 1))
      (setq *rec-insn-pc* (+ pc 4) *rec-insn-index* 1)
      (unless (rec-emit-one (+ pc 4) 1 (aref *r59-delay-dsub-taken* 1))
        (fail-msg label "rec-emit-one did not compile DSUB delay slot natively"))
      (unless (= *rec-br-kept* 1) (fail-hex label "post-dsub *rec-br-kept* clobbered" *rec-br-kept* 1)))
    ;; 1. Hot-path (no overflow, 0 fallbacks) across all 4 branch kinds
    (r59-check-delay-dsub "hot-dsub-taken"    *r59-delay-dsub-taken*    0 1)
    (r59-check-delay-dsub "hot-dsub-nottaken" *r59-delay-dsub-nottaken* 0 1)
    (r59-check-delay-dsub "hot-dsub-jal"      *r59-delay-dsub-jal*      0 1)
    (r59-check-delay-dsub "hot-dsub-jr"       *r59-delay-dsub-jr*       0 1)
    ;; 2. Overflow slow path (step returns 1 -> exception exit) across all 4 branch kinds
    (r59-check-delay-dsub "ovf-dsub-taken"    *r59-delay-dsub-taken*    1 1)
    (r59-check-delay-dsub "ovf-dsub-nottaken" *r59-delay-dsub-nottaken* 1 1)
    (r59-check-delay-dsub "ovf-dsub-jal"      *r59-delay-dsub-jal*      1 1)
    (r59-check-delay-dsub "ovf-dsub-jr"       *r59-delay-dsub-jr*       1 1)
    ;; 3. step()-returns-0 fallthrough exit check across all 4 branch kinds (must still exit cleanly, ran=2)
    (r59-check-delay-dsub "ret0-dsub-taken"    *r59-delay-dsub-taken*    1 0)
    (r59-check-delay-dsub "ret0-dsub-nottaken" *r59-delay-dsub-nottaken* 1 0)
    (r59-check-delay-dsub "ret0-dsub-jal"      *r59-delay-dsub-jal*      1 0)
    (r59-check-delay-dsub "ret0-dsub-jr"       *r59-delay-dsub-jr*       1 0)
    (when (= *fail-count* fails-before)
      (setq *pass-count* (+ *pass-count* 1))
      (host-write-string "ok r5900 ") (host-write-string label) (host-newline)))
  nil)

(define-entry main "main" ()
  (r59-diff-block "alu" *r59-alu* 20 0)
  (r59-diff-block "br-taken" *r59-br-taken* 3 0)
  (r59-diff-block "br-nottaken" *r59-br-nottaken* 3 0)
  (r59-diff-block "loads" *r59-loads* 7 0)
  (r59-diff-block "spr" *r59-spr* 11 1)
  (r59-decode-only "ram-store-decode" *r59-ram-store* 4)
  (r59-test-vjoin)
  (r59-test-delay-dsub-ovf "delay-dsub-ovf")
  (ee-needs)
  (ee-needs-la)
  (ee-needs-lv)
  (ee-needs-sa)
  (ee-needs-sv)
  (host-write-string "rec_r5900_ppc: ") (host-write-udec *pass-count*)
  (host-write-string " passed, ") (host-write-udec *fail-count*)
  (host-write-string " failed") (host-newline)
  nil)

#-ctil (main)
