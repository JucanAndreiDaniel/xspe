;;;; package.lisp - the LatticeMico32 ISA package (src/isa/lm32/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.lm32
  (:use :cl :core)
  (:export #:lm32 #:make-lm32 #:lm32-r #:lm32-csr
           #:lm32-pc #:lm32-npc #:lm32-icc-count #:lm32-dcc-count
           #:lm32-exc-entered #:lm32-exc #:lm32-user-op
           #:+csr-ie+ #:+csr-im+ #:+csr-ip+ #:+csr-icc+ #:+csr-dcc+ #:+csr-cc+
           #:+csr-cfg+ #:+csr-eba+ #:+csr-dc+ #:+csr-deba+ #:+csr-cfg2+
           #:+csr-jtx+ #:+csr-jrx+
           #:+csr-bp0+ #:+csr-bp1+ #:+csr-bp2+ #:+csr-bp3+
           #:+csr-wp0+ #:+csr-wp1+ #:+csr-wp2+ #:+csr-wp3+
           #:+exc-none+ #:+exc-illegal+ #:+exc-break+ #:+exc-scall+ #:+exc-divide-zero+
           #:+exc-bus-error+ #:+exc-user+ #:+exc-ibus-error+ #:+exc-watchpoint+
           #:+exc-irq+ #:+exc-hw-break+ #:+exc-step+
           #:+lm32-vec-reset+ #:+lm32-vec-break+ #:+lm32-vec-ibus+ #:+lm32-vec-watch+
           #:+lm32-vec-dbus+ #:+lm32-vec-divzero+ #:+lm32-vec-irq+ #:+lm32-vec-scall+
           #:lm32-load #:lm32-store
           #:lm32-cfg-word #:lm32-cfg2-word #:lm32-csr-read #:lm32-csr-write
           #:lm32-jrx-push #:lm32-jtx-pop #:lm32-bp-match-p #:lm32-wp-match-p
           #:lm32-enter-exception #:lm32-raise-irq #:lm32-clear-irq
           #:lm32-take-exception #:lm32-check-interrupt #:lm32-reset
           #:lm32-encodings #:lm32-encoding #:lm32-feature
           #:lm32-execute #:lm32-decode #:lm32-fetch #:lm32-reset-pc
           #:lm32-step #:lm32-run #:lm32-step-sys #:lm32-run-sys
           #:lm32-emit32 #:lm32-assemble #:lm32-load-program
           #:lm32-insn-cost #:lm32-insn-cost-units))
