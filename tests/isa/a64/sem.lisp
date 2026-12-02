;; A64 integer data processing on sample values. Each case is a word that
;; llvm-mc (LLVM 23.1.5, --triple=aarch64 -show-encoding) gave for the
;; assembly in its label, decoded by the description and run once; the
;; values are the Arm ARM's rules (the manual's pages render the same
;; pseudocode as a64.sail), worked out by hand.
(in-package :isa.a64)

(defvar *fails* 0)
(defvar *cpu* (make-a64))

(defun want (what got expected)
  (format t "~36A ~16,'0X~:[  WRONG, want ~16,'0X~;~]~%" what got (= got expected) expected)
  (unless (= got expected) (incf *fails*)))

(defun x (n) (aref (a64-x *cpu*) n))
(defun setx (n v) (setf (aref (a64-x *cpu*) n) v))

;; WORD must decode as NAME; run it
(defun run-word (word name)
  (let ((i (a64-decode word)))
    (unless (= i (insn-index (find name (isa-insns (find-isa 'a64)) :key #'insn-name)))
      (format t "~8,'0X does not decode as ~A~%" word name)
      (incf *fails*)))
  (setf (a64-exc *cpu*) 0)
  (a64-execute *cpu* word))

;; NAME's word from its fields, run
(defun run1 (name &rest fields)
  (setf (a64-exc *cpu*) 0)
  (a64-execute *cpu* (apply #'isa-encode 'a64 name fields)))

;; add x1, x2, #291: the sum wraps at 64 bits
(setx 2 #xFFFFFFFFFFFFFFFF)
(run-word #x91048C41 'add-addsub-imm-64) (want "add x1, x2, #291" (x 1) #x122)
;; add w1, w2, #1, lsl #12: a W result clears the high half
(setx 2 #xFFFFFFFF00000005)
(run-word #x11400441 'add-addsub-imm-32) (want "add w1, w2, #1, lsl #12" (x 1) #x1005)
;; adds x3, x4, x5, lsl #3: a signed overflow to negative: N V
(setx 4 #x7FFFFFFFFFFFFFF8) (setx 5 1)
(run-word #xAB050C83 'adds-addsub-shift-64) (want "adds x3, x4, x5, lsl #3" (x 3) #x8000000000000000)
(want "  nzcv" (a64-nzcv *cpu*) #b1001)
;; subs w6, w7, w8, asr #31: 5 - (-1) borrows: C 0
(setx 7 5) (setx 8 #x80000000)
(run-word #x6B887CE6 'subs-addsub-shift-32) (want "subs w6, w7, w8, asr #31" (x 6) 6)
(want "  nzcv" (a64-nzcv *cpu*) #b0000)
;; subs w6, w7, w7: equal, no borrow: Z C
(run1 'subs-addsub-shift-32 :rd 6 :rn 7 :rm 7) (want "subs w6, w7, w7: nzcv" (a64-nzcv *cpu*) #b0110)
;; add sp, sp, #16: register 31 is the SP here
(setx 31 #x1000)
(run-word #x910043FF 'add-addsub-imm-64) (want "add sp, sp, #16" (x 31) #x1010)
;; add x9, sp, w10, sxtb #2: the SP, a sign-extended byte shifted
(setx 31 #x1000) (setx 10 #x80)
(run-word #x8B2A8BE9 'add-addsub-ext-64) (want "add x9, sp, w10, sxtb #2" (x 9) #xE00)
;; subs x11, x12, w13, uxtw: 5 - #xFFFFFFFF: N, a borrow
(setx 12 5) (setx 13 #xFFFFFFFFFFFFFFFF)
(run-word #xEB2D418B 'subs-addsub-ext-64) (want "subs x11, x12, w13, uxtw" (x 11) #xFFFFFFFF00000006)
(want "  nzcv" (a64-nzcv *cpu*) #b1000)
;; the logical immediates: DecodeBitMasks against the assembler's values
(setx 15 #xFFFFFFFFFFFFFFFF)
(run-word #x92089DEE 'and-log-imm-64) (want "and x14, x15, #0xff00ff00ff00ff00" (x 14) #xFF00FF00FF00FF00)
(setx 17 #x80000000)
(run-word #x32007A30 'orr-log-imm-32) (want "orr w16, w17, #0x7fffffff" (x 16) #xFFFFFFFF)
(setx 19 #xFFFFFFFFFFFFFFFF)
(run-word #xD200F272 'eor-log-imm-64) (want "eor x18, x19, #0x5555555555555555" (x 18) #xAAAAAAAAAAAAAAAA)
(setx 21 2)
(run-word #x720002B4 'ands-log-imm-32) (want "ands w20, w21, #1" (x 20) 0)
(want "  nzcv: Z" (a64-nzcv *cpu*) #b0100)
;; the logical shifted registers: ROR, an inversion
(setx 23 #xFFFFFFFFFFFFFFFF) (setx 24 #x80)
(run-word #x8AF81EF6 'bic-log-shift-64) (want "bic x22, x23, x24, ror #7" (x 22) #xFFFFFFFFFFFFFFFE)
(setx 26 0) (setx 27 #x40000000)
(run-word #x2A3B0759 'orn-log-shift-32) (want "orn w25, w26, w27, lsl #1" (x 25) #x7FFFFFFF)
;; the variable shifts: the count modulo the width
(setx 2 1) (setx 3 65)
(run-word #x9AC32041 'lslv-64) (want "lsl x1, x2, x3 (65)" (x 1) 2)
(setx 5 1) (setx 6 33)
(run-word #x1AC62CA4 'rorv-32) (want "ror w4, w5, w6 (33)" (x 4) #x80000000)
(setx 8 #x8000000000000000) (setx 9 63)
(run-word #x9AC92907 'asrv-64) (want "asr x7, x8, x9" (x 7) #xFFFFFFFFFFFFFFFF)
(setx 11 #xFFFFFFFF80000000) (setx 12 31)
(run-word #x1ACC256A 'lsrv-32) (want "lsr w10, w11, w12" (x 10) 1)
;; register 31: XZR as the destination of a flag setter (cmp), and as a source
(setx 31 #x2000) (setx 1 0)
(run1 'subs-addsub-imm-64 :rd 31 :rn 1 :imm12 1) (want "cmp x1, #1: the SP kept" (x 31) #x2000)
(want "  nzcv: N" (a64-nzcv *cpu*) #b1000)
(setx 2 #x1234)
(run1 'orr-log-shift-64 :rd 1 :rn 31 :rm 2) (want "orr x1, xzr, x2 (mov)" (x 1) #x1234)
;; the encodings the decode makes undefined
(run1 'add-addsub-shift-64 :rd 1 :rn 2 :rm 3 :shift 3) (want "add with ror: undefined" (a64-exc *cpu*) +exc-illegal+)
(run1 'add-addsub-shift-32 :rd 1 :rn 2 :rm 3 :imm6 32) (want "add w with imm6 32: undefined" (a64-exc *cpu*) +exc-illegal+)
(run1 'add-addsub-ext-64 :rd 1 :rn 2 :rm 3 :imm3 5) (want "add ext with imm3 5: undefined" (a64-exc *cpu*) +exc-illegal+)
(run1 'and-log-imm-64 :rd 1 :rn 2 :n 1 :imms 63) (want "and with all ones: undefined" (a64-exc *cpu*) +exc-illegal+)
(run1 'and-log-imm-32 :rd 1 :rn 2 :n 1 :imms 0) (want "and w with N 1: undefined" (a64-exc *cpu*) +exc-illegal+)
(setx 1 7)
(run1 'and-log-imm-32 :rd 1 :rn 2 :n 1 :imms 0) (want "  and nothing written" (x 1) 7)

;; ---- the wide moves: hw 0 and 3, MOVK keeps the other halves, a W write clears the top
(run-word #xD297DDE1 'movz-64) (want "movz x1, #0xbeef" (x 1) #xBEEF)
(run-word #xD2FBD5A2 'movz-64) (want "movz x2, #0xdead, lsl #48" (x 2) #xDEAD000000000000)
(run-word #x52A24683 'movz-32) (want "movz w3, #0x1234, lsl #16" (x 3) #x12340000)
(run-word #x92800004 'movn-64) (want "movn x4, #0" (x 4) #xFFFFFFFFFFFFFFFF)
(run-word #x12A00025 'movn-32) (want "movn w5, #1, lsl #16" (x 5) #xFFFEFFFF)
(setx 6 #x1111111111111111)
(run-word #xF2D95FC6 'movk-64) (want "movk x6, #0xcafe, lsl #32" (x 6) #x1111CAFE11111111)
(setx 7 #xAAAAAAAA12345678)
(run-word #x729FFFE7 'movk-32) (want "movk w7, #0xffff" (x 7) #x1234FFFF)
(run1 'movz-32 :rd 1 :hw 2 :imm16 1) (want "movz w with hw 2: undefined" (a64-exc *cpu*) +exc-illegal+)

;; ---- the bitfields (their aliases) and EXTR: shifts by 0 and by the width minus 1
(setx 9 #x8000000000000001)
(run-word #xD340FD28 'ubfm-64) (want "lsr x8, x9, #0" (x 8) #x8000000000000001)
(setx 11 3)
(run-word #xD341016A 'ubfm-64) (want "lsl x10, x11, #63" (x 10) #x8000000000000000)
(setx 13 #x8000000000000000)
(run-word #x937FFDAC 'sbfm-64) (want "asr x12, x13, #63" (x 12) #xFFFFFFFFFFFFFFFF)
(setx 15 #xFFFFFFFF80000000)
(run-word #x531F7DEE 'ubfm-32) (want "lsr w14, w15, #31" (x 14) 1)
(setx 17 #x12345678)
(run-word #xD3442E30 'ubfm-64) (want "ubfx x16, x17, #4, #8" (x 16) #x67)
(setx 19 #x80000000)
(run-word #x131C7E72 'sbfm-32) (want "asr w18, w19, #28" (x 18) #xFFFFFFF8)
(setx 20 #xFFFFFFFFFFFFFFFF) (setx 21 #x1234)
(run-word #xB3783EB4 'bfm-64) (want "bfi x20, x21, #8, #16" (x 20) #xFFFFFFFFFF1234FF)
(setx 22 #xFFFFFFFFFFFFFFFF) (setx 23 #x89ABCDEF)
(run-word #x33007EF6 'bfm-32) (want "bfxil w22, w23, #0, #32" (x 22) #x89ABCDEF)
(setx 25 #x80)
(run-word #x93401F38 'sbfm-64) (want "sxtb x24, w25" (x 24) #xFFFFFFFFFFFFFF80)
(setx 27 #xFFFFFFFF12345678)
(run-word #x53003F7A 'ubfm-32) (want "uxth w26, w27" (x 26) #x5678)
(setx 3 #x3333)
(run-word #x93C30041 'extr-64) (want "extr x1, x2, x3, #0" (x 1) #x3333)
(setx 5 1) (setx 6 #x8000000000000000)
(run-word #x93C6FCA4 'extr-64) (want "extr x4, x5, x6, #63" (x 4) 3)
(setx 8 1) (setx 9 #x80000000)
(run-word #x13897D07 'extr-32) (want "extr w7, w8, w9, #31" (x 7) 3)
(setx 11 1)
(run-word #x93CB056A 'extr-64) (want "ror x10, x11, #1" (x 10) #x8000000000000000)
(run1 'bfm-64 :rd 1 :rn 2 :n 0) (want "bfm x with N 0: undefined" (a64-exc *cpu*) +exc-illegal+)
(run1 'ubfm-32 :rd 1 :rn 2 :immr 32) (want "ubfm w with immr 32: undefined" (a64-exc *cpu*) +exc-illegal+)
(run1 'extr-64 :rd 1 :rn 2 :rm 3 :n 0) (want "extr x with N 0: undefined" (a64-exc *cpu*) +exc-illegal+)
(run1 'extr-32 :rd 1 :rn 2 :rm 3 :imms 32) (want "extr w with imms 32: undefined" (a64-exc *cpu*) +exc-illegal+)

(format t "~D encodings, ~D with semantics~%" (length (a64-encodings)) (length (isa-insns (find-isa 'a64))))
(format t "~:[FAIL~;PASS~]~%" (= *fails* 0))
