;;;; fpu.lisp - the R5900's FPU (coprocessor 1): single precision only, not IEEE 754.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [EEUM] (EE Core User's Manual) ch. 8 "FPU" and [EECORE] (EE Core
;;;; Instruction Set Manual) "COP1 instructions"; the arithmetic, which is
;;;; the EE's own (no infinities, NaNs or denormals, truncation, results
;;;; clamped to +-MAX), is eefloat.lisp's. PCSX2 [PCSX2] (pcsx2/FPU.cpp,
;;;; DebugTools/DisR5900asm.cpp at commit 2d5faa6) where it settles a
;;;; detail. The R3000A has no FPU: its table has the MIPS I COP1 encodings,
;;;; without semantics; every DEFMIPS here is (:only :r5900).
;;;;
;;;; State: mips-fpr (32 registers of 32 bits, the single's bits), mips-facc
;;;; (the accumulator ACC of adda.s, madd.s ...), mips-fcr31 (FCR31):
;;;;   bit 23 C   the condition (c.cond.s, bc1f/bc1t)
;;;;   bit 17 I, 16 D, 15 O, 14 U: the flags of the last operation that
;;;;       updates them (invalid, divide by zero, overflow, underflow)
;;;;   bit 6 SI, 5 SD, 4 SO, 3 SU: the same, sticky (only CTC1 clears them)
;;;; Which flags an instruction updates follows the instruction set manual
;;;; as PCSX2 reads it (FPU.cpp, clearFPUFlags): the arithmetic O and U,
;;;; div.s also D and I, sqrt.s D and I, abs/neg/max/min clear O and U.
;;;; FCR0 (implementation and revision) reads #x2E00, as PCSX2's CFC1.
;;;; The FPU raises no exceptions; Coprocessor Unusable (Status.CU1 clear)
;;;; is not checked, as in PCSX2's interpreter.
;;;;
;;;; The R5900's encodings are binutils' (gen/opcodes.lisp), except sqrt.s:
;;;; the EE reads its operand from the ft field (bits 20..16), "SQRT.S fd,
;;;; ft" [EECORE], as PCSX2's interpreter (SQRT_S: _Ft_) and disassembler
;;;; (DisR5900asm.cpp: "sqrt.s fd, ft") do, while binutils 2.44 gives the
;;;; R5900 MIPS II's sqrt.s (fs, bits 15..11). The R5900's entry is
;;;; replaced here (DEFMIPSENC replaces the entry of the same name and
;;;; models); binutils' cvt.w.s for the R5900 is named trunc.w.s (the EE's
;;;; conversion truncates), kept, with "cvt.w.s" as its assembler mnemonic.

(in-package :isa.mips)

(defmipsenc sqrt.s "01000110000 ft:5 00000 fd:5 000100" :in (:r5900)
  :args "D,T" :pinfo (:wr-1 :rd-2 :fp-s))

;;; ---- registers and flags ------------------------------------------------------------

(defmacro fpr (n) `(aref (mips-fpr cpu) ,n))

(defconstant +fcr-c+ #x800000)

;; FCR31's bits for flags F (EF-...): the current ones and the sticky ones
(defmacro ef-cur (f)
  `(logior (ash (bit-at ,f 0) 15) (ash (bit-at ,f 1) 14) (ash (bit-at ,f 2) 16) (ash (bit-at ,f 3) 17)))
(defmacro ef-sticky (f)
  `(logior (ash (bit-at ,f 0) 4) (ash (bit-at ,f 1) 3) (ash (bit-at ,f 2) 5) (ash (bit-at ,f 3) 6)))

(defun ee-fcr31 (fcr flags track)
  "FCR31 after an operation that raised FLAGS and updates the flags TRACK
   (both EF-... sets): TRACK's current flags replaced, sticky ones added"
  (declare (type (unsigned-byte 32) fcr) (type (unsigned-byte 4) flags track))
  (let ((f (logand flags track)))
    (logior (logand fcr (wrap 32 (lognot (ef-cur track)))) (ef-cur f) (ef-sticky f))))

;; DEST <- the low 32 bits of R (an eefloat result), the flags of TRACK updated
(defmacro fpu-set (dest r track)
  `(let ((v ,r))
     (setf ,dest (wrap 32 v)
           (mips-fcr31 cpu) (ee-fcr31 (mips-fcr31 cpu) (bit-field v 32 4) ,track))))

(defconstant +ef-ou+ 3)                 ; O and U
(defconstant +ef-di+ 12)                ; D and I

;; ACC +- fs * ft: the product truncated first, its flags kept
(defmacro fpu-madd (acc a b sub)
  `(let* ((p (ee-fmul ,a ,b))
          (r (ee-fadd ,acc (wrap 32 ,(if sub '(ee-fneg (wrap 32 p)) 'p)))))
     (logior r (logand p #xF00000000))))

;;; ---- moves ([EECORE] MFC1 MTC1 CFC1 CTC1 LWC1 SWC1 MOV.S) ----------------------------

(defmips mfc1 (:only :r5900) (:asm "mfc1" rt fs) (:doc "Move Word from Floating Point")
  (set-gpr rt (reg32 (fpr fs))))
(defmips mtc1 (:only :r5900) (:asm "mtc1" rt fs) (:doc "Move Word to Floating Point")
  (setf (fpr fs) (wrap 32 (gpr rt))))
(defmips cfc1 (:only :r5900) (:asm "cfc1" rt rd) (:doc "Move Control Word from Floating Point")
  (set-gpr rt (reg32 (case rd (31 (mips-fcr31 cpu)) (0 #x2E00) (t 0)))))
(defmips ctc1 (:only :r5900) (:asm "ctc1" rt rd) (:doc "Move Control Word to Floating Point")
  (when (= rd 31) (setf (mips-fcr31 cpu) (wrap 32 (gpr rt)))))

(defmips lwc1 (:only :r5900) (:asm "lwc1" ft (simm imm) rs) (:doc "Load Word to Floating Point")
  (let ((a (vaddr rs imm)))
    (if (/= (wrap 2 a) 0)
        (raise +exc-adel+)
        (setf (fpr ft) (mips-load 32 a)))))
(defmips swc1 (:only :r5900) (:asm "swc1" ft (simm imm) rs) (:doc "Store Word from Floating Point")
  (let ((a (vaddr rs imm)))
    (if (/= (wrap 2 a) 0)
        (raise +exc-ades+)
        (mips-store 32 a (fpr ft)))))

(defmips mov.s (:only :r5900) (:asm "mov.s" fd fs) (:doc "Floating Point Move")
  (setf (fpr fd) (fpr fs)))

;;; ---- arithmetic ([EECORE] ADD.S SUB.S MUL.S DIV.S SQRT.S RSQRT.S ABS.S NEG.S) ---------

(defmips add.s (:only :r5900) (:asm "add.s" fd fs ft) (:doc "Floating Point Add")
  (fpu-set (fpr fd) (ee-fadd (fpr fs) (fpr ft)) +ef-ou+))
(defmips sub.s (:only :r5900) (:asm "sub.s" fd fs ft) (:doc "Floating Point Subtract")
  (fpu-set (fpr fd) (ee-fsub (fpr fs) (fpr ft)) +ef-ou+))
(defmips mul.s (:only :r5900) (:asm "mul.s" fd fs ft) (:doc "Floating Point Multiply")
  (fpu-set (fpr fd) (ee-fmul (fpr fs) (fpr ft)) +ef-ou+))
(defmips div.s (:only :r5900) (:asm "div.s" fd fs ft) (:doc "Floating Point Divide")
  (fpu-set (fpr fd) (ee-fdiv (fpr fs) (fpr ft)) (logior +ef-ou+ +ef-di+)))
(defmips sqrt.s (:only :r5900) (:asm "sqrt.s" fd ft) (:doc "Floating Point Square Root")
  (fpu-set (fpr fd) (ee-fsqrt (fpr ft)) +ef-di+))
(defmips rsqrt.s (:only :r5900) (:asm "rsqrt.s" fd fs ft) (:doc "Floating Point Reciprocal Square Root")
  (fpu-set (fpr fd) (ee-frsqrt (fpr fs) (fpr ft)) (logior +ef-ou+ +ef-di+)))

;; ABS.S, NEG.S: the sign bit only; O and U cleared
(defmips abs.s (:only :r5900) (:asm "abs.s" fd fs) (:doc "Floating Point Absolute Value")
  (fpu-set (fpr fd) (logand (fpr fs) #x7FFFFFFF) +ef-ou+))
(defmips neg.s (:only :r5900) (:asm "neg.s" fd fs) (:doc "Floating Point Negate")
  (fpu-set (fpr fd) (ee-fneg (fpr fs)) +ef-ou+))

;;; ---- the accumulator ([EECORE] ADDA.S SUBA.S MULA.S MADD.S MSUB.S MADDA.S MSUBA.S) ---

(defmips adda.s (:only :r5900) (:asm "adda.s" fs ft) (:doc "Floating Point Add to Accumulator")
  (fpu-set (mips-facc cpu) (ee-fadd (fpr fs) (fpr ft)) +ef-ou+))
(defmips suba.s (:only :r5900) (:asm "suba.s" fs ft) (:doc "Floating Point Subtract to Accumulator")
  (fpu-set (mips-facc cpu) (ee-fsub (fpr fs) (fpr ft)) +ef-ou+))
(defmips mula.s (:only :r5900) (:asm "mula.s" fs ft) (:doc "Floating Point Multiply to Accumulator")
  (fpu-set (mips-facc cpu) (ee-fmul (fpr fs) (fpr ft)) +ef-ou+))
;; MADD.S: "fd <- ACC + fs * ft"; MSUB.S: "fd <- ACC - fs * ft"
(defmips madd.s (:only :r5900) (:asm "madd.s" fd fs ft) (:doc "Floating Point Multiply-Add")
  (fpu-set (fpr fd) (fpu-madd (mips-facc cpu) (fpr fs) (fpr ft) nil) +ef-ou+))
(defmips msub.s (:only :r5900) (:asm "msub.s" fd fs ft) (:doc "Floating Point Multiply-Subtract")
  (fpu-set (fpr fd) (fpu-madd (mips-facc cpu) (fpr fs) (fpr ft) t) +ef-ou+))
(defmips madda.s (:only :r5900) (:asm "madda.s" fs ft) (:doc "Floating Point Multiply-Add to Accumulator")
  (fpu-set (mips-facc cpu) (fpu-madd (mips-facc cpu) (fpr fs) (fpr ft) nil) +ef-ou+))
(defmips msuba.s (:only :r5900) (:asm "msuba.s" fs ft) (:doc "Floating Point Multiply-Subtract to Accumulator")
  (fpu-set (mips-facc cpu) (fpu-madd (mips-facc cpu) (fpr fs) (fpr ft) t) +ef-ou+))

;;; ---- maximum, minimum ([EECORE] MAX.S MIN.S): O and U cleared ------------------------

(defmips max.s (:only :r5900) (:asm "max.s" fd fs ft) (:doc "Floating Point Maximum")
  (fpu-set (fpr fd) (ee-fmax (fpr fs) (fpr ft)) +ef-ou+))
(defmips min.s (:only :r5900) (:asm "min.s" fd fs ft) (:doc "Floating Point Minimum")
  (fpu-set (fpr fd) (ee-fmin (fpr fs) (fpr ft)) +ef-ou+))

;;; ---- conversions ([EECORE] CVT.S.W CVT.W.S) -----------------------------------------

(defmips cvt.s.w (:only :r5900) (:asm "cvt.s.w" fd fs) (:doc "Fixed-point Convert to Single Floating Point")
  (setf (fpr fd) (wrap 32 (ee-fcvt-sw (fpr fs)))))
;; CVT.W.S (binutils' trunc.w.s for the R5900): toward zero, saturating
(defmips trunc.w.s (:only :r5900) (:asm "cvt.w.s" fd fs) (:doc "Floating Point Convert to Word Fixed-point")
  (setf (fpr fd) (ee-fcvt-ws (fpr fs))))

;;; ---- compares and branches ([EECORE] C.F.S C.EQ.S C.LT.S C.LE.S BC1F BC1T BC1FL BC1TL)
;;; compare as numbers (denormals and both zeros equal), C <- the result

(defmacro set-fcc (test)
  `(setf (mips-fcr31 cpu) (if ,test
                              (logior (mips-fcr31 cpu) +fcr-c+)
                              (logand (mips-fcr31 cpu) (wrap 32 (lognot +fcr-c+))))))

(defmips c.f.s (:only :r5900) (:asm "c.f.s" fs ft) (:doc "Floating Point Compare False")
  (set-fcc nil))
(defmips c.eq.s (:only :r5900) (:asm "c.eq.s" fs ft) (:doc "Floating Point Compare Equal")
  (set-fcc (= (ee-fkey (fpr fs)) (ee-fkey (fpr ft)))))
(defmips c.lt.s (:only :r5900) (:asm "c.lt.s" fs ft) (:doc "Floating Point Compare Less Than")
  (set-fcc (< (ee-fkey (fpr fs)) (ee-fkey (fpr ft)))))
(defmips c.le.s (:only :r5900) (:asm "c.le.s" fs ft) (:doc "Floating Point Compare Less Than or Equal")
  (set-fcc (<= (ee-fkey (fpr fs)) (ee-fkey (fpr ft)))))

(defmacro fcc () `(bit-at (mips-fcr31 cpu) 23))

(defmips bc1f (:only :r5900) (:asm "bc1f" (b-rel offset)) (:doc "Branch on FP False")
  (when (= (fcc) 0) (branch-to (branch-target offset))))
(defmips bc1t (:only :r5900) (:asm "bc1t" (b-rel offset)) (:doc "Branch on FP True")
  (when (= (fcc) 1) (branch-to (branch-target offset))))
(defmips bc1fl (:only :r5900) (:asm "bc1fl" (b-rel offset)) (:doc "Branch on FP False Likely")
  (if (= (fcc) 0) (branch-to (branch-target offset)) (nullify)))
(defmips bc1tl (:only :r5900) (:asm "bc1tl" (b-rel offset)) (:doc "Branch on FP True Likely")
  (if (= (fcc) 1) (branch-to (branch-target offset)) (nullify)))
