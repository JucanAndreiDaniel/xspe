;;;; cpu.lisp - the host CPUs a kit's fibers switch on, whatever its platform: their callee-saved registers and their save forms.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/hostisa.md. cmake/hostisa.cmake loads it with the platform's table; *KIT-HOST-CPU* names one of them.

(in-package :isel)

;; the host CPUs of fiber switches: their callee-saved registers (the ABI's) and their save forms. Prices
;; are the cost model's (store, load, branch); the hosts with no model of their own price with core's
;; generic-cpu (docs/cost.md). :line-miss the cycles of a cold line from L2, :syscall-units a
;; sigprocmask's (estimates, until measured).
(defhostcpu x86-64 :model generic-cpu :mhz 4100 :gpr 6 :vec 0 :save-regs 1 :insn-bytes 5 :call-bytes 5
  :line-miss 14 :syscall-units 1000000)       ; SysV: rbx rbp r12-r15; mov [rsp+d8], r
(defhostcpu arm64 :model generic-cpu :mhz 2400 :gpr 12 :vec 8 :save-regs 2 :vsave-regs 2 :insn-bytes 4
  :call-bytes 4 :line-miss 12 :syscall-units 600000)  ; x19-x30, d8-d15; STP/LDP pairs
(defhostcpu s390x :model generic-cpu :mhz 5200 :gpr 10 :vec 8 :save-regs 16 :vsave-regs 1 :insn-bytes 6
  :call-bytes 6 :line-miss 16 :syscall-units 1000000) ; r6-r15 one STMG/LMG; f8-f15 a STD each
(defhostcpu arm32 :model generic-cpu :mhz 1500 :gpr 9 :vec 8 :save-regs 16 :vsave-regs 16 :insn-bytes 4
  :call-bytes 4 :line-miss 10 :syscall-units 500000)  ; r4-r11 lr one PUSH/POP; d8-d15 one VPUSH/VPOP
(defhostcpu ppc32 :model generic-cpu :mhz 1000 :gpr 18 :vec 18 :save-regs 32 :vsave-regs 1 :insn-bytes 4
  :call-bytes 4 :line-miss 10 :syscall-units 500000)  ; r14-r31 one stmw/lmw; f14-f31 a stfd each
(defhostcpu ppc64 :model generic-cpu :mhz 3200 :gpr 18 :vec 12 :save-regs 1 :vsave-regs 1 :insn-bytes 4
  :call-bytes 4 :line-miss 24 :syscall-units 700000)  ; PPC64 ELF ABI v1/v2 [PPC64ELF] [PPC64ELFV2]: r14-r31 (std/ld), v20-v31; Cell PPE 3.2 GHz [CBEHB]
