;; the register map of rec_spuvec's SPU blocks (spuvec.lisp): the build's
;; shared roles, every XMM register a temporary (no guest register is kept
;; in one across instructions yet, so :vec-alias has none)
(in-package :rec)

(define-regmap :spu
    ((:membase r9)
     (:context r10)
     (:vec-scratch xmm0 xmm1 xmm2 xmm3 xmm4 xmm5 xmm6 xmm7 xmm8 xmm9 xmm10 xmm11 xmm12 xmm13 xmm14 xmm15)
     (:vec-alias)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp))
  :state isa.spu::spu)
