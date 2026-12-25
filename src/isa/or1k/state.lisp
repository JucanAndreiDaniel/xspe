;;;; state.lisp - OpenRISC 1000 architected state, SPRs, control flow and FP helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [OR1KARCH] chapters 4-5, 16: 32 32-bit GPRs (r0 hardwired 0, r9 link
;;;; register), Supervision Register SR (SM[0], F[9], CY[10], OV[11], OVE[12],
;;;; DSX[13], FO[15]=1), FPCSR (FPEE[0], RM[2:1], OVF[3]..DZF[11]), 64-bit
;;;; MAC accumulator (MACHI:MACLO), exception SPRs (EPCR, ESR, EEAR, PPC),
;;;; LL/SC reservation (l.lwa / l.swa), and 32-bit big-endian memory.

(in-package :isa.or1k)

(defisa or1k :width 32 :endian :big :state or1k
  :doc "OpenRISC 1000 (ORBIS32, ORFPX32, ORFPX64A32)")

(defconstant +or1k-tlb-sets+ 64)

;;; Supervision Register (SR) bit masks ([OR1KARCH] 4.5)
(defconstant +sr-sm+    #x00000001) ; Supervisor Mode
(defconstant +sr-tee+   #x00000002) ; Tick Timer Exception Enable
(defconstant +sr-iee+   #x00000004) ; Interrupt Exception Enable
(defconstant +sr-dce+   #x00000008) ; Data Cache Enable
(defconstant +sr-ice+   #x00000010) ; Instruction Cache Enable
(defconstant +sr-dme+   #x00000020) ; Data MMU Enable
(defconstant +sr-ime+   #x00000040) ; Instruction MMU Enable
(defconstant +sr-lee+   #x00000080) ; Little-Endian Enable
(defconstant +sr-ce+    #x00000100) ; CID Enable
(defconstant +sr-f+     #x00000200) ; Flag
(defconstant +sr-cy+    #x00000400) ; Carry
(defconstant +sr-ov+    #x00000800) ; Overflow
(defconstant +sr-ove+   #x00001000) ; Overflow Exception Enable
(defconstant +sr-dsx+   #x00002000) ; Delay Slot Exception
(defconstant +sr-eph+   #x00004000) ; Exception Prefix High (#xF0000000)
(defconstant +sr-fo+    #x00008000) ; Fixed One (always 1)
(defconstant +sr-sumra+ #x00010000) ; SPRs User Mode Read Access

(defstruct (or1k (:conc-name or1k-))
  (r (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (sr #x8001 :type (unsigned-byte 32))      ; FO(15)=1, SM(0)=1 at reset
  (fpcsr 0 :type (unsigned-byte 32))        ; [2:1] RM, [11:3] flags, [0] FPEE
  (maclo 0 :type (unsigned-byte 32))        ; MAC accumulator low 32 bits (SPR #x2801)
  (machi 0 :type (unsigned-byte 32))        ; MAC accumulator high 32 bits (SPR #x2802)
  (epcr 0 :type (unsigned-byte 32))         ; Exception PC Register (SPR #x0020)
  (esr #x8001 :type (unsigned-byte 32))     ; Exception SR (SPR #x0040)
  (eear 0 :type (unsigned-byte 32))         ; Exception Effective Address (SPR #x0030)
  (ppc 0 :type (unsigned-byte 32))          ; Previous PC (SPR #x0012)
  (lr-valid 0 :type (unsigned-byte 8))      ; atomic reservation valid (l.lwa/l.swa)
  (lr-addr 0 :type (unsigned-byte 32))      ; atomic reserved word address
  (spr (make-array 4096 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (4096)))
  ;; Group 0 configuration & exception-base SPRs ([OR1KARCH] ch. 4)
  (vr #x13000040 :type (unsigned-byte 32))       ; Version Register (VER=#x13, UVRP=1)
  (upr #x0000066F :type (unsigned-byte 32))      ; UP|MP|DCP|ICP|DMP|IMP|PICP|TTP
  (cpucfgr #x00000060 :type (unsigned-byte 32))  ; OB32S|OF32S (ND bit 10 added on or32nd)
  (dmmucfgr #x00000418 :type (unsigned-byte 32)) ; 1 way x 64 sets (NTS=6) + HTR(10)=1
  (immucfgr #x00000418 :type (unsigned-byte 32)) ; 1 way x 64 sets (NTS=6) + HTR(10)=1
  (vr2 0 :type (unsigned-byte 32))
  (avr #x01030000 :type (unsigned-byte 32))      ; Architecture Version 1.3
  (evbar 0 :type (unsigned-byte 32))             ; Exception Vector Base Address Register
  (aecr 0 :type (unsigned-byte 32))              ; Arithmetic Exception Control
  (aesr 0 :type (unsigned-byte 32))              ; Arithmetic Exception Status
  ;; Group 1 DMMU & Group 2 IMMU (64-entry TLBs + 2-level ATB page-table walk pointers)
  (dmmucr 0 :type (unsigned-byte 32))            ; DTB_PTR[31:10]
  (dmmupr 0 :type (unsigned-byte 32))
  (immucr 0 :type (unsigned-byte 32))            ; ITB_PTR[31:10]
  (immupr 0 :type (unsigned-byte 32))
  (dtlbmr (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (dtlbtr (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (itlbmr (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  (itlbtr (make-array 64 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (64)))
  ;; Group 9 PIC & Group 10 Tick Timer
  (picmr 0 :type (unsigned-byte 32))             ; PIC Mask Register (SPR #x4800)
  (picsr 0 :type (unsigned-byte 32))             ; PIC Status Register (SPR #x4802)
  (ttmr 0 :type (unsigned-byte 32))              ; Tick Timer Mode Register (SPR #x5000)
  (ttcr 0 :type (unsigned-byte 32))              ; Tick Timer Count Register (SPR #x5001)
  ;; Sync & system mode state
  (sync-count 0 :type (unsigned-byte 32))
  (sys-mode 0 :type (unsigned-byte 8))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (nnpc 0 :type (unsigned-byte 32))         ; target after delay slot (or32)
  (jmp 0 :type (unsigned-byte 8))           ; 1 when current instruction is in a branch delay slot
  (exc 0 :type (unsigned-byte 8))           ; pending exception polled by run loop
  (trap-imm 0 :type (unsigned-byte 16)))    ; immediate from l.sys / l.trap

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-sys+ 2)
(defconstant +exc-trap+ 3)
(defconstant +exc-range+ 4)
(defconstant +exc-cust+ 5)
(defconstant +exc-reset+ 6)
(defconstant +exc-buserr+ 7)
(defconstant +exc-dpf+ 8)
(defconstant +exc-ipf+ 9)
(defconstant +exc-tick+ 10)
(defconstant +exc-align+ 11)
(defconstant +exc-int+ 12)
(defconstant +exc-dtlb-miss+ 13)
(defconstant +exc-itlb-miss+ 14)
(defconstant +exc-fpe+ 15)

(defexceptions or1k :place (or1k-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:sys +exc-sys+) (:trap +exc-trap+)
          (:range +exc-range+) (:cust +exc-cust+) (:reset +exc-reset+)
          (:buserr +exc-buserr+) (:dpf +exc-dpf+) (:ipf +exc-ipf+)
          (:tick +exc-tick+) (:align +exc-align+) (:int +exc-int+)
          (:dtlb-miss +exc-dtlb-miss+) (:itlb-miss +exc-itlb-miss+)
          (:fpe +exc-fpe+)))

(defregs or1k
  (gpr :count 32 :width 32 :zero 0 :role :gpr :slot or1k-r)
  (sr :width 32 :role :flags :codes (f cy ov) :slot or1k-sr
      :fields ((sm 0) (f 9) (cy 10) (ov 11) (ove 12) (dsx 13) (fo 15)))
  (fpcsr :width 32 :slot or1k-fpcsr)
  (maclo :width 32 :slot or1k-maclo)
  (machi :width 32 :slot or1k-machi)
  (epcr :width 32 :slot or1k-epcr)
  (esr :width 32 :slot or1k-esr))

;; Delay-slot control flow (or32 uses :delay 1; or32nd uses branch-now and pc+4 links)
(defcontrol or1k :pc (or1k-pc cpu) :npc (or1k-npc cpu) :nnpc (or1k-nnpc cpu)
  :taken (or1k-jmp cpu) :delay 1 :addr-width 32 :insn-bytes 4 :rel-base :pc
  :carried ((or1k-jmp cpu)))

(defmem or1k :order :be :addr-width 32)

(defmacro or1k-load (n a) `(with-isa (or1k) (mem ,n ,a)))
(defmacro or1k-store (n a v) `(with-isa (or1k) (set-mem ,n ,a ,v)))

;;; ---- field assembly helpers -----------------------------------------------

(defmacro or1k-split-u16 () `(logior (ash immhi 11) immlo))
(defmacro or1k-split-s16 () `(sext 16 (logior (ash immhi 11) immlo)))

;;; ---- SPR accessors live in sys.lisp ([OR1KARCH] ch. 4) --------------------

;;; ---- double-precision register pair & FP helpers (ORFPX32 / ORFPX64A32) ---

(defun or1k-dreg-hi-idx (reg off)
  "Second GPR index of an ORFPX64A32 pair: REG + (1 if OFF=0 else 2) mod 32 [BINUTILS]."
  (declare (type (unsigned-byte 8) reg off))
  (logand (+ reg (if (/= off 0) 2 1)) 31))

(defun or1k-dreg-read (cpu reg off)
  "Read 64-bit big-endian value from GPR pair (r[REG] = hi32, r[hi-idx] = lo32)."
  (declare (type or1k cpu) (type (unsigned-byte 8) reg off))
  (let ((hi (aref (or1k-r cpu) reg))
        (lo (aref (or1k-r cpu) (or1k-dreg-hi-idx reg off))))
    (logior (ash hi 32) lo)))

(defun or1k-dreg-write (cpu reg off val)
  "Write 64-bit value to GPR pair (r[REG] = hi32, r[hi-idx] = lo32; r0 stays 0)."
  (declare (type or1k cpu) (type (unsigned-byte 8) reg off) (type (unsigned-byte 64) val))
  (let ((lo-idx (or1k-dreg-hi-idx reg off)))
    (when (/= reg 0) (setf (aref (or1k-r cpu) reg) (bit-field val 32 32)))
    (when (/= lo-idx 0) (setf (aref (or1k-r cpu) lo-idx) (bit-field val 0 32))))
  nil)

(defun or1k-fp-rm (cpu)
  "Map FPCSR.RM[2:1] (0=RNE, 1=RTZ, 2=RUP, 3=RDN) to core's rounding code (0, 2, 3, 4)."
  (declare (type or1k cpu))
  (case (bit-field (or1k-fpcsr cpu) 1 2)
    (0 0) ; RNE -> :rne
    (1 2) ; RTZ -> :rtz
    (2 3) ; RUP -> :rup
    (t 4))) ; RDN -> :rdn

(defun or1k-fp-accrue (cpu cflags)
  "Accrue core float flags (NV=1 DZ=2 OF=4 UF=8 NX=16) into FPCSR ([OR1KARCH] 16.2)."
  (declare (type or1k cpu) (type (unsigned-byte 8) cflags))
  (let ((bits (logior (if (/= (logand cflags 4) 0)  #x0008 0)  ; OVF (bit 3)
                      (if (/= (logand cflags 8) 0)  #x0010 0)  ; UNF (bit 4)
                      (if (/= (logand cflags 16) 0) #x0100 0)  ; IXF (bit 8)
                      (if (/= (logand cflags 1) 0)  #x0200 0)  ; IVF (bit 9)
                      (if (/= (logand cflags 2) 0)  #x0800 0)))) ; DZF (bit 11)
    (setf (or1k-fpcsr cpu) (logior (or1k-fpcsr cpu) bits)))
  nil)
