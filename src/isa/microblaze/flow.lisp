;;;; flow.lisp - MicroBlaze branches (with and without delay slots), break and returns.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [MBREF] chapter 5 (Instruction Set): 42 control-flow instructions.
;;;; Non-delay branches use BRANCH-NOW (redirecting NPC immediately); delay-slot
;;;; branches (*d / rt*d) use BRANCH-TO (executing the following instruction
;;;; before transferring control). Link branches store the branch PC into rD.

(in-package :isa.microblaze)

;;; ---- Conditional Register Branches (no delay slot) ------------------------

(defmb beq (:asm "beq" ra rb) (:doc "Branch if Equal to Zero")
  (when (= (reg gpr ra) 0)
    (branch-now (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb bne (:asm "bne" ra rb) (:doc "Branch if Not Equal to Zero")
  (when (/= (reg gpr ra) 0)
    (branch-now (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb blt (:asm "blt" ra rb) (:doc "Branch if Less Than Zero")
  (when (< (sext 32 (reg gpr ra)) 0)
    (branch-now (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb ble (:asm "ble" ra rb) (:doc "Branch if Less Than or Equal to Zero")
  (when (<= (sext 32 (reg gpr ra)) 0)
    (branch-now (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb bgt (:asm "bgt" ra rb) (:doc "Branch if Greater Than Zero")
  (when (> (sext 32 (reg gpr ra)) 0)
    (branch-now (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb bge (:asm "bge" ra rb) (:doc "Branch if Greater Than or Equal to Zero")
  (when (>= (sext 32 (reg gpr ra)) 0)
    (branch-now (wrap 32 (+ (insn-pc) (reg gpr rb))))))

;;; ---- Conditional Register Branches (with delay slot) ----------------------

(defmb beqd (:asm "beqd" ra rb) (:doc "Branch if Equal to Zero with Delay Slot")
  (when (= (reg gpr ra) 0)
    (branch-to (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb bned (:asm "bned" ra rb) (:doc "Branch if Not Equal to Zero with Delay Slot")
  (when (/= (reg gpr ra) 0)
    (branch-to (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb bltd (:asm "bltd" ra rb) (:doc "Branch if Less Than Zero with Delay Slot")
  (when (< (sext 32 (reg gpr ra)) 0)
    (branch-to (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb bled (:asm "bled" ra rb) (:doc "Branch if Less Than or Equal to Zero with Delay Slot")
  (when (<= (sext 32 (reg gpr ra)) 0)
    (branch-to (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb bgtd (:asm "bgtd" ra rb) (:doc "Branch if Greater Than Zero with Delay Slot")
  (when (> (sext 32 (reg gpr ra)) 0)
    (branch-to (wrap 32 (+ (insn-pc) (reg gpr rb))))))

(defmb bged (:asm "bged" ra rb) (:doc "Branch if Greater Than or Equal to Zero with Delay Slot")
  (when (>= (sext 32 (reg gpr ra)) 0)
    (branch-to (wrap 32 (+ (insn-pc) (reg gpr rb))))))

;;; ---- Conditional Immediate Branches (no delay slot) -----------------------

(defmb beqi (:asm "beqi" ra (rel16 imm)) (:doc "Branch Immediate if Equal to Zero")
  (when (= (reg gpr ra) 0)
    (branch-now (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb bnei (:asm "bnei" ra (rel16 imm)) (:doc "Branch Immediate if Not Equal to Zero")
  (when (/= (reg gpr ra) 0)
    (branch-now (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb blti (:asm "blti" ra (rel16 imm)) (:doc "Branch Immediate if Less Than Zero")
  (when (< (sext 32 (reg gpr ra)) 0)
    (branch-now (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb blei (:asm "blei" ra (rel16 imm)) (:doc "Branch Immediate if Less Than or Equal to Zero")
  (when (<= (sext 32 (reg gpr ra)) 0)
    (branch-now (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb bgti (:asm "bgti" ra (rel16 imm)) (:doc "Branch Immediate if Greater Than Zero")
  (when (> (sext 32 (reg gpr ra)) 0)
    (branch-now (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb bgei (:asm "bgei" ra (rel16 imm)) (:doc "Branch Immediate if Greater Than or Equal to Zero")
  (when (>= (sext 32 (reg gpr ra)) 0)
    (branch-now (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

;;; ---- Conditional Immediate Branches (with delay slot) ---------------------

(defmb beqid (:asm "beqid" ra (rel16 imm)) (:doc "Branch Immediate if Equal to Zero with Delay")
  (when (= (reg gpr ra) 0)
    (branch-to (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb bneid (:asm "bneid" ra (rel16 imm)) (:doc "Branch Immediate if Not Equal to Zero with Delay")
  (when (/= (reg gpr ra) 0)
    (branch-to (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb bltid (:asm "bltid" ra (rel16 imm)) (:doc "Branch Immediate if Less Than Zero with Delay")
  (when (< (sext 32 (reg gpr ra)) 0)
    (branch-to (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb bleid (:asm "bleid" ra (rel16 imm)) (:doc "Branch Immediate if Less/Equal Zero with Delay")
  (when (<= (sext 32 (reg gpr ra)) 0)
    (branch-to (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb bgtid (:asm "bgtid" ra (rel16 imm)) (:doc "Branch Immediate if Greater Than Zero with Delay")
  (when (> (sext 32 (reg gpr ra)) 0)
    (branch-to (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

(defmb bgeid (:asm "bgeid" ra (rel16 imm)) (:doc "Branch Immediate if Greater/Equal Zero with Delay")
  (when (>= (sext 32 (reg gpr ra)) 0)
    (branch-to (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm))))))

;;; ---- Unconditional Register Branches --------------------------------------

(defmb br (:asm "br" rb) (:doc "Branch Unconditional")
  (declare (ignore rd))
  (branch-now (wrap 32 (+ (insn-pc) (reg gpr rb)))))

(defmb bra (:asm "bra" rb) (:doc "Branch Absolute")
  (declare (ignore rd))
  (branch-now (reg gpr rb)))

(defmb brd (:asm "brd" rb) (:doc "Branch Unconditional with Delay Slot")
  (declare (ignore rd))
  (branch-to (wrap 32 (+ (insn-pc) (reg gpr rb)))))

(defmb brad (:asm "brad" rb) (:doc "Branch Absolute with Delay Slot")
  (declare (ignore rd))
  (branch-to (reg gpr rb)))

(defmb brld (:asm "brld" rd rb) (:doc "Branch and Link with Delay Slot")
  (set-reg gpr rd (insn-pc))
  (branch-to (wrap 32 (+ (insn-pc) (reg gpr rb)))))

(defmb brald (:asm "brald" rd rb) (:doc "Branch Absolute and Link with Delay Slot")
  (set-reg gpr rd (insn-pc))
  (branch-to (reg gpr rb)))

;;; ---- Unconditional Immediate Branches -------------------------------------

(defmb bri (:asm "bri" (rel16 imm)) (:doc "Branch Immediate")
  (declare (ignore rd))
  (branch-now (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm)))))

(defmb brai (:asm "brai" (abs16 imm)) (:doc "Branch Absolute Immediate")
  (declare (ignore rd))
  (branch-now (mb-typeb-imm cpu imm)))

(defmb brid (:asm "brid" (rel16 imm)) (:doc "Branch Immediate with Delay Slot")
  (declare (ignore rd))
  (branch-to (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm)))))

(defmb braid (:asm "braid" (abs16 imm)) (:doc "Branch Absolute Immediate with Delay Slot")
  (declare (ignore rd))
  (branch-to (mb-typeb-imm cpu imm)))

(defmb brlid (:asm "brlid" rd (rel16 imm)) (:doc "Branch Immediate and Link with Delay Slot")
  (set-reg gpr rd (insn-pc))
  (branch-to (wrap 32 (+ (insn-pc) (mb-typeb-imm cpu imm)))))

(defmb bralid (:asm "bralid" rd (abs16 imm)) (:doc "Branch Absolute Immediate and Link with Delay Slot")
  (set-reg gpr rd (insn-pc))
  (branch-to (mb-typeb-imm cpu imm)))

;;; ---- Software Break and Delay-Slot Returns --------------------------------

(defmb brk (:asm "brk" rd rb) (:doc "Software Break (privileged; sets MSR.BIP, enters kernel/real, links PC)")
  (mb-priv-check
    (let ((target (reg gpr rb)))
      (set-reg gpr rd (insn-pc))
      (mb-msr-enter-mode :set #x0008 :clear 0)
      (branch-now target))))

(defmb brki (:asm "brki" rd (abs16 imm)) (:doc "Software Break Immediate (user vector #x08 or break vector)")
  (let ((target (mb-typeb-imm cpu imm)))
    (if (and (/= (reg-field msr um) 0) (/= target #x08) (/= target #x18))
        (raise :privileged)
        (progn
          (set-reg gpr rd (insn-pc))
          (if (= target #x08)
              (mb-msr-enter-mode :set 0 :clear 0)
              (mb-msr-enter-mode :set #x0008 :clear 0))
          (branch-now target)))))

(defmb rtbd (:asm "rtbd" ra (imm16 imm)) (:doc "Return from Break with Delay Slot (privileged)")
  (mb-priv-check
    (mb-msr-return-mode :set 0 :clear #x0008)
    (branch-to (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))))))

(defmb rtid (:asm "rtid" ra (imm16 imm)) (:doc "Return from Interrupt with Delay Slot (privileged)")
  (mb-priv-check
    (mb-msr-return-mode :set #x0002 :clear 0)
    (branch-to (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))))))

(defmb rted (:asm "rted" ra (imm16 imm)) (:doc "Return from Exception with Delay Slot (privileged)")
  (mb-priv-check
    (mb-msr-return-mode :set #x0100 :clear #x0200)
    (branch-to (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm))))))

(defmb rtsd (:asm "rtsd" ra (imm16 imm)) (:doc "Return from Subroutine with Delay Slot")
  (branch-to (wrap 32 (+ (reg gpr ra) (mb-typeb-imm cpu imm)))))
