;;;; spux86m.lisp - the SPU on x86-64: the host register map.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The first half of the SPU -> x86-64 pair (the glue is spux86.lisp): the
;;;; register map must be known before emit.lisp loads. The roles a block's
;;;; trampolines use are the PPU's (a build's guests share them); the SPU's
;;;; registers are 128 bits wide, so no GPR holds one: it has no GPR
;;;; aliases, and its vector ones wait for the 128-bit emitters.

(in-package :rec)

(define-regmap :spu
    ((:membase r9)
     (:context r10)
     (:vec-scratch xmm0 xmm1 xmm2 xmm3 xmm4 xmm5 xmm6 xmm7)
     (:vec-alias xmm8 xmm9 xmm10 xmm11 xmm12 xmm13 xmm14 xmm15)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp))
  :state isa.spu::spu)
