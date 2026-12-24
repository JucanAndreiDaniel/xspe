;;;; alu.lisp - Axis CRIS v10 / v32 arithmetic, logic, shift, multiply and bit semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Semantics follow [CRISV32PRM] and GNU binutils' cpu/cris.cpu [BINUTILS].

(in-package :isa.cris)

(defsemantics cris cris-mem-dst-reg ((r1 (unsigned-byte 8)) (r2 (unsigned-byte 8)) (inc (unsigned-byte 8)))
  "Destination register for 2-op / v10 3-op prefixed ALU memory instructions."
  (if (and (/= (cris-prefix-active cpu) 0) (= inc 0)) r1 r2))

(defun cris-ext-z (z val signedp)
  "Extend byte (z=0) or word (z=1) VAL to 32-bit unsigned (signed or unsigned)."
  (declare (type (unsigned-byte 8) z) (type (unsigned-byte 32) val))
  (if signedp
      (wrap 32 (if (= z 0) (sext 8 val) (sext 16 val)))
      (if (= z 0) (logand val #xFF) (logand val #xFFFF))))

(defun cris-rev8 (b)
  "Reverse the 8 bits of byte B."
  (declare (type (unsigned-byte 8) b))
  (let ((x b))
    (setq x (logior (ash (logand x #x0F) 4) (ash (logand x #xF0) -4)))
    (setq x (logior (ash (logand x #x33) 2) (ash (logand x #xCC) -2)))
    (logior (ash (logand x #x55) 1) (ash (logand x #xAA) -1))))

(defun cris-swap-val (sw v)
  "Apply CRIS SWAP option SW (bits N=8, W=4, B=2, R=1) to 32-bit V."
  (declare (type (unsigned-byte 8) sw) (type (unsigned-byte 32) v))
  (let ((x v))
    (when (/= (logand sw 8) 0)
      (setq x (wrap 32 (lognot x))))
    (when (/= (logand sw 4) 0)
      (setq x (logior (ash (logand x #xFFFF) 16) (ash x -16))))
    (when (/= (logand sw 2) 0)
      (setq x (logior (ash (logand x #x00FF00FF) 8)
                      (logand (ash x -8) #x00FF00FF))))
    (when (/= (logand sw 1) 0)
      (setq x (logior (cris-rev8 (bit-field x 0 8))
                      (ash (cris-rev8 (bit-field x 8 8)) 8)
                      (ash (cris-rev8 (bit-field x 16 8)) 16)
                      (ash (cris-rev8 (bit-field x 24 8)) 24))))
    x))

;;; ---- add / sub / cmp / neg / abs ------------------------------------------

(defcris add-r (:asm "add-r" m r1 r2) (:doc "Add register to register (byte/word/dword)")
  (if (= m 3) (raise :illegal)
      (cris-gpr-write-sized cpu r2 m (cris-do-add cpu m (cris-gpr-read cpu r2) (cris-gpr-read cpu r1)))))

(defcris add-m (:asm "add-m" m i r1 r2) (:doc "Add memory/immediate to register")
  (if (= m 3) (raise :illegal)
      (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
             (rhs (cris-read-src-op cpu r1 i (cris-size-bytes m)))
             (res (cris-do-add cpu m (cris-gpr-read cpu r2) rhs)))
        (cris-gpr-write-sized cpu dst m res))))

(defcris addq (:asm "addq" imm6 r2) (:doc "Add 6-bit unsigned quick immediate")
  (cris-gpr-write cpu r2 (cris-do-add cpu 2 (cris-gpr-read cpu r2) imm6)))

(defcris adds-r (:asm "adds-r" z r1 r2) (:doc "Add sign-extended byte/word register to dword register")
  (cris-gpr-write cpu r2 (cris-do-add cpu 2 (cris-gpr-read cpu r2) (cris-ext-z z (cris-gpr-read cpu r1) t))))

(defcris adds-m (:asm "adds-m" z i r1 r2) (:doc "Add sign-extended byte/word memory/immediate to dword register")
  (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
         (rhs (cris-ext-z z (cris-read-src-op cpu r1 i (if (= z 0) 1 2)) t))
         (res (cris-do-add cpu 2 (cris-gpr-read cpu r2) rhs)))
    (cris-gpr-write cpu dst res)))

(defcris addu-r (:asm "addu-r" z r1 r2) (:doc "Add zero-extended byte/word register to dword register")
  (cris-gpr-write cpu r2 (cris-do-add cpu 2 (cris-gpr-read cpu r2) (cris-ext-z z (cris-gpr-read cpu r1) nil))))

(defcris addu-m (:asm "addu-m" z i r1 r2) (:doc "Add zero-extended byte/word memory/immediate to dword register")
  (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
         (rhs (cris-ext-z z (cris-read-src-op cpu r1 i (if (= z 0) 1 2)) nil))
         (res (cris-do-add cpu 2 (cris-gpr-read cpu r2) rhs)))
    (cris-gpr-write cpu dst res)))

(defcris addc-r (:asm "addc-r" r1 r2) (:doc "Add with carry register to register (v32)")
  (cris-set-flag cpu 4 1) ; equivalent to ax + add.d
  (cris-gpr-write cpu r2 (cris-do-add cpu 2 (cris-gpr-read cpu r2) (cris-gpr-read cpu r1))))

(defcris addc-m (:asm "addc-m" i r1 r2) (:doc "Add with carry memory/immediate to register (v32)")
  (let ((rhs (cris-read-src-op cpu r1 i 4)))
    (cris-set-flag cpu 4 1)
    (cris-gpr-write cpu r2 (cris-do-add cpu 2 (cris-gpr-read cpu r2) rhs))))

(defcris addi (:asm "addi" m r2 r1) (:doc "Add scaled index: r1 += r2 << m (v10 0x050F is NOP)")
  (if (= m 3) (raise :illegal)
      (progn
        (feature-case
          (:crisv10
           ;; On v10, 0x050F (m=0, r2=0, r1=15=PC) is architectural NOP
           (unless (and (= m 0) (= r2 0) (= r1 15))
             (cris-gpr-write cpu r1 (wrap 32 (+ (cris-gpr-read cpu r1) (ash (cris-gpr-read cpu r2) m))))))
          (t
           (cris-gpr-write cpu r1 (wrap 32 (+ (cris-gpr-read cpu r1) (ash (cris-gpr-read cpu r2) m))))))
        (cris-reset-xp cpu))))

(defcris addi-acr (:asm "addi-acr" m r2 r1) (:doc "Add scaled index into ACR: r15 = r1 + (r2 << m) (v32)")
  (if (= m 3) (raise :illegal)
      (progn
        (cris-gpr-write cpu 15 (wrap 32 (+ (cris-gpr-read cpu r1) (ash (cris-gpr-read cpu r2) m))))
        (cris-reset-xp cpu))))

(defcris addoq (:asm "addoq" (simm8 imm8) r2) (:doc "Add signed 8-bit offset into ACR: r15 = r2 + sext8(imm8) (v32)")
  (cris-gpr-write cpu 15 (wrap 32 (+ (cris-gpr-read cpu r2) (sext 8 imm8))))
  (cris-reset-xp cpu))

(defcris addo-m (:asm "addo-m" m i r1 r2) (:doc "Add signed memory/immediate offset into ACR (v32)")
  (if (= m 3) (raise :illegal)
      (let* ((raw (cris-read-src-op cpu r1 i (cris-size-bytes m)))
             (off (case m (0 (sext 8 raw)) (1 (sext 16 raw)) (t (sext 32 raw)))))
        (cris-gpr-write cpu 15 (wrap 32 (+ (cris-gpr-read cpu r2) off)))
        (cris-reset-xp cpu))))

(defcris sub-r (:asm "sub-r" m r1 r2) (:doc "Subtract register from register")
  (if (= m 3) (raise :illegal)
      (cris-gpr-write-sized cpu r2 m (cris-do-sub cpu m (cris-gpr-read cpu r2) (cris-gpr-read cpu r1)))))

(defcris sub-m (:asm "sub-m" m i r1 r2) (:doc "Subtract memory/immediate from register")
  (if (= m 3) (raise :illegal)
      (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
             (rhs (cris-read-src-op cpu r1 i (cris-size-bytes m)))
             (res (cris-do-sub cpu m (cris-gpr-read cpu r2) rhs)))
        (cris-gpr-write-sized cpu dst m res))))

(defcris subq (:asm "subq" imm6 r2) (:doc "Subtract 6-bit unsigned quick immediate")
  (cris-gpr-write cpu r2 (cris-do-sub cpu 2 (cris-gpr-read cpu r2) imm6)))

(defcris subs-r (:asm "subs-r" z r1 r2) (:doc "Subtract sign-extended byte/word register")
  (cris-gpr-write cpu r2 (cris-do-sub cpu 2 (cris-gpr-read cpu r2) (cris-ext-z z (cris-gpr-read cpu r1) t))))

(defcris subs-m (:asm "subs-m" z i r1 r2) (:doc "Subtract sign-extended byte/word memory/immediate")
  (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
         (rhs (cris-ext-z z (cris-read-src-op cpu r1 i (if (= z 0) 1 2)) t))
         (res (cris-do-sub cpu 2 (cris-gpr-read cpu r2) rhs)))
    (cris-gpr-write cpu dst res)))

(defcris subu-r (:asm "subu-r" z r1 r2) (:doc "Subtract zero-extended byte/word register")
  (cris-gpr-write cpu r2 (cris-do-sub cpu 2 (cris-gpr-read cpu r2) (cris-ext-z z (cris-gpr-read cpu r1) nil))))

(defcris subu-m (:asm "subu-m" z i r1 r2) (:doc "Subtract zero-extended byte/word memory/immediate")
  (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
         (rhs (cris-ext-z z (cris-read-src-op cpu r1 i (if (= z 0) 1 2)) nil))
         (res (cris-do-sub cpu 2 (cris-gpr-read cpu r2) rhs)))
    (cris-gpr-write cpu dst res)))

(defcris neg (:asm "neg" m r1 r2) (:doc "Negate register (0 - r1 [- C if X=1])")
  (if (= m 3) (raise :illegal)
      (cris-gpr-write-sized cpu r2 m (cris-do-sub cpu m 0 (cris-gpr-read cpu r1)))))

(defcris abs (:asm "abs" r1 r2) (:doc "Absolute value of signed 32-bit register")
  (let* ((s (sext 32 (cris-gpr-read cpu r1)))
         (r (wrap 32 (if (< s 0) (- s) s))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

(defcris cmp-r (:asm "cmp-r" m r1 r2) (:doc "Compare registers (r2 - r1)")
  (if (= m 3) (raise :illegal)
      (cris-do-sub cpu m (cris-gpr-read cpu r2) (cris-gpr-read cpu r1))))

(defcris cmp-m (:asm "cmp-m" m i r1 r2) (:doc "Compare register with memory/immediate")
  (if (= m 3) (raise :illegal)
      (let ((rhs (cris-read-src-op cpu r1 i (cris-size-bytes m))))
        (cris-do-sub cpu m (cris-gpr-read cpu r2) rhs))))

(defcris cmpq (:asm "cmpq" (simm6 imm6) r2) (:doc "Compare register with 6-bit signed immediate")
  (cris-do-sub cpu 2 (cris-gpr-read cpu r2) (wrap 32 (sext 6 imm6))))

(defcris cmps-m (:asm "cmps-m" z i r1 r2) (:doc "Compare register with sign-extended byte/word memory/immediate")
  (let ((rhs (cris-ext-z z (cris-read-src-op cpu r1 i (if (= z 0) 1 2)) t)))
    (cris-do-sub cpu 2 (cris-gpr-read cpu r2) rhs)))

(defcris cmpu-m (:asm "cmpu-m" z i r1 r2) (:doc "Compare register with zero-extended byte/word memory/immediate")
  (let ((rhs (cris-ext-z z (cris-read-src-op cpu r1 i (if (= z 0) 1 2)) nil)))
    (cris-do-sub cpu 2 (cris-gpr-read cpu r2) rhs)))

;;; ---- logical, swap, bit-test, leading zeros, bound ------------------------

(defcris and-r (:asm "and-r" m r1 r2) (:doc "Bitwise AND register to register")
  (if (= m 3) (raise :illegal)
      (let ((r (logand (cris-gpr-read cpu r2) (cris-gpr-read cpu r1))))
        (cris-gpr-write-sized cpu r2 m r)
        (cris-set-move-flags cpu m r))))

(defcris and-m (:asm "and-m" m i r1 r2) (:doc "Bitwise AND memory/immediate to register")
  (if (= m 3) (raise :illegal)
      (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
             (rhs (cris-read-src-op cpu r1 i (cris-size-bytes m)))
             (r (logand (cris-gpr-read cpu r2) rhs)))
        (cris-gpr-write-sized cpu dst m r)
        (cris-set-move-flags cpu m r))))

(defcris andq (:asm "andq" (simm6 imm6) r2) (:doc "Bitwise AND 6-bit signed quick immediate")
  (let ((r (logand (cris-gpr-read cpu r2) (wrap 32 (sext 6 imm6)))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

(defcris or-r (:asm "or-r" m r1 r2) (:doc "Bitwise OR register to register")
  (if (= m 3) (raise :illegal)
      (let ((r (logior (cris-gpr-read cpu r2) (cris-gpr-read cpu r1))))
        (cris-gpr-write-sized cpu r2 m r)
        (cris-set-move-flags cpu m r))))

(defcris or-m (:asm "or-m" m i r1 r2) (:doc "Bitwise OR memory/immediate to register")
  (if (= m 3) (raise :illegal)
      (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
             (rhs (cris-read-src-op cpu r1 i (cris-size-bytes m)))
             (r (logior (cris-gpr-read cpu r2) rhs)))
        (cris-gpr-write-sized cpu dst m r)
        (cris-set-move-flags cpu m r))))

(defcris orq (:asm "orq" (simm6 imm6) r2) (:doc "Bitwise OR 6-bit signed quick immediate")
  (let ((r (logior (cris-gpr-read cpu r2) (wrap 32 (sext 6 imm6)))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

(defcris xor (:asm "xor" r1 r2) (:doc "Bitwise XOR register to register")
  (let ((r (logxor (cris-gpr-read cpu r2) (cris-gpr-read cpu r1))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

(defcris swap (:asm "swap" sw r1) (:doc "Bit/byte/word swap and bitwise invert (not/swap*)")
  (let ((r (cris-swap-val sw (cris-gpr-read cpu r1))))
    (cris-gpr-write cpu r1 r)
    (cris-set-move-flags cpu 2 r)))

(defcris btst (:asm "btst" r1 r2) (:doc "Bit test by register bit index (shifts bit into N, low bits into Z)")
  (let* ((cnt (- 31 (logand (cris-gpr-read cpu r1) 31)))
         (r (wrap 32 (ash (cris-gpr-read cpu r2) cnt))))
    (cris-set-move-flags cpu 2 r)))

(defcris btstq (:asm "btstq" imm5 r2) (:doc "Bit test by 5-bit immediate bit index")
  (let ((r (wrap 32 (ash (cris-gpr-read cpu r2) (- 31 imm5)))))
    (cris-set-move-flags cpu 2 r)))

(defcris lz (:asm "lz" r1 r2) (:doc "Count leading zeros")
  (let ((r (clz 32 (cris-gpr-read cpu r1))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

(defcris bound-r (:asm "bound-r" m r1 r2) (:doc "Unsigned minimum bound: r2 = min_u(r2, zext_m(r1))")
  (if (= m 3) (raise :illegal)
      (let* ((b (case m (0 (logand (cris-gpr-read cpu r1) #xFF))
                        (1 (logand (cris-gpr-read cpu r1) #xFFFF))
                        (t (cris-gpr-read cpu r1))))
             (a (cris-gpr-read cpu r2))
             (r (if (< b a) b a)))
        (cris-gpr-write cpu r2 r)
        (cris-set-move-flags cpu 2 r))))

(defcris bound-m (:asm "bound-m" m i r1 r2) (:doc "Unsigned minimum bound from memory/immediate (v10)")
  (if (= m 3) (raise :illegal)
      (let* ((dst (cris-mem-dst-reg cpu r1 r2 i))
             (b (cris-read-src-op cpu r1 i (cris-size-bytes m)))
             (a (cris-gpr-read cpu r2))
             (r (if (< b a) b a)))
        (cris-gpr-write cpu dst r)
        (cris-set-move-flags cpu 2 r))))

(defcris bound-c (:asm "bound-c" m r2) (:doc "Unsigned minimum bound from inline immediate (v32)")
  (if (= m 3) (raise :illegal)
      (let* ((b (cris-read-src-op cpu 15 1 (cris-size-bytes m)))
             (a (cris-gpr-read cpu r2))
             (r (if (< b a) b a)))
        (cris-gpr-write cpu r2 r)
        (cris-set-move-flags cpu 2 r))))

;;; ---- shifts ---------------------------------------------------------------

(defcris lsl (:asm "lsl" m r1 r2) (:doc "Logical shift left by register count (0..63, >=32 yields 0)")
  (if (= m 3) (raise :illegal)
      (let* ((cnt (logand (cris-gpr-read cpu r1) 63))
             (v (cris-gpr-read cpu r2))
             (r (if (>= cnt 32) 0 (wrap 32 (ash v cnt)))))
        (cris-gpr-write-sized cpu r2 m r)
        (cris-set-move-flags cpu m r))))

(defcris lslq (:asm "lslq" imm5 r2) (:doc "Logical shift left by 5-bit immediate")
  (let ((r (wrap 32 (ash (cris-gpr-read cpu r2) imm5))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

(defcris lsr (:asm "lsr" m r1 r2) (:doc "Logical shift right by register count (0..63, >=32 yields 0)")
  (if (= m 3) (raise :illegal)
      (let* ((cnt (logand (cris-gpr-read cpu r1) 63))
             (nbits (case m (0 8) (1 16) (t 32)))
             (v (ldb (byte nbits 0) (cris-gpr-read cpu r2)))
             (r (if (>= cnt 32) 0 (ash v (- cnt)))))
        (cris-gpr-write-sized cpu r2 m r)
        (cris-set-move-flags cpu m r))))

(defcris lsrq (:asm "lsrq" imm5 r2) (:doc "Logical shift right by 5-bit immediate")
  (let ((r (ash (cris-gpr-read cpu r2) (- imm5))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

(defcris asr (:asm "asr" m r1 r2) (:doc "Arithmetic shift right by register count (>=32 saturates to 31)")
  (if (= m 3) (raise :illegal)
      (let* ((cnt1 (cris-gpr-read cpu r1))
             (cnt (if (/= (logand cnt1 32) 0) 31 (logand cnt1 31)))
             (v (cris-gpr-read cpu r2))
             (sv (case m (0 (sext 8 v)) (1 (sext 16 v)) (t (sext 32 v))))
             (r (wrap 32 (ash sv (- cnt)))))
        (cris-gpr-write-sized cpu r2 m r)
        (cris-set-move-flags cpu m r))))

(defcris asrq (:asm "asrq" imm5 r2) (:doc "Arithmetic shift right by 5-bit immediate")
  (let ((r (wrap 32 (ash (sext 32 (cris-gpr-read cpu r2)) (- imm5)))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

;;; ---- multiply, multiply-carry-propagate, multiply/divide steps ------------

(defcris muls (:asm "muls" m r1 r2) (:doc "Signed multiply into r2 (low 32) and MOF p7 (high 32)")
  (if (= m 3) (raise :illegal)
      (let* ((a (cris-gpr-read cpu r2))
             (b (cris-gpr-read cpu r1))
             (sa (the (signed-byte 64) (case m (0 (sext 8 a)) (1 (sext 16 a)) (t (sext 32 a)))))
             (sb (the (signed-byte 64) (case m (0 (sext 8 b)) (1 (sext 16 b)) (t (sext 32 b)))))
             (prod (* sa sb))
             (lo (wrap 32 prod))
             (hi (wrap 32 (ash prod -32)))
             (ov (b2i (/= (the (signed-byte 64) (sext 32 lo)) prod))))
        (cris-gpr-write cpu r2 lo)
        (cris-preg-write cpu 7 hi)
        (cris-set-nzvc cpu (bit-at lo 31) (b2i (= prod 0)) ov 0))))

(defcris mulu (:asm "mulu" m r1 r2) (:doc "Unsigned multiply into r2 (low 32) and MOF p7 (high 32)")
  (if (= m 3) (raise :illegal)
      (let* ((a (cris-gpr-read cpu r2))
             (b (cris-gpr-read cpu r1))
             (ua (the (unsigned-byte 64) (case m (0 (logand a #xFF)) (1 (logand a #xFFFF)) (t a))))
             (ub (the (unsigned-byte 64) (case m (0 (logand b #xFF)) (1 (logand b #xFFFF)) (t b))))
             (prod (* ua ub))
             (lo (wrap 32 prod))
             (hi (wrap 32 (ash prod -32))))
        (cris-gpr-write cpu r2 lo)
        (cris-preg-write cpu 7 hi)
        (cris-set-nzvc cpu (bit-at lo 31) (b2i (= prod 0)) (b2i (/= hi 0)) 0))))

(defcris mcp (:asm "mcp" p r1) (:doc "Multiply carry propagation: r1 += p + R, updating R (v32)")
  (let* ((a (cris-gpr-read cpu r1))
         (b (cris-preg-read cpu p))
         (rin (cris-flag cpu 8))
         (r (wrap 32 (+ a b rin)))
         (cout (carry-out 32 a b rin))
         (v (add-overflow 32 a b rin))
         (n (bit-at r 31))
         (z (b2i (= r 0))))
    (cris-gpr-write cpu r1 r)
    (cris-set-flag cpu 8 cout)
    (cris-set-nzvc cpu n z v (cris-flag cpu 0))))

(defcris mstep (:asm "mstep" r1 r2) (:doc "Multiply step: r2 = (r2 << 1) + (N ? r1 : 0) (v10)")
  (let* ((a (cris-gpr-read cpu r2))
         (b (cris-gpr-read cpu r1))
         (r (wrap 32 (+ (ash a 1) (if (/= (cris-flag cpu 3) 0) b 0)))))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))

(defcris dstep (:asm "dstep" r1 r2) (:doc "Unsigned non-restoring division step: r2 = (r2<<1 >= r1) ? (r2<<1 - r1) : r2<<1")
  (let* ((s (cris-gpr-read cpu r1))
         (sh (wrap 32 (ash (cris-gpr-read cpu r2) 1)))
         (r (if (>= sh s) (wrap 32 (- sh s)) sh)))
    (cris-gpr-write cpu r2 r)
    (cris-set-move-flags cpu 2 r)))
