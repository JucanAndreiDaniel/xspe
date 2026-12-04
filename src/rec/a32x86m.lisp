;;;; a32x86m.lisp - AArch32 on x86-64: the host register map and the static state of a translation.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The first half of the AArch32 -> x86-64 pair (the glue is a32x86.lisp):
;;;; the register map must be known before emit.lisp loads. The roles are
;;;; the PowerPC's (ppcx86m.lisp, docs/rec.md): r9 the base of guest memory
;;;; (the flat 4 GiB of the unix resolute), r10 the AArch32 state struct
;;;; (src/isa/a32/state.lisp), r11-r15 the block's hot guest registers. A
;;;; guest register and the pc are 32 bits wide in the state, held
;;;; zero-extended in a host register. The CPSR stays one word of the state:
;;;; each of its fields (N Z C V, the T bit, the IT bits) is a place of its
;;;; own in the plans (src/isel/a32x86.lisp), written into the word by its
;;;; own commit (rec-state-field-out).

(in-package :rec)

(define-regmap :a32
    ((:membase r9)
     (:context r10)
     (:gpr-alias r11 r12 r13 r14 r15)
     (:vec-scratch xmm0)
     (:vec-alias xmm1 xmm2 xmm3 xmm4 xmm5 xmm6 xmm7 xmm8 xmm9 xmm10 xmm11 xmm12 xmm13 xmm14 xmm15)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp)
     (:gpr-bits 32)
     (:pc-bits 32)
     ;; Thumb blocks start at halfwords
     (:slot-shift 1)))

;; The state a translation knows besides the fields and the pc: the
;; instruction set (*rec-thumb*) and ITSTATE (the IT block), from the block's
;; key, followed through the block. The emitters see ITSTATE with its
;; condition AL (*rec-itstate*): the block tests the condition itself.
(declaim (type u32 *rec-thumb* *rec-it-now* *rec-it-cpsr* *rec-itstate*))
(defparameter *rec-thumb* 0 "1: the block is Thumb code (T32 and T16), 0: A32")
(defparameter *rec-it-now* 0 "ITSTATE before the instruction being translated")
(defparameter *rec-it-cpsr* 0 "ITSTATE as the code so far leaves it in the CPSR")
(defparameter *rec-itstate* 0 "ITSTATE as the emitters see it: its condition AL")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (setq *rec-statics* '((isel::itstate *rec-itstate*))))
