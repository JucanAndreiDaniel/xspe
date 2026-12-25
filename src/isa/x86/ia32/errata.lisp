;;;; errata.lisp - known silicon errata for IA-32 processor models (docs/errata.md).
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :core)

(deferrata p2-a61-msr16
  :models (pentium2)
  :steppings :all
  :blame :chip
  :worst :wrong-result
  :what "RDMSR and WRMSR decode only ECX bits 15:0; some invalid high-bit MSR numbers do not raise #GP(0)"
  :source (:doc "[P2SPEC] erratum A61 (all steppings, no fix); low-16-bit mask observed in Pentium II BIOS writing MTRRdefType with ECX=001002FFh")
  :test "i386_sys"
  :needs-card nil
  :effect (:substitute :from :msr32 :to :msr16 :note "mask ECX with #xFFFF before MSR lookup"))
