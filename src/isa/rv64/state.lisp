;;;; state.lisp - RV64's architected state and the accessors every semantics body uses.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [RVUNPRIV] chapter 2.1 and 4: 32 integer registers x0-x31 of XLEN = 64
;;;; bits, "x0 is hardwired with all bits equal to 0", and the pc. The
;;;; state is the same whichever role the build gives RV64: a guest's
;;;; interpreter runs on it, and as a host each instruction's semantics is
;;;; still a function of it, which the tests run on sample values and isel
;;;; reads (docs/isa.md).
;;;;
;;;; The declarations below are docs/norm.md's: the register file (defregs:
;;;; x0 hard-wired, so (set-reg gpr 0 v) is dropped and a read of x0 is a
;;;; plain read; isel reads (reg gpr n) as the operand (:reg n)), the
;;;; exceptions (defexceptions), the control flow (defcontrol: a taken branch
;;;; writes npc, relative targets from the branch's own address) and the
;;;; memory (defmem: little-endian, [RVUNPRIV] 1.4, 2.6; the core memory
;;;; takes addresses modulo 2^32, a full 64-bit address space is a
;;;; machine's concern, not done yet). Instructions are 32-bit
;;;; little-endian words (RV64-FETCH, exec.lisp). The model (model/<name>.lisp,
;;;; XSPE_RV64_MODEL) lists the extensions the build has.

(in-package :isa.rv64)

(defisa rv64 :width 32 :endian :little :state rv64
  :doc "RISC-V RV64 (RV64I so far): the skeleton of a new ISA, docs/isa.md")

(defstruct (rv64 (:conc-name rv64-))
  (x (make-array 32 :element-type '(unsigned-byte 64) :initial-element 0)
   :type (simple-array (unsigned-byte 64) (32)))
  (pc 0 :type (unsigned-byte 64))       ; the instruction being executed
  (npc 0 :type (unsigned-byte 64))      ; the next one (a taken branch writes it)
  (exc 0 :type (unsigned-byte 8)))      ; a pending exception, polled by the run loop

;;; pending exceptions (rv64-exc)
(defconstant +exc-none+ 0)
(defconstant +exc-illegal+ 1)           ; no instruction of the description has this encoding
(defexceptions rv64 :place (rv64-exc cpu) :kinds ((:illegal +exc-illegal+)))

(defregs rv64 (gpr :count 32 :width 64 :zero 0 :role :gpr :slot rv64-x))
(defcontrol rv64 :pc (rv64-pc cpu) :npc (rv64-npc cpu) :addr-width 64 :insn-bytes 4 :rel-base :pc)
(defmem rv64 :order :le :addr-width 64)

;; an N-bit access at address A for code outside an instruction (loaders, tests)
(defmacro rv-load (n a) `(with-isa (rv64) (mem ,n ,a)))
(defmacro rv-store (n a v) `(with-isa (rv64) (set-mem ,n ,a ,v)))

;;; immediates ([RVUNPRIV] 2.3, "Immediate Encoding Variants"): each is
;;; spelled from the encoding's fields, as riscv-opcodes names them
;; I-type: imm[11:0] in imm12
(defmacro i-imm () `(sext 12 imm12))
;; S-type: imm[11:5] in imm12hi, imm[4:0] in imm12lo
(defmacro s-imm () `(sext 12 (logior (ash imm12hi 5) imm12lo)))
;; B-type: imm[12|10:5] in bimm12hi, imm[4:1|11] in bimm12lo; imm[0] = 0
(defmacro b-imm ()
  `(sext 13 (logior (ash (bit-at bimm12hi 6) 12) (ash (bit-at bimm12lo 0) 11)
                    (ash (bit-field bimm12hi 0 6) 5) (ash (bit-field bimm12lo 1 4) 1))))

