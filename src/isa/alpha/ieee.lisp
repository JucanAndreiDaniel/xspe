;;;; ieee.lisp - the Alpha IEEE floating point: S and T, every qualifier, FPCR, the moves, loads and stores, FIX.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AAH] 4.7-4.10 *(unverified: from memory, each rule below)*, on the IEEE
;;;; primitives of src/core/float.lisp (docs/float.md).
;;;;
;;;; Register formats. A T_floating value is its binary64 bits. An
;;;; S_floating value is held in the T layout: the sign at 63, the 8-bit
;;;; exponent widened to 11 bits (#xFF -> #x7FF, 0 -> 0, else e + 896, the
;;;; high bit followed by three copies of its complement), the 23 fraction
;;;; bits at 51-29 and zeros at 28-0. LDS and ITOFS widen, STS and FTOIS
;;;; take bits 63-62 and 58-29 back. An S operation reads its operands as
;;;; STS takes them; a register that is not an S value in that layout gives
;;;; an UNPREDICTABLE result in the handbook (whatever that reading gives
;;;; here).
;;;;
;;;; An arithmetic instruction, for its qualifiers (Q, the family member's
;;;; qualifier list that deffp passes as %q; defalpha.lisp's q-rnd, q-s,
;;;; q-i, q-u read it):
;;;;
;;;;   1. the operands: with FPCR.DNZ a denormal operand reads as a zero of
;;;;      its sign; else a denormal operand is an invalid operation trap,
;;;;      which software completion (/S) handles [AAH] 4.7.10
;;;;   2. the result: the primitive in the rounding mode of the qualifier
;;;;      (/C toward zero, /M toward minus infinity, none to nearest even,
;;;;      /D FPCR.DYN); a quiet NaN operand gives the NaN of Fb when Fb is
;;;;      one, else that of Fa ([AAH] 4.7.10.4, as [QEMU-M68K]'s
;;;;      target/alpha/cpu.c quotes it); a signaling NaN operand is an
;;;;      invalid operation (3). The canonical quiet NaN (+canonical-nan-t+,
;;;;      +canonical-nan-s+: sign 0, the fraction's top bit alone) is the
;;;;      ISA's rule for the NaN an invalid operation without a NaN operand
;;;;      makes [AAH] 4.7.10 *(unverified: the sign from [QEMU-M68K]'s
;;;;      default NaN of target/alpha, "sign bit clear, msb frac bit set")*;
;;;;      as an invalid operation always traps, the chip writes it nowhere
;;;;      (Fc is UNPREDICTABLE, 4): it is what software completion writes,
;;;;      for the machine's PALcode or operating system
;;;;   3. the exceptions: invalid operation, division by zero and overflow
;;;;      always trap; underflow (a nonzero result below the smallest
;;;;      normal number) traps with /U, else the result is a true zero (+0);
;;;;      inexact traps with /I (only in /SUI)
;;;;   4. a trap: the summary of the trapping exceptions, with SWC under
;;;;      /S, and the register write mask bit of Fc (state.lisp); Fc is
;;;;      UNPREDICTABLE: written (undefined 64)
;;;;   5. the FPCR exception bits of every exception detected are set, and
;;;;      SUM with them (the maintainer chose this; the handbook may let an
;;;;      implementation leave them to software completion on a trap
;;;;      *(unverified)*)
;;;;
;;;; Tininess is detected after rounding: [AAH] 4.7.5, as [QEMU-M68K]'s
;;;; target/alpha/cpu.c quotes it.

(in-package :isa.alpha)

;;; ---- register formats -------------------------------------------------------------

;; an 8-bit S or F exponent E widened to 11 bits (header); MAXSPECIAL: E =
;; #xFF is #x7FF (S's infinities and NaNs), not F's
(defmacro widen-exp8 (e maxspecial)
  (let ((g (gensym "E")))
    `(let ((,g ,e))
       (cond ((= ,g 0) 0)
             ,@(when maxspecial `(((= ,g #xFF) #x7FF)))
             (t (+ ,g 896))))))

;; the binary32 bits S in the register layout (LDS, ITOFS)
(defmacro s-to-reg (s)
  (let ((g (gensym "S")))
    `(let ((,g ,s))
       (logior (ash (bit-at ,g 31) 63) (ash (widen-exp8 (bit-field ,g 23 8) t) 52)
               (ash (bit-field ,g 0 23) 29)))))

;; the 32 bits STS stores of register value V: bits 63-62 and 58-29
(defmacro reg-to-s (v)
  (let ((g (gensym "V")))
    `(let ((,g ,v)) (logior (ash (bit-field ,g 62 2) 30) (bit-field ,g 29 30)))))

;; an operand of format FMT (:f32 or :f64) from the register value V, and back
(defmacro fval (fmt v) (if (eq fmt :f32) `(reg-to-s ,v) v))
(defmacro freg (fmt x) (if (eq fmt :f32) `(s-to-reg ,x) x))

;;; ---- the qualifiers ---------------------------------------------------------------

;; FPCR.DYN as a rounding code of the primitives: 0 chopped, 1 minus
;; infinity, 2 normal, 3 plus infinity (state.lisp)
(defmacro dyn-rm ()
  `(let ((d (reg-field fpcr dyn)))
     (if (= d 0) 2 (if (= d 1) 4 (if (= d 2) 0 3)))))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun qual-rm (q)
    "the rounding mode of qualifiers Q: a keyword, or the dynamic mode's form"
    (ecase (qual-rnd q)
      (0 :rtz) (1 :rdn) (2 :rne) (3 '(dyn-rm)))))

;;; ---- operands, results, traps -----------------------------------------------------

;; X with FPCR.DNZ: a denormal reads as a zero of its sign
(defmacro dnz (fmt x)
  (let ((g (gensym "X")))
    `(let ((,g ,x))
       (if (and (= (reg-field fpcr dnz) 1) (fsubnormal-p ,fmt ,g)) (logand ,g ,(ash 1 (if (eq fmt :f32) 31 63))) ,g))))

;; the FPCR exception bits of the summary bits SUM (INV DZE OVF UNF INE IOV
;; at 52-57 are the summary's bits 1-6), and SUM
(defmacro note-fpcr (sum)
  (let ((bit (cdr (assoc sum '((+sum-inv+ . inv) (+sum-dze+ . dze) (+sum-ovf+ . ovf)
                               (+sum-unf+ . unf) (+sum-ine+ . ine) (+sum-iov+ . iov))))))
    (if bit
        `(set-reg-fields fpcr ,bit 1 sum 1)
        (let ((g (gensym "S")))
          `(let ((,g (logand ,sum #x7E)))
             (when (/= ,g 0)
               (set-reg fpcr (logior (reg fpcr) (ash ,g 51) ,(ash 1 63)))))))))

;; the summary bits of the primitive's flags FL (docs/float.md)
(defmacro flags-sum (fl)
  (let ((g (gensym "F")))
    `(let ((,g ,fl))
       (logior (if (/= (logand ,g +fflag-invalid+) 0) +sum-inv+ 0)
               (if (/= (logand ,g +fflag-divzero+) 0) +sum-dze+ 0)
               (if (/= (logand ,g +fflag-overflow+) 0) +sum-ovf+ 0)
               (if (/= (logand ,g +fflag-inexact+) 0) +sum-ine+ 0)))))

;; the trap of the summary bits TRAPS (nonzero): SWC under /S, Fc
;; UNPREDICTABLE (header, 4)
(defmacro fp-trap (traps q)
  `(progn (set-reg f fc (undefined 64))
          (arith-trap :float (logior ,traps (if (= (q-s ,q) 1) +sum-swc+ 0)) (+ 32 fc))))

;; the result R of format FMT with the flags FL, written to Fc or trapped
;; (header, 3-5)
(defmacro ieee-finish (fmt r fl q)
  `(let* ((r ,r) (fl ,fl)
          (tiny (or (fsubnormal-p ,fmt r) (/= (logand fl +fflag-underflow+) 0)))
          (sum (logior (flags-sum fl) (if tiny (logior +sum-unf+ +sum-ine+) 0)))
          (traps (logand sum (logior +sum-inv+ +sum-dze+ +sum-ovf+
                                     (if (= (q-u ,q) 1) +sum-unf+ 0) (if (= (q-i ,q) 1) +sum-ine+ 0)))))
     (note-fpcr sum)
     (if (/= traps 0)
         (fp-trap traps ,q)
         (set-reg f fc (freg ,fmt (if tiny 0 r))))))

;; the canonical quiet NaN in the register layout of S and T (header, 2)
(defconstant +canonical-nan-t+ #x7FF8000000000000)
(defconstant +canonical-nan-s+ #x7FF8000000000000)

;; the NaN of operands X (Fa) and Y (Fb), at least one a NaN: Fb's when it
;; is one, else Fa's, quieted (header, 2)
(defmacro nan-pick (fmt x y)
  `(if (fnan-p ,fmt ,y) (fquiet ,fmt ,y) (fquiet ,fmt ,x)))

;; a denormal operand without DNZ: an invalid operation trap (header, 1)
(defmacro denormal-trap-when (test q)
  `(when ,test
     (note-fpcr +sum-inv+)
     (fp-trap +sum-inv+ ,q)))

;;; ---- arithmetic -------------------------------------------------------------------

(defmacro ieee-binop (op fmt q)
  (let ((rm (qual-rm q)))
    `(let ((x (dnz ,fmt (fval ,fmt (reg f fa)))) (y (dnz ,fmt (fval ,fmt (reg f fb)))))
       (denormal-trap-when (or (fsubnormal-p ,fmt x) (fsubnormal-p ,fmt y)) ,q)
       (ieee-finish ,fmt
                    (if (or (fnan-p ,fmt x) (fnan-p ,fmt y)) (nan-pick ,fmt x y) (,op ,fmt ,rm x y))
                    (fflags ,op ,fmt ,rm x y) ,q))))

(deffp adds (:doc "Add S_floating") (ieee-binop fadd :f32 %q))
(deffp subs (:doc "Subtract S_floating") (ieee-binop fsub :f32 %q))
(deffp muls (:doc "Multiply S_floating") (ieee-binop fmul :f32 %q))
(deffp divs (:doc "Divide S_floating") (ieee-binop fdiv :f32 %q))
(deffp addt (:doc "Add T_floating") (ieee-binop fadd :f64 %q))
(deffp subt (:doc "Subtract T_floating") (ieee-binop fsub :f64 %q))
(deffp mult (:doc "Multiply T_floating") (ieee-binop fmul :f64 %q))
(deffp divt (:doc "Divide T_floating") (ieee-binop fdiv :f64 %q))

;; FIX: the square roots of Fb (Fa is F31)
(defmacro ieee-sqrt-op (fmt q)
  (let ((rm (qual-rm q)))
    `(let ((y (dnz ,fmt (fval ,fmt (reg f fb)))))
       (denormal-trap-when (fsubnormal-p ,fmt y) ,q)
       (ieee-finish ,fmt (if (fnan-p ,fmt y) (fquiet ,fmt y) (fsqrt ,fmt ,rm y))
                    (fflags fsqrt ,fmt ,rm y) ,q))))
(deffp sqrts (:doc "Square Root S_floating") (ieee-sqrt-op :f32 %q))
(deffp sqrtt (:doc "Square Root T_floating") (ieee-sqrt-op :f64 %q))

;;; ---- compares ---------------------------------------------------------------------
;;;
;;; CMPTxx: Fc <- 2.0 (#x4000000000000000) when true, else +0. CMPTLT and
;;; CMPTLE are invalid on any NaN operand (IEEE's signaling predicates),
;;; CMPTEQ and CMPTUN on a signaling NaN only.

(defmacro ieee-cmp-op (pred signals q)
  `(let ((x (dnz :f64 (reg f fa))) (y (dnz :f64 (reg f fb))))
     (denormal-trap-when (or (fsubnormal-p :f64 x) (fsubnormal-p :f64 y)) ,q)
     (let ((inv ,(if signals `(fcmp-signals :f64 ,signals x y) `(b2i (/= (fflags feq :f64 x y) 0)))))
       (note-fpcr (if (= inv 1) +sum-inv+ 0))
       (if (= inv 1)
           (fp-trap +sum-inv+ ,q)
           (set-reg f fc (if (= (,pred :f64 x y) 1) #x4000000000000000 0))))))

(deffp cmpteq (:doc "Compare T_floating Equal") (ieee-cmp-op feq nil %q))
(deffp cmptlt (:doc "Compare T_floating Less Than") (ieee-cmp-op flt :lt %q))
(deffp cmptle (:doc "Compare T_floating Less Than or Equal") (ieee-cmp-op fle :le %q))
(deffp cmptun (:doc "Compare T_floating Unordered") (ieee-cmp-op funord nil %q))

;;; ---- conversions ------------------------------------------------------------------

;; CVTTS: T to S, rounded
(defmacro cvtts-op (q)
  (let ((rm (qual-rm q)))
    `(let ((y (dnz :f64 (reg f fb))))
       (denormal-trap-when (fsubnormal-p :f64 y) ,q)
       (ieee-finish :f32 (if (fnan-p :f64 y) (fcvt :f32 :f64 :rne (fquiet :f64 y)) (fcvt :f32 :f64 ,rm y))
                    (fflags fcvt :f32 :f64 ,rm y) ,q))))
(deffp cvtts (:doc "Convert T_floating to S_floating") (cvtts-op %q))

;; CVTST: S to T, exact (its only qualifier is /S)
(deffp cvtst (:doc "Convert S_floating to T_floating")
  (let ((y (dnz :f32 (reg-to-s (reg f fb)))))
    (denormal-trap-when (fsubnormal-p :f32 y) %q)
    (let ((fl (fflags fcvt :f64 :f32 :rne y)))
      (note-fpcr (flags-sum fl))
      (if (/= (logand fl +fflag-invalid+) 0)
          (fp-trap +sum-inv+ %q)
          (set-reg f fc (fcvt :f64 :f32 :rne y))))))

;; CVTQS, CVTQT: the quadword integer Fb, rounded (inexact traps with /SUI)
(defmacro cvtq-op (fmt q)
  (let ((rm (qual-rm q)))
    `(let ((i (sext 64 (reg f fb))))
       (ieee-finish ,fmt (int-to-f ,fmt ,rm i) (fflags int-to-f ,fmt ,rm i) ,q))))
(deffp cvtqs (:doc "Convert Quadword to S_floating") (cvtq-op :f32 %q))
(deffp cvtqt (:doc "Convert Quadword to T_floating") (cvtq-op :f64 %q))

;; CVTTQ: T to a quadword integer, rounded. A NaN or an infinity is an
;; invalid operation trap. A value outside the quadword range gives the
;; low 64 bits of the integer and, with /V, an integer overflow trap;
;; inexact traps with /SVI [AAH] 4.10.? *(unverified)*
(defmacro cvttq-op (q)
  (let ((rm (qual-rm q)))
    `(let ((y (dnz :f64 (reg f fb))))
       (denormal-trap-when (fsubnormal-p :f64 y) ,q)
       (if (or (fnan-p :f64 y) (finf-p :f64 y))
           (progn (note-fpcr +sum-inv+) (fp-trap +sum-inv+ ,q))
           (let* ((z (fround-int :f64 ,rm y))
                  (fl (fflags fround-int :f64 ,rm y))
                  (sig (fsig :f64 z)) (e (funit-exp :f64 z))
                  (n (if (= sig 0) 0 (+ (integer-length sig) e)))
                  (mag (if (>= e 64) 0 (wrap 64 (ash sig e))))
                  (neg (= (fsign :f64 z) 1))
                  (ovf (if neg (or (> n 64) (and (= n 64) (/= mag #x8000000000000000))) (> n 63)))
                  (sum (logior (if ovf +sum-iov+ 0) (if (/= (logand fl +fflag-inexact+) 0) +sum-ine+ 0)))
                  (traps (logand sum (logior (if (= (q-u ,q) 1) +sum-iov+ 0) (if (= (q-i ,q) 1) +sum-ine+ 0)))))
             (note-fpcr sum)
             (if (/= traps 0)
                 (fp-trap traps ,q)
                 (set-reg f fc (wrap 64 (if neg (- mag) mag)))))))))
(deffp cvttq (:doc "Convert T_floating to Quadword") (cvttq-op %q))

;; CVTLQ: the longword in Fb's bits 63-62 and 58-29, sign-extended
(deffp cvtlq (:doc "Convert Longword to Quadword")
  (let ((v (reg f fb)))
    (set-reg f fc (wrap 64 (sext 32 (logior (ash (bit-field v 62 2) 30) (bit-field v 29 30)))))))

;; CVTQL: Fb's low longword into bits 63-62 and 58-29 (the rest zero); with
;; /V a value outside the longword range writes the result and traps
;; (integer overflow)
(deffp cvtql (:doc "Convert Quadword to Longword")
  (let ((v (reg f fb)))
    (set-reg f fc (logior (ash (bit-field v 30 2) 62) (ash (bit-field v 0 30) 29)))
    (when (/= (sext 64 v) (sext 32 v))
      (note-fpcr +sum-iov+)
      (when (= (q-u %q) 1)
        (arith-trap :overflow (logior +sum-iov+ (if (= (q-s %q) 1) +sum-swc+ 0)) (+ 32 fc))))))

;;; ---- sign copies, conditional moves, FPCR -----------------------------------------

(defalpha cpys (:doc "Copy Sign")
  (set-reg f fc (logior (logand (reg f fa) #x8000000000000000) (wrap 63 (reg f fb)))))
(defalpha cpysn (:doc "Copy Sign Negate")
  (set-reg f fc (logior (logand (logxor (reg f fa) #x8000000000000000) #x8000000000000000)
                        (wrap 63 (reg f fb)))))
(defalpha cpyse (:doc "Copy Sign and Exponent")
  (set-reg f fc (logior (logand (reg f fa) #xFFF0000000000000) (wrap 52 (reg f fb)))))

;; FCMOVxx: Fc <- Fb when Fa satisfies the test; the tests read Fa as a
;; sign and a magnitude, -0 equal to +0
(defmacro deffcmov (name doc test)
  `(defalpha ,name (:doc ,doc)
     (let* ((a (reg f fa)) (neg (= (bit-at a 63) 1)) (zero (= (wrap 63 a) 0)))
       (declare (ignorable neg zero))
       (when ,test (set-reg f fc (reg f fb))))))
(deffcmov fcmoveq "Floating Conditional Move if Equal to Zero" zero)
(deffcmov fcmovne "Floating Conditional Move if Not Equal to Zero" (not zero))
(deffcmov fcmovlt "Floating Conditional Move if Less Than Zero" (and neg (not zero)))
(deffcmov fcmovge "Floating Conditional Move if Greater Than or Equal to Zero" (or (not neg) zero))
(deffcmov fcmovle "Floating Conditional Move if Less Than or Equal to Zero" (or neg zero))
(deffcmov fcmovgt "Floating Conditional Move if Greater Than Zero" (and (not neg) (not zero)))

;; MT_FPCR, MF_FPCR: Fa is the source and the destination (Fb and Fc are
;; Fa in the handbook's encoding); bits 47-0 read as zero
(defalpha mt_fpcr (:doc "Move to Floating-Point Control Register")
  (set-reg fpcr (logand (reg f fa) +fpcr-mask+)))
(defalpha mf_fpcr (:doc "Move from Floating-Point Control Register")
  (set-reg f fa (reg fpcr)))

;;; ---- floating branches ------------------------------------------------------------

(defmacro deffbr (name doc test)
  `(defalpha ,name (:doc ,doc) (:shadow-end t)
     (let* ((a (reg f fa)) (neg (= (bit-at a 63) 1)) (zero (= (wrap 63 a) 0)))
       (declare (ignorable neg zero))
       (when ,test (branch-to (br-target))))))
(deffbr fbeq "Floating Branch if Equal to Zero" zero)
(deffbr fbne "Floating Branch if Not Equal to Zero" (not zero))
(deffbr fblt "Floating Branch if Less Than Zero" (and neg (not zero)))
(deffbr fbge "Floating Branch if Greater Than or Equal to Zero" (or (not neg) zero))
(deffbr fble "Floating Branch if Less Than or Equal to Zero" (or neg zero))
(deffbr fbgt "Floating Branch if Greater Than Zero" (and (not neg) (not zero)))

;;; ---- loads and stores -------------------------------------------------------------

(defalpha lds (:doc "Load S_floating") (set-reg f fa (s-to-reg (ld 32 (mem-va)))))
(defalpha ldt (:doc "Load T_floating") (set-reg f fa (ld 64 (mem-va))))
(defalpha sts (:doc "Store S_floating") (st 32 (mem-va) (reg-to-s (reg f fa))))
(defalpha stt (:doc "Store T_floating") (st 64 (mem-va) (reg f fa)))

;;; ---- FIX: moves between the register files ------------------------------------------

(defalpha itofs (:doc "Integer Register to Floating-Point Register, S_floating")
  (set-reg f fc (s-to-reg (wrap 32 (reg r ra)))))
(defalpha itoft (:doc "Integer Register to Floating-Point Register, T_floating")
  (set-reg f fc (reg r ra)))
(defalpha ftois (:doc "Floating-Point Register to Integer Register, S_floating")
  (set-reg r rc (wrap 64 (sext 32 (reg-to-s (reg f fa))))))
(defalpha ftoit (:doc "Floating-Point Register to Integer Register, T_floating")
  (set-reg r rc (reg f fa)))
