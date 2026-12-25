;;;; package.lisp - the Zilog eZ80 ISA package (src/isa/ez80/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.ez80
  (:use :cl :core)
  (:export #:ez80 #:make-ez80
           #:ez80-a #:ez80-f #:ez80-a2 #:ez80-f2
           #:ez80-bc #:ez80-de #:ez80-hl #:ez80-bc2 #:ez80-de2 #:ez80-hl2
           #:ez80-ix #:ez80-iy #:ez80-spl #:ez80-sps
           #:ez80-i #:ez80-r #:ez80-mbase #:ez80-adl #:ez80-madl
           #:ez80-iff1 #:ez80-iff2 #:ez80-im #:ez80-halt #:ez80-slp
           #:ez80-irq #:ez80-nmi #:ez80-nmilast #:ez80-ivec #:ez80-sys-mode
           #:ez80-pc #:ez80-npc #:ez80-io #:ez80-exc
           #:+exc-none+ #:+exc-illegal+
           #:ez80-io-read-hook #:ez80-io-write-hook #:ez80-rst-to
           #:ez80-reti-hook #:ez80-irq-ack-hook
           #:ez80-serve-nmi #:ez80-serve-irq #:ez80-check-irqs
           #:ez80-raise-irq #:ez80-clear-irq #:ez80-raise-nmi #:ez80-clear-nmi
           #:ez80-main-entries #:ez80-cb-entries #:ez80-ed-entries
           #:ez80-dd-entries #:ez80-fd-entries
           #:ez80-execute #:ez80cb-execute #:ez80ed-execute #:ez80dd-execute #:ez80fd-execute
           #:ez80-decode #:ez80cb-decode #:ez80ed-decode #:ez80dd-decode #:ez80fd-decode
           #:ez80-reset #:ez80-reset-sys #:ez80-step #:ez80-run #:ez80-run-sys
           #:ez80-assemble #:ez80-load-program
           #:ez80-insn-cost #:ez80-insn-cost-units))
