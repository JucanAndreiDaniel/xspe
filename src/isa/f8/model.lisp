;;;; model.lisp - the F8 models: the 3850 CPU with the memory chips that hold its address registers.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The 3850 CPU has the accumulator, the status register W, the ISAR and
;;;; the 64 bytes of scratchpad. It has no program counter and no data
;;;; counter: each memory chip keeps its own copy of PC0, PC1 and DC0, and
;;;; the 3852 DMI and the 3853 SMI also keep DC1 ([F8GP77] 2.6.2: "the 3852
;;;; has one Program Counter (PC0), one Stack Pointer (PC1) and two Data
;;;; Counters (DC0 and DC1)"). The chip set is thus a part of the ISA: XDC
;;;; exchanges DC0 and DC1, and "since 3851 PSU have no DC1 register, this
;;;; switch instruction has no effect on 3851 PSU" (the same section).
;;;;
;;;; Each chip set is a model (core's DEFMODEL, docs/norm.md topic 9) and an
;;;; ISA of its own on the one state F8, as Malbolge's models are:
;;;;
;;;;   f3851  the 3850 with 3851 PSUs only: no DC1, XDC changes nothing
;;;;   f3853  the 3850 with a 3852 DMI or a 3853 SMI (and no PSU whose DC0
;;;;          can differ): DC1, XDC exchanges
;;;;
;;;; The feature :dc1 says that the model has DC1. A system with both kinds
;;;; of chips has two values of DC0 after an XDC ([F8GP77] 2.6.2: "it is
;;;; possible for the 3852 DMI Data Counter (DC0) to have contents which
;;;; differ from 3851 PSU"). A model holds one value of each register, so
;;;; it does not describe that system: the README names this refusal.

(in-package :isa.f8)

(define-isa-model-accessors f8)

;; (define-f8-model name :features (...) :doc "..."): the model and its ISA. The
;; instruction word is 24 bits: the opcode byte in bits 23-16, then the bytes
;; after it (an instruction of one or two bytes leaves the low bytes undecoded)
(defmacro define-f8-model (name &rest props)
  `(progn
     (defmodel ,name :family f8 ,@props)
     (defisa ,name :width 24 :endian :big :state f8
       :doc ,(format nil "Fairchild F8, the chip set ~(~A~)" name))))
