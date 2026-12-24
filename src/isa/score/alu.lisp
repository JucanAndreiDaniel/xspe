;;;; alu.lisp - Sunplus S+core 32-bit integer ALU, bit ops, shifts/rotates, multiply/divide and DSP MAC semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :isa.score)

;;; ---- Basic 32-bit arithmetic & logical (non-.c and .c) --------------------

(defscore add (:doc "Add registers")
  (score-r-write cpu rd (wrap 32 (+ (score-r-read cpu ra) (score-r-read cpu rb)))))

(defscore add-c (:doc "Add registers, update flags")
  (score-r-write cpu rd (score-add-flags cpu (score-r-read cpu ra) (score-r-read cpu rb) 0)))

(defscore add-s (:doc "Saturating signed 32-bit add")
  (let* ((a (score-s32 (score-r-read cpu ra)))
         (b (score-s32 (score-r-read cpu rb)))
         (s (+ a b)))
    (when (or (> s #x7FFFFFFF) (< s #x-80000000))
      (setf (aref (score-cr cpu) 1) (logior (aref (score-cr cpu) 1) 2)))
    (score-r-write cpu rd (score-sat32 s))))

(defscore addc (:doc "Add with carry")
  (score-r-write cpu rd (wrap 32 (+ (score-r-read cpu ra) (score-r-read cpu rb) (score-cond-c cpu)))))

(defscore addc-c (:doc "Add with carry, update flags")
  (score-r-write cpu rd (score-add-flags cpu (score-r-read cpu ra) (score-r-read cpu rb) (score-cond-c cpu))))

(defscore sub (:doc "Subtract registers")
  (score-r-write cpu rd (wrap 32 (- (score-r-read cpu ra) (score-r-read cpu rb)))))

(defscore sub-c (:doc "Subtract registers, update flags")
  (score-r-write cpu rd (score-sub-flags cpu (score-r-read cpu ra) (score-r-read cpu rb) 0)))

(defscore sub-s (:doc "Saturating signed 32-bit subtract")
  (let* ((a (score-s32 (score-r-read cpu ra)))
         (b (score-s32 (score-r-read cpu rb)))
         (d (- a b)))
    (when (or (> d #x7FFFFFFF) (< d #x-80000000))
      (setf (aref (score-cr cpu) 1) (logior (aref (score-cr cpu) 1) 2)))
    (score-r-write cpu rd (score-sat32 d))))

(defscore subc (:doc "Subtract with borrow")
  (let ((bin (- 1 (score-cond-c cpu))))
    (score-r-write cpu rd (wrap 32 (- (score-r-read cpu ra) (score-r-read cpu rb) bin)))))

(defscore subc-c (:doc "Subtract with borrow, update flags")
  (let ((bin (- 1 (score-cond-c cpu))))
    (score-r-write cpu rd (score-sub-flags cpu (score-r-read cpu ra) (score-r-read cpu rb) bin))))

(defscore addi (:doc "Add signed 16-bit immediate to rd")
  (score-r-write cpu rd (wrap 32 (+ (score-r-read cpu rd) (score-sext32 imm16 16)))))

(defscore addi-c (:doc "Add signed 16-bit immediate to rd, update flags")
  (score-r-write cpu rd (score-add-flags cpu (score-r-read cpu rd) (score-sext32 imm16 16) 0)))

(defscore addis (:doc "Add shifted 16-bit immediate (imm16 << 16) to rd")
  (score-r-write cpu rd (wrap 32 (+ (score-r-read cpu rd) (ash imm16 16)))))

(defscore addis-c (:doc "Add shifted 16-bit immediate to rd, update flags")
  (score-r-write cpu rd (score-add-flags cpu (score-r-read cpu rd) (ash imm16 16) 0)))

(defscore addri (:doc "Add ra and signed 14-bit immediate")
  (score-r-write cpu rd (wrap 32 (+ (score-r-read cpu ra) (score-sext32 imm14 14)))))

(defscore addri-c (:doc "Add ra and signed 14-bit immediate, update flags")
  (score-r-write cpu rd (score-add-flags cpu (score-r-read cpu ra) (score-sext32 imm14 14) 0)))

(defscore score-and (:doc "Bitwise AND")
  (score-r-write cpu rd (logand (score-r-read cpu ra) (score-r-read cpu rb))))

(defscore and-c (:doc "Bitwise AND, update N/Z")
  (let ((r (logand (score-r-read cpu ra) (score-r-read cpu rb))))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore andi (:doc "Bitwise AND rd with zero-extended 16-bit immediate")
  (score-r-write cpu rd (logand (score-r-read cpu rd) imm16)))

(defscore andi-c (:doc "Bitwise AND rd with imm16, update N/Z")
  (let ((r (logand (score-r-read cpu rd) imm16)))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore andis (:doc "Bitwise AND rd with imm16 << 16")
  (score-r-write cpu rd (logand (score-r-read cpu rd) (ash imm16 16))))

(defscore andis-c (:doc "Bitwise AND rd with imm16 << 16, update N/Z")
  (let ((r (logand (score-r-read cpu rd) (ash imm16 16))))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore andri (:doc "Bitwise AND ra with 14-bit unsigned immediate")
  (score-r-write cpu rd (logand (score-r-read cpu ra) imm14)))

(defscore andri-c (:doc "Bitwise AND ra with 14-bit immediate, update N/Z")
  (let ((r (logand (score-r-read cpu ra) imm14)))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore score-or (:doc "Bitwise OR")
  (score-r-write cpu rd (logior (score-r-read cpu ra) (score-r-read cpu rb))))

(defscore or-c (:doc "Bitwise OR, update N/Z")
  (let ((r (logior (score-r-read cpu ra) (score-r-read cpu rb))))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore ori (:doc "Bitwise OR rd with 16-bit immediate")
  (score-r-write cpu rd (logior (score-r-read cpu rd) imm16)))

(defscore ori-c (:doc "Bitwise OR rd with 16-bit immediate, update N/Z")
  (let ((r (logior (score-r-read cpu rd) imm16)))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore oris (:doc "Bitwise OR rd with imm16 << 16")
  (score-r-write cpu rd (logior (score-r-read cpu rd) (ash imm16 16))))

(defscore oris-c (:doc "Bitwise OR rd with imm16 << 16, update N/Z")
  (let ((r (logior (score-r-read cpu rd) (ash imm16 16))))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore orri (:doc "Bitwise OR ra with 14-bit immediate")
  (score-r-write cpu rd (logior (score-r-read cpu ra) imm14)))

(defscore orri-c (:doc "Bitwise OR ra with 14-bit immediate, update N/Z")
  (let ((r (logior (score-r-read cpu ra) imm14)))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore xor (:doc "Bitwise XOR")
  (score-r-write cpu rd (logxor (score-r-read cpu ra) (score-r-read cpu rb))))

(defscore xor-c (:doc "Bitwise XOR, update N/Z")
  (let ((r (logxor (score-r-read cpu ra) (score-r-read cpu rb))))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore neg (:doc "Negate rb")
  (score-r-write cpu rd (wrap 32 (- 0 (score-r-read cpu rb)))))

(defscore neg-c (:doc "Negate rb, update flags")
  (score-r-write cpu rd (score-sub-flags cpu 0 (score-r-read cpu rb) 0)))

(defscore score-not (:doc "Bitwise NOT ra")
  (score-r-write cpu rd (logxor (score-r-read cpu ra) #xFFFFFFFF)))

(defscore not-c (:doc "Bitwise NOT ra, update N/Z")
  (let ((r (logxor (score-r-read cpu ra) #xFFFFFFFF)))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore ldi (:doc "Load sign-extended 16-bit immediate")
  (score-r-write cpu rd (score-sext32 imm16 16)))

(defscore ldis (:doc "Load shifted 16-bit immediate (imm16 << 16)")
  (score-r-write cpu rd (ash imm16 16)))

;;; ---- DSP abs / min / max / clz / bitrev / bit ops / extensions ------------

(defscore score-abs (:doc "32-bit signed absolute value")
  (let ((s (score-s32 (score-r-read cpu ra))))
    (score-r-write cpu rd (wrap 32 (if (< s 0) (- s) s)))))

(defscore abs-s (:doc "Saturating 32-bit signed absolute value")
  (let ((v (score-r-read cpu ra)))
    (if (= v #x80000000)
        (progn (setf (aref (score-cr cpu) 1) (logior (aref (score-cr cpu) 1) 2))
               (score-r-write cpu rd #x7FFFFFFF))
        (let ((s (score-s32 v)))
          (score-r-write cpu rd (wrap 32 (if (< s 0) (- s) s)))))))

(defscore score-max (:doc "Signed 32-bit maximum")
  (let ((a (score-r-read cpu ra)) (b (score-r-read cpu rb)))
    (score-r-write cpu rd (if (>= (score-s32 a) (score-s32 b)) a b))))

(defscore score-min (:doc "Signed 32-bit minimum")
  (let ((a (score-r-read cpu ra)) (b (score-r-read cpu rb)))
    (score-r-write cpu rd (if (<= (score-s32 a) (score-s32 b)) a b))))

(defscore clz (:doc "Count leading zeros (Score7)")
  (score-r-write cpu rd (score-clz32 (score-r-read cpu ra))))

(defscore s3-clz (:doc "Count leading zeros (Score3)")
  (score-r-write cpu rd (score-clz32 (score-r-read cpu ra))))

(defscore bitrev (:doc "Bit-reverse low rb bits of ra (FFT bit-reversal)")
  (let* ((a (score-r-read cpu ra))
         (n (logand (score-r-read cpu rb) 31))
         (out 0))
    (declare (type (unsigned-byte 32) a out) (type (unsigned-byte 8) n))
    (if (= n 0)
        (dotimes (i 32)
          (when (logbitp i a) (setq out (logior out (ash 1 (- 31 i))))))
        (progn
          (setq out (logand a (logxor (- (ash 1 n) 1) #xFFFFFFFF)))
          (dotimes (i n)
            (when (logbitp i a) (setq out (logior out (ash 1 (- (- n 1) i))))))))
    (score-r-write cpu rd out)))

(defscore bitclr-c (:doc "Clear bit imm5 in ra, update N/Z")
  (let ((r (logand (score-r-read cpu ra) (logxor (ash 1 imm5) #xFFFFFFFF))))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore bitset-c (:doc "Set bit imm5 in ra, update N/Z")
  (let ((r (logior (score-r-read cpu ra) (ash 1 imm5))))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore bittgl-c (:doc "Toggle bit imm5 in ra, update N/Z")
  (let ((r (logxor (score-r-read cpu ra) (ash 1 imm5))))
    (score-set-nz cpu r)
    (score-r-write cpu rd r)))

(defscore bittst-c (:doc "Test bit imm5 in ra, set Z=1 if bit is 0")
  (let ((bit (if (logbitp imm5 (score-r-read cpu ra)) 1 0)))
    (score-set-nz cpu bit)))

(defscore bitclr (:doc "Clear bit imm5 in ra (Score3)")
  (score-r-write cpu rd (logand (score-r-read cpu ra) (logxor (ash 1 imm5) #xFFFFFFFF))))

(defscore bitset (:doc "Set bit imm5 in ra (Score3)")
  (score-r-write cpu rd (logior (score-r-read cpu ra) (ash 1 imm5))))

(defscore bittgl (:doc "Toggle bit imm5 in ra (Score3)")
  (score-r-write cpu rd (logxor (score-r-read cpu ra) (ash 1 imm5))))

(defscore extsb (:doc "Sign-extend byte")
  (score-r-write cpu rd (score-sext32 (logand (score-r-read cpu ra) #xFF) 8)))

(defscore extsb-c (:doc "Sign-extend byte, update N/Z")
  (let ((r (score-sext32 (logand (score-r-read cpu ra) #xFF) 8)))
    (score-set-nz cpu r) (score-r-write cpu rd r)))

(defscore extsh (:doc "Sign-extend halfword")
  (score-r-write cpu rd (score-sext32 (logand (score-r-read cpu ra) #xFFFF) 16)))

(defscore extsh-c (:doc "Sign-extend halfword, update N/Z")
  (let ((r (score-sext32 (logand (score-r-read cpu ra) #xFFFF) 16)))
    (score-set-nz cpu r) (score-r-write cpu rd r)))

(defscore extzb (:doc "Zero-extend byte")
  (score-r-write cpu rd (logand (score-r-read cpu ra) #xFF)))

(defscore extzb-c (:doc "Zero-extend byte, update N/Z")
  (let ((r (logand (score-r-read cpu ra) #xFF)))
    (score-set-nz cpu r) (score-r-write cpu rd r)))

(defscore extzh (:doc "Zero-extend halfword")
  (score-r-write cpu rd (logand (score-r-read cpu ra) #xFFFF)))

(defscore extzh-c (:doc "Zero-extend halfword, update N/Z")
  (let ((r (logand (score-r-read cpu ra) #xFFFF)))
    (score-set-nz cpu r) (score-r-write cpu rd r)))

;;; ---- Shifts and rotates ---------------------------------------------------

(defsemantics score32 score-do-sll ((a (unsigned-byte 32)) (s (unsigned-byte 8)) (flags-p boolean))
  (let* ((sh (logand s 31))
         (r (wrap 32 (ash a sh)))
         (c (if (= sh 0) (score-cond-c cpu) (if (logbitp (- 32 sh) a) 1 0))))
    (when flags-p (score-set-nzc cpu r c))
    r))

(defsemantics score32 score-do-srl ((a (unsigned-byte 32)) (s (unsigned-byte 8)) (flags-p boolean))
  (let* ((sh (logand s 31))
         (r (ash a (- sh)))
         (c (if (= sh 0) (score-cond-c cpu) (if (logbitp (- sh 1) a) 1 0))))
    (when flags-p (score-set-nzc cpu r c))
    r))

(defsemantics score32 score-do-sra ((a (unsigned-byte 32)) (s (unsigned-byte 8)) (flags-p boolean))
  (let* ((sh (logand s 31))
         (r (wrap 32 (ash (score-s32 a) (- sh))))
         (c (if (= sh 0) (score-cond-c cpu) (if (logbitp (- sh 1) a) 1 0))))
    (when flags-p (score-set-nzc cpu r c))
    r))

;; through carry, C above the word is one of 33 bits that turn
(defsemantics score32 score-do-rol ((a (unsigned-byte 32)) (s (unsigned-byte 8)) (carry-in-p boolean)
                                    (flags-p boolean))
  (let ((sh (logand s 31)) (c (score-cond-c cpu)) (r a))
    (declare (type (unsigned-byte 32) r) (type (unsigned-byte 8) c))
    (if carry-in-p
        (let* ((v (logior (ash c 32) a))
               (w (logior (ash v sh) (ash v (- sh 33)))))
          (setq r (wrap 32 w) c (ldb (byte 1 32) w)))
        (when (/= sh 0)
          (setq c (if (logbitp (- 32 sh) a) 1 0))
          (setq r (wrap 32 (logior (ash a sh) (ash a (- sh 32)))))))
    (when flags-p (score-set-nzc cpu r c))
    r))

(defsemantics score32 score-do-ror ((a (unsigned-byte 32)) (s (unsigned-byte 8)) (carry-in-p boolean)
                                    (flags-p boolean))
  (let ((sh (logand s 31)) (c (score-cond-c cpu)) (r a))
    (declare (type (unsigned-byte 32) r) (type (unsigned-byte 8) c))
    (if carry-in-p
        (let* ((v (logior (ash c 32) a))
               (w (logior (ash v (- sh)) (ash v (- 33 sh)))))
          (setq r (wrap 32 w) c (ldb (byte 1 32) w)))
        (when (/= sh 0)
          (setq c (if (logbitp (- sh 1) a) 1 0))
          (setq r (wrap 32 (logior (ash a (- sh)) (ash a (- 32 sh)))))))
    (when flags-p (score-set-nzc cpu r c))
    r))

(defscore sll     (:doc "Shift left logical")            (score-r-write cpu rd (score-do-sll cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) nil)))
(defscore sll-c   (:doc "Shift left logical, flags")     (score-r-write cpu rd (score-do-sll cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) t)))
(defscore slli    (:doc "Shift left logical imm")        (score-r-write cpu rd (score-do-sll cpu (score-r-read cpu ra) imm5 nil)))
(defscore slli-c  (:doc "Shift left logical imm, flags") (score-r-write cpu rd (score-do-sll cpu (score-r-read cpu ra) imm5 t)))
(defscore srl     (:doc "Shift right logical")           (score-r-write cpu rd (score-do-srl cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) nil)))
(defscore srl-c   (:doc "Shift right logical, flags")    (score-r-write cpu rd (score-do-srl cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) t)))
(defscore srli    (:doc "Shift right logical imm")       (score-r-write cpu rd (score-do-srl cpu (score-r-read cpu ra) imm5 nil)))
(defscore srli-c  (:doc "Shift right logical imm, flags")(score-r-write cpu rd (score-do-srl cpu (score-r-read cpu ra) imm5 t)))
(defscore sra     (:doc "Shift right arith")             (score-r-write cpu rd (score-do-sra cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) nil)))
(defscore sra-c   (:doc "Shift right arith, flags")      (score-r-write cpu rd (score-do-sra cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) t)))
(defscore srai    (:doc "Shift right arith imm")         (score-r-write cpu rd (score-do-sra cpu (score-r-read cpu ra) imm5 nil)))
(defscore srai-c  (:doc "Shift right arith imm, flags")  (score-r-write cpu rd (score-do-sra cpu (score-r-read cpu ra) imm5 t)))
(defscore rol     (:doc "Rotate left")                   (score-r-write cpu rd (score-do-rol cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) nil nil)))
(defscore rol-c   (:doc "Rotate left, flags")            (score-r-write cpu rd (score-do-rol cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) nil t)))
(defscore rolc-c  (:doc "Rotate left through carry")     (score-r-write cpu rd (score-do-rol cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) t t)))
(defscore roli    (:doc "Rotate left imm")               (score-r-write cpu rd (score-do-rol cpu (score-r-read cpu ra) imm5 nil nil)))
(defscore roli-c  (:doc "Rotate left imm, flags")        (score-r-write cpu rd (score-do-rol cpu (score-r-read cpu ra) imm5 nil t)))
(defscore rolic-c (:doc "Rotate left imm through carry") (score-r-write cpu rd (score-do-rol cpu (score-r-read cpu ra) imm5 t t)))
(defscore ror     (:doc "Rotate right")                  (score-r-write cpu rd (score-do-ror cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) nil nil)))
(defscore ror-c   (:doc "Rotate right, flags")           (score-r-write cpu rd (score-do-ror cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) nil t)))
(defscore rorc-c  (:doc "Rotate right through carry")    (score-r-write cpu rd (score-do-ror cpu (score-r-read cpu ra) (logand (score-r-read cpu rb) 31) t t)))
(defscore rori    (:doc "Rotate right imm")              (score-r-write cpu rd (score-do-ror cpu (score-r-read cpu ra) imm5 nil nil)))
(defscore rori-c  (:doc "Rotate right imm, flags")       (score-r-write cpu rd (score-do-ror cpu (score-r-read cpu ra) imm5 nil t)))
(defscore roric-c (:doc "Rotate right imm through carry")(score-r-write cpu rd (score-do-ror cpu (score-r-read cpu ra) imm5 t t)))

(defscore sll-s (:doc "Saturating signed left shift")
  (let* ((a (score-s32 (score-r-read cpu ra)))
         (sh (logand (score-r-read cpu rb) 31))
         (v (ash a sh)))
    (when (or (> v #x7FFFFFFF) (< v #x-80000000))
      (setf (aref (score-cr cpu) 1) (logior (aref (score-cr cpu) 1) 2)))
    (score-r-write cpu rd (score-sat32 v))))

;;; ---- Comparisons and conditional moves ------------------------------------

(defscore cmp-c (:doc "Compare ra and rb, update N/Z/C/V")
  (score-sub-flags cpu (score-r-read cpu ra) (score-r-read cpu rb) 0) nil)

(defscore cmpteq-c (:doc "Compare ra and rb, set T if equal")
  (let ((res (score-sub-flags cpu (score-r-read cpu ra) (score-r-read cpu rb) 0)))
    (score-set-t cpu (if (= res 0) 1 0))))

(defscore cmptmi-c (:doc "Compare ra and rb, set T if negative")
  (let ((res (score-sub-flags cpu (score-r-read cpu ra) (score-r-read cpu rb) 0)))
    (score-set-t cpu (if (logbitp 31 res) 1 0))))

(defscore cmpz-c (:doc "Compare ra with zero")
  (score-sub-flags cpu (score-r-read cpu ra) 0 0) nil)

(defscore cmpzteq-c (:doc "Compare ra with zero, set T if zero")
  (let ((res (score-sub-flags cpu (score-r-read cpu ra) 0 0)))
    (score-set-t cpu (if (= res 0) 1 0))))

(defscore cmpztmi-c (:doc "Compare ra with zero, set T if negative")
  (let ((res (score-sub-flags cpu (score-r-read cpu ra) 0 0)))
    (score-set-t cpu (if (logbitp 31 res) 1 0))))

(defscore cmpi-c (:doc "Compare rd with signed 16-bit immediate")
  (score-sub-flags cpu (score-r-read cpu rd) (score-sext32 imm16 16) 0) nil)

(defmacro def-score-mv (name cc)
  `(defscore ,name (:doc "Conditional move")
     (when (score-cond-p cpu ,cc)
       (score-r-write cpu rd (score-r-read cpu ra)))))

(def-score-mv mvcs  0) (def-score-mv mvcc  1) (def-score-mv mvgtu 2) (def-score-mv mvleu 3)
(def-score-mv mveq  4) (def-score-mv mvne  5) (def-score-mv mvgt  6) (def-score-mv mvle  7)
(def-score-mv mvge  8) (def-score-mv mvlt  9) (def-score-mv mvmi 10) (def-score-mv mvpl 11)
(def-score-mv mvvs 12) (def-score-mv mvvc 13) (def-score-mv mv   15)

;;; ---- Multiply, Divide and Custom-Engine DSP MAC ---------------------------

(defsemantics score32 score-do-mul ((a (unsigned-byte 32)) (b (unsigned-byte 32)) (signed-p boolean) (frac-p boolean))
  (let* ((p (if signed-p
                (wrap 64 (* (score-s32 a) (score-s32 b)))
                (wrap 64 (* a b))))
         (r (if frac-p (wrap 64 (ash p 1)) p)))
    (score-ce-write cpu r)
    r))

(defsemantics score32 score-do-div ((a (unsigned-byte 32)) (b (unsigned-byte 32)) (signed-p boolean))
  (if (= b 0)
      (progn (score-raise cpu 5) 0)
      (if signed-p
          (let* ((sa (score-s32 a)) (sb (score-s32 b))
                 (q (if (and (= a #x80000000) (= b #xFFFFFFFF)) #x80000000 (wrap 32 (truncate sa sb))))
                 (r (if (and (= a #x80000000) (= b #xFFFFFFFF)) 0 (wrap 32 (rem sa sb)))))
            (progn (set-reg cel q)
                   (set-reg ceh r))
            q)
          (let ((q (wrap 32 (truncate a b))) (r (wrap 32 (rem a b))))
            (progn (set-reg cel q)
                   (set-reg ceh r))
            q))))

(defscore mul    (:doc "Signed 32x32->64 multiply into CEH:CEL")          (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) t nil))
(defscore mul-f  (:doc "Signed fractional 32x32->64 multiply into CE")   (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) t t))
(defscore mulu   (:doc "Unsigned 32x32->64 multiply into CEH:CEL")       (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) nil nil))
(defscore div    (:doc "Signed 32/32 divide -> CEL=quot, CEH=rem")       (score-do-div cpu (score-r-read cpu ra) (score-r-read cpu rb) t))
(defscore divu   (:doc "Unsigned 32/32 divide -> CEL=quot, CEH=rem")     (score-do-div cpu (score-r-read cpu ra) (score-r-read cpu rb) nil))

;; Score3 direct-result multiply / divide (mulr*, mulur*, divr*, divur*)
(defscore mulr-l  (:doc "Signed mul -> rd=lo")          (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) t nil)   (score-r-write cpu rd (score-cel cpu)))
(defscore mulr-h  (:doc "Signed mul -> rd=hi")          (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) t nil)   (score-r-write cpu rd (score-ceh cpu)))
(defscore mulr    (:doc "Signed mul -> rd=lo, CE")      (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) t nil)   (score-r-write cpu rd (score-cel cpu)))
(defscore mulr-lf (:doc "Fractional mul -> rd=lo")      (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) t t)     (score-r-write cpu rd (score-cel cpu)))
(defscore mulr-hf (:doc "Fractional mul -> rd=hi")      (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) t t)     (score-r-write cpu rd (score-ceh cpu)))
(defscore mulr-f  (:doc "Fractional mul -> rd=hi, CE")  (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) t t)     (score-r-write cpu rd (score-ceh cpu)))
(defscore mulur-l (:doc "Unsigned mul -> rd=lo")        (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) nil nil) (score-r-write cpu rd (score-cel cpu)))
(defscore mulur-h (:doc "Unsigned mul -> rd=hi")        (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) nil nil) (score-r-write cpu rd (score-ceh cpu)))
(defscore mulur   (:doc "Unsigned mul -> rd=lo, CE")    (score-do-mul cpu (score-r-read cpu ra) (score-r-read cpu rb) nil nil) (score-r-write cpu rd (score-cel cpu)))
(defscore divr-q  (:doc "Signed div -> rd=quot")        (score-do-div cpu (score-r-read cpu ra) (score-r-read cpu rb) t)       (score-r-write cpu rd (score-cel cpu)))
(defscore divr-r  (:doc "Signed div -> rd=rem")         (score-do-div cpu (score-r-read cpu ra) (score-r-read cpu rb) t)       (score-r-write cpu rd (score-ceh cpu)))
(defscore divr    (:doc "Signed div -> rd=quot, CE")    (score-do-div cpu (score-r-read cpu ra) (score-r-read cpu rb) t)       (score-r-write cpu rd (score-cel cpu)))
(defscore divur-q (:doc "Unsigned div -> rd=quot")      (score-do-div cpu (score-r-read cpu ra) (score-r-read cpu rb) nil)     (score-r-write cpu rd (score-cel cpu)))
(defscore divur-r (:doc "Unsigned div -> rd=rem")       (score-do-div cpu (score-r-read cpu ra) (score-r-read cpu rb) nil)     (score-r-write cpu rd (score-ceh cpu)))
(defscore divur   (:doc "Unsigned div -> rd=quot, CE")  (score-do-div cpu (score-r-read cpu ra) (score-r-read cpu rb) nil)     (score-r-write cpu rd (score-cel cpu)))

;; 32-bit DSP MAC family (mad/msb/maz/msz x full/lo16/hi16 x unsigned/frac/sat)
(defsemantics score32 score-dsp-mac ((a (unsigned-byte 32)) (b (unsigned-byte 32)) (mode (unsigned-byte 8)))
  "mode bits: 0=sub, 1=zero-acc, 2=unsigned, 3=frac, 4=sat, 5=lo16, 6=hi16."
  (let* ((sub-p  (logbitp 0 mode))
         (zero-p (logbitp 1 mode))
         (uns-p  (logbitp 2 mode))
         (frac-p (logbitp 3 mode))
         (sat-p  (logbitp 4 mode))
         (lo16-p (logbitp 5 mode))
         (hi16-p (logbitp 6 mode))
         (av (cond (lo16-p (score-s16 a))
                   (hi16-p (score-s16 (ash a -16)))
                   (uns-p  a)
                   (t      (score-s32 a))))
         (bv (cond (lo16-p (score-s16 b))
                   (hi16-p (score-s16 (ash b -16)))
                   (uns-p  b)
                   (t      (score-s32 b))))
         (p0 (wrap 64 (* av bv)))
         (p  (if frac-p (wrap 64 (ash p0 1)) p0)))
    (if (and sat-p (not zero-p))
        (score-ce-accum-sat cpu p sub-p)
        (score-ce-accum cpu p sub-p zero-p))))

(defscore mad     (:doc "Signed 32x32 MAC")                  (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x00))
(defscore madu    (:doc "Unsigned 32x32 MAC")                (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x04))
(defscore mad-f   (:doc "Fractional 32x32 MAC")              (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x08))
(defscore msb     (:doc "Signed 32x32 MSUB")                 (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x01))
(defscore msbu    (:doc "Unsigned 32x32 MSUB")               (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x05))
(defscore msb-f   (:doc "Fractional 32x32 MSUB")             (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x09))
(defscore mazl    (:doc "16x16 low mul-zero-acc")            (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x22))
(defscore mazl-f  (:doc "16x16 low fractional mul-zero-acc") (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x2A))
(defscore madl    (:doc "16x16 low MAC")                     (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x20))
(defscore madl-fs (:doc "16x16 low frac saturating MAC")     (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x38))
(defscore mazh    (:doc "16x16 high mul-zero-acc")           (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x42))
(defscore mazh-f  (:doc "16x16 high fractional mul-zero-acc")(score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x4A))
(defscore madh    (:doc "16x16 high MAC")                    (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x40))
(defscore madh-fs (:doc "16x16 high frac saturating MAC")    (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x58))
(defscore mszl    (:doc "16x16 low neg mul-zero-acc")        (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x23))
(defscore mszl-f  (:doc "16x16 low frac neg mul-zero-acc")   (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x2B))
(defscore msbl    (:doc "16x16 low MSUB")                    (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x21))
(defscore msbl-fs (:doc "16x16 low frac saturating MSUB")    (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x39))
(defscore mszh    (:doc "16x16 high neg mul-zero-acc")       (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x43))
(defscore mszh-f  (:doc "16x16 high frac neg mul-zero-acc")  (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x4B))
(defscore msbh    (:doc "16x16 high MSUB")                   (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x41))
(defscore msbh-fs (:doc "16x16 high frac saturating MSUB")   (score-dsp-mac cpu (score-r-read cpu ra) (score-r-read cpu rb) #x59))
