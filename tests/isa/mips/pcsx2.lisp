;; PCSX2's R5900 decode tables: an EE decoder written apart from binutils,
;; for tests/isa/mips/eeenc.lisp. From pcsx2/R5900OpcodeTables.cpp of PCSX2
;; [PCSX2] at commit 2d5faa627ff54f3fb2a69a43286181bee071a1c3 (tag v2.2.0,
;; GPL-3.0-or-later; the file's SHA-256 is
;; b2ca3198b76b5bb152dfab9e46e049c0eaef9b9d94584c122af98726e6c05af0):
;; the tables tbl_* and Int_COP2*PrintTable copied in order, one symbol per
;; entry (read upper case), extracted with awk from the C++ initialisers,
;; nothing edited. PCSX2-DECODE follows the Class_* functions of that file:
;; the primary opcode, then SPECIAL by funct, REGIMM by rt, MMI by funct and
;; MMI0-3 by bits 10..6, COP0/COP1/COP2 by rs, BC0 by rt's low 2 bits, BC1
;; and BC2 by rt, C0/S/W by funct, COP2's SPECIAL1 by funct and SPECIAL2 by
;; (code & 3) | ((code >> 4) & #x7C).
(in-package :isa.mips)

(defparameter *pcsx2-tables*
  '(
   (tbl_Standard SPECIAL REGIMM J JAL BEQ BNE BLEZ BGTZ ADDI ADDIU SLTI SLTIU ANDI ORI XORI LUI COP0 COP1 COP2 Unknown BEQL BNEL BLEZL BGTZL DADDI DADDIU LDL LDR MMI Unknown LQ SQ LB LH LWL LW LBU LHU LWR LWU SB SH SWL SW SDL SDR SWR CACHE Unknown LWC1 Unknown PREF Unknown Unknown LQC2 LD Unknown SWC1 Unknown Unknown Unknown Unknown SQC2 SD)
   (tbl_Special SLL Unknown SRL SRA SLLV Unknown SRLV SRAV JR JALR MOVZ MOVN SYSCALL BREAK Unknown SYNC MFHI MTHI MFLO MTLO DSLLV Unknown DSRLV DSRAV MULT MULTU DIV DIVU Unknown Unknown Unknown Unknown ADD ADDU SUB SUBU AND OR XOR NOR MFSA MTSA SLT SLTU DADD DADDU DSUB DSUBU TGE TGEU TLT TLTU TEQ Unknown TNE Unknown DSLL Unknown DSRL DSRA DSLL32 Unknown DSRL32 DSRA32)
   (tbl_RegImm BLTZ BGEZ BLTZL BGEZL Unknown Unknown Unknown Unknown TGEI TGEIU TLTI TLTIU TEQI Unknown TNEI Unknown BLTZAL BGEZAL BLTZALL BGEZALL Unknown Unknown Unknown Unknown MTSAB MTSAH Unknown Unknown Unknown Unknown Unknown Unknown)
   (tbl_MMI MADD MADDU MMI_Unknown MMI_Unknown PLZCW MMI_Unknown MMI_Unknown MMI_Unknown MMI0 MMI2 MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MFHI1 MTHI1 MFLO1 MTLO1 MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MULT1 MULTU1 DIV1 DIVU1 MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MADD1 MADDU1 MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI1 MMI3 MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown PMFHL PMTHL MMI_Unknown MMI_Unknown PSLLH MMI_Unknown PSRLH PSRAH MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown PSLLW MMI_Unknown PSRLW PSRAW)
   (tbl_MMI0 PADDW PSUBW PCGTW PMAXW PADDH PSUBH PCGTH PMAXH PADDB PSUBB PCGTB MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown PADDSW PSUBSW PEXTLW PPACW PADDSH PSUBSH PEXTLH PPACH PADDSB PSUBSB PEXTLB PPACB MMI_Unknown MMI_Unknown PEXT5 PPAC5)
   (tbl_MMI1 MMI_Unknown PABSW PCEQW PMINW PADSBH PABSH PCEQH PMINH MMI_Unknown MMI_Unknown PCEQB MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown PADDUW PSUBUW PEXTUW MMI_Unknown PADDUH PSUBUH PEXTUH MMI_Unknown PADDUB PSUBUB PEXTUB QFSRV MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown)
   (tbl_MMI2 PMADDW MMI_Unknown PSLLVW PSRLVW PMSUBW MMI_Unknown MMI_Unknown MMI_Unknown PMFHI PMFLO PINTH MMI_Unknown PMULTW PDIVW PCPYLD MMI_Unknown PMADDH PHMADH PAND PXOR PMSUBH PHMSBH MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown PEXEH PREVH PMULTH PDIVBW PEXEW PROT3W)
   (tbl_MMI3 PMADDUW MMI_Unknown MMI_Unknown PSRAVW MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown PMTHI PMTLO PINTEH MMI_Unknown PMULTUW PDIVUW PCPYUD MMI_Unknown MMI_Unknown MMI_Unknown POR PNOR MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown MMI_Unknown PEXCH PCPYH MMI_Unknown MMI_Unknown PEXCW MMI_Unknown)
   (tbl_COP0 MFC0 COP0_Unknown COP0_Unknown COP0_Unknown MTC0 COP0_Unknown COP0_Unknown COP0_Unknown COP0_BC0 COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_C0 COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown)
   (tbl_COP0_BC0 BC0F BC0T BC0FL BC0TL COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown)
   (tbl_COP0_C0 COP0_Unknown TLBR TLBWI COP0_Unknown COP0_Unknown COP0_Unknown TLBWR COP0_Unknown TLBP COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown ERET COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown EI DI COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown COP0_Unknown)
   (tbl_COP1 MFC1 COP1_Unknown CFC1 COP1_Unknown MTC1 COP1_Unknown CTC1 COP1_Unknown COP1_BC1 COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_S COP1_Unknown COP1_Unknown COP1_Unknown COP1_W COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown)
   (tbl_COP1_BC1 BC1F BC1T BC1FL BC1TL COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown)
   (tbl_COP1_S ADD_S SUB_S MUL_S DIV_S SQRT_S ABS_S MOV_S NEG_S COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown RSQRT_S COP1_Unknown ADDA_S SUBA_S MULA_S COP1_Unknown MADD_S MSUB_S MADDA_S MSUBA_S COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown CVT_W COP1_Unknown COP1_Unknown COP1_Unknown MAX_S MIN_S COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown C_F COP1_Unknown C_EQ COP1_Unknown C_LT COP1_Unknown C_LE COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown)
   (tbl_COP1_W COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown CVT_S COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown COP1_Unknown)
   (Int_COP2PrintTable COP2_Unknown QMFC2 CFC2 COP2_Unknown COP2_Unknown QMTC2 CTC2 COP2_Unknown COP2_BC2 COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL COP2_SPECIAL)
   (Int_COP2BC2PrintTable BC2F BC2T BC2FL BC2TL COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown)
   (Int_COP2SPECIAL1PrintTable VADDx VADDy VADDz VADDw VSUBx VSUBy VSUBz VSUBw VMADDx VMADDy VMADDz VMADDw VMSUBx VMSUBy VMSUBz VMSUBw VMAXx VMAXy VMAXz VMAXw VMINIx VMINIy VMINIz VMINIw VMULx VMULy VMULz VMULw VMULq VMAXi VMULi VMINIi VADDq VMADDq VADDi VMADDi VSUBq VMSUBq VSUBi VMSUBi VADD VMADD VMUL VMAX VSUB VMSUB VOPMSUB VMINI VIADD VISUB VIADDI COP2_Unknown VIAND VIOR COP2_Unknown COP2_Unknown VCALLMS VCALLMSR COP2_Unknown COP2_Unknown COP2_SPECIAL2 COP2_SPECIAL2 COP2_SPECIAL2 COP2_SPECIAL2)
   (Int_COP2SPECIAL2PrintTable VADDAx VADDAy VADDAz VADDAw VSUBAx VSUBAy VSUBAz VSUBAw VMADDAx VMADDAy VMADDAz VMADDAw VMSUBAx VMSUBAy VMSUBAz VMSUBAw VITOF0 VITOF4 VITOF12 VITOF15 VFTOI0 VFTOI4 VFTOI12 VFTOI15 VMULAx VMULAy VMULAz VMULAw VMULAq VABS VMULAi VCLIPw VADDAq VMADDAq VADDAi VMADDAi VSUBAq VMSUBAq VSUBAi VMSUBAi VADDA VMADDA VMULA COP2_Unknown VSUBA VMSUBA VOPMULA VNOP VMOVE VMR32 COP2_Unknown COP2_Unknown VLQI VSQI VLQD VSQD VDIV VSQRT VRSQRT VWAITQ VMTIR VMFIR VILWR VISWR VRNEXT VRGET VRINIT VRXOR COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown COP2_Unknown)
   ))

(defun pcsx2-table (name i)
  (let ((tab (cdr (assoc name *pcsx2-tables* :test #'string-equal))))
    (unless tab (error "no PCSX2 table ~A" name))
    (symbol-name (nth i tab))))

(defun pcsx2-decode (w)
  "the PCSX2 opcode name of word W (an upper-case string)"
  (let ((x (pcsx2-table "tbl_Standard" (ldb (byte 6 26) w))))
    (cond
      ((string= x "SPECIAL") (pcsx2-table "tbl_Special" (ldb (byte 6 0) w)))
      ((string= x "REGIMM") (pcsx2-table "tbl_RegImm" (ldb (byte 5 16) w)))
      ((string= x "MMI")
       (let ((y (pcsx2-table "tbl_MMI" (ldb (byte 6 0) w))))
         (if (member y '("MMI0" "MMI1" "MMI2" "MMI3") :test #'string=)
             (pcsx2-table (concatenate 'string "tbl_" y) (ldb (byte 5 6) w))
             y)))
      ((string= x "COP0")
       (let ((y (pcsx2-table "tbl_COP0" (ldb (byte 5 21) w))))
         (cond ((string= y "COP0_BC0") (pcsx2-table "tbl_COP0_BC0" (ldb (byte 2 16) w)))
               ((string= y "COP0_C0") (pcsx2-table "tbl_COP0_C0" (ldb (byte 6 0) w)))
               (t y))))
      ((string= x "COP1")
       (let ((y (pcsx2-table "tbl_COP1" (ldb (byte 5 21) w))))
         (cond ((string= y "COP1_BC1") (pcsx2-table "tbl_COP1_BC1" (ldb (byte 5 16) w)))
               ((string= y "COP1_S") (pcsx2-table "tbl_COP1_S" (ldb (byte 6 0) w)))
               ((string= y "COP1_W") (pcsx2-table "tbl_COP1_W" (ldb (byte 6 0) w)))
               (t y))))
      ((string= x "COP2")
       (let ((y (pcsx2-table "Int_COP2PrintTable" (ldb (byte 5 21) w))))
         (cond ((string= y "COP2_BC2") (pcsx2-table "Int_COP2BC2PrintTable" (ldb (byte 5 16) w)))
               ((string= y "COP2_SPECIAL")
                (let ((z (pcsx2-table "Int_COP2SPECIAL1PrintTable" (ldb (byte 6 0) w))))
                  (if (string= z "COP2_SPECIAL2")
                      (pcsx2-table "Int_COP2SPECIAL2PrintTable"
                                   (logior (logand w 3) (logand (ash w -4) #x7C)))
                      z)))
               (t y))))
      (t x))))
