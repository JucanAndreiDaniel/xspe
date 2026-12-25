;;;; ops.lisp - CDC Cyber 200 / Model 205 32-bit scalar instruction encodings and semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Instruction formats ([C205HR]):
;;;;   32-bit scalar RR (opcodes 0x00..0x3F):  f:8 r:8 s:8 d:8  (upper 32 bits of 64-bit word)
;;;;   32-bit scalar RI (opcodes 0x40..0x7F):  f:8 r:8 i:16     (upper 32 bits of 64-bit word)
;;;;   64-bit vector    (opcodes 0x80..0xFF):  f:8 g:8 x:8 a:8 y:8 b:8 z:8 c:8 (see vec.lisp)
;;;; Big-endian, 32-bit parcel aligned; P is bit-addressed (+32 bits scalar, +64 bits vector).

(in-package :isa.cy200)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defvar *cy200-bits* (make-hash-table :test 'eq)
    "instruction name -> bit width (32 or 64)")

  (defun cy200-insn-bits (name)
    (or (gethash name *cy200-bits*) 32))

  (defun cy200-op-bits (op)
    (format nil "~8,'0B" op)))

(defmacro defc200-rr (name op &rest options-and-body)
  (let ((enc (concatenate 'string (cy200-op-bits op) " r:8 s:8 d:8 --------------------------------")))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ',name *cy200-bits*) 32))
       (definsn cy200 ,name ,enc ,@options-and-body))))

(defmacro defc200-ri (name op &rest options-and-body)
  (let ((enc (concatenate 'string (cy200-op-bits op) " r:8 i:16 --------------------------------")))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ',name *cy200-bits*) 32))
       (definsn cy200 ,name ,enc ,@options-and-body))))

(defmacro defc200-vec (name op &rest options-and-body)
  (let ((enc (concatenate 'string (cy200-op-bits op) " g:8 x:8 a:8 y:8 b:8 z:8 c:8")))
    `(progn
       (eval-when (:compile-toplevel :load-toplevel :execute)
         (setf (gethash ',name *cy200-bits*) 64))
       (definsn cy200 ,name ,enc ,@options-and-body))))

;;; ============================================================================
;;; 32-bit Scalar Register-Register Instructions (opcodes 0x00..0x3F)
;;; ============================================================================

;;; ---- Control, Copy & Descriptor Build (0x00..0x05) ------------------------

(defc200-rr nop #x00
  (:asm "nop") (:doc "No Operation")
  nil)

(defc200-rr halt #x01
  (:asm "halt") (:doc "Halt Processor (privileged in system mode)")
  (if (and (/= (cy200-sys-mode cpu) 0) (= (cy200-mon cpu) 0))
      (raise :priv)
      (raise :halt)))

(defc200-rr exj #x02
  (:asm "exj" r s d) (:doc "Exchange Jump / Monitor Call (code=r, target bit-addr=R[s], link=R[d])")
  (setf (cy200-exc-code cpu) r
        (cy200-faddr cpu) (wrap 48 (reg r s)))
  (when (/= d 0)
    (set-reg r d (wrap 48 (link-address))))
  (raise :exchange))

(defc200-rr cpy #x04
  (:asm "cpy" s d) (:doc "Copy 64-bit Register (R[d] <- R[s])")
  (set-reg r d (reg r s)))

(defc200-rr mkdesc #x05
  (:asm "mkdesc" r s d) (:doc "Make 64-bit Vector Descriptor: R[d] <- (wrap16(R[r]) << 48) | wrap48(R[s])")
  (set-reg r d (cy200-make-desc (wrap 16 (reg r r)) (wrap 48 (reg r s)))))

;;; ---- 64-bit & 32-bit Integer Arithmetic (0x08..0x0F) ----------------------

(defc200-rr add64 #x08
  (:asm "add64" r s d) (:doc "64-bit Integer Add (R[d] <- R[r] + R[s])")
  (set-reg r d (wrap 64 (+ (reg r r) (reg r s)))))

(defc200-rr sub64 #x09
  (:asm "sub64" r s d) (:doc "64-bit Integer Subtract (R[d] <- R[r] - R[s])")
  (set-reg r d (wrap 64 (- (reg r r) (reg r s)))))

(defc200-rr mul64 #x0A
  (:asm "mul64" r s d) (:doc "64-bit Signed Integer Multiply (R[d] <- R[r] * R[s])")
  (set-reg r d (wrap 64 (* (sext 64 (reg r r)) (sext 64 (reg r s))))))

(defc200-rr div64 #x0B
  (:asm "div64" r s d) (:doc "64-bit Signed Integer Divide (R[d] <- R[r] / R[s])")
  (let ((a (reg r r)) (b (reg r s)))
    (cond ((= b 0) (raise :div-zero))
          ((and (= a #x8000000000000000) (= b #xFFFFFFFFFFFFFFFF))
           (set-reg r d #x8000000000000000))
          (t (set-reg r d (wrap 64 (truncate (sext 64 a) (sext 64 b))))))))

(defc200-rr add32 #x0C
  (:asm "add32" r s d) (:doc "32-bit Halfword Signed Add (R[d] <- sext32(R[r] + R[s]))")
  (set-reg r d (wrap 64 (sext 32 (wrap 32 (+ (wrap 32 (reg r r)) (wrap 32 (reg r s))))))))

(defc200-rr sub32 #x0D
  (:asm "sub32" r s d) (:doc "32-bit Halfword Signed Subtract (R[d] <- sext32(R[r] - R[s]))")
  (set-reg r d (wrap 64 (sext 32 (wrap 32 (- (wrap 32 (reg r r)) (wrap 32 (reg r s))))))))

(defc200-rr mul32 #x0E
  (:asm "mul32" r s d) (:doc "32-bit Halfword Signed Multiply (R[d] <- sext32(R[r] * R[s]))")
  (set-reg r d (wrap 64 (sext 32 (wrap 32 (* (sext 32 (reg r r)) (sext 32 (reg r s))))))))

(defc200-rr div32 #x0F
  (:asm "div32" r s d) (:doc "32-bit Halfword Signed Divide (R[d] <- sext32(R[r] / R[s]))")
  (let ((a (wrap 32 (reg r r))) (b (wrap 32 (reg r s))))
    (cond ((= b 0) (raise :div-zero))
          ((and (= a #x80000000) (= b #xFFFFFFFF))
           (set-reg r d (wrap 64 (sext 32 #x80000000))))
          (t (set-reg r d (wrap 64 (sext 32 (wrap 32 (truncate (sext 32 a) (sext 32 b))))))))))

;;; ---- Logical, Shifts & Bit Counts (0x10..0x18) ----------------------------

(defc200-rr and64 #x10
  (:asm "and64" r s d) (:doc "64-bit Bitwise AND (R[d] <- R[r] & R[s])")
  (set-reg r d (logand (reg r r) (reg r s))))

(defc200-rr or64 #x11
  (:asm "or64" r s d) (:doc "64-bit Bitwise OR (R[d] <- R[r] | R[s])")
  (set-reg r d (logior (reg r r) (reg r s))))

(defc200-rr xor64 #x12
  (:asm "xor64" r s d) (:doc "64-bit Bitwise XOR (R[d] <- R[r] ^ R[s])")
  (set-reg r d (logxor (reg r r) (reg r s))))

(defc200-rr not64 #x13
  (:asm "not64" r d) (:doc "64-bit Bitwise Complement (R[d] <- ~R[r])")
  (set-reg r d (wrap 64 (lognot (reg r r)))))

(defc200-rr shl64 #x14
  (:asm "shl64" r s d) (:doc "64-bit Logical Shift Left (R[d] <- R[r] << (R[s] & 63))")
  (set-reg r d (wrap 64 (ash (reg r r) (wrap 6 (reg r s))))))

(defc200-rr shr64 #x15
  (:asm "shr64" r s d) (:doc "64-bit Logical Shift Right (R[d] <- R[r] >> (R[s] & 63))")
  (set-reg r d (ash (reg r r) (- (wrap 6 (reg r s))))))

(defc200-rr sar64 #x16
  (:asm "sar64" r s d) (:doc "64-bit Arithmetic Shift Right (R[d] <- sext64(R[r]) >> (R[s] & 63))")
  (set-reg r d (wrap 64 (ash (sext 64 (reg r r)) (- (wrap 6 (reg r s)))))))

(defc200-rr pop64 #x17
  (:asm "pop64" r d) (:doc "64-bit Population Count (R[d] <- popcnt64(R[r]))")
  (set-reg r d (popcnt 64 (reg r r))))

(defc200-rr clz64 #x18
  (:asm "clz64" r d) (:doc "64-bit Count Leading Zeros (R[d] <- clz64(R[r]))")
  (set-reg r d (clz 64 (reg r r))))

;;; ---- Scalar 64-bit & 32-bit Floating-Point (0x20..0x27) -------------------

(defc200-rr fadd64 #x20
  (:asm "fadd64" r s d) (:doc "64-bit Scalar Floating-Point Add (binary64 RNE)")
  (set-reg r d (fadd :f64 :rne (reg r r) (reg r s))))

(defc200-rr fsub64 #x21
  (:asm "fsub64" r s d) (:doc "64-bit Scalar Floating-Point Subtract (binary64 RNE)")
  (set-reg r d (fsub :f64 :rne (reg r r) (reg r s))))

(defc200-rr fmul64 #x22
  (:asm "fmul64" r s d) (:doc "64-bit Scalar Floating-Point Multiply (binary64 RNE)")
  (set-reg r d (fmul :f64 :rne (reg r r) (reg r s))))

(defc200-rr fdiv64 #x23
  (:asm "fdiv64" r s d) (:doc "64-bit Scalar Floating-Point Divide (binary64 RNE)")
  (set-reg r d (fdiv :f64 :rne (reg r r) (reg r s))))

(defc200-rr fcvtif #x24
  (:asm "fcvtif" r d) (:doc "Convert Signed 64-bit Integer R[r] to binary64 Float in R[d]")
  (set-reg r d (int-to-f :f64 :rne (sext 64 (reg r r)))))

(defc200-rr fcvtfi #x25
  (:asm "fcvtfi" r d) (:doc "Convert binary64 Float R[r] to Signed 64-bit Integer (RTZ) in R[d]")
  (let ((a (reg r r)))
    (if (fnan-p :f64 a)
        (set-reg r d #x8000000000000000)
        (set-reg r d (wrap 64 (fcvt-to-int :f64 :rtz a -9223372036854775808 9223372036854775807))))))

(defc200-rr fadd32 #x26
  (:asm "fadd32" r s d) (:doc "32-bit Halfword Floating-Point Add (binary32 RNE)")
  (set-reg r d (fadd :f32 :rne (wrap 32 (reg r r)) (wrap 32 (reg r s)))))

(defc200-rr fmul32 #x27
  (:asm "fmul32" r s d) (:doc "32-bit Halfword Floating-Point Multiply (binary32 RNE)")
  (set-reg r d (fmul :f32 :rne (wrap 32 (reg r r)) (wrap 32 (reg r s)))))

;;; ---- Bit-Addressed Indexed Scalar Loads & Stores (0x30..0x38) -------------

(defc200-rr ld64 #x30
  (:asm "ld64" r s d) (:doc "Load 64-bit Word at bit address (R[r] + R[s]) into R[d]")
  (let ((v (cy200-read-64 cpu (wrap 48 (+ (reg r r) (reg r s))))))
    (when (= (cy200-exc cpu) 0)
      (set-reg r d v))))

(defc200-rr st64 #x31
  (:asm "st64" r s d) (:doc "Store 64-bit Word R[d] at bit address (R[r] + R[s])")
  (cy200-write-64 cpu (wrap 48 (+ (reg r r) (reg r s))) (reg r d)))

(defc200-rr ld32 #x32
  (:asm "ld32" r s d) (:doc "Load Signed 32-bit Halfword at bit address (R[r] + R[s]) into R[d]")
  (let ((v (cy200-read-32 cpu (wrap 48 (+ (reg r r) (reg r s))))))
    (when (= (cy200-exc cpu) 0)
      (set-reg r d (wrap 64 (sext 32 v))))))

(defc200-rr st32 #x33
  (:asm "st32" r s d) (:doc "Store Low 32-bit Halfword R[d] at bit address (R[r] + R[s])")
  (cy200-write-32 cpu (wrap 48 (+ (reg r r) (reg r s))) (wrap 32 (reg r d))))

(defc200-rr ldb #x34
  (:asm "ldb" r s d) (:doc "Load Unsigned Byte at bit address (R[r] + R[s]) into R[d]")
  (let ((v (cy200-read-byte cpu (wrap 48 (+ (reg r r) (reg r s))))))
    (when (= (cy200-exc cpu) 0)
      (set-reg r d v))))

(defc200-rr stb #x35
  (:asm "stb" r s d) (:doc "Store Low Byte R[d] at bit address (R[r] + R[s])")
  (cy200-write-byte cpu (wrap 48 (+ (reg r r) (reg r s))) (wrap 8 (reg r d))))

(defc200-rr ldbit #x36
  (:asm "ldbit" r s d) (:doc "Load Single Bit (0 or 1) at bit address (R[r] + R[s]) into R[d]")
  (let ((v (cy200-read-bit cpu (wrap 48 (+ (reg r r) (reg r s))))))
    (when (= (cy200-exc cpu) 0)
      (set-reg r d v))))

(defc200-rr stbit #x37
  (:asm "stbit" r s d) (:doc "Store Single Bit (R[d] & 1) at bit address (R[r] + R[s])")
  (cy200-write-bit cpu (wrap 48 (+ (reg r r) (reg r s))) (wrap 8 (logand (reg r d) 1))))

(defc200-rr jmpr #x38
  (:asm "jmpr" r s d) (:doc "Jump Register Indirect to bit address (R[r] + R[s]); if d != 0, R[d] <- link P")
  (let ((target (wrap 48 (+ (reg r r) (reg r s)))))
    (when (/= d 0)
      (set-reg r d (wrap 48 (link-address))))
    (branch-to (logand target #xFFFFFFFFFFE0))))

;;; ============================================================================
;;; 32-bit Scalar Immediates & Branches (opcodes 0x40..0x7F)
;;; ============================================================================

(defc200-ri ent #x40
  (:asm "ent" r (simm i)) (:doc "Enter Signed 16-bit Immediate (R[r] <- sext16(i))")
  (set-reg r r (wrap 64 (sext 16 i))))

(defc200-ri enthi #x41
  (:asm "enthi" r i) (:doc "Shift Left 16 and Insert 16-bit Unsigned Immediate (R[r] <- (R[r] << 16) | i)")
  (set-reg r r (logior (wrap 64 (ash (reg r r) 16)) i)))

(defc200-ri addi #x42
  (:asm "addi" r (simm i)) (:doc "Add Signed 16-bit Immediate (R[r] <- R[r] + sext16(i))")
  (set-reg r r (wrap 64 (+ (reg r r) (sext 16 i)))))

(defc200-ri br #x48
  (:asm "br" r (rel32 i)) (:doc "Unconditional Branch Relative (P + sext16(i)*32 bits; if r != 0, R[r] <- link P)")
  (when (/= r 0)
    (set-reg r r (wrap 48 (link-address))))
  (branch-to (wrap 48 (+ (insn-pc) (* (sext 16 i) 32)))))

(defc200-ri beq #x49
  (:asm "beq" r (rel32 i)) (:doc "Branch Relative if R[r] == 0")
  (when (= (reg r r) 0)
    (branch-to (wrap 48 (+ (insn-pc) (* (sext 16 i) 32))))))

(defc200-ri bne #x4A
  (:asm "bne" r (rel32 i)) (:doc "Branch Relative if R[r] != 0")
  (when (/= (reg r r) 0)
    (branch-to (wrap 48 (+ (insn-pc) (* (sext 16 i) 32))))))

(defc200-ri blt #x4B
  (:asm "blt" r (rel32 i)) (:doc "Branch Relative if Signed R[r] < 0")
  (when (< (sext 64 (reg r r)) 0)
    (branch-to (wrap 48 (+ (insn-pc) (* (sext 16 i) 32))))))

(defc200-ri bge #x4C
  (:asm "bge" r (rel32 i)) (:doc "Branch Relative if Signed R[r] >= 0")
  (when (>= (sext 64 (reg r r)) 0)
    (branch-to (wrap 48 (+ (insn-pc) (* (sext 16 i) 32))))))
