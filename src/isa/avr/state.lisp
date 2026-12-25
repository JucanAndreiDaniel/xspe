;;;; state.lisp - AVR's architected state, memory spaces and helpers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [AVRISAM] chapters 2-4: 32 general-purpose 8-bit registers r0-r31
;;;; (register pairs X = r27:r26, Y = r29:r28, Z = r31:r30), 8-bit SREG
;;;; (I T H S V N Z C), 16-bit stack pointer SP (post-decrement on push,
;;;; pre-increment on pop), extended address registers RAMPD/RAMPX/RAMPY/RAMPZ
;;;; and EIND, and word-addressed program counter PC (16 or 22 bits).
;;;;
;;;; Harvard memory layout in core's 32-bit flat guest memory (matching GNU
;;;; binutils' AVR ELF LMA convention [BINUTILS]):
;;;;   #x000000..#x7FFFFF  program flash (little-endian 16-bit instruction words)
;;;;   #x800000..#x8FFFFF  data space (mapped GPRs/I/O + SRAM)
;;;; Standard AVR (:avr2): data #x00..#x1F map to r0..r31, #x20..#x5F to I/O
;;;; #x00..#x3F (RAMPD #x38, RAMPX #x39, RAMPY #x3A, RAMPZ #x3B, EIND #x3C,
;;;; SPL #x3D, SPH #x3E, SREG #x3F), and #x60+ to SRAM.
;;;; Reduced-core AVRrc (:tiny): data #x00..#x3F map to I/O #x00..#x3F and
;;;; #x40+ to SRAM (GPRs are not memory-mapped).

(in-package :isa.avr)

(defisa avr :width 16 :endian :little :state avr
  :doc "Atmel/Microchip 8-bit AVR RISC architecture")

(defstruct (avr (:conc-name avr-))
  (r (make-array 32 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (32)))
  (sreg 0 :type (unsigned-byte 8))      ; [7:0] = I T H S V N Z C
  (sp 0 :type (unsigned-byte 16))       ; stack pointer (SPL/SPH)
  (rampd 0 :type (unsigned-byte 8))     ; extended direct data address [23:16]
  (rampx 0 :type (unsigned-byte 8))     ; extended X pointer [23:16]
  (rampy 0 :type (unsigned-byte 8))     ; extended Y pointer [23:16]
  (rampz 0 :type (unsigned-byte 8))     ; extended Z pointer / ELPM [23:16]
  (eind 0 :type (unsigned-byte 8))      ; extended indirect jump/call [21:16]
  ;; System / MCU control & peripheral registers
  (mcucr 0 :type (unsigned-byte 8))     ; MCU Control Register (I/O #x35: IVCE[0], IVSEL[1])
  (ivce-cnt 0 :type (unsigned-byte 8))  ; 4-cycle window after writing MCUCR.IVCE=1
  (smcr 0 :type (unsigned-byte 8))      ; Sleep Mode Control Register (I/O #x33: SE[0], SM[3:1])
  (spmcsr 0 :type (unsigned-byte 8))    ; Store Program Memory Control/Status (I/O #x37)
  (eear 0 :type (unsigned-byte 16))     ; EEPROM Address Register (EEARL #x21 / EEARH #x22)
  (eedr 0 :type (unsigned-byte 8))      ; EEPROM Data Register (I/O #x20)
  (eecr 0 :type (unsigned-byte 8))      ; EEPROM Control Register (I/O #x1F)
  (eempe-cnt 0 :type (unsigned-byte 8)) ; 4-cycle master write enable window for EEPROM
  (io (make-array 64 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (64)))
  (io-ext (make-array 416 :element-type '(unsigned-byte 8) :initial-element 0)
   :type (simple-array (unsigned-byte 8) (416))) ; extended I/O #x60..#x1FF
  (eeprom (make-array 4096 :element-type '(unsigned-byte 8) :initial-element #xFF)
   :type (simple-array (unsigned-byte 8) (4096)))
  (spm-buf (make-array 256 :element-type '(unsigned-byte 8) :initial-element #xFF)
   :type (simple-array (unsigned-byte 8) (256))) ; 128-word SPM page temporary buffer
  ;; Interrupt controller & system execution state
  (irq-pending 0 :type (unsigned-byte 64)) ; bitmask of pending vectors (bit 1..63; low bit = high prio)
  (boot-base 0 :type (unsigned-byte 32))   ; bootloader IVT word address (when MCUCR.IVSEL=1)
  (vec-stride 2 :type (unsigned-byte 8))   ; words per vector entry (2 for JMP devices, 1 for RJMP)
  (sei-delay 0 :type (unsigned-byte 8))    ; 1-insn interrupt-enable delay after SEI/RETI
  (sleeping 0 :type (unsigned-byte 8))     ; 1 when halted in SLEEP awaiting enabled IRQ
  (sys-mode 0 :type (unsigned-byte 8))     ; 1 enables MCU system-mode SLEEP/SPM execution
  (pc 0 :type (unsigned-byte 32))       ; current instruction word address (up to 22 bits)
  (npc 0 :type (unsigned-byte 32))      ; next instruction word address
  (exc 0 :type (unsigned-byte 8))       ; pending exception/trap, polled by run loop
  (wdr-count 0 :type (unsigned-byte 32))) ; watchdog reset counter (WDR)

(defconstant +avr-data-base+ #x800000)

;;; pending exceptions / traps (avr-exc)
(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-break+ 2)
(defconstant +exc-sleep+ 3)
(defconstant +exc-spm+ 4)

;;; System I/O bit masks [AVRISAM] / ATmega datasheet
(defconstant +mcucr-ivce+ #x01)
(defconstant +mcucr-ivsel+ #x02)
(defconstant +smcr-se+ #x01)
(defconstant +spmcsr-spmen+ #x01)
(defconstant +spmcsr-pgers+ #x02)
(defconstant +spmcsr-pgwrt+ #x04)
(defconstant +eecr-eere+ #x01)
(defconstant +eecr-eepe+ #x02)
(defconstant +eecr-eempe+ #x04)
(defconstant +eecr-eerie+ #x08)

(defexceptions avr :place (avr-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:break +exc-break+)
          (:sleep +exc-sleep+) (:spm +exc-spm+)))

(defregs avr
  (gpr :count 32 :width 8 :role :gpr :slot avr-r)
  (sreg :width 8 :role :flags :codes (c z n v s h) :slot avr-sreg
        :fields ((c 0) (z 1) (n 2) (v 3) (s 4) (h 5) (t 6) (i 7)))
  (sp :width 16 :slot avr-sp)
  (rampd :width 8 :slot avr-rampd)
  (rampx :width 8 :slot avr-rampx)
  (rampy :width 8 :slot avr-rampy)
  (rampz :width 8 :slot avr-rampz)
  (eind :width 8 :slot avr-eind))

;; PC is a word address (up to 22 bits): insn-bytes = 1 word, rel-base = :next (PC + 1 + offset)
(defcontrol avr :pc (avr-pc cpu) :npc (avr-npc cpu)
  :addr-width 22 :storage 32 :insn-bytes 1 :rel-base :next)

(defmem avr :order :le :addr-width 32)

;;; ---- field assembly helpers (matching gen/opcodes.lisp field names) -------

(defmacro avr-rr () `(logior (ash r1 4) r0))
(defmacro avr-rd4 () `(+ 16 rd4))
(defmacro avr-rr4 () `(+ 16 rr4))
(defmacro avr-rd3 () `(+ 16 rd3))
(defmacro avr-rr3 () `(+ 16 rr3))
(defmacro avr-rw () `(+ 24 (ash rw 1)))
(defmacro avr-k8 () `(logior (ash k1 4) k0))
(defmacro avr-k6 () `(logior (ash k1 4) k0))
(defmacro avr-io6 () `(logior (ash p1 4) p0))
(defmacro avr-q6 () `(logior (ash q2 5) (ash q1 3) q0))
;; AVRTINY 16-bit LDS/STS 7-bit address in 0x40..0xBF ([BINUTILS] opcodes/avr-dis.c)
(defmacro avr-tiny-addr ()
  `(logior (ash (logxor 1 (bit-at k1 0)) 7)
           (ash (bit-at k1 0) 6)
           (ash (bit-field k1 1 2) 4)
           k0))
