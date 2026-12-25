;;;; state.lisp - the UNIVAC 1100's state: the 128 control registers, P, the PSR, main storage.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A word is 36 bits, one's complement, bit 35 the sign ([U1107] 3-1,
;;;; [U1108-R1] 4-1). The control registers ([U1108-R1] Table 3-6; the
;;;; 1107's film memory at the same addresses): X1 to X15 at 01 to 017, A0
;;;; to A15 at 014 to 033 (so A0 to A3 are X12 to X15), R0 to R15 at 0100 to
;;;; 0117; the exec set at 0140 (X), 0154 (A) and 0120 (R), chosen by the
;;;; PSR's D6. An operand address below 0200 is a control register, except
;;;; for an instruction fetch, an indirect word, a jump's target and an EX's
;;;; target ([U1108-R1] 3-7).
;;;;
;;;; The PSR here holds the designators D0 (carry) to D8 at bits 0 to 8 and
;;;; QW at bit 17 ([U1108-R1] Fig. 9-1 puts D8 to D0 at bits 35 to 27: the
;;;; bits of this slot are *our layout*; LPS and the interrupts, which read
;;;; the PSR as a word, are refused).
;;;;
;;;; Main storage: word w is the 8 bytes at 8w of core's memory, the low 36
;;;; bits the word: *our choice*. Relative addressing (the 1108's BI, BD and
;;;; BS bases, the SLR, the guard mode) is not described: addresses are
;;;; absolute, as with D7 = 1 ([U1108-R1] 9-16). That is :bank-relocation,
;;;; refused (README.md).

(in-package :isa.u1100)

(defstruct (u1100 (:conc-name u1100-))
  (cr (make-array 128 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (128)))
  (pc 0 :type (unsigned-byte 32))
  (npc 0 :type (unsigned-byte 32))
  (psr 0 :type (unsigned-byte 32))
  (exc 0 :type (unsigned-byte 8))
  (ex 0 :type (unsigned-byte 8))         ; 1: EX asked for the word exw to run as the next part of this step
  (exw 0 :type (unsigned-byte 64))
  (bad 0 :type (unsigned-byte 64))
  ;; ---- System mode state (UNIVAC 1108 / Unisys 2200) ----
  (sys-mode 0 :type (unsigned-byte 8))   ; 0 = legacy flat user mode, 1 = full system mode
  (desig 0 :type (unsigned-byte 64))     ; 36-bit 2200 Designator Register (DB0..DB35)
  (msr 0 :type (unsigned-byte 32))       ; Main Storage Interrupt Vector Base (MSR)
  (asa-base #o400 :type (unsigned-byte 32)) ; Activity Save Area base word address
  ;; Basic Mode Storage Limits Register (SLR) & Bank Bases ([U1108-R1] ch. 9)
  (slr 0 :type (unsigned-byte 64))       ; 36-bit Storage Limits Register word
  (bi 0 :type (unsigned-byte 32))        ; I-bank relocation base
  (bd 0 :type (unsigned-byte 32))        ; D-bank relocation base
  (bs 0 :type (unsigned-byte 32))        ; Shared/alternate bank relocation base
  (ilow 0 :type (unsigned-byte 32))      ; I-bank lower limit (word addr)
  (ihi #o777777 :type (unsigned-byte 32)) ; I-bank upper limit (word addr)
  (dlow 0 :type (unsigned-byte 32))      ; D-bank lower limit (word addr)
  (dhi #o777777 :type (unsigned-byte 32)) ; D-bank upper limit (word addr)
  ;; Extended Mode Base Registers B0..B31 (Unisys 2200)
  (b-base (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (b-low (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (b-hi (make-array 32 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (32)))
  (b-attr (make-array 32 :element-type '(unsigned-byte 32) :initial-element 1)
   :type (simple-array (unsigned-byte 32) (32))) ; bit0=void, bits1..3=GAP(X/W/R), bits4..6=SAP(X/W/R), bits8..9=ring
  (cur-breg 0 :type (unsigned-byte 8))   ; active data base register selector in Extended Mode
  ;; Bank Descriptor Table (BDT) Levels L0..L7
  (bdt-base (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  (bdt-limit (make-array 8 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (8)))
  ;; Interrupt Control Stack (ICS) (Unisys 2200 Extended Mode)
  (ics-base #o1000 :type (unsigned-byte 32))
  (ics-ptr 0 :type (unsigned-byte 32))
  (ics-limit #o400 :type (unsigned-byte 32))
  ;; Interrupts, Real-Time Clock / Quantum Timer, Interprocessor & 16 I/O channels
  (irq-pend 0 :type (unsigned-byte 32))  ; bit0=clock, bit1=IPI, bits16..31=I/O channels 0..15
  (rtc 0 :type (unsigned-byte 64))       ; 36-bit Real-Time / Quantum Clock counter
  (rtc-en 0 :type (unsigned-byte 8))     ; 1 when clock countdown interrupt enabled
  (ipi-out 0 :type (unsigned-byte 32))   ; Interprocessor Interrupt target mask (III)
  (sys-ctrl 0 :type (unsigned-byte 64))  ; System Control word (SCN)
  (ch-active 0 :type (unsigned-byte 32)) ; bits 0..15: channel active flags
  (ch-dir 0 :type (unsigned-byte 32))    ; bits 0..15: 0=input, 1=output
  (ch-addr (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (ch-cnt (make-array 16 :element-type '(unsigned-byte 32) :initial-element 0)
   :type (simple-array (unsigned-byte 32) (16)))
  (ch-func (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16))))

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)    ; an illegal code: the interrupt to MSR+0241
(defconstant +exc-halt+ 2)       ; HJ, HKJ: the halt, the jump's target in u1100-bad
(defconstant +exc-divide+ 3)     ; a divide fault: MSR+0247, the registers kept
(defconstant +exc-er+ 4)         ; ER, the executive request: MSR+0242
(defconstant +exc-ts+ 5)         ; TS on a set bit: MSR+0244
(defconstant +exc-guard+ 6)      ; guard mode / privilege violation: MSR+0241
(defconstant +exc-io+ 7)         ; refused in legacy mode: the I/O instructions of 75
(defconstant +exc-float+ 8)      ; refused: the floating point of 76
(defconstant +exc-refused+ 9)    ; refused: a code whose meaning the sources do not settle (README.md)
(defconstant +exc-limit+ 10)     ; storage limits / bank bounds violation: MSR+0240
(defconstant +exc-bdt+ 11)       ; BDT / addressing exception: MSR+0251
(defconstant +exc-irq+ 12)       ; hardware / clock / I/O / IPI interrupt: MSR+0250

;;; 1108 PSR designator bits in u1100-psr ([U1108-R1] Fig. 9-1 maps D0..D8 to bits 27..35 of PSR word)
(defconstant +d-carry+ 1)        ; D0: arithmetic carry
(defconstant +d-overflow+ 2)     ; D1: arithmetic overflow
(defconstant +d-divfault+ 4)     ; D2: divide fault / arithmetic exception enable
(defconstant +d-guard+ 8)        ; D3: guard mode (1 = non-privileged user mode)
(defconstant +d-defer+ 16)       ; D4: deferrable interrupt lockout (1 = masked)
(defconstant +d-rel+ 32)         ; D5: storage limits / relative bank mode
(defconstant +d-exec+ 64)        ; D6: executive register set (0120..0177)
(defconstant +d-abs+ 128)        ; D7: absolute addressing (1 = bypass SLR relocation)
(defconstant +d-ext-int+ 256)    ; D8: external/I/O interrupt lockout
(defconstant +psr-qw+ #x20000)   ; QW, the quarter-word mode

;;; Unisys 2200 36-bit Designator Register bits (MSB-0 DB0 = bit 35 .. DB35 = bit 0) *(unverified)*
(defconstant +db-defer+     #x00400000) ; DB13 (bit 22): Deferrable Interrupt Enable
(defconstant +db-pp-mask+   #x00300000) ; DB14..DB15 (bits 21..20): Processor Privilege (0..3)
(defconstant +db-basic+     #x00080000) ; DB16 (bit 19): Basic Mode (1=Basic, 0=Extended)
(defconstant +db-exec-regs+ #x00040000) ; DB17 (bit 18): Executive Register Set
(defconstant +db-carry+     #x00020000) ; DB18 (bit 17): Carry
(defconstant +db-overflow+  #x00010000) ; DB19 (bit 16): Overflow
(defconstant +db-qw+        #x00000008) ; DB32 (bit 3): Quarter-Word Mode

;;; Base register attribute bits (u1100-b-attr)
(defconstant +battr-void+   #x0001)     ; 1 = base register is void (unloaded)
(defconstant +battr-gap-r+  #x0002)     ; General Access Permission: Read
(defconstant +battr-gap-w+  #x0004)     ; General Access Permission: Write
(defconstant +battr-gap-x+  #x0008)     ; General Access Permission: Execute
(defconstant +battr-sap-r+  #x0010)     ; Special Access Permission: Read
(defconstant +battr-sap-w+  #x0020)     ; Special Access Permission: Write
(defconstant +battr-sap-x+  #x0040)     ; Special Access Permission: Execute

(defexceptions u1100 :place (u1100-exc cpu)
  :record ((:address (u1100-bad cpu) 64))
  :kinds ((:illegal +exc-illegal+) (:halt +exc-halt+) (:divide +exc-divide+) (:er +exc-er+) (:ts +exc-ts+)
          (:guard +exc-guard+) (:io +exc-io+) (:float +exc-float+) (:refused +exc-refused+)
          (:limit +exc-limit+) (:bdt +exc-bdt+) (:irq +exc-irq+)))
(defregs u1100
  (cr :count 128 :width 36 :storage 64 :slot u1100-cr :role :gpr :doc "the control registers")
  (psr :width 32 :slot u1100-psr :doc "the designators and QW"))
(defcontrol u1100 :pc (u1100-pc cpu) :npc (u1100-npc cpu) :addr-width 18 :insn-bytes 1 :rel-base :pc)
(defmem u1100 :order :le :addr-width 32)

(defmacro with-u1100 (&body body)
  `(with-isa (,(u1100-model-isa (first (u1100-models)))) ,@body))

(defconstant +m36+ #xFFFFFFFFF)
(defconstant +m18+ #x3FFFF)

(defun u1100-word (cpu w)
  "main storage word W"
  (declare (type u1100 cpu) (type (unsigned-byte 32) w) (ignorable cpu))
  (with-u1100 (the (unsigned-byte 64) (wrap 36 (mem 64 (* 8 w))))))

(defun u1100-set-word (cpu w v)
  (declare (type u1100 cpu) (type (unsigned-byte 32) w) (type (unsigned-byte 64) v) (ignorable cpu))
  (with-u1100 (set-mem 64 (* 8 w) (wrap 36 v)))
  nil)

(defun u1100-a (cpu a)
  "the control register address of A(a), of the set that D6 chooses"
  (declare (type u1100 cpu) (type (unsigned-byte 8) a))
  (the (unsigned-byte 8) (+ a (if (= (logand (u1100-psr cpu) +d-exec+) 0) #o14 #o154))))

(defun u1100-x (cpu x)
  (declare (type u1100 cpu) (type (unsigned-byte 8) x))
  (the (unsigned-byte 8) (+ x (if (= (logand (u1100-psr cpu) +d-exec+) 0) 0 #o140))))

(defun u1100-r (cpu r)
  (declare (type u1100 cpu) (type (unsigned-byte 8) r))
  (the (unsigned-byte 8) (+ r (if (= (logand (u1100-psr cpu) +d-exec+) 0) #o100 #o120))))
