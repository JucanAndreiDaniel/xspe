;; Guests of one build share the roles a block's trampolines use: a second
;; guest whose map gives the context another register is refused when the
;; build makes it, with both maps' registers.
(in-package :rec)

(define-regmap :other
    ((:membase r9)
     (:context r11)
     (:vec-scratch xmm0)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp))
  :state isa.spu::spu)
(format t "not reached~%")
