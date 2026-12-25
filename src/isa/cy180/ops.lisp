;;;; ops.lisp - CDC Cyber 180 Virtual State 16-bit and 32-bit instruction encodings and semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Instruction formats ([C180VS]):
;;;;   16-bit (2-byte, opcodes 0x00..0x7F):  OP:8 j:4 k:4  (placed in upper 16 bits of 32-bit word)
;;;;   32-bit (4-byte, opcodes 0x80..0xFF):  OP:8 j:4 k:4 d:16
;;;; Big-endian byte order, 16-bit halfword aligned.

(in-package :isa.cy180)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *cy180-lens* (make-hash-table :test 'eq)
    "instruction name -> byte length (2 or 4)")

  (defun cy180-insn-len (name)
    (or (gethash name *cy180-lens*) 2))

  (defun cy180-op-bits (op)
    (format nil "~8,'0B" op)))

(defmacro defc180-16 (name op &rest options-and-body)
  (let ((enc (concatenate 'string (cy180-op-bits op) " j:4 k:4 ----------------")))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ',name *cy180-lens*) 2))
       (definsn cy180 ,name ,enc ,@options-and-body))))

(defmacro defc180-32 (name op &rest options-and-body)
  (let ((enc (concatenate 'string (cy180-op-bits op) " j:4 k:4 d:16")))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ',name *cy180-lens*) 4))
       (definsn cy180 ,name ,enc ,@options-and-body))))

;;; ============================================================================
;;; 16-bit (2-byte) Virtual State Instructions (opcodes 0x00..0x7F)
;;; ============================================================================

;;; ---- Control, Moves & Short Immediates (0x00..0x07) -----------------------

(defc180-16 nop #x00
  (:asm "nop") (:doc "No Operation")
  nil)

(defc180-16 halt #x01
  (:asm "halt") (:doc "Halt Processor (privileged in system mode)")
  (if (and (/= (cy180-sys-mode cpu) 0) (= (cy180-mon cpu) 0))
      (raise :priv)
      (raise :halt)))

(defc180-16 cpx #x02
  (:asm "cpx" j k) (:doc "Copy 64-bit Data Register (Xj <- Xk)")
  (let ((v (reg x k)))
    (set-reg x j v)
    (cy180-set-zn cpu v)))

(defc180-16 cpa #x03
  (:asm "cpa" j k) (:doc "Copy 48-bit Address Register (Aj <- Ak)")
  (set-reg a j (wrap 48 (reg a k))))

(defc180-16 cpxa #x04
  (:asm "cpxa" j k) (:doc "Copy 48-bit Address Register to X (Xj <- zext48(Ak))")
  (let ((v (wrap 48 (reg a k))))
    (set-reg x j v)
    (cy180-set-zn cpu v)))

(defc180-16 cpax #x05
  (:asm "cpax" j k) (:doc "Copy Low 48 Bits of X to A (Aj <- wrap48(Xk))")
  (set-reg a j (wrap 48 (reg x k))))

(defc180-16 entp #x06
  (:asm "entp" j k) (:doc "Enter Positive 4-bit Immediate (Xj <- k)")
  (set-reg x j k)
  (cy180-set-zn cpu k))

(defc180-16 entn #x07
  (:asm "entn" j k) (:doc "Enter Negative 4-bit Immediate (Xj <- wrap64(-k))")
  (let ((v (wrap 64 (- k))))
    (set-reg x j v)
    (cy180-set-zn cpu v)))

;;; ---- 64-bit Integer & Address Arithmetic (0x08..0x0F) ---------------------

(defc180-16 addx #x08
  (:asm "addx" j k) (:doc "64-bit Integer Add (Xj <- Xj + Xk)")
  (let* ((a (reg x j)) (b (reg x k))
         (r (wrap 64 (+ a b)))
         (cy (carry-out 64 a b))
         (ov (add-overflow 64 a b)))
    (set-reg x j r)
    (cy180-set-zncv cpu r cy ov)))

(defc180-16 subx #x09
  (:asm "subx" j k) (:doc "64-bit Integer Subtract (Xj <- Xj - Xk)")
  (let* ((a (reg x j)) (b (reg x k))
         (r (wrap 64 (- a b)))
         (cy (b2i (< a b)))
         (ov (sub-overflow 64 a b)))
    (set-reg x j r)
    (cy180-set-zncv cpu r cy ov)))

(defc180-16 mulx #x0A
  (:asm "mulx" j k) (:doc "64-bit Signed Integer Multiply (Xj <- Xj * Xk)")
  (let ((r (wrap 64 (* (sext 64 (reg x j)) (sext 64 (reg x k))))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 divx #x0B
  (:asm "divx" j k) (:doc "64-bit Signed Integer Divide (Xj <- Xj / Xk)")
  (let ((a (reg x j)) (b (reg x k)))
    (cond ((= b 0) (raise :div-zero))
          ((and (= a #x8000000000000000) (= b #xFFFFFFFFFFFFFFFF))
           (set-reg x j #x8000000000000000)
           (cy180-set-zncv cpu #x8000000000000000 0 1))
          (t
           (let ((r (wrap 64 (truncate (sext 64 a) (sext 64 b)))))
             (set-reg x j r)
             (cy180-set-zn cpu r))))))

(defc180-16 remx #x0C
  (:asm "remx" j k) (:doc "64-bit Signed Integer Remainder (Xj <- rem(Xj, Xk))")
  (let ((a (reg x j)) (b (reg x k)))
    (cond ((= b 0) (raise :div-zero))
          ((and (= a #x8000000000000000) (= b #xFFFFFFFFFFFFFFFF))
           (set-reg x j 0)
           (cy180-set-zn cpu 0))
          (t
           (let ((r (wrap 64 (rem (sext 64 a) (sext 64 b)))))
             (set-reg x j r)
             (cy180-set-zn cpu r))))))

(defc180-16 negx #x0D
  (:asm "negx" j k) (:doc "64-bit Integer Negate (Xj <- -Xk)")
  (let* ((b (reg x k))
         (r (wrap 64 (- b)))
         (cy (b2i (/= b 0)))
         (ov (b2i (= b #x8000000000000000))))
    (set-reg x j r)
    (cy180-set-zncv cpu r cy ov)))

(defc180-16 adda #x0E
  (:asm "adda" j k) (:doc "Add Signed Byte Offset Xk to PVA Aj (segment-local wrap)")
  (set-reg a j (cy180-pva-add (reg a j) (sext 64 (reg x k)))))

(defc180-16 suba #x0F
  (:asm "suba" j k) (:doc "Subtract PVA Offsets (Xj <- sext32(off(Aj) - off(Ak)))")
  (let* ((oa (cy180-pva-off (reg a j)))
         (ob (cy180-pva-off (reg a k)))
         (r (wrap 64 (sext 32 (wrap 32 (- oa ob))))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

;;; ---- Comparisons (0x10..0x12) ---------------------------------------------

(defc180-16 cmpx #x10
  (:asm "cmpx" j k) (:doc "Compare Signed 64-bit Data Registers (Xj - Xk -> PM)")
  (let* ((a (reg x j)) (b (reg x k))
         (r (wrap 64 (- a b)))
         (cy (b2i (< a b)))
         (ov (sub-overflow 64 a b)))
    (cy180-set-zncv cpu r cy ov)))

(defc180-16 cmpu #x11
  (:asm "cmpu" j k) (:doc "Compare Unsigned 64-bit Data Registers (Xj vs Xk -> PM)")
  (let* ((a (reg x j)) (b (reg x k))
         (r (wrap 64 (- a b)))
         (cy (b2i (< a b))))
    (cy180-set-zncv cpu r cy 0)))

(defc180-16 cmpa #x12
  (:asm "cmpa" j k) (:doc "Compare 48-bit PVA Registers (Aj vs Ak -> PM)")
  (let* ((a (wrap 48 (reg a j))) (b (wrap 48 (reg a k)))
         (eq (b2i (= a b)))
         (lt (b2i (< a b))))
    (cy180-set-zncv cpu (if (/= eq 0) 0 (if (/= lt 0) #x8000000000000000 1)) lt 0)))

;;; ---- Logical, Shifts & Bit Counting (0x14..0x1D) --------------------------

(defc180-16 andx #x14
  (:asm "andx" j k) (:doc "64-bit Bitwise AND (Xj <- Xj & Xk)")
  (let ((r (logand (reg x j) (reg x k))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 orx #x15
  (:asm "orx" j k) (:doc "64-bit Bitwise OR (Xj <- Xj | Xk)")
  (let ((r (logior (reg x j) (reg x k))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 xorx #x16
  (:asm "xorx" j k) (:doc "64-bit Bitwise XOR (Xj <- Xj ^ Xk)")
  (let ((r (logxor (reg x j) (reg x k))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 notx #x17
  (:asm "notx" j k) (:doc "64-bit Bitwise Complement (Xj <- ~Xk)")
  (let ((r (wrap 64 (lognot (reg x k)))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 shlx #x18
  (:asm "shlx" j k) (:doc "64-bit Logical Shift Left (Xj <- Xj << (Xk & 63))")
  (let ((r (wrap 64 (ash (reg x j) (wrap 6 (reg x k))))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 shrx #x19
  (:asm "shrx" j k) (:doc "64-bit Logical Shift Right (Xj <- Xj >> (Xk & 63))")
  (let ((r (ash (reg x j) (- (wrap 6 (reg x k))))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 sarx #x1A
  (:asm "sarx" j k) (:doc "64-bit Arithmetic Shift Right (Xj <- sext64(Xj) >> (Xk & 63))")
  (let ((r (wrap 64 (ash (sext 64 (reg x j)) (- (wrap 6 (reg x k)))))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 rotx #x1B
  (:asm "rotx" j k) (:doc "64-bit Rotate Left (Xj <- rotl64(Xj, Xk & 63))")
  (let ((r (rotl 64 (reg x j) (wrap 6 (reg x k)))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 popx #x1C
  (:asm "popx" j k) (:doc "Population Count (Xj <- popcnt64(Xk))")
  (let ((r (popcnt 64 (reg x k))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-16 clzx #x1D
  (:asm "clzx" j k) (:doc "Count Leading Zeros (Xj <- clz64(Xk))")
  (let ((r (clz 64 (reg x k))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

;;; ---- Register-Indirect Memory Loads & Stores (0x20..0x29) -----------------

(defc180-16 lbyt #x20
  (:asm "lbyt" j k) (:doc "Load Unsigned Byte from PVA Ak into Xj")
  (let ((v (cy180-load 8 (reg a k))))
    (when (= (cy180-exc cpu) 0)
      (set-reg x j v)
      (cy180-set-zn cpu v))))

(defc180-16 sbyt #x21
  (:asm "sbyt" j k) (:doc "Store Low Byte of Xj to PVA Ak")
  (cy180-store 8 (reg a k) (wrap 8 (reg x j))))

(defc180-16 lhlf #x22
  (:asm "lhlf" j k) (:doc "Load Unsigned 16-bit Halfword from PVA Ak into Xj")
  (let ((v (cy180-load 16 (reg a k))))
    (when (= (cy180-exc cpu) 0)
      (set-reg x j v)
      (cy180-set-zn cpu v))))

(defc180-16 shlf #x23
  (:asm "shlf" j k) (:doc "Store Low 16-bit Halfword of Xj to PVA Ak")
  (cy180-store 16 (reg a k) (wrap 16 (reg x j))))

(defc180-16 lwrd #x24
  (:asm "lwrd" j k) (:doc "Load Signed 32-bit Word from PVA Ak into Xj")
  (let ((v (cy180-load 32 (reg a k))))
    (when (= (cy180-exc cpu) 0)
      (let ((sv (wrap 64 (sext 32 v))))
        (set-reg x j sv)
        (cy180-set-zn cpu sv)))))

(defc180-16 swrd #x25
  (:asm "swrd" j k) (:doc "Store Low 32-bit Word of Xj to PVA Ak")
  (cy180-store 32 (reg a k) (wrap 32 (reg x j))))

(defc180-16 lx #x26
  (:asm "lx" j k) (:doc "Load 64-bit Word from PVA Ak into Xj")
  (let ((v (cy180-load 64 (reg a k))))
    (when (= (cy180-exc cpu) 0)
      (set-reg x j v)
      (cy180-set-zn cpu v))))

(defc180-16 sx #x27
  (:asm "sx" j k) (:doc "Store 64-bit Word Xj to PVA Ak")
  (cy180-store 64 (reg a k) (reg x j)))

(defc180-16 la #x28
  (:asm "la" j k) (:doc "Load 48-bit Pointer PVA from PVA Ak into Aj")
  (let ((v (cy180-load 64 (reg a k))))
    (when (= (cy180-exc cpu) 0)
      (set-reg a j (wrap 48 v)))))

(defc180-16 sa #x29
  (:asm "sa" j k) (:doc "Store 48-bit Pointer PVA Aj as 64-bit Word to PVA Ak")
  (cy180-store 64 (reg a k) (wrap 48 (reg a j))))

;;; ---- 64-bit Floating-Point Core Operations (0x30..0x36) -------------------

(defc180-16 addfl #x30
  (:asm "addfl" j k) (:doc "64-bit Floating-Point Add (Xj <- Xj + Xk, IEEE binary64 RNE)")
  (let* ((a (reg x j)) (b (reg x k))
         (r (fadd :f64 :rne a b)))
    (cy180-fp-accrue cpu (fflags fadd :f64 :rne a b))
    (set-reg x j r)))

(defc180-16 subfl #x31
  (:asm "subfl" j k) (:doc "64-bit Floating-Point Subtract (Xj <- Xj - Xk, IEEE binary64 RNE)")
  (let* ((a (reg x j)) (b (reg x k))
         (r (fsub :f64 :rne a b)))
    (cy180-fp-accrue cpu (fflags fsub :f64 :rne a b))
    (set-reg x j r)))

(defc180-16 mulfl #x32
  (:asm "mulfl" j k) (:doc "64-bit Floating-Point Multiply (Xj <- Xj * Xk, IEEE binary64 RNE)")
  (let* ((a (reg x j)) (b (reg x k))
         (r (fmul :f64 :rne a b)))
    (cy180-fp-accrue cpu (fflags fmul :f64 :rne a b))
    (set-reg x j r)))

(defc180-16 divfl #x33
  (:asm "divfl" j k) (:doc "64-bit Floating-Point Divide (Xj <- Xj / Xk, IEEE binary64 RNE)")
  (let* ((a (reg x j)) (b (reg x k))
         (r (fdiv :f64 :rne a b)))
    (cy180-fp-accrue cpu (fflags fdiv :f64 :rne a b))
    (set-reg x j r)))

(defc180-16 cmpfl #x34
  (:asm "cmpfl" j k) (:doc "64-bit Floating-Point Compare (Xj vs Xk -> PM)")
  (let* ((a (reg x j)) (b (reg x k))
         (eq (feq :f64 a b))
         (lt (flt :f64 a b)))
    (cy180-fp-accrue cpu (fflags feq :f64 a b))
    (cy180-set-zncv cpu (if (/= eq 0) 0 (if (/= lt 0) #x8000000000000000 1)) lt 0)))

(defc180-16 cvtif #x35
  (:asm "cvtif" j k) (:doc "Convert Signed 64-bit Integer Xk to binary64 Float in Xj")
  (let* ((v (sext 64 (reg x k)))
         (r (int-to-f :f64 :rne v)))
    (cy180-fp-accrue cpu (fflags int-to-f :f64 :rne v))
    (set-reg x j r)))

(defc180-16 cvtfi #x36
  (:asm "cvtfi" j k) (:doc "Convert binary64 Float Xk to Signed 64-bit Integer (RTZ) in Xj")
  (let ((a (reg x k)))
    (if (fnan-p :f64 a)
        (progn
          (cy180-fp-accrue cpu 1)
          (set-reg x j #x8000000000000000))
        (let ((r (wrap 64 (fcvt-to-int :f64 :rtz a -9223372036854775808 9223372036854775807))))
          (cy180-fp-accrue cpu (fflags fcvt-to-int :f64 :rtz a -9223372036854775808 9223372036854775807))
          (set-reg x j r)
          (cy180-set-zn cpu r)))))

;;; ---- Indirect Branch, Return, State & Exchange/Trap (0x40..0x49) ----------

(defc180-16 brr #x40
  (:asm "brr" j k) (:doc "Branch/Call Register Indirect via Ak (if j != 0, Aj <- link PVA)")
  (let ((target (wrap 48 (reg a k))))
    (when (/= j 0)
      (set-reg a j (wrap 48 (link-address))))
    (branch-to target)))

(defc180-16 ret #x41
  (:asm "ret" k) (:doc "Return to PVA in Ak")
  (branch-to (wrap 48 (reg a k))))

(defc180-16 rdp #x42
  (:asm "rdp" j) (:doc "Read Current Program PVA into Aj")
  (set-reg a j (wrap 48 (insn-pc))))

(defc180-16 rdpm #x43
  (:asm "rdpm" j) (:doc "Read Processor Mode/Condition/Monitor State into Xj")
  (set-reg x j (logior (cy180-pm cpu)
                       (ash (cy180-mon cpu) 8)
                       (ash (cy180-asid cpu) 16)
                       (ash (cy180-pmask cpu) 32))))

(defc180-16 wrpm #x44
  (:asm "wrpm" j) (:doc "Write Processor Mode and Trap Mask from Xj")
  (let ((v (reg x j)))
    (setf (cy180-pm cpu) (wrap 8 v)
          (cy180-pmask cpu) (bit-field v 32 32))
    (when (/= (cy180-mon cpu) 0)
      (setf (cy180-asid cpu) (bit-field v 16 16)))))

(defc180-16 exch #x48
  (:asm "exch" j k) (:doc "Exchange Package via PVA Ak (j=15 requests Cyber 170-state exchange)")
  (setf (cy180-tpva cpu) (wrap 48 (reg a k))
        (cy180-exc-code cpu) j)
  (when (= j 15)
    (setf (cy180-state170 cpu) 1))
  (raise :exchange))

(defc180-16 sysc #x49
  (:asm "sysc" j k) (:doc "System Call / Monitor Trap (code = (j << 4) | k)")
  (setf (cy180-exc-code cpu) (logior (ash j 4) k)
        (cy180-tpva cpu) (wrap 48 (link-address)))
  (raise :trap))

;;; ============================================================================
;;; 32-bit (4-byte) Virtual State Instructions (opcodes 0x80..0xFF)
;;; ============================================================================

;;; ---- 16-bit Immediates & PVA Construction (0x80..0x88) --------------------

(defc180-32 entl #x80
  (:asm "entl" j k d) (:doc "Enter 16-bit Immediate: k=0 Xj<-sext16(d); k=1 Xj<-(Xj<<16)|d")
  (let ((r (if (= k 0)
               (wrap 64 (sext 16 d))
               (logior (wrap 64 (ash (reg x j) 16)) d))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-32 addai #x81
  (:asm "addai" j k (simm d)) (:doc "Add Signed 16-bit Byte Offset to PVA Ak -> Aj")
  (set-reg a j (cy180-pva-add (reg a k) (sext 16 d))))

(defc180-32 mkpva #x82
  (:asm "mkpva" j k d) (:doc "Make 48-bit PVA in Aj: Ring=k, Segment=(d & 0xFFF), Offset=0")
  (set-reg a j (cy180-make-pva k (logand d #xFFF) 0)))

(defc180-32 addxi #x83
  (:asm "addxi" j k (simm d)) (:doc "Add Signed 16-bit Immediate (Xj <- Xk + sext16(d))")
  (let* ((a (reg x k))
         (b (wrap 64 (sext 16 d)))
         (r (wrap 64 (+ a b)))
         (cy (carry-out 64 a b))
         (ov (add-overflow 64 a b)))
    (set-reg x j r)
    (cy180-set-zncv cpu r cy ov)))

(defc180-32 cmpxi #x84
  (:asm "cmpxi" j (simm d)) (:doc "Compare Xj with Signed 16-bit Immediate -> PM")
  (let* ((a (reg x j))
         (b (wrap 64 (sext 16 d)))
         (r (wrap 64 (- a b)))
         (cy (b2i (< a b)))
         (ov (sub-overflow 64 a b)))
    (cy180-set-zncv cpu r cy ov)))

(defc180-32 shli #x85
  (:asm "shli" j k d) (:doc "Logical Shift Left Immediate (Xj <- Xk << (d & 63))")
  (let ((r (wrap 64 (ash (reg x k) (wrap 6 d)))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-32 shri #x86
  (:asm "shri" j k d) (:doc "Logical Shift Right Immediate (Xj <- Xk >> (d & 63))")
  (let ((r (ash (reg x k) (- (wrap 6 d)))))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-32 andi #x87
  (:asm "andi" j k d) (:doc "Bitwise AND Unsigned 16-bit Immediate (Xj <- Xk & d)")
  (let ((r (logand (reg x k) d)))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

(defc180-32 ori #x88
  (:asm "ori" j k d) (:doc "Bitwise OR Unsigned 16-bit Immediate (Xj <- Xk | d)")
  (let ((r (logior (reg x k) d)))
    (set-reg x j r)
    (cy180-set-zn cpu r)))

;;; ---- Base + Displacement Memory Loads & Stores (0x90..0x97) ---------------

(defc180-32 lbytd #x90
  (:asm "lbytd" j k (simm d)) (:doc "Load Unsigned Byte at Ak + sext16(d) into Xj")
  (let ((v (cy180-load 8 (cy180-pva-add (reg a k) (sext 16 d)))))
    (when (= (cy180-exc cpu) 0)
      (set-reg x j v)
      (cy180-set-zn cpu v))))

(defc180-32 sbytd #x91
  (:asm "sbytd" j k (simm d)) (:doc "Store Low Byte of Xj at Ak + sext16(d)")
  (cy180-store 8 (cy180-pva-add (reg a k) (sext 16 d)) (wrap 8 (reg x j))))

(defc180-32 lwrdd #x92
  (:asm "lwrdd" j k (simm d)) (:doc "Load Signed 32-bit Word at Ak + sext16(d) into Xj")
  (let ((v (cy180-load 32 (cy180-pva-add (reg a k) (sext 16 d)))))
    (when (= (cy180-exc cpu) 0)
      (let ((sv (wrap 64 (sext 32 v))))
        (set-reg x j sv)
        (cy180-set-zn cpu sv)))))

(defc180-32 swrdd #x93
  (:asm "swrdd" j k (simm d)) (:doc "Store Low 32-bit Word of Xj at Ak + sext16(d)")
  (cy180-store 32 (cy180-pva-add (reg a k) (sext 16 d)) (wrap 32 (reg x j))))

(defc180-32 lxd #x94
  (:asm "lxd" j k (simm d)) (:doc "Load 64-bit Word at Ak + sext16(d) into Xj")
  (let ((v (cy180-load 64 (cy180-pva-add (reg a k) (sext 16 d)))))
    (when (= (cy180-exc cpu) 0)
      (set-reg x j v)
      (cy180-set-zn cpu v))))

(defc180-32 sxd #x95
  (:asm "sxd" j k (simm d)) (:doc "Store 64-bit Word Xj at Ak + sext16(d)")
  (cy180-store 64 (cy180-pva-add (reg a k) (sext 16 d)) (reg x j)))

(defc180-32 lad #x96
  (:asm "lad" j k (simm d)) (:doc "Load 48-bit Pointer PVA at Ak + sext16(d) into Aj")
  (let ((v (cy180-load 64 (cy180-pva-add (reg a k) (sext 16 d)))))
    (when (= (cy180-exc cpu) 0)
      (set-reg a j (wrap 48 v)))))

(defc180-32 sad #x97
  (:asm "sad" j k (simm d)) (:doc "Store 48-bit Pointer PVA Aj at Ak + sext16(d)")
  (cy180-store 64 (cy180-pva-add (reg a k) (sext 16 d)) (wrap 48 (reg a j))))

;;; ---- PC-Relative & Compare-and-Branch Instructions (0xA0..0xA9) -----------

(defc180-32 br #xA0
  (:asm "br" (rel16 d)) (:doc "Unconditional PC-Relative Branch (segment-local)")
  (branch-to (cy180-pva-add (insn-pc) (sext 16 d))))

(defc180-32 beq #xA1
  (:asm "beq" j k (rel16 d)) (:doc "Branch Relative if Xj == Xk")
  (when (= (reg x j) (reg x k))
    (branch-to (cy180-pva-add (insn-pc) (sext 16 d)))))

(defc180-32 bne #xA2
  (:asm "bne" j k (rel16 d)) (:doc "Branch Relative if Xj != Xk")
  (when (/= (reg x j) (reg x k))
    (branch-to (cy180-pva-add (insn-pc) (sext 16 d)))))

(defc180-32 blt #xA3
  (:asm "blt" j k (rel16 d)) (:doc "Branch Relative if Signed Xj < Xk")
  (when (< (sext 64 (reg x j)) (sext 64 (reg x k)))
    (branch-to (cy180-pva-add (insn-pc) (sext 16 d)))))

(defc180-32 bge #xA4
  (:asm "bge" j k (rel16 d)) (:doc "Branch Relative if Signed Xj >= Xk")
  (when (>= (sext 64 (reg x j)) (sext 64 (reg x k)))
    (branch-to (cy180-pva-add (insn-pc) (sext 16 d)))))

(defc180-32 bz #xA5
  (:asm "bz" j (rel16 d)) (:doc "Branch Relative if Xj == 0")
  (when (= (reg x j) 0)
    (branch-to (cy180-pva-add (insn-pc) (sext 16 d)))))

(defc180-32 bnz #xA6
  (:asm "bnz" j (rel16 d)) (:doc "Branch Relative if Xj != 0")
  (when (/= (reg x j) 0)
    (branch-to (cy180-pva-add (insn-pc) (sext 16 d)))))

(defc180-32 bcond #xA7
  (:asm "bcond" j (rel16 d)) (:doc "Branch Relative on PM Condition Code j")
  (when (/= (cy180-eval-cond cpu j) 0)
    (branch-to (cy180-pva-add (insn-pc) (sext 16 d)))))

(defc180-32 call #xA8
  (:asm "call" j (rel16 d)) (:doc "Call PC-Relative Subroutine (Aj <- link PVA)")
  (set-reg a j (wrap 48 (link-address)))
  (branch-to (cy180-pva-add (insn-pc) (sext 16 d))))

(defc180-32 calla #xA9
  (:asm "calla" j k (simm d)) (:doc "Call PVA Ak + sext16(d) (Aj <- link PVA)")
  (let ((target (cy180-pva-add (reg a k) (sext 16 d))))
    (set-reg a j (wrap 48 (link-address)))
    (branch-to target)))
