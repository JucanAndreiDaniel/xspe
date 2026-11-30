;; SM53 semantics on sample values: each instruction run once through the
;; executor, the results checked against what ScarletNX's translator emits
;; for it (emit_int.c, registers.c) and the decoder's encodings
(in-package :isa.sm53)

(defvar *fails* 0)

(defun run1 (cpu name &rest fields)
  (setf (sm53-exc cpu) 0)
  (sm53-execute cpu (apply #'isa-encode 'sm53 name fields))
  cpu)

(defun want (what got expected)
  (format t "~32A ~8,'0X~:[  WRONG, want ~8,'0X~;~]~%" what got (= got expected) expected)
  (unless (= got expected) (incf *fails*)))

(let ((cpu (make-sm53)))
  (flet ((r (n) (aref (sm53-r cpu) n))
         (setr (n v) (setf (aref (sm53-r cpu) n) v)))
    (setr 1 #xFFFFFFFF) (setr 2 5) (setr 3 #x7FFFFFFF)
    ;; the decoder finds each form by its opcode
    (want "decode iadd-r = index" (sm53-decode (isa-encode 'sm53 'iadd-r :rd 4 :ra 1 :rb 2))
          (insn-index (find 'iadd-r (isa-insns (find-isa 'sm53)) :key #'insn-name)))
    ;; IADD: a + b, a - b, b - a, a + b + 1, wrapping at 32 bits
    (run1 cpu 'iadd-r :rd 4 :ra 1 :rb 2) (want "iadd -1 + 5" (r 4) 4)
    (run1 cpu 'iadd-r :rd 4 :ra 2 :rb 1 :f48w2 1) (want "iadd 5 - -1" (r 4) 6)
    (run1 cpu 'iadd-r :rd 4 :ra 2 :rb 1 :f48w2 2) (want "iadd -1 - 5" (r 4) #xFFFFFFFA)
    (run1 cpu 'iadd-r :rd 4 :ra 2 :rb 2 :f48w2 3) (want "iadd.po 5 + 5 + 1" (r 4) 11)
    ;; .CC: -1 + 5 carries; 0x7FFFFFFF + 1 overflows and is negative
    (run1 cpu 'iadd-r :rd 4 :ra 1 :rb 2 :b47 1) (want "iadd.cc -1 + 5: CC" (sm53-cc cpu) #b0100)
    (run1 cpu 'iadd-i :rd 4 :ra 3 :imm19 1 :b47 1) (want "iadd.cc max + 1: CC" (sm53-cc cpu) #b1010)
    ;; .X adds CC.C (now 0), then one with C set: -1 + 5 sets C, then 5 + 5 + C
    (run1 cpu 'iadd-r :rd 4 :ra 1 :rb 2 :b47 1)
    (run1 cpu 'iadd-r :rd 4 :ra 2 :rb 2 :b43 1) (want "iadd.x 5 + 5 + C" (r 4) 11)
    ;; the immediate's sign at 56, the constant buffer at c[bank][offset * 4]
    (run1 cpu 'iadd-i :rd 4 :ra 2 :imm19 #x7FFFF :ineg 1) (want "iadd 5 + -1 (imm)" (r 4) 4)
    (setf (aref (sm53-cb cpu) (+ (* 3 16384) 2)) 100)
    (run1 cpu 'iadd-c :rd 4 :ra 2 :cbb 3 :cbo 2) (want "iadd 5 + c[3][8]" (r 4) 105)
    ;; RZ reads 0 and drops writes
    (run1 cpu 'iadd-r :rd 255 :ra 2 :rb 2) (want "iadd to RZ" (r 255) 0)
    (run1 cpu 'iadd-r :rd 4 :ra 255 :rb 2) (want "iadd RZ + 5" (r 4) 5)
    ;; LOP: and, or, xor, b, with the inversions; its predicate
    (run1 cpu 'lop-r :rd 5 :ra 1 :rb 2 :f41w2 0 :f48w3 7) (want "lop.and" (r 5) 5)
    (run1 cpu 'lop-r :rd 5 :ra 3 :rb 1 :f41w2 2 :f48w3 7) (want "lop.xor" (r 5) #x80000000)
    (run1 cpu 'lop-r :rd 5 :ra 2 :rb 2 :f41w2 0 :b40 1 :f48w3 0 :f44w2 2)
    (want "lop.and a & ~b" (r 5) 0)
    (want "lop p0 = zero" (aref (sm53-p8 cpu) 0) 1)
    (run1 cpu 'lop-i :rd 5 :ra 255 :imm19 #x1234 :f41w2 3 :f48w3 7) (want "lop.pass_b imm" (r 5) #x1234)
    (run1 cpu 'lop-r :rd 5 :ra 3 :rb 1 :f41w2 2 :b47 1 :f48w3 7) (want "lop.cc: Z and S, C kept" (sm53-cc cpu) #b0110)
    ;; MOV32I
    (run1 cpu 'mov32i :rd 6 :f20w32 #xDEADBEEF) (want "mov32i" (r 6) #xDEADBEEF)
    ;; STG and LDG: little-endian, a signed 24-bit offset
    (setr 7 #x2010) (setr 8 #x11223344)
    (run1 cpu 'stg :rd 8 :ra 7 :f20w24 #xFFFFF0 :f48w3 4)
    (want "stg: byte at #x2000" (mem-read 8 #x2000) #x44)
    (run1 cpu 'ldg :rd 9 :ra 7 :f20w24 #xFFFFF0 :f48w3 4) (want "ldg 32" (r 9) #x11223344)
    (run1 cpu 'ldg :rd 9 :ra 7 :f20w24 #xFFFFF3 :f48w3 1) (want "ldg s8 of #x11" (r 9) #x11)
    (setr 8 #x80) (run1 cpu 'stg :rd 8 :ra 7 :f20w24 #xFFFFF0 :f48w3 0)
    (run1 cpu 'ldg :rd 9 :ra 7 :f20w24 #xFFFFF0 :f48w3 1) (want "ldg s8 of #x80" (r 9) #xFFFFFF80)
    ;; the guard: @!PT never runs
    (setf (sm53-pc cpu) #x3000)
    (gl-store 64 #x3000 (isa-encode 'sm53 'mov32i :rd 6 :f20w32 1 :pg 7 :pgn 1))
    (sm53-step cpu) (want "@!PT mov32i is skipped" (r 6) #xDEADBEEF)
    (want "step moves pc" (sm53-pc cpu) #x3008)))

(format t "~D encodings, ~D with semantics~%" (length (sm53-encodings)) (length (isa-insns (find-isa 'sm53))))
(format t "~:[FAIL~;PASS~]~%" (= *fails* 0))
