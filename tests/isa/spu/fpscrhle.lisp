;; an hle build (hlebuild.lisp, loaded after core) leaves out the single-precision FPSCR flags:
;; the values of spu_fpscr's first program, the FPSCR 0 after them (spu_fpscr: OVF and DIFF set),
;; and a double-precision operation's flags still set (INX of 1 + 2^-54)
(in-package :isa.spu)

(format t "build has hle: ~A~%" (build-has :hle))
(let ((cpu (run-spu
            '((lqr 1 a1) (lqr 2 b1) (lqr 3 d1) (lqr 4 d2)
              (fa 10 1 2) (fs 11 1 2) (fm 12 1 2) (fma 13 1 2 1) (frest 14 2) (csflt 15 1 155)
              (fscrrd 20)
              (dfa 16 3 4) (fscrrd 21)
              (stop 0)
              (:align 16)
              a1 (:quad #x3F8000003DCCCCCD7F80000000800000)
              b1 (:quad #x40000000404000007F8000003F000000)
              d1 (:quad #x3FF00000000000003C90000000000000)
              d2 (:quad #x3FF00000000000003FF0000000000000)))))
  (show-regs cpu 10 11 12 13 14 15 20 16 21))
