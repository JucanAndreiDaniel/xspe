;;;; package.lisp - the AVR ISA package (src/isa/avr/README.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(defpackage :isa.avr
  (:use :cl :core)
  (:export #:avr #:make-avr #:avr-r #:avr-sreg #:avr-sp
           #:avr-rampd #:avr-rampx #:avr-rampy #:avr-rampz #:avr-eind
           #:avr-mcucr #:avr-ivce-cnt #:avr-smcr #:avr-spmcsr
           #:avr-eear #:avr-eedr #:avr-eecr #:avr-eempe-cnt
           #:avr-io #:avr-io-ext #:avr-eeprom #:avr-spm-buf
           #:avr-irq-pending #:avr-boot-base #:avr-vec-stride
           #:avr-sei-delay #:avr-sleeping #:avr-sys-mode
           #:avr-pc #:avr-npc #:avr-exc #:avr-wdr-count
           #:+avr-data-base+ #:+exc-none+ #:+exc-illegal+ #:+exc-break+ #:+exc-sleep+ #:+exc-spm+
           #:+mcucr-ivce+ #:+mcucr-ivsel+ #:+smcr-se+
           #:+spmcsr-spmen+ #:+spmcsr-pgers+ #:+spmcsr-pgwrt+
           #:+eecr-eere+ #:+eecr-eepe+ #:+eecr-eempe+ #:+eecr-eerie+
           #:avr-flash-read8-hook #:avr-flash-write8-hook
           #:avr-sram-read-hook #:avr-sram-write-hook
           #:avr-eeprom-read-hook #:avr-eeprom-write-hook
           #:avr-io-read-hook #:avr-io-write-hook
           #:avr-ext-io-read-hook #:avr-ext-io-write-hook
           #:avr-flash-read16 #:avr-flash-write16 #:avr-flash-read8 #:avr-flash-write8
           #:avr-eeprom-read #:avr-eeprom-write
           #:avr-data-read #:avr-data-write #:avr-io-read #:avr-io-write
           #:avr-do-spm #:avr-do-sleep
           #:avr-raise-irq #:avr-clear-irq #:avr-highest-pending-irq
           #:avr-irq-vector-addr #:avr-irq-deliverable-p #:avr-deliver-irq
           #:avr-reset #:avr-sys-start
           #:avr-encodings #:avr-encoding #:avr-feature
           #:avr-execute #:avr-decode #:avr-fetch #:avr-step #:avr-run
           #:avr-emit16 #:avr-assemble #:avr-load-program
           #:avr-insn-cost #:avr-insn-cost-units))
