;;;; alu.lisp - SPARC v7/v8/v9 integer ALU, shifts, multiply/divide, tagged arithmetic,
;;;;            conditional moves, POPC, register windows, ASR and privileged registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.sparc)

;;; ---- Helpers for dual register/immediate forms -----------------------------

(defmacro sparc-op2-r () `(rget rs2))
(defmacro sparc-op2-i () `(sparc-mask-val (sext 13 simm13)))

(defmacro defsparc-alu2 (base asm-r asm-i doc &body body)
  "Define register (<BASE>-r) and immediate (<BASE>-i) SPARC Format 3 ALU instructions.
BODY sees A = (rget rs1), B = op2, and RD."
  (let ((rname (intern (format nil "~A-R" (symbol-name base)) :isa.sparc))
        (iname (intern (format nil "~A-I" (symbol-name base)) :isa.sparc)))
    `(progn
       (defsparc ,rname (:asm ,asm-r rs1 rs2 rd) (:doc ,(format nil "~A (register)" doc))
         (let ((a (rget rs1)) (b (sparc-op2-r)))
           ,@body))
       (defsparc ,iname (:asm ,asm-i rs1 (simm simm13) rd) (:doc ,(format nil "~A (immediate)" doc))
         (let ((a (rget rs1)) (b (sparc-op2-i)))
           ,@body)))))

;;; ---- SETHI (Format 2) ------------------------------------------------------

(defsparc sethi (:asm "sethi" imm22 rd) (:doc "Set High 22 Bits of Low 32 Bits (rd=0,imm=0 is NOP)")
  (rset rd (ash imm22 10)))

;;; ---- Basic Arithmetic & Logical (no CC) ------------------------------------

(defsparc-alu2 add "add" "addi" "Add"
  (rset rd (+ a b)))

(defsparc-alu2 and "and" "andi" "Bitwise AND"
  (rset rd (logand a b)))

(defsparc-alu2 or "or" "ori" "Bitwise OR"
  (rset rd (logior a b)))

(defsparc-alu2 xor "xor" "xori" "Bitwise XOR"
  (rset rd (logxor a b)))

(defsparc-alu2 sub "sub" "subi" "Subtract"
  (rset rd (- a b)))

(defsparc-alu2 andn "andn" "andni" "Bitwise AND-NOT (a & ~b)"
  (rset rd (logand a (lognot b))))

(defsparc-alu2 orn "orn" "orni" "Bitwise OR-NOT (a | ~b)"
  (rset rd (logior a (lognot b))))

(defsparc-alu2 xnor "xnor" "xnori" "Bitwise XNOR (~(a ^ b))"
  (rset rd (lognot (logxor a b))))

(defsparc-alu2 addc "addc" "addci" "Add with ICC Carry"
  (rset rd (+ a b (bit-at (sparc-ccr cpu) 0))))

(defsparc-alu2 subc "subc" "subci" "Subtract with ICC Borrow"
  (rset rd (- a b (bit-at (sparc-ccr cpu) 0))))

;;; ---- Arithmetic & Logical with Condition Codes (*cc) -----------------------

(defsparc-alu2 addcc "addcc" "addcci" "Add and Modify CC"
  (rset rd (sparc-add-cc cpu a b 0)))

(defsparc-alu2 andcc "andcc" "andcci" "Bitwise AND and Modify CC"
  (let ((res (sparc-mask-val (logand a b))))
    (sparc-logic-cc cpu res)
    (rset rd res)))

(defsparc-alu2 orcc "orcc" "orcci" "Bitwise OR and Modify CC"
  (let ((res (sparc-mask-val (logior a b))))
    (sparc-logic-cc cpu res)
    (rset rd res)))

(defsparc-alu2 xorcc "xorcc" "xorcci" "Bitwise XOR and Modify CC"
  (let ((res (sparc-mask-val (logxor a b))))
    (sparc-logic-cc cpu res)
    (rset rd res)))

(defsparc-alu2 subcc "subcc" "subcci" "Subtract and Modify CC"
  (rset rd (sparc-sub-cc cpu a b 0)))

(defsparc-alu2 andncc "andncc" "andncci" "Bitwise AND-NOT and Modify CC"
  (let ((res (sparc-mask-val (logand a (lognot b)))))
    (sparc-logic-cc cpu res)
    (rset rd res)))

(defsparc-alu2 orncc "orncc" "orncci" "Bitwise OR-NOT and Modify CC"
  (let ((res (sparc-mask-val (logior a (lognot b)))))
    (sparc-logic-cc cpu res)
    (rset rd res)))

(defsparc-alu2 xnorcc "xnorcc" "xnorcci" "Bitwise XNOR and Modify CC"
  (let ((res (sparc-mask-val (lognot (logxor a b)))))
    (sparc-logic-cc cpu res)
    (rset rd res)))

(defsparc-alu2 addccc "addccc" "addccci" "Add with ICC Carry and Modify CC"
  (rset rd (sparc-add-cc cpu a b (bit-at (sparc-ccr cpu) 0))))

(defsparc-alu2 subccc "subccc" "subccci" "Subtract with ICC Borrow and Modify CC"
  (rset rd (sparc-sub-cc cpu a b (bit-at (sparc-ccr cpu) 0))))

;;; ---- Multiply & Divide (v8 32-bit with Y, v9 64-bit) -----------------------

(defsparc-alu2 mulx "mulx" "mulxi" "Multiply 64-bit (v9)"
  (rset rd (wrap 64 (* (wrap 64 a) (wrap 64 b)))))

(defsparc-alu2 udivx "udivx" "udivxi" "Unsigned Divide 64-bit (v9)"
  (let ((d (wrap 64 b)))
    (if (= d 0)
        (raise :divide-zero)
        (rset rd (truncate (wrap 64 a) d)))))

(defsparc-alu2 sdivx "sdivx" "sdivxi" "Signed Divide 64-bit (v9)"
  (let ((n (sext 64 a)) (d (sext 64 b)))
    (cond
      ((= d 0) (raise :divide-zero))
      ((and (= n #x-8000000000000000) (= d -1))
       (rset rd #x8000000000000000))
      (t (rset rd (wrap 64 (truncate n d)))))))

(defsparc-alu2 umul "umul" "umuli" "Unsigned 32x32->64 Multiply (sets Y)"
  (let ((prod (* (wrap 32 a) (wrap 32 b))))
    (setf (sparc-y cpu) (bit-field prod 32 32))
    (rset rd (if (model-has :v9) (wrap 64 prod) (wrap 32 prod)))))

(defsparc-alu2 smul "smul" "smuli" "Signed 32x32->64 Multiply (sets Y)"
  (let ((prod (wrap 64 (* (sext 32 a) (sext 32 b)))))
    (setf (sparc-y cpu) (bit-field prod 32 32))
    (rset rd (if (model-has :v9) prod (wrap 32 prod)))))

(defsparc-alu2 umulcc "umulcc" "umulcci" "Unsigned 32x32->64 Multiply and Modify CC"
  (let* ((prod (wrap 64 (* (wrap 32 a) (wrap 32 b))))
         (res (if (model-has :v9) prod (wrap 32 prod))))
    (setf (sparc-y cpu) (bit-field prod 32 32))
    (sparc-logic-cc cpu prod)
    (rset rd res)))

(defsparc-alu2 smulcc "smulcc" "smulcci" "Signed 32x32->64 Multiply and Modify CC"
  (let* ((prod (wrap 64 (* (sext 32 a) (sext 32 b))))
         (res (if (model-has :v9) prod (wrap 32 prod))))
    (setf (sparc-y cpu) (bit-field prod 32 32))
    (sparc-logic-cc cpu prod)
    (rset rd res)))

(defsemantics sparc sparc-do-udiv ((rd (unsigned-byte 5)) (a (unsigned-byte 64)) (b (unsigned-byte 64)) (set-cc (unsigned-byte 1)))
  "64-bit (Y:rs1) unsigned divide by 32-bit B with 32-bit saturation; writes RD or raises :divide-zero."
  (let ((d (wrap 32 b)))
    (if (= d 0)
        (raise :divide-zero)
        (let* ((num (logior (ash (wrap 32 (sparc-y cpu)) 32) (wrap 32 a)))
               (q (truncate num d))
               (ov (b2i (> q #xFFFFFFFF)))
               (r32 (if (/= ov 0) #xFFFFFFFF (wrap 32 q))))
          (when (/= set-cc 0)
            (sparc-set-ccr cpu
                           (sparc-pack-nzvc (bit-at r32 31) (b2i (= r32 0)) ov 0)
                           (sparc-pack-nzvc 0 (b2i (= r32 0)) 0 0)))
          (sparc-rset cpu rd r32))))
  nil)

(defsemantics sparc sparc-do-sdiv ((rd (unsigned-byte 5)) (a (unsigned-byte 64)) (b (unsigned-byte 64)) (set-cc (unsigned-byte 1)))
  "64-bit (Y:rs1) signed divide by 32-bit B with 32-bit saturation; writes RD or raises :divide-zero."
  (let ((d (sext 32 b)))
    (if (= d 0)
        (raise :divide-zero)
        (let* ((num (sext 64 (logior (ash (wrap 32 (sparc-y cpu)) 32) (wrap 32 a))))
               (q (truncate num d))
               (ov 0)
               (clamped (cond ((> q #x7FFFFFFF) (setq ov 1) #x7FFFFFFF)
                              ((< q #x-80000000) (setq ov 1) #x-80000000)
                              (t q)))
               (r32 (wrap 32 clamped))
               (r64 (wrap 64 clamped)))
          (when (/= set-cc 0)
            (sparc-set-ccr cpu
                           (sparc-pack-nzvc (bit-at r32 31) (b2i (= r32 0)) ov 0)
                           (sparc-pack-nzvc (bit-at r64 63) (b2i (= r64 0)) 0 0)))
          (sparc-rset cpu rd (if (sparc-v9-p) r64 r32)))))
  nil)

(defsparc-alu2 udiv "udiv" "udivi" "Unsigned 64/32 Divide (Y:rs1 / op2)"
  (sparc-do-udiv cpu rd a b 0))

(defsparc-alu2 sdiv "sdiv" "sdivi" "Signed 64/32 Divide (Y:rs1 / op2)"
  (sparc-do-sdiv cpu rd a b 0))

(defsparc-alu2 udivcc "udivcc" "udivcci" "Unsigned 64/32 Divide and Modify CC"
  (sparc-do-udiv cpu rd a b 1))

(defsparc-alu2 sdivcc "sdivcc" "sdivcci" "Signed 64/32 Divide and Modify CC"
  (sparc-do-sdiv cpu rd a b 1))

;;; ---- Tagged Arithmetic & Multiply Step (v7/v8/v9) --------------------------

(defsemantics sparc sparc-do-tadd ((rd (unsigned-byte 5)) (a (unsigned-byte 64)) (b (unsigned-byte 64)) (trap-on-ov (unsigned-byte 1)))
  (let* ((sum (+ a b))
         (r32 (wrap 32 sum))
         (r64 (wrap 64 sum))
         (tag-ov (or (/= (logand a 3) 0) (/= (logand b 3) 0)))
         (v32 (if (or (/= (add-overflow 32 a b 0) 0) tag-ov) 1 0)))
    (if (and (/= trap-on-ov 0) (/= v32 0))
        (raise :tag-overflow)
        (progn
          (sparc-set-ccr cpu
                         (sparc-pack-nzvc (bit-at r32 31) (b2i (= r32 0)) v32 (carry-out 32 a b 0))
                         (sparc-pack-nzvc (bit-at r64 63) (b2i (= r64 0))
                                          (add-overflow 64 a b 0) (carry-out 64 a b 0)))
          (sparc-rset cpu rd (sparc-mask-val sum)))))
  nil)

(defsemantics sparc sparc-do-tsub ((rd (unsigned-byte 5)) (a (unsigned-byte 64)) (b (unsigned-byte 64)) (trap-on-ov (unsigned-byte 1)))
  (let* ((diff (wrap 64 (- a b)))
         (r32 (wrap 32 diff))
         (r64 (wrap 64 diff))
         (tag-ov (or (/= (logand a 3) 0) (/= (logand b 3) 0)))
         (v32 (if (or (/= (sub-overflow 32 a b 0) 0) tag-ov) 1 0)))
    (if (and (/= trap-on-ov 0) (/= v32 0))
        (raise :tag-overflow)
        (progn
          (sparc-set-ccr cpu
                         (sparc-pack-nzvc (bit-at r32 31) (b2i (= r32 0)) v32 (borrow-out 32 a b 0))
                         (sparc-pack-nzvc (bit-at r64 63) (b2i (= r64 0))
                                          (sub-overflow 64 a b 0) (borrow-out 64 a b 0)))
          (sparc-rset cpu rd (sparc-mask-val diff)))))
  nil)

(defsparc-alu2 taddcc "taddcc" "taddcci" "Tagged Add and Modify CC"
  (sparc-do-tadd cpu rd a b 0))

(defsparc-alu2 tsubcc "tsubcc" "tsubcci" "Tagged Subtract and Modify CC"
  (sparc-do-tsub cpu rd a b 0))

(defsparc-alu2 taddcctv "taddcctv" "taddcctvi" "Tagged Add, Modify CC and Trap on Overflow"
  (sparc-do-tadd cpu rd a b 1))

(defsparc-alu2 tsubcctv "tsubcctv" "tsubcctvi" "Tagged Subtract, Modify CC and Trap on Overflow"
  (sparc-do-tsub cpu rd a b 1))

(defsparc-alu2 mulscc "mulscc" "mulscci" "Multiply Step and Modify CC"
  ;; shifts (N^V : rs1[31:1]) and adds op2 if Y[0] = 1, shifting rs1[0] into Y[31]
  (rset rd (let* ((icc (bit-field (sparc-ccr cpu) 0 4))
                  (nxv (logxor (bit-at icc 3) (bit-at icc 1)))
                  (a32 (wrap 32 a))
                  (op1 (logior (ash nxv 31) (ash a32 -1)))
                  (yold (wrap 32 (sparc-y cpu)))
                  (op2 (if (/= (logand yold 1) 0) (wrap 32 b) 0))
                  (ynew (logior (ash (logand a32 1) 31) (ash yold -1)))
                  (sum (+ op1 op2))
                  (r32 (wrap 32 sum))
                  (r64 (wrap 64 sum)))
             (setf (sparc-y cpu) ynew)
             (sparc-set-ccr cpu
                            (sparc-pack-nzvc (bit-at r32 31) (b2i (= r32 0))
                                             (add-overflow 32 op1 op2 0) (carry-out 32 op1 op2 0))
                            (sparc-pack-nzvc (bit-at r64 63) (b2i (= r64 0))
                                             (add-overflow 64 op1 op2 0) (carry-out 64 op1 op2 0)))
             r32)))

;;; ---- Shifts (32-bit SLL/SRL/SRA and v9 64-bit SLLX/SRLX/SRAX) --------------

(defsparc sll-r (:asm "sll" rs1 rs2 rd) (:doc "Shift Left Logical 32-bit (register)")
  (rset rd (wrap 32 (ash (wrap 32 (rget rs1)) (logand (rget rs2) 31)))))

(defsparc sll-i (:asm "slli" rs1 shcnt32 rd) (:doc "Shift Left Logical 32-bit (immediate)")
  (rset rd (wrap 32 (ash (wrap 32 (rget rs1)) shcnt32))))

(defsparc sllx-r (:asm "sllx" rs1 rs2 rd) (:doc "Shift Left Logical 64-bit (register, v9)")
  (rset rd (wrap 64 (ash (rget rs1) (logand (rget rs2) 63)))))

(defsparc sllx-i (:asm "sllxi" rs1 shcnt64 rd) (:doc "Shift Left Logical 64-bit (immediate, v9)")
  (rset rd (wrap 64 (ash (rget rs1) shcnt64))))

(defsparc srl-r (:asm "srl" rs1 rs2 rd) (:doc "Shift Right Logical 32-bit (register)")
  (rset rd (ash (wrap 32 (rget rs1)) (- (logand (rget rs2) 31)))))

(defsparc srl-i (:asm "srli" rs1 shcnt32 rd) (:doc "Shift Right Logical 32-bit (immediate)")
  (rset rd (ash (wrap 32 (rget rs1)) (- shcnt32))))

(defsparc srlx-r (:asm "srlx" rs1 rs2 rd) (:doc "Shift Right Logical 64-bit (register, v9)")
  (rset rd (ash (rget rs1) (- (logand (rget rs2) 63)))))

(defsparc srlx-i (:asm "srlxi" rs1 shcnt64 rd) (:doc "Shift Right Logical 64-bit (immediate, v9)")
  (rset rd (ash (rget rs1) (- shcnt64))))

(defsparc sra-r (:asm "sra" rs1 rs2 rd) (:doc "Shift Right Arithmetic 32-bit (register)")
  (rset rd (sparc-mask-val (ash (sext 32 (rget rs1)) (- (logand (rget rs2) 31))))))

(defsparc sra-i (:asm "srai" rs1 shcnt32 rd) (:doc "Shift Right Arithmetic 32-bit (immediate)")
  (rset rd (sparc-mask-val (ash (sext 32 (rget rs1)) (- shcnt32)))))

(defsparc srax-r (:asm "srax" rs1 rs2 rd) (:doc "Shift Right Arithmetic 64-bit (register, v9)")
  (rset rd (wrap 64 (ash (sext 64 (rget rs1)) (- (logand (rget rs2) 63))))))

(defsparc srax-i (:asm "sraxi" rs1 shcnt64 rd) (:doc "Shift Right Arithmetic 64-bit (immediate, v9)")
  (rset rd (wrap 64 (ash (sext 64 (rget rs1)) (- shcnt64)))))

;;; ---- Conditional Moves & Population Count (v9) -----------------------------

(defsparc movcc-r (:asm "movcc" cc2 cc1 cc0 cond rs2 rd) (:doc "Move Integer Register on Condition Code (register)")
  (let ((cc3 (logior (ash cc2 2) (ash cc1 1) cc0)))
    (when (/= (sparc-eval-movcc cpu cc3 cond) 0)
      (rset rd (rget rs2)))))

(defsparc movcc-i (:asm "movcci" cc2 cc1 cc0 cond (simm simm11) rd) (:doc "Move Integer Register on Condition Code (immediate)")
  (let ((cc3 (logior (ash cc2 2) (ash cc1 1) cc0)))
    (when (/= (sparc-eval-movcc cpu cc3 cond) 0)
      (rset rd (wrap 64 (sext 11 simm11))))))

(defsparc movr-r (:asm "movr" rcond rs1 rs2 rd) (:doc "Move Integer Register on Register Condition (register)")
  (if (or (= rcond 0) (= rcond 4))
      (raise :illegal)
      (when (/= (sparc-eval-rcond rcond (rget rs1)) 0)
        (rset rd (rget rs2)))))

(defsparc movr-i (:asm "movri" rcond rs1 (simm simm10) rd) (:doc "Move Integer Register on Register Condition (immediate)")
  (if (or (= rcond 0) (= rcond 4))
      (raise :illegal)
      (when (/= (sparc-eval-rcond rcond (rget rs1)) 0)
        (rset rd (wrap 64 (sext 10 simm10))))))

(defsparc popc-r (:asm "popc" rs2 rd) (:doc "Population Count (register, v9)")
  (rset rd (popcnt 64 (rget rs2))))

(defsparc popc-i (:asm "popci" (simm simm13) rd) (:doc "Population Count (immediate, v9)")
  (rset rd (popcnt 64 (wrap 64 (sext 13 simm13)))))

;;; ---- Ancillary State Registers (ASR), Barriers & Window Ops ----------------

(defsemantics sparc sparc-read-asr ((asr (unsigned-byte 5)))
  "Read Ancillary State Register ASR: 0=Y, 2=CCR, 3=ASI, 4=TICK, 5=PC, 6=FPRS, 15=STBAR/NOP."
  (case asr
    (0 (sparc-y cpu))
    (2 (if (sparc-v9-p) (sparc-ccr cpu) 0))
    (3 (if (sparc-v9-p) (sparc-asi cpu) 0))
    (4 (if (sparc-v9-p) (sparc-tick cpu) 0))
    (5 (if (sparc-v9-p) (sparc-pc cpu) 0))
    (6 (if (sparc-v9-p) (sparc-fprs cpu) 0))
    (t 0)))

(defsemantics sparc sparc-write-asr ((asr (unsigned-byte 5)) (val (unsigned-byte 64)))
  "Write Ancillary State Register ASR: 0=Y, 2=CCR, 3=ASI, 6=FPRS."
  (case asr
    (0 (setf (sparc-y cpu) (wrap 32 val)))
    (2 (when (sparc-v9-p) (setf (sparc-ccr cpu) (wrap 8 val))))
    (3 (when (sparc-v9-p) (setf (sparc-asi cpu) (wrap 8 val))))
    (6 (when (sparc-v9-p) (setf (sparc-fprs cpu) (logand val 7))))
    (t nil))
  nil)

(defsparc rdasr (:asm "rdasr" asr rd) (:doc "Read Ancillary State Register (asr=0 is RDY; asr=15,rd=0 is STBAR)")
  (unless (and (= asr 15) (= rd 0))
    (rset rd (sparc-read-asr cpu asr))))

(defsparc membar (:asm "membar" cmask mmask) (:doc "Memory Barrier (v9)")
  (declare (ignore cmask mmask))
  nil)

(defsparc wrasr-r (:asm "wrasr" rs1 rs2 asr) (:doc "Write Ancillary State Register (register; asr=0 is WRY)")
  (sparc-write-asr cpu asr (logxor (rget rs1) (rget rs2))))

(defsparc wrasr-i (:asm "wrasri" rs1 (simm simm13) asr) (:doc "Write Ancillary State Register (immediate; asr=0 is WRY)")
  (sparc-write-asr cpu asr (logxor (rget rs1) (sparc-op2-i))))

;;; ---- SPARC v8 Privileged Registers (PSR, WIM, TBR) -------------------------

(defsparc rdpsr (:asm "rdpsr" rd) (:doc "Read Processor State Register (v8)")
  (rset rd (sparc-psr cpu)))

(defsparc rdwim (:asm "rdwim" rd) (:doc "Read Window Invalid Mask (v8)")
  (rset rd (sparc-wim cpu)))

(defsparc rdtbr (:asm "rdtbr" rd) (:doc "Read Trap Base Register (v8)")
  (rset rd (sparc-tbr cpu)))

(defsemantics sparc sparc-write-psr ((val (unsigned-byte 32)))
  (let ((cwp (logand val 7)))
    (setf (sparc-psr cpu) (logior (logand val #xFFFFFFE0) cwp)
          (sparc-cwp cpu) cwp
          (sparc-ccr cpu) (bit-field val 20 4)))
  nil)

(defsparc wrpsr-r (:asm "wrpsr" rs1 rs2) (:doc "Write Processor State Register (register, v8)")
  (declare (ignore ign))
  (sparc-write-psr cpu (wrap 32 (logxor (rget rs1) (rget rs2)))))

(defsparc wrpsr-i (:asm "wrpsri" rs1 (simm simm13)) (:doc "Write Processor State Register (immediate, v8)")
  (declare (ignore ign))
  (sparc-write-psr cpu (wrap 32 (logxor (rget rs1) (sparc-op2-i)))))

(defsparc wrwim-r (:asm "wrwim" rs1 rs2) (:doc "Write Window Invalid Mask (register, v8)")
  (declare (ignore ign))
  (setf (sparc-wim cpu) (logand (logxor (rget rs1) (rget rs2)) #xFF)))

(defsparc wrwim-i (:asm "wrwimi" rs1 (simm simm13)) (:doc "Write Window Invalid Mask (immediate, v8)")
  (declare (ignore ign))
  (setf (sparc-wim cpu) (logand (logxor (rget rs1) (sparc-op2-i)) #xFF)))

(defsparc wrtbr-r (:asm "wrtbr" rs1 rs2) (:doc "Write Trap Base Register (register, v8)")
  (declare (ignore ign))
  (setf (sparc-tbr cpu) (logand (logxor (rget rs1) (rget rs2)) #xFFFFF000)))

(defsparc wrtbr-i (:asm "wrtbri" rs1 (simm simm13)) (:doc "Write Trap Base Register (immediate, v8)")
  (declare (ignore ign))
  (setf (sparc-tbr cpu) (logand (logxor (rget rs1) (sparc-op2-i)) #xFFFFF000)))

;;; ---- SPARC v9 Privileged Registers (RDPR / WRPR) ---------------------------

(defsemantics sparc sparc-write-pr ((pr (unsigned-byte 5)) (val (unsigned-byte 64)))
  "Write SPARC v9 Privileged Register PR (0..14)."
  (let ((ti (if (> (sparc-tl cpu) 0) (- (sparc-tl cpu) 1) 0)))
    (case pr
      (0  (when (> (sparc-tl cpu) 0) (setf (aref (sparc-tpc cpu) ti) (wrap 64 val))))
      (1  (when (> (sparc-tl cpu) 0) (setf (aref (sparc-tnpc cpu) ti) (wrap 64 val))))
      (2  (when (> (sparc-tl cpu) 0) (setf (aref (sparc-tstate cpu) ti) (wrap 64 val))))
      (3  (when (> (sparc-tl cpu) 0) (setf (aref (sparc-tt cpu) ti) (logand val #x1FF))))
      (4  (setf (sparc-tick cpu) (wrap 64 val)))
      (5  (setf (sparc-tba cpu) (logand val #xFFFFFFFFFFFF8000)))
      (6  (setf (sparc-pstate cpu) (logand val #xFFF)))
      (7  (setf (sparc-tl cpu) (min (logand val 7) +sparc-maxtl+)))
      (8  (setf (sparc-pil cpu) (logand val 15)))
      (9  (setf (sparc-cwp cpu) (logand val 7)))
      (10 (setf (sparc-cansave cpu) (logand val 7)))
      (11 (setf (sparc-canrestore cpu) (logand val 7)))
      (12 (setf (sparc-cleanwin cpu) (logand val 7)))
      (13 (setf (sparc-otherwin cpu) (logand val 7)))
      (14 (setf (sparc-wstate cpu) (logand val #x3F)))
      (t  nil)))
  nil)

(defsparc rdpr (:asm "rdpr" pr rd) (:doc "Read Privileged Register (v9)")
  ;; PR 0..31; TPC, TNPC, TSTATE and TT are the trap level's own, 0 at TL = 0
  (rset rd (let ((ti (if (> (sparc-tl cpu) 0) (- (sparc-tl cpu) 1) 0)))
             (case pr
               (0  (if (> (sparc-tl cpu) 0) (aref (sparc-tpc cpu) ti) 0))
               (1  (if (> (sparc-tl cpu) 0) (aref (sparc-tnpc cpu) ti) 0))
               (2  (if (> (sparc-tl cpu) 0) (aref (sparc-tstate cpu) ti) 0))
               (3  (if (> (sparc-tl cpu) 0) (aref (sparc-tt cpu) ti) 0))
               (4  (sparc-tick cpu))
               (5  (sparc-tba cpu))
               (6  (sparc-pstate cpu))
               (7  (sparc-tl cpu))
               (8  (sparc-pil cpu))
               (9  (sparc-cwp cpu))
               (10 (sparc-cansave cpu))
               (11 (sparc-canrestore cpu))
               (12 (sparc-cleanwin cpu))
               (13 (sparc-otherwin cpu))
               (14 (sparc-wstate cpu))
               (31 (sparc-ver cpu))
               (t  0)))))

(defsparc wrpr-r (:asm "wrpr" rs1 rs2 pr) (:doc "Write Privileged Register (register, v9)")
  (sparc-write-pr cpu pr (logxor (rget rs1) (rget rs2))))

(defsparc wrpr-i (:asm "wrpri" rs1 (simm simm13) pr) (:doc "Write Privileged Register (immediate, v9)")
  (sparc-write-pr cpu pr (logxor (rget rs1) (sparc-op2-i))))

;;; ---- Register Windows (SAVE, RESTORE, FLUSHW, SAVED, RESTORED) & FLUSH -----

(defsparc save-r (:asm "save" rs1 rs2 rd) (:doc "Save Caller's Window (register)")
  (let ((sum (+ (rget rs1) (rget rs2))))
    (when (/= (sparc-save-window cpu) 0)
      (rset rd sum))))

(defsparc save-i (:asm "savei" rs1 (simm simm13) rd) (:doc "Save Caller's Window (immediate)")
  (let ((sum (+ (rget rs1) (sparc-op2-i))))
    (when (/= (sparc-save-window cpu) 0)
      (rset rd sum))))

(defsparc restore-r (:asm "restore" rs1 rs2 rd) (:doc "Restore Caller's Window (register)")
  (let ((sum (+ (rget rs1) (rget rs2))))
    (when (/= (sparc-restore-window cpu) 0)
      (rset rd sum))))

(defsparc restore-i (:asm "restorei" rs1 (simm simm13) rd) (:doc "Restore Caller's Window (immediate)")
  (let ((sum (+ (rget rs1) (sparc-op2-i))))
    (when (/= (sparc-restore-window cpu) 0)
      (rset rd sum))))

(defsparc flushw (:asm "flushw") (:doc "Flush Register Windows (v9)")
  (when (/= (sparc-canrestore cpu) 0)
    (setf (sparc-cansave cpu) (min (- +sparc-nwin+ 2) (+ (sparc-cansave cpu) (sparc-canrestore cpu)))
          (sparc-canrestore cpu) 0)))

(defsparc saved (:asm "saved") (:doc "Window Saved (v9 privileged)")
  (setf (sparc-cansave cpu) (logand (+ (sparc-cansave cpu) 1) 7))
  (if (= (sparc-otherwin cpu) 0)
      (setf (sparc-canrestore cpu) (logand (- (sparc-canrestore cpu) 1) 7))
      (setf (sparc-otherwin cpu) (logand (- (sparc-otherwin cpu) 1) 7))))

(defsparc restored (:asm "restored") (:doc "Window Restored (v9 privileged)")
  (setf (sparc-canrestore cpu) (logand (+ (sparc-canrestore cpu) 1) 7))
  (if (= (sparc-otherwin cpu) 0)
      (setf (sparc-cansave cpu) (logand (- (sparc-cansave cpu) 1) 7))
      (setf (sparc-otherwin cpu) (logand (- (sparc-otherwin cpu) 1) 7)))
  (when (< (sparc-cleanwin cpu) (- +sparc-nwin+ 1))
    (setf (sparc-cleanwin cpu) (+ (sparc-cleanwin cpu) 1))))

(defsparc flush-r (:asm "flush" rs1 rs2) (:doc "Flush Instruction Memory (register)")
  (declare (ignore ign rs1 rs2))
  nil)

(defsparc flush-i (:asm "flushi" rs1 (simm simm13)) (:doc "Flush Instruction Memory (immediate)")
  (declare (ignore ign rs1 simm13))
  nil)
