;;;; ps.lisp - the Gekko's paired singles: two singles in each FPR, the quantized loads and stores, its estimates.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Loaded for a model with the feature :paired-singles (gekko;
;;;; files.cmake), after fpu.lisp, whose operations it uses on each half.
;;;; The encodings come from binutils' opcode table (gen/ps.lisp, written by
;;;; tools/isagen/ppc.lisp from opcodes/ppc-opc.c [BINUTILS]); the semantics are
;;;; [DOLPHIN]'s (Interpreter_Paired.cpp, Interpreter_LoadStorePaired.cpp),
;;;; written again here.
;;;;
;;;; Each FPR has two halves: ps0, the FPR itself, and ps1 (the state's ps1
;;;; slot, state.lisp), both double bits. A paired-single operation computes
;;;; each half as its single-precision instruction would (fpu.lisp's
;;;; operations with sgl 1: one rounding to single), records the
;;;; exceptions of both halves, and FR, FI and FPRF of ps0's ([DOLPHIN]
;;;; UpdateFPRFSingle(ps0); that FR and FI come from ps0 alone is
;;;; *(unverified)*). A multiply takes its C operand with its mantissa
;;;; rounded to 25 bits (MUL-C25, [DOLPHIN] Force25Bit), as the Gekko's
;;;; single-precision fmuls and fmadds do (fpu.lisp's MUL-C); moves (ps_mr,
;;;; the merges, ps_neg, ps_abs, ps_nabs, ps_sel) copy bits and leave the
;;;; FPSCR alone. Every instruction here but dcbz_l is an FP instruction
;;;; (DEFFP's guard: FP unavailable while MSR[FP] is clear), and every one
;;;; but dcbz_l is no instruction (:illegal) while HID2[PSE] (bit 2, MSB-0)
;;;; is clear, before that guard ([750CL] table 2-7 and each instruction's
;;;; pseudocode: "if HID2[PSE] = 0 then invoke the illegal instruction error
;;;; handler").
;;;;
;;;; Quantized loads and stores (psq_l, psq_lu, psq_lx, psq_lux and the
;;;; stores): GQR i gives the type and scale, the load's in bits 16-18 and
;;;; 24-29, the store's in bits 0-2 and 8-13 ([DOLPHIN] Gekko.h UGQR). Type
;;;; 0 is a single, 4 u8, 5 u16, 6 s8, 7 s16; 1 to 3 are reserved, a stop of
;;;; the instruction (:illegal) here where [DOLPHIN] asserts. W = 1 moves
;;;; ps0 alone, a load setting ps1 to 1.0. A load gives the integer times
;;;; 2^-scale (the scale a signed 6-bit number); a store the value times
;;;; 2^scale in single precision, clamped to the type's range and truncated
;;;; toward zero, a NaN giving 0 *(unverified)*; a single is stored with
;;;; denormals flushed to zero of the sign ([DOLPHIN] ConvertToSingleFTZ).
;;;; The D forms raise :illegal while HID2[LSQE] is clear ([DOLPHIN]
;;;; psq_l, psq_lu, psq_st, psq_stu); the indexed forms do not check it.
;;;;
;;;; The Gekko's estimates (fres, frsqrte, ps_res, ps_rsqrte; fpu.lisp
;;;; calls G750-FRES and G750-FRSQRTE): the tables of [DOLPHIN]
;;;; Common/FloatUtils.cpp (fres_expected, frsqrte_expected), measured on
;;;; the console, and its interpolation between their entries.

(in-package :isa.ppc)

;; (defps name options-and-body...): the paired-single instruction NAME with
;; its generated encoding and assembler operands, an FP instruction, no
;; instruction while HID2[PSE] is clear
(defmacro defps (name &rest options-and-body)
  (let* ((e (ppc-encoding name))
         (guarded (fp-guarded options-and-body))
         (options (loop while (and (consp (car guarded)) (keywordp (caar guarded))) collect (pop guarded))))
    (unless e (error "DEFPS ~S: no such encoding in gen/ps.lisp" name))
    `(definsn ppu ,name ,(second e) (:asm ,(string-downcase (symbol-name name)) ,@(third e))
       (:feature :paired-singles)
       ,@options
       (if (= (reg-field hid2 pse) 0) (raise :illegal) (progn ,@guarded)))))

;;; the halves

(defmacro ps1 (n) `(reg ps1 ,n))
(defmacro set-ps (n v0 v1)
  (let ((a (gensym "PS0")) (b (gensym "PS1")))
    `(let ((,a ,v0) (,b ,v1)) (set-reg fpr ,n ,a) (set-reg ps1 ,n ,b))))

;; the C operand of a single-precision multiply: its mantissa rounded at
;; bit 27, half up, a denormal's at the bit that place has once it is
;; normalized ([DOLPHIN] Interpreter_FPUtils.h Force25Bit)
(defun mul-c25 (d)
  (declare (type (unsigned-byte 64) d))
  (let ((e (bit-field d 52 11)) (f (bit-field d 0 52)))
    (if (and (= e 0) (/= f 0))
        (let ((shift (- (clz 64 f) 11)))
          (wrap 64 (+ (logand d (wrap 64 (ash (sext 64 #xFFFFFFFFF8000000) (- shift))))
                      (logand d (ash #x8000000 (- shift))))))
        (wrap 64 (+ (logand d #xFFFFFFFFF8000000) (logand d #x8000000))))))

;; d rounded to single per FPSCR[RN] with no flags, a NaN cut to single
;; ([DOLPHIN] ForceSingle, ps_sum0's and ps_sum1's copied half)
(defmacro ps-single (d)
  (let ((v (gensym "D")))
    `(let ((,v ,d))
       (if (fnan-p :f64 ,v)
           (logand ,v #xFFFFFFFFE0000000)
           (fcvt :f64 :f32 :rne (fcvt :f32 :f64 (fpscr-rm) ,v))))))

;; a paired-single arithmetic instruction: ps0 <- E0, ps1 <- E1 (fpu.lisp's
;; operations with sgl 1, each reporting in fpx); the FPSCR from ps0's
;; operation and the sticky exceptions of ps1's; CR1
(defmacro ps-arith (e0 e1)
  `(let ((fpx 0))
     (declare (ignorable fpx))
     (let* ((r0 ,e0) (f0 fpx))
       (declare (ignorable f0))
       (setq fpx 0)
       (let* ((r1 ,e1) (f1 fpx))
         (declare (ignorable f1))
         (setq fpx (logior f0 (logand f1 (logior +fflag-overflow+ +fflag-underflow+ +fflag-divzero+))))
         (fp-commit 1 r0)
         (fp-flags (when (/= (logand f1 +fflag-inexact+) 0) (fp-raise +xx+) (fpscr-summary)))
         (set-ps frt r0 r1)
         (rc-cr1)))))

;; a move: ps0 <- V0, ps1 <- V1 as bits, CR1
(defmacro ps-move (v0 v1) `(progn (set-ps frt ,v0 ,v1) (rc-cr1)))

;;; arithmetic

(defps ps_add (:doc "Paired Single Add")
  (ps-arith (fp-add-op 1 (reg fpr fra) (reg fpr frb) 0) (fp-add-op 1 (ps1 fra) (ps1 frb) 0)))
(defps ps_sub (:doc "Paired Single Subtract")
  (ps-arith (fp-add-op 1 (reg fpr fra) (reg fpr frb) 1) (fp-add-op 1 (ps1 fra) (ps1 frb) 1)))
(defps ps_mul (:doc "Paired Single Multiply")
  (ps-arith (fp-mul-op 1 (reg fpr fra) (mul-c25 (reg fpr frc))) (fp-mul-op 1 (ps1 fra) (mul-c25 (ps1 frc)))))
(defps ps_div (:doc "Paired Single Divide")
  (ps-arith (fp-div-op 1 (reg fpr fra) (reg fpr frb)) (fp-div-op 1 (ps1 fra) (ps1 frb))))
(defps ps_muls0 (:doc "Paired Single Multiply Scalar high")
  (ps-arith (fp-mul-op 1 (reg fpr fra) (mul-c25 (reg fpr frc))) (fp-mul-op 1 (ps1 fra) (mul-c25 (reg fpr frc)))))
(defps ps_muls1 (:doc "Paired Single Multiply Scalar low")
  (ps-arith (fp-mul-op 1 (reg fpr fra) (mul-c25 (ps1 frc))) (fp-mul-op 1 (ps1 fra) (mul-c25 (ps1 frc)))))

;; a * c + b and its negated and subtracting forms, c rounded to 25 bits
(defmacro ps-fma (a c b sub neg)
  (let ((form `(fp-fma-op 1 ,a (mul-c25 ,c) ,(if sub `(fneg :f64 ,b) b) ,b)))
    (if neg `(neg-result ,form) form)))

(defps ps_madd (:doc "Paired Single Multiply-Add")
  (ps-arith (ps-fma (reg fpr fra) (reg fpr frc) (reg fpr frb) nil nil) (ps-fma (ps1 fra) (ps1 frc) (ps1 frb) nil nil)))
(defps ps_msub (:doc "Paired Single Multiply-Subtract")
  (ps-arith (ps-fma (reg fpr fra) (reg fpr frc) (reg fpr frb) t nil) (ps-fma (ps1 fra) (ps1 frc) (ps1 frb) t nil)))
(defps ps_nmadd (:doc "Paired Single Negative Multiply-Add")
  (ps-arith (ps-fma (reg fpr fra) (reg fpr frc) (reg fpr frb) nil t) (ps-fma (ps1 fra) (ps1 frc) (ps1 frb) nil t)))
(defps ps_nmsub (:doc "Paired Single Negative Multiply-Subtract")
  (ps-arith (ps-fma (reg fpr fra) (reg fpr frc) (reg fpr frb) t t) (ps-fma (ps1 fra) (ps1 frc) (ps1 frb) t t)))
(defps ps_madds0 (:doc "Paired Single Multiply-Add Scalar high")
  (ps-arith (ps-fma (reg fpr fra) (reg fpr frc) (reg fpr frb) nil nil)
            (ps-fma (ps1 fra) (reg fpr frc) (ps1 frb) nil nil)))
(defps ps_madds1 (:doc "Paired Single Multiply-Add Scalar low")
  (ps-arith (ps-fma (reg fpr fra) (ps1 frc) (reg fpr frb) nil nil)
            (ps-fma (ps1 fra) (ps1 frc) (ps1 frb) nil nil)))

;; ps_sum0: ps0 <- a0 + b1, ps1 <- c1; ps_sum1: ps0 <- c0, ps1 <- a0 + b1, its
;; FPRF of the sum ([DOLPHIN] ps_sum1: UpdateFPRFSingle(ps1))
(defps ps_sum0 (:doc "Paired Single vector SUM high")
  (ps-arith (fp-add-op 1 (reg fpr fra) (ps1 frb) 0) (ps-single (ps1 frc))))
(defps ps_sum1 (:doc "Paired Single vector SUM low")
  (let ((fpx 0))
    (declare (ignorable fpx))
    (let ((r1 (fp-add-op 1 (reg fpr fra) (ps1 frb) 0)) (r0 (ps-single (reg fpr frc))))
      (fp-commit 1 r1)
      (set-ps frt r0 r1)
      (rc-cr1))))

;;; moves and select

(defps ps_mr (:doc "Paired Single Move Register") (ps-move (reg fpr frb) (ps1 frb)))
(defps ps_neg (:doc "Paired Single Negate")
  (ps-move (logxor (reg fpr frb) (ash 1 63)) (logxor (ps1 frb) (ash 1 63))))
(defps ps_abs (:doc "Paired Single Absolute Value")
  (ps-move (logandc2 (reg fpr frb) (ash 1 63)) (logandc2 (ps1 frb) (ash 1 63))))
(defps ps_nabs (:doc "Paired Single Negative Absolute Value")
  (ps-move (logior (reg fpr frb) (ash 1 63)) (logior (ps1 frb) (ash 1 63))))
(defps ps_merge00 (:doc "Paired Single MERGE high") (ps-move (reg fpr fra) (reg fpr frb)))
(defps ps_merge01 (:doc "Paired Single MERGE direct") (ps-move (reg fpr fra) (ps1 frb)))
(defps ps_merge10 (:doc "Paired Single MERGE swapped") (ps-move (ps1 fra) (reg fpr frb)))
(defps ps_merge11 (:doc "Paired Single MERGE low") (ps-move (ps1 fra) (ps1 frb)))
;; each half: c if a >= -0, else b; a NaN a selects b ([DOLPHIN] ps_sel)
(defps ps_sel (:doc "Paired Single Select")
  (ps-move (if (= (fle :f64 0 (reg fpr fra)) 1) (reg fpr frc) (reg fpr frb))
           (if (= (fle :f64 0 (ps1 fra)) 1) (ps1 frc) (ps1 frb))))

;;; compares: fcmpu's and fcmpo's on one half (fpu.lisp's fp-compare)

(defmacro ps-cmpu (a b)
  `(let ((a ,a) (b ,b))
     (fp-compare a b)
     (fp-flags (when (or (fsnan-p :f64 a) (fsnan-p :f64 b)) (fp-raise +vxsnan+)) (fpscr-summary))))
(defmacro ps-cmpo (a b)
  `(let ((a ,a) (b ,b))
     (fp-compare a b)
     (fp-flags
       (cond ((or (fsnan-p :f64 a) (fsnan-p :f64 b))
              (fp-raise +vxsnan+)
              (when (= (fpscr-bit +ve+) 0) (fp-raise +vxvc+)))
             ((any-nan a b) (fp-raise +vxvc+)))
       (fpscr-summary))))

(defps ps_cmpu0 (:doc "Paired Singles Compare Unordered High") (ps-cmpu (reg fpr fra) (reg fpr frb)))
(defps ps_cmpo0 (:doc "Paired Singles Compare Ordered High") (ps-cmpo (reg fpr fra) (reg fpr frb)))
(defps ps_cmpu1 (:doc "Paired Singles Compare Unordered Low") (ps-cmpu (ps1 fra) (ps1 frb)))
(defps ps_cmpo1 (:doc "Paired Singles Compare Ordered Low") (ps-cmpo (ps1 fra) (ps1 frb)))

;;; the estimates

;; fres_expected and frsqrte_expected of [DOLPHIN] Common/FloatUtils.cpp:
;; each entry's base and its step over the 1024 (2048) mantissas below it
(declaim (type (simple-array (signed-byte 32) (64)) *g750-fres* *g750-frsqrte*))
(defparameter *g750-fres*
  (make-array 64 :element-type '(signed-byte 32) :initial-contents
    '(#x7ff800 #x3e1 #x783800 #x3a7 #x70ea00 #x371 #x6a0800 #x340 #x638800 #x313
      #x5d6200 #x2ea #x579000 #x2c4 #x520800 #x2a0 #x4cc800 #x27f #x47ca00 #x261
      #x430800 #x245 #x3e8000 #x22a #x3a2c00 #x212 #x360800 #x1fb #x321400 #x1e5
      #x2e4a00 #x1d1 #x2aa800 #x1be #x272c00 #x1ac #x23d600 #x19b #x209e00 #x18b
      #x1d8800 #x17c #x1a9000 #x16e #x17ae00 #x15b #x14f800 #x15b #x124400 #x143
      #x0fbe00 #x143 #x0d3800 #x12d #x0ade00 #x12d #x088400 #x11a #x065000 #x11a
      #x041c00 #x108 #x020c00 #x106)))
(defparameter *g750-frsqrte*
  (make-array 64 :element-type '(signed-byte 32) :initial-contents
    '(#x1a7e800 #x-568 #x17cb800 #x-4f3 #x1552800 #x-48d #x130c000 #x-435
      #x10f2000 #x-3e7 #x0eff000 #x-3a2 #x0d2e000 #x-365 #x0b7c000 #x-32e
      #x09e5000 #x-2fc #x0867000 #x-2d0 #x06ff000 #x-2a8 #x05ab800 #x-283
      #x046a000 #x-261 #x0339800 #x-243 #x0218800 #x-226 #x0105800 #x-20b
      #x3ffa000 #x-7a4 #x3c29000 #x-700 #x38aa000 #x-670 #x3572000 #x-5f2
      #x3279000 #x-584 #x2fb7000 #x-524 #x2d26000 #x-4cc #x2ac0000 #x-47e
      #x2881000 #x-43a #x2665000 #x-3fa #x2468000 #x-3c2 #x2287000 #x-38e
      #x20c1000 #x-35e #x1f12000 #x-332 #x1d79000 #x-30a #x1bf4000 #x-2e6)))

;; the Gekko's 1/b for a finite nonzero b (fres; [DOLPHIN] ApproximateReciprocal):
;; the largest single for an exponent field under 895, 0 from 1149 on
(defun g750-fres (b)
  (declare (type (unsigned-byte 64) b))
  (let ((sign (logand b #x8000000000000000)) (e (bit-field b 52 11)))
    (cond ((< e 895) (logior sign #x47EFFFFFE0000000))
          ((>= e 1149) sign)
          (t (let* ((i (bit-field b 37 15)) (k (* 2 (ash i -10))))
               (logior sign (ash (- #x7FD e) 52)
                       (ash (- (aref *g750-fres* k) (floor (+ (* (aref *g750-fres* (+ k 1)) (logand i 1023)) 1) 2))
                            29)))))))

;; the Gekko's 1/sqrt(b) for a finite b > 0 (frsqrte; [DOLPHIN]
;; ApproximateReciprocalSquareRoot): a denormal normalized first
(defun g750-frsqrte (b)
  (declare (type (unsigned-byte 64) b))
  (let ((e (bit-field b 52 11)) (m (bit-field b 0 52)))
    (when (= e 0)
      (let ((z (- (clz 64 m) 11)))       ; the shift that makes bit 52 the leading one
        (setq m (logand (ash m z) (1- (ash 1 52))) e (- 1 z))))
    ;; e may be 0 or below once normalized: signed integers. The exponent is
    ;; [DOLPHIN]'s ((3FFh << 52) - ((e - 3FEh) << 52) / 2) of the field: floor((3068 - e) / 2)
    (let* ((lsb (logand e 1))
           (ex (logand (floor (- 3068 e) 2) #x7FF))
           (i (logior (ash lsb 15) (ash m -37)))
           (k (* 2 (ash i -11))))
      (logior (ash ex 52)
              (ash (+ (aref *g750-frsqrte* k) (* (aref *g750-frsqrte* (+ k 1)) (logand i 2047))) 26)))))

;; ps_res: each half's fres estimate; ZX for a zero, VXSNAN for a
;; signalling NaN, FR FI cleared for a special operand; FPRF of ps0
;; ([DOLPHIN] ps_res)
(defmacro ps-estimate-half (b fn)
  `(let ((b ,b))
     (cond ((fnan-p :f64 b) (fp-nan 1 b b b))
           ((fzero-p :f64 b) (fp-raise +zx+) (set-fpx 0 0) (logior +f64-inf+ (logand b #x8000000000000000)))
           ((finf-p :f64 b) (set-fpx 0 0) (logand b #x8000000000000000))
           (t (set-fpx 0 0) (,fn b)))))

(defps ps_res (:doc "Paired Single Reciprocal Estimate")
  (ps-arith (ps-estimate-half (reg fpr frb) g750-fres) (ps-estimate-half (ps1 frb) g750-fres)))

;; ps_rsqrte: each half's frsqrte estimate rounded to single; ZX for a
;; zero, VXSQRT for a negative operand, VXSNAN ([DOLPHIN] ps_rsqrte)
(defmacro ps-rsqrte-half (b)
  `(let ((b ,b))
     (cond ((fnan-p :f64 b) (fp-nan 1 b b b))
           ((fzero-p :f64 b) (fp-raise +zx+) (set-fpx 0 0) (logior +f64-inf+ (logand b #x8000000000000000)))
           ((= (fsign :f64 b) 1) (fp-invalid +vxsqrt+))
           ((finf-p :f64 b) (set-fpx 0 0) 0)
           (t (set-fpx 0 0) (ps-single (g750-frsqrte b))))))

(defps ps_rsqrte (:doc "Paired Single Reciprocal Square Root Estimate")
  (ps-arith (ps-rsqrte-half (reg fpr frb)) (ps-rsqrte-half (ps1 frb))))

;;; quantized loads and stores

;; +SPR-GQR0+ (912) is oea.lisp's: the 750 family loads it before this file
(defmacro gqr (i) `(aref (ppu-spr cpu) (+ +spr-gqr0+ ,i)))

;; 2^n for an integer n of -63 to 63, as a double (exact)
(defmacro pow2-double (n) `(ash (+ 1023 ,n) 52))

;; the TYPE (4 u8, 5 u16, 6 s8, 7 s16) integer x times 2^-scale (the signed
;; 6-bit scale), a double: exact
(defmacro dequantize (type x scale)
  `(let ((v (cond ((= ,type 4) (wrap 8 ,x)) ((= ,type 5) (wrap 16 ,x)) ((= ,type 6) (sext 8 ,x)) (t (sext 16 ,x)))))
     (declare (type (signed-byte 32) v))
     (fmul :f64 :rne (int-to-f :f64 :rne v) (pow2-double (- (sext 6 ,scale))))))

;; the double d times 2^scale in single precision, clamped to TYPE's range
;; and truncated toward zero (fcvt-to-int's saturation), as the bits of the
;; type; a NaN as the infinity of its sign, so it stores the end of the range
;; its sign gives ([750CL] 2.3.4.3: a NaN with a 0 in its high-order bit as
;; +Inf, with a 1 as -Inf)
(defmacro quantize (type d scale)
  `(let* ((p (fmul :f32 :rne (fcvt :f32 :f64 :rne ,d) (fcvt :f32 :f64 :rne (pow2-double (sext 6 ,scale)))))
          (s (if (fnan-p :f32 p) (if (logbitp 63 ,d) #xFF800000 #x7F800000) p)))
     (cond ((= ,type 4) (fcvt-to-int :f32 :rtz s 0 255))
           ((= ,type 5) (fcvt-to-int :f32 :rtz s 0 65535))
           ((= ,type 6) (wrap 8 (fcvt-to-int :f32 :rtz s -128 127)))
           (t (wrap 16 (fcvt-to-int :f32 :rtz s -32768 32767))))))

;; a single stored with its denormals flushed to zero of the sign ([DOLPHIN] ConvertToSingleFTZ)
(defmacro single-ftz (d)
  (let ((v (gensym "D")))
    `(let ((,v ,d))
       (if (or (> (bit-field ,v 52 11) 896) (= (logand ,v #x7FFFFFFFFFFFFFFF) 0))
           (logior (ash (bit-field ,v 62 2) 30) (bit-field ,v 29 30))
           (ash (bit-field ,v 63 1) 31)))))

;; the quantized load of GQR i at ea into frt: ps0 and ps1, or ps0 and 1.0
;; when w is 1; a reserved type is no instruction
(defmacro psq-load (ea w i)
  `(let* ((q (gqr ,i)) (type (bit-field q 16 3)) (scale (bit-field q 24 6)) (a ,ea))
     (cond ((and (/= type 0) (< type 4)) (raise :illegal))
           ((= type 0)
            (if (= ,w 1)
                (set-ps frt (single->double (mem 32 a)) #x3FF0000000000000)
                (set-ps frt (single->double (mem 32 a)) (single->double (mem 32 (+ a 4))))))
           (t (let ((n (if (or (= type 4) (= type 6)) 1 2)))
                (if (= ,w 1)
                    (set-ps frt (dequantize type (if (= n 1) (mem 8 a) (mem 16 a)) scale) #x3FF0000000000000)
                    (set-ps frt (dequantize type (if (= n 1) (mem 8 a) (mem 16 a)) scale)
                            (dequantize type (if (= n 1) (mem 8 (+ a 1)) (mem 16 (+ a 2))) scale))))))))

;; the quantized store of frt's ps0 (and ps1 unless w is 1) at ea by GQR i
(defmacro psq-store (ea w i)
  `(let* ((q (gqr ,i)) (type (bit-field q 0 3)) (scale (bit-field q 8 6)) (a ,ea))
     (cond ((and (/= type 0) (< type 4)) (raise :illegal))
           ((= type 0)
            (set-mem 32 a (single-ftz (reg fpr frt)))
            (when (= ,w 0) (set-mem 32 (+ a 4) (single-ftz (ps1 frt)))))
           ((or (= type 4) (= type 6))
            (set-mem 8 a (quantize type (reg fpr frt) scale))
            (when (= ,w 0) (set-mem 8 (+ a 1) (quantize type (ps1 frt) scale))))
           (t
            (set-mem 16 a (quantize type (reg fpr frt) scale))
            (when (= ,w 0) (set-mem 16 (+ a 2) (quantize type (ps1 frt) scale)))))))

;; HID2[LSQE] (bit 0, MSB-0) clear: the D forms are no instruction ([DOLPHIN] psq_l)
(defmacro lsqe-only (&body body)
  `(if (= (reg-field hid2 lsqe) 0) (raise :illegal) (progn ,@body)))

(defps psq_l (:doc "Paired Single Quantized Load")
  (lsqe-only (psq-load (ea (+ (reg0 gpr ra) (sext 12 d))) w i)))
(defps psq_lu (:doc "Paired Single Quantized Load with Update")
  (lsqe-only (let ((ea (ea (+ (reg gpr ra) (sext 12 d))))) (psq-load ea w i) (set-reg gpr ra ea))))
(defps psq_lx (:doc "Paired Single Quantized Load Indexed")
  (psq-load (ea (+ (reg0 gpr ra) (reg gpr rb))) w i))
(defps psq_lux (:doc "Paired Single Quantized Load with Update Indexed")
  (let ((ea (ea (+ (reg gpr ra) (reg gpr rb))))) (psq-load ea w i) (set-reg gpr ra ea)))
(defps psq_st (:doc "Paired Single Quantized Store")
  (lsqe-only (psq-store (ea (+ (reg0 gpr ra) (sext 12 d))) w i)))
(defps psq_stu (:doc "Paired Single Quantized Store with Update")
  (lsqe-only (let ((ea (ea (+ (reg gpr ra) (sext 12 d))))) (psq-store ea w i) (set-reg gpr ra ea))))
(defps psq_stx (:doc "Paired Single Quantized Store Indexed")
  (psq-store (ea (+ (reg0 gpr ra) (reg gpr rb))) w i))
(defps psq_stux (:doc "Paired Single Quantized Store with Update Indexed")
  (let ((ea (ea (+ (reg gpr ra) (reg gpr rb))))) (psq-store ea w i) (set-reg gpr ra ea)))

;;; the locked cache's line zeroed: no instruction while HID2[LCE] (bit 3,
;;; MSB-0) is clear, an alignment exception while HID0[DCE] (bit 17) is clear
;;; ([DOLPHIN] dcbz_l); the 32-byte line of ea zeroed (the locked cache is
;;; the machine's memory at its address)
(defmacro def-dcbz-l ()
  (let ((e (ppc-encoding 'dcbz_l)))
    `(definsn ppu dcbz_l ,(second e) (:asm "dcbz_l" ,@(third e)) (:feature :paired-singles)
       (:doc "Data Cache Block set to Zero Locked")
       (cond ((= (reg-field hid2 lce) 0) (raise :illegal))
             ((= (ldb (byte 1 14) (aref (ppu-spr cpu) 1008)) 0) (raise :alignment))
             (t (let ((base (logand (ea-x ra rb) #xFFFFFFE0)))
                  (dotimes (k 4) (set-mem 64 (+ base (* 8 k)) 0))))))))
(def-dcbz-l)
