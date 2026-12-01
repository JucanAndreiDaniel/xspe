;;;; state.lisp - the x86-64 machine state the semantics bodies read and write.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; x86-64 is never emulated: this state exists so that each form's semantics
;;;; is a function that can be run on sample values (the tests) and read by
;;;; ctil's selection. Sixteen general-purpose registers, sixteen vector
;;;; registers (the low 128 bits in XMM, the upper ones of a ymm in YMMH),
;;;; RFLAGS and MXCSR (flag registers with named fields), the fault a form
;;;; raised, and MVAL, the value of a memory-only operand (m64, m128): memory
;;;; itself is not modelled. The register files, the exceptions and the byte
;;;; order are declared with core's forms (docs/norm.md, topics 1-3 and 8);
;;;; the forms' bodies have the state type X86 in scope (WITH-ISA, defx86.lisp).

(in-package :isa.x86)

(defstruct (x86 (:conc-name x86-))
  (gprs (make-array 16 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (16)))
  (xmm (make-array 16 :element-type '(unsigned-byte 128) :initial-element 0)
   :type (simple-array (unsigned-byte 128) (16)))
  (ymmh (make-array 16 :element-type '(unsigned-byte 128) :initial-element 0)
   :type (simple-array (unsigned-byte 128) (16)))
  (rflags 2 :type u64)                            ; bit 1 is reserved and reads 1 ([SDM] Vol. 1, 3.4.3)
  (mxcsr #x1F80 :type u32)                        ; SSE/AVX control and status (fp.lisp): at reset
  (fault 0 :type u8)
  (mval 0 :type (unsigned-byte 256)))

;; the register files ([SDM] Vol. 1, 3.4.1-3.4.3 and 10.2.3: RFLAGS's status
;; flags and MXCSR at their architectural positions, LSB-0)
(defregs x86
  (gpr :count 16 :width 64 :role :gpr :slot x86-gprs)
  (xmm :count 16 :width 128 :slot x86-xmm)
  (ymmh :count 16 :width 128 :slot x86-ymmh :doc "bits 255-128 of ymm n")
  (rflags :width 64 :role :flags :fields ((cf 0) (pf 2) (af 4) (zf 6) (sf 7) (of 11)))
  (mxcsr :width 32 :fields ((ie 0) (de 1) (ze 2) (oe 3) (ue 4) (pe 5) (daz 6)
                            (im 7) (dm 8) (zm 9) (om 10) (um 11) (pm 12) (rc 13 2) (ftz 15))))

;; the faults a form raises, by meaning ((raise kind) in a body: docs/norm.md,
;; topic 3), with the code X86-FAULT records: the vector number + 1 of the
;; [SDM] Vol. 3A, Table 6-1 order (#DE 1 ... #CP 20). Nothing is written back
;; after a raise: the body leaves its block.
(defexceptions x86
  :place (x86-fault cpu)
  :exit (return-from x86-sem nil)
  :kinds ((:divide-error 1) (:debug 2) (:interrupt 3) (:breakpoint 4) (:overflow 5) (:bound 6)
          (:illegal 7) (:cop-unusable 8) (:double-fault 9) (:x87-float 10) (:invalid-tss 11)
          (:segment-not-present 12) (:stack-fault 13) (:protection 14) (:page-fault 15)
          (:alignment 16) (:machine-check 17) (:float 18) (:virtualization 19)
          (:control-protection 20)))

;; memory is little-endian, 64-bit addresses ([SDM] Vol. 1, 1.3.1); the forms
;; read no memory (MVAL stands for an operand), isel's guest-memory model
;; reads this order
(defmem x86 :order :le :addr-width 64)

;; deprecated: the fault names (de ud gp xm...) of (x86-raise de), as kinds
(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *x86-faults*
    '((de :divide-error) (db :debug) (nmi :interrupt) (bp :breakpoint) (of :overflow) (br :bound)
      (ud :illegal) (nm :cop-unusable) (df :double-fault) (mf :x87-float) (ts :invalid-tss)
      (np :segment-not-present) (ss :stack-fault) (gp :protection) (pf :page-fault) (ac :alignment)
      (mc :machine-check) (xm :float) (ve :virtualization) (cp :control-protection)))
  (defun x86-fault-kind (name)
    (or (second (assoc (symbol-name name) *x86-faults* :key #'symbol-name :test #'string=))
        (error "unknown x86 fault ~S" name))))

;; general-purpose register N as W bits (8: its low byte; AH..BH are not modelled)
(defun x86-reg (cpu n w)
  (declare (type x86 cpu))
  (with-isa (x86) (wrap w (reg gpr n))))

;; a W-bit write of register N: a 32-bit write zero extends to 64 bits, an
;; 8- or 16-bit one keeps the rest ([SDM] Vol. 1, 3.4.1.1). defx86's
;; write-back spells it SET-REG-EXT with the operand's width.
(defun x86-set-reg (cpu n w v)
  (declare (type x86 cpu))
  (with-isa (x86)
    (case w
      (64 (set-reg-ext gpr n 64 v :zero))
      (32 (set-reg-ext gpr n 32 v :zero))
      (16 (set-reg-ext gpr n 16 v :keep))
      (t (set-reg-ext gpr n 8 v :keep)))))

;; vector register N as W (128 or 256) bits
(defun x86-vreg (cpu n w)
  (declare (type x86 cpu))
  (with-isa (x86)
    (if (= w 256)
        (logior (ash (reg ymmh n) 128) (reg xmm n))
        (reg xmm n))))

;; a W-bit write of vector register N: a VEX form zeroes the bits above W,
;; a legacy SSE form keeps them
(defun x86-set-vreg (cpu n w v vex)
  (declare (type x86 cpu))
  (with-isa (x86)
    (set-reg xmm n (wrap 128 v))
    (cond ((= w 256) (set-reg ymmh n (bit-field v 128 128)))
          (vex (set-reg ymmh n 0))))
  nil)

;; the memory-only operand's value as W bits
(defun x86-mem (cpu w) (ldb (byte w 0) (x86-mval cpu)))
(defun x86-set-mem (cpu w v) (setf (x86-mval cpu) (ldb (byte w 0) v)) nil)

;; RFLAGS's status flags one by one, outside a body (tests): deprecated
;; readers of the six slots there were, (reg-field rflags cf) in a body
(defun x86-flag (cpu name)
  "the status flag NAME (cf pf af zf sf of) of CPU"
  (declare (type x86 cpu))
  (ldb (byte 1 (ecase name (cf 0) (pf 2) (af 4) (zf 6) (sf 7) (of 11))) (x86-rflags cpu)))
(defun x86-set-flag (cpu name v)
  (declare (type x86 cpu))
  (setf (x86-rflags cpu)
        (dpb v (byte 1 (ecase name (cf 0) (pf 2) (af 4) (zf 6) (sf 7) (of 11))) (x86-rflags cpu))))
(defun x86-cf (cpu) (x86-flag cpu 'cf))
(defun x86-pf (cpu) (x86-flag cpu 'pf))
(defun x86-af (cpu) (x86-flag cpu 'af))
(defun x86-zf (cpu) (x86-flag cpu 'zf))
(defun x86-sf (cpu) (x86-flag cpu 'sf))
(defun x86-of (cpu) (x86-flag cpu 'of))
