;;;; ee.lisp - the R5900's own non-multimedia instructions: 3-operand multiply, multiply-add, pipeline 1, SA, 128-bit loads and stores.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; From [EECORE] (the EE Core Instruction Set Manual: MULT, MADD, MULT1 ...,
;;;; MFSA, MTSAB, LQ, SQ) and [EEUM] (the EE Core User's Manual, ch. 3 the
;;;; second multiply/divide pipeline, the 128-bit GPRs), with PCSX2's
;;;; interpreter [PCSX2] (pcsx2/R5900OpcodeImpl.cpp and MMI.cpp at commit
;;;; 2d5faa6) as the executable reference for what the manuals leave open
;;;; (division by zero, MTSAB's unit).
;;;;
;;;; HI and LO are 128 bits on the R5900: pipeline 0 (mult, div ...) writes
;;;; their low 64 bits (hi, lo), pipeline 1 (mult1, div1 ...) their high 64
;;;; bits (hi1, lo1), and the parallel instructions (mmi.lisp) both. A 32-bit
;;;; result in HI or LO is sign-extended to 64 bits, as in MIPS III
;;;; ([MIPSIV] MULT: "LO <- sign_extend(prod31..0)").
;;;;
;;;; GPRs are 128 bits: (gprq n) reads gprhi:gpr, (set-gprq n v) writes both
;;;; halves (not r0). Helpers here are the R5900's only.

(in-package :isa.mips)

;;; ---- helpers ----------------------------------------------------------------------

;; a 32-bit result sign-extended into a 64-bit HI or LO half
(defmacro hilo32 (v) `(wrap 64 (sext 32 ,v)))

(defmacro hi1 () `(reg hi1))
(defmacro lo1 () `(reg lo1))

;; the whole 128-bit GPR n
(defmacro gprq (n) `(logior (ash (reg gprhi ,n) 64) (reg gpr ,n)))

;; write the 128-bit value V to GPR n (r0 stays zero)
(defmacro set-gprq (n v)
  (let ((x (gensym "V")))
    `(let ((,x ,v))
       (unless (= ,n 0)
         (set-reg gpr ,n (wrap 64 ,x))
         (set-reg gprhi ,n (wrap 64 (ash ,x -64)))))))

;; the 128-bit HI and LO
(defmacro hiq () `(logior (ash (reg hi1) 64) (reg hi)))
(defmacro loq () `(logior (ash (reg lo1) 64) (reg lo)))

;; 32-bit division as the R5900 does it: the quotient and the remainder of
;; the low 32 bits of N and D, signed (EE-QUOT, EE-REM) or unsigned
;; (EE-QUOTU, EE-REMU), as integers to be sign-extended from 32 bits.
;; [EECORE] DIV leaves the result of a division by zero undefined; the
;; hardware's, as PCSX2 computes it (DIV(), DIVU()): signed, LO = -1 for a
;; dividend >= 0 and +1 for a negative one, HI = the dividend; unsigned, LO
;; = -1 (all ones), HI = the dividend. -2^31 / -1 gives LO = -2^31, HI = 0:
;; the true quotient 2^31 truncated to 32 bits.
(defmacro ee-quot (n d)
  `(let ((a (sext 32 ,n)) (b (sext 32 ,d)))
     (if (= b 0) (if (< a 0) 1 -1) (truncate a b))))
(defmacro ee-rem (n d)
  `(let ((a (sext 32 ,n)) (b (sext 32 ,d)))
     (if (= b 0) a (rem a b))))
(defmacro ee-quotu (n d)
  `(let ((a (wrap 32 ,n)) (b (wrap 32 ,d)))
     (if (= b 0) #xFFFFFFFF (truncate a b))))
(defmacro ee-remu (n d)
  `(let ((a (wrap 32 ,n)) (b (wrap 32 ,d)))
     (if (= b 0) a (rem a b))))

(defmacro set-lo (v) `(set-reg lo ,v))
(defmacro set-hi (v) `(set-reg hi ,v))
(defmacro set-lo1 (v) `(set-reg lo1 ,v))
(defmacro set-hi1 (v) `(set-reg hi1 ,v))

;;; ---- multiply and divide, pipeline 0 ([EECORE] MULT MULTU DIV DIVU) -----------------

;; MULT: "prod <- GPR[rs]31..0 * GPR[rt]31..0; LO <- sign_extend(prod31..0);
;; HI <- sign_extend(prod63..32); GPR[rd] <- LO". The R5900's encoding has
;; rd (the R3000A's mult has none: its own DEFMIPS).
(defmips mult (:only :r5900) (:asm "mult" rd rs rt) (:doc "Multiply Word")
  (let ((p (* (sext 32 (reg gpr rs)) (sext 32 (reg gpr rt)))))
    (set-lo (hilo32 p))
    (set-hi (hilo32 (ash p -32)))
    (set-reg gpr rd (hilo32 p))))

;; MULTU: unsigned; the halves are still sign-extended ([EECORE] MULTU, PCSX2 MULTU())
(defmips multu (:only :r5900) (:asm "multu" rd rs rt) (:doc "Multiply Unsigned Word")
  (let ((p (* (wrap 32 (reg gpr rs)) (wrap 32 (reg gpr rt)))))
    (set-lo (hilo32 p))
    (set-hi (hilo32 (ash p -32)))
    (set-reg gpr rd (hilo32 p))))

;; DIV, DIVU: "LO <- GPR[rs] div GPR[rt]; HI <- GPR[rs] mod GPR[rt]" on the
;; low 32 bits, results sign-extended; by zero see EE-QUOT
(defmips div (:only :r5900) (:asm "div" rs rt) (:doc "Divide Word")
  (set-lo (hilo32 (ee-quot (reg gpr rs) (reg gpr rt))))
  (set-hi (hilo32 (ee-rem (reg gpr rs) (reg gpr rt)))))

(defmips divu (:only :r5900) (:asm "divu" rs rt) (:doc "Divide Unsigned Word")
  (set-lo (hilo32 (ee-quotu (reg gpr rs) (reg gpr rt))))
  (set-hi (hilo32 (ee-remu (reg gpr rs) (reg gpr rt)))))

;;; ---- multiply-add ([EECORE] MADD MADDU MADD1 MADDU1) ---------------------------------
;;; "temp <- (HI31..0 || LO31..0) + GPR[rs]31..0 * GPR[rt]31..0; LO <-
;;; sign_extend(temp31..0); HI <- sign_extend(temp63..32); GPR[rd] <- LO"

(defmips madd (:asm "madd" rd rs rt) (:doc "Multiply-Add Word")
  (let ((p (wrap 64 (+ (logior (ash (wrap 32 (reg hi)) 32) (wrap 32 (reg lo)))
                       (* (sext 32 (reg gpr rs)) (sext 32 (reg gpr rt)))))))
    (set-lo (hilo32 p))
    (set-hi (hilo32 (ash p -32)))
    (set-reg gpr rd (hilo32 p))))

(defmips maddu (:asm "maddu" rd rs rt) (:doc "Multiply-Add Unsigned Word")
  (let ((p (wrap 64 (+ (logior (ash (wrap 32 (reg hi)) 32) (wrap 32 (reg lo)))
                       (* (wrap 32 (reg gpr rs)) (wrap 32 (reg gpr rt)))))))
    (set-lo (hilo32 p))
    (set-hi (hilo32 (ash p -32)))
    (set-reg gpr rd (hilo32 p))))

;;; ---- pipeline 1 ([EECORE] MULT1 MULTU1 DIV1 DIVU1 MADD1 MADDU1 MFHI1 MFLO1 MTHI1 MTLO1)
;;; the same operations on HI1/LO1, HI and LO's high 64 bits [EEUM] 3.4.3

(defmips mult1 (:asm "mult1" rd rs rt) (:doc "Multiply Word Pipeline 1")
  (let ((p (* (sext 32 (reg gpr rs)) (sext 32 (reg gpr rt)))))
    (set-lo1 (hilo32 p))
    (set-hi1 (hilo32 (ash p -32)))
    (set-reg gpr rd (hilo32 p))))

(defmips multu1 (:asm "multu1" rd rs rt) (:doc "Multiply Unsigned Word Pipeline 1")
  (let ((p (* (wrap 32 (reg gpr rs)) (wrap 32 (reg gpr rt)))))
    (set-lo1 (hilo32 p))
    (set-hi1 (hilo32 (ash p -32)))
    (set-reg gpr rd (hilo32 p))))

(defmips div1 (:asm "div1" rs rt) (:doc "Divide Word Pipeline 1")
  (set-lo1 (hilo32 (ee-quot (reg gpr rs) (reg gpr rt))))
  (set-hi1 (hilo32 (ee-rem (reg gpr rs) (reg gpr rt)))))

(defmips divu1 (:asm "divu1" rs rt) (:doc "Divide Unsigned Word Pipeline 1")
  (set-lo1 (hilo32 (ee-quotu (reg gpr rs) (reg gpr rt))))
  (set-hi1 (hilo32 (ee-remu (reg gpr rs) (reg gpr rt)))))

(defmips madd1 (:asm "madd1" rd rs rt) (:doc "Multiply-Add Word Pipeline 1")
  (let ((p (wrap 64 (+ (logior (ash (wrap 32 (reg hi1)) 32) (wrap 32 (reg lo1)))
                       (* (sext 32 (reg gpr rs)) (sext 32 (reg gpr rt)))))))
    (set-lo1 (hilo32 p))
    (set-hi1 (hilo32 (ash p -32)))
    (set-reg gpr rd (hilo32 p))))

(defmips maddu1 (:asm "maddu1" rd rs rt) (:doc "Multiply-Add Unsigned Word Pipeline 1")
  (let ((p (wrap 64 (+ (logior (ash (wrap 32 (reg hi1)) 32) (wrap 32 (reg lo1)))
                       (* (wrap 32 (reg gpr rs)) (wrap 32 (reg gpr rt)))))))
    (set-lo1 (hilo32 p))
    (set-hi1 (hilo32 (ash p -32)))
    (set-reg gpr rd (hilo32 p))))

(defmips mfhi1 (:asm "mfhi1" rd) (:doc "Move from HI1 Register")
  (set-reg gpr rd (reg hi1)))
(defmips mflo1 (:asm "mflo1" rd) (:doc "Move from LO1 Register")
  (set-reg gpr rd (reg lo1)))
(defmips mthi1 (:asm "mthi1" rs) (:doc "Move to HI1 Register")
  (set-hi1 (reg gpr rs)))
(defmips mtlo1 (:asm "mtlo1" rs) (:doc "Move to LO1 Register")
  (set-lo1 (reg gpr rs)))

;;; ---- the shift amount register ([EECORE] MFSA MTSA MTSAB MTSAH) ---------------------
;;; SA holds QFSRV's shift (mmi.lisp). Its contents are "meaningful only to
;;; MTSA" ([EECORE] MFSA); kept here as a byte count, as PCSX2 keeps it
;;; (MTSAB(): sa = (rs & 15) ^ (imm & 15); QFSRV shifts by sa * 8 bits).
;;; It holds 4 bits: a console reads back from MFSA only the low 4 bits of
;;; what MTSA wrote (16 gives 0, #xFFFF gives #xF; [PS2AUTOTESTS]
;;; cpu/ee_simd/funnel.expected).

(defmips mfsa (:asm "mfsa" rd) (:doc "Move from Shift Amount Register")
  (set-reg gpr rd (reg sa)))

(defmips mtsa (:asm "mtsa" rs) (:doc "Move to Shift Amount Register")
  (set-reg sa (wrap 4 (reg gpr rs))))

;; MTSAB: "SA <- (GPR[rs]3..0 xor immediate3..0)" bytes
(defmips mtsab (:asm "mtsab" rs imm) (:doc "Move Byte Count to Shift Amount Register")
  (set-reg sa (logxor (wrap 4 (reg gpr rs)) (wrap 4 imm))))

;; MTSAH: "SA <- (GPR[rs]2..0 xor immediate2..0) * 2" (halfwords, in bytes)
(defmips mtsah (:asm "mtsah" rs imm) (:doc "Move Halfword Count to Shift Amount Register")
  (set-reg sa (ash (logxor (wrap 3 (reg gpr rs)) (wrap 3 imm)) 1)))

;;; ---- 128-bit loads and stores ([EECORE] LQ SQ) -------------------------------------
;;; "vAddr <- (sign_extend(offset) + GPR[base]) and not 15": the low four
;;; address bits are ignored, never an address error. Little-endian: the
;;; byte at the lowest address is bits 7..0 of the GPR.

(defmips lq (:asm "lq" rt (simm imm) rs) (:doc "Load Quadword")
  (set-gprq rt (mem 128 (logand (vaddr rs imm) #xFFFFFFF0))))

(defmips sq (:asm "sq" rt (simm imm) rs) (:doc "Store Quadword")
  (set-mem 128 (logand (vaddr rs imm) #xFFFFFFF0) (gprq rt)))
