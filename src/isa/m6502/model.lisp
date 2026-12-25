;;;; model.lisp - the 6502 family's models: several in one build, each its own ISA, from one description.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One description serves every CPU of the family, as src/isa/mips does
;;;; for its models: each model file (model/<name>.lisp, XSPE_M6502_MODELS)
;;;; is a core model (src/core/model.lisp, docs/norm.md topic 9) and an ISA
;;;; of its own name on the one state M6502,
;;;;
;;;;   (defmodel mos6510 :family m6502 :features (:nmos :decimal :undoc :port) ...)
;;;;   (defisa mos6510 :width 24 :endian :little :state m6502)
;;;;
;;;; and DEFOP (defop.lisp) defines an instruction once for every loaded model
;;;; that has its opcode. A body's differences between models are core's
;;;; model forms (FEATURE-CASE, MODEL-CASE, MODEL-VALUE), resolved when the
;;;; body expands for its model: the generated C has one function per model
;;;; and opcode and tests no model at run time (docs/design.md, "Zero cost").
;;;;
;;;; The features (a model lists the ones it has):
;;;;   :nmos     the NMOS core [MCS6500] and its bus [64DOC]: the dummy write of
;;;;             a read-modify-write, the dummy read at the address before its
;;;;             high byte is fixed, JMP ($xxFF) reading its high byte from
;;;;             $xx00, the decimal mode's N, V and Z from the binary sum
;;;;   :undoc    the NMOS opcodes the manual does not list [NMOS-NMS]
;;;;   :decimal  the D flag selects decimal arithmetic (the 2A03 has none [NESDEV])
;;;;   :cmos     the 65C02's core [W65C02S]: new instructions and modes, the
;;;;             NMOS quirks fixed, the decimal mode's flags valid at the
;;;;             price of a cycle, every opcode defined (the others are NOPs)
;;;;   :bitops   RMB, SMB, BBR, BBS (Rockwell's [R65C02], WDC's, the HuC6280's)
;;;;   :wai-stp  WAI and STP (WDC's [W65C02S])
;;;;   :port     the 6510's on-chip I/O port at $0000 (direction) and $0001
;;;;             (data) [MOS6510]; :port-mask gives its bits
;;;;   :a13      the 6507's 13 address lines [MOS6507]
;;;;   :c816     the WDC 65C816S 8/16-bit core [W65C816S]: 24-bit addresses
;;;;             (PBR, DBR), 16-bit A/X/Y/S and direct page D, emulation
;;;;             (E=1) and native (E=0) modes with M/X widths, block moves
;;;;   :huc      the HuC6280's own [HUC6280]: MPR banking, the T flag, block moves
;;;;
;;;; and the properties:
;;;;   :insn-bits  the instruction word the decoder reads: the opcode and the
;;;;               operand bytes after it, little-endian (24 for the 6502's
;;;;               three bytes, 56 for the HuC6280's seven of a block move)
;;;;   :port-mask  the 6510's port pins (#x3F: P0-P5; the 8502's #x7F)
;;;;   :rwidth     the width of A, X and Y (8; 16 on the 65C816)

(in-package :isa.m6502)

;; the build's models of the family (src/core/model.lisp, cmake/models.cmake); each names its own ISA
(define-isa-model-accessors m6502 :role :cpu :sym-prefix :none :prop t :has t)

;; a model's ISA: its DEFMODEL and its DEFISA in one form (model/<name>.lisp)
(defmacro defm6502 (name &rest props)
  `(progn
     (defmodel ,name :family m6502 ,@props)
     (defisa ,name :width ,(getf props :insn-bits) :endian :little :state m6502
       :doc ,(format nil "the 6502 family, the model ~(~A~)" name))))
