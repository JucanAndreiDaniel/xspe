;; a register map too small for a plan (rec_unfit): one XMM temporary
(in-package :rec)

(define-regmap
    ((:membase r9)
     (:context r10)
     (:gpr-alias r11 r12 r13 r14 r15)
     (:vec-scratch xmm0)
     (:vec-alias)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp)))
