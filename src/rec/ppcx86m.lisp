;;;; ppcx86m.lisp - PowerPC on x86-64: the host register map.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The first half of the PowerPC -> x86-64 pair (the glue is ppcx86.lisp):
;;;; the register map must be known before emit.lisp loads.
;;;;
;;;; The fixed map the user asked for (docs/rec.md); a role is a one-line
;;;; change here. r9 is the base of guest memory (the unix resolute maps the
;;;; PS3's 4 GiB effective address space flat), r10 the PPU state struct
;;;; (src/isa/ppc/state.lisp). The user's list named r10 both as the runtime
;;;; pointer and as the first hot alias; r10 is the runtime pointer only, so
;;;; the aliases start at r11 (to be confirmed). xmm0-7 are the vector
;;;; scratch every guest of a build shares (128-bit plans take up to eight),
;;;; xmm8-15 for FPR/VMX plans (none yet).

(in-package :rec)

(define-regmap :ppu
    ((:membase r9)
     (:context r10)
     (:gpr-alias r11 r12 r13 r14 r15)
     (:vec-scratch xmm0 xmm1 xmm2 xmm3 xmm4 xmm5 xmm6 xmm7)
     (:vec-alias xmm8 xmm9 xmm10 xmm11 xmm12 xmm13 xmm14 xmm15)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp))
  :state isa.ppc::ppu)
