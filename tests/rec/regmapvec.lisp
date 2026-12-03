;; The vector scratch is a role guests of one build share: the PPU's map gives
;; all sixteen XMM registers to it (its plans' temporaries) and none to
;; :vec-alias; a second guest whose map keeps the old eight is refused when the
;; build makes it, with both lists.
(in-package :rec)

(format t "the build's vector scratch: ~D registers, ~A~%" +rec-nvscratch+ (regmap-numbers :vec-scratch))
(format t "the PPU's :vec-alias: ~A~%" (or (cdr (assoc :vec-alias (cdr (assoc :ppu *rec-regmaps*)))) "none"))

(define-regmap :other
    ((:membase r9)
     (:context r10)
     (:vec-scratch xmm0 xmm1 xmm2 xmm3 xmm4 xmm5 xmm6 xmm7)
     (:scratch rax rcx rdx rsi rdi r8 rbx rbp))
  :state isa.spu::spu)
(format t "not reached~%")
