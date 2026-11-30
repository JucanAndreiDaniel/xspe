;; MIPS I encodings beyond enc.lisp's: every MIPS I instruction of mips1.lisp
;; assembled per model against LLVM's words, and decoded back
(in-package :isa.mips)

;; [LLVMMC] llvm-mc --triple=mipsel -mcpu=mips1 -show-encoding (LLVM 23.1.2),
;; ".set noreorder" then: "addi $3,$4,-5" "sub $5,$6,$7" "xori $8,$9,0xbeef"
;; "srl $10,$11,7" "sra $12,$13,31" "sllv $14,$15,$16" "srlv $17,$18,$19"
;; "srav $20,$21,$22" "slti $23,$24,-100" "sltiu $25,$26,-1" "mult $4,$5"
;; "multu $6,$7" "div $zero,$8,$9" "divu $zero,$10,$11" "mfhi $12" "mflo $13"
;; "mthi $14" "mtlo $15" "lb $2,-1($3)" "lbu $4,2($5)" "lh $6,-2($7)" "lhu
;; $8,4($9)" "lwl $10,3($11)" "lwr $12,0($13)" "sb $14,1($15)" "sh
;; $16,-4($17)" "swl $18,7($19)" "swr $20,4($21)" "blez $2,-8" "bgtz $3,16"
;; "bltz $4,-4" "bgez $5,8" "bltzal $6,12" "bgezal $7,-12" "jalr $31,$8"
;; "jalr $9,$10" "syscall 0x12345" "break 7" "mfc0 $2,$12" "mtc0 $3,$13"
;; (the "div $zero" form is the bare instruction, without the assembler's
;; divide-by-zero check). LLVM has no rfe: its word is [PSXSPX]'s ("CPU
;; Opcode Encoding": "010000|1|0000|...|010000 COP0 10h ;=RFE").
(defparameter *llvm-words1*
  '((addi 3 4 -5 #x2083fffb) (sub 5 6 7 #x00c72822) (xori 8 9 #xbeef #x3928beef)
    (srl 10 11 7 #x000b51c2) (sra 12 13 31 #x000d67c3) (sllv 14 15 16 #x020f7004)
    (srlv 17 18 19 #x02728806) (srav 20 21 22 #x02d5a007) (slti 23 24 -100 #x2b17ff9c)
    (sltiu 25 26 -1 #x2f59ffff) (mult 4 5 #x00850018) (multu 6 7 #x00c70019)
    (div 8 9 #x0109001a) (divu 10 11 #x014b001b) (mfhi 12 #x00006010) (mflo 13 #x00006812)
    (mthi 14 #x01c00011) (mtlo 15 #x01e00013) (lb 2 -1 3 #x8062ffff) (lbu 4 2 5 #x90a40002)
    (lh 6 -2 7 #x84e6fffe) (lhu 8 4 9 #x95280004) (lwl 10 3 11 #x896a0003)
    (lwr 12 0 13 #x99ac0000) (sb 14 1 15 #xa1ee0001) (sh 16 -4 17 #xa630fffc)
    (swl 18 7 19 #xaa720007) (swr 20 4 21 #xbab40004) (blez 2 -8 #x1840fffe)
    (bgtz 3 16 #x1c600004) (bltz 4 -4 #x0480ffff) (bgez 5 8 #x04a10002)
    (bltzal 6 12 #x04d00003) (bgezal 7 -12 #x04f1fffd) (jalr 31 8 #x0100f809)
    (jalr 9 10 #x01404809) (syscall #x12345 #x0048d14c) (break 7 0 #x0007000d)
    (mfc0 2 12 #x40026000) (mtc0 3 13 #x40836800) (rfe #x42000010)))

(dolist (m (mips-models))
  (let ((isa (mips-model-isa m)) (decode (intern (format nil "~A-DECODE" m) :isa.mips))
        (n 0) (skipped nil))
    (dolist (x *llvm-words1*)
      (let* ((insn (car x)) (want (car (last x)))
             ;; the R5900's mult/multu name rd too: LLVM's r5900 "mult $4,$5"
             ;; is the same word, rd = 0
             (ops (if (and (member insn '(mult multu))
                           (= (length (cdr (insn-asm (find insn (isa-insn-list isa) :key #'insn-name
                                                            :from-end nil))))
                              3))
                      (cons 0 (butlast (cdr x)))
                      (butlast (cdr x)))))
        (if (not (member insn (isa-insn-list isa) :key #'insn-name))
            (push insn skipped)
            (let ((w (car (mips-assemble m (list (cons insn ops)) 0))))
              (unless (= w want)
                (error "~(~A~) ~(~A~): assembled ~8,'0X, LLVM ~8,'0X" m insn w want))
              (unless (= (funcall decode w) (insn-index (find-insn isa insn)))
                (error "~(~A~) ~8,'0X does not decode as ~(~A~)" m w insn))
              (incf n)))))
    (format t "~(~A~): ~D MIPS I words as LLVM's, decoded back; not in the model: ~(~{~A~^ ~}~)~%"
            m n (reverse skipped))))
