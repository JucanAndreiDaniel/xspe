;;;; pentium2.lisp - the IA-32 model pentium2: the Pentium II (Klamath), a P6 family processor with MMX.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The i686 model's forms with MMX and SYSENTER/SYSEXIT, and the P6
;;;; family's machine-specific registers a BIOS programs (sys.lisp, "MSRs"):
;;;;
;;;; :mtrr  the memory type range registers: MTRRcap, MTRRdefType, the fixed
;;;;        and the 8 variable ranges ([SDM] Vol. 3A, 12.11) (CPUID.MTRR)
;;;; :mce   the machine-check exception (CR4.MCE) (CPUID.MCE)
;;;; :mca   the machine-check architecture: MCG_CAP, MCG_STATUS, MCG_CTL and
;;;;        5 banks ([SDM] Vol. 3B, 16.3) (CPUID.MCA)
;;;; :p6msr the P6 family's model-specific MSRs: the BIOS update trigger
;;;;        (79h) and signature (8Bh), EBL_CR_POWERON (2Ah), the L2 cache's
;;;;        BBL_CR_* registers ([SDM] Vol. 4, the table of the P6 family's
;;;;        MSRs *(unverified: Vol. 4 is not pinned in docs/refs.md)*)
;;;; RDMSR and WRMSR decode ECX's low 16 bits via erratum row P2-A61-MSR16
;;;; (docs/errata.md; [P2SPEC] erratum A61, read by sys.lisp's msr-decoded).
;;;;
;;;; No PAT (the Pentium III added it) and no PSE-36. The signature (CPUID.01H:EAX and EDX after reset) is
;;;; family 6, model 3, stepping 4: the C1 stepping of the Klamath core, 0634h, the signature [P2SPEC]'s
;;;; "Identification Information" gives its 266/66 parts (SL2HC, SL2QB; the C0 stepping is 0633h). VME and DE, which
;;;; the processor has, are not described by the system level: CPUID does not give them.

(in-package :isa.i386)

(define-i386-model pentium2
  :doc "Pentium II (Klamath, family 6 model 3): the P6 base with MMX, SYSENTER, MTRRs, the machine check"
  :base (:fpu :i486 :cpuid :cx8 :tsc :msr :cmov :pmc :i686 :mmx :sep :mtrr :mce :mca :p6msr)
  :optional ()
  :signature #x634
  :march ((() . "pentium2")))
