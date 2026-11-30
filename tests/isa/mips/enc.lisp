;; MIPS encodings, per model: the generated table, the assembler and the
;; run-time encoders against an independent assembler, and the decoder
(in-package :isa.mips)

(dolist (m (mips-models))
  (let ((all (mips-encodings m)) (sem (isa-insn-list (mips-model-isa m))))
    (format t "~(~A~): encodings ~D, with semantics ~D~%" m (length all) (length sem))
    (dolist (i sem)
      (format t "  ~(~8A~) ~A ~(~{~A~^ ~}~)~%" (insn-name i) (insn-encoding i) (insn-asm i)))))

;; The expected words are LLVM's ([LLVMMC]: llvm-mc --triple=mipsel
;; -mcpu=mips1 and --triple=mips64el -mcpu=r5900 -show-encoding, LLVM
;; 23.1.2, the same words for both), an assembler written apart from
;; binutils: "add $3,$4,$5" "addu $6,$7,$8" "addiu $9,$10,-7" "subu
;; $11,$12,$13" "and $14,$15,$16" "or $17,$18,$19" "xor $20,$21,$22" "nor
;; $23,$24,$25" "andi $2,$3,0xff00" "ori $4,$5,0x1234" "lui $6,0x8001" "sll
;; $7,$8,5" "slt $9,$10,$11" "sltu $12,$13,$14" "lw $15,-16($29)" "sw
;; $16,40($29)", then at #x00400000 ".set noreorder" "bne $1,$0,-8" "beq
;; $2,$3,16" "j 0x00400010" "jal 0x00400020" "jr $31".
(defparameter *llvm-words*
  '(#x00851820 #x00e83021 #x2549fff9 #x018d5823 #x01f07024 #x02538825 #x02b6a026 #x0319b827
    #x3062ff00 #x34a41234 #x3c068001 #x00083940 #x014b482a #x01ae602b #x8faffff0 #xafb00028
    #x1420fffe #x10430004 #x08100004 #x0c100008 #x03e00008))

(defparameter *program*
  '((add 3 4 5) (addu 6 7 8) (addiu 9 10 -7) (subu 11 12 13) (and 14 15 16) (or 17 18 19)
    (xor 20 21 22) (nor 23 24 25) (andi 2 3 #xff00) (ori 4 5 #x1234) (lui 6 #x8001) (sll 7 8 5)
    (slt 9 10 11) (sltu 12 13 14) (lw 15 -16 29) (sw 16 40 29)
    (bne 1 0 -8) (beq 2 3 16) (j #x00400010) (jal #x00400020) (jr 31)))

(dolist (m (mips-models))
  (let ((words (mips-assemble m *program* (- #x00400000 64))))
    (format t "~(~A~) assembler:~{ ~8,'0X~}~%" m words)
    (unless (equal words *llvm-words*) (error "~(~A~): the assembler's words are not LLVM's" m))
    ;; the encoders take the fields MSB first: addu is rs rt rd
    (let ((enc (list (funcall (mips-encoder-name m 'addu) 7 8 6)
                     (funcall (mips-encoder-name m 'addiu) 10 9 (ldb (byte 16 0) -7))
                     (funcall (mips-encoder-name m 'lw) 29 15 (ldb (byte 16 0) -16))
                     (funcall (mips-encoder-name m 'j) #x100004))))
      (format t "~(~A~) encoders:~{ ~8,'0X~}~%" m enc)
      (unless (equal enc (list (nth 1 *llvm-words*) (nth 2 *llvm-words*) (nth 14 *llvm-words*)
                               (nth 18 *llvm-words*)))
        (error "~(~A~): the encoders' words are not LLVM's" m)))
    ;; the decoder finds each one
    (loop for w in words for x in *program*
          do (unless (eql (funcall (intern (format nil "~A-DECODE" m) :isa.mips) w)
                          (insn-index (find-insn (mips-model-isa m) (car x))))
               (error "~(~A~): ~8,'0X does not decode as ~(~A~)" m w (car x))))))

;; random fields: encode, decode, the same fields. A catch-all encoding (the
;; R3000A's c2, any COP2 command) decodes as the more specific instruction
;; that also has the word (a GTE command), and an alias as specific as its
;; twin may decode as the twin (the R5900's mfps 0 is mfc0 $25, the
;; performance counter control register): counted as shadowed.
(dolist (m (mips-models))
  (let ((ok 0) (shadowed 0) (seed 7) (isa (mips-model-isa m))
        (decode (intern (format nil "~A-DECODE" m) :isa.mips)))
    (flet ((rnd (bits)
             (setq seed (mod (+ (* seed 1103515245) 12345) 2147483648))
             (ldb (byte bits 0) (ash seed -3))))
      (dolist (i (isa-insn-list isa))
        (dotimes (k 20)
          (let* ((plist (loop for (f pos w) in (insn-fields i)
                              append (list (intern (symbol-name f) :keyword) (rnd w))))
                 (word (apply #'isa-encode isa (insn-name i) plist))
                 (j (find (funcall decode word) (isa-insn-list isa) :key #'insn-index)))
            (cond ((and (eq j i) (equal (isa-fields-of isa (insn-name i) word) plist))
                   (incf ok))
                  ((and j (= (logand word (insn-mask j)) (insn-match j))
                        (>= (logcount (insn-mask j)) (logcount (insn-mask i))))
                   (incf shadowed))
                  (t (error "~(~A~) ~(~A~) ~S: ~8,'0X does not decode back" m (insn-name i) plist word)))))))
    (format t "~(~A~) round trips: ~D, decoded as another instruction with the word: ~D~%" m ok shadowed)))

;; the same name, different encodings: the R5900's mult writes rd too
(format t "mult: r3000a ~A, r5900 ~A~%" (mips-encoding 'mult :r3000a) (mips-encoding 'mult :r5900))
