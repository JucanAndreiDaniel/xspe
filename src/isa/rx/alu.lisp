;;;; alu.lisp - Renesas RX integer arithmetic, logical, shift/rotate, compare, and DSP instructions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.rx)

(defun rx-do-add (cpu a b cin)
  "compute (a + b + cin) mod 2^32, updating C, Z, S, O -> u32 result"
  (declare (type rx cpu) (type u32 a b) (type u8 cin))
  (let* ((sum (+ (the u64 a) (the u64 b) (the u64 cin)))
         (res (logand sum #xFFFFFFFF))
         (c (if (> sum #xFFFFFFFF) 1 0))
         (o (if (logbitp 31 (logand (logxor res a) (logxor res b))) 1 0)))
    (declare (type u64 sum) (type u32 res) (type u8 c o))
    (rx-set-czso cpu res c o)
    res))

(defun rx-do-sub (cpu a b cin)
  "compute (a + ~b + cin) mod 2^32 (cin=1 for SUB/CMP, cin=C for SBB), updating C, Z, S, O -> u32 result"
  (declare (type rx cpu) (type u32 a b) (type u8 cin))
  (let* ((nb (logand (lognot b) #xFFFFFFFF))
         (sum (+ (the u64 a) (the u64 nb) (the u64 cin)))
         (res (logand sum #xFFFFFFFF))
         (c (if (> sum #xFFFFFFFF) 1 0))
         (o (if (logbitp 31 (logand (logxor a b) (logxor a res))) 1 0)))
    (declare (type u32 nb res) (type u64 sum) (type u8 c o))
    (rx-set-czso cpu res c o)
    res))

;;; ---- ADD / ADC / SUB / SBB / CMP ----

(defrx add_irr (:doc "Add Immediate to Register")
  (let ((a (aref (rx-r cpu) rs2))
        (b (wrap 32 imm)))
    (declare (type u32 a b))
    (setf (aref (rx-r cpu) rd) (rx-do-add cpu a b 0))))

(defrx add_mr (:doc "Add Memory/Register to Register")
  (let ((src (rx-load-source cpu ld mi rs))
        (dst (aref (rx-r cpu) rd)))
    (declare (type u32 src dst))
    (setf (aref (rx-r cpu) rd) (rx-do-add cpu dst src 0))))

(defrx add_rrr (:doc "Add Three-Operand Registers")
  (let ((a (aref (rx-r cpu) rs))
        (b (aref (rx-r cpu) rs2)))
    (declare (type u32 a b))
    (setf (aref (rx-r cpu) rd) (rx-do-add cpu a b 0))))

(defrx adc_ir (:doc "Add Immediate with Carry")
  (let ((a (aref (rx-r cpu) rd))
        (b (wrap 32 imm))
        (cin (if (not (zerop (logand (rx-psw cpu) +psw-c+))) 1 0)))
    (declare (type u32 a b) (type u8 cin))
    (setf (aref (rx-r cpu) rd) (rx-do-add cpu a b cin))))

(defrx adc_rr (:doc "Add Register with Carry")
  (let ((a (aref (rx-r cpu) rd))
        (b (aref (rx-r cpu) rs))
        (cin (if (not (zerop (logand (rx-psw cpu) +psw-c+))) 1 0)))
    (declare (type u32 a b) (type u8 cin))
    (setf (aref (rx-r cpu) rd) (rx-do-add cpu a b cin))))

(defrx adc_mr (:doc "Add Memory with Carry")
  (let ((b (rx-load-source cpu ld mi rs))
        (a (aref (rx-r cpu) rd))
        (cin (if (not (zerop (logand (rx-psw cpu) +psw-c+))) 1 0)))
    (declare (type u32 a b) (type u8 cin))
    (setf (aref (rx-r cpu) rd) (rx-do-add cpu a b cin))))

(defrx sub_ir (:doc "Subtract Immediate from Register")
  (let ((a (aref (rx-r cpu) rd))
        (b (wrap 32 imm)))
    (declare (type u32 a b))
    (setf (aref (rx-r cpu) rd) (rx-do-sub cpu a b 1))))

(defrx sub_mr (:doc "Subtract Memory/Register from Register")
  (let ((b (rx-load-source cpu ld mi rs))
        (a (aref (rx-r cpu) rd)))
    (declare (type u32 a b))
    (setf (aref (rx-r cpu) rd) (rx-do-sub cpu a b 1))))

(defrx sub_rrr (:doc "Subtract Three-Operand Registers (rs2 - rs -> rd)")
  (let ((a (aref (rx-r cpu) rs2))
        (b (aref (rx-r cpu) rs)))
    (declare (type u32 a b))
    (setf (aref (rx-r cpu) rd) (rx-do-sub cpu a b 1))))

(defrx sbb_rr (:doc "Subtract Register with Borrow")
  (let ((a (aref (rx-r cpu) rd))
        (b (aref (rx-r cpu) rs))
        (cin (if (not (zerop (logand (rx-psw cpu) +psw-c+))) 1 0)))
    (declare (type u32 a b) (type u8 cin))
    (setf (aref (rx-r cpu) rd) (rx-do-sub cpu a b cin))))

(defrx sbb_mr (:doc "Subtract Memory with Borrow")
  (let ((b (rx-load-source cpu ld mi rs))
        (a (aref (rx-r cpu) rd))
        (cin (if (not (zerop (logand (rx-psw cpu) +psw-c+))) 1 0)))
    (declare (type u32 a b) (type u8 cin))
    (setf (aref (rx-r cpu) rd) (rx-do-sub cpu a b cin))))

(defrx cmp_ir (:doc "Compare Immediate with Register (rs2 - imm)")
  (rx-do-sub cpu (aref (rx-r cpu) rs2) (wrap 32 imm) 1))

(defrx cmp_mr (:doc "Compare Memory/Register with Register (rd - src)")
  (let ((b (rx-load-source cpu ld mi rs)))
    (declare (type u32 b))
    (rx-do-sub cpu (aref (rx-r cpu) rd) b 1)))

;;; ---- Logical (AND, OR, XOR, TST, NOT) ----

(defrx and_ir (:doc "And Immediate")
  (let ((res (logand (aref (rx-r cpu) rd) (wrap 32 imm))))
    (declare (type u32 res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

(defrx and_mr (:doc "And Memory/Register")
  (let* ((src (rx-load-source cpu ld mi rs))
         (res (logand (aref (rx-r cpu) rd) src)))
    (declare (type u32 src res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

(defrx and_rrr (:doc "And Three-Operand Registers")
  (let ((res (logand (aref (rx-r cpu) rs) (aref (rx-r cpu) rs2))))
    (declare (type u32 res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

(defrx or_ir (:doc "Or Immediate")
  (let ((res (logior (aref (rx-r cpu) rd) (wrap 32 imm))))
    (declare (type u32 res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

(defrx or_mr (:doc "Or Memory/Register")
  (let* ((src (rx-load-source cpu ld mi rs))
         (res (logior (aref (rx-r cpu) rd) src)))
    (declare (type u32 src res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

(defrx or_rrr (:doc "Or Three-Operand Registers")
  (let ((res (logior (aref (rx-r cpu) rs) (aref (rx-r cpu) rs2))))
    (declare (type u32 res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

(defrx xor_ir (:doc "Exclusive Or Immediate")
  (let ((res (logxor (aref (rx-r cpu) rd) (wrap 32 imm))))
    (declare (type u32 res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

(defrx xor_mr (:doc "Exclusive Or Memory/Register")
  (let* ((src (rx-load-source cpu ld mi rs))
         (res (logxor (aref (rx-r cpu) rd) src)))
    (declare (type u32 src res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

(defrx tst_ir (:doc "Test Immediate (rd & imm -> Z, S)")
  (rx-set-zs cpu (logand (aref (rx-r cpu) rd) (wrap 32 imm))))

(defrx tst_mr (:doc "Test Memory/Register (rd & src -> Z, S)")
  (let ((src (rx-load-source cpu ld mi rs)))
    (declare (type u32 src))
    (rx-set-zs cpu (logand (aref (rx-r cpu) rd) src))))

(defrx not_rr (:doc "Bitwise Not")
  (let ((res (logand (lognot (aref (rx-r cpu) rs)) #xFFFFFFFF)))
    (declare (type u32 res))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zs cpu res)))

;;; ---- Unary, Min/Max, Sat, Rev, Stz/Stnz ----

(defrx neg_rr (:doc "Two's-Complement Negate")
  (setf (aref (rx-r cpu) rd) (rx-do-sub cpu 0 (aref (rx-r cpu) rs) 1)))

(defrx abs_rr (:doc "Absolute Value")
  (let* ((v (aref (rx-r cpu) rs))
         (o (if (= v #x80000000) 1 0))
         (res (if (logbitp 31 v) (wrap 32 (- 0 v)) v)))
    (declare (type u32 v res) (type u8 o))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-zso cpu res o)))

(defrx max_ir (:doc "Signed Maximum with Immediate")
  (let ((a (sext 32 (aref (rx-r cpu) rd)))
        (b (sext 32 (wrap 32 imm))))
    (declare (type s64 a b))
    (when (> b a) (setf (aref (rx-r cpu) rd) (wrap 32 b)))))

(defrx max_mr (:doc "Signed Maximum with Memory/Register")
  (let* ((src (rx-load-source cpu ld mi rs))
         (a (sext 32 (aref (rx-r cpu) rd)))
         (b (sext 32 src)))
    (declare (type u32 src) (type s64 a b))
    (when (> b a) (setf (aref (rx-r cpu) rd) src))))

(defrx min_ir (:doc "Signed Minimum with Immediate")
  (let ((a (sext 32 (aref (rx-r cpu) rd)))
        (b (sext 32 (wrap 32 imm))))
    (declare (type s64 a b))
    (when (< b a) (setf (aref (rx-r cpu) rd) (wrap 32 b)))))

(defrx min_mr (:doc "Signed Minimum with Memory/Register")
  (let* ((src (rx-load-source cpu ld mi rs))
         (a (sext 32 (aref (rx-r cpu) rd)))
         (b (sext 32 src)))
    (declare (type u32 src) (type s64 a b))
    (when (< b a) (setf (aref (rx-r cpu) rd) src))))

(defrx sat (:doc "Saturate 32-bit Signed Value on O and C flags")
  (let ((o (not (zerop (logand (rx-psw cpu) +psw-o+))))
        (c (not (zerop (logand (rx-psw cpu) +psw-c+)))))
    (when o
      (setf (aref (rx-r cpu) rd) (if c #x80000000 #x7FFFFFFF)))))

(defrx satr (:doc "Saturate 64-bit Multiply-Accumulate Result (R6:R5:R4)")
  (when (not (zerop (logand (rx-psw cpu) +psw-o+)))
    (let ((neg (logbitp 31 (aref (rx-r cpu) 6))))
      (setf (aref (rx-r cpu) 5) (if neg #x80000000 #x7FFFFFFF)
            (aref (rx-r cpu) 4) (if neg #x00000000 #xFFFFFFFF)))))

(defrx revl (:doc "Reverse Byte Order in 32-bit Longword")
  (let ((v (aref (rx-r cpu) rs)))
    (declare (type u32 v))
    (setf (aref (rx-r cpu) rd)
          (logior (ash (ldb (byte 8 0) v) 24)
                  (ash (ldb (byte 8 8) v) 16)
                  (ash (ldb (byte 8 16) v) 8)
                  (ldb (byte 8 24) v)))))

(defrx revw (:doc "Reverse Byte Order within Each 16-bit Halfword")
  (let ((v (aref (rx-r cpu) rs)))
    (declare (type u32 v))
    (setf (aref (rx-r cpu) rd)
          (logior (ash (ldb (byte 8 16) v) 24)
                  (ash (ldb (byte 8 24) v) 16)
                  (ash (ldb (byte 8 0) v) 8)
                  (ldb (byte 8 8) v)))))

(defrx stz (:doc "Store Immediate on Zero (Z=1)")
  (when (not (zerop (logand (rx-psw cpu) +psw-z+)))
    (setf (aref (rx-r cpu) rd) (wrap 32 imm))))

(defrx stnz (:doc "Store Immediate on Non-Zero (Z=0)")
  (when (zerop (logand (rx-psw cpu) +psw-z+))
    (setf (aref (rx-r cpu) rd) (wrap 32 imm))))

;;; ---- Multiply and Divide ----

(defrx mul_ir (:doc "Multiply Immediate")
  (setf (aref (rx-r cpu) rd) (wrap 32 (* (aref (rx-r cpu) rd) (wrap 32 imm)))))

(defrx mul_mr (:doc "Multiply Memory/Register")
  (let ((src (rx-load-source cpu ld mi rs)))
    (declare (type u32 src))
    (setf (aref (rx-r cpu) rd) (wrap 32 (* (aref (rx-r cpu) rd) src)))))

(defrx mul_rrr (:doc "Multiply Three-Operand Registers")
  (setf (aref (rx-r cpu) rd) (wrap 32 (* (aref (rx-r cpu) rs) (aref (rx-r cpu) rs2)))))

(defrx emul_ir (:doc "Signed 32x32->64 Multiply Immediate into R[rd+1]:R[rd]")
  (let ((prod (wrap 64 (* (sext 32 (aref (rx-r cpu) rd)) (sext 32 (wrap 32 imm))))))
    (declare (type u64 prod))
    (setf (aref (rx-r cpu) rd) (ldb (byte 32 0) prod)
          (aref (rx-r cpu) (logand (+ rd 1) 15)) (ldb (byte 32 32) prod))))

(defrx emul_mr (:doc "Signed 32x32->64 Multiply Memory/Register into R[rd+1]:R[rd]")
  (let* ((src (rx-load-source cpu ld mi rs))
         (prod (wrap 64 (* (sext 32 (aref (rx-r cpu) rd)) (sext 32 src)))))
    (declare (type u32 src) (type u64 prod))
    (setf (aref (rx-r cpu) rd) (ldb (byte 32 0) prod)
          (aref (rx-r cpu) (logand (+ rd 1) 15)) (ldb (byte 32 32) prod))))

(defrx emulu_ir (:doc "Unsigned 32x32->64 Multiply Immediate into R[rd+1]:R[rd]")
  (let ((prod (wrap 64 (* (the u64 (aref (rx-r cpu) rd)) (the u64 (wrap 32 imm))))))
    (declare (type u64 prod))
    (setf (aref (rx-r cpu) rd) (ldb (byte 32 0) prod)
          (aref (rx-r cpu) (logand (+ rd 1) 15)) (ldb (byte 32 32) prod))))

(defrx emulu_mr (:doc "Unsigned 32x32->64 Multiply Memory/Register into R[rd+1]:R[rd]")
  (let* ((src (rx-load-source cpu ld mi rs))
         (prod (wrap 64 (* (the u64 (aref (rx-r cpu) rd)) (the u64 src)))))
    (declare (type u32 src) (type u64 prod))
    (setf (aref (rx-r cpu) rd) (ldb (byte 32 0) prod)
          (aref (rx-r cpu) (logand (+ rd 1) 15)) (ldb (byte 32 32) prod))))

(defrxsem rx-do-div ((rd (unsigned-byte 4)) (divisor (unsigned-byte 32)))
  "signed 32-bit division R[rd] / DIVISOR; sets O=1 on /0 or MIN_INT/-1"
  (let ((num (sext 32 (aref (rx-r cpu) rd)))
        (den (sext 32 divisor)))
    (declare (type s64 num den))
    (if (or (= den 0) (and (= num -2147483648) (= den -1)))
        (rx-set-flag cpu +psw-o+ 1)
        (progn
          (setf (aref (rx-r cpu) rd) (wrap 32 (truncate num den)))
          (rx-set-flag cpu +psw-o+ 0))))
  0)

(defrxsem rx-do-divu ((rd (unsigned-byte 4)) (divisor (unsigned-byte 32)))
  "unsigned 32-bit division R[rd] / DIVISOR; sets O=1 on /0"
  (if (= divisor 0)
      (rx-set-flag cpu +psw-o+ 1)
      (progn
        (setf (aref (rx-r cpu) rd) (wrap 32 (floor (aref (rx-r cpu) rd) divisor)))
        (rx-set-flag cpu +psw-o+ 0)))
  0)

(defrx div_ir (:doc "Signed Divide by Immediate")
  (rx-do-div cpu rd (wrap 32 imm)))

(defrx div_mr (:doc "Signed Divide by Memory/Register")
  (let ((src (rx-load-source cpu ld mi rs)))
    (declare (type u32 src))
    (rx-do-div cpu rd src)))

(defrx divu_ir (:doc "Unsigned Divide by Immediate")
  (rx-do-divu cpu rd (wrap 32 imm)))

(defrx divu_mr (:doc "Unsigned Divide by Memory/Register")
  (let ((src (rx-load-source cpu ld mi rs)))
    (declare (type u32 src))
    (rx-do-divu cpu rd src)))

;;; ---- Shifts and Rotates ----

(defrxsem rx-do-shll ((rd (unsigned-byte 4)) (val (unsigned-byte 32)) (cnt (unsigned-byte 5)))
  (let ((n (logand cnt 31)))
    (declare (type u8 n))
    (if (= n 0)
        (progn
          (setf (aref (rx-r cpu) rd) val)
          (rx-set-czso cpu val 0 0))
        (let* ((res (wrap 32 (ash val n)))
               (c (if (logbitp (- 32 n) val) 1 0))
               (hi (sext 32 val))
               (shifted (ash (sext 32 res) (- n)))
               (o (if (/= hi shifted) 1 0)))
          (declare (type u32 res) (type u8 c o) (type s64 hi shifted))
          (setf (aref (rx-r cpu) rd) res)
          (rx-set-czso cpu res c o))))
  0)

(defrxsem rx-do-shlr ((rd (unsigned-byte 4)) (val (unsigned-byte 32)) (cnt (unsigned-byte 5)))
  (let ((n (logand cnt 31)))
    (declare (type u8 n))
    (if (= n 0)
        (progn
          (setf (aref (rx-r cpu) rd) val)
          (rx-set-czso cpu val 0 0))
        (let ((res (ash val (- n)))
              (c (if (logbitp (1- n) val) 1 0)))
          (declare (type u32 res) (type u8 c))
          (setf (aref (rx-r cpu) rd) res)
          (rx-set-czso cpu res c 0))))
  0)

(defrxsem rx-do-shar ((rd (unsigned-byte 4)) (val (unsigned-byte 32)) (cnt (unsigned-byte 5)))
  (let ((n (logand cnt 31)))
    (declare (type u8 n))
    (if (= n 0)
        (progn
          (setf (aref (rx-r cpu) rd) val)
          (rx-set-czso cpu val 0 0))
        (let ((res (wrap 32 (ash (sext 32 val) (- n))))
              (c (if (logbitp (1- n) val) 1 0)))
          (declare (type u32 res) (type u8 c))
          (setf (aref (rx-r cpu) rd) res)
          (rx-set-czso cpu res c 0))))
  0)

(defrx shll_irr (:doc "Logical Shift Left Immediate")
  (rx-do-shll cpu rd (aref (rx-r cpu) rs2) imm))

(defrx shll_rr (:doc "Logical Shift Left Register")
  (rx-do-shll cpu rd (aref (rx-r cpu) rd) (logand (aref (rx-r cpu) rs) 31)))

(defrx shlr_irr (:doc "Logical Shift Right Immediate")
  (rx-do-shlr cpu rd (aref (rx-r cpu) rs2) imm))

(defrx shlr_rr (:doc "Logical Shift Right Register")
  (rx-do-shlr cpu rd (aref (rx-r cpu) rd) (logand (aref (rx-r cpu) rs) 31)))

(defrx shar_irr (:doc "Arithmetic Shift Right Immediate")
  (rx-do-shar cpu rd (aref (rx-r cpu) rs2) imm))

(defrx shar_rr (:doc "Arithmetic Shift Right Register")
  (rx-do-shar cpu rd (aref (rx-r cpu) rd) (logand (aref (rx-r cpu) rs) 31)))

(defun rx-do-rotl (cpu rd cnt)
  (declare (type rx cpu) (type u8 rd cnt))
  (let* ((v (aref (rx-r cpu) rd))
         (n (logand cnt 31))
         (res (if (= n 0) v (wrap 32 (logior (ash v n) (ash v (- n 32))))))
         (c (if (= n 0) 0 (logand res 1))))
    (declare (type u32 v res) (type u8 n c))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-flag cpu +psw-c+ c)
    (rx-set-zs cpu res))
  0)

(defun rx-do-rotr (cpu rd cnt)
  (declare (type rx cpu) (type u8 rd cnt))
  (let* ((v (aref (rx-r cpu) rd))
         (n (logand cnt 31))
         (res (if (= n 0) v (wrap 32 (logior (ash v (- n)) (ash v (- 32 n))))))
         (c (if (= n 0) 0 (if (logbitp 31 res) 1 0))))
    (declare (type u32 v res) (type u8 n c))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-flag cpu +psw-c+ c)
    (rx-set-zs cpu res))
  0)

(defrx rotl_ir (:doc "Rotate Left Immediate")
  (rx-do-rotl cpu rd imm))

(defrx rotl_rr (:doc "Rotate Left Register")
  (rx-do-rotl cpu rd (logand (aref (rx-r cpu) rs) 31)))

(defrx rotr_ir (:doc "Rotate Right Immediate")
  (rx-do-rotr cpu rd imm))

(defrx rotr_rr (:doc "Rotate Right Register")
  (rx-do-rotr cpu rd (logand (aref (rx-r cpu) rs) 31)))

(defrx rolc (:doc "Rotate Left with Carry")
  (let* ((v (aref (rx-r cpu) rd))
         (cin (if (not (zerop (logand (rx-psw cpu) +psw-c+))) 1 0))
         (cout (if (logbitp 31 v) 1 0))
         (res (logior (wrap 32 (ash v 1)) cin)))
    (declare (type u32 v res) (type u8 cin cout))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-flag cpu +psw-c+ cout)
    (rx-set-zs cpu res)))

(defrx rorc (:doc "Rotate Right with Carry")
  (let* ((v (aref (rx-r cpu) rd))
         (cin (if (not (zerop (logand (rx-psw cpu) +psw-c+))) 1 0))
         (cout (logand v 1))
         (res (logior (ash v -1) (ash cin 31))))
    (declare (type u32 v res) (type u8 cin cout))
    (setf (aref (rx-r cpu) rd) res)
    (rx-set-flag cpu +psw-c+ cout)
    (rx-set-zs cpu res)))

;;; ---- DSP (MULHI, MULLO, MACHI, MACLO, MVFACHI, MVFACMI, MVTACHI, MVTACLO, RACW) ----

(defrx mulhi (:doc "Multiply High 16-bit Halves into ACC")
  (let* ((a (sext 16 (ldb (byte 16 16) (aref (rx-r cpu) rs))))
         (b (sext 16 (ldb (byte 16 16) (aref (rx-r cpu) rs2)))))
    (declare (type s64 a b))
    (setf (rx-acc cpu) (wrap 64 (ash (* a b) 16)))))

(defrx mullo (:doc "Multiply Low 16-bit Halves into ACC")
  (let* ((a (sext 16 (ldb (byte 16 0) (aref (rx-r cpu) rs))))
         (b (sext 16 (ldb (byte 16 0) (aref (rx-r cpu) rs2)))))
    (declare (type s64 a b))
    (setf (rx-acc cpu) (wrap 64 (ash (* a b) 16)))))

(defrx machi (:doc "Multiply-Accumulate High 16-bit Halves into ACC")
  (let* ((a (sext 16 (ldb (byte 16 16) (aref (rx-r cpu) rs))))
         (b (sext 16 (ldb (byte 16 16) (aref (rx-r cpu) rs2))))
         (prod (wrap 64 (ash (* a b) 16))))
    (declare (type s64 a b) (type u64 prod))
    (setf (rx-acc cpu) (wrap 64 (+ (rx-acc cpu) prod)))))

(defrx maclo (:doc "Multiply-Accumulate Low 16-bit Halves into ACC")
  (let* ((a (sext 16 (ldb (byte 16 0) (aref (rx-r cpu) rs))))
         (b (sext 16 (ldb (byte 16 0) (aref (rx-r cpu) rs2))))
         (prod (wrap 64 (ash (* a b) 16))))
    (declare (type s64 a b) (type u64 prod))
    (setf (rx-acc cpu) (wrap 64 (+ (rx-acc cpu) prod)))))

(defrx mvfachi (:doc "Move High 32 Bits of ACC to Register")
  (setf (aref (rx-r cpu) rd) (ldb (byte 32 32) (rx-acc cpu))))

(defrx mvfacmi (:doc "Move Middle 32 Bits (47..16) of ACC to Register")
  (setf (aref (rx-r cpu) rd) (ldb (byte 32 16) (rx-acc cpu))))

(defrx mvtachi (:doc "Move Register to High 32 Bits of ACC")
  (setf (rx-acc cpu)
        (logior (ash (the u64 (aref (rx-r cpu) rs)) 32)
                (ldb (byte 32 0) (rx-acc cpu)))))

(defrx mvtaclo (:doc "Move Register to Low 32 Bits of ACC")
  (setf (rx-acc cpu)
        (logior (logand (rx-acc cpu) #xFFFFFFFF00000000)
                (aref (rx-r cpu) rs))))

(defrx racw (:doc "Round Accumulator Word")
  (let* ((sh (+ imm 1))
         (acc (sext 64 (rx-acc cpu)))
         (scaled (+ (ash acc sh) #x80000000))
         (sat (cond ((> scaled #x00007FFFFFFF0000) #x00007FFF00000000)
                    ((< scaled (- #x0000800000000000)) (wrap 64 (- #x0000800000000000)))
                    (t (logand (wrap 64 scaled) #xFFFFFFFF00000000)))))
    (declare (type u8 sh) (type s64 acc scaled) (type u64 sat))
    (setf (rx-acc cpu) sat)))
