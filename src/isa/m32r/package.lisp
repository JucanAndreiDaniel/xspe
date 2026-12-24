;;;; package.lisp - the M32R/M32RX/M32R2 ISA package (src/isa/m32r/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.m32r
  (:use :cl :core)
  (:export #:m32r #:make-m32r
           #:m32r-r #:m32r-a0 #:m32r-a1 #:m32r-psw #:m32r-bbpsw
           #:m32r-spi #:m32r-spu #:m32r-evb #:m32r-bpc #:m32r-bbpc
           #:m32r-lock #:m32r-pc #:m32r-npc #:m32r-exc #:m32r-trap-vec
           #:+exc-none+ #:+exc-illegal+ #:+exc-trap+
           #:m32r-cond #:m32r-set-cond
           #:m32r-acc-read #:m32r-acc-write
           #:m32r-encodings #:m32r-encoding #:m32r-bits #:m32r-feature #:m32r-pipe
           #:m32r-execute #:m32r-decode #:m32r-fetch16 #:m32r-step #:m32r-run
           #:m32r-emit16 #:m32r-emit32 #:m32r-assemble
           #:m32r-insn-cost #:m32r-insn-cost-units))
