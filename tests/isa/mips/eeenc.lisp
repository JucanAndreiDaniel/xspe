;; R5900 encodings against two references apart from binutils (whose table
;; gen/opcodes.lisp comes from): LLVM's assembler for what LLVM's r5900 has
;; (MIPS III and MIPS IV's movn/movz), and PCSX2's decode tables
;; (pcsx2.lisp) for every R5900 instruction with semantics, the EE's own
;; (MMI, COP0, FPU, VU0 macro mode) included.
(in-package :isa.mips)

;; [LLVMMC] llvm-mc --triple=mips64el -mcpu=r5900 -show-encoding (LLVM
;; 23.1.2; movn, movz with -mcpu=mips4, which r5900 does not enable in LLVM):
;; "dadd $3,$4,$5" "daddu $6,$7,$8" "daddi $9,$10,-7" "daddiu $11,$12,1000"
;; "dsub $13,$14,$15" "dsubu $16,$17,$18" "dsll $2,$3,5" "dsrl $4,$5,31"
;; "dsra $6,$7,1" "dsll32 $8,$9,3" "dsrl32 $10,$11,0" "dsra32 $12,$13,31"
;; "dsllv $14,$15,$16" "dsrlv $17,$18,$19" "dsrav $20,$21,$22" "movn
;; $2,$3,$4" "movz $5,$6,$7" "ld $8,-16($29)" "sd $9,24($29)" "lwu
;; $10,4($4)" "ldl $11,7($5)" "ldr $12,0($5)" "sdl $13,15($6)" "sdr
;; $14,8($6)", then at #x00400000 ".set noreorder" "beql $1,$2,-8" "bnel
;; $3,$4,16" "blezl $5,12" "bgtzl $6,-4" "bltzl $7,8" "bgezl $8,8"
;; "bltzall $9,8" "bgezall $10,-8" "teq $1,$2,7" "tne $3,$4,0" "tge
;; $5,$6,0" "tgeu $7,$8,0" "tlt $9,$10,0" "tltu $11,$12,0" "teqi $13,-1"
;; "tnei $14,5" "tgei $15,-32768" "tgeiu $16,32767" "tlti $17,0" "tltiu
;; $18,1" "sync" "pref 0,64($4)" "cache 0x18,0($5)" "div $0,$9,$10" "divu
;; $0,$11,$12".
(defparameter *llvm-ee-words*
  '(#x0085182c #x00e8302d #x6149fff9 #x658b03e8 #x01cf682e #x0232802f #x00031178 #x000527fa
    #x0007307b #x000940fc #x000b503e #x000d67ff #x020f7014 #x02728816 #x02d5a017 #x0064100b
    #x00c7280a #xdfa8fff0 #xffa90018 #x9c8a0004 #x68ab0007 #x6cac0000 #xb0cd000f #xb4ce0008
    #x5022fffe #x54640004 #x58a00003 #x5cc0ffff #x04e20002 #x05030002 #x05320002 #x0553fffe
    #x002201f4 #x00640036 #x00a60030 #x00e80031 #x012a0032 #x016c0033 #x05acffff #x05ce0005
    #x05e88000 #x06097fff #x062a0000 #x064b0001 #x0000000f #xcc800040 #xbcb80000 #x012a001a
    #x016c001b))

(defparameter *ee-program*
  '((dadd 3 4 5) (daddu 6 7 8) (daddi 9 10 -7) (daddiu 11 12 1000) (dsub 13 14 15) (dsubu 16 17 18)
    (dsll 2 3 5) (dsrl 4 5 31) (dsra 6 7 1) (dsll32 8 9 3) (dsrl32 10 11 0) (dsra32 12 13 31)
    (dsllv 14 15 16) (dsrlv 17 18 19) (dsrav 20 21 22) (movn 2 3 4) (movz 5 6 7)
    (ld 8 -16 29) (sd 9 24 29) (lwu 10 4 4) (ldl 11 7 5) (ldr 12 0 5) (sdl 13 15 6) (sdr 14 8 6)
    (beql 1 2 -8) (bnel 3 4 16) (blezl 5 12) (bgtzl 6 -4) (bltzl 7 8) (bgezl 8 8)
    (bltzall 9 8) (bgezall 10 -8)
    (teq 1 2 7) (tne 3 4 0) (tge 5 6 0) (tgeu 7 8 0) (tlt 9 10 0) (tltu 11 12 0)
    (teqi 13 -1) (tnei 14 5) (tgei 15 -32768) (tgeiu 16 32767) (tlti 17 0) (tltiu 18 1)
    (sync) (pref 0 64 4) (cache #x18 0 5) (div 9 10) (divu 11 12)))

(let ((words (mips-assemble :r5900 *ee-program* (- #x00400000 (* 4 24)))))
  (format t "r5900 assembler (MIPS III):~{ ~8,'0X~}~%" words)
  (loop for w in words for l in *llvm-ee-words* for x in *ee-program*
        unless (= w l)
          do (error "r5900 ~(~A~): ~8,'0X, LLVM ~8,'0X" (car x) w l)))

;; Every R5900 instruction with semantics, on random fields, decoded by
;; PCSX2's tables. PCSX2 names some differently: one opcode for several
;; binutils names (mfc0 for the debug and counter moves, pmfhl for its five
;; formats), the condition and conversion names of COP1, VU0's suffixes.
(defparameter *pcsx2-names*
  '((mfps . "MFC0") (mfpc . "MFC0") (mfiab . "MFC0") (mfiabm . "MFC0") (mfdab . "MFC0")
    (mfdabm . "MFC0") (mfdvb . "MFC0") (mfdvbm . "MFC0")
    (mtps . "MTC0") (mtpc . "MTC0") (mtiab . "MTC0") (mtiabm . "MTC0") (mtdab . "MTC0")
    (mtdabm . "MTC0") (mtdvb . "MTC0") (mtdvbm . "MTC0")
    (sync.p . "SYNC")
    (pmfhl.lw . "PMFHL") (pmfhl.uw . "PMFHL") (pmfhl.slw . "PMFHL") (pmfhl.lh . "PMFHL")
    (pmfhl.sh . "PMFHL") (pmthl.lw . "PMTHL")
    (c.f.s . "C_F") (c.eq.s . "C_EQ") (c.lt.s . "C_LT") (c.le.s . "C_LE")
    (cvt.s.w . "CVT_S") (trunc.w.s . "CVT_W")
    (cfc2.i . "CFC2") (ctc2.i . "CTC2") (qmfc2.i . "QMFC2") (qmtc2.i . "QMTC2")
    (vclipw.xyz . "VCLIPW") (vopmula.xyz . "VOPMULA") (vopmsub.xyz . "VOPMSUB")
    (vilwr.x . "VILWR") (vilwr.y . "VILWR") (vilwr.z . "VILWR") (vilwr.w . "VILWR")
    (viswr.x . "VISWR") (viswr.y . "VISWR") (viswr.z . "VISWR") (viswr.w . "VISWR")))

(let ((n 0) (seed 11) (isa (mips-model-isa :r5900)))
  (flet ((rnd (bits)
           (setq seed (mod (+ (* seed 1103515245) 12345) 2147483648))
           (ldb (byte bits 0) (ash seed -3))))
    (dolist (i (isa-insn-list isa))
      (let ((want (or (cdr (assoc (insn-name i) *pcsx2-names*))
                      (substitute #\_ #\. (symbol-name (insn-name i))))))
        (dotimes (k 8)
          (let* ((plist (loop for (f pos w) in (insn-fields i)
                              append (list (intern (symbol-name f) :keyword) (rnd w))))
                 (word (apply #'isa-encode isa (insn-name i) plist))
                 (got (pcsx2-decode word)))
            (unless (string-equal got want)
              (error "r5900 ~(~A~) ~8,'0X: PCSX2 decodes ~A" (insn-name i) word got))
            (incf n)))))
    (format t "r5900: ~D instructions with semantics, ~D words decoded by PCSX2's tables as named~%"
            (length (isa-insn-list isa)) n)))
