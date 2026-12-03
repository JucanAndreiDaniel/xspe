;; the register map of rec_spuvec's SPU blocks (spuvec.lisp): general
;; registers as the PowerPC's, fourteen XMM temporaries (no guest register is
;; kept in one across instructions here)
(in-package :rec)

(define-regmap
    ((:membase r9)
     (:context r10)
     (:gpr-alias r11 r12 r13 r14 r15)
     (:vec-scratch xmm0 xmm1 xmm2 xmm3 xmm4 xmm5 xmm6 xmm7 xmm8 xmm9 xmm10 xmm11 xmm12 xmm13)
     (:vec-alias xmm14 xmm15)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp)))
