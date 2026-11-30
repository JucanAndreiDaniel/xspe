;; The GTE (gte.lisp) on values computed by hand from [PSXSPX] "Geometry
;; Transformation Engine (GTE)": the encodings (Sony's command words and the
;; moves), the register quirks (sign and zero extension, SXYP, IRGB/ORGB,
;; LZCS/LZCR, FLAG and its bit 31), mfc2's delay, lwc2/swc2, SR.CU2, bc2f/bc2t,
;; the division's table, and commands on small inputs whose results follow
;; from the formulas (the random cases are mips_gtediff's).
(in-package :isa.mips)

(defvar *fails* 0)

(defun want (what got expected)
  (format t "~44A ~8,'0X~:[  WRONG, want ~8,'0X~;~]~%" what got (= got expected) expected)
  (unless (= got expected) (incf *fails*)))

(defun gte-clear (cpu)
  (dotimes (i 32) (setf (aref (mips-cop2d cpu) i) 0 (aref (mips-cop2c cpu) i) 0))
  (setf (aref (mips-cop0 cpu) 12) #x40000000))

(defun gte-run (cpu word)
  "execute WORD (a COP2 instruction) at #x1000"
  (mips-reset cpu #x1000)
  (r3000a-execute cpu word))

(defun cmd (name &rest fields)
  (apply #'isa-encode 'r3000a name fields))

(defun w32 (v) (ldb (byte 32 0) v))
(defun xy (x y) (logior (ldb (byte 16 0) x) (ash (ldb (byte 16 0) y) 16)))

;;; ---- encodings ------------------------------------------------------------------------

;; "COP2 0180001h - RTPS" ...: Sony's words (the fake number in bits 20-24)
;; decode as their command; so does Wipeout 2097's NCLIP 0140006h
(let ((decode #'r3000a-decode))
  (dolist (x '((rtps #x0180001) (rtpt #x0280030) (nclip #x1400006) (avsz3 #x158002D)
               (avsz4 #x168002E) (mvmva #x0400012) (sqr #x0A00428) (op #x170000C)
               (ncs #x0C8041E) (nct #x0D80420) (nccs #x108041B) (ncct #x118043F)
               (ncds #x0E80413) (ncdt #x0F80416) (cc #x138041C) (cdp #x1280414)
               (dcpl #x0680029) (dpcs #x0780010) (dpct #x0F8002A) (intpl #x0980011)
               (gpf #x190003D) (gpl #x1A0003E) (nclip #x0140006) (c2 #x0000000) (c2 #x1FFFFC2)))
    (let ((w (logior #x4A000000 (second x))))
      (unless (= (funcall decode w) (insn-index (find-insn 'r3000a (first x))))
        (incf *fails*)
        (format t "~8,'0X does not decode as ~(~A~)  WRONG~%" w (first x)))))
  ;; the moves: [LLVMMC] llvm-mc --triple=mipsel -mcpu=mips1 (LLVM 23.1.2) "mfc2
  ;; $4,$5" "mtc2 $6,$7" "lwc2 $10,8($11)" "swc2 $12,-4($13)"; cfc2/ctc2 (LLVM
  ;; has none for mips1) from [PSXSPX] "Coprocessor Opcode/Parameter Encoding":
  ;; 0100nn|0|0010|rt|rd|0 and 0100nn|0|0110|rt|rd|0
  (let ((words (mips-assemble :r3000a '((mfc2 4 5) (mtc2 6 7) (lwc2 10 8 11) (swc2 12 -4 13)
                                         (cfc2 8 31) (ctc2 9 30))
                              0)))
    (want "mfc2 $4,$5" (first words) #x48042800)
    (want "mtc2 $6,$7" (second words) #x48863800)
    (want "lwc2 $10,8($11)" (third words) #xC96A0008)
    (want "swc2 $12,-4($13)" (fourth words) #xE9ACFFFC)
    (want "cfc2 $8,$31" (fifth words) (logior #x48400000 (ash 8 16) (ash 31 11)))
    (want "ctc2 $9,$30" (sixth words) (logior #x48C00000 (ash 9 16) (ash 30 11))))
  (want "assembled rtps 1 1 (fake number 0)" (car (mips-assemble :r3000a '((rtps 1 1)) 0)) #x4A080401)
  (want "assembled mvmva 1 0 3 3 0" (car (mips-assemble :r3000a '((mvmva 1 0 3 3 0)) 0)) #x4A09E012))

;;; ---- the division table ------------------------------------------------------------------

;; "unr_table[000h..100h] consists of following values: FFh,FDh,FBh ..."
(dolist (x '((0 #xFF) (1 #xFD) (#x3F #x9A) (#x40 #x99) (#x76 #x5D) (#x77 #x5D) (#x80 #x54)
             (#xC0 #x24) (#xFE #x00) (#xFF #x00) (#x100 #x00)))
  (want (format nil "unr_table[~X]" (first x)) (aref *gte-unr* (first x)) (second x)))

(let ((cpu (make-mips)))
  (flet ((d (n) (gte-read cpu n))
         (wr (n v) (gte-write cpu n (w32 v))))
    ;; ---- registers ------------------------------------------------------------------------
    (gte-clear cpu)
    (wr 1 #x12348765) (want "VZ0 sign-extends" (d 1) #xFFFF8765)
    (wr 9 #x00017FFF) (want "IR1 sign-extends" (d 9) #x7FFF)
    (wr 7 #x12345678) (want "OTZ zero-extends" (d 7) #x5678)
    (wr 19 #xFFFF8000) (want "SZ3 zero-extends" (d 19) #x8000)
    (wr 58 #x8000) (want "H reads sign-extended" (d 58) #xFFFF8000)
    (wr 36 #x00018000) (want "RT33 sign-extends" (d 36) #xFFFF8000)
    (wr 37 #x12345678) (want "TRX: 32 bits" (d 37) #x12345678)
    (wr 23 #xCAFEBABE) (want "RES1 reads back" (d 23) #xCAFEBABE)
    ;; "writing to SXYP moves SXY2/SXY1 to SXY1/SXY0"; SXYP reads SXY2
    (wr 12 1) (wr 13 2) (wr 14 3) (wr 15 4)
    (want "SXYP push: SXY0" (d 12) 2)
    (want "SXYP push: SXY1" (d 13) 3)
    (want "SXYP push: SXY2" (d 14) 4)
    (want "SXYP reads SXY2" (d 15) 4)
    (wr 14 5) (want "a write to SXY2 moves nothing" (d 13) 3)
    ;; IRGB: "multiplied by 80h, and written to IR1" ...; ORGB: "IR1 divided by
    ;; 80h, saturated to +00h..+1Fh"
    (wr 28 #xFFFF7C1F)
    (want "IRGB -> IR1" (d 9) #xF80)
    (want "IRGB -> IR2" (d 10) 0)
    (want "IRGB -> IR3" (d 11) #xF80)
    (want "ORGB" (d 29) #x7C1F)
    (want "IRGB reads as ORGB" (d 28) #x7C1F)
    (wr 9 -1) (wr 10 #x7FFF) (wr 11 #x100)
    (want "ORGB saturates: -1 -> 0, 7FFFh -> 1Fh" (d 29) (logior 0 (ash #x1F 5) (ash 2 10)))
    (wr 29 0) (want "ORGB is read only" (d 29) (logior 0 (ash #x1F 5) (ash 2 10)))
    ;; LZCR: "the leading 0 count of LZCS if LZCS is positive and the leading
    ;; 1 count of LZCS if LZCS is negative ... range 1..32"
    (dolist (x '((0 32) (1 31) (#x7FFFFFFF 1) (#x80000000 1) (#xF0000000 4) (#xFFFFFFFF 32) (#x00012345 15)))
      (wr 30 (first x))
      (want (format nil "LZCS ~8,'0X: LZCR" (first x)) (d 31) (second x)))
    (wr 31 7) (want "LZCR is read only" (d 31) 15)
    ;; FLAG: bits 12-30 writable, 31 = bits 30-23 | 18-13
    (wr 63 #xFFFFFFFF) (want "FLAG all set" (d 63) #xFFFFF000)
    (wr 63 #x00401000) (want "FLAG bits 22, 12: no error bit" (d 63) #x00401000)
    (wr 63 #x00040000) (want "FLAG bit 18: error bit" (d 63) #x80040000)
    ;; ---- moves in a program: mfc2's delay, lwc2, swc2, cfc2, ctc2 -----------------------
    (gte-clear cpu)
    (setf (aref (mips-gpr cpu) 1) #x11112222 (aref (mips-gpr cpu) 2) 9)
    (mips-store 32 #x2000 #x0000ABCD)
    (mips-load-program :r3000a '((mtc2 1 0) (ctc2 1 5) (mfc2 2 0) (addu 3 2 0) (addu 4 2 0)
                                 (lui 5 0) (lwc2 9 #x2000 5) (swc2 9 #x2004 5) (cfc2 6 5) (sll 0 0 0))
                       #x1000)
    (mips-reset cpu #x1000)
    (r3000a-run cpu #x1028 100)
    (want "mtc2 VXY0" (d 0) #x11112222)
    (want "ctc2 TRX" (d 37) #x11112222)
    (want "mfc2: the next instruction sees the old" (aref (mips-gpr cpu) 3) 9)
    (want "mfc2: then the new" (aref (mips-gpr cpu) 4) #x11112222)
    (want "lwc2 IR1 (sign-extends)" (d 9) #xFFFFABCD)
    (want "swc2 IR1" (mips-load 32 #x2004) #xFFFFABCD)
    (want "cfc2 TRX" (aref (mips-gpr cpu) 6) #x11112222)
    ;; SR.CU2 clear: coprocessor unusable, CE 2
    (setf (aref (mips-cop0 cpu) 12) 0 (aref (mips-cop0 cpu) 13) 0)
    (gte-run cpu (cmd 'mfc2 :rt 2 :rd 0))
    (want "mfc2 without CU2: CpU" (mips-exc cpu) +exc-cpu+)
    (want "mfc2 without CU2: CE 2" (aref (mips-cop0 cpu) 13) (ash 2 28))
    (gte-run cpu (cmd 'rtps :sf 1)) (want "rtps without CU2: CpU" (mips-exc cpu) +exc-cpu+)
    ;; "jt cop2flg: jump never; jf: jump always"
    (setf (aref (mips-cop0 cpu) 12) #x40000000)
    (gte-run cpu (cmd 'bc2f :offset 4)) (want "bc2f: taken" (mips-nnpc cpu) #x1014)
    (gte-run cpu (cmd 'bc2t :offset 4)) (want "bc2t: not taken" (mips-nnpc cpu) #x1008)
    ;; ---- RTPS: identity rotation, V0 = (10h, 20h, 100h), TRZ = 100h ------------------------
    ;; MAC = (TR*1000h + RT*V0) SAR 12 = (10h, 20h, 200h); SZ3 = 200h; H =
    ;; 200h: the division gives 10000h (1.0); SX2 = 10h + OFX (A0h), SY2 = 20h
    ;; + OFY (78h); MAC0 = DQB = 1000000h, IR0 = 1000h
    (gte-clear cpu)
    (wr 32 #x1000) (wr 34 #x1000) (wr 36 #x1000) (wr 39 #x100)
    (wr 0 (xy #x10 #x20)) (wr 1 #x100)
    (wr 56 (ash #xA0 16)) (wr 57 (ash #x78 16)) (wr 58 #x200) (wr 59 0) (wr 60 #x1000000)
    (wr 16 1) (wr 17 2) (wr 18 3) (wr 19 4) (wr 12 #x11) (wr 13 #x22) (wr 14 #x33)
    (gte-run cpu (cmd 'rtps :sf 1 :lm 0))
    (want "RTPS: MAC1" (d 25) #x10)
    (want "RTPS: MAC3" (d 27) #x200)
    (want "RTPS: IR2" (d 10) #x20)
    (want "RTPS: SZ FIFO SZ0 <- SZ1" (d 16) 2)
    (want "RTPS: SZ3" (d 19) #x200)
    (want "RTPS: SXY FIFO SXY0 <- SXY1" (d 12) #x22)
    (want "RTPS: SXY1 <- SXY2" (d 13) #x33)
    (want "RTPS: SXY2" (d 14) (xy #xB0 #x98))
    (want "RTPS: MAC0 = DQB" (d 24) #x1000000)
    (want "RTPS: IR0" (d 8) #x1000)
    (want "RTPS: FLAG" (d 63) 0)
    ;; nearer than H/2: "the division result is saturated to +1FFFFh, and the
    ;; divide overflow bit in the FLAG register gets set"
    (wr 39 0) (wr 1 #x10)
    (gte-run cpu (cmd 'rtps :sf 1 :lm 0))
    (want "RTPS near: SZ3" (d 19) #x10)
    (want "RTPS near: FLAG 17 and 31" (d 63) #x80020000)
    (want "RTPS near: SX2 = 1FFFFh * 10h / 10000h + A0h" (d 14) (xy (+ #x1F #xA0) (+ #x3F #x78)))
    ;; behind the camera: SZ3 saturates to 0 (FLAG 18), IR3 too with lm
    (wr 1 #x-100)
    (gte-run cpu (cmd 'rtps :sf 1 :lm 1))
    (want "RTPS behind: SZ3" (d 19) 0)
    (want "RTPS behind, lm: IR3" (d 11) 0)
    (want "RTPS behind: FLAG 18, 17 (and 31)" (d 63) #x80060000)
    ;; ---- RTPT: the three vectors through the FIFOs -------------------------------------
    (wr 39 #x100) (wr 0 (xy 0 0)) (wr 1 #x100) (wr 2 (xy 1 1)) (wr 3 #x300) (wr 4 (xy 2 2)) (wr 5 #x700)
    (gte-run cpu (cmd 'rtpt :sf 1 :lm 0))
    (want "RTPT: SZ1" (d 17) #x200)
    (want "RTPT: SZ2" (d 18) #x400)
    (want "RTPT: SZ3" (d 19) #x800)
    (want "RTPT: SXY0" (d 12) (xy #xA0 #x78))
    ;; ---- NCLIP: (0,0) (10,0) (0,10): MAC0 = SX1*SY2 = 100 -------------------------------
    (gte-clear cpu)
    (wr 12 (xy 0 0)) (wr 13 (xy 10 0)) (wr 14 (xy 0 10))
    (gte-run cpu (cmd 'nclip))
    (want "NCLIP counter-clockwise" (d 24) 100)
    (wr 13 (xy 0 10)) (wr 14 (xy 10 0))
    (gte-run cpu (cmd 'nclip))
    (want "NCLIP clockwise" (d 24) (w32 -100))
    ;; ---- AVSZ3, AVSZ4: MAC0 = ZSF*(SZ...), OTZ = MAC0/1000h ---------------------------------
    (wr 61 #x555) (wr 17 #x300) (wr 18 #x600) (wr 19 #x900) (wr 16 #x1000)
    (gte-run cpu (cmd 'avsz3))
    (want "AVSZ3: MAC0" (d 24) (* #x555 #x1200))
    (want "AVSZ3: OTZ" (d 7) (ash (* #x555 #x1200) -12))
    (wr 62 -1)
    (gte-run cpu (cmd 'avsz4))
    (want "AVSZ4, ZSF4 < 0: MAC0" (d 24) (w32 (- #x2200)))
    (want "AVSZ4, ZSF4 < 0: OTZ saturates" (d 7) 0)
    (want "AVSZ4: FLAG 18 (and 31)" (d 63) #x80040000)
    ;; ---- SQR: IR = (1000h, -800h, 7FFFh), sf: MAC = (1000h, 400h, 3FFF0h) ------------------
    (wr 9 #x1000) (wr 10 #x-800) (wr 11 #x7FFF)
    (gte-run cpu (cmd 'sqr :sf 1))
    (want "SQR: MAC2" (d 26) #x400)
    (want "SQR: MAC3" (d 27) #x3FFF0)
    (want "SQR: IR3 saturated" (d 11) #x7FFF)
    (want "SQR: FLAG 22, not an error bit" (d 63) #x00400000)
    ;; ---- OP: D = (1, 2, 3), IR = (4, 5, 6), lm: MAC = (-3, 6, -3), IR = (0, 6, 0) -----------
    (wr 32 1) (wr 34 2) (wr 36 3) (wr 9 4) (wr 10 5) (wr 11 6)
    (gte-run cpu (cmd 'op :sf 0 :lm 1))
    (want "OP: MAC1" (d 25) (w32 -3))
    (want "OP: MAC2" (d 26) 6)
    (want "OP: IR1 (lm)" (d 9) 0)
    (want "OP: FLAG 24, 22 (and 31)" (d 63) #x81400000)
    ;; ---- GPF: IR0 = 800h (0.5), IR = (1000h, 2000h, 3000h), sf --------------------------------
    (wr 6 #xAB000000) (wr 8 #x800) (wr 9 #x1000) (wr 10 #x2000) (wr 11 #x3000) (wr 20 #x1) (wr 21 #x2) (wr 22 #x3)
    (gte-run cpu (cmd 'gpf :sf 1))
    (want "GPF: MAC3" (d 27) #x1800)
    (want "GPF: colour FIFO RGB0 <- RGB1" (d 20) 2)
    (want "GPF: RGB2 = CODE, FFh, FFh, 80h" (d 22) #xABFFFF80)
    (want "GPF: FLAG 20, 19" (d 63) #x00180000)
    ;; GPL: MAC = MAC + IR*IR0, sf: with MAC = (100h, 0, 0)
    (wr 25 #x100) (wr 26 0) (wr 27 0) (wr 9 #x100) (wr 10 0) (wr 11 0)
    (gte-run cpu (cmd 'gpl :sf 1))
    (want "GPL: MAC1 = 100h + 100h * 0.5" (d 25) #x180)
    ;; ---- MVMVA: RT * V0 + TR; the FC case drops the first column and FC ----------------
    (gte-clear cpu)
    (wr 32 (xy #x1000 #x2000)) (wr 33 (xy #x3000 #x3000)) (wr 34 #x1000) (wr 36 #x1000)
    (wr 0 (xy 1 2)) (wr 1 3) (wr 37 5) (wr 53 #x8000)
    (gte-run cpu (cmd 'mvmva :sf 1 :mx 0 :v 0 :cv 0 :lm 0))
    (want "MVMVA RT*V0+TR: MAC1 = 5 + 1 + 2*2 + 3*3" (d 25) 19)
    (gte-run cpu (cmd 'mvmva :sf 1 :mx 0 :v 0 :cv 3 :lm 0))
    (want "MVMVA RT*V0: MAC1" (d 25) 14)
    (gte-run cpu (cmd 'mvmva :sf 1 :mx 0 :v 0 :cv 2 :lm 0))
    (want "MVMVA cv=FC (bugged): MAC1 = 2*2 + 3*3" (d 25) 13)
    (want "MVMVA cv=FC: the IR1 flag of FC*1000h + RT11*VX" (d 63) #x81000000)
    (wr 9 7) (wr 10 0) (wr 11 0)
    (gte-run cpu (cmd 'mvmva :sf 1 :mx 0 :v 3 :cv 3 :lm 0))
    (want "MVMVA RT*IR: MAC2 = RT21 * IR1" (d 26) (* 3 7))
    ;; ---- DPCS: IR0 = 0 keeps RGBC; IR0 = 1000h gives FC ------------------------------------
    (gte-clear cpu)
    (wr 6 #x12403080) (wr 8 0) (wr 53 #x800) (wr 54 #x400) (wr 55 #x100)
    (gte-run cpu (cmd 'dpcs :sf 1 :lm 0))
    (want "DPCS IR0 = 0: RGB2 = RGBC" (d 22) #x12403080)
    (wr 8 #x1000)
    (gte-run cpu (cmd 'dpcs :sf 1 :lm 0))
    (want "DPCS IR0 = 1000h: RGB2 = FC / 10h" (d 22) #x12104080)
    ;; ---- an interrupt on a GTE command: executed, EPC at it -----------------------------------
    (gte-clear cpu)
    (wr 9 #x10)
    (mips-load-program :r3000a '((sqr 0 0)) #x1000)
    (mips-reset cpu #x1000)
    (setf (aref (mips-cop0 cpu) 12) #x40000401 (aref (mips-cop0 cpu) 13) #x400)
    (r3000a-sys-step cpu)
    (want "interrupt on SQR: executed" (d 25) #x100)
    (want "interrupt on SQR: EPC at it" (aref (mips-cop0 cpu) 14) #x1000)
    (want "interrupt on SQR: at the vector" (mips-pc cpu) #x80000080)
    ;; ---- a command number the GTE lacks: nothing, FLAG kept ---------------------------------
    (wr 63 #x1000)
    (gte-run cpu #x4A00003C)
    (want "command 3Ch: FLAG unchanged" (d 63) #x1000)))

(format t "~D wrong~%" *fails*)
(unless (= *fails* 0) (error "the GTE differs from [PSXSPX]"))
