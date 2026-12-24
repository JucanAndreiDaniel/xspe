;;;; package.lisp - the LatticeMico32 ISA package (src/isa/lm32/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.lm32
  (:use :cl :core)
  (:export #:lm32 #:make-lm32 #:lm32-r #:lm32-csr
           #:lm32-pc #:lm32-npc #:lm32-exc #:lm32-user-op
           #:+csr-ie+ #:+csr-im+ #:+csr-ip+ #:+csr-cc+ #:+csr-cfg+ #:+csr-eba+ #:+csr-deba+
           #:+exc-none+ #:+exc-illegal+ #:+exc-break+ #:+exc-scall+ #:+exc-divide-zero+
           #:+exc-bus-error+ #:+exc-user+
           #:lm32-load #:lm32-store #:lm32-csr-read
           #:lm32-encodings #:lm32-encoding #:lm32-feature
           #:lm32-execute #:lm32-decode #:lm32-fetch #:lm32-reset-pc #:lm32-step #:lm32-run
           #:lm32-emit32 #:lm32-assemble #:lm32-load-program
           #:lm32-insn-cost #:lm32-insn-cost-units))
