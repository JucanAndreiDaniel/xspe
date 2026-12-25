;;;; state.lisp - Motorola MC6800/MC6801/MC6803 state: A/B (D), X, SP, CC, PC, interrupts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Motorola MC6800 / MC6801 / MC6803 8/16-bit big-endian microprocessor:
;;;;   - 8-bit accumulators A and B (concatenated as 16-bit D = (A << 8) | B on 6801/6803)
;;;;   - 16-bit index register X and 16-bit stack pointer SP (points to next free slot)
;;;;   - 8-bit Condition Code register CC: 1(7) 1(6) H(5) I(4) N(3) Z(2) V(1) C(0)
;;;;   - 16-bit Program Counter PC
;;;;   - Vectors at FFF8h-FFFFh (IRQ, SWI, NMI, RESET) plus 6801/6803 internal vectors FFF0h-FFF7h

(in-package :isa.m6800)

(defisa m6800 :sizer m6800-form-bytes :width 8 :endian :big :state m6800
  :doc "the Motorola MC6800 / MC6801 / MC6803 CPU")

(defstruct (m6800 (:conc-name m6800-))
  (a 0 :type (unsigned-byte 8))
  (b 0 :type (unsigned-byte 8))
  (x 0 :type (unsigned-byte 16))
  (sp 0 :type (unsigned-byte 16))
  (cc #xD0 :type (unsigned-byte 8))
  (pc 0 :type (unsigned-byte 16))
  (npc 0 :type (unsigned-byte 16))
  (irq 0 :type (unsigned-byte 8))
  (nmi 0 :type (unsigned-byte 8))
  (nmilast 0 :type (unsigned-byte 8))
  ;; MC6801/MC6803/HD6303 internal interrupt lines (ICF, OCF, TOF, SCI)
  (icf 0 :type (unsigned-byte 8))
  (ocf 0 :type (unsigned-byte 8))
  (tof 0 :type (unsigned-byte 8))
  (sci 0 :type (unsigned-byte 8))
  (wai 0 :type (unsigned-byte 8))
  (slp 0 :type (unsigned-byte 8))       ; HD6303 SLP low-power sleep state (no frame pushed)
  ;; System mode (0 = MC6800/6801/6803 default, 1 = HD6303 TRAP #xFFEE & internal timer/SCI)
  (sys-mode 0 :type (unsigned-byte 8))
  ;; MC6801/MC6803/HD6303 internal I/O registers (#x0000..#x001F)
  (tcsr 0 :type (unsigned-byte 8))      ; #x08 Timer Control/Status (ICF/OCF/TOF/EICI/EOCI/ETOI/IEDG/OLVL)
  (tcsr-tof-armed 0 :type (unsigned-byte 8)) ; 1 after reading TCSR with TOF=1 (cleared on FRCH read)
  (frc 0 :type (unsigned-byte 16))      ; #x09..#x0A Free-Running Counter
  (ocr #xFFFF :type (unsigned-byte 16)) ; #x0B..#x0C Output Compare Register
  (icr 0 :type (unsigned-byte 16))      ; #x0D..#x0E Input Capture Register
  (rmcr 0 :type (unsigned-byte 8))      ; #x10 SCI Rate & Mode Control Register
  (trcsr #x20 :type (unsigned-byte 8))  ; #x11 SCI Transmit/Receive Control & Status (TDRE=1)
  (rdr 0 :type (unsigned-byte 8))       ; #x12 SCI Receive Data Register
  (tdr 0 :type (unsigned-byte 8))       ; #x13 SCI Transmit Data Register
  (ramcr #xC0 :type (unsigned-byte 8))  ; #x14 RAM Control Register (STBY/RAME)
  (io-regs (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (32)))
  (cycles 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8))
  (refused 0 :type (unsigned-byte 8)))

(defconstant +cc-c+     #x01)
(defconstant +cc-v+     #x02)
(defconstant +cc-z+     #x04)
(defconstant +cc-n+     #x08)
(defconstant +cc-i+     #x10)
(defconstant +cc-h+     #x20)
(defconstant +cc-fixed+ #xC0)

;; MC6801/MC6803/HD6303 Timer Control & Status Register (TCSR, #x0008) bits
(defconstant +tcsr-olvl+ #x01)
(defconstant +tcsr-iedg+ #x02)
(defconstant +tcsr-etoi+ #x04) ; Enable Timer Overflow Interrupt
(defconstant +tcsr-eoci+ #x08) ; Enable Output Compare Interrupt
(defconstant +tcsr-eici+ #x10) ; Enable Input Capture Interrupt
(defconstant +tcsr-tof+  #x20) ; Timer Overflow Flag
(defconstant +tcsr-ocf+  #x40) ; Output Compare Flag
(defconstant +tcsr-icf+  #x80) ; Input Capture Flag

;; MC6801/MC6803/HD6303 SCI TRCSR (#x0011) bits
(defconstant +trcsr-wu+   #x01)
(defconstant +trcsr-te+   #x02)
(defconstant +trcsr-tie+  #x04)
(defconstant +trcsr-re+   #x08)
(defconstant +trcsr-rie+  #x10)
(defconstant +trcsr-tdre+ #x20)
(defconstant +trcsr-orfe+ #x40)
(defconstant +trcsr-rdrf+ #x80)

(defconstant +vec-trap+  #xFFEE) ; HD6303 illegal opcode / address error trap
(defconstant +vec-sci+   #xFFF0)
(defconstant +vec-tof+   #xFFF2)
(defconstant +vec-ocf+   #xFFF4)
(defconstant +vec-icf+   #xFFF6)
(defconstant +vec-irq+   #xFFF8)
(defconstant +vec-swi+   #xFFFA)
(defconstant +vec-nmi+   #xFFFC)
(defconstant +vec-reset+ #xFFFE)

(defconstant +exc-refused+ 1)

(defregs m6800
  (a :width 8) (b :width 8)
  (cc :width 8 :role :flags :codes (cf vf zf nf hf)
      :fields ((cf 0) (vf 1) (zf 2) (nf 3) (imf 4) (hf 5)))
  (x :width 16) (sp :width 16))

(defexceptions m6800 :place (m6800-exc cpu)
  :kinds ((:not-described +exc-refused+)))

(defcontrol m6800 :pc (m6800-pc cpu) :npc (m6800-npc cpu) :addr-width 16 :insn-bytes 1 :rel-base :pc)

(defmem m6800 :order :be :addr-width 16 :bus m6800-bus)
