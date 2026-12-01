;; SPU floating point on the IEEE primitives: the cases the soft float's own
;; test had (spu_soft, before src/isa/spu/soft.lisp went), now through the
;; instructions, and the FPSCR flags each sets ([SPUISA] 9.1-9.3)

(in-package :isa.spu)

;; single precision: each pair (a, b) of the old test in one lane;
;; r10.. fa, fs, fm, fma (a*b+a), frest b; then the flags; then the FPSCR
;; cleared and an operation without flags (fa of plain values)
(let ((cpu (run-spu
            '((lqr 1 a1) (lqr 2 b1) (lqr 3 a2) (lqr 4 b2) (il 9 0)
              (fa 10 1 2) (fs 11 1 2) (fm 12 1 2) (fma 13 1 2 1) (frest 14 2)
              (fscrrd 20) (fscrwr 9)
              (fa 15 3 4) (fs 16 3 4) (fm 17 3 4) (fma 18 3 4 3) (frest 19 4)
              (fscrrd 21) (fscrwr 9)
              (fa 22 1 1) (fscrrd 23)
              (stop 0)
              (:align 16)
              a1 (:quad #x3F8000003DCCCCCD7F80000000800000)
              b1 (:quad #x40000000404000007F8000003F000000)
              a2 (:quad #xBF800000004000004B8000007F7FFFFF)
              b2 (:quad #x3F8000003F800000B380000000800000)))))
  (show-regs cpu 10 11 12 13 14 20 15 16 17 18 19 21 22 23))

;; csflt (the operand is the scale): an underflow (1 / 2^155 < Smin), and
;; an overflow (2^31 * 2^100 > Smax)
(let ((cpu (run-spu
            '((lqr 1 i1) (il 9 0)
              (csflt 10 1 155) (fscrrd 11) (fscrwr 9)
              (csflt 12 1 -100) (fscrrd 13)
              (stop 0)
              (:align 16)
              i1 (:quad #x7FFFFFFF000000010000000080000000)))))
  (show-regs cpu 10 11 12 13))

;; double precision in each rounding mode (FPSCR RN0 = RN1): 1 + 2^-54 and
;; -1 - (2^-54 + ulp); an overflow and a denormal result; x - x; then the
;; flags. Then a fused multiply-add, NaNs, a denormal operand
(let ((cpu (run-spu
            '((lqr 1 d1) (lqr 2 d2) (lqr 3 d3) (lqr 4 d4) (lqr 5 d5) (il 9 0)
              (lqr 30 rn0) (fscrwr 30) (dfa 10 1 2) (dfm 11 3 4) (dfa 12 1 5) (fscrrd 13)
              (lqr 30 rn1) (fscrwr 30) (dfa 14 1 2) (dfm 15 3 4) (dfa 16 1 5) (fscrrd 17)
              (lqr 30 rn2) (fscrwr 30) (dfa 18 1 2) (dfm 19 3 4) (dfa 20 1 5) (fscrrd 21)
              (lqr 30 rn3) (fscrwr 30) (dfa 22 1 2) (dfm 23 3 4) (dfa 24 1 5) (fscrrd 25)
              (fscrwr 9)
              (lqr 26 f1) (lqr 27 f2) (dfma 27 26 26) (fscrrd 28) (fscrwr 9)
              (lqr 31 n1) (lqr 32 n2) (dfa 33 31 32) (dfm 34 31 9) (fscrrd 35) (fscrwr 9)
              (lqr 36 dn) (dfa 37 36 1) (fesd 38 36) (frds 39 2) (fscrrd 40)
              (stop 0)
              (:align 16)
              d1 (:quad #x3FF0000000000000BFF0000000000000)
              d2 (:quad #x3C90000000000000BC90000000000001)
              d3 (:quad #x7FEFFFFFFFFFFFFF0010000000000000)
              d4 (:quad #x40000000000000003FE0000000000001)
              d5 (:quad #xBFF00000000000003FF0000000000000)
              f1 (:quad #x3FF00000000000013FF0000000000001)
              f2 (:quad #xBFF0000000000002BFF0000000000002)
              n1 (:quad #x7FF00000000000007FF0000000000001)
              n2 (:quad #xFFF00000000000003FF0000000000000)
              dn (:quad #x000000000000000100400000000000FF)
              rn0 (:quad #x00000000000000000000000000000000)
              rn1 (:quad #x00000500000000000000000000000000)
              rn2 (:quad #x00000A00000000000000000000000000)
              rn3 (:quad #x00000F00000000000000000000000000)))))
  (show-regs cpu 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 27 28 33 34 35 37 38 39 40))
