;;;; fpu.lisp - the R5900's FPU (coprocessor 1): single precision only, not IEEE 754.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [EEUM] (EE Core User's Manual) ch. 8 "FPU" and [EECORE] (EE Core
;;;; Instruction Set Manual) "COP1 instructions"; the arithmetic, which is
;;;; the EE's own (no infinities, NaNs or denormals, truncation, results
;;;; clamped to +-MAX), is eefloat.lisp's, a sum by its adder, which
;;;; aligns the operands (EE-SUM, EE-DIFF), but for a product: the FPU's
;;;; multiplier is its own (FPU-FMUL, below). PCSX2 [PCSX2] (pcsx2/FPU.cpp,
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
;;;; div.s and sqrt.s D and I, abs/neg/max/min clear O and U. A quotient
;;;; of div.s out of the range is +-MAX or a zero and leaves O and U as
;;;; they were (2^-126 / 3 = 0 with no flag on a console [PS2AUTOTESTS],
;;;; ee_fpu/fcr "Underflow"; PCSX2's DIV_S passes no flag either).
;;;; RSQRT.S's O and U are an open point (README.md, "Open points"): the
;;;; description updates them where the build keeps float flags, and an
;;;; hle build leaves them as they were (RSQRT.S below).
;;;; The control registers as a console reads them [PS2AUTOTESTS] (ee_fpu/fcr,
;;;; ee_fpu/transfer): CFC1 of the registers 0 to 15 gives FCR0, #x2E30
;;;; (implementation and revision), and of 16 to 31 FCR31; FCR31's bits 24
;;;; and 0 read as 1, and CTC1 writes only C, the flags and the sticky flags
;;;; (+FCR31-WRITABLE+); CTC1 to FCR0 changes nothing. CTC1 to the
;;;; registers 1 to 30 is not in the suite: nothing is written, as PCSX2's
;;;; CTC1.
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


(defconstant +fcr-c+ #x800000)
(defconstant +fcr0+ #x2E30 "FCR0: implementation #x2E, revision 3.0")
(defconstant +fcr31-ones+ #x01000001 "FCR31's bits that read as 1")
;; C, I D O U, SI SD SO SU
(defconstant +fcr31-writable+ #x0083C078)

;; FCR31's bits for flags F (EF-...): the current ones and the sticky ones
(defmacro ef-cur (f)
  `(logior (ash (bit-at ,f 0) 15) (ash (bit-at ,f 1) 14) (ash (bit-at ,f 2) 16) (ash (bit-at ,f 3) 17)))
(defmacro ef-sticky (f)
  `(logior (ash (bit-at ,f 0) 4) (ash (bit-at ,f 1) 3) (ash (bit-at ,f 2) 5) (ash (bit-at ,f 3) 6)))

(defun-in-place ee-fcr31 (fcr flags track)
  "FCR31 after an operation that raised FLAGS and updates the flags TRACK
   (both EF-... sets): TRACK's current flags replaced, sticky ones added"
  (declare (type (unsigned-byte 32) fcr) (type (unsigned-byte 4) flags track))
  (let ((f (logand flags track)))
    (logior (logand fcr (wrap 32 (lognot (ef-cur track)))) (ef-cur f) (ef-sticky f))))

;; DEST, a register ((reg fpr fd), (reg facc)), <- the low 32 bits of R (an
;; eefloat result), the flags of TRACK updated: R's bits 32-35 the current
;; ones (and sticky), its bits 36-39 sticky ones alone
(defmacro fpu-set (dest r track)
  `(let ((v ,r))
     (set-reg ,@(cdr dest) (wrap 32 v))
     (set-reg fcr31 (logior (ee-fcr31 (reg fcr31) (bit-field v 32 4) ,track)
                            (ef-sticky (logand (bit-field v 36 4) ,track))))))

(defconstant +ef-ou+ 3)                 ; O and U
(defconstant +ef-di+ 12)                ; D and I

;;; ---- the divider --------------------------------------------------------------------
;;; On a console [PS2AUTOTESTS] (ee_fpu/muldiv, ee_fpu/sqrt) DIV.S and SQRT.S do
;;; not truncate: 1 / #x3FFFFFFF = #x3F000001, sqrt(#x3FFFFFFF) =
;;; #x3FB504F3, sqrt(MAX) = #x5FB504F3, sqrt(#x5EADBEEF) = #x4F152108, each
;;; one unit of the last place above the truncated value and the nearest
;;; single to the exact one. Every quotient (36 lines) and root (21) of the
;;; suite is the exact value rounded to nearest, which is the rule here;
;;; the divider's own algorithm is not documented *(unverified beyond those
;;; lines)*. The square root of a zero is +0, of -0 too. RSQRT.S with ft a
;;; zero gives +-MAX by the sign of fs (+0, -0: #x7FFFFFFF; -0, +0:
;;; #xFFFFFFFF), where PCSX2's RSQRT_S takes the sign of ft, with D, and
;;; with I too when ft is -0, as for any negative ft (#xFF3CF542 / sqrt(-0) =
;;; #xFFFFFFFF with D and I on a 90000-series console, [PCSX2SF]'s review).
;;;
;;; RSQRT.S's other results: the suite's 25 lines with both operands nonzero
;;; (ee_fpu/sqrt) are each fs / s with s the root of ft's magnitude rounded
;;; to nearest (SQRT.S's), the quotient rounded to nearest at 25 bits and
;;; then truncated to 24, and no other combination of a rounding of the root
;;; and one of the quotient gives all 25 (each to nearest, toward zero or
;;; up, at 24 to 29 bits): 1 / sqrt(25) = #x3E4CCCCD, 3 / sqrt(3) =
;;; #x3FDDB3D7, MAX / sqrt(MAX) = #x5FB504F2, 1 / sqrt(#x7F800001) =
;;; #x1F800000. That is a fit to those outputs, not a documented algorithm:
;;; DIV.S's 36 lines are not it (1 / #x3FFFFFFF would be #x3F000000), so
;;; the quotient of RSQRT.S is not DIV.S's *(unverified beyond those lines)*.
;;; [PCSX2SF]'s divider (a radix-2 SRT with carry-save remainders, its
;;; RSQRT.S that divider's quotient by its root) gives every one of those
;;; lines too, and differs from these rules on random operands (DIV.S 14%,
;;; SQRT.S 26%, RSQRT.S 31% of 20,000): the suite's lines do not choose
;;; between them, a console's results for random operands would.

(defun-in-place fpu-fdiv (a b)
  "A / B rounded to nearest; by zero +-MAX with EF-D, or EF-I for 0 / 0"
  (declare (type (unsigned-byte 32) a b))
  (let ((sign (ash (logxor (ef-sign a) (ef-sign b)) 31)))
    (declare (type (unsigned-byte 32) sign))
    (cond ((ef-zero-p b) (logior sign +ee-max+ (ash (if (ef-zero-p a) +ef-i+ +ef-d+) 32)))
          ((ef-zero-p a) sign)
          (t (ee-pack-near (fdiv :f64 :rtz (ee-f64-nonzero-form a) (ee-f64-nonzero-form b)))))))

(defun-in-place fpu-fsqrt (b)
  "the square root of B rounded to nearest; of the magnitude with EF-I
   when B is negative; +0 for a zero of either sign"
  (declare (type (unsigned-byte 32) b))
  (if (ef-zero-p b)
      0
      (logior (ee-pack-near (fsqrt :f64 :rtz (fabs :f64 (ee-f64-nonzero-form b))))
              (if (= (ef-sign b) 1) (ash +ef-i+ 32) 0))))

(defun-in-place fpu-frsqrt (a b)
  "A / sqrt(B): the root of B's magnitude rounded to nearest (FPU-FSQRT), A
   by it rounded to nearest at 25 bits and truncated to 24, which is a
   quarter of the last place (bit 27 of the double) added before EE-PACK's
   truncation. B a zero: +-MAX by A's sign, with EF-D; A a zero: a zero of
   its sign; B negative, -0 too: EF-I"
  (declare (type (unsigned-byte 32) a b))
  (let ((flag (if (= (ef-sign b) 1) (ash +ef-i+ 32) 0)))
    (declare (type (unsigned-byte 64) flag))
    (cond ((ef-zero-p b) (logior (ash (ef-sign a) 31) +ee-max+ (ash +ef-d+ 32) flag))
          ((ef-zero-p a) (logior (ash (ef-sign a) 31) flag))
          (t (let ((s (wrap 32 (fpu-fsqrt (logand b #x7FFFFFFF)))))
               (declare (type (unsigned-byte 32) s))
               ;; no root of a number that is not a zero is one (2^-63 at the least)
               (logior (ee-pack (wrap 64 (+ (fdiv :f64 :rtz (ee-f64-nonzero-form a) (ee-f64-nonzero-form s)) (ash 1 27))))
                       flag))))))

;;; ---- the multiplier ------------------------------------------------------------------
;;; On a console [PS2AUTOTESTS] (ee_fpu/muldiv) MUL.S does not commute: 1 *
;;; #x3FFFFFFF = #x3FFFFFFE and #x3FFFFFFF * 1 = #x3FFFFFFF, 1 * MAX =
;;; #x7FFFFFFE; MADD.S's product the same. The exact product truncated
;;; misses those 3 of the suite's 36 MUL.S lines. [PCSX2SF]'s multiplier
;;; (pcsx2/PS2Float.cpp, MulMantissa) gives all 36, and matched a console on
;;; 65,536 multiply-add vectors (its review thread, in [PCSX2SF]); it is the
;;; rule here: ft's significand recoded radix-4 Booth into eight partial
;;; products of fs's, which a carry-save tree sums in four steps, dropping
;;; some of their low bits. The product is the exact one but for its bit
;;; 15, the tree's own; where the exact product has that bit clear and the
;;; tree's is set, the borrow lowers the bits above, and the 24 kept (from
;;; bit 23 or 24) only when the exact product's bits 15 to 22 are all clear:
;;; 1 * #x3FFFFFFF, 3 * #x3F317180 = #x4005151F. 0.16% of random significand
;;; pairs give a product one unit below the truncated one, never one above.

;;; Below its bit 15 the tree's two words are dropped, so bit 15 lacks the carry out of them: that is all that is
;;; wrong with it. Bit 15 of a sum, a product or an and of words is a function of their low 16 bits alone, so the low
;;; halves of the significands say what it is, and a word may hold anything above it. This is the tree of [PCSX2SF],
;;; whose partial products are 32 bits recoded one by one: the same bit 15 for each of the 2^32 pairs of low halves.

(defmacro fpu-booth (a b neg k)
  "partial product K (0 to 7) of A, radix 4: A times the digit -2 to 2 of B's bits 2K-1 to 2K+1, times 4^K, less the 1 a
   negative digit owes at bit 2K (NEG's bit 2K: the tree adds it itself). A, B and NEG are variables"
  (let ((k4 (ash 1 (* 2 k))))
    `(wrap 32 (- (* ,a (wrap 32 (- (+ (logand (ash ,b 1) ,k4) (logand ,b ,k4)) (logand ,b ,(* 2 k4)))))
                 (logand ,neg ,k4)))))

(defmacro fpu-carry-save (steps &body body)
  "BODY with STEPS bound in order: (s c x y z), a carry-save step of the variables X, Y and Z, its sum S and its carries
   C at their places; or (v form), a variable"
  `(let* ,(loop for (s c . xyz) in steps
                append (if (null xyz)
                           `((,s ,c))
                           (destructuring-bind (x y z) xyz
                             (let ((u (gensym "U")))
                               `((,u (logxor ,x ,y)) (,s (logxor ,u ,z))
                                 (,c (wrap 32 (ash (logior (logand ,u ,z) (logand ,x ,y)) 1))))))))
     ,@body))

(defun-in-place fpu-mul-borrow (sa sb)
  "what the FPU's multiplier takes from the exact product of the 24-bit significands SA and SB when the product's bit 15
   is clear: #x8000 where the tree's bit 15 is set, else 0"
  (declare (type (unsigned-byte 32) sa sb))
  (fpu-carry-save ((a (wrap 16 sa)) (b (wrap 16 sb))
                   ;; bit 2K: digit K is negative (B's bits 2K-1 to 2K+1 are 4, 5 or 6)
                   (n (logand (ash b -1) (logxor (logand b (ash b 1)) #x5555) #x5555))
                   ;; the first step: two sums; some adds the tree skips go in after
                   (p1 (fpu-booth a b n 1)) (p2 (fpu-booth a b n 2)) (p3 (fpu-booth a b n 3))
                   (s0 c0 p1 p2 p3)
                   (p4 (fpu-booth a b n 4)) (p5 (fpu-booth a b n 5)) (p6 (fpu-booth a b n 6))
                   (h4 (logand p4 #xF800)) (h5 (logand p5 #xF000))
                   (s1 c1 h4 h5 p6)
                   (d1 (logior c1 (logand n #x1000) (logand p5 #x800)))
                   (p7 (fpu-booth a b n 7))
                   (d7 (logior p7 (+ (logand p5 #x400) (logand n #x400))))
                   ;; the second, third and fourth steps
                   (p0 (fpu-booth a b n 0))
                   (s2 c2 p0 s0 c0) (s3 c3 d7 s1 d1) (s4 c4 c2 s3 c3) (s5 c5 s2 s4 c4))
    (logand (logxor s5 (+ c5 (logand n #x4000))) #x8000)))

(defun-in-place fpu-fmul (a b)
  "A * B by the FPU's multiplier (FPU-MUL-BORROW), truncated to 24 bits: +-MAX with EF-O above the range,
   a zero of its sign with EF-U below 2^-126, a zero for a zero or a denormal operand"
  (declare (type (unsigned-byte 32) a b))
  (let ((sign (ash (logxor (ef-sign a) (ef-sign b)) 31)))
    (declare (type (unsigned-byte 32) sign))
    (cond ((ef-zero-p a) sign)
          ((ef-zero-p b) sign)
          (t (let* ((ma (logior (bit-field a 0 23) #x800000))
                    (mb (logior (bit-field b 0 23) #x800000))
                    (full (* ma mb))
                    ;; the tree changes only bit 15 and a borrow from it: with a bit of 15 to 22 set, not the bits kept
                    (p (wrap 64 (- full (if (= (logand full #x7F8000) 0) (fpu-mul-borrow ma mb) 0))))
                    (top (>= p (ash 1 47)))
                    (m (if top (ash p -24) (ash p -23)))
                    ;; twice the bias above the exponent: the tests compare that, so that no value is negative
                    (e (+ (+ (ef-bexp a) (ef-bexp b)) (if top 1 0))))
               (declare (type (unsigned-byte 32) ma mb) (type (unsigned-byte 64) full p m) (type (unsigned-byte 32) e))
               (cond ((> e 382) (logior sign +ee-max+ (ash +ef-o+ 32)))
                     ((< e 128) (logior sign (ash +ef-u+ 32)))
                     (t (logior sign (ash (wrap 32 (- e 127)) 23) (logand m #x7FFFFF)))))))))

;; ACC +- fs * ft: the product (FPU-FMUL) truncated first, its flags kept; the sum by
;; the adder, eefloat.lisp's EE-SUM (#x7F800001 - 1 * 1 = #x7F800001
;; [PS2AUTOTESTS], ee_fpu/muldiv).
;; A product that overflowed is the result, +-MAX by its sign (negated by
;; the subtracting forms): ACC is not added to it (-MAX + MAX * MAX = MAX,
;; #x7F800000 - #x7F800000 * #x7F800000 = -MAX, the same lines).
;; The current flags are the result's, the product's when the product is the
;; result; the product's flags are sticky ones too: a product that underflows
;; into a sum in range sets SU alone (2^-125 + 2^-126 * 0.5 = 2^-125, FCR31
;; #x01000009 on a 90000-series console, the review of [PCSX2SF]).
(defmacro fpu-madd (acc a b sub)
  `(let* ((p (fpu-fmul ,a ,b))
          (q (wrap 32 ,(if sub '(ee-fneg (wrap 32 p)) 'p)))
          (over (= (bit-at p 32) 1))
          (r (if over q (ee-sum ,acc q))))
     (logior r (if over (logand p #xF00000000) 0) (ash (bit-field p 32 4) 36))))

;;; ---- moves ([EECORE] MFC1 MTC1 CFC1 CTC1 LWC1 SWC1 MOV.S) ----------------------------

(defmips cfc1 (:only :r5900) (:asm "cfc1" rt rd) (:doc "Move Control Word from Floating Point")
  (set-reg gpr rt (reg32 (if (< rd 16) +fcr0+ (logior (reg fcr31) +fcr31-ones+)))))
(defmips ctc1 (:only :r5900) (:asm "ctc1" rt rd) (:doc "Move Control Word to Floating Point")
  (when (= rd 31) (set-reg fcr31 (logand (wrap 32 (reg gpr rt)) +fcr31-writable+))))

(defmips mov.s (:only :r5900) (:asm "mov.s" fd fs) (:doc "Floating Point Move")
  (set-reg fpr fd (reg fpr fs)))

;;; ---- arithmetic ([EECORE] ADD.S SUB.S MUL.S DIV.S SQRT.S RSQRT.S ABS.S NEG.S) ---------

(defmips add.s (:only :r5900) (:asm "add.s" fd fs ft) (:doc "Floating Point Add")
  (fpu-set (reg fpr fd) (ee-sum (reg fpr fs) (reg fpr ft)) +ef-ou+))
(defmips sub.s (:only :r5900) (:asm "sub.s" fd fs ft) (:doc "Floating Point Subtract")
  (fpu-set (reg fpr fd) (ee-diff (reg fpr fs) (reg fpr ft)) +ef-ou+))
(defmips mul.s (:only :r5900) (:asm "mul.s" fd fs ft) (:doc "Floating Point Multiply")
  (fpu-set (reg fpr fd) (fpu-fmul (reg fpr fs) (reg fpr ft)) +ef-ou+))
(defmips div.s (:only :r5900) (:asm "div.s" fd fs ft) (:doc "Floating Point Divide")
  (fpu-set (reg fpr fd) (fpu-fdiv (reg fpr fs) (reg fpr ft)) +ef-di+))
(defmips sqrt.s (:only :r5900) (:asm "sqrt.s" fd ft) (:doc "Floating Point Square Root")
  (fpu-set (reg fpr fd) (fpu-fsqrt (reg fpr ft)) +ef-di+))
;; RSQRT.S updates D and I, and leaves O and U as they were, in every
;; build: a 90000-series console sets neither for DIV.S, SQRT.S or RSQRT.S
;; ([PCSX2SF]'s review thread), as PCSX2's RSQRT_S [PCSX2] (pcsx2/FPU.cpp)
;; passes no flag to its overflow and underflow checks. The author of
;; [PCSX2SF] answered there that an early revision does set them, which no
;; measurement here shows *(unverified)*: the 90000-series' is the rule.
(defmips rsqrt.s (:only :r5900) (:asm "rsqrt.s" fd fs ft) (:doc "Floating Point Reciprocal Square Root")
  (fpu-set (reg fpr fd) (fpu-frsqrt (reg fpr fs) (reg fpr ft)) +ef-di+))

;; ABS.S, NEG.S: the sign bit only; O and U cleared
(defmips abs.s (:only :r5900) (:asm "abs.s" fd fs) (:doc "Floating Point Absolute Value")
  (fpu-set (reg fpr fd) (logand (reg fpr fs) #x7FFFFFFF) +ef-ou+))
(defmips neg.s (:only :r5900) (:asm "neg.s" fd fs) (:doc "Floating Point Negate")
  (fpu-set (reg fpr fd) (ee-fneg (reg fpr fs)) +ef-ou+))

;;; ---- the accumulator ([EECORE] ADDA.S SUBA.S MULA.S MADD.S MSUB.S MADDA.S MSUBA.S) ---

(defmips adda.s (:only :r5900) (:asm "adda.s" fs ft) (:doc "Floating Point Add to Accumulator")
  (fpu-set (reg facc) (ee-sum (reg fpr fs) (reg fpr ft)) +ef-ou+))
(defmips suba.s (:only :r5900) (:asm "suba.s" fs ft) (:doc "Floating Point Subtract to Accumulator")
  (fpu-set (reg facc) (ee-diff (reg fpr fs) (reg fpr ft)) +ef-ou+))
(defmips mula.s (:only :r5900) (:asm "mula.s" fs ft) (:doc "Floating Point Multiply to Accumulator")
  (fpu-set (reg facc) (fpu-fmul (reg fpr fs) (reg fpr ft)) +ef-ou+))
;; MADD.S: "fd <- ACC + fs * ft"; MSUB.S: "fd <- ACC - fs * ft"
(defmips madd.s (:only :r5900) (:asm "madd.s" fd fs ft) (:doc "Floating Point Multiply-Add")
  (fpu-set (reg fpr fd) (fpu-madd (reg facc) (reg fpr fs) (reg fpr ft) nil) +ef-ou+))
(defmips msub.s (:only :r5900) (:asm "msub.s" fd fs ft) (:doc "Floating Point Multiply-Subtract")
  (fpu-set (reg fpr fd) (fpu-madd (reg facc) (reg fpr fs) (reg fpr ft) t) +ef-ou+))
(defmips madda.s (:only :r5900) (:asm "madda.s" fs ft) (:doc "Floating Point Multiply-Add to Accumulator")
  (fpu-set (reg facc) (fpu-madd (reg facc) (reg fpr fs) (reg fpr ft) nil) +ef-ou+))
(defmips msuba.s (:only :r5900) (:asm "msuba.s" fs ft) (:doc "Floating Point Multiply-Subtract to Accumulator")
  (fpu-set (reg facc) (fpu-madd (reg facc) (reg fpr fs) (reg fpr ft) t) +ef-ou+))

;;; ---- maximum, minimum ([EECORE] MAX.S MIN.S): O and U cleared ------------------------

(defmips max.s (:only :r5900) (:asm "max.s" fd fs ft) (:doc "Floating Point Maximum")
  (fpu-set (reg fpr fd) (ee-fmax (reg fpr fs) (reg fpr ft)) +ef-ou+))
(defmips min.s (:only :r5900) (:asm "min.s" fd fs ft) (:doc "Floating Point Minimum")
  (fpu-set (reg fpr fd) (ee-fmin (reg fpr fs) (reg fpr ft)) +ef-ou+))

;;; ---- conversions ([EECORE] CVT.S.W CVT.W.S) -----------------------------------------

(defmips cvt.s.w (:only :r5900) (:asm "cvt.s.w" fd fs) (:doc "Fixed-point Convert to Single Floating Point")
  (set-reg fpr fd (wrap 32 (ee-fcvt-sw (reg fpr fs)))))
;; CVT.W.S (binutils' trunc.w.s for the R5900): toward zero, saturating
(defmips trunc.w.s (:only :r5900) (:asm "cvt.w.s" fd fs) (:doc "Floating Point Convert to Word Fixed-point")
  (set-reg fpr fd (ee-fcvt-ws (reg fpr fs))))

;;; ---- compares and branches ([EECORE] C.F.S C.EQ.S C.LT.S C.LE.S BC1F BC1T BC1FL BC1TL)
;;; compare as numbers (denormals and both zeros equal), C <- the result

(defmacro set-fcc (test) `(set-reg-field fcr31 c (b2i ,test)))

(defmips c.f.s (:only :r5900) (:asm "c.f.s" fs ft) (:doc "Floating Point Compare False")
  (set-fcc nil))
(defmips c.eq.s (:only :r5900) (:asm "c.eq.s" fs ft) (:doc "Floating Point Compare Equal")
  (set-fcc (= (ee-feq (reg fpr fs) (reg fpr ft)) 1)))
(defmips c.lt.s (:only :r5900) (:asm "c.lt.s" fs ft) (:doc "Floating Point Compare Less Than")
  (set-fcc (= (ee-flt (reg fpr fs) (reg fpr ft)) 1)))
(defmips c.le.s (:only :r5900) (:asm "c.le.s" fs ft) (:doc "Floating Point Compare Less Than or Equal")
  (set-fcc (= (ee-fle (reg fpr fs) (reg fpr ft)) 1)))

