;;;; flow.lisp - SPARC v7/v8/v9 control flow: CALL, Bicc/BPcc/BPr/FBfcc/FBPfcc
;;;;             with delay slots and annulling, JMPL, RETT, RETURN, Tcc, ILLTRAP, DONE/RETRY.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.sparc)

;;; ---- Branch helper with exact SPARC delay-slot & annul semantics -----------
;;;
;;; Unconditional branches (cond = 8 = ALWAYS, cond = 0 = NEVER):
;;;   BA/FBA   (cond=8, a=0): taken, delay slot executes -> (branch-to target)
;;;   BA,a     (cond=8, a=1): taken, delay slot ANNULLED -> (branch-now target)
;;;   BN/FBN   (cond=0, a=0): not taken, delay slot executes -> fall through
;;;   BN,a     (cond=0, a=1): not taken, delay slot ANNULLED -> (nullify)
;;; Conditional branches (cond != 0 and cond != 8, or any BPr):
;;;   taken (a=0 or a=1):     delay slot executes -> (branch-to target)
;;;   not taken (a=0):        delay slot executes -> fall through
;;;   not taken (a=1):        delay slot ANNULLED -> (nullify)

(defmacro sparc-branch-cond (cond-val uncond-p a target)
  (let ((tv (gensym "TGT")) (cv (gensym "COND")))
    `(let ((,cv ,cond-val) (,tv (sparc-mask-addr ,target)))
       (cond
         ((/= ,cv 0)
          (if (and ,uncond-p (/= ,a 0))
              (branch-now ,tv)
              (branch-to ,tv)))
         ((/= ,a 0)
          (nullify))))))

;;; ---- CALL (Format 1) -------------------------------------------------------

(defsparc call (:asm "call" (rel30 disp30)) (:doc "Call and Link (saves PC into %o7, delay slot)")
  (rset 15 (insn-pc))
  (branch-to (sparc-mask-addr (pc-rel (ash (sext 30 disp30) 2)))))

;;; ---- ILLTRAP / UNIMP (Format 2, op2=0) -------------------------------------

(defsparc illtrap (:asm "illtrap" const22) (:doc "Illegal Instruction Trap")
  (setf (sparc-trap-num cpu) (logand const22 #xFFFF))
  (raise :illegal))

;;; ---- Integer & FP Branches (Format 2) --------------------------------------

(defsparc bicc (:asm "bicc" a cond (rel22 disp22)) (:doc "Branch on Integer Condition Codes (icc)")
  (let ((taken (sparc-eval-icond cond (bit-field (sparc-ccr cpu) 0 4)))
        (uncond (or (= cond 0) (= cond 8))))
    (sparc-branch-cond taken uncond a (pc-rel (ash (sext 22 disp22) 2)))))

(defsparc bpcc (:asm "bpcc" a cond cc1 cc0 p (rel19 disp19)) (:doc "Branch on Integer CC with Prediction (v9)")
  (declare (ignore p))
  (let ((cc (logior (ash cc1 1) cc0)))
    (cond
      ((or (= cc 1) (= cc 3)) (raise :illegal))
      (t (let ((taken (sparc-eval-icond cond (if (= cc 0)
                                                 (bit-field (sparc-ccr cpu) 0 4)
                                                 (bit-field (sparc-ccr cpu) 4 4))))
               (uncond (or (= cond 0) (= cond 8))))
           (sparc-branch-cond taken uncond a (pc-rel (ash (sext 19 disp19) 2))))))))

(defsparc bpr (:asm "bpr" a rcond p rs1 (rel16 d16hi d16lo)) (:doc "Branch on Integer Register with Prediction (v9)")
  (declare (ignore p))
  (if (or (= rcond 0) (= rcond 4))
      (raise :illegal)
      (let ((taken (sparc-eval-rcond rcond (rget rs1)))
            (disp (sext 16 (logior (ash d16hi 14) d16lo))))
        (sparc-branch-cond taken nil a (pc-rel (ash disp 2))))))

(defsparc fbfcc (:asm "fbfcc" a cond (rel22 disp22)) (:doc "Branch on FP Condition Codes (fcc0)")
  (let ((taken (sparc-eval-fcond cond (sparc-get-fcc cpu 0)))
        (uncond (or (= cond 0) (= cond 8))))
    (sparc-branch-cond taken uncond a (pc-rel (ash (sext 22 disp22) 2)))))

(defsparc fbpfcc (:asm "fbpfcc" a cond cc1 cc0 p (rel19 disp19)) (:doc "Branch on FP CC with Prediction (v9)")
  (declare (ignore p))
  (let* ((fccn (logior (ash cc1 1) cc0))
         (taken (sparc-eval-fcond cond (sparc-get-fcc cpu fccn)))
         (uncond (or (= cond 0) (= cond 8))))
    (sparc-branch-cond taken uncond a (pc-rel (ash (sext 19 disp19) 2)))))

;;; ---- JMPL, RETT (v8), RETURN (v9) ------------------------------------------

(defsparc jmpl-r (:asm "jmpl" rs1 rs2 rd) (:doc "Jump and Link (register)")
  (let ((target (sparc-mask-addr (+ (rget rs1) (rget rs2)))))
    (if (/= (logand target 3) 0)
        (raise :mem-not-aligned)
        (progn (rset rd (insn-pc))
               (branch-to target)))))

(defsparc jmpl-i (:asm "jmpli" rs1 (simm simm13) rd) (:doc "Jump and Link (immediate)")
  (let ((target (sparc-mask-addr (+ (rget rs1) (sparc-op2-i)))))
    (if (/= (logand target 3) 0)
        (raise :mem-not-aligned)
        (progn (rset rd (insn-pc))
               (branch-to target)))))

(defmacro sparc-do-rett (target-form)
  `(sparc-require-priv
     (let ((psr (sparc-psr cpu))
           (target (sparc-mask-addr ,target-form)))
       (cond
         ;; SPARC v8 RETT with ET=1 raises illegal_instruction ([SPARC8] B.27)
         ((/= (bit-at psr 5) 0) (raise :illegal))
         ((/= (logand target 3) 0) (raise :mem-not-aligned))
         ((/= (sparc-restore-window cpu) 0)
          (let* ((npsr (sparc-psr cpu))
                 (ps (bit-at npsr 6)))
            (setf (sparc-psr cpu) (logior (logand npsr #xFFFFFF7F) (ash ps 7) #x20)))
          (branch-to target))))))

(defsparc rett-r (:asm "rett" rs1 rs2) (:doc "Return from Trap (register, v8, privileged)")
  (sparc-do-rett (+ (rget rs1) (rget rs2))))

(defsparc rett-i (:asm "retti" rs1 (simm simm13)) (:doc "Return from Trap (immediate, v8, privileged)")
  (sparc-do-rett (+ (rget rs1) (sparc-op2-i))))

(defsparc return-r (:asm "return" rs1 rs2) (:doc "Return from Subroutine with Window Restore (register, v9)")
  (declare (ignore ign))
  (let ((target (sparc-mask-addr (+ (rget rs1) (rget rs2)))))
    (if (/= (logand target 3) 0)
        (raise :mem-not-aligned)
        (when (/= (sparc-restore-window cpu) 0)
          (branch-to target)))))

(defsparc return-i (:asm "returni" rs1 (simm simm13)) (:doc "Return from Subroutine with Window Restore (immediate, v9)")
  (declare (ignore ign))
  (let ((target (sparc-mask-addr (+ (rget rs1) (sparc-op2-i)))))
    (if (/= (logand target 3) 0)
        (raise :mem-not-aligned)
        (when (/= (sparc-restore-window cpu) 0)
          (branch-to target)))))

;;; ---- Software Trap on Integer Condition Codes (Tcc) ------------------------

(defun sparc-do-tcc (cpu cond cc1 cc0 trap-val)
  (declare (type sparc cpu) (type (unsigned-byte 8) cond cc1 cc0) (type (unsigned-byte 64) trap-val))
  (let ((cc (if (sparc-v9-p) (logior (ash cc1 1) cc0) 0)))
    (cond
      ((or (= cc 1) (= cc 3)) (with-isa (sparc) (raise :illegal)))
      ((/= (sparc-eval-icond cond (if (= cc 0)
                                      (bit-field (sparc-ccr cpu) 0 4)
                                      (bit-field (sparc-ccr cpu) 4 4)))
           0)
       (setf (sparc-trap-num cpu) (logand trap-val #x7F))
       (with-isa (sparc) (raise :trap)))))
  nil)

(defsparc tcc-r (:asm "tcc" cond cc1 cc0 rs1 rs2) (:doc "Trap on Integer Condition Codes (register)")
  (sparc-do-tcc cpu cond cc1 cc0 (+ (rget rs1) (rget rs2))))

(defsparc tcc-i (:asm "tcci" cond cc1 cc0 rs1 swtrap) (:doc "Trap on Integer Condition Codes (immediate)")
  (sparc-do-tcc cpu cond cc1 cc0 (+ (rget rs1) swtrap)))

;;; ---- DONE & RETRY (v9 trap return, no delay slot) --------------------------

(defun sparc-restore-tstate (cpu use-tnpc)
  "Restore CWP, PSTATE, ASI, CCR, GL from TSTATE[TL-1], decrement TL, and return TPC (0) or TNPC (1)."
  (declare (type sparc cpu) (type (unsigned-byte 8) use-tnpc))
  (let* ((ti (- (sparc-tl cpu) 1))
         (ts (aref (sparc-tstate cpu) ti))
         (tgt (if (/= use-tnpc 0) (aref (sparc-tnpc cpu) ti) (aref (sparc-tpc cpu) ti))))
    (setf (sparc-cwp cpu) (bit-field ts 0 3)
          (sparc-pstate cpu) (bit-field ts 8 12)
          (sparc-asi cpu) (bit-field ts 24 8)
          (sparc-ccr cpu) (bit-field ts 32 8)
          (sparc-gl cpu) (bit-field ts 40 2)
          (sparc-tl cpu) ti)
    (sparc-mask-addr tgt)))

(defsparc done (:asm "done") (:doc "Return from Trap to TNPC (v9, privileged)")
  (sparc-require-priv
    (if (= (sparc-tl cpu) 0)
        (raise :illegal)
        (branch-now (sparc-restore-tstate cpu 1)))))

(defsparc retry (:asm "retry") (:doc "Return from Trap and Re-execute TPC (v9, privileged)")
  (sparc-require-priv
    (if (= (sparc-tl cpu) 0)
        (raise :illegal)
        (branch-now (sparc-restore-tstate cpu 0)))))
