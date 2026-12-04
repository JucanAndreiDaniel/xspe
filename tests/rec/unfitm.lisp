;; a register map too small for a plan (rec_unfit): one XMM temporary
(in-package :rec)

(define-regmap :spu
    ((:membase r9)
     (:context r10)
     (:vec-scratch xmm0)
     (:vec-alias)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp))
  :state isa.spu::spu)
