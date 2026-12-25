;;;; flow.lisp - OpenRISC 1000 jumps, branches (delay slot / no-delay), traps, sync and custom.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.or1k)

(defmacro or1k-branch (target)
  `(feature-case
     (:delay-slot (branch-to ,target))
     (t (branch-now ,target))))

(defmacro or1k-link ()
  `(feature-case
     (:delay-slot (link-address))
     (t (wrap 32 (+ (insn-pc) 4)))))

;;; ---- jumps and branches ---------------------------------------------------

(defor1k l-j (:asm "l.j" (rel26 disp26)) (:doc "Jump")
  (or1k-branch (pc-rel (ash (sext 26 disp26) 2))))

(defor1k l-jal (:asm "l.jal" (rel26 disp26)) (:doc "Jump and Link")
  (set-reg gpr 9 (or1k-link))
  (or1k-branch (pc-rel (ash (sext 26 disp26) 2))))

(defor1k l-jr (:asm "l.jr" rb) (:doc "Jump Register")
  (or1k-branch (reg gpr rb)))

(defor1k l-jalr (:asm "l.jalr" rb) (:doc "Jump and Link Register")
  (let ((target (reg gpr rb)))
    (set-reg gpr 9 (or1k-link))
    (or1k-branch target)))

(defor1k l-bf (:asm "l.bf" (rel26 disp26)) (:doc "Branch if Flag Set")
  (when (/= (reg-field sr f) 0)
    (or1k-branch (pc-rel (ash (sext 26 disp26) 2)))))

(defor1k l-bnf (:asm "l.bnf" (rel26 disp26)) (:doc "Branch if No Flag")
  (when (= (reg-field sr f) 0)
    (or1k-branch (pc-rel (ash (sext 26 disp26) 2)))))

;;; ---- system, exception return, barriers, nop and custom -------------------

(defor1k l-rfe (:asm "l.rfe") (:doc "Return From Exception (privileged)")
  (if (= (or1k-supervisor-p cpu) 0)
      (raise :illegal)
      (progn
        (set-reg sr (logior (reg esr) +sr-fo+))
        (setf (or1k-jmp cpu) 0)
        (branch-now (reg epcr)))))

(defor1k l-sys (:asm "l.sys" uimm16) (:doc "System Call")
  (let ((in-slot (/= (or1k-jmp cpu) 0)))
    (setf (or1k-trap-imm cpu) uimm16
          (or1k-epcr cpu) (if in-slot (wrap 32 (- (insn-pc) 4)) (wrap 32 (+ (insn-pc) 4)))
          (or1k-esr cpu) (logior (reg sr) +sr-fo+)))
  (raise :sys))

(defor1k l-trap (:asm "l.trap" uimm16) (:doc "Trap")
  (let ((in-slot (/= (or1k-jmp cpu) 0)))
    (setf (or1k-trap-imm cpu) uimm16
          (or1k-epcr cpu) (if in-slot (wrap 32 (- (insn-pc) 4)) (insn-pc))
          (or1k-esr cpu) (logior (reg sr) +sr-fo+)))
  (raise :trap))

(defor1k l-msync (:asm "l.msync") (:doc "Memory Synchronization")
  (setf (or1k-sync-count cpu) (wrap 32 (+ (or1k-sync-count cpu) 1))))
(defor1k l-psync (:asm "l.psync") (:doc "Pipeline Synchronization")
  (setf (or1k-sync-count cpu) (wrap 32 (+ (or1k-sync-count cpu) 1))))
(defor1k l-csync (:asm "l.csync") (:doc "Context Synchronization")
  (setf (or1k-sync-count cpu) (wrap 32 (+ (or1k-sync-count cpu) 1))))
(defor1k l-nop-imm (:asm "l.nop" uimm16) (:doc "No Operation") (declare (ignore uimm16)) nil)

(defor1k l-cust1 (:asm "l.cust1") (:doc "Custom Instruction 1") (raise :cust))
(defor1k l-cust2 (:asm "l.cust2") (:doc "Custom Instruction 2") (raise :cust))
(defor1k l-cust3 (:asm "l.cust3") (:doc "Custom Instruction 3") (raise :cust))
(defor1k l-cust4 (:asm "l.cust4") (:doc "Custom Instruction 4") (raise :cust))
(defor1k l-cust5 (:asm "l.cust5") (:doc "Custom Instruction 5") (raise :cust))
(defor1k l-cust6 (:asm "l.cust6") (:doc "Custom Instruction 6") (raise :cust))
(defor1k l-cust7 (:asm "l.cust7") (:doc "Custom Instruction 7") (raise :cust))
(defor1k l-cust8 (:asm "l.cust8") (:doc "Custom Instruction 8") (raise :cust))
