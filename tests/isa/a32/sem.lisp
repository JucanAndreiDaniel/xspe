;; A32 on sample values. Each case is a word that llvm-mc (LLVM 23.1.5,
;; --triple=armv8a -show-encoding) gave for the assembly above it, or the
;; fields of one it refuses (an UNPREDICTABLE encoding), decoded by the
;; description and run once by the step at the pc 0x1000; the values are
;; the Arm ARM's rules (the Sail of sail-arm's instrs32.sail, which
;; gen/stubs.lisp quotes), worked out by hand. The state carries over from
;; one case to the next, as a program's would.
(in-package :isa.a32)

(defvar *fails* 0)
(defvar *cpu* (make-arm))
(defconstant +p+ #x1000)

(defun want (what got expected)
  (format t "~44A ~8,'0X~:[  WRONG, want ~8,'0X~;~]~%" what got (= got expected) expected)
  (unless (= got expected) (incf *fails*)))

(defun rr (n) (aref (arm-r *cpu*) n))
(defun setr (n v) (setf (aref (arm-r *cpu*) n) v))
(defun nzcv () (ldb (byte 4 28) (arm-cpsr *cpu*)))
(defun flags (v) (setf (arm-cpsr *cpu*) (dpb v (byte 4 28) (arm-cpsr *cpu*))))
(defun qbit () (ldb (byte 1 27) (arm-cpsr *cpu*)))
(defun ge () (ldb (byte 4 16) (arm-cpsr *cpu*)))
(defun setr-ge (v) (setf (arm-cpsr *cpu*) (dpb v (byte 4 16) (arm-cpsr *cpu*))))
(defun tbit () (ldb (byte 1 5) (arm-cpsr *cpu*)))
(defun setr-cpsr (v) (setf (arm-cpsr *cpu*) v))
(defun wmem (n a v) (declare (ignore n)) (mem-write 32 a v :le))
(defun rmem (n a) (declare (ignore n)) (mem-read 32 a :le))

;; WORD must decode as NAME; run it at +P+ in A32 by the step
(defun run (word name)
  (let ((i (a32-decode word)))
    (unless (= i (insn-index (find name (isa-insns (find-isa 'a32)) :key #'insn-name)))
      (format t "~8,'0X does not decode as ~A~%" word name)
      (incf *fails*)))
  (setf (arm-cpsr *cpu*) (dpb 0 (byte 1 5) (arm-cpsr *cpu*)))
  (setf (arm-exc *cpu*) 0 (arm-pc *cpu*) +p+)
  (wmem 32 +p+ word)
  (arm-step *cpu*))

;;; ---- data processing
;; add r1, r2, #1
(setr 2 5)
(run #xE2821001 'add-i-a1)
(want "add r1, r2, #1: r1" (rr 1) 6)
;; adds r3, r4, r5, lsl #3
(setr 4 #x7FFFFFF8) (setr 5 1)
(run #xE0943185 'add-r-a1)
(want "adds r3, r4, r5, lsl #3: r3" (rr 3) #x80000000)
(want "  nzcv: N V" (nzcv) #b1001)
;; subs r6, r7, r8, asr r9
(setr 7 5) (setr 8 #x80000000) (setr 9 31)
(run #xE0576958 'sub-rr-a1)
(want "subs r6, r7, r8, asr r9: r6" (rr 6) 6)
(want "  nzcv: 5 - (-1) borrows" (nzcv) #b0000)
;; subs r6, r7, r7
(setr 7 9)
(run #xE0576007 'sub-r-a1)
(want "  nzcv: Z C" (nzcv) #b0110)
;; rsb r0, r1, #0
(setr 1 1)
(run #xE2610000 'rsb-i-a1)
(want "rsb r0, r1, #0: r0 = -1" (rr 0) #xFFFFFFFF)
;; adc r0, r1, r2
(setr 1 1) (setr 2 2) (flags #b0010)
(run #xE0A10002 'adc-r-a1)
(want "adc r0, r1, r2: r0 (C 1)" (rr 0) 4)
;; sbc r0, r1, r2
(setr 1 5) (setr 2 2) (flags #b0000)
(run #xE0C10002 'sbc-r-a1)
(want "sbc r0, r1, r2: r0 (C 0)" (rr 0) 2)
;; rscs r0, r1, r2
(setr 1 1) (setr 2 1) (flags #b0010)
(run #xE0F10002 'rsc-r-a1)
(want "rscs r0, r1, r2: r0" (rr 0) 0)
(want "  nzcv: Z C" (nzcv) #b0110)
;; cmn r1, #1
(setr 1 #xFFFFFFFF)
(run #xE3710001 'cmn-i-a1)
(want "  nzcv: Z C" (nzcv) #b0110)
;; cmp r1, r2, lsl r3
(setr 1 0) (setr 2 1) (setr 3 31)
(run #xE1510312 'cmp-rr-a1)
(want "  nzcv: 0 - 2^31: N V" (nzcv) #b1001)
;; movs r0, r1, lsr #32
(setr 1 #x80000000) (flags #b0001)
(run #xE1B00021 'mov-r-a1)
(want "movs r0, r1, lsr #32: r0" (rr 0) 0)
(want "  nzcv: Z C, V kept" (nzcv) #b0111)
;; movs r0, r1, rrx
(setr 1 2) (flags #b0010)
(run #xE1B00061 'mov-r-a1)
(want "movs r0, r1, rrx: r0" (rr 0) #x80000001)
(want "  nzcv: N, C from bit 0" (nzcv) #b1000)
;; movs r0, r1, asr #32
(setr 1 #x80000000)
(run #xE1B00041 'mov-r-a1)
(want "movs r0, r1, asr #32: r0" (rr 0) #xFFFFFFFF)
(want "  nzcv: N C" (nzcv) #b1010)
;; movs r0, r1, lsl r2
(setr 1 3) (setr 2 32)
(run #xE1B00211 'mov-rr-a1)
(want "movs r0, r1, lsl r2: r0 (by 32)" (rr 0) 0)
(want "  nzcv: Z, C bit 0" (nzcv) #b0110)
;; movs r0, r1, lsl r2
(setr 1 3) (setr 2 33)
(run #xE1B00211 'mov-rr-a1)
(want "movs r0, r1, lsl r2: r0 (by 33)" (rr 0) 0)
(want "  nzcv: Z, C 0" (nzcv) #b0100)
;; movs r0, r1, ror r2
(setr 1 #x80000001) (setr 2 32)
(run #xE1B00271 'mov-rr-a1)
(want "movs r0, r1, ror r2: r0 (by 32)" (rr 0) #x80000001)
(want "  nzcv: N C" (nzcv) #b1010)
;; movs r0, r1, lsr r2
(setr 1 5) (setr 2 256) (flags #b0010)
(run #xE1B00231 'mov-rr-a1)
(want "movs r0, r1, lsr r2: r0 (Rs 256: by 0)" (rr 0) 5)
(want "  nzcv: C kept" (nzcv) #b0010)
;; ands r0, r1, #0xff000000
(setr 1 #xF0000000)
(run #xE21104FF 'and-i-a1)
(want "ands r0, r1, #0xff000000: r0" (rr 0) #xF0000000)
(want "  nzcv: N, C of the rotation" (nzcv) #b1010)
;; ands r0, r1, #0xff
(setr 1 #x100) (flags #b0011)
(run #xE21100FF 'and-i-a1)
(want "ands r0, r1, #0xff: r0" (rr 0) 0)
(want "  nzcv: Z, C V kept" (nzcv) #b0111)
;; bic r0, r1, #15
(setr 1 #xFF)
(run #xE3C1000F 'bic-i-a1)
(want "bic r0, r1, #15: r0" (rr 0) #xF0)
;; mvn r0, #0
(run #xE3E00000 'mvn-i-a1)
(want "mvn r0, #0: r0" (rr 0) #xFFFFFFFF)
;; eor r0, r1, r2, ror #4
(setr 1 #xF0000000) (setr 2 #xF)
(run #xE0210262 'eor-r-a1)
(want "eor r0, r1, r2, ror #4: r0" (rr 0) 0)
;; orr r0, r1, r2
(setr 1 #xF0) (setr 2 #x0F)
(run #xE1810002 'orr-r-a1)
(want "orr r0, r1, r2: r0" (rr 0) #xFF)
;; teq r1, r2
(setr 1 7) (setr 2 7) (flags 0)
(run #xE1310002 'teq-r-a1)
(want "  nzcv: Z" (nzcv) #b0100)
;; tst r1, #0x80000000
(setr 1 #x80000000) (flags #b0001)
(run #xE3110102 'tst-i-a1)
(want "  nzcv: N C, V kept" (nzcv) #b1011)
;; add r0, pc, #4
(run #xE28F0004 'adr-a1)
(want "add r0, pc, #4: r0: pc + 8 + 4" (rr 0) #x100C)
;; adr r0, #-8
(run #xE24F0008 'adr-a2)
(want "adr r0, #-8: r0: pc + 8 - 8" (rr 0) #x1000)
;; add r0, sp, #16
(setr 13 #x8000)
(run #xE28D0010 'add-sp-i-a1)
(want "add r0, sp, #16: r0" (rr 0) #x8010)
;; sub sp, sp, r1, lsl #2
(setr 13 #x8000) (setr 1 4)
(run #xE04DD101 'sub-sp-r-a1)
(want "sub sp, sp, r1, lsl #2: sp" (rr 13) #x7FF0)
;; movw r0, #0xbeef
(setr 0 #x12345678)
(run #xE30B0EEF 'mov-i-a2)
(want "movw r0, #0xbeef: r0" (rr 0) #xBEEF)
;; movt r0, #0xdead
(setr 0 #x12345678)
(run #xE34D0EAD 'movt-a1)
(want "movt r0, #0xdead: r0" (rr 0) #xDEAD5678)
;; mov pc, r1
(setr 1 #x2001)
(run #xE1A0F001 'mov-r-a1)
(want "mov pc, r1: npc: interworking" (arm-pc *cpu*) #x2000)
(want "  T" (tbit) 1)
;; addeq r1, r2, #1
(setr 1 0) (setr 2 5) (flags #b0000)
(run #x02821001 'add-i-a1)
(want "addeq r1, r2, #1: r1: the condition fails" (rr 1) 0)
(want "  pc" (arm-pc *cpu*) #x1004)
;; addhi r1, r2, #1
(setr 2 5) (flags #b0010)
(run #x82821001 'add-i-a1)
(want "addhi r1, r2, #1: r1: C and not Z" (rr 1) 6)
;; addgt r1, r2, #1
(setr 1 0) (setr 2 5) (flags #b1000)
(run #xC2821001 'add-i-a1)
(want "addgt r1, r2, #1: r1: N /= V" (rr 1) 0)
;; add r0, r1, r2, lsl r15
(setr 0 7)
(run #xE0810F12 'add-rr-a1)
(want "add r0, r1, r2, lsl r15: Rs 15: unpredictable" (arm-exc *cpu*) +exc-unpredictable+)
(want "  r0 kept" (rr 0) 7)
;; subs pc, lr, #4
(setr 14 #x2000)
(run #xE25EF004 'sub-i-a1)
(want "subs pc, lr, #4: an exception return at EL0" (arm-exc *cpu*) +exc-unpredictable+)

(format t "~D A32 encodings, ~D with semantics~%"
        (count 'a32 (a32-encodings) :key #'third) (length (isa-insns (find-isa 'a32))))
(format t "~:[FAIL~;PASS~]~%" (= *fails* 0))
