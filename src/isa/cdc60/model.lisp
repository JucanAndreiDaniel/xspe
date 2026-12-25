;;;; model.lisp - the models of CDC's 60-bit central processor: the 6600, the 7600 and the Cyber 170s.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One description serves the line ([C170HR] section 4, "Central
;;;; Processor Instructions"; [C6000HR]). Each model is its own ISA on
;;;; the one state CDC60, as the 12-bit line's (src/isa/cdc12). DEFC60
;;;; (ops.lisp) defines an instruction once per model whose table has it.
;;;;
;;;; Properties:
;;;;
;;;;   :series  :s6000, :s7600, :s170 or :s800: which of the system
;;;;            instructions (01x) and which program stop
;;;;   :rawidth the bits of RA and FL and of the relocation adder: 18, or 21
;;;;            on the 800 series ([DTCYBER] cpu.c cpuAddRa)
;;;;
;;;; Features:
;;;;
;;;;   :cejmej  the central and monitor exchange jumps (013, the monitor
;;;;            flag); a 6000 option [C6000HR] *(unverified)*, standard on
;;;;            the 170s ([C170HR] 013)
;;;;   :cmu     the compare/move unit, 464-467 ([C170HR] "Move Indirect" to
;;;;            "Compare Uncollated": models 172 to 174, and the Cyber 70s)
;;;;   :f175    the Cyber 175's floating point limits (the 865 and 875 have
;;;;            them): a double-precision sum or a product whose exponent
;;;;            falls out of range gives zero or the infinite before its
;;;;            normalizing shift ([DTCYBER] float.c Has175Float)
;;;;   :ecsword RX and WX, 014 and 015: one word of extended memory (the 800
;;;;            series; the 7600's LCM)
;;;;   :clock   016 RC: the microsecond clock to Xj (the 800 series)
;;;;   :nowrap  a reference past the end of central memory does not wrap:
;;;;            it reads all ones (the 800 series)
;;;;   :lcm     the 7600's large core memory in place of ECS: its block
;;;;            copies and its exchange are not described (refused)
;;;;
;;;; Everything is chosen at transpile time: the generated C has one
;;;; function per model and instruction.

(in-package :isa.cdc60)

(define-isa-model-accessors cdc60 :role :cpu :prop t :has t)

;; a model's ISA. The instruction is 30 bits: the parcel at P and the next
;; one of the same word (a 15-bit instruction leaves the low 15 bits
;; undecoded; at parcel 3 they are zero)
(defmacro defcdc60 (name &rest props)
  `(progn
     (defmodel ,name :family cdc60 ,@props)
     (defisa ,name :width 30 :endian :big :state cdc60
       :doc ,(format nil "CDC 60-bit central processor, the model ~(~A~)" name))))
