;;;; state.lisp - Texas Instruments TMS9900 16-bit memory-to-memory CPU state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; TI TMS9900 big-endian 16-bit workspace-register architecture:
;;;;   - WP (16-bit Workspace Pointer): base address of R0..R15 in RAM (WP + 2*r)
;;;;   - PC (16-bit Program Counter): even word-aligned instruction pointer
;;;;   - ST (16-bit Status Register):
;;;;       15=L> (logical greater), 14=A> (arithmetic greater), 13=EQ (equal),
;;;;       12=C (carry), 11=OV (overflow), 10=OP (odd parity), 9=X (XOP active),
;;;;       3..0=IM (4-bit interrupt mask: levels 0..IM enabled)
;;;;   - Hardware vectors: 0000h Reset (WP, PC), 0004h..003Ch IRQ levels 1..15,
;;;;       0040h..007Ch XOP 0..15.

(in-package :isa.tms9900)

(defisa tms9900 :width 16 :endian :big :state tms9900
  :doc "the Texas Instruments TMS9900 16-bit workspace-register microprocessor")

(defstruct (tms9900 (:conc-name tms9900-))
  (wp 0 :type (unsigned-byte 16))
  (pc 0 :type (unsigned-byte 16))
  (npc 0 :type (unsigned-byte 16))
  (st 0 :type (unsigned-byte 16))
  (idle 0 :type (unsigned-byte 8))
  (irq-pend 0 :type (unsigned-byte 8))
  (irq-level 15 :type (unsigned-byte 8))
  (cycles 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8))
  ;; ---- System mode state (TMS9900 / TMS9995 / TMS99000 + TIM99610 Mapper) ----
  (sys-mode 0 :type (unsigned-byte 8))     ; 0 = legacy TMS9900 mode, 1 = full system mode
  (irq-mask 0 :type (unsigned-byte 16))    ; 16-bit pending interrupt bitmap (bits 0..15 = levels 0..15)
  (trap-cause 0 :type (unsigned-byte 8))   ; Level-2 trap cause: 1=MID, 2=Priv, 3=Ovfl, 4=MapFault
  (fault-addr 0 :type (unsigned-byte 16))  ; faulting logical address (mapper/privilege)
  ;; TMS9995 Decrementer timer (#xFFFA) & internal CRU flags (#x1EE0..#x1EFE)
  (dec-latch 0 :type (unsigned-byte 16))
  (dec-val 0 :type (unsigned-byte 16))
  (dec-en 0 :type (unsigned-byte 8))
  (cru-flags 0 :type (unsigned-byte 16))
  ;; TMS99000 Macrostore & LDS/LDD cross-map-file overrides
  (ms-en 0 :type (unsigned-byte 8))        ; 1 = Macrostore enabled for MID opcodes
  (ms-active 0 :type (unsigned-byte 8))    ; 1 = currently executing inside Macrostore
  (ms-opcode 0 :type (unsigned-byte 16))   ; trapped MID opcode word
  (lds-pend 0 :type (unsigned-byte 8))     ; 1 = next source operand uses Map File 1 (LDS)
  (ldd-pend 0 :type (unsigned-byte 8))     ; 1 = next destination operand uses Map File 1 (LDD)
  ;; TIM99610 (SN74LS610) Memory Mapper: 2 map files x 16 4-KiB page registers
  ;; Entry bits: [11:0]=12-bit physical page frame, [12]=write-protect, [13]=valid
  (mapper-en 0 :type (unsigned-byte 8))    ; 1 = TIM99610 translation enabled
  (map-regs (make-array 32 :element-type '(unsigned-byte 16) :initial-element 0)
   :type (simple-array (unsigned-byte 16) (32))))

;;; Status Register (ST) bit masks (TI TMS9900 / TMS9995 / TMS99000 Data Manuals)
(defconstant +st-lgt+     #x8000)  ; Bit 0 (MSB): Logical Greater Than
(defconstant +st-agt+     #x4000)  ; Bit 1: Arithmetic Greater Than
(defconstant +st-eq+      #x2000)  ; Bit 2: Equal
(defconstant +st-c+       #x1000)  ; Bit 3: Carry
(defconstant +st-ov+      #x0800)  ; Bit 4: Overflow
(defconstant +st-op+      #x0400)  ; Bit 5: Odd Parity
(defconstant +st-x+       #x0200)  ; Bit 6: XOP active
(defconstant +st-p+       #x0100)  ; Bit 7 (TMS99000): Privileged/User Mode (0=Supervisor, 1=User)
(defconstant +st-m+       #x0080)  ; Bit 8 (TMS99000): Map File Select (0=File 0 Sup, 1=File 1 User)
(defconstant +st-w+       #x0040)  ; Bit 9 (TMS99000): WCS / Macrostore bank select
(defconstant +st-ovie+    #x0020)  ; Bit 10 (TMS9995/99000): Arithmetic Overflow Interrupt Enable
(defconstant +st-im-mask+ #x000F)  ; Bits 12..15: 4-bit Interrupt Mask (levels 0..IM enabled)

;;; Family models (resolved at compile time via defmodel / model-prop, zero runtime variant flag)
(define-model-family tms9900)
(defmodel tms9900 :family tms9900 :isa tms9900
  :doc "Texas Instruments TMS9900 16-bit microprocessor"
  :has-9995 nil :has-99000 nil :has-dec nil)
(defmodel tms9995 :family tms9900 :isa tms9900
  :doc "Texas Instruments TMS9995 16-bit microcomputer (Decrementer, MID/Overflow Level-2 traps)"
  :has-9995 t :has-99000 nil :has-dec t)
(defmodel tms99000 :family tms9900 :isa tms9900
  :doc "Texas Instruments TMS99105A/TMS99110A (TMS99000: Supervisor/User mode, TIM99610 mapper, Macrostore)"
  :has-9995 t :has-99000 t :has-dec nil)

;;; Level-2 trap cause codes
(defconstant +trap-none+  0)
(defconstant +trap-mid+   1)       ; Macro Instruction Detect (unimplemented opcode)
(defconstant +trap-priv+  2)       ; TMS99000 Privilege Violation in User Mode (ST.P=1)
(defconstant +trap-ovf+   3)       ; TMS9995/99000 Arithmetic Overflow Trap (ST.OVIE=1)
(defconstant +trap-map+   4)       ; TIM99610 Mapper Page / Write-Protect Fault

;;; TIM99610 Map Register attribute bits
(defconstant +map-wp+     #x1000)  ; Write Protect
(defconstant +map-valid+  #x2000)  ; Page Present / Valid

(defconstant +exc-refused+ 1)
(defconstant +exc-priv+    2)
(defconstant +exc-map+     3)
(defconstant +exc-mid+     4)

(defregs tms9900
  (wp :width 16)
  (st :width 16 :role :flags :codes (op ov c eq agt lgt)
      :fields ((im0 0) (im1 1) (im2 2) (im3 3) (ovie 5) (w 6) (m 7) (p 8)
               (x 9) (op 10) (ov 11) (c 12) (eq 13) (agt 14) (lgt 15))))

(defexceptions tms9900 :place (tms9900-exc cpu) :exit (return-from tms9900-sem 0)
  :kinds ((:not-described +exc-refused+) (:privileged +exc-priv+)
          (:map-fault +exc-map+) (:mid +exc-mid+)))

(defcontrol tms9900 :pc (tms9900-pc cpu) :npc (tms9900-npc cpu) :addr-width 16 :insn-bytes 2 :rel-base :pc)

(defmem tms9900 :order :be :addr-width 16 :bus tms9900-bus)
