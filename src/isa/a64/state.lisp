;;;; state.lisp - A64's state at EL0 and the accessors every semantics body uses (docs/norm.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The general registers X0-X30 and the stack pointer, one file of 32 as
;;;; ScarletNX's nx.sail keeps them (GPR, 31 the SP of EL0); the condition
;;;; flags NZCV (PSTATE.N Z C V, a flags register: Arm ARM D1.2.5); the pc.
;;;; Register number 31 is the zero register or the stack pointer as the
;;;; encoding says (Arm ARM C1.2.5): XREG reads it as zero, XREG-SP as the SP,
;;;; and SET-X drops a write to it, SET-X-SP writes the SP. A 32-bit (W)
;;;; result is zero-extended into the X register (Arm ARM C1.2.4,
;;;; SET-REG-EXT :zero). Memory is little-endian (nx.sail: no big-endian
;;;; data at EL0), at 64-bit addresses in the core's wide space of 39 bits
;;;; (src/core/mem.lisp), Horizon's address space; a machine with another
;;;; space declares DEFMEM again. The
;;;; exclusive monitor is ScarletNX's, value based (nx.sail's
;;;; GuestLoadExclusive, cpu.h's ldx and stx): a load-exclusive arms it with
;;;; its address, size and the value it read; a store-exclusive stores when
;;;; it is armed for that address and a size that covers the store's, and
;;;; the memory still holds that value; every store-exclusive clears it.
;;;; SVC raises :syscall and BRK :breakpoint with the pc on the instruction:
;;;; the machine reads the immediate from the word there. The EL0 system
;;;; registers are state slots (sys.lisp). The FP and SIMD registers are not
;;;; described yet.

(in-package :isa.a64)

(defisa a64 :width 32 :endian :little :state a64
  :doc "AArch64 A64 at EL0: encodings from ScarletNX's a64.sail, docs/a64-from-sail.md")

(defstruct (a64 (:conc-name a64-))
  (x (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))   ; X0-X30, and the SP at 31
  (nzcv 0 :type (unsigned-byte 4))
  (pc 0 :type (unsigned-byte 64))
  (npc 0 :type (unsigned-byte 64))
  (exc 0 :type (unsigned-byte 8))
  ;; the exclusive monitor: armed, its address, its size (log2 of the bytes
  ;; of one register, +16 for a pair) and the value read (a pair of
  ;; doublewords: lo the first, hi the second)
  (excl-on 0 :type (unsigned-byte 1))
  (excl-addr 0 :type (unsigned-byte 64))
  (excl-size 0 :type (unsigned-byte 8))
  (excl-lo 0 :type (unsigned-byte 64))
  (excl-hi 0 :type (unsigned-byte 64))
  ;; the EL0 system registers that hold state (sys.lisp): TPIDR_EL0 (the
  ;; thread pointer, read and written), TPIDRRO_EL0 (read only at EL0: the
  ;; system sets it), FPCR and FPSR (the bits the Cortex-A57 keeps)
  (tpidr 0 :type (unsigned-byte 64))
  (tpidrro 0 :type (unsigned-byte 64))
  (fpcr 0 :type (unsigned-byte 32))
  (fpsr 0 :type (unsigned-byte 32)))

(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)
(defconstant +exc-syscall+ 2)
(defconstant +exc-breakpoint+ 3)

(defregs a64
  (gpr :count 32 :width 64 :role :gpr :slot a64-x)
  ;; PSTATE's N Z C V, here as the bits 3 2 1 0 (NZCV's 31-28)
  (nzcv :width 4 :role :flags :slot a64-nzcv :fields ((v 0) (c 1) (z 2) (n 3))))

(defexceptions a64 :place (a64-exc cpu)
  :kinds ((:illegal +exc-illegal+) (:syscall +exc-syscall+) (:breakpoint +exc-breakpoint+)))
(defcontrol a64 :pc (a64-pc cpu) :npc (a64-npc cpu) :addr-width 64 :insn-bytes 4 :rel-base :pc)
(defmem a64 :order :le :addr-width 64 :space 39)

;;; register 31 by the encoding: the zero register, or the stack pointer
(defmacro xreg (n w)
  (let ((g (gensym "N")))
    `(let ((,g ,n)) (wrap ,w (if (= ,g 31) 0 (reg gpr ,g))))))
(defmacro xreg-sp (n w) `(wrap ,w (reg gpr ,n)))
(defmacro set-x (n w v)
  (let ((g (gensym "N")))
    `(let ((,g ,n)) (unless (= ,g 31) (set-reg-ext gpr ,g ,w ,v :zero)))))
(defmacro set-x-sp (n w v) `(set-reg-ext gpr ,n ,w ,v :zero))

;;; the flags of a W-bit result r of a + b + cin (AddWithCarry, Arm ARM J1.1.3),
;;; and of a logical result (C and V 0)
(defmacro set-nzcv-add (w r a b cin)
  `(set-reg-fields nzcv n (bit-at ,r ,(- w 1)) z (b2i (= ,r 0))
                        c (carry-out ,w ,a ,b ,cin) v (add-overflow ,w ,a ,b ,cin)))
(defmacro set-nzcv-logic (w r)
  `(set-reg-fields nzcv n (bit-at ,r ,(- w 1)) z (b2i (= ,r 0)) c 0 v 0))
