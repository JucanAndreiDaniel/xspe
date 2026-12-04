;;;; mmi.lisp - the R5900's multimedia instructions (MMI): parallel operations on its 128-bit GPRs, HI and LO.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [EECORE] (EE Core Instruction Set Manual, "MMI instructions") and
;;;; [EEUM] (EE Core User's Manual, ch. 3 "Multimedia instructions"). Where
;;;; the manuals leave a result open (division by zero, the halves PHMADH
;;;; and PHMSBH write besides their sums) the values are PCSX2's [PCSX2]
;;;; (pcsx2/MMI.cpp at commit 2d5faa6), cited at each.
;;;;
;;;; A GPR here is 128 bits, (gprq n) = gprhi:gpr (ee.lisp); HI and LO are
;;;; 128 bits too, hi1:hi and lo1:lo (HIQ, LOQ). r0 reads 0 and a write to it
;;;; is dropped (SET-GPRQ).
;;;;
;;;; Lane numbering. The manuals number a register's elements from the least
;;;; significant: word 0 is bits 31..0, halfword 7 bits 127..112 (the
;;;; R5900 is little-endian), which is core's canonical numbering (lane-le,
;;;; docs/norm.md topic 5). A lane-wise operation (padd, pcgt, pmax ...) is
;;;; the same in any numbering and is written with VMAP, so that instruction
;;;; selection matches it with a host's lane maps. An operation that moves
;;;; elements (pext, ppac, pexch ...) is written with (lane-le w v i),
;;;; element i of width w, and (pack w e0 e1 ...), e0 the least significant.
;;;; Saturations are core's sats and satu.

(in-package :isa.mips)

;;; ---- helpers ----------------------------------------------------------------------

;; the 128-bit value whose elements of width W are ES, the first the least significant
(defmacro pack (w &rest es)
  `(logior ,@(loop for e in es for i from 0
                   collect (if (= i 0) `(wrap ,w ,e) `(ash (wrap ,w ,e) ,(* w i))))))

;; an all-ones lane of width W for a true test, else 0 (the compares)
(defmacro lane-flag (w test) `(if ,test ,(1- (ash 1 w)) 0))

;; write the 128-bit HI or LO
(defmacro set-hiq (v)
  (let ((x (gensym "V")))
    `(let ((,x ,v)) (progn (set-reg hi (wrap 64 ,x)) (set-reg hi1 (wrap 64 (ash ,x -64)))))))
(defmacro set-loq (v)
  (let ((x (gensym "V")))
    `(let ((,x ,v)) (progn (set-reg lo (wrap 64 ,x)) (set-reg lo1 (wrap 64 (ash ,x -64)))))))

;; rd <- (vmap W FN rs rt): a lane-wise operation on rs and rt
(defmacro pmap2 (w fn) `(set-gprq rd (vmap ,w ,fn (gprq rs) (gprq rt))))
;; rd <- (vmap W FN rt)
(defmacro pmap1 (w fn) `(set-gprq rd (vmap ,w ,fn (gprq rt))))

;; rd <- elements of S (rs) and TT (rt) placed by (pack w e...), each (s i) or (tt i)
(defmacro pperm (w &rest es)
  `(let (,@(when (find 's es :key #'car) '((s (gprq rs))))
         ,@(when (find 'tt es :key #'car) '((tt (gprq rt)))))
     (set-gprq rd (pack ,w ,@(mapcar (lambda (e) `(lane-le ,w ,(if (eq (car e) 's) 's 'tt) ,(second e))) es)))))

;;; ---- add and subtract ([EECORE] PADDB/H/W PSUBB/H/W, PADDS*, PSUBS*, PADDU*, PSUBU*) --
;;; wrapping, signed saturating (to [-2^(w-1), 2^(w-1) - 1]), unsigned
;;; saturating (to [0, 2^w - 1])

(defmips paddw (:asm "paddw" rd rs rt) (:doc "Parallel Add Word")
  (pmap2 32 (lambda (a b) (wrap 32 (+ a b)))))
(defmips paddh (:asm "paddh" rd rs rt) (:doc "Parallel Add Halfword")
  (pmap2 16 (lambda (a b) (wrap 16 (+ a b)))))
(defmips paddb (:asm "paddb" rd rs rt) (:doc "Parallel Add Byte")
  (pmap2 8 (lambda (a b) (wrap 8 (+ a b)))))
(defmips psubw (:asm "psubw" rd rs rt) (:doc "Parallel Subtract Word")
  (pmap2 32 (lambda (a b) (wrap 32 (- a b)))))
(defmips psubh (:asm "psubh" rd rs rt) (:doc "Parallel Subtract Halfword")
  (pmap2 16 (lambda (a b) (wrap 16 (- a b)))))
(defmips psubb (:asm "psubb" rd rs rt) (:doc "Parallel Subtract Byte")
  (pmap2 8 (lambda (a b) (wrap 8 (- a b)))))

(defmips paddsw (:asm "paddsw" rd rs rt) (:doc "Parallel Add with Signed Saturation Word")
  (pmap2 32 (lambda (a b) (wrap 32 (sats 32 (+ (sext 32 a) (sext 32 b)))))))
(defmips paddsh (:asm "paddsh" rd rs rt) (:doc "Parallel Add with Signed Saturation Halfword")
  (pmap2 16 (lambda (a b) (wrap 16 (sats 16 (+ (sext 16 a) (sext 16 b)))))))
(defmips paddsb (:asm "paddsb" rd rs rt) (:doc "Parallel Add with Signed Saturation Byte")
  (pmap2 8 (lambda (a b) (wrap 8 (sats 8 (+ (sext 8 a) (sext 8 b)))))))
(defmips psubsw (:asm "psubsw" rd rs rt) (:doc "Parallel Subtract with Signed Saturation Word")
  (pmap2 32 (lambda (a b) (wrap 32 (sats 32 (- (sext 32 a) (sext 32 b)))))))
(defmips psubsh (:asm "psubsh" rd rs rt) (:doc "Parallel Subtract with Signed Saturation Halfword")
  (pmap2 16 (lambda (a b) (wrap 16 (sats 16 (- (sext 16 a) (sext 16 b)))))))
(defmips psubsb (:asm "psubsb" rd rs rt) (:doc "Parallel Subtract with Signed Saturation Byte")
  (pmap2 8 (lambda (a b) (wrap 8 (sats 8 (- (sext 8 a) (sext 8 b)))))))

(defmips padduw (:asm "padduw" rd rs rt) (:doc "Parallel Add with Unsigned Saturation Word")
  (pmap2 32 (lambda (a b) (satu 32 (+ a b)))))
(defmips padduh (:asm "padduh" rd rs rt) (:doc "Parallel Add with Unsigned Saturation Halfword")
  (pmap2 16 (lambda (a b) (satu 16 (+ a b)))))
(defmips paddub (:asm "paddub" rd rs rt) (:doc "Parallel Add with Unsigned Saturation Byte")
  (pmap2 8 (lambda (a b) (satu 8 (+ a b)))))
(defmips psubuw (:asm "psubuw" rd rs rt) (:doc "Parallel Subtract with Unsigned Saturation Word")
  (pmap2 32 (lambda (a b) (satu 32 (- a b)))))
(defmips psubuh (:asm "psubuh" rd rs rt) (:doc "Parallel Subtract with Unsigned Saturation Halfword")
  (pmap2 16 (lambda (a b) (satu 16 (- a b)))))
(defmips psubub (:asm "psubub" rd rs rt) (:doc "Parallel Subtract with Unsigned Saturation Byte")
  (pmap2 8 (lambda (a b) (satu 8 (- a b)))))

;; PADSBH: "halfwords 3..0 rs - rt, halfwords 7..4 rs + rt"
(defmips padsbh (:asm "padsbh" rd rs rt) (:doc "Parallel Add/Subtract Halfword")
  (let ((s (gprq rs)) (tt (gprq rt)))
    (set-gprq rd (pack 16 (- (lane-le 16 s 0) (lane-le 16 tt 0)) (- (lane-le 16 s 1) (lane-le 16 tt 1))
                       (- (lane-le 16 s 2) (lane-le 16 tt 2)) (- (lane-le 16 s 3) (lane-le 16 tt 3))
                       (+ (lane-le 16 s 4) (lane-le 16 tt 4)) (+ (lane-le 16 s 5) (lane-le 16 tt 5))
                       (+ (lane-le 16 s 6) (lane-le 16 tt 6)) (+ (lane-le 16 s 7) (lane-le 16 tt 7))))))

;;; ---- compare, maximum, minimum, absolute value ([EECORE] PCEQ* PCGT* PMAX* PMIN* PABS*)
;;; pcgt/pmax/pmin compare signed; pceq bitwise. PABSW/PABSH saturate the
;;; most negative value to the largest positive one (#x80000000 -> #x7FFFFFFF)

(defmips pceqw (:asm "pceqw" rd rs rt) (:doc "Parallel Compare for Equal Word")
  (pmap2 32 (lambda (a b) (lane-flag 32 (= a b)))))
(defmips pceqh (:asm "pceqh" rd rs rt) (:doc "Parallel Compare for Equal Halfword")
  (pmap2 16 (lambda (a b) (lane-flag 16 (= a b)))))
(defmips pceqb (:asm "pceqb" rd rs rt) (:doc "Parallel Compare for Equal Byte")
  (pmap2 8 (lambda (a b) (lane-flag 8 (= a b)))))
(defmips pcgtw (:asm "pcgtw" rd rs rt) (:doc "Parallel Compare for Greater Than Word")
  (pmap2 32 (lambda (a b) (lane-flag 32 (> (sext 32 a) (sext 32 b))))))
(defmips pcgth (:asm "pcgth" rd rs rt) (:doc "Parallel Compare for Greater Than Halfword")
  (pmap2 16 (lambda (a b) (lane-flag 16 (> (sext 16 a) (sext 16 b))))))
(defmips pcgtb (:asm "pcgtb" rd rs rt) (:doc "Parallel Compare for Greater Than Byte")
  (pmap2 8 (lambda (a b) (lane-flag 8 (> (sext 8 a) (sext 8 b))))))

(defmips pmaxw (:asm "pmaxw" rd rs rt) (:doc "Parallel Maximize Word")
  (pmap2 32 (lambda (a b) (if (> (sext 32 a) (sext 32 b)) a b))))
(defmips pmaxh (:asm "pmaxh" rd rs rt) (:doc "Parallel Maximize Halfword")
  (pmap2 16 (lambda (a b) (if (> (sext 16 a) (sext 16 b)) a b))))
(defmips pminw (:asm "pminw" rd rs rt) (:doc "Parallel Minimize Word")
  (pmap2 32 (lambda (a b) (if (< (sext 32 a) (sext 32 b)) a b))))
(defmips pminh (:asm "pminh" rd rs rt) (:doc "Parallel Minimize Halfword")
  (pmap2 16 (lambda (a b) (if (< (sext 16 a) (sext 16 b)) a b))))

(defmips pabsw (:asm "pabsw" rd rt) (:doc "Parallel Absolute Word")
  (pmap1 32 (lambda (a) (if (= a #x80000000) #x7FFFFFFF (wrap 32 (abs (sext 32 a)))))))
(defmips pabsh (:asm "pabsh" rd rt) (:doc "Parallel Absolute Halfword")
  (pmap1 16 (lambda (a) (if (= a #x8000) #x7FFF (wrap 16 (abs (sext 16 a)))))))

;;; ---- logic ([EECORE] PAND POR PXOR PNOR): the whole 128 bits ----------------------------

(defmips pand (:asm "pand" rd rs rt) (:doc "Parallel And")
  (set-gprq rd (logand (gprq rs) (gprq rt))))
(defmips por (:asm "por" rd rs rt) (:doc "Parallel Or")
  (set-gprq rd (logior (gprq rs) (gprq rt))))
(defmips pxor (:asm "pxor" rd rs rt) (:doc "Parallel Exclusive Or")
  (set-gprq rd (logxor (gprq rs) (gprq rt))))
(defmips pnor (:asm "pnor" rd rs rt) (:doc "Parallel Not Or")
  (set-gprq rd (wrap 128 (lognot (logior (gprq rs) (gprq rt))))))

;;; ---- shifts ([EECORE] PSLLH PSRLH PSRAH PSLLW PSRLW PSRAW, PSLLVW PSRLVW PSRAVW) -------
;;; halfword shifts by sa3..0, word shifts by sa4..0. The variable forms
;;; shift words 0 and 2 by rs's words 0 and 2 (bits 4..0) and sign-extend
;;; each 32-bit result into the doubleword.

(defmips psllh (:asm "psllh" rd rt sa) (:doc "Parallel Shift Left Logical Halfword")
  (pmap1 16 (lambda (a) (wrap 16 (ash a (wrap 4 sa))))))
(defmips psrlh (:asm "psrlh" rd rt sa) (:doc "Parallel Shift Right Logical Halfword")
  (pmap1 16 (lambda (a) (ash a (- (wrap 4 sa))))))
(defmips psrah (:asm "psrah" rd rt sa) (:doc "Parallel Shift Right Arithmetic Halfword")
  (pmap1 16 (lambda (a) (wrap 16 (ash (sext 16 a) (- (wrap 4 sa)))))))
(defmips psllw (:asm "psllw" rd rt sa) (:doc "Parallel Shift Left Logical Word")
  (pmap1 32 (lambda (a) (wrap 32 (ash a sa)))))
(defmips psrlw (:asm "psrlw" rd rt sa) (:doc "Parallel Shift Right Logical Word")
  (pmap1 32 (lambda (a) (ash a (- sa)))))
(defmips psraw (:asm "psraw" rd rt sa) (:doc "Parallel Shift Right Arithmetic Word")
  (pmap1 32 (lambda (a) (wrap 32 (ash (sext 32 a) (- sa))))))

(defmips psllvw (:asm "psllvw" rd rt rs) (:doc "Parallel Shift Left Logical Variable Word")
  (let ((s (gprq rs)) (tt (gprq rt)))
    (set-gprq rd (pack 64 (sext 32 (ash (lane-le 32 tt 0) (wrap 5 (lane-le 32 s 0))))
                       (sext 32 (ash (lane-le 32 tt 2) (wrap 5 (lane-le 32 s 2))))))))
(defmips psrlvw (:asm "psrlvw" rd rt rs) (:doc "Parallel Shift Right Logical Variable Word")
  (let ((s (gprq rs)) (tt (gprq rt)))
    (set-gprq rd (pack 64 (sext 32 (ash (lane-le 32 tt 0) (- (wrap 5 (lane-le 32 s 0)))))
                       (sext 32 (ash (lane-le 32 tt 2) (- (wrap 5 (lane-le 32 s 2)))))))))
(defmips psravw (:asm "psravw" rd rt rs) (:doc "Parallel Shift Right Arithmetic Variable Word")
  (let ((s (gprq rs)) (tt (gprq rt)))
    (set-gprq rd (pack 64 (ash (sext 32 (lane-le 32 tt 0)) (- (wrap 5 (lane-le 32 s 0))))
                       (ash (sext 32 (lane-le 32 tt 2)) (- (wrap 5 (lane-le 32 s 2))))))))

;; QFSRV: "GPR[rd] <- (GPR[rs] || GPR[rt]) >> SA", 256 bits shifted right,
;; the low 128 kept. SA holds a byte count (ee.lisp); its low 4 bits are
;; used. Of rs, the low N bits stay, above rt's; written so that no
;; intermediate value exceeds 128 bits.
(defmips qfsrv (:asm "qfsrv" rd rs rt) (:doc "Quadword Funnel Shift Right Variable")
  (let ((n (* 8 (wrap 4 (reg sa)))) (s (gprq rs)) (tt (gprq rt)))
    (set-gprq rd (if (= n 0)
                     tt
                     (logior (ash tt (- n))
                             (ash (logand s (1- (ash 1 n))) (- 128 n)))))))

;;; ---- leading sign bits ([EECORE] PLZCW) ---------------------------------------------
;;; "the number of leading bits equal to the sign bit, minus one", for words
;;; 0 and 1; the high doubleword of rd is left as it is (as PCSX2's PLZCW)

(defmacro lead-sign-1 (x)
  `(let ((v ,x)) (- (clz 32 (if (= (bit-at v 31) 1) (lognot v) v)) 1)))

(defmips plzcw (:asm "plzcw" rd rs) (:doc "Parallel Leading Zero or One Count Word")
  (set-reg gpr rd (pack 32 (lead-sign-1 (lane-le 32 (reg gpr rs) 0)) (lead-sign-1 (lane-le 32 (reg gpr rs) 1)))))

;;; ---- pack, extend, interleave, copy, exchange --------------------------------------
;;; element lists as the manuals give them, element 0 first

;; PEXTLW: "rd <- rs.w1 rt.w1 rs.w0 rt.w0" (most significant first)
(defmips pextlw (:asm "pextlw" rd rs rt) (:doc "Parallel Extend Lower from Word")
  (pperm 32 (tt 0) (s 0) (tt 1) (s 1)))
(defmips pextuw (:asm "pextuw" rd rs rt) (:doc "Parallel Extend Upper from Word")
  (pperm 32 (tt 2) (s 2) (tt 3) (s 3)))
(defmips pextlh (:asm "pextlh" rd rs rt) (:doc "Parallel Extend Lower from Halfword")
  (pperm 16 (tt 0) (s 0) (tt 1) (s 1) (tt 2) (s 2) (tt 3) (s 3)))
(defmips pextuh (:asm "pextuh" rd rs rt) (:doc "Parallel Extend Upper from Halfword")
  (pperm 16 (tt 4) (s 4) (tt 5) (s 5) (tt 6) (s 6) (tt 7) (s 7)))
(defmips pextlb (:asm "pextlb" rd rs rt) (:doc "Parallel Extend Lower from Byte")
  (pperm 8 (tt 0) (s 0) (tt 1) (s 1) (tt 2) (s 2) (tt 3) (s 3)
         (tt 4) (s 4) (tt 5) (s 5) (tt 6) (s 6) (tt 7) (s 7)))
(defmips pextub (:asm "pextub" rd rs rt) (:doc "Parallel Extend Upper from Byte")
  (pperm 8 (tt 8) (s 8) (tt 9) (s 9) (tt 10) (s 10) (tt 11) (s 11)
         (tt 12) (s 12) (tt 13) (s 13) (tt 14) (s 14) (tt 15) (s 15)))

(defmips ppacw (:asm "ppacw" rd rs rt) (:doc "Parallel Pack to Word")
  (pperm 32 (tt 0) (tt 2) (s 0) (s 2)))
(defmips ppach (:asm "ppach" rd rs rt) (:doc "Parallel Pack to Halfword")
  (pperm 16 (tt 0) (tt 2) (tt 4) (tt 6) (s 0) (s 2) (s 4) (s 6)))
(defmips ppacb (:asm "ppacb" rd rs rt) (:doc "Parallel Pack to Byte")
  (pperm 8 (tt 0) (tt 2) (tt 4) (tt 6) (tt 8) (tt 10) (tt 12) (tt 14)
         (s 0) (s 2) (s 4) (s 6) (s 8) (s 10) (s 12) (s 14)))

(defmips pinth (:asm "pinth" rd rs rt) (:doc "Parallel Interleave Halfword")
  (pperm 16 (tt 0) (s 4) (tt 1) (s 5) (tt 2) (s 6) (tt 3) (s 7)))
(defmips pinteh (:asm "pinteh" rd rs rt) (:doc "Parallel Interleave Even Halfword")
  (pperm 16 (tt 0) (s 0) (tt 2) (s 2) (tt 4) (s 4) (tt 6) (s 6)))

(defmips pcpyld (:asm "pcpyld" rd rs rt) (:doc "Parallel Copy Lower Doubleword")
  (pperm 64 (tt 0) (s 0)))
(defmips pcpyud (:asm "pcpyud" rd rs rt) (:doc "Parallel Copy Upper Doubleword")
  (pperm 64 (s 1) (tt 1)))
(defmips pcpyh (:asm "pcpyh" rd rt) (:doc "Parallel Copy Halfword")
  (pperm 16 (tt 0) (tt 0) (tt 0) (tt 0) (tt 4) (tt 4) (tt 4) (tt 4)))

(defmips pexch (:asm "pexch" rd rt) (:doc "Parallel Exchange Center Halfword")
  (pperm 16 (tt 0) (tt 2) (tt 1) (tt 3) (tt 4) (tt 6) (tt 5) (tt 7)))
(defmips pexcw (:asm "pexcw" rd rt) (:doc "Parallel Exchange Center Word")
  (pperm 32 (tt 0) (tt 2) (tt 1) (tt 3)))
(defmips pexeh (:asm "pexeh" rd rt) (:doc "Parallel Exchange Even Halfword")
  (pperm 16 (tt 2) (tt 1) (tt 0) (tt 3) (tt 6) (tt 5) (tt 4) (tt 7)))
(defmips pexew (:asm "pexew" rd rt) (:doc "Parallel Exchange Even Word")
  (pperm 32 (tt 2) (tt 1) (tt 0) (tt 3)))
(defmips prevh (:asm "prevh" rd rt) (:doc "Parallel Reverse Halfword")
  (pperm 16 (tt 3) (tt 2) (tt 1) (tt 0) (tt 7) (tt 6) (tt 5) (tt 4)))
(defmips prot3w (:asm "prot3w" rd rt) (:doc "Parallel Rotate 3 Words")
  (pperm 32 (tt 1) (tt 2) (tt 0) (tt 3)))

;; PEXT5: each word's 1-5-5-5 pixel (bits 15..0) to 8-bit channels, the
;; 5 bits at the top of each byte, A at bit 31
(defmips pext5 (:asm "pext5" rd rt) (:doc "Parallel Extend from 5 bits")
  (pmap1 32 (lambda (x) (logior (ash (bit-field x 0 5) 3) (ash (bit-field x 5 5) 11)
                                (ash (bit-field x 10 5) 19) (ash (bit-at x 15) 31)))))
;; PPAC5: the inverse, the top 5 bits of each byte channel; bits 31..16 0
(defmips ppac5 (:asm "ppac5" rd rt) (:doc "Parallel Pack to 5 bits")
  (pmap1 32 (lambda (x) (logior (bit-field x 3 5) (ash (bit-field x 11 5) 5)
                                (ash (bit-field x 19 5) 10) (ash (bit-at x 31) 15)))))

;;; ---- HI and LO ([EECORE] PMFHI PMFLO PMTHI PMTLO PMFHL PMTHL) ------------------------

(defmips pmfhi (:asm "pmfhi" rd) (:doc "Parallel Move from HI Register")
  (set-gprq rd (hiq)))
(defmips pmflo (:asm "pmflo" rd) (:doc "Parallel Move from LO Register")
  (set-gprq rd (loq)))
(defmips pmthi (:asm "pmthi" rs) (:doc "Parallel Move to HI Register")
  (set-hiq (gprq rs)))
(defmips pmtlo (:asm "pmtlo" rs) (:doc "Parallel Move to LO Register")
  (set-loq (gprq rs)))

;; PMFHL.LW: "rd <- HI.w2 LO.w2 HI.w0 LO.w0" (most significant first)
(defmips pmfhl.lw (:asm "pmfhl.lw" rd) (:doc "Parallel Move from HI/LO Register, Lower Word")
  (let ((h (hiq)) (l (loq)))
    (set-gprq rd (pack 32 (lane-le 32 l 0) (lane-le 32 h 0) (lane-le 32 l 2) (lane-le 32 h 2)))))
;; PMFHL.UW: the upper words, 1 and 3
(defmips pmfhl.uw (:asm "pmfhl.uw" rd) (:doc "Parallel Move from HI/LO Register, Upper Word")
  (let ((h (hiq)) (l (loq)))
    (set-gprq rd (pack 32 (lane-le 32 l 1) (lane-le 32 h 1) (lane-le 32 l 3) (lane-le 32 h 3)))))
;; PMFHL.SLW: each doubleword HI.w:LO.w (words 0, then 2) saturated to a
;; signed 32-bit value, sign-extended to 64 bits
(defmips pmfhl.slw (:asm "pmfhl.slw" rd) (:doc "Parallel Move from HI/LO Register, Signed Lower Word, Saturated")
  (let ((h (hiq)) (l (loq)))
    (set-gprq rd (pack 64 (sats 32
                                    (sext 64 (logior (ash (lane-le 32 h 0) 32) (lane-le 32 l 0))))
                       (sats 32
                                 (sext 64 (logior (ash (lane-le 32 h 2) 32) (lane-le 32 l 2))))))))
;; PMFHL.LH: the lower halfword of each word: LO.h0 LO.h2 HI.h0 HI.h2 LO.h4 LO.h6 HI.h4 HI.h6
(defmips pmfhl.lh (:asm "pmfhl.lh" rd) (:doc "Parallel Move from HI/LO Register, Lower Halfword")
  (let ((h (hiq)) (l (loq)))
    (set-gprq rd (pack 16 (lane-le 16 l 0) (lane-le 16 l 2) (lane-le 16 h 0) (lane-le 16 h 2)
                       (lane-le 16 l 4) (lane-le 16 l 6) (lane-le 16 h 4) (lane-le 16 h 6)))))
;; PMFHL.SH: each word saturated to a signed halfword, the same order by words
(defmacro sat16 (x) `(sats 16 (sext 32 ,x)))
(defmips pmfhl.sh (:asm "pmfhl.sh" rd) (:doc "Parallel Move from HI/LO Register, Signed Halfword, Saturated")
  (let ((h (hiq)) (l (loq)))
    (set-gprq rd (pack 16 (sat16 (lane-le 32 l 0)) (sat16 (lane-le 32 l 1)) (sat16 (lane-le 32 h 0)) (sat16 (lane-le 32 h 1))
                       (sat16 (lane-le 32 l 2)) (sat16 (lane-le 32 l 3)) (sat16 (lane-le 32 h 2)) (sat16 (lane-le 32 h 3))))))

;; PMTHL.LW: "LO.w0 <- rs.w0, HI.w0 <- rs.w1, LO.w2 <- rs.w2, HI.w2 <- rs.w3";
;; words 1 and 3 of HI and LO are kept
(defmips pmthl.lw (:asm "pmthl.lw" rs) (:doc "Parallel Move to HI/LO Register, Lower Word")
  (let ((s (gprq rs)) (h (hiq)) (l (loq)))
    (set-loq (pack 32 (lane-le 32 s 0) (lane-le 32 l 1) (lane-le 32 s 2) (lane-le 32 l 3)))
    (set-hiq (pack 32 (lane-le 32 s 1) (lane-le 32 h 1) (lane-le 32 s 3) (lane-le 32 h 3)))))

;;; ---- parallel multiply and divide ---------------------------------------------------
;;; Words: pipelines 0 and 1 at once, on words 0 and 2. Each 64-bit result
;;; goes to LO (its low word) and HI (its high word) of its doubleword, both
;;; sign-extended, and whole to rd's doubleword.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun pmul-word (signed op i)
    "the 64-bit result for word I: the product of rs's and rt's words I,
     alone or added to (subtracted from) HI.w:LO.w"
    (let ((prod (if signed
                    `(* (sext 32 (lane-le 32 s ,i)) (sext 32 (lane-le 32 tt ,i)))
                    `(* (lane-le 32 s ,i) (lane-le 32 tt ,i)))))
      (if op
          `(,op (logior (ash (lane-le 32 h ,i) 32) (lane-le 32 l ,i)) ,prod)
          prod))))

;; SIGNED: signed product; OP: nil (multiply), + or - (accumulate)
(defmacro pmul-words (signed op)
  `(let* ((s (gprq rs)) (tt (gprq rt)) (h (hiq)) (l (loq))
          (r0 (wrap 64 ,(pmul-word signed op 0)))
          (r1 (wrap 64 ,(pmul-word signed op 2))))
     (declare (ignorable h l))
     (set-loq (pack 64 (sext 32 r0) (sext 32 r1)))
     (set-hiq (pack 64 (sext 32 (ash r0 -32)) (sext 32 (ash r1 -32))))
     (set-gprq rd (pack 64 r0 r1))))

;; PMULTW: "(HI, LO)[dw] <- rs.w[2dw] * rt.w[2dw]; rd.dw <- the product"
(defmips pmultw (:asm "pmultw" rd rs rt) (:doc "Parallel Multiply Word")
  (pmul-words t nil))
(defmips pmultuw (:asm "pmultuw" rd rs rt) (:doc "Parallel Multiply Unsigned Word")
  (pmul-words nil nil))
;; PMADDW: "(HI, LO)[dw] <- (HI.w || LO.w) + rs.w * rt.w". PCSX2's
;; _PMADDW computes HI with a correction for some operands (a division by
;; 2^32 - 1); this is the manual's 64-bit sum.
(defmips pmaddw (:asm "pmaddw" rd rs rt) (:doc "Parallel Multiply-Add Word")
  (pmul-words t +))
(defmips pmadduw (:asm "pmadduw" rd rs rt) (:doc "Parallel Multiply-Add Unsigned Word")
  (pmul-words nil +))
(defmips pmsubw (:asm "pmsubw" rd rs rt) (:doc "Parallel Multiply-Subtract Word")
  (pmul-words t -))

;; PDIVW, PDIVUW: words 0 and 2 divided as DIV/DIVU (ee.lisp, EE-QUOT),
;; quotients to LO's doublewords, remainders to HI's, sign-extended
(defmips pdivw (:asm "pdivw" rs rt) (:doc "Parallel Divide Word")
  (let ((s (gprq rs)) (tt (gprq rt)))
    (set-loq (pack 64 (sext 32 (ee-quot (lane-le 32 s 0) (lane-le 32 tt 0)))
                   (sext 32 (ee-quot (lane-le 32 s 2) (lane-le 32 tt 2)))))
    (set-hiq (pack 64 (sext 32 (ee-rem (lane-le 32 s 0) (lane-le 32 tt 0)))
                   (sext 32 (ee-rem (lane-le 32 s 2) (lane-le 32 tt 2)))))))
(defmips pdivuw (:asm "pdivuw" rs rt) (:doc "Parallel Divide Unsigned Word")
  (let ((s (gprq rs)) (tt (gprq rt)))
    (set-loq (pack 64 (sext 32 (ee-quotu (lane-le 32 s 0) (lane-le 32 tt 0)))
                   (sext 32 (ee-quotu (lane-le 32 s 2) (lane-le 32 tt 2)))))
    (set-hiq (pack 64 (sext 32 (ee-remu (lane-le 32 s 0) (lane-le 32 tt 0)))
                   (sext 32 (ee-remu (lane-le 32 s 2) (lane-le 32 tt 2)))))))

;; PDIVBW: "LO.w[i] <- rs.w[i] div rt.h0; HI.w[i] <- rs.w[i] mod rt.h0",
;; i = 0..3, signed; by zero and -2^31 / -1 as DIV (PCSX2 _PDIVBW)
(defmips pdivbw (:asm "pdivbw" rs rt) (:doc "Parallel Divide Broadcast Word")
  (let ((s (gprq rs)) (d (sext 16 (reg gpr rt))))
    (set-loq (pack 32 (ee-quot (lane-le 32 s 0) d) (ee-quot (lane-le 32 s 1) d)
                   (ee-quot (lane-le 32 s 2) d) (ee-quot (lane-le 32 s 3) d)))
    (set-hiq (pack 32 (ee-rem (lane-le 32 s 0) d) (ee-rem (lane-le 32 s 1) d)
                   (ee-rem (lane-le 32 s 2) d) (ee-rem (lane-le 32 s 3) d)))))

;; Halfwords: PMULTH, PMADDH, PMSUBH: the 32-bit products of halfwords
;; 0..7 (signed) go to LO.w0 LO.w1 HI.w0 HI.w1 LO.w2 LO.w3 HI.w2 HI.w3 (set,
;; added or subtracted); rd <- HI.w2 LO.w2 HI.w0 LO.w0 (most significant first)
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun pmul-half (op src w hh)
    "word W of SRC (HI or LO) after OP with the product of halfwords HH"
    (let ((prod `(* (sext 16 (lane-le 16 s ,hh)) (sext 16 (lane-le 16 tt ,hh)))))
      (if op `(,op (lane-le 32 ,src ,w) ,prod) prod))))

(defmacro pmul-halves (op)
  `(let* ((s (gprq rs)) (tt (gprq rt)) (h (hiq)) (l (loq))
          (nl (pack 32 ,@(loop for (src w hh) in '((l 0 0) (l 1 1) (l 2 4) (l 3 5))
                               collect (pmul-half op src w hh))))
          (nh (pack 32 ,@(loop for (src w hh) in '((h 0 2) (h 1 3) (h 2 6) (h 3 7))
                               collect (pmul-half op src w hh)))))
     (declare (ignorable h l))
     (set-loq nl)
     (set-hiq nh)
     (set-gprq rd (pack 32 (lane-le 32 nl 0) (lane-le 32 nh 0) (lane-le 32 nl 2) (lane-le 32 nh 2)))))

(defmips pmulth (:asm "pmulth" rd rs rt) (:doc "Parallel Multiply Halfword")
  (pmul-halves nil))
(defmips pmaddh (:asm "pmaddh" rd rs rt) (:doc "Parallel Multiply-Add Halfword")
  (pmul-halves +))
(defmips pmsubh (:asm "pmsubh" rd rs rt) (:doc "Parallel Multiply-Subtract Halfword")
  (pmul-halves -))

;; PHMADH, PHMSBH: horizontal: for each pair of halfwords (2k, 2k+1) the
;; 32-bit sum (difference) of their products h[2k+1]*h'[2k+1] +- h[2k]*h'[2k]
;; goes to LO.w0, HI.w0, LO.w2, HI.w2 (k = 0..3) and to rd's words 0..3 in
;; that order. The odd words of HI and LO, which the manual leaves
;; undefined, get the product of the odd halfwords (PHMADH) or its
;; complement (PHMSBH), as PCSX2's _PHMADH_LO / _PHMSBH_LO write them.
(defmacro phm (sign)
  `(let ((s (gprq rs)) (tt (gprq rt)))
     (let* ,(loop for k below 4
                    append `((,(intern (format nil "ODD~D" k)) (* (sext 16 (lane-le 16 s ,(+ 1 (* 2 k))))
                                                                   (sext 16 (lane-le 16 tt ,(+ 1 (* 2 k))))))
                             (,(intern (format nil "SUM~D" k))
                              (,sign ,(intern (format nil "ODD~D" k))
                                     (* (sext 16 (lane-le 16 s ,(* 2 k))) (sext 16 (lane-le 16 tt ,(* 2 k))))))
                             (,(intern (format nil "AUX~D" k))
                              ,(if (eq sign '+) (intern (format nil "ODD~D" k))
                                   `(lognot ,(intern (format nil "ODD~D" k)))))))
       (set-loq (pack 32 sum0 aux0 sum2 aux2))
       (set-hiq (pack 32 sum1 aux1 sum3 aux3))
       (set-gprq rd (pack 32 sum0 sum1 sum2 sum3)))))

(defmips phmadh (:asm "phmadh" rd rs rt) (:doc "Parallel Horizontal Multiply-Add Halfword")
  (phm +))
(defmips phmsbh (:asm "phmsbh" rd rs rt) (:doc "Parallel Horizontal Multiply-Subtract Halfword")
  (phm -))
