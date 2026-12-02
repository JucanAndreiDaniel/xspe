;;;; sys.lisp - AArch32 at EL0's system instructions: the status register moves, the hints, SVC, BKPT and UDF.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; As int.lisp. At EL0 MRS reads the APSR: N Z C V Q and GE, with the bits
;;;; the Arm ARM makes UNKNOWN there (22, 9-6, 4-0) (undefined); SSBS and
;;;; DIT are not described (0). MSR writes the APSR: N Z C V Q where
;;;; mask<3>, GE where mask<2>; the other bytes are a privileged mode's
;;;; (CPSRWriteByInstr ignores them at EL0). The SPSR forms are UNPREDICTABLE
;;;; in User mode. The hints do nothing here: YIELD, WFE, WFI, SEV and SEVL
;;;; are a machine's to give a meaning (a candidate, README.md), and the
;;;; preloads are hints to the memory system.

(in-package :isa.a32)

;; MRS ([instrs32] MRS_Op_AS): the APSR
(defmacro mrs-op (d)
  `(set-r ,d (logior (logand (reg cpsr) #xF80F0000)
                     (ash (undefined 1) 22) (ash (undefined 4) 6) (undefined 5))))

;; MSR ([instrs32] MSR_i_Op_AS, MSR_r_Op_AS): CPSRWriteByInstr at EL0
(defmacro msr-op (value mask)
  (let ((v (gensym "V")) (k (gensym "K")))
    `(let ((,v ,value) (,k ,mask))
       (when (= (bit-at ,k 3) 1)
         (set-reg-fields cpsr n (bit-at ,v 31) z (bit-at ,v 30) c (bit-at ,v 29) v (bit-at ,v 28) q (bit-at ,v 27)))
       (when (= (bit-at ,k 2) 1)
         (set-reg-field cpsr ge (bit-field ,v 16 4))))))

;;; ---- A32 ------------------------------------------------------------------------------
(defa32 mrs-a1 (if (or (= rd 15) (= r 1)) (raise :unpredictable) (mrs-op rd)))
;; mask 0000 with R 0 is a hint's encoding, taken first
(defa32 msr-i-a1 (if (or (= mask 0) (= r 1)) (raise :unpredictable) (msr-op (imm-a32) mask)))
(defa32 msr-r-a1 (if (or (= mask 0) (= rn 15) (= r 1)) (raise :unpredictable) (msr-op (r rn) mask)))

(defa32 nop-a1)
(defa32 yield-a1)
(defa32 wfe-a1)
(defa32 wfi-a1)
(defa32 sev-a1)
(defa32 sevl-a1)
;; PLD, PLDW, PLI: no access; PLD (register)'s Rm 15, and Rn 15 for PLDW, are UNPREDICTABLE
(defa32 pld-i-a1)
(defa32 pld-l-a1)
(defa32 pld-r-a1 (when (or (= rm 15) (and (= rn 15) (= r 0))) (raise :unpredictable)))
(defa32 pli-i-a1)
(defa32 pli-r-a1 (when (= rm 15) (raise :unpredictable)))

;; SVC ([instrs32] SVC_Op_A): AArch32_CallSupervisor; the immediate stays in the word
(defa32 svc-a1 (raise :syscall))
;; BKPT: unconditional (cond must be 1110, else UNPREDICTABLE)
(defa32 bkpt-a1 (if (/= cond 14) (raise :unpredictable) (raise :breakpoint)))
(defa32 udf-a1 (raise :illegal))
